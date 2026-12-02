//
//  ProximiExploreView.swift
//  ProximiioGADKit
//
//  The Explore Museum map as a UI component on the host app's SDK (Nagarro, 2026-10-27): "Level N"
//  and the floor changer at the top, the map, the legend button and the Spaces, Highlights and
//  Amenities tabs with their lists and cards (`ExploreMuseumView`). No title, no Back and no
//  background: the host app draws them. `ProximiMap.open(.museumMap)` shows the same map with the
//  package's title and Back.
//
//  The visitor need not be at the museum: the map draws no position and no route. The view does not
//  start, stop or configure the SDK.
//
import Proximiio
import SwiftUI

public struct ProximiExploreView: View {
    private let sdk: Proximiio
    private let settings: GADSettings
    private let onPlayVideo: ((String?, String) -> Void)?

    @State private var venue: VenueService?
    /// Changes when the map starts again; `ExploreMuseumView` is created again.
    @State private var generation = 0
    /// The map started while the phone was locked (`LockedStart`).
    @State private var startedWhileLocked = false

    /// - Parameters:
    ///   - sdk: The host app's SDK, started. The view reads the venue data the SDK holds and follows
    ///     its `venueDataChanges()`.
    ///   - settings: The zoom range and the map's loading timeout. The view reads them when it opens.
    ///   - onPlayVideo: Called when the visitor taps "Play video" on a gallery's card. The first value
    ///     is the gallery's `remote_id` (its GUID) as stored, or `nil` when the POI has none or it is
    ///     empty; it is never the POI id. The second value is the POI id (`<organisation>:<feature>`).
    ///     `nil` hides the button. The host app plays the video.
    public init(sdk: Proximiio, settings: GADSettings = .standard, onPlayVideo: ((String?, String) -> Void)? = nil) {
        self.sdk = sdk
        self.settings = settings
        self.onPlayVideo = onPlayVideo
    }

    public var body: some View {
        Group {
            if let venue {
                ExploreMuseumView(venue: venue, onPlayVideo: onPlayVideo).id(generation)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .appLanguage()
        .task {
            if let venue {
                // Back on screen. Follows the changes again if the SDK stopped in between.
                await venue.data.start()
            } else {
                let venue = await VenueService.hosted(sdk: sdk, settings: settings)
                startedWhileLocked = !UIApplication.shared.isProtectedDataAvailable
                if startedWhileLocked { FieldLog.log("explore map: started while the phone is locked") }
                self.venue = venue
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataDidBecomeAvailableNotification)) { _ in
            guard LockedStart.startsAgain(startedWhileLocked: startedWhileLocked, settings: settings) else { return }
            FieldLog.log("explore map: start again · the phone was locked when the map started")
            startedWhileLocked = false
            generation += 1
        }
    }
}
