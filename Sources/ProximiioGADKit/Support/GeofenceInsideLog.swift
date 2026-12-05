//
//  GeofenceInsideLog.swift
//  ProximiioGADKit
//
//  The field log line of the geofences the SDK counts the visitor inside (Metis T-2034,
//  2026-12-05):
//
//      geofences inside: <n> · <name> (<id>), <name> (<id>), …
//      geofences inside: 0
//
//  The list is `Proximiio.enteredGeofenceIds`, the SDK's own set, not a list kept from the geofence
//  events: a list kept from events holds a geofence whose exit event was not read. The journey map
//  writes the line when it opens and after a geofence event that changed the set. A geofence whose
//  exit waits for `geofenceExitDelay` is still in the set. A geofence that is no longer in the venue
//  data has the name `?`.
//
import Foundation

enum GeofenceInsideLog {
    /// The line for `ids`, ordered by name and then by id. `names` holds the name of each geofence
    /// of the venue data by id; a geofence without a name is `-`. Pure; covered by tests.
    static func line(ids: Set<String>, names: [String: String?]) -> String {
        guard !ids.isEmpty else { return "geofences inside: 0" }
        let entries = ids
            .map { id -> (name: String, id: String) in
                guard let name = names[id] else { return ("?", id) }
                return (name ?? "-", id)
            }
            .sorted { ($0.name, $0.id) < ($1.name, $1.id) }
            .map { "\($0.name) (\($0.id))" }
        return "geofences inside: \(ids.count) · \(entries.joined(separator: ", "))"
    }

    /// The line for `ids` when it differs from `last`, the set of the line before; stores `ids` in
    /// `last`. Pure; covered by tests.
    static func line(ids: Set<String>, names: [String: String?], after last: inout Set<String>?) -> String? {
        guard ids != last else { return nil }
        last = ids
        return line(ids: ids, names: names)
    }
}
