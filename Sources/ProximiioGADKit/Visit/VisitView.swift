//
//  VisitView.swift
//  ProximiioGADKit
//
//  The journey screen ("MAP Functionality Approach 02", node 10889:108085): the map in a
//  glass card over the map background, Map / List toggle, compass and floor buttons, the
//  stop card, and the bottom bar.
//
//  Every visitor action and every journey event is also reported to the host app as a
//  `VisitEvent` (`onVisitEvent(_:)`).
//
//  A personalised and a curated journey differ in the stop card, the list, skipping and the
//  background (`JourneyKind`).
//
//  `ProximiMapView.Options` turns the bottom bar, the background, the prompts, the journey logic
//  (`VisitController.managesProgress`) and the Live Activity on. `ProximiMap` uses all of them;
//  `ProximiMapView` none by default. A journey without stops shows the map alone.
//
import CoreLocation
import Proximiio
import ProximiioMap
import SwiftUI

struct VisitView: View {
    @Environment(\.visitEventHandler) private var emit
    @Environment(\.routeAccessibility) private var hostAccessibility
    @AppStorage(RouteAccessibility.accessibleRoutesKey) private var accessibleRoutes = false
    @StateObject private var controller: VisitController
    @State private var mode: VisitMode = .map
    @State private var stopToSkip: JourneyStop?
    /// The notice after a swipe on an artwork while the journey is paused.
    @State private var isShowingSkipPaused = false
    @StateObject private var monitor: TrackingMonitor
    @State private var places: [VenuePlace] = []
    /// `places` and the gallery entrance POIs, for `galleryNearby`.
    @State private var allPlaces: [VenuePlace] = []
    /// The search shortcuts' choice and order (`in_search`, `search_order`).
    /// The amenity shortcuts of the search, from the amenities' `in_search` and `search_order`.
    @State private var searchShortcuts: [AmenityShortcut] = []
    /// Name of the geofence (gallery) the visitor is in, from `sdk.geofenceEvents()`.
    @State private var currentGallery: String?
    @State private var liveActivity: VisitLiveActivity
    @State private var isShowingAmenities = false
    /// The amenity picked from search, shown on a card before it becomes a detour.
    @State private var selectedAmenity: VenuePlace?
    /// "Rerouting you…" shows when the journey is routed again for longer than 0.5 s.
    @State private var showsRerouting = false
    /// EC04d: the soft prompt for an uncertain position near the active stop.
    @State private var lowConfidenceStop: JourneyStop?
    /// Prompt kinds the visitor answered, and when; they stay quiet for a while.
    @State private var answeredAmbiguity: [String: Date] = [:]
    @State private var isConfirmingExit = false
    @State private var galleries: [Gallery] = []
    /// Gallery names by gallery id, for the list's headers (`Gallery.names(places:)`).
    @State private var galleryNames: [String: String] = [:]
    /// The artworks and level changers, which the map draws itself. The gallery that a leg leads to
    /// first is hidden too (gallery first).
    @State private var hiddenFeatureIDs: Set<String> = []
    /// The galleries of gallery first (`Gallery.destinations`).
    @State private var galleryDestinations: [GalleryDestination] = []
    /// The shape of each gallery's name label, by the id of the gallery's POI
    /// (`GADSettings.shapesGalleryLabelsByType`).
    @State private var galleryLabelShapes: [String: JourneyMapLayers.GalleryMarker.Shape] = [:]
    /// The amenity icons of the venue data, by amenity id: the gallery's icon on the stop card and
    /// the gallery markers.
    @State private var amenityIcons: [String: UIImage] = [:]
    /// The lifts and stairs, for the way back from a floor without positioning.
    @State private var levelChangerPlaces: [LevelChangerPlace] = []
    /// The destination on the floor without positioning, where the way back starts.
    @State private var returnOrigin: ProximiioCoordinate?
    /// The POI of the gallery the visitor is in, which the map does not draw (PM, Monday "Navigation
    /// to a gallery", 2026-10-26).
    @State private var visitorGalleryPlaceID: String?
    /// The gallery of `galleries` the visitor is in. Its artworks and furniture show; every other
    /// gallery has a fill (PM, Monday "Artwork + furniture polygons", 2026-10-29).
    @State private var visitorGalleryID: String?
    /// The follow that starts after `GADSettings.startZoomSeconds` at `startZoom`.
    @State private var startZoomFollow: Task<Void, Never>?
    /// The camera shows the active stop because the position is not live (`showStopWithoutPosition`).
    @State private var showsStopWithoutPosition = false
    /// `hasLivePosition` at the last health or position change (`livenessChanged`).
    @State private var wasLive = false
    /// The last field-log line of the gallery fills.
    @State private var galleryFillLine: String?
    /// The ride whose end floor the map shows after the lift or stairs view (`holdFloor(of:)`).
    @State private var rideFloor: FloorWithoutPositioningGuide.Change?
    /// The lift or stairs view of a ride to a floor with positioning (PM, Monday "Elevator/Staircase
    /// animation", 2026-10-28: at every ride).
    @State private var ride: FloorWithoutPositioningGuide.Change?
    /// The rides whose view showed, by lift or stairs and floors: each shows once.
    @State private var shownRides: Set<String> = []
    @State private var mapLayers = JourneyMapLayers()
    @State private var isShowingWrapUp = false
    /// Set by a button in a sheet or cover that leaves the visit: `onClose` runs after that
    /// presentation is dismissed. Closing the visit while its own sheet is still dismissing can
    /// leave the screen below without taps (Monday "UI gets stuck", 2026-10-15).
    @State private var leavesAfterDismiss = false
    @State private var stopNearby: StopNearbyDetector
    @State private var galleryNearby: GalleryNearbyDetector
    /// The lift or stairs view and the map of a floor without positioning.
    @StateObject private var floorGuide: FloorWithoutPositioningGuide
    private let venue: VenueService
    private let kind: JourneyKind
    private let options: ProximiMapView.Options
    /// The host app's journey after a change, applied to the open screen (`VisitController.apply`).
    private let incoming: IncomingJourney?
    /// The amenity routed to from search on a map without a journey (no navigator).
    @State private var routedAmenity: VenuePlace?
    @State private var amenityRouteError: String?
    /// The host app's destination (`ProximiMapView`'s `destination`). The view sets it back to `nil`
    /// when the route to it ends.
    private let destination: Binding<ProximiDestination?>
    /// The destination the view routes to.
    @State private var routedDestination: RoutedDestination?
    /// The host app's pause (`ProximiMapView`'s `isPaused`). The view sets it to `true` on "Add a
    /// stop" and back to `false` on "Resume your Journey" and when the detour ends.
    private let isPaused: Binding<Bool>
    /// `isPaused` is `true` because of "Add a stop": the host app's `false` resumes the journey as
    /// "Resume your Journey" does.
    @State private var detourPausesJourney = false
    /// The value the view wrote to `isPaused` last. The `onChange` that follows is not the host app's.
    @State private var pausedWrite: Bool?
    /// The places are loaded and the journey started: a destination can be routed to.
    @State private var isReady = false
    /// `venue.settings` when the view was created.
    private let settings: GADSettings
    /// Back, "Leave the tour" and the close button of Journey Complete. `nil`: no Back and no "Leave
    /// the tour here"; Journey Complete's close button returns to the map.
    let onClose: (() -> Void)?
    /// Gets the navigator before the journey starts (`ProximiMapView`'s `onNavigator`).
    private let onNavigator: (@MainActor (JourneyNavigator) -> Void)?

    private var accessibility: RouteAccessibility {
        RouteAccessibility.effective(hostNeeds: hostAccessibility, accessibleRoutes: accessibleRoutes)
    }

    /// - Parameters:
    ///   - options: What the screen does beyond drawing the journey.
    ///   - mode: Map or List when the screen opens.
    ///   - incoming: The host app's journey after a change (`ProximiMapView`).
    ///   - destination: See `destination`.
    ///   - isPaused: See `isPaused`.
    ///   - onClose: See `onClose`.
    ///   - persist: Stores the journey after each change (`VisitController.persist`).
    ///   - onNavigator: See `onNavigator`.
    init(
        venue: VenueService,
        journey: Journey,
        kind: JourneyKind = .personalised,
        options: ProximiMapView.Options = .all,
        mode: VisitMode = .map,
        incoming: IncomingJourney? = nil,
        destination: Binding<ProximiDestination?> = .constant(nil),
        isPaused: Binding<Bool> = .constant(false),
        persist: @escaping @MainActor (Journey?) -> Void = VisitStore.persist,
        onClose: (() -> Void)?,
        onNavigator: (@MainActor (JourneyNavigator) -> Void)? = nil
    ) {
        self.venue = venue
        self.kind = kind
        self.options = options
        self.incoming = incoming
        self.destination = destination
        self.isPaused = isPaused
        _mode = State(initialValue: mode)
        let settings = venue.settings
        self.settings = settings
        _monitor = StateObject(wrappedValue: TrackingMonitor(sdk: venue.sdk, settings: settings))
        _stopNearby = State(initialValue: StopNearbyDetector(nearbyMeters: settings.stopNearbyMeters))
        _galleryNearby = State(initialValue: GalleryNearbyDetector(nearbyMeters: settings.galleryNearbyMeters,
                                                                         entranceAmenityID: settings.galleryEntranceAmenityID,
                                                                         otherGallerySeconds: settings.otherGalleryNearbySeconds ?? settings.galleryEntryOrderSeconds))
        _liveActivity = State(initialValue: VisitLiveActivity(minimumUpdateInterval: settings.liveActivityMinimumInterval))
        _floorGuide = StateObject(wrappedValue: FloorWithoutPositioningGuide(settings: settings))
        let session = MapStyle.session(
            sdk: venue.sdk,
            // The leg keeps its shape until the arrival; the walked part is translucent (PM review
            // 2026-10-12). No separate trail.
            options: MapStyle.options(routeMarkers: false, settings: settings),
            venueIcons: settings.usesVenueAmenityIcons
        )
        var rules = JourneyRules.visit
        #if DEBUG
        if DebugLaunch.current.visitAutoAdvance { rules.advance = .onDeparture(meters: 5) }
        #endif
        _controller = StateObject(wrappedValue: VisitController(
            session: session, journey: journey, rules: rules, keepsOrder: kind.keepsOrder,
            countsOutOfOrder: kind.countsOutOfOrder,
            managesProgress: options.contains(.progress),
            // Off the route a personalised journey keeps the leg; a curated tour is routed again
            // (PM, Monday, 2026-10-26).
            // With the warning the navigator routes nothing by itself: the warning comes first (PM,
            // Monday "Curated tour: off-route and recalculation", 2026-10-28).
            deviationPolicy: options.contains(.offRoutePrompt) ? .askApp : .automatic,
            settings: settings, persist: persist
        ))
        self.onClose = onClose
        self.onNavigator = onNavigator
    }

    var body: some View {
        presenting(observing(screen))
    }

    /// The map card, the bottom bar, the spinner and the lift or stairs view.
    private var screen: some View {
        GeometryReader { geometry in
            ZStack {
                // Our own test apps show a full-screen background. In List mode it is the Home pastel
                // (RPR's "Pastel" frame, T-2028); Nagarro has `BACKGROUND` off and draws the tour's
                // colour itself.
                if options.contains(.background) { (showsList ? ScreenBackground.hub : ScreenBackground.map).view }
                // The white wash over the list's background (RPR, T-2028). Not gated on `.background`,
                // so Nagarro's colour shows at the washed edges with `BACKGROUND` off.
                if showsList { JourneyListWash().transition(.opacity) }
                if options.contains(.liveActivity) && hasStops {
                    VisitLiveActivityDriver(navigator: controller.navigator, session: controller.session, liveActivity: liveActivity)
                }
                VStack(spacing: 11.5) {
                    mapCard
                    bottomBar
                }
                // The map ignores the safe area. As in the Figma frame 10889:108085: the card starts
                // 3 pt below the status bar, the bar 11.5 pt under the card ends 21 pt into the
                // bottom inset.
                .padding(.top, geometry.safeAreaInsets.top + 3)
                .padding(.bottom, max(geometry.safeAreaInsets.bottom - 21, 4))
                StartingSpinner(navigator: controller.navigator, session: controller.session, timeout: settings.mapLoadingTimeout, hasStops: hasStops)
                if case .changing(let change) = floorGuide.phase {
                    FloorChangeView(change: change)
                        .onTapGesture { floorGuide.showFloor() }
                        .transition(.opacity)
                } else if let ride {
                    FloorChangeView(change: ride, showsNoPositionNote: false)
                        .onTapGesture { withAnimation { self.ride = nil } }
                        .transition(.opacity)
                }
            }
            .ignoresSafeArea()
        }
    }

    /// The glass sheet behind the journey list (RPR, T-2028): a light white, the spec's 18–34 %, over
    /// the wash and the background. It fills the map card, clipped to the card's corners. The wash
    /// already whitens the middle, so over it this tint is light and the colour shows through at the
    /// card's edges. Android draws the same translucent white; the rows add the material glass over it.
    static let listSheetOpacity = 0.26

    /// The map in its glass card, with the list, "Rerouting you…" and the controls over it.
    private var mapCard: some View {
        // No top fade in List mode: the list is cut by a hard edge under the toggle and its sheet fills
        // the card to the top (RPR "List · scrolling", T-2030). The map is hidden there.
        MapGlassFrame(onPullDown: pullDownAction, topFade: showsList ? 0 : CGFloat(settings.mapTopFadeHeight), bottomFade: CGFloat(settings.mapBottomFadeHeight)) {
            ProximiioMapView(session: controller.session)
                // List mode shows the host app's background through the card, not the map (PM, Monday
                // "List view transparency", 2026-11-02; Figma 03.P.03D). The map stays loaded.
                .opacity(showsList ? 0 : 1)
            if showsList {
                VisitStopList(controller: controller, galleries: galleries, galleryNames: galleryNames, groupsByGallery: kind.listsGalleries, places: places, allowsSkip: kind.allowsSkip, isSkipPaused: controller.isPaused && !settings.skipsWhilePaused, showsNumbers: settings.showsStopNumbers, showsIcons: settings.showsStopIcons, skipsAtSwipe: settings.skipsAtSwipe, skipsBothWays: settings.skipsAtSwipeBothWays, onSkip: requestSkip)
                    .background(Palette.white.opacity(Self.listSheetOpacity))
                    .transition(.opacity)
            }
            if showsRerouting {
                // "Rerouting you…" fades the map (PM, Monday "Rerouting calculation view").
                Palette.white.opacity(0.5).transition(.opacity)
                ReroutingCard().transition(.opacity)
            }
        } overlay: {
            cardOverlay
        }
    }

    @ViewBuilder private var bottomBar: some View {
        if options.contains(.bottomBar) {
            // Over the washed list the bar is a subtler white (RPR, T-2028); over the map it stays.
            BottomGlassBar(strength: showsList ? .subtle : .regular) {
                if onClose != nil {
                    Button(action: requestClose) {
                        Image(systemName: "chevron.backward").font(.system(size: 18, weight: .medium))
                    }
                    .buttonStyle(RoundGlassButtonStyle())
                    .accessibilityLabel(Text("Back", bundle: .localized))
                }
            } trailing: {
                if hasStops {
                    Button { withAnimation { mode = showsList ? .map : .list } } label: {
                        Image(systemName: showsList ? "map" : "list.bullet").font(.system(size: 18, weight: .medium))
                    }
                    .buttonStyle(RoundGlassButtonStyle())
                    .accessibilityLabel(showsList ? Text("Map", bundle: .localized) : Text("List", bundle: .localized))
                }
            }
        }
    }

    /// The tasks and the reactions to the journey, the map and the venue data.
    private func observing(_ content: some View) -> some View {
        content
            .animation(.default, value: mode)
            .animation(.easeInOut(duration: 0.2), value: floorGuide.phase)
            .onValueChange(of: floorGuide.phase) { _, _ in floorGuidePhaseChanged() }
            .onValueChange(of: mode) { _, mode in emit(.modeChanged(mode)) }
            .onValueChange(of: accessibility) { _, accessibility in
                Task { await controller.setAccessibility(accessibility) }
            }
            .task {
                controller.onArtworkArrived = { [emit] stop in emit(.artworkArrived(stop)) }
                controller.onArtworkVisited = { [emit] stop, cause in
                    emit(.artworkVisited(stop, cause: cause))
                    // The events of host apps written before 1.41.0.
                    switch cause {
                    case .outOfOrder: emit(.artworkVisitedOutOfOrder(stop))
                    case .app: break
                    default: emit(.artworkReached(stop))
                    }
                }
                floorGuide.onEnter = { [emit, controller] change in
                    // Under the Map / List toggle, beside the map buttons, above the stop card.
                    FloorWithoutPositioningGuide.show(change, on: controller.session, padding: UIEdgeInsets(top: 100, left: 40, bottom: 220, right: 90))
                    emit(.floorWithoutPositioningEntered(level: change.level))
                }
                floorGuide.onLeave = { [emit, controller] change in
                    controller.session.followMyFloor()
                    FieldLog.log("recentre (floor without positioning left) · heading true")
                    controller.session.recentre(withHeading: true)
                    emit(.floorWithoutPositioningLeft(level: change.level))
                }
                // `artworkVisited` reaches the host app before `nextStop` and `journeyFinished`, and
                // a step that orders the stops again gives one `nextStop` (`LegEventGate`).
                var gate = LegEventGate()
                controller.onLegEventsReleased = { [emit] in
                    for event in gate.release() {
                        FieldLog.log("journey event handed on after the visit: \(event)")
                        emit(.journey(event))
                    }
                }
                for await received in controller.navigator.events {
                    // The navigator walks to an artwork visited out of order for a moment.
                    if case .legChanged(let stop, _) = received, stop.id == controller.passingStopID { continue }
                    if controller.isPaused, Self.isRouteDeviation(received) { continue }
                    guard let event = gate.receive(received, isHolding: controller.holdsLegEvents).first else { continue }
                    emit(.journey(event))
                    if case .detourEnded(let stop, _) = event, routedDestination?.placeID == (stop.poiID ?? stop.id) {
                        clearDestination()
                    }
                    // A second "Add a stop" ends the first detour and starts another.
                    if case .detourEnded = event, detourPausesJourney, controller.navigator.detourStop == nil {
                        detourPausesJourney = false
                        setPaused(controller.isPaused)
                    }
                }
            }
            .task {
                // Before `controller.start` below: the host app's streams get the journey's first events.
                onNavigator?(controller.navigator)
                #if DEBUG
                if DebugLaunch.current.visitList { mode = .list }
                if DebugLaunch.current.visitSearch { isShowingAmenities = true }
                #endif
                monitor.start()
                await placeCameraAtLastPosition()
                await loadVenueData()
                await MapStyle.waitForCanvas(of: controller.session)
                applyStopMarkers()
                // No walked legs: the map shows the trail of the current leg only (PM review 2026-10-12).
                mapLayers.attach(to: controller.session)
                refreshMapLayers()
                // A journey without stops shows the map alone; the navigator would report it finished.
                if hasStops {
                    if isPaused.wrappedValue { controller.pause() }
                    await controller.start(accessibility: accessibility)
                    // A journey stored or matched in another language, and iOS 16's new screen
                    // after a change of the app language.
                    await controller.retitle(places: places)
                    // A visitor who opens the journey inside the first artwork's geofence.
                    checkArrival()
                }
                // Starts the heading-up follow once the journey is drawn (PM review 2026-10-12: the
                // map did not turn until "Centre on me"). Without a live position the camera shows
                // the active stop.
                wasLive = hasLivePosition
                if wasLive {
                    showVisitorThenFollow(withHeading: true, reason: "journey started")
                } else {
                    showStopWithoutPosition(reason: "journey started")
                }
                isReady = true
                destinationChanged(destination.wrappedValue)
            }
            .onValueChange(of: destination.wrappedValue) { _, destination in destinationChanged(destination) }
            .onValueChange(of: isPaused.wrappedValue) { _, paused in
                if pausedWrite == paused {
                    pausedWrite = nil
                    return
                }
                pausedWrite = nil
                if paused {
                    controller.pause()
                } else {
                    Task { await resumeAfterHostPause() }
                }
            }
            .task {
                let events = await venue.sdk.geofenceEvents()
                // The stream does not repeat the geofences entered before it started.
                controller.enteredGeofenceIDs = await venue.sdk.enteredGeofenceIds
                // Field log: the SDK's own set, at the start and after each event that changed it.
                let geofenceNames = FieldLog.isEnabled
                    ? Dictionary(await venue.data.geofences().map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
                    : [:]
                var loggedInside: Set<String>?
                if let line = GeofenceInsideLog.line(ids: controller.enteredGeofenceIDs, names: geofenceNames, after: &loggedInside) {
                    FieldLog.log(line)
                }
                // A journey opened inside a gallery gets no entry event for it.
                if currentGallery == nil,
                   let gallery = await venue.data.geofences().first(where: { $0.isGallery && controller.enteredGeofenceIDs.contains($0.id) }) {
                    currentGallery = gallery.name
                    FieldLog.log("journey opened in a gallery: \(gallery.name ?? "-")")
                    refreshMapLayers()
                }
                checkArrival()
                for await event in events {
                    switch event {
                    case .entered(let geofence): controller.enteredGeofenceIDs.insert(geofence.id)
                    case .exited(let geofence, _): controller.enteredGeofenceIDs.remove(geofence.id)
                    default: break
                    }
                    if FieldLog.isEnabled,
                       let line = GeofenceInsideLog.line(ids: await venue.sdk.enteredGeofenceIds, names: geofenceNames, after: &loggedInside) {
                        FieldLog.log(line)
                    }
                    // Artwork geofences lie inside the gallery geofences, so only galleries set the
                    // current gallery.
                    switch event {
                    case .entered(let geofence) where geofence.isGallery:
                        currentGallery = geofence.name
                        refreshMapLayers()
                    case .exited(let geofence, _) where geofence.isGallery:
                        if currentGallery == geofence.name {
                            currentGallery = nil
                        }
                    case .entered(let geofence) where geofence.isArtwork:
                        controller.artworkGeofenceEntered(remoteID: geofence.remoteId)
                    default: break
                    }
                }
            }
            .onValueChange(of: amenityOnMap) { _, place in show(amenity: place) }
            // Field log only. Camera diagnostics for the map library: why the heading-up follow does not start on a
            // device (PM review 2026-10-12).
            .onReceive(controller.session.$cameraMode) { mode in
                FieldLog.log("camera mode \(mode) · ready \(controller.session.isCameraReady) · heading available \(CLLocationManager.headingAvailable())")
            }
            .task {
                guard FieldLog.isEnabled else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1))
                    let navigator = controller.navigator
                    let position = controller.session.position
                    let guidance = navigator.guidance
                    let stop = navigator.activeStop
                    // Typed: as a `CVarArg` argument, `optional ?? -1` is an Int when the optional is nil,
                    // which does not match `%.1f`.
                    let accuracy: Double = position?.horizontalAccuracy ?? -1
                    let remaining: Double = guidance?.remainingMeters ?? -1
                    let dwell: Double = guidance?.arrivalProgress ?? 0
                    let offRoute: Double = guidance?.offRouteMeters ?? -1
                    FieldLog.log(String(
                        format: "guidance stop %@ L%@ · visitor L%@ acc %.1f · remaining %.1f arrived %@ dwell %.2f offRoute %@ (%.1f m) · gallery %@",
                        stop?.title ?? "-", stop?.floor.map { String(Int($0.level.rounded())) } ?? "-",
                        position?.floor.map { String(Int($0.level.rounded())) } ?? "-", accuracy,
                        remaining, String(navigator.hasArrived), dwell,
                        String(guidance?.isOffRoute ?? false), offRoute, currentGallery ?? "-"
                    ))
                }
            }
            .task {
                guard FieldLog.isEnabled else { return }
                for await event in controller.navigator.events {
                    let overview = controller.navigator.overview
                    FieldLog.log("journey event: \(event) · active \(controller.navigator.activeStop?.title ?? "none") · unreachable \(overview.unreachableStopIDs.count)")
                }
            }
            .task {
                // Ambiguity is checked every few seconds, not on every position.
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(4))
                    evaluateAmbiguity()
                }
            }
            .onValueChange(of: controller.navigator.isFinished) { _, isFinished in
                if isFinished && options.contains(.journeyComplete) { isShowingWrapUp = true }
            }
            .onValueChange(of: incoming) { _, incoming in
                guard let incoming else { return }
                Task { await controller.apply(incoming.journey) }
            }
            .fullScreenCover(isPresented: $isShowingWrapUp, onDismiss: leaveIfAsked) {
                JourneyCompleteView(venue: venue) {
                    controller.end()
                    leave(dismissing: { isShowingWrapUp = false })
                }
            }
    }

    /// The rest of the reactions, the sheets and the prompts.
    private func presenting(_ content: some View) -> some View {
        content
            .sheet(isPresented: $isConfirmingExit, onDismiss: leaveIfAsked) {
                let stops = controller.navigator.journey.stops.filter { $0.state != .skipped }
                ExitConfirmationSheet(
                    visited: stops.filter { $0.state == .done }.count,
                    total: stops.count,
                    onLeave: {
                        emit(.exitConfirmed)
                        leave(dismissing: { isConfirmingExit = false })
                    },
                    onCarryOn: {
                        isConfirmingExit = false
                        emit(.exitCancelled)
                    }
                )
            }
            .sheet(item: $lowConfidenceStop) { stop in
                LowConfidencePrompt(stop: stop.title) {
                    answeredAmbiguity["low"] = .now
                    lowConfidenceStop = nil
                } onNotHere: {
                    answeredAmbiguity["low"] = .now
                    lowConfidenceStop = nil
                }
            }
            .onDisappear {
                monitor.stop()
                liveActivity.end()
                startZoomFollow?.cancel()
            }
            // No tracking or wristband alerts: the host app handles the wristband states
            // (PM 2026-10-15).
            .onValueChange(of: monitor.health) { _, health in
                emit(.trackingChanged(health))
                applyPositionStyle(for: health)
                livenessChanged()
            }
            .onValueChange(of: controller.session.position == nil) { _, hasNoPosition in
                // During the journey `livenessChanged` shows the visitor.
                guard !hasNoPosition, hasLivePosition, !(isReady && hasStops) else { return }
                endStopWithoutPosition()
                showVisitorThenFollow(reason: "first position")
            }
            .followsVisitorFloor(controller.session, venue: venue, isPaused: floorGuide.isActive || rideFloor != nil)
            .onValueChange(of: ride) { shown, now in
                if now == nil, let shown { holdFloor(of: shown) }
            }
            .onReceive(controller.session.$guidance) { _ in
                Task { @MainActor in
                    refreshConnector()
                    refreshLevelChanger()
                    let session = controller.session
                    let navigator = controller.navigator
                    floorGuide.update(
                        coordinate: session.position?.coordinate, level: session.position?.floor?.level,
                        markers: session.routeRenderer?.geometry?.markers ?? [],
                        destinationID: navigator.detourStop?.id ?? navigator.activeStop?.id
                    )
                    checkRide()
                }
            }
            // The session updates the guidance after the position on every fix; a fix without guidance
            // is checked on the position. The map publishes guidance only on a leg with a route, so the
            // arrival is checked on the position (field test 2026-10-19).
            .onReceive(controller.session.$position) { position in
                checkStopNearby(position: position, guidance: controller.navigator.guidance)
                if let position { controller.positionArrived(position.coordinate.proximiio) }
                // `$position` publishes before the session stores the fix.
                Task { @MainActor in
                    checkArrival()
                    controller.checkCloserArtwork()
                    controller.checkGalleryEntry()
                    controller.checkWrongFloor(isFloorGuideActive: floorGuide.isActive)
                    updateVisitorGallery(controller.session.position)
                    releaseRideFloor(controller.session.position)
                    if let fix = controller.session.position { floorGuide.positionReceived(at: fix.timestamp) }
                    livenessChanged()
                }
            }
            .onReceive(controller.navigator.$guidance) { guidance in
                checkStopNearby(position: controller.session.position, guidance: guidance)
                controller.checkGalleryRoute(guidance, isFloorGuideActive: floorGuide.isActive)
                controller.checkNearestArtworkInGallery(guidance, isFloorGuideActive: floorGuide.isActive)
                controller.checkOpenAreaOrder(guidance, isFloorGuideActive: floorGuide.isActive)
                controller.checkLegDeviation(guidance, isFloorGuideActive: floorGuide.isActive)
            }
            .onValueChange(of: controller.navigator.activeStop?.id) { _, _ in
                checkStopNearby(position: controller.session.position, guidance: controller.navigator.guidance)
                checkArrival()
                applyStopMarkers()
            }
            // A resumed journey reports the gallery ahead again (PM, Monday "Sending entered geofences &
            // approaching gallery at start", 2026-11-10).
            .onValueChange(of: controller.isPaused) { _, paused in
                guard !paused else { return }
                galleryNearby.reset()
                checkGalleryNearby(position: controller.session.position)
            }
            .onValueChange(of: controller.navigator.journey) { _, journey in controller.persist(journey) }
            .onReceive(venue.data.$version.dropFirst()) { _ in
                let routeNetworkChanged = venue.data.changedKinds.contains(.features)
                Task {
                    await loadVenueData()
                    refreshMapLayers()
                    let withoutPlace = await controller.venueChanged(places: places, galleries: galleries, routeNetworkChanged: routeNetworkChanged)
                    for stop in withoutPlace {
                        emit(.stopPlaceDeleted(stop))
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: AppLanguage.didChange)) { _ in
                // iOS 16 builds the screen again (`appLanguage()`); its start reads the places.
                guard #available(iOS 17, *) else { return }
                Task {
                    await loadVenueData()
                    refreshMapLayers()
                    if isReady, hasStops { await controller.retitle(places: places) }
                }
            }
            .onReceive(controller.navigator.$journey) { _ in
                Task { @MainActor in
                    refreshMapLayers()
                    refreshLevelChanger()
                    applyStopMarkers()
                }
            }
            .onValueChange(of: controller.galleryAhead) { _, gallery in galleryAheadChanged(gallery) }
            .onReceive(controller.session.$selectedFloor) { _ in
                Task { @MainActor in
                    refreshMapLayers()
                    refreshConnector()
                    refreshLevelChanger()
                }
            }
            .sheet(item: $stopToSkip) { stop in
                SkipConfirmation(stop: stop) {
                    stopToSkip = nil
                    // Without `.progress` the host app skips the stop.
                    if options.contains(.progress) { Task { await controller.skip(stopID: stop.id) } }
                    emit(.stopSkipped(stop))
                } onKeep: {
                    stopToSkip = nil
                    emit(.skipCancelled(stop))
                }
            }
            .sheet(isPresented: $isShowingSkipPaused) {
                SkipPausedNotice { isShowingSkipPaused = false }
            }
            .task(id: controller.isRerouting) { await followRerouting() }
            .task { await MapDiagnostics.follow(controller.session, name: "journey") }
            .task(id: settings.followsAgainAfterSeconds) { await followAgainAfterIdle() }
    }

    /// "Rerouting you…" after 0.5 s of routing; hidden when the routing ends.
    private func followRerouting() async {
        guard controller.isRerouting else {
            withAnimation(.easeInOut(duration: 0.2)) { showsRerouting = false }
            return
        }
        try? await Task.sleep(for: .milliseconds(500))
        guard !Task.isCancelled, controller.isRerouting else { return }
        withAnimation(.easeInOut(duration: 0.2)) { showsRerouting = true }
    }

    /// The grey dot while a privacy zone holds it (`MapStyle.heldPosition(_:opacity:)`).
    private func applyPositionStyle(for health: TrackingHealth) {
        let position = MapStyle.options(routeMarkers: false, settings: settings).position
        controller.session.options.position = health == TrackingHealth.privacyZone ? MapStyle.heldPosition(position, opacity: settings.positionWithoutFixesOpacity) : position
    }

    /// A drag down on the handle of the map card: Back, with the bottom bar and `onClose`.
    private var pullDownAction: (() -> Void)? {
        guard options.contains(.bottomBar), onClose != nil else { return nil }
        return { requestClose() }
    }

    /// "Looks like you've left your route" on the stop card's place, unless another card is up.
    private var showsOffRouteCard: Bool {
        options.contains(.offRoutePrompt) && controller.isOffRoute && hasStops && !floorGuide.isActive
    }

    /// The zoom of "Centre on me" and of the follow: `GADSettings.galleryFollowZoom` inside a gallery,
    /// else `followZoom` (operator, K-39, 2026-11-19). A camera that follows the visitor zooms to it; one
    /// the visitor moved stays. "Inside a gallery" is the gallery outline that holds the position, the
    /// signal of the gallery fills, so the zoom and the fills change on the same fix. The geofence
    /// events came up to `geofenceExitDelay` later (PM, on site, 2026-11-19).
    private func applyFollowZoom() {
        let zoom = Self.followZoom(inGallery: visitorGalleryID != nil, kind: kind, settings: settings)
        guard controller.session.options.recentreZoom != zoom else { return }
        controller.session.options.recentreZoom = zoom
        // Both follow modes: the journey map follows with the heading by default, and the zoom of
        // a gallery never applied there before 1.56.0.
        if controller.session.cameraMode == .follow || controller.session.cameraMode == .followWithHeading, !floorGuide.isActive {
            FieldLog.log("follow zoom \(zoom) · in a gallery \(galleries.first { $0.id == visitorGalleryID }?.name ?? "-")")
            controller.session.recentre(zoom: zoom)
        }
    }

    /// Pure; covered by tests.
    static func followZoom(inGallery: Bool, kind: JourneyKind, settings: GADSettings) -> Double {
        guard inGallery, let zoom = settings.galleryFollowZoom else { return settings.followZoom }
        return zoom
    }

    /// Arrival at an artwork, out of order and gallery first. On a floor without positioning the
    /// fixes come from the floor the visitor left, so nothing is checked.
    private func checkArrival() {
        guard !floorGuide.isActive else { return }
        controller.checkArtworkGeofences()
        controller.checkGalleryFirst()
    }

    /// Places, artwork areas, galleries and level changers, at the start and after a change of the
    /// venue data.
    private func loadVenueData() async {
        let features = await venue.data.features()
        let amenities = await venue.data.amenities()
        allPlaces = VenuePlace.all(in: features, amenities: amenities)
        places = VenuePlace.withoutGalleryEntrances(allPlaces, amenityID: settings.galleryEntranceAmenityID)
        let scale = UIScreen.main.scale
        amenityIcons = Dictionary(amenities.compactMap { amenity in amenity.icon.flatMap { AmenityIcon.rasterImage($0, scale: scale) }.map { (amenity.id, $0) } },
                                  uniquingKeysWith: { first, _ in first })
        let levelChangers = LevelChangerPlace.all(in: features)
        let usedAmenities = Set(allPlaces.compactMap(\.amenityID) + levelChangers.compactMap(\.amenityID))
        VenueTitles.update(amenities: amenities, used: usedAmenities, enabled: settings.usesVenueAmenityTitles,
                           untaggedLanguage: settings.venueDataLanguage)
        if VenueGlyphs.update(amenities: amenities, used: usedAmenities, icons: amenityIcons, enabled: settings.usesVenueAmenityIcons) {
            mapLayers.kindGlyphsChanged()
        }
        searchShortcuts = AmenityListing.search(amenities).searchShortcuts(places: places, amenities: amenities, icons: amenityIcons)
        controller.artworkRemoteIDs = Dictionary(
            places.compactMap { place in place.remoteID.map { (place.id, $0) } },
            uniquingKeysWith: { first, _ in first }
        )
        // The journey map shows artworks only as the numbered stop markers. Amenities,
        // galleries and level changers stay (PM review 2026-10-12). `mapLayers` draws the
        // level changers on every floor they serve.
        levelChangerPlaces = levelChangers
        mapLayers.updateLevelChangers(levelChangers, amenityIcons: LevelChangerPlace.amenityIcons(of: amenities, icons: amenityIcons))
        mapLayers.updateCones(VenueCone.all(in: features))
        hiddenFeatureIDs = Set(places.filter(\.isArtwork).map(\.id) + levelChangers.map(\.id))
            .union(VenuePlace.galleryEntranceIDs(in: allPlaces, amenityID: settings.galleryEntranceAmenityID))
        let geofences = await venue.data.geofences()
        controller.artworkAreas = VisitController.artworkAreas(of: geofences)
        let destinations = Gallery.destinations(geofences: geofences, places: places, features: features)
        galleryDestinations = Array(destinations.values)
        let amenityTitles = Dictionary(amenities.compactMap { amenity in amenity.title.map { (amenity.id, $0) } }, uniquingKeysWith: { first, _ in first })
        galleryLabelShapes = Self.galleryLabelShapes(of: galleryDestinations, places: allPlaces, amenityTitles: amenityTitles)
        let untyped = galleryDestinations.filter { galleryLabelShapes[$0.placeID] == nil }.map(\.gallery.name).sorted()
        if !untyped.isEmpty { FieldLog.log("gallery labels: no type, drawn as a pill · \(untyped.joined(separator: ", "))") }
        let rectangles = galleryDestinations.filter { galleryLabelShapes[$0.placeID] == .rectangle }.map(\.gallery.name).sorted()
        FieldLog.log("gallery labels: rectangle (thematic) · \(rectangles.joined(separator: ", "))")
        applyHiddenFeatures()
        controller.setGalleryFirst(isEnabled: kind.guidesToGalleryFirst, places: places, destinations: destinations)
        galleries = await Gallery.load(from: venue.sdk, features: features, geofences: geofences, places: places)
        galleryNames = Gallery.names(places: places)
        FieldLog.log("galleries: \(galleries.map { "\($0.name) L\(Int($0.level))" }.joined(separator: ", ")) · \(galleryNames.count) named by id · \(destinations.count) for gallery first")
    }

    // MARK: Map layers

    /// The amenity picked in the menu while its card or route is on screen.
    private var amenityOnMap: VenuePlace? {
        selectedAmenity ?? routedAmenity
    }

    /// Highlights `place` and shows it with the visitor (`PlaceFraming`); `nil` removes the highlight.
    private func show(amenity place: VenuePlace?) {
        mapLayers.updateHighlight(JourneyMapLayers.highlight(of: place))
        guard let place else { return }
        // Under the Map / List toggle, beside the map buttons, above the place card.
        PlaceFraming.show(place, on: controller.session, padding: UIEdgeInsets(top: 100, left: 40, bottom: 220, right: 90),
                          minimumMeters: settings.amenityFramingMinimumMeters)
    }

    /// The leg now ends at `gallery`, or at the artwork for `nil` (gallery first).
    private func galleryAheadChanged(_ gallery: GalleryDestination?) {
        refreshMapLayers()
        applyHiddenFeatures()
        applyStopMarkers()
        FieldLog.log("gallery first: \(gallery.map { "route ends at \($0.gallery.name)" } ?? "route ends at the artwork")")
    }

    /// The features the map does not draw: the artworks, level changers and gallery entrances
    /// (`hiddenFeatureIDs`) and
    /// the galleries' POIs, whose names `galleryMarkers` draws.
    private func applyHiddenFeatures() {
        var hidden = hiddenFeatureIDs
        hidden.formUnion(galleryDestinations.map(\.placeID))
        if let gallery = controller.galleryAhead { hidden.insert(gallery.placeID) }
        if controller.session.hiddenFeatureIDs != hidden { controller.session.hiddenFeatureIDs = hidden }
    }

    /// The galleries whose artworks of the journey are all visited or skipped, at least one visited
    /// (the customer, Monday "Visited gallery visualization", 2026-10-28), once the visitor is out of
    /// them (PM, 2026-10-29).
    private var visitedGalleryIDs: Set<String> {
        let stops = controller.navigator.journey.stops.filter { $0.kind != .detour }.map { stop in
            (gallery: Gallery.containing(stop.coordinate.proximiio, level: stop.floor?.level, in: galleries)?.id, state: stop.state)
        }
        return Self.visitedGalleries(stops.compactMap { stop in stop.gallery.map { ($0, stop.state) } }, visitorGallery: visitorGalleryID)
    }

    /// The galleries of `stops` whose stops are all done or skipped, at least one done, except
    /// `visitorGallery`. Pure; covered by tests.
    static func visitedGalleries(_ stops: [(gallery: String, state: JourneyStop.State)], visitorGallery: String?) -> Set<String> {
        Set(Dictionary(grouping: stops, by: \.gallery).compactMap { gallery, stops in
            let states = stops.map(\.state)
            guard gallery != visitorGallery else { return nil }
            return states.allSatisfy { $0 == .done || $0 == .skipped } && states.contains(.done) ? gallery : nil
        })
    }

    /// The gallery of the active stop, unless the visitor is in it.
    private var activeStopGallery: Gallery? {
        let gallery = controller.navigator.activeStop.flatMap { Gallery.containing($0.coordinate.proximiio, level: $0.floor?.level, in: galleries) }
        return gallery?.id == visitorGalleryID ? nil : gallery
    }

    /// The fill of a gallery on the journey map: none for the gallery the visitor is in, so its
    /// artworks and furniture show, else destination, visited or the standard gallery colour. Pure;
    /// covered by tests.
    static func fillStyle(of gallery: String, destination: String?, visited: Set<String>, visitorGallery: String?) -> JourneyMapLayers.GalleryFill.Style? {
        if gallery == visitorGallery { return nil }
        if gallery == destination { return .destination }
        return visited.contains(gallery) ? .visited : .standard
    }

    /// Each gallery's name at its POI, but not the gallery the visitor is in (PM, Monday "Navigation
    /// to a gallery", 2026-10-26): the gallery the leg ends at is the destination, a visited gallery is
    /// visited. A curated tour shows them as a personalised journey does (PM, Monday "Gallery numbers
    /// in gallery navigation", 2026-10-29).
    private var galleryMarkers: [JourneyMapLayers.GalleryMarker] {
        let visited = galleries.filter { visitedGalleryIDs.contains($0.id) }
        let ahead = controller.galleryAhead?.placeID
        let destinationGallery = ahead == nil ? activeStopGallery : nil
        return galleryDestinations.filter { $0.placeID != visitorGalleryPlaceID }.map { destination in
            let isGallery = { (gallery: Gallery) in
                gallery.id == destination.shown.id || gallery.contains(destination.entry, level: destination.gallery.level)
            }
            let isDestination = destination.placeID == ahead || destinationGallery.map(isGallery) == true
            let style: JourneyMapLayers.GalleryMarker.Style = isDestination ? .destination : visited.contains(where: isGallery) ? .visited : .standard
            let shape = settings.shapesGalleryLabelsByType ? galleryLabelShapes[destination.placeID] ?? .pill : .pill
            return JourneyMapLayers.GalleryMarker(coordinate: destination.entry, level: destination.gallery.level,
                                                  name: destination.gallery.name, style: style, shape: shape)
        }
    }

    /// The label shape of each gallery with a known type, by the id of the gallery's POI: the type
    /// is the title of the POI's amenity. Pure; covered by tests.
    static func galleryLabelShapes(of destinations: [GalleryDestination], places: [VenuePlace],
                                   amenityTitles titles: [String: String]) -> [String: JourneyMapLayers.GalleryMarker.Shape] {
        let amenityIDs = Dictionary(places.compactMap { place in place.amenityID.map { (place.id, $0) } }, uniquingKeysWith: { first, _ in first })
        return Dictionary(destinations.compactMap { destination in
            JourneyMapLayers.GalleryMarker.Shape.of(category: amenityIDs[destination.placeID].flatMap { titles[$0] }).map { (destination.placeID, $0) }
        }, uniquingKeysWith: { first, _ in first })
    }

    /// The numbered stop markers. With gallery first they are hidden while the leg ends at a
    /// gallery, and while the visitor is outside every gallery and the active artwork is in one
    /// (PM, Monday "Navigation to a gallery", 2026-10-26 and 2026-10-27). The marker of an artwork in
    /// a gallery shows only while the visitor is in that gallery, in every state (PM, Monday "Gallery
    /// numbers in gallery navigation", 2026-10-29 and 2026-10-30). In the visitor's gallery the marker
    /// of a visited artwork also shows while the leg ends at a gallery (Figma "In-Gallery Map":
    /// "Gallery 2 finished"; operator, 2026-11-17, after the PM's "visited artworks disappear").
    ///
    /// An artwork without a numbered marker shows as a dot (`stopDots`, `GADSettings.showsStopDots`).
    private func applyStopMarkers() {
        let showsNumbers = Self.showsArtworkMarkers(
            guidesToGalleryFirst: kind.guidesToGalleryFirst && !galleryDestinations.isEmpty,
            hasGalleryAhead: controller.galleryAhead != nil,
            isInGallery: visitorGalleryPlaceID != nil,
            isActiveStopInGallery: controller.navigator.activeStop?.group != nil
        )
        var style = showsNumbers ? MapStyle.journeyStops : MapStyle.journeyStopsHidden
        if !settings.groupsStopMarkers { style.groupsOverlapping = false }
        if !settings.showsStopNumbers { style = MapStyle.withoutNumbers(style) }
        let stops = controller.navigator.journey.stops
        style.hiddenStopIDs = Self.stopsOutsideTheVisitorsGallery(stops, visitorGallery: visitorGalleryID)
        if controller.session.journeyStopMarkerStyle != style { controller.session.journeyStopMarkerStyle = style }
        mapLayers.updateStopDots(settings.showsStopDots
            ? Self.stopDots(stops, hiddenStopIDs: style.hiddenStopIDs, showsNumbers: showsNumbers) : [])
        mapLayers.updateStopIcons(settings.showsStopIcons && !settings.showsStopNumbers
            ? Self.stopIcons(stops, hiddenStopIDs: style.hiddenStopIDs, showsMarkers: showsNumbers) : [])
    }

    /// The pins in the artworks' markers (`GADSettings.showsStopIcons`): one for each marker the map
    /// draws. With `showsMarkers` false (`MapStyle.journeyStopsHidden`) only the visited artworks
    /// have a marker. A skipped artwork, an artwork in `hiddenStopIDs`, a detour and a stop without a
    /// floor have none. Pure; covered by tests.
    static func stopIcons(_ stops: [JourneyStop], hiddenStopIDs: Set<String>, showsMarkers: Bool) -> [JourneyMapLayers.StopIcon] {
        stops.compactMap { stop in
            guard stop.kind != .detour, stop.state != .skipped, !hiddenStopIDs.contains(stop.id),
                  showsMarkers || stop.state == .done, let level = stop.floor?.level else { return nil }
            let isCurrent = stop.state == .active || stop.state == .reached
            return JourneyMapLayers.StopIcon(coordinate: stop.coordinate.proximiio, level: level, isCurrent: isCurrent)
        }
    }

    /// The dots of the artworks that have no numbered marker: every artwork while the numbers are
    /// hidden (`showsNumbers` false), else the artworks in `hiddenStopIDs` and the skipped ones. A
    /// visited artwork has none: its marker always shows.
    /// A detour and a stop without a floor have none. Nagarro reported the artworks as disappearing
    /// from the map (PM, Monday "Artwork icons disappearing from the map" and "Numbers diappearing",
    /// 2026-11-15). Pure; covered by tests.
    static func stopDots(_ stops: [JourneyStop], hiddenStopIDs: Set<String>, showsNumbers: Bool) -> [JourneyMapLayers.StopDot] {
        stops.compactMap { stop in
            guard stop.kind != .detour, stop.state != .done, let level = stop.floor?.level,
                  !showsNumbers || hiddenStopIDs.contains(stop.id) || stop.state == .skipped else { return nil }
            let style: JourneyMapLayers.StopDot.Style = switch stop.state {
            case .pending: .pending
            case .active, .reached: .active
            case .done: .visited
            case .skipped: .skipped
            @unknown default: .pending
            }
            return JourneyMapLayers.StopDot(coordinate: stop.coordinate.proximiio, level: level, style: style)
        }
    }

    /// The artwork stops in a gallery (`JourneyStop.group`) other than `visitorGallery`, in every
    /// state. Artworks outside every gallery and detours stay. Pure; covered by tests.
    static func stopsOutsideTheVisitorsGallery(_ stops: [JourneyStop], visitorGallery: String?) -> Set<String> {
        Set(stops.compactMap { stop in
            guard stop.kind != .detour, let gallery = stop.group, gallery != visitorGallery else { return nil }
            return stop.id
        })
    }

    /// The navigator's reports of leaving and rejoining the route, which a paused journey does not
    /// pass on. Pure; covered by tests.
    static func isRouteDeviation(_ event: JourneyEvent) -> Bool {
        switch event {
        case .leftRoute, .farFromRoute, .offRouteTooLong, .returnedToRoute: true
        default: false
        }
    }

    /// Whether the artworks' markers show. Pure; covered by tests.
    static func showsArtworkMarkers(guidesToGalleryFirst: Bool, hasGalleryAhead: Bool, isInGallery: Bool, isActiveStopInGallery: Bool) -> Bool {
        guard guidesToGalleryFirst else { return true }
        return !hasGalleryAhead && (isInGallery || !isActiveStopInGallery)
    }

    /// Finds the gallery the visitor is in, on every fix.
    private func updateVisitorGallery(_ position: VenuePosition?) {
        let placeID = position.flatMap { position in
            galleryDestinations.first { $0.gallery.contains(position.coordinate.proximiio, level: position.floor?.level) }?.placeID
        }
        let galleryID = position.flatMap {
            Gallery.ofVisitor(at: $0.coordinate.proximiio, level: $0.floor?.level, in: galleries,
                              destinations: galleryDestinations, current: visitorGalleryID)?.id
        }
        guard placeID != visitorGalleryPlaceID || galleryID != visitorGalleryID else { return }
        let galleryChanged = galleryID != visitorGalleryID
        visitorGalleryPlaceID = placeID
        visitorGalleryID = galleryID
        refreshMapLayers()
        applyStopMarkers()
        applyFollowZoom()
        if galleryChanged { followAgainAtGalleryChange() }
    }

    /// The visitor entered or left a gallery: a camera a gesture left free follows them again, on
    /// their floor (`GADSettings.followsAgainAtGalleryChange`; PM, Monday "map doesn't follow user",
    /// 2026-11-20: testers touched the map by accident and it stood still from then on). Not while
    /// the journey is paused, on a floor without positioning or during the start zoom.
    private func followAgainAtGalleryChange() {
        let mode = controller.session.cameraMode
        guard Self.followsAgain(settings: settings, isFollowing: mode == .follow || mode == .followWithHeading,
                                isPaused: controller.isPaused, isFloorGuideActive: floorGuide.isActive,
                                hasPosition: controller.session.position != nil),
              startZoomFollow == nil
        else { return }
        controller.session.followMyFloor()
        recentre(reason: visitorGalleryID == nil ? "gallery left" : "gallery entered")
    }

    /// Reads the camera every `FollowAfterIdle.interval` and follows the visitor again when a gesture
    /// left the camera free and it has been still for `GADSettings.followsAgainAfterSeconds`.
    private func followAgainAfterIdle() async {
        let seconds = settings.followsAgainAfterSeconds
        guard seconds > 0 else { return }
        var idle = FollowAfterIdle()
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(FollowAfterIdle.interval))
            let session = controller.session
            let camera = session.camera.center.flatMap { centre in
                session.camera.zoomLevel.map { zoom in
                    FollowAfterIdle.Camera(latitude: centre.latitude, longitude: centre.longitude, zoom: zoom,
                                           direction: session.camera.direction ?? 0)
                }
            }
            let isAllowed = Self.followsAgainAfterIdle(
                isPaused: controller.isPaused, isFloorGuideActive: floorGuide.isActive, isStartZoomPending: startZoomFollow != nil,
                showsPlace: selectedAmenity != nil || isShowingAmenities || showsStopWithoutPosition || showsList,
                visitorLevel: session.position?.floor?.level, shownLevel: session.selectedFloor.level)
            guard idle.reading(camera, isFree: session.cameraMode == .free, isAllowed: isAllowed, seconds: seconds,
                               now: ProcessInfo.processInfo.systemUptime) else { continue }
            session.followMyFloor()
            recentre(reason: "camera still for \(seconds) s")
        }
    }

    /// Whether a still, free camera may take the follow again: the journey is not paused, the lift
    /// or stairs view and the start zoom are not running, the map shows no place the visitor picked
    /// and no list, and the map shows the visitor's floor. Without a position it may not. Pure;
    /// covered by tests.
    static func followsAgainAfterIdle(isPaused: Bool, isFloorGuideActive: Bool, isStartZoomPending: Bool, showsPlace: Bool,
                                      visitorLevel: Double?, shownLevel: Double) -> Bool {
        guard !isPaused, !isFloorGuideActive, !isStartZoomPending, !showsPlace, let visitorLevel else { return false }
        return VenueLevel.same(visitorLevel, shownLevel)
    }

    /// Whether a gallery change takes the follow again: the setting is on, the camera does not
    /// follow, the journey is not paused, the floor guide is not shown and a position exists. Pure;
    /// covered by tests.
    static func followsAgain(settings: GADSettings, isFollowing: Bool, isPaused: Bool, isFloorGuideActive: Bool, hasPosition: Bool) -> Bool {
        settings.followsAgainAtGalleryChange && !isFollowing && !isPaused && !isFloorGuideActive && hasPosition
    }

    /// Shows the lift or stairs view for `GADSettings.levelChangeViewSeconds` when the visitor reaches
    /// the lift or stairs of the route's next level change. A ride to a floor without positioning is
    /// the floor guide's (`FloorWithoutPositioningGuide`).
    private func checkRide() {
        let session = controller.session
        guard ride == nil, !floorGuide.isActive, let position = session.position,
              let change = FloorWithoutPositioningGuide.reachedRide(
                  coordinate: position.coordinate, level: position.floor?.level,
                  markers: session.routeRenderer?.geometry?.markers ?? [], settings: settings
              ),
              !settings.levelsWithoutPositioning.contains(change.level),
              shownRides.insert("\(change.coordinate.latitude),\(change.coordinate.longitude),\(change.from),\(change.level)").inserted
        else { return }
        FieldLog.log("ride: at the \(change.featureType) to L\(change.level)")
        withAnimation { ride = change }
        let seconds = settings.levelChangeViewSeconds
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            if ride == change { withAnimation { ride = nil } }
        }
    }

    /// After the lift or stairs view the map shows the floor the ride ends on, and keeps it while the
    /// visitor's fixes are still on the ride's floor near the lift or stairs (PM, Monday
    /// "Elevator/Staircase animation", 2026-10-28). The lifts and stairs are privacy zones: during
    /// the ride the dot is hidden.
    private func holdFloor(of change: FloorWithoutPositioningGuide.Change) {
        rideFloor = change
        controller.session.select(floor: FloorKey(level: Double(change.level)))
        FieldLog.log("ride: map shows L\(change.level) until a fix off L\(change.from) or \(Int(settings.rideFloorHoldMeters)) m from the \(change.featureType)")
    }

    /// Follows the visitor's floor again after `holdFloor(of:)` on a fix that ends it.
    private func releaseRideFloor(_ position: VenuePosition?) {
        guard let change = rideFloor, let position,
              FloorWithoutPositioningGuide.releasesRideFloor(change, coordinate: position.coordinate, level: position.floor?.level,
                                                             meters: settings.rideFloorHoldMeters)
        else { return }
        rideFloor = nil
        FieldLog.log("ride: map follows the visitor again, fix on L\(position.floor.map { "\(Int($0.level))" } ?? "?")")
        controller.session.followMyFloor()
    }

    /// Reports `stopNearby` once per stop. At a reached artwork the guidance is the leg to the next
    /// stop, so the distance is the straight line.
    private func checkStopNearby(position: VenuePosition?, guidance: RouteGuidance?) {
        let navigator = controller.navigator
        if let stop = stopNearby.update(position: position, stop: navigator.activeStop, guidance: navigator.hasArrived ? nil : guidance) {
            emit(.stopNearby(stop))
        }
        checkGalleryNearby(position: position)
    }

    /// Reports `galleryNearby` for the gallery of the active stop. A paused journey and a detour
    /// report none; the resume reports the gallery again (`galleryNearby.reset()`).
    private func checkGalleryNearby(position: VenuePosition?) {
        guard !controller.isPaused, controller.navigator.detourStop == nil else { return }
        let openStops = controller.navigator.journey.stops.filter { $0.kind != .detour && $0.state == .pending }
        if let stop = galleryNearby.update(position: position, stop: controller.navigator.activeStop, places: allPlaces,
                                           outlines: galleryDestinations, openStops: openStops) {
            emit(.galleryNearby(stop))
        }
    }

    /// Stop markers and gallery fills for the current journey and floor.
    private func refreshMapLayers() {
        let visited = visitedGalleryIDs
        // Gallery first: the outline of the gallery geofence the leg ends at, in place of the
        // outline that holds the artwork. The gallery the visitor is in has no fill: the venue's own
        // gallery colour, under the artworks and furniture, with the artwork numbers (PM, Monday
        // "Navigation to a gallery", 2026-10-28).
        let galleryAhead = controller.galleryAhead
        let destination = galleryAhead?.shown.id ?? activeStopGallery?.id
        var fills = galleries.compactMap { gallery in
            Self.fillStyle(of: gallery.id, destination: destination, visited: visited, visitorGallery: visitorGalleryID)
                .map { JourneyMapLayers.GalleryFill(gallery: gallery, style: $0) }
        }
        if let galleryAhead, !galleries.contains(where: { $0.id == galleryAhead.shown.id }) {
            fills.append(.init(gallery: galleryAhead.shown, style: .destination))
        }
        let line = "gallery fills: visitor in \(galleries.first { $0.id == visitorGalleryID }?.name ?? "none") · destination "
            + "\(fills.first { $0.style == .destination }?.gallery.name ?? "none") · \(fills.filter { $0.style == .visited }.count) visited · "
            + "\(fills.filter { $0.style == .standard }.count) standard"
        if line != galleryFillLine {
            galleryFillLine = line
            FieldLog.log(line)
        }
        mapLayers.update(fills: fills, level: controller.session.selectedFloor.level)
        mapLayers.updateGalleryMarkers(galleryMarkers)
        applyHiddenFeatures()
    }

    /// The line from the visitor to the start of the route ahead, on the visitor's floor only.
    /// The session updates the guidance on every fix, after the position. Within
    /// `connectorEndMeters` of the route's end there is no line: it would lead straight to the
    /// stop, through walls (PM review 2026-10-12). Off without `GADSettings.connectsRouteToPosition`.
    private func refreshConnector() {
        let session = controller.session
        guard settings.connectsRouteToPosition, let guidance = session.guidance, !guidance.hasArrived,
              guidance.remainingMeters >= Self.connectorEndMeters,
              let start = guidance.progress.point,
              let position = session.position,
              position.floor.map({ VenueLevel.same($0.level, session.selectedFloor.level) }) ?? true,
              Self.connectsRoute(
                meters: CLLocation(latitude: position.coordinate.latitude, longitude: position.coordinate.longitude)
                    .distance(from: CLLocation(latitude: start.latitude, longitude: start.longitude)),
                settings: settings)
        else {
            mapLayers.updateConnector(from: nil, to: nil)
            return
        }
        mapLayers.updateConnector(from: position.coordinate.proximiio, to: start.proximiio)
    }

    /// The lift or stairs of the route's next level change from the shown floor (PM 2026-10-15,
    /// "Level changer highlighting").
    private func refreshLevelChanger() {
        let session = controller.session
        let level = session.selectedFloor.level
        if case .returning(let change) = floorGuide.phase {
            mapLayers.updateLevelChanger(exitChanger(from: change).map {
                .init(coordinate: $0.coordinate, level: Double(change.level), featureType: $0.featureType)
            })
            return
        }
        let next = session.routeRenderer?.geometry?.markers.first {
            !$0.isCompleted && VenueLevel.same($0.from.level, level)
        }
        mapLayers.updateLevelChanger(next.map {
            .init(coordinate: $0.coordinate.proximiio, level: level, featureType: $0.featureType)
        })
    }

    // MARK: Floor without positioning

    /// The leg's destination: the detour's place, else the active stop's.
    private var floorDestination: VenuePlace? {
        let navigator = controller.navigator
        guard let stop = navigator.detourStop ?? navigator.activeStop else { return nil }
        return places.first { $0.id == (stop.poiID ?? stop.id) }
    }

    /// The next stop's floor on the way back.
    private var returningToLevel: Int? {
        guard case .returning = floorGuide.phase, let level = controller.navigator.activeStop?.floor?.level else { return nil }
        return Int(level.rounded())
    }

    /// The lift or stairs to the next stop's floor, nearest the destination the visitor went to.
    private func exitChanger(from change: FloorWithoutPositioningGuide.Change) -> LevelChangerPlace? {
        guard let origin = returnOrigin, let target = returningToLevel else { return nil }
        return FloorWithoutPositioningGuide.exitChanger(from: origin, level: change.level, to: target, in: levelChangerPlaces)
    }

    /// On a floor without positioning the route is not drawn (PM, Monday "POIs on floors with no
    /// positioning", 2026-10-26). On the way there the destination is highlighted; on the way back
    /// the lift or stairs to take.
    private func floorGuidePhaseChanged() {
        let hidesRoute: Bool
        switch floorGuide.phase {
        case .onFloor:
            hidesRoute = true
            mapLayers.updateHighlight(JourneyMapLayers.highlight(of: floorDestination))
        case .returning:
            hidesRoute = true
            mapLayers.updateHighlight(nil)
        case .idle, .changing:
            hidesRoute = false
            mapLayers.updateHighlight(JourneyMapLayers.highlight(of: amenityOnMap))
        }
        controller.session.options.routeLineStyle = hidesRoute ? MapStyle.hiddenRoute : MapStyle.route
        refreshLevelChanger()
    }

    /// Writes `isPaused` for the host app. The view does not act on it as the host app's change.
    private func setPaused(_ paused: Bool) {
        guard isPaused.wrappedValue != paused else { return }
        pausedWrite = paused
        isPaused.wrappedValue = paused
    }

    /// The host app set `isPaused` to `false`. After "Add a stop" this is "Resume your Journey": the
    /// detour ends and the journey goes on (Nagarro, 2026-10-30: after their play button the card
    /// still offered "Resume your Journey"). The host app's change reports no event.
    private func resumeAfterHostPause() async {
        FieldLog.log("host app resumed the journey · detour \(controller.navigator.detourStop?.id ?? "-")")
        let wasPaused = controller.isPaused
        await controller.resumeFromPause()
        followVisitorAfterResume()
        guard detourPausesJourney else { return }
        if wasPaused {
            // "Add a stop" during the host app's pause: the detour's card shows now, and the journey
            // waits for it.
            setPaused(true)
            return
        }
        detourPausesJourney = false
        if controller.navigator.detourStop != nil { resumeJourney() }
    }

    /// "Resume your Journey" after a detour. On a floor without positioning the map goes back to
    /// the visitor's floor first.
    private func resumeJourney() {
        if case .onFloor = floorGuide.phase {
            returnOrigin = floorDestination?.coordinate
            floorGuide.returnFromFloor()
        } else {
            followVisitorAfterResume()
        }
        galleryNearby.reset()
        Task { await controller.resumeJourney() }
    }

    /// A resumed journey shows the visitor's floor and follows them again. A gesture or a floor
    /// picked during the pause left the camera free, and the map stood still after the resume (GAD
    /// PM, Monday "after pause & resume not picking user's location", 2026-11-15). Without a
    /// position the camera stays.
    private func followVisitorAfterResume() {
        guard controller.session.position != nil else { return }
        controller.session.followMyFloor()
        recentre(reason: "journey resumed")
    }

    /// `recentre` with a field-log line naming the caller. Ends a pending `showVisitorThenFollow`.
    private func recentre(withHeading: Bool? = nil, reason: String) {
        startZoomFollow?.cancel()
        startZoomFollow = nil
        FieldLog.log("recentre (\(reason)) · heading \(withHeading.map(String.init) ?? "default") · mode before \(controller.session.cameraMode)")
        controller.session.recentre(withHeading: withHeading)
    }

    /// Before the venue's features are on the map: the camera at the SDK's last position, at the start
    /// zoom, without animation, and the floor of that position. The map then draws the venue once, at
    /// the right place and floor; an animated move and a floor change after the features arrived drew it
    /// again (proximiio-ios-sdk measurement, 2026-10-29). A position older than
    /// `GADSettings.trackingLostAfter` is not used.
    private func placeCameraAtLastPosition() async {
        guard let last = await venue.sdk.lastPosition else { return }
        let age = Date().timeIntervalSince(last.timestamp)
        guard age < settings.trackingLostAfter else { return }
        let zoom = settings.startZoom ?? settings.followZoom
        let centre = CLLocationCoordinate2D(latitude: last.coordinate.latitude, longitude: last.coordinate.longitude)
        controller.session.camera.setCenter(centre, zoom: zoom, animated: false)
        if let level = last.floor?.level { controller.session.select(floor: FloorKey(level: level)) }
        FieldLog.log(String(format: "camera at the last position before the venue · L%@ · %.1f s old",
                            last.floor.map { "\(Int($0.level))" } ?? "?", age))
    }

    /// Shows the visitor at `GADSettings.startZoom` for `startZoomSeconds`, then follows them at the
    /// follow zoom: when the journey starts, on the first fix and when the position comes back (PM,
    /// Monday "Zoom level at start + navigation", 2026-10-29). Without `startZoom` it follows at once.
    private func showVisitorThenFollow(withHeading: Bool? = nil, reason: String) {
        guard let zoom = settings.startZoom, let position = controller.session.position else {
            return recentre(withHeading: withHeading, reason: reason)
        }
        startZoomFollow?.cancel()
        FieldLog.log("start zoom (\(reason)) · zoom \(zoom) for \(settings.startZoomSeconds) s")
        // The camera write lets go of the follow; `recentre` takes it again.
        let centre = CLLocationCoordinate2D(latitude: position.coordinate.latitude, longitude: position.coordinate.longitude)
        // Without animation: an animated move delayed the first fully drawn frame.
        controller.session.camera.setCenter(centre, zoom: zoom, animated: false)
        let seconds = settings.startZoomSeconds
        startZoomFollow = Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            recentre(withHeading: withHeading, reason: "\(reason), after the start zoom")
        }
    }

    /// Seconds since the session's position, or `nil` without a position.
    private var positionAge: TimeInterval? {
        controller.session.position.map { Date().timeIntervalSince($0.timestamp) }
    }

    /// The session's position shows where the visitor is now (`isLive`).
    private var hasLivePosition: Bool {
        Self.isLive(health: monitor.health, positionAge: positionAge, settings: settings)
    }

    /// `true` for a position that shows where the visitor is: positioning is available, or was within
    /// `GADSettings.trackingLostAfter`, or a privacy zone holds the dot. Before positioning is available
    /// in the visit (`.waiting`), only a position younger than `trackingLostAfter` counts: a new map
    /// gets the SDK's last position at any age. In the field test of 2026-11-06 it was 44 min old,
    /// from a wristband that another phone had taken over. Pure; covered by tests.
    static func isLive(health: TrackingHealth, positionAge: TimeInterval?, settings: GADSettings) -> Bool {
        guard let positionAge else { return false }
        switch health {
        case .tracking, .privacyZone: return true
        case .lostPlace, .stoppedResponding: return false
        case .waiting: return positionAge < settings.trackingLostAfter
        }
    }

    /// The stop the camera shows without a live position: the detour, else the active stop, else the
    /// first stop that is not done. Pure; covered by tests.
    static func stopWithoutPosition(detour: JourneyStop?, active: JourneyStop?, journey: Journey) -> JourneyStop? {
        detour ?? active ?? journey.stops.first { $0.state == .pending || $0.state == .active || $0.state == .reached }
    }

    /// Without a live position the camera shows the stop of `stopWithoutPosition` on its floor at the
    /// start zoom. It does not show an old position, and it does not keep the style's camera (level 0,
    /// zoom 15), which looks like a map outside the museum (field tests 2026-11-06). A live position
    /// moves the camera back to the visitor (`livenessChanged`).
    private func showStopWithoutPosition(reason: String) {
        startZoomFollow?.cancel()
        startZoomFollow = nil
        let navigator = controller.navigator
        guard let stop = Self.stopWithoutPosition(detour: navigator.detourStop, active: navigator.activeStop, journey: navigator.journey) else { return }
        let centre = CLLocationCoordinate2D(latitude: stop.coordinate.latitude, longitude: stop.coordinate.longitude)
        // The camera write lets go of the follow.
        controller.session.camera.setCenter(centre, zoom: settings.startZoom ?? settings.followZoom, animated: false)
        if let floor = stop.floor { controller.session.select(floor: floor) }
        showsStopWithoutPosition = true
        let age = positionAge.map { String(format: "%.0f s old", $0) } ?? "none"
        FieldLog.log("camera at the stop without a live position (\(reason)) · \(stop.title) L\(stop.floor.map { String(Int($0.level.rounded())) } ?? "-") · health \(monitor.health) · position \(age)")
    }

    /// Called on every change of the tracking health and of the position. When the position turns live
    /// during the journey, after none, an old one or a silent wristband, the camera shows the visitor at
    /// the start zoom, then follows. After `showStopWithoutPosition` the map follows the visitor's floor
    /// again. The two change in either order: a fresh fix can come before the SDK reports positioning
    /// available (guggenheim-android review, 2026-11-06).
    private func livenessChanged() {
        let isLive = hasLivePosition
        guard isLive != wasLive else { return }
        wasLive = isLive
        guard isLive, isReady, hasStops else { return }
        endStopWithoutPosition()
        showVisitorThenFollow(withHeading: true, reason: "position live again")
    }

    /// After `showStopWithoutPosition` the map follows the visitor's floor again.
    private func endStopWithoutPosition() {
        if showsStopWithoutPosition, !floorGuide.isActive { controller.session.followMyFloor() }
        showsStopWithoutPosition = false
    }

    private static let connectorEndMeters = 2.0

    /// Whether the line from the visitor to the route is drawn at `meters` between them: up to
    /// `GADSettings.routeConnectorMaximumMeters`. A longer line crosses walls. Pure; covered by tests.
    static func connectsRoute(meters: Double, settings: GADSettings) -> Bool {
        settings.connectsRouteToPosition && meters <= settings.routeConnectorMaximumMeters
    }

    // MARK: Leaving

    /// Dismisses the sheet or cover the visitor left the visit from; `leaveIfAsked` closes the
    /// visit after the dismissal.
    private func leave(dismissing dismiss: () -> Void) {
        FieldLog.log("visit: leave after dismissal")
        leavesAfterDismiss = true
        dismiss()
    }

    private func leaveIfAsked() {
        guard leavesAfterDismiss else { return }
        leavesAfterDismiss = false
        FieldLog.log("visit: close")
        onClose?()
    }

    /// Whether the journey has a stop. Without one the screen shows the map alone.
    private var hasStops: Bool { !controller.navigator.journey.stops.isEmpty }

    /// List mode with a journey. Without stops the map shows, whatever `mode` is.
    private var showsList: Bool { mode == .list && hasStops }

    /// A swipe on a stop in the list: "Leave this artwork out?" with `skipPrompt`, else only the event.
    /// While the journey is paused and `GADSettings.skipsWhilePaused` is `false`, the swipe shows
    /// "Resume your journey to skip the artwork" and reports no event (PM, Monday "Swipe to skip
    /// disabled when navigation is paused", 2026-11-20).
    private func requestSkip(_ stop: JourneyStop) {
        if controller.isPaused, !settings.skipsWhilePaused {
            FieldLog.log("skip refused: the journey is paused · \(stop.id)")
            isShowingSkipPaused = true
            return
        }
        FieldLog.log("skip requested: \(stop.id) \(stop.state.rawValue)")
        if options.contains(.skipPrompt) { stopToSkip = stop }
        emit(.skipRequested(stop))
    }

    /// Back: a visit in progress asks first (03.10) with `leaveTourPrompt`; otherwise Back closes.
    private func requestClose() {
        let journey = controller.navigator.journey
        let started = journey.stops.contains { $0.state == .done || $0.state == .skipped }
        if options.contains(.leaveTourPrompt) && started && !controller.navigator.isFinished {
            isConfirmingExit = true
            emit(.exitRequested)
        } else {
            onClose?()
        }
    }

    // MARK: Ambiguous location (EC04)

    private var isPresentingSomething: Bool {
        // Without `offRoutePrompt` the off-route state shows nothing and does not hold the report back.
        lowConfidenceStop != nil || stopToSkip != nil || isShowingSkipPaused || isConfirmingExit
            || (options.contains(.offRoutePrompt) && controller.isOffRoute)
            || isShowingWrapUp || floorGuide.isActive || controller.isPaused
    }

    private func evaluateAmbiguity() {
        guard !isPresentingSomething, monitor.health == .tracking, let coordinate = monitor.lastCoordinate else { return }
        let navigator = controller.navigator
        let input = LocationAmbiguity.Input(
            coordinate: coordinate,
            level: monitor.lastLevel,
            horizontalAccuracy: max(0, monitor.lastAccuracy ?? 0),
            activeStop: navigator.hasArrived ? nil : navigator.activeStop
        )
        guard let ambiguity = LocationAmbiguity.evaluate(input, settings: settings) else { return }
        if let answered = answeredAmbiguity[ambiguity.kind], Date.now.timeIntervalSince(answered) < settings.locationQuestionQuietPeriod {
            return
        }
        FieldLog.log("ambiguous location: \(ambiguity.kind)")
        switch ambiguity {
        case .lowConfidence(let stop):
            if options.contains(.uncertainPositionPrompt) {
                lowConfidenceStop = stop
            } else {
                // Reported once per quiet period, as an answered prompt.
                answeredAmbiguity[ambiguity.kind] = .now
                emit(.positionUncertain(stop))
            }
        }
    }

    /// Controls inside the map card: toggle and search at the top, compass and floor at the
    /// trailing edge, the stop card at the bottom. As in the Figma frame 10889:108085: 21 pt from the
    /// card's sides, the stop card 23 pt above its bottom edge and 12 pt under the buttons.
    private var cardOverlay: some View {
        VStack(spacing: 12) {
            // A stack, not a row: the amenity list under search may reach under the toggle's column,
            // so its width does not add to the toggle's. In a row the two were wider than a 375 pt
            // screen and pushed the card off it (PM, iPhone X and SE, 2026-10-30).
            ZStack(alignment: .topTrailing) {
                if hasStops {
                    // In the middle of the card's top in both modes (RPR "List · scrolling", T-2030).
                    MapListToggle(showsList: Binding(get: { mode == .list }, set: { mode = $0 ? .list : .map }),
                                  strength: showsList ? .subtle : .frosted)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                // In List mode the design hides search.
                if !showsList {
                VStack(alignment: .trailing, spacing: 10) {
                    GlassSquareButton(isSelected: isShowingAmenities, action: { withAnimation { isShowingAmenities.toggle() } }) {
                        GADIcon.search.image.resizable().scaledToFit().frame(width: 24, height: 24)
                    }
                    .accessibilityLabel(Text("Search", bundle: .localized))
                    if isShowingAmenities {
                        AmenityChipList(shortcuts: searchShortcuts) { shortcut in
                            isShowingAmenities = false
                            detour(to: shortcut)
                        }
                    }
                }
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            // 32 pt below the card's top edge, 17 pt below the drag handle (Figma 10889:108085;
            // Nagarro, 2026-10-30: the controls sat too close to the handle).
            .padding(.top, 32)
            // A long amenity list takes the free height before the spacer; it scrolls past that.
            .layoutPriority(1)
            Spacer()
            if !showsList {
                // The buttons and the stop card keep their height; the amenity list takes the height
                // that is left and scrolls (owner, iPhone SE, 2026-10-30: the card's title was cut to one
                // line while the list was open).
                VStack(spacing: 12) {
                    HStack {
                        Spacer()
                        VStack(spacing: 5) {
                            GlassSquareButton(action: {
                                floorGuide.leave()
                                if hasLivePosition || !hasStops {
                                    showsStopWithoutPosition = false
                                    controller.session.followMyFloor()
                                    recentre(reason: "Centre on me")
                                } else {
                                    showStopWithoutPosition(reason: "Centre on me")
                                }
                                emit(.recentred)
                            }) {
                                GADIcon.compass.image.resizable().scaledToFit().frame(width: 24, height: 24)
                            }
                            .accessibilityLabel(Text("Centre on me", bundle: .localized))
                            AccessibleRoutesButton(isOn: $accessibleRoutes) { emit(.accessibleRoutesChanged($0)) }
                            // The shown floor, a label and no button (PM, Monday "Current level button",
                            // 2026-10-28).
                            Text(GuidanceText.floorLabel(controller.session.selectedFloor.level))
                                .textStyle(.largeBodyBold)
                                .foregroundStyle(Palette.ink)
                                .frame(width: 50, height: 50)
                                .glassSurface(RoundedRectangle(cornerRadius: 12), strength: .frosted)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(Text("Floor \(GuidanceText.floorLabel(controller.session.selectedFloor.level))", bundle: .localized))
                                .accessibilityIdentifier("visitFloor")
                        }
                    }
                    if let place = selectedAmenity {
                        // During a journey "Add a stop" starts the detour at once (PM, Monday "Add stop
                        // confirmation", 2026-10-26: no second confirmation), and the map goes back to
                        // the visitor (Monday "Adding amenity -> focus back on my location", 2026-10-27).
                        PlaceInfoCard(
                            title: place.title,
                            subtitle: place.cardSubtitle,
                            primary: hasStops ? "Add a stop" : "Go here",
                            onPrimary: {
                                selectedAmenity = nil
                                if !hasStops {
                                    Task { await route(to: place) }
                                } else {
                                    Task { await controller.detour(to: place) }
                                    emit(.detourStarted(place))
                                    // The host app's pause control shows the journey paused, and its
                                    // resume is "Resume your Journey" (Nagarro, 2026-10-30).
                                    detourPausesJourney = true
                                    setPaused(true)
                                    emit(.journeyPaused)
                                    controller.session.followMyFloor()
                                    recentre(reason: "stop added")
                                }
                            },
                            onClose: { selectedAmenity = nil }
                        )
                    } else if let place = routedAmenity {
                        PlaceInfoCard(
                            title: place.title,
                            subtitle: amenityRouteError ?? place.cardSubtitle,
                            primary: "Close",
                            onPrimary: endAmenityRoute
                        )
                    } else if showsOffRouteCard {
                        // PM, Monday "Personalized tour: off-route and re-route behaviour", 2026-10-26.
                        PlaceInfoCard(
                            title: String(localized: "Looks like you’ve left your route", bundle: .localized),
                            subtitle: offRouteText,
                            primary: "Dismiss",
                            onPrimary: { controller.dismissOffRoute() }
                        )
                    } else if hasStops {
                        VisitCard(
                            navigator: controller.navigator,
                            session: controller.session,
                            galleries: galleries,
                            visitorGalleryID: visitorGalleryID,
                            galleryAhead: controller.galleryAhead?.gallery,
                            showsNumbers: settings.showsStopNumbers,
                            galleryIcon: controller.galleryAhead
                                .flatMap { ahead in places.first { $0.id == ahead.placeID }?.amenityID }
                                .flatMap { amenityIcons[$0] },
                            places: places,
                            isOnFloorWithoutPositioning: floorGuide.isActive,
                            returningToLevel: returningToLevel,
                            pausedText: controller.isPaused ? nextStopText ?? "" : nil,
                            onResumeFromPause: {
                                // A detour added during the pause keeps the journey paused.
                                setPaused(detourPausesJourney)
                                Task { await controller.resumeFromPause() }
                                followVisitorAfterResume()
                                emit(.journeyResumed)
                            },
                            onResume: {
                                detourPausesJourney = false
                                setPaused(false)
                                resumeJourney()
                                emit(.journeyResumed)
                            }
                        )
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 21)
        .padding(.bottom, 23)
        .animation(.easeInOut(duration: 0.2), value: isShowingAmenities)
        .animation(.easeInOut(duration: 0.2), value: showsOffRouteCard)
    }

    /// "Go here" on a map without a journey: the route from the visitor to `place`, as on the museum
    /// map. There is no navigator to add a detour to.
    private func route(to place: VenuePlace) async {
        if let routed = routedDestination, routed.placeID != place.id { clearDestination() }
        routedAmenity = place
        guard let here = controller.session.position else {
            amenityRouteError = String(localized: "Waiting for your position.", bundle: .localized)
            controller.session.clearRoute()
            return
        }
        do {
            let route = try await venue.sdk.computeRoute(
                from: here.coordinate.proximiio,
                fromLevel: here.floor?.level ?? 0,
                to: place.coordinate,
                toLevel: place.level,
                options: accessibility.routeOptions
            )
            guard routedAmenity?.id == place.id else { return }
            controller.session.setRoute(route.extended(to: place.coordinate, maximumMeters: settings.routeToStopMaximumMeters)
                .extended(from: here.coordinate.proximiio, maximumMeters: settings.routeFromOriginMaximumMeters))
            amenityRouteError = nil
        } catch {
            FieldLog.log("route to \(place.title) failed: \(error)")
            controller.session.clearRoute()
            if case WayfindingRoutingError.noRoute(.noAccessibleRoute) = error {
                amenityRouteError = String(localized: "No route from here with your accessibility settings.", bundle: .localized)
            } else {
                amenityRouteError = String(localized: "No route from here.", bundle: .localized)
            }
        }
    }

    private func endAmenityRoute() {
        routedAmenity = nil
        amenityRouteError = nil
        controller.session.clearRoute()
        if routedDestination != nil { clearDestination() }
    }

    // MARK: Destination

    /// The host app set `destination`, or set it back to `nil`. A new destination replaces the route
    /// of the previous one; `nil` ends it.
    private func destinationChanged(_ destination: ProximiDestination?) {
        guard isReady, destination?.poiID != routedDestination?.requested else { return }
        if routedDestination != nil, destination == nil {
            routedDestination = nil
            Task { await endDestinationRoute() }
            return
        }
        guard let destination else { return }
        let start = ContinuousClock.now
        Task { await route(to: destination, requestedAt: start) }
    }

    /// Routes to the host app's destination at once, as "Go here" does without "Change your
    /// route?": the visitor agreed with the host app (the audio guide). A stop of the journey still
    /// to visit becomes the next stop instead.
    /// `requestedAt` is the time the host app's change of `destination` arrived, for the field log.
    private func route(to destination: ProximiDestination, requestedAt: ContinuousClock.Instant) async {
        guard let place = VenuePlace.place(withID: destination.poiID, in: places) else {
            return destinationFailed(destination.poiID, .unknownPlace)
        }
        // Field log only: the time from the host app's change to the outcome.
        func log(_ outcome: String) {
            FieldLog.log(MeasurementLog.destinationLine(title: place.title, outcome: outcome,
                                                        milliseconds: MeasurementLog.milliseconds(since: requestedAt)))
        }
        // The feature id; the host app can give `properties.id`.
        let id = place.id
        let routed = RoutedDestination(requested: destination.poiID, placeID: id)
        FieldLog.log("destination: \(place.title)")
        selectedAmenity = nil
        isShowingAmenities = false
        routedDestination = routed
        guard hasStops else {
            await route(to: place)
            guard routedDestination == routed, routedAmenity?.id == id else { return }
            if controller.session.position == nil {
                log("no position")
                endAmenityRoute()
                destinationFailed(routed.requested, .noPosition)
            } else if amenityRouteError != nil {
                log("no route")
                endAmenityRoute()
                destinationFailed(routed.requested, .noRoute)
            } else {
                log("routed")
            }
            return
        }
        if let stop = controller.navigator.journey.stops.first(where: { ($0.poiID ?? $0.id) == id && $0.kind != .detour }),
           stop.state == .pending || stop.state == .active || stop.state == .reached {
            if stop.state == .pending { await controller.activate(stopID: stop.id) }
            log("journey stop made the next stop")
            clearDestination()
            return
        }
        let stopID = await controller.detour(to: place)
        emit(.detourStarted(place))
        guard routedDestination == routed else { return }
        if controller.navigator.noRouteReasons[stopID] != nil {
            log("no route")
            await controller.cancelDetour()
            return destinationFailed(routed.requested, .noRoute)
        }
        log("routed")
        // As "Add a stop": the host app's pause control shows the journey paused, and its resume is
        // "Resume your Journey" (Nagarro, 2026-11-15: a destination paused the journey on the map
        // only).
        detourPausesJourney = true
        setPaused(true)
        emit(.journeyPaused)
    }

    /// Ends the route the destination started, after the host app set it to `nil`.
    private func endDestinationRoute() async {
        if hasStops {
            if controller.navigator.detourStop != nil { await controller.cancelDetour() }
        } else {
            endAmenityRoute()
        }
    }

    private func destinationFailed(_ id: String, _ reason: ProximiDestination.Failure) {
        FieldLog.log("destination \(id) unavailable: \(reason)")
        clearDestination()
        emit(.destinationUnavailable(poiID: id, reason: reason))
    }

    /// A destination the view routes to: the id the host app gave and the place's feature id.
    private struct RoutedDestination: Equatable {
        let requested: String
        let placeID: String
    }

    /// The route to the destination ended: the binding goes back to `nil`.
    private func clearDestination() {
        routedDestination = nil
        if destination.wrappedValue != nil { destination.wrappedValue = nil }
    }

    /// "Your next stop is Gallery 103." The gallery the leg ends at, else the next stop.
    private var nextStopText: String? {
        guard let next = controller.galleryAhead?.gallery.name ?? controller.navigator.activeStop?.title else { return nil }
        return String(localized: "Your next stop is \(next).", bundle: .localized)
    }

    private var offRouteText: String {
        nextStopText ?? String(localized: "Head back to your route.", bundle: .localized)
    }

    /// Shows the nearest place of `kind` on a card. "Add a stop" adds it as a journey detour (PM
    /// review 2026-10-12).
    private func detour(to shortcut: AmenityShortcut) {
        let here = controller.session.position
        let from = here.map { ProximiioCoordinate(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude) }
        selectedAmenity = MeasurementLog.nearest(of: shortcut, in: places, from: from, level: here?.floor?.level, screen: "journey")
        if let selectedAmenity { emit(.amenitySelected(selectedAmenity)) }
    }

}

/// The card at the bottom of the map (Figma "Stop Info"): an icon in a white circle, the
/// caption, the stop, and the instruction with distance and time.
///
/// Gallery first (DAILY-CALL R2; PM, Monday "Navigation to a gallery"): while the leg ends at the
/// gallery of the next artwork (`VisitController.galleryAhead`), the card names the gallery, with the
/// gallery icon and no stop number. Once the visitor is in that gallery, the card names the artwork.
private struct VisitCard: View {
    @ObservedObject var navigator: JourneyNavigator
    @ObservedObject var session: ProximiioMapSession
    /// The gallery outlines, for "GALLERY · <name>".
    let galleries: [Gallery]
    /// The gallery the visitor is in, as the map has it (`Gallery.ofVisitor`, by the gallery's
    /// geofence). The card tested the drawn polygon itself before 1.65.1: near the polygon's edge
    /// its caption changed between "GALLERY · <name>" and "NEXT STOP" while the map kept the
    /// visitor in the gallery (PM, Monday 2026-11-20, video 22:04:29).
    let visitorGalleryID: String?
    /// The gallery the card names instead of the artwork.
    let galleryAhead: Gallery?
    /// `GADSettings.showsStopNumbers`: off, the circle holds the arrow or the gallery icon.
    var showsNumbers = false
    /// The icon of the gallery's amenity in the venue data (PM, Monday "Gallery icons missing from
    /// instructions", 2026-10-28).
    var galleryIcon: UIImage?
    let places: [VenuePlace]
    /// The map shows a floor without positioning: the card names the stop, with no instruction
    /// from fixes of another floor.
    var isOnFloorWithoutPositioning = false
    /// The next stop's floor on the way back from a floor without positioning: "NEXT STOP IS LEVEL 1"
    /// and "Head to Level 1 by lift or stairs".
    var returningToLevel: Int?
    /// The subtitle of the card of a paused journey; `nil` while the journey is not paused.
    var pausedText: String?
    /// "Resume your Journey" on the card of a paused journey.
    var onResumeFromPause: () -> Void = {}
    let onResume: () -> Void

    private var visitorGallery: Gallery? {
        visitorGalleryID.flatMap { id in galleries.first { $0.id == id } }
    }

    private var state: VisitCardState {
        VisitCardState.make(
            activeStop: navigator.activeStop,
            hasArrived: navigator.hasArrived,
            isFinished: navigator.isFinished,
            visitorLevel: session.position?.floor?.level
        )
    }

    private var stopNumber: Int? {
        navigator.activeStop.flatMap { VisitPlan.numbers(for: navigator.journey)[$0.id] }
    }

    var body: some View {
        if let pausedText {
            PlaceInfoCard(
                title: String(localized: "Journey paused", bundle: .localized),
                subtitle: pausedText,
                primary: "Resume your Journey",
                onPrimary: onResumeFromPause
            )
        } else if let detour = navigator.detourStop {
            // An amenity detour (PM review 2026-10-12): no number, "Amenity · Level 1".
            PlaceInfoCard(
                title: detour.title,
                subtitle: places.first { $0.id == detour.id }?.cardSubtitle
                    ?? detour.floor.map { String(localized: "Level \(Int($0.level.rounded()))", bundle: .localized) } ?? "",
                primary: "Resume your Journey",
                onPrimary: onResume
            )
        } else {
            stopCard
        }
    }

    private var stopCard: some View {
        VStack(spacing: 10) {
            StopInfoCard(caption: caption, title: title, instruction: instruction, remaining: remaining, keepsInstructionLine: keepsInstructionLine) {
                icon
            } trailing: {
                if case .nextStopOnOtherLevel(_, let level) = state {
                    OutlineBadge(text: "L\(level)").accessibilityLabel(Text("Level \(level)", bundle: .localized))
                }
            } badges: {
                if let artwork = namedArtwork { ArtworkBadges(place: artwork) }
            }
        }
    }

    private var showsStopNumber: Bool {
        GalleryFirst.showsStopNumber(state: state, galleryAhead: galleryAhead)
    }

    /// The place of the active stop while the title names it.
    private var namedArtwork: VenuePlace? {
        guard let stop = navigator.activeStop else { return nil }
        let namesStop = switch state {
        case .walking: isOnFloorWithoutPositioning || galleryAhead == nil
        case .atStop: true
        default: isOnFloorWithoutPositioning
        }
        return namesStop ? places.first { $0.id == (stop.poiID ?? stop.id) } : nil
    }

    private var caption: LocalizedStringKey {
        if let returningToLevel { return "NEXT STOP IS LEVEL \(returningToLevel)" }
        if isOnFloorWithoutPositioning { return "NEXT STOP" }
        switch state {
        case .nextStopOnOtherLevel(let stop, _):
            return "NEXT STOP IS \(galleryAhead?.name ?? stop)"
        case .starting, .walking:
            if galleryAhead != nil { return "NEXT STOP" }
            if let stop = navigator.activeStop, VisitPlan.isLastOpenStop(stop, in: navigator.journey) { return "LAST STOP" }
            if let gallery = visitorGallery { return "GALLERY · \(gallery.name)" }
            return "NEXT STOP"
        case .atStop: return "CURRENT ARTWORK"
        case .finished: return "JOURNEY COMPLETE"
        }
    }

    private var title: String {
        if isOnFloorWithoutPositioning, let stop = navigator.activeStop { return galleryAhead?.name ?? stop.title }
        return switch state {
        case .starting: String(localized: "Your journey", bundle: .localized)
        case .walking(let stop): galleryAhead?.name ?? stop
        case .atStop(let stop): stop
        case .nextStopOnOtherLevel(_, let level): levelChangeTitle(stopLevel: level)
        case .finished: String(localized: "You've walked your route", bundle: .localized)
        }
    }

    /// The route's level changes.
    private var markers: [RouteGeometry.Marker] {
        session.routeRenderer?.geometry?.markers ?? []
    }

    private func levelChangeTitle(stopLevel: Int) -> String {
        GuidanceText.levelChangeTitle(
            markers: markers,
            visitorLevel: session.position?.floor?.level,
            stopLevel: stopLevel
        )
    }

    private var instruction: String? {
        // The navigator keeps a stop that no route with the visitor's accessibility needs reaches,
        // with no route line. In a personalised journey the visitor can skip it in the list.
        if let returningToLevel {
            return String(localized: "Head to Level \(returningToLevel) by lift or stairs", bundle: .localized)
        }
        if isOnFloorWithoutPositioning {
            return String(localized: "Hey, it looks like you’re on a level where I can’t locate you.", bundle: .localized)
        }
        if let stop = navigator.activeStop, case .noAccessibleRoute = navigator.noRouteReasons[stop.id] {
            return String(localized: "No route to this stop with your accessibility settings.", bundle: .localized)
        }
        // At a reached artwork the guidance is the leg to the next stop; the card names the artwork
        // until the visitor leaves it (GAD PM and Nagarro, 2026-10-30).
        if navigator.hasArrived { return nil }
        switch state {
        case .walking:
            return navigator.guidance.map { GuidanceText.instruction(for: $0, markers: markers) }
        case .nextStopOnOtherLevel(_, let level):
            // At the level change the instruction repeats the title; the card shows it once.
            guard let guidance = navigator.guidance else { return nil }
            let text = GuidanceText.instruction(for: guidance, markers: markers)
            return text == levelChangeTitle(stopLevel: level) ? nil : text
        default: return nil
        }
    }

    /// On the way to a stop the card keeps the instruction line, also while the route is routed again.
    private var keepsInstructionLine: Bool {
        switch state {
        case .walking, .nextStopOnOtherLevel: true
        default: false
        }
    }

    private var remaining: String? {
        if isOnFloorWithoutPositioning || navigator.hasArrived { return nil }
        switch state {
        case .walking, .nextStopOnOtherLevel:
            guard let guidance = navigator.guidance, !guidance.isOffRoute, !guidance.hasArrived else { return nil }
            return GuidanceText.remaining(metres: guidance.remainingMeters)
        default: return nil
        }
    }

    /// The lift or stairs of the next level change, while the next stop is on another floor (PM,
    /// Monday "Stairs&elevator icon disappeared from instructions", 2026-10-27).
    private var levelChangeIcon: GADIcon? {
        guard case .nextStopOnOtherLevel = state,
              let change = GuidanceText.levelChange(markers: markers, visitorLevel: session.position?.floor?.level)
        else { return nil }
        return GADIcon.levelChanger(featureType: change.featureType)
    }

    @ViewBuilder private var icon: some View {
        if let levelChangeIcon {
            levelChangeIcon.image.resizable().scaledToFit().frame(width: 20, height: 20)
        } else {
            stateIcon
        }
    }

    @ViewBuilder private var stateIcon: some View {
        switch state {
        case .walking, .atStop, .nextStopOnOtherLevel:
            if showsNumbers, let stopNumber, showsStopNumber {
                Text("\(stopNumber)", bundle: .localized).textStyle(.bodyMedium)
            } else if galleryAhead != nil {
                if let galleryIcon {
                    Image(uiImage: galleryIcon).resizable().scaledToFit().frame(width: 20, height: 20)
                } else {
                    Image(systemName: "photo.artframe")
                }
            } else {
                Image(systemName: "arrow.up")
            }
        case .starting: Image(systemName: "arrow.up")
        case .finished: Image(systemName: "checkmark").font(.system(size: 16, weight: .semibold))
        }
    }
}

/// The spinner in the middle of the screen while the map draws the venue and, with stops, until the
/// first leg is routed (PM, Monday "Spinner on map loading center", 2026-10-26). The stop card shows
/// "Your journey" meanwhile.
private struct StartingSpinner: View {
    @ObservedObject var navigator: JourneyNavigator
    let session: ProximiioMapSession
    let timeout: TimeInterval
    let hasStops: Bool

    var body: some View {
        MapLoadingSpinner(session: session, timeout: timeout, isBusy: hasStops && navigator.activeStop == nil && !navigator.isFinished)
    }
}

/// "Leave this artwork out?" bottom sheet.
private struct SkipConfirmation: View {
    let stop: JourneyStop
    let onSkip: () -> Void
    let onKeep: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Text("Leave this artwork out?", bundle: .localized).textStyle(.h1Bold)
            Text(stop.title).textStyle(.largeBodyRegular)
            Text("I’ll remove it from your route.", bundle: .localized)
                .textStyle(.bodySmallRegular)
                .padding(.bottom, 20)
            Button(String(localized: "Skip it", bundle: .localized), action: onSkip).buttonStyle(.primary)
            Button(String(localized: "Keep it", bundle: .localized), action: onKeep).buttonStyle(.textAction)
        }
        // Less space under "Keep it" (PM, Monday "Skip artwork popup too large", 2026-10-28).
        .overlaySheetStyle(bottomPadding: 12)
    }
}

/// "Resume your journey to skip the artwork" bottom sheet, with "Dismiss" only.
private struct SkipPausedNotice: View {
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Text("Resume your journey to skip the artwork", bundle: .localized)
                .textStyle(.h1Bold)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 20)
                .accessibilityIdentifier("skipPausedNotice")
            Button(String(localized: "Dismiss", bundle: .localized), action: onDismiss).buttonStyle(.primary)
        }
        .overlaySheetStyle(bottomPadding: 12)
    }
}

/// "Rerouting you…" in the middle of the map (PM, Monday "Rerouting calculation view", 2026-10-26).
private struct ReroutingCard: View {
    var body: some View {
        VStack(spacing: 14) {
            ProgressView().controlSize(.large)
            Text("Rerouting you…", bundle: .localized).textStyle(.bodyMedium)
        }
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, 36)
        .padding(.vertical, 28)
        .background(Palette.white, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

extension MapCoordinate {
    var proximiio: ProximiioCoordinate { ProximiioCoordinate(latitude: latitude, longitude: longitude) }
}
