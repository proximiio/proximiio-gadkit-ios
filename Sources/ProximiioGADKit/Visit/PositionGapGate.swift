//
//  PositionGapGate.swift
//  ProximiioGADKit
//
//  Holds the artwork rules of a journey after a gap in the positions (Metis T-2034, 2026-12-05).
//
//  The first position after a gap can lie metres from the visitor: on 2026-12-05 a phone in
//  gallery 105 got no position for 11 s, then one 14.3 m away, and the next positions were back in
//  the gallery. One such position starts the exit timer of the artwork the visitor is at
//  (`GADSettings.artworkVisitedSeconds`, 2 s).
//
//  Rule: the first position after more than `gapSeconds` without one is unconfirmed, and the artwork
//  rules do not run on it. The next position confirms it when it comes within `gapSeconds` and lies
//  within `agreeMeters` of it. A position that does not confirm is the unconfirmed position itself,
//  so the hold ends at the first two positions in a row that agree. There is no time limit.
//
//  The time is the time the app got the position, not the time of the positioning engine: the map
//  session's position carries no time stamp.
//
import Foundation
import Proximiio

struct PositionGapGate {
    /// What a position did to the gate.
    enum Outcome: Equatable {
        /// No gap: the rules run.
        case passed
        /// The first position after a gap of `seconds`, or one that did not confirm: the rules wait.
        case held(gapSeconds: TimeInterval)
        /// The position confirmed the one before: the rules run again.
        case confirmed
    }

    private var lastTime: Date?
    private var unconfirmed: ProximiioCoordinate?

    /// Whether the artwork rules wait for a confirming position.
    var isHolding: Bool { unconfirmed != nil }

    /// Takes the position the app got at `time`. `gapSeconds` 0 or less turns the gate off. Pure but
    /// for its own state; covered by tests.
    mutating func take(_ coordinate: ProximiioCoordinate, at time: Date, gapSeconds: TimeInterval, agreeMeters: Double) -> Outcome {
        defer { lastTime = time }
        guard gapSeconds > 0 else {
            unconfirmed = nil
            return .passed
        }
        // The first position of a journey has no position before it to differ from.
        guard let lastTime else { return .passed }
        let seconds = time.timeIntervalSince(lastTime)
        if let waiting = unconfirmed {
            if seconds <= gapSeconds, GeoMath.haversineDistance(from: waiting, to: coordinate) <= agreeMeters {
                unconfirmed = nil
                return .confirmed
            }
            unconfirmed = coordinate
            return .held(gapSeconds: seconds)
        }
        guard seconds > gapSeconds else { return .passed }
        unconfirmed = coordinate
        return .held(gapSeconds: seconds)
    }
}
