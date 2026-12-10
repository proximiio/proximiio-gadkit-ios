//
//  EndedSessionRelease.swift
//  ProximiioGADKit
//
//  Moves an ended wristband session of a host app to "no session" (K-84, 2026-12-10). When the
//  binding state becomes `.ended(reason)`, the package calls `forgetLocalSession()` on the host
//  app's binding, and the state becomes `.unbound`: the state of an app without a wristband.
//
//  Why: the relay closes a session with RETURNED when the visitor returns the wristband at the
//  reception (relay 0.36.0). In the UAT test of 2026-12-09 the Nagarro app did not react to an
//  ended session it had restored at launch: it kept the map and guidance on the ended session
//  for 1 h 38 min (RETURNED 21:22:31 UTC, Android install bae55488) and did not react to TIMEOUT
//  either (install 1bf763d5, 18:39:54). Nagarro does not change its app, and the operator chose
//  `.unbound` as the state the app reacts to.
//
//  Every end reason gets it: an ended session is final, no position arrives after it, and only
//  a new scan starts a session. `.ended(reason)` still comes first in `stateChanges()`, so an
//  app that reads the reason gets it.
//
//  It follows the binding the host app hands to `FieldLog.startUploading(binding:)` and to
//  `FieldLog.bind(tagID:with:)`, also while the field log is off. `ProximiMap` owns its
//  binding and does not use it.
//
import Foundation
import os
import Proximiio
#if canImport(ProximiioBlueiot)
import ProximiioBlueiot
#endif

enum EndedSessionRelease {
    private static let enabled = OSAllocatedUnfairLock(initialState: true)
    private static let task = OSAllocatedUnfairLock<Task<Void, Never>?>(initialState: nil)
    private static let followed = OSAllocatedUnfairLock<ObjectIdentifier?>(initialState: nil)
    private static let released = OSAllocatedUnfairLock(initialState: false)

    /// `FieldLog.forgetsEndedSession`.
    static var isEnabled: Bool {
        get { enabled.withLock { $0 } }
        set { enabled.withLock { $0 = newValue } }
    }

    /// `true` from the release until the followed binding binds again. `TrackingMonitor` reads it:
    /// after `forgetLocalSession()` the provider's connection is `unknown`, not `ended`.
    static var isReleased: Bool { released.withLock { $0 } }

    /// Follows `binding` until another binding is followed. A second call with the same binding
    /// keeps the running task.
    static func follow(_ binding: BlueiotWristbandBinding) {
        let id = ObjectIdentifier(binding)
        let isNew = followed.withLock { current -> Bool in
            defer { current = id }
            return current != id
        }
        guard isNew else { return }
        released.withLock { $0 = false }
        let new = Task {
            for await state in binding.stateChanges() {
                switch action(for: state, isEnabled: isEnabled) {
                case .release(let reason):
                    released.withLock { $0 = true }
                    FieldLog.log("wristband: session forgotten after ended, \(reason.rawValue)")
                    await binding.forgetLocalSession()
                case .clear:
                    released.withLock { $0 = false }
                case nil:
                    break
                }
            }
        }
        task.withLock { old in
            old?.cancel()
            old = new
        }
    }

    enum Action: Equatable {
        /// Call `forgetLocalSession()`: the session ended with this reason.
        case release(BlueiotBindingEndReason)
        /// A new session: the release is over.
        case clear
    }

    /// What a binding state asks for. `.unbound` asks for nothing: it follows the release. Pure;
    /// covered by tests.
    static func action(for state: BlueiotBindingState, isEnabled: Bool) -> Action? {
        switch state {
        case .ended(let reason): isEnabled ? .release(reason) : nil
        case .binding, .active: .clear
        case .unbound: nil
        @unknown default: nil
        }
    }
}

public extension FieldLog {
    /// Whether an ended wristband session of the host app becomes `.unbound`. `true` by default
    /// since 1.88.0.
    ///
    /// The package follows the binding of `startUploading(binding:)` and `bind(tagID:with:)`. When
    /// its state becomes `.ended(reason)`, it calls `forgetLocalSession()` on it, so the state
    /// becomes `.unbound` right after `.ended(reason)`. A journey screen gets
    /// `trackingChanged(.stoppedResponding)` at once, as for `.ended`. Set it before
    /// `startUploading(binding:)`. `ProximiMap` is not affected: it owns its binding.
    static var forgetsEndedSession: Bool {
        get { EndedSessionRelease.isEnabled }
        set { EndedSessionRelease.isEnabled = newValue }
    }
}
