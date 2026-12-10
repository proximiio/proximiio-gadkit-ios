//
//  WristbandPairingTests.swift
//  ProximiioGADKitTests
//
import Foundation
import Proximiio
#if canImport(ProximiioBlueiot)
import ProximiioBlueiot
#endif
import Testing
@_spi(GADApp) @testable import ProximiioGADKit

@MainActor
private final class FakeConnector: WristbandConnecting {
    /// One answer per bind: `nil` succeeds, an error is thrown.
    var results: [BlueiotBindingError?]
    var locationAnswer: WristbandLocationAsk?
    private(set) var bound: [String] = []
    private(set) var asked: [WristbandLocationAsk] = []

    init(results: [BlueiotBindingError?], locationAnswer: WristbandLocationAsk? = nil) {
        self.results = results
        self.locationAnswer = locationAnswer
    }

    func locationAsk() async -> WristbandLocationAsk? { locationAnswer }

    func ask(_ ask: WristbandLocationAsk) async { asked.append(ask) }

    func bind(_ label: String) async throws {
        bound.append(label)
        let result = results.isEmpty ? .network(ProximiioUnderlyingError(URLError(.notConnectedToInternet))) : results.removeFirst()
        if let result { throw result }
    }
}

@MainActor
struct WristbandPairingTests {
    /// The binding call for host apps with their own scanner (`connect(code:)`).
    @Test func connectAsksForLocationThenBindsTheTrimmedCode() async throws {
        let connector = FakeConnector(results: [nil], locationAnswer: .permission)
        try await connector.connect(code: " GAD-0x3B9B9EFA \n")
        #expect(connector.asked == [.permission])
        #expect(connector.bound == ["GAD-0x3B9B9EFA"])
    }

    @Test func connectWithAnEmptyCodeThrowsInvalidTagIDAndBindsNothing() async {
        let connector = FakeConnector(results: [])
        await #expect(throws: BlueiotBindingError.self) { try await connector.connect(code: "  ") }
        #expect(connector.bound.isEmpty)
    }

    @Test func scannedPayloadIsBoundAsTrimmedText() async {
        let connector = FakeConnector(results: [nil])
        let pairing = WristbandPairing(connector: connector)
        pairing.startScanning()
        await pairing.submit(code: " GAD-0x3B9B9EFA \n")
        #expect(pairing.step == .connected("GAD-0x3B9B9EFA"))
        #expect(connector.bound == ["GAD-0x3B9B9EFA"])
    }

    @Test func emptyCodeStaysOnTheScreenWithAMessage() async {
        let connector = FakeConnector(results: [])
        let pairing = WristbandPairing(connector: connector)
        pairing.enterCodeManually()
        await pairing.submit(code: "   ")
        #expect(pairing.step == .manualEntry)
        #expect(pairing.invalidCodeMessage != nil)
        #expect(connector.bound.isEmpty)
    }

    @Test func typedCodeTheRelayRejectsReturnsToTheField() async {
        let connector = FakeConnector(results: [.invalidTagID(requestID: nil)])
        let pairing = WristbandPairing(connector: connector)
        pairing.enterCodeManually()
        await pairing.submit(code: "abc")
        #expect(pairing.step == .manualEntry)
        #expect(pairing.enteredCode == "abc")
        #expect(pairing.invalidCodeMessage == WristbandCopy.message(for: BlueiotBindingError.invalidTagID(requestID: nil)))
    }

    @Test func failuresCountUpWithTheErrorMessageAndRetryUsesTheSameLabel() async {
        let refused = BlueiotBindingError.tagAlreadyBound(requestID: nil)
        let connector = FakeConnector(results: [refused, refused, nil])
        let pairing = WristbandPairing(connector: connector)
        let message = WristbandCopy.message(for: refused)

        pairing.startScanning()
        await pairing.submit(code: "1000045662")
        #expect(pairing.step == .failed("1000045662", message: message, attempts: 1))
        await pairing.retry()
        #expect(pairing.step == .failed("1000045662", message: message, attempts: 2))
        await pairing.retry()
        #expect(pairing.step == .connected("1000045662"))
        #expect(connector.bound == ["1000045662", "1000045662", "1000045662"])
    }

    @Test func locationIsAskedBeforeTheBindWhenTheBindingNeedsIt() async {
        let connector = FakeConnector(results: [nil], locationAnswer: .preciseLocation)
        let pairing = WristbandPairing(connector: connector)
        await pairing.submit(code: "1000045662")
        #expect(connector.asked == [.preciseLocation])
        #expect(pairing.step == .connected("1000045662"))
    }

    @Test func scanningCanBeCancelledAndCameraDenialIsShown() {
        let pairing = WristbandPairing(connector: FakeConnector(results: []))
        pairing.startScanning()
        #expect(pairing.step == .scanning)
        pairing.cancelScanning()
        #expect(pairing.step == .intro)
        pairing.cameraAccessDenied()
        #expect(pairing.step == .cameraDenied)
    }
}

struct WristbandCopyTests {
    @Test func takeOverRefusalNamesWhatThePhoneSent() {
        let error = BlueiotBindingError.notInAuthorizedZone(cause: .approximateLocation, serverMessage: nil, requestID: nil)
        #expect(WristbandCopy.message(for: error) == WristbandCopy.message(for: .approximateLocation))
        #expect(WristbandCopy.message(for: error).contains("Precise Location"))
    }

    @Test func rateLimitNamesTheWaitInWholeSeconds() {
        let error = BlueiotBindingError.rateLimited(retryAfter: 4.2, requestID: nil)
        #expect(WristbandCopy.message(for: error) == "Too many attempts. Try again in 5 seconds.")
        let withoutWait = BlueiotBindingError.rateLimited(retryAfter: nil, requestID: nil)
        #expect(WristbandCopy.message(for: withoutWait) == "Too many attempts. Try again in a moment.")
    }

    @Test func refusedSwapAndSigningOutageHaveTheirOwnText() {
        #expect(WristbandCopy.message(for: BlueiotBindingError.swapBandsApart(requestID: nil)) == "Hold your current wristband next to the new one and scan again.")
        #expect(WristbandCopy.message(for: BlueiotBindingError.swapAtReception(requestID: nil)) == "Your wristband isn't reachable. Please swap it at the reception desk.")
        #expect(WristbandCopy.message(for: BlueiotBindingError.signingUnavailable(retryAfter: 3, requestID: nil)) == "The museum’s server is busy. Try again in a moment.")
    }

    @Test func supersededSessionTellsTheVisitorAnotherPhoneScannedTheBand() {
        #expect(WristbandCopy.notice(for: .superseded).contains("another phone"))
        #expect(WristbandCopy.notice(for: .unknown("NEW_REASON")) == WristbandCopy.notice(for: .userEnded))
    }

    @Test func logLineHoldsNoSessionDetails() {
        #expect(WristbandCopy.logLine(for: .ended(.timeout)) == "ended, TIMEOUT")
        #expect(WristbandCopy.logLine(for: .unbound) == "unbound")
    }

    @Test func logLineNamesThePrivacyZone() {
        let session = BlueiotBindingSession(bindingID: UUID(), endsAt: .distantFuture, tokenExpiresAt: .distantFuture)
        let since = Date(timeIntervalSince1970: 1_792_400_000)
        #expect(WristbandCopy.logLine(for: .active(session, link: .online, signal: .privacyZone(since: since))) == "active, online, privacy zone")
        #expect(WristbandCopy.logLine(for: .active(session, link: .online, signal: .lost(since: since))) == "active, online, signal lost")
        #expect(BindingLog.session(of: .active(session, link: .online, signal: .privacyZone(since: since)))?
            .hasSuffix("privacy zone since \(since.formatted(.iso8601))") == true)
    }

    /// The attempt has a line before the request, and `FieldLog.bind(tagID:with:)` returns the
    /// session and throws the error of the bind, a cancelled bind too (Nagarro, 2026-11-23).
    @Test func theBindAttemptIsLoggedFromItsStart() async throws {
        #expect(BindingLog.bindStarted(label: "GAD-0042") == "tag GAD-0042 · started")
        let session = BlueiotBindingSession(bindingID: UUID(), endsAt: .distantFuture, tokenExpiresAt: .distantFuture)
        #expect(try await FieldLog.logged(tagID: "GAD-0042") { session } == session)
        await #expect(throws: CancellationError.self) {
            try await FieldLog.logged(tagID: "GAD-0042") { throw CancellationError() }
        }
        #expect(BindingLog.bind(label: "GAD-0042", error: CancellationError()) == "tag GAD-0042 · failed: CancellationError()")
    }

    /// The bind line names the band as scanned and the relay's binding (relay-api, 2026-10-28).
    @Test func bindLineNamesTheBandAndTheBinding() {
        let id = UUID(uuidString: "594694A5-83FA-432D-B1A4-7641E885231D")!
        #expect(BindingLog.bind(label: "GAD-0042", bindingID: id) == "tag GAD-0042 · binding 594694a5-83fa-432d-b1a4-7641e885231d")
        #expect(BindingLog.bind(label: "GAD-0042", error: BlueiotBindingError.tagNotAvailable(requestID: "r1"))
            .hasPrefix("tag GAD-0042 · failed: tagNotAvailable"))
    }

    @Test func onlyThePrivacyZoneSignalIsPrivate() {
        let session = BlueiotBindingSession(bindingID: UUID(), endsAt: .distantFuture, tokenExpiresAt: .distantFuture)
        let since = Date(timeIntervalSince1970: 1_792_400_000)
        #expect(WristbandSession.privateSince(of: .active(session, link: .online, signal: .privacyZone(since: since))) == since)
        #expect(WristbandSession.privateSince(of: .active(session, link: .online, signal: .lost(since: since))) == nil)
        #expect(WristbandSession.privateSince(of: .active(session, link: .online, signal: .ok)) == nil)
        #expect(WristbandSession.privateSince(of: .ended(.timeout)) == nil)
        #expect(WristbandSession.privateSince(of: nil) == nil)
    }
}

struct TrackingHealthTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    @Test func statesFollowAvailability() {
        #expect(TrackingHealth.evaluate(wasEverAvailable: false, unavailableSince: now, now: now) == .waiting)
        #expect(TrackingHealth.evaluate(wasEverAvailable: true, unavailableSince: nil, now: now) == .tracking)
        #expect(TrackingHealth.evaluate(wasEverAvailable: true, unavailableSince: now.addingTimeInterval(-1), now: now) == .tracking)
        #expect(TrackingHealth.evaluate(wasEverAvailable: true, unavailableSince: now.addingTimeInterval(-109), now: now) == .tracking)
        #expect(TrackingHealth.evaluate(wasEverAvailable: true, unavailableSince: now.addingTimeInterval(-110), now: now) == .lostPlace)
        #expect(TrackingHealth.evaluate(wasEverAvailable: true, unavailableSince: now.addingTimeInterval(-169), now: now) == .lostPlace)
        #expect(TrackingHealth.evaluate(wasEverAvailable: true, unavailableSince: now.addingTimeInterval(-170), now: now) == .stoppedResponding)
    }

    @Test func anEndedBindingGoesBeforeAPrivacyZone() {
        #expect(TrackingHealth.evaluate(wasEverAvailable: true, unavailableSince: nil, isPrivate: true, isEnded: true, now: now) == .stoppedResponding)
        #expect(TrackingHealth.evaluate(wasEverAvailable: false, unavailableSince: now, isPrivate: true, isEnded: true, now: now) == .stoppedResponding)
        #expect(TrackingHealth.evaluate(wasEverAvailable: false, unavailableSince: nil, isEnded: true, now: now) == .stoppedResponding)
        #expect(TrackingMonitor.hasEnded(["blueiot-cloud": .ended]))
        #expect(!TrackingMonitor.hasEnded(["blueiot-cloud": .online]))
        #expect(!TrackingMonitor.hasEnded(["blueiot-cloud": .ended, "other": .offline]))
        #expect(!TrackingMonitor.hasEnded([:]))
    }

    @Test func aReleasedSessionCountsAsEnded() {
        #expect(TrackingMonitor.isEnded(["blueiot-cloud": .unknown], released: true))
        #expect(TrackingMonitor.isEnded([:], released: true))
        #expect(TrackingMonitor.isEnded(["blueiot-cloud": .ended], released: false))
        #expect(!TrackingMonitor.isEnded(["blueiot-cloud": .unknown], released: false))
    }

    @Test func everyEndReasonForgetsTheSession() {
        let reasons: [BlueiotBindingEndReason] = [.returned, .timeout, .leftVenue, .userEnded, .staffRevoked, .expired,
                                                  .superseded, .replaced, .sessionLost, .unknown("CLOSING")]
        for reason in reasons {
            #expect(EndedSessionRelease.action(for: .ended(reason), isEnabled: true) == .release(reason))
            #expect(EndedSessionRelease.action(for: .ended(reason), isEnabled: false) == nil)
        }
    }

    @Test func aNewSessionEndsTheRelease() {
        #expect(EndedSessionRelease.action(for: .binding, isEnabled: true) == .clear)
        #expect(EndedSessionRelease.action(for: .unbound, isEnabled: true) == nil)
    }

    @Test func aPrivacyZoneIsNeverLost() {
        #expect(TrackingHealth.evaluate(wasEverAvailable: true, unavailableSince: now.addingTimeInterval(-3600), isPrivate: true, now: now) == .privacyZone)
        #expect(TrackingHealth.evaluate(wasEverAvailable: true, unavailableSince: nil, isPrivate: true, now: now) == .privacyZone)
        #expect(TrackingHealth.evaluate(wasEverAvailable: false, unavailableSince: nil, isPrivate: true, now: now) == .privacyZone)
        #expect(TrackingHealth.evaluate(wasEverAvailable: true, unavailableSince: nil, isPrivate: false, now: now) == .tracking)
    }

    @Test func nearestPlaceIsOnTheSameLevel() {
        let places = [
            VenuePlace(id: "a", title: "Gallery 1", coordinate: .init(latitude: 24.5000, longitude: 54.4000), level: 1),
            VenuePlace(id: "b", title: "Gallery 2", coordinate: .init(latitude: 24.5010, longitude: 54.4010), level: 1),
            VenuePlace(id: "c", title: "Gallery 301", coordinate: .init(latitude: 24.5001, longitude: 54.4001), level: 3),
        ]
        let here = ProximiioCoordinate(latitude: 24.5002, longitude: 54.4002)
        #expect(TrackingMonitor.nearest(to: here, level: 1, in: places)?.id == "a")
        #expect(TrackingMonitor.nearest(to: here, level: 3, in: places)?.id == "c")
        #expect(TrackingMonitor.nearest(to: nil, level: 1, in: places) == nil)
    }
}
