//
//  NetworkFieldLog.swift
//  ProximiioGADKit
//
//  Field log lines of the phone's network, in the fixed form the infra parser reads for the
//  Wi-Fi coverage map (Metis T-1936, 2026-12-05):
//
//      network: wifi|cellular|wired|other|none · expensive <bool> · constrained <bool>
//
//  The line is written at `FieldLog.logLaunch()`, when the log of a binding starts and at every
//  change of one of the three values. `BindingFieldLog` appends the type to its `relay position:` line as `net <type>`.
//
//  The source is `NWPathMonitor`. iOS gives a normal app no Wi-Fi signal strength and no
//  access-point address, so the lines carry neither.
//
import Foundation
import Network
import os

enum NetworkFieldLog {
    /// The network of one path.
    struct Status: Equatable {
        /// `wifi`, `cellular`, `wired`, `other` or `none`.
        var type: String
        /// `NWPath.isExpensive`: cellular or a personal hotspot.
        var isExpensive: Bool
        /// `NWPath.isConstrained`: Low Data Mode.
        var isConstrained: Bool

        /// `none` without a satisfied path. Otherwise the first of Wi-Fi, cellular and wired
        /// Ethernet that the path uses, else `other`. Pure; covered by tests.
        init(isSatisfied: Bool, usesWiFi: Bool, usesCellular: Bool, usesWired: Bool, isExpensive: Bool, isConstrained: Bool) {
            if !isSatisfied {
                type = "none"
            } else if usesWiFi {
                type = "wifi"
            } else if usesCellular {
                type = "cellular"
            } else if usesWired {
                type = "wired"
            } else {
                type = "other"
            }
            self.isExpensive = isExpensive
            self.isConstrained = isConstrained
        }

        init(_ path: NWPath) {
            self.init(
                isSatisfied: path.status == .satisfied,
                usesWiFi: path.usesInterfaceType(.wifi),
                usesCellular: path.usesInterfaceType(.cellular),
                usesWired: path.usesInterfaceType(.wiredEthernet),
                isExpensive: path.isExpensive,
                isConstrained: path.isConstrained)
        }

        /// "network: <type> · expensive <bool> · constrained <bool>".
        var line: String { "network: \(type) · expensive \(isExpensive) · constrained \(isConstrained)" }
    }

    private struct State {
        var monitor: NWPathMonitor?
        var status: Status?
    }

    private static let state = OSAllocatedUnfairLock(initialState: State())
    private static let queue = DispatchQueue(label: "io.proximi.gad.networklog")

    /// The type for the `net` part of a position line. Before the monitor's first update it is the
    /// type of the monitor's current path, and `none` while no monitor runs.
    static var type: String {
        let (status, monitor) = state.withLock { ($0.status, $0.monitor) }
        if let status { return status.type }
        return monitor.map { Status($0.currentPath).type } ?? "none"
    }

    /// Starts the monitor, which runs until the process ends. A later call writes the current
    /// `network:` line again, so the log of every binding starts with one. Does nothing while the
    /// field log is off.
    static func start() {
        guard FieldLog.isEnabled else { return }
        let (monitor, status) = state.withLock { state -> (NWPathMonitor?, Status?) in
            guard state.monitor == nil else { return (nil, state.status) }
            let monitor = NWPathMonitor()
            state.monitor = monitor
            return (monitor, nil)
        }
        guard let monitor else {
            if let status { FieldLog.log(status.line) }
            return
        }
        monitor.pathUpdateHandler = { path in update(Status(path)) }
        monitor.start(queue: queue)
    }

    /// Stores `status` in `last` and returns its line when it differs from `last`. Covered by tests.
    static func line(for status: Status, after last: inout Status?) -> String? {
        guard status != last else { return nil }
        last = status
        return status.line
    }

    private static func update(_ status: Status) {
        let changed = state.withLock { line(for: status, after: &$0.status) }
        if let changed { FieldLog.log(changed) }
    }
}
