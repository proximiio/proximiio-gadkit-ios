//
//  PositionGapGateTests.swift
//  ProximiioGADKitTests
//
import Foundation
import Proximiio
import Testing
@testable import ProximiioGADKit

struct PositionGapGateTests {
    private let start = Date(timeIntervalSince1970: 1_796_000_000)
    /// A place in gallery 105.
    private let here = ProximiioCoordinate(latitude: 24.5403174, longitude: 54.3986033)

    /// `metres` north of `here`.
    private func north(_ metres: Double) -> ProximiioCoordinate {
        ProximiioCoordinate(latitude: here.latitude + metres / 111_320, longitude: here.longitude)
    }

    private func take(_ gate: inout PositionGapGate, _ coordinate: ProximiioCoordinate, after seconds: TimeInterval, gap: TimeInterval = 5) -> PositionGapGate.Outcome {
        gate.take(coordinate, at: start.addingTimeInterval(seconds), gapSeconds: gap, agreeMeters: 5)
    }

    @Test func positionsOneSecondApartPass() {
        var gate = PositionGapGate()
        #expect(take(&gate, here, after: 0) == .passed)
        #expect(take(&gate, north(20), after: 1) == .passed)
        #expect(take(&gate, here, after: 6) == .passed)
        #expect(!gate.isHolding)
    }

    @Test func theFirstPositionAfterAGapWaitsForTheNext() {
        var gate = PositionGapGate()
        _ = take(&gate, here, after: 0)
        #expect(take(&gate, north(1), after: 11) == .held(gapSeconds: 11))
        #expect(gate.isHolding)
        #expect(take(&gate, north(2), after: 12) == .confirmed)
        #expect(!gate.isHolding)
        #expect(take(&gate, north(3), after: 13) == .passed)
    }

    /// The field case of 2026-12-05: 11 s without a position, one 14.3 m away, then back.
    @Test func aPositionThatDoesNotAgreeIsTheUnconfirmedOneItself() {
        var gate = PositionGapGate()
        _ = take(&gate, here, after: 0)
        #expect(take(&gate, north(14.3), after: 11) == .held(gapSeconds: 11))
        #expect(take(&gate, here, after: 12) == .held(gapSeconds: 1))
        #expect(gate.isHolding)
        #expect(take(&gate, north(0.5), after: 13) == .confirmed)
    }

    @Test func aSecondGapKeepsTheHold() {
        var gate = PositionGapGate()
        _ = take(&gate, here, after: 0)
        _ = take(&gate, here, after: 10)
        // Near, but too late to confirm.
        #expect(take(&gate, here, after: 20) == .held(gapSeconds: 10))
        #expect(take(&gate, here, after: 21) == .confirmed)
    }

    @Test func zeroSecondsTurnsTheGateOff() {
        var gate = PositionGapGate()
        _ = take(&gate, here, after: 0, gap: 0)
        #expect(take(&gate, north(50), after: 60, gap: 0) == .passed)
        #expect(!gate.isHolding)
    }

    @Test func theDefaultsAreFiveSecondsAndFiveMetres() {
        let settings = GADSettings()
        #expect(settings.positionGapSeconds == 5)
        #expect(settings.positionGapAgreeMeters == 5)
    }
}
