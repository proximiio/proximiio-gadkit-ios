//
//  ExploreMuseumView.swift
//  ProximiioGADKit
//
//  The Explore Museum map (Figma "Explore Museum", node 12129:102006; PM screens 2026-10-23).
//  "Level N" and the floor changer are at the top. The legend button and the Spaces, Highlights and
//  Amenities tabs are at the bottom. A tab opens its list over the map (`ExploreCatalog`); the legend
//  button opens the map legend (PM, Monday "Explore Museum: Map legend missing", 2026-10-23). A row,
//  or a tap on a gallery or a POI, shows its floor and its card. The galleries of the shown floor
//  are filled with the level colour; while a gallery's card is open, the other galleries are lighter.
//
//  The visitor is not at the museum here: the map has no position dot, no route and a camera that
//  does not follow (`MapStyle.exploreOptions()`). The design's About the Building and Collections
//  tabs have no content in the app (DAILY-CALL N14).
//
import MapLibre
import Proximiio
import ProximiioMap
import SwiftUI

/// What the panel over the lower part of the map shows.
enum ExplorePanel: Equatable {
    case list(ExploreTab)
    case legend
}

/// The lists of the Explore Museum map.
enum ExploreTab: CaseIterable, Identifiable {
    case spaces, highlights, amenities

    var id: Self { self }

    var title: String {
        switch self {
        case .spaces: String(localized: "Spaces", bundle: .localized)
        case .highlights: String(localized: "Highlights", bundle: .localized)
        case .amenities: String(localized: "Amenities", bundle: .localized)
        }
    }
}

struct ExploreMuseumView: View {
    let venue: VenueService
    /// Called with a gallery's POI id when the visitor taps "Play video" on its card. `nil` hides the
    /// button; the host app plays the gallery's video (Nagarro, 2026-11-30).
    let onPlayVideo: ((String?, String) -> Void)?

    @StateObject private var session: ProximiioMapSession
    @State private var mapLayers = JourneyMapLayers()
    @State private var catalog = ExploreCatalog()
    @State private var level: Double = 0
    /// The floor changer shows a button for each level.
    @State private var isShowingLevels = false
    /// The open list or the legend, or `nil` for the map alone.
    @State private var panel: ExplorePanel?
    /// The amenities' icons from the venue data, by amenity id.
    @State private var amenityIcons: [String: UIImage] = [:]
    /// The place whose card is open.
    @State private var selected: ExploreItem?
    /// When the visitor asked for the open list, until its field log line is written.
    @State private var listRequestedAt: ContinuousClock.Instant?
    /// The features the map does not draw: artworks, level changers (drawn by `mapLayers`) and the
    /// amenities of `AmenityKind`.
    @State private var hiddenFeatureIDs: Set<String> = []
    /// The size of the map.
    @State private var mapSize: CGSize = .zero
    /// The start has set the first level and the camera.
    @State private var isFramed = false
    /// The map is on screen (`GADSettings.exploreMapRevealMaximumSeconds`).
    @State private var isRevealed: Bool
    @State private var opened = ContinuousClock.now
    /// The bottom of the floor changer in `rootSpace`. The panel stays under it, so every level button
    /// is usable when the changer is open (Nagarro, 2026-11-30: the panel covered the lowest button).
    @State private var floorChangerBottom: CGFloat = 0

    init(venue: VenueService, onPlayVideo: ((String?, String) -> Void)? = nil) {
        self.venue = venue
        self.onPlayVideo = onPlayVideo
        _isRevealed = State(initialValue: venue.settings.exploreMapRevealMaximumSeconds <= 0)
        _session = StateObject(wrappedValue: MapStyle.session(sdk: venue.sdk, options: MapStyle.exploreOptions(settings: venue.settings), galleryIcons: true,
                                                          venueIcons: venue.settings.usesVenueAmenityIcons))
    }

    /// The map area under the level title and above the tab bar.
    private let mapInsets = UIEdgeInsets(top: 130, left: 30, bottom: 120, right: 30)

    /// The screen's coordinate space, so the panel can read the floor changer's position.
    private static let rootSpace = "exploreRoot"
    /// The gap the panel keeps under the floor changer when it is open.
    private static let floorChangerGap: CGFloat = 12

    var body: some View {
        ZStack {
            ProximiioMapView(session: session)
                .softEdges(cornerRadius: 40)
                .ignoresSafeArea(edges: .bottom)
                .onGeometryChange(for: CGSize.self) { $0.size } action: { mapSize = $0 }
                // Hidden until the whole venue is drawn (`GADSettings.exploreMapRevealMaximumSeconds`).
                .opacity(isRevealed ? 1 : 0)
                .animation(.easeInOut(duration: 0.25), value: isRevealed)
            MapLoadingSpinner(session: session, timeout: venue.settings.mapLoadingTimeout, isBusy: !isRevealed)
            if panel == nil, let selected {
                ExploreCallout(item: selected, session: session, icons: amenityIcons,
                               target: ExploreCalloutLayout.target(in: mapSize), onPlayVideo: onPlayVideo) {
                    self.selected = nil
                }
                .ignoresSafeArea(edges: .bottom)
                .transition(.opacity)
            }
            VStack(spacing: 0) {
                header
                Spacer()
            }
            // The floor changer stays above the open panel, so the level buttons are always usable
            // (Nagarro, 2026-11-30: the Spaces panel covered the lowest level button).
            .zIndex(1)
            if let panel {
                panelView(panel)
                    .transition(.move(edge: .bottom))
            }
            VStack(spacing: 12) {
                Spacer()
                tabBar
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .coordinateSpace(name: Self.rootSpace)
        .animation(.easeInOut(duration: 0.25), value: panel)
        .animation(.easeInOut(duration: 0.2), value: selected)
        .task { await start() }
        .task {
            // The map shows after `mapLoadingTimeout` whatever the start does.
            try? await Task.sleep(for: .seconds(venue.settings.mapLoadingTimeout))
            reveal("after the loading timeout")
        }
        .task { await MapDiagnostics.follow(session, name: "explore") }
        .onReceive(venue.data.$version.dropFirst()) { _ in
            Task { await load() }
        }
        .onReceive(NotificationCenter.default.publisher(for: AppLanguage.didChange)) { _ in
            // iOS 16 builds the screen again (`appLanguage()`); its start reads the places.
            guard #available(iOS 17, *) else { return }
            Task { await load() }
        }
        .onReceive(session.$selectedFloor) { floor in
            guard !VenueLevel.same(floor.level, level) else { return }
            level = floor.level
            applyMapLayers()
        }
        .onValueChange(of: selected) { _, _ in
            applyMapLayers()
            applyHiddenFeatures()
        }
    }

    // MARK: Top

    private var header: some View {
        HStack(alignment: .top) {
            // Regular 24 as in the Figma frame 12129:102006 (PM, Monday "Font size and style", 2026-10-26).
            Text(String(localized: "Level \(Int(level.rounded()))", bundle: .localized))
                .textStyle(.h1Regular)
                .padding(.top, 8)
                // The first level is known when the start has read the venue data.
                .opacity(isFramed ? 1 : 0)
                .accessibilityIdentifier("exploreLevel")
            Spacer()
            // Shown once the museum's levels are known, so its menu is never empty.
            if !catalog.levels.isEmpty {
                floorChanger
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.rootSpace)).maxY } action: { floorChangerBottom = $0 }
            }
        }
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, 20)
        .padding(.top, 12)
    }

    /// The floor changer of the PM screens: the level in a tile of the level colour, a chevron under
    /// it, in a frosted frame. Open, it shows a glass button for each of the museum's levels, highest
    /// first, the shown level in bold, and a chevron that closes it (PM, Monday "Explore museum: Level
    /// selector dropdown", 2026-10-28).
    private var floorChanger: some View {
        VStack(spacing: 8) {
            if isShowingLevels {
                ForEach(catalog.levels.reversed(), id: \.self) { candidate in
                    let isShown = VenueLevel.same(candidate, level)
                    GlassSquareButton(action: {
                        show(level: candidate)
                        withAnimation(.easeInOut(duration: 0.2)) { isShowingLevels = false }
                    }) {
                        Text(GuidanceText.floorLabel(candidate))
                            .textStyle(isShown ? .bodyBold : .bodyRegular)
                    }
                    .accessibilityLabel(Text("Level \(Int(candidate))", bundle: .localized))
                    .accessibilityAddTraits(isShown ? .isSelected : [])
                }
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { isShowingLevels = false }
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 50, height: 18)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text("Close", bundle: .localized))
            } else {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { isShowingLevels = true }
                } label: {
                    VStack(spacing: 4) {
                        Text(GuidanceText.floorLabel(level))
                            .textStyle(.bodyBold)
                            .frame(width: 46, height: 46)
                            .background(levelTile, in: RoundedRectangle(cornerRadius: 10))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(Text("Floor \(GuidanceText.floorLabel(level))", bundle: .localized))
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, 6)
        .padding(.top, 6)
        .padding(.bottom, 4)
        .glassSurface(RoundedRectangle(cornerRadius: 14), strength: .frosted)
    }

    private var levelTile: LinearGradient {
        let color = Palette.level(Int(level.rounded()))
        return LinearGradient(colors: [color, color.opacity(0.45)], startPoint: .bottomLeading, endPoint: .topTrailing)
    }

    // MARK: Bottom

    private var tabBar: some View {
        HStack(spacing: 10) {
            GlassSquareButton(isSelected: panel == .legend, action: { toggle(.legend) }) {
                Image(systemName: "list.bullet").font(.system(size: 18, weight: .medium))
            }
            .accessibilityLabel(Text("Map legend", bundle: .localized))
            HStack(spacing: 0) {
                ForEach(ExploreTab.allCases) { item in
                    tabButton(item)
                }
            }
            .padding(5)
            .frame(height: 50)
            .glassSurface(RoundedRectangle(cornerRadius: 12), strength: .frosted)
        }
    }

    private func tabButton(_ item: ExploreTab) -> some View {
        Button {
            toggle(.list(item))
        } label: {
            Text(item.title)
                .textStyle(.bodySmallRegular)
                .foregroundStyle(Palette.ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay {
                    if panel == .list(item) {
                        RoundedRectangle(cornerRadius: 10).strokeBorder(Palette.ink, lineWidth: 1)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(panel == .list(item) ? .isSelected : [])
    }

    /// Opens `target`, or closes it when it is open.
    private func toggle(_ target: ExplorePanel) {
        if panel == target {
            panel = nil
        } else {
            selected = nil
            if case .list = target { listRequestedAt = .now }
            panel = target
        }
    }

    // MARK: Panel

    /// A list or the legend over the lower part of the map. Dragging its top edge down closes it.
    /// The height over which the lists fade out above the tab bar.
    private static let listFadeHeight: CGFloat = 90

    private func panelView(_ panel: ExplorePanel) -> some View {
        GeometryReader { proxy in
            let fraction = panel == .legend ? venue.settings.exploreLegendPanelHeightFraction : venue.settings.exploreListPanelHeightFraction
            // The panel fills its share of the map, but never rises over the floor changer, so its level
            // buttons stay usable when it is open. The panel follows the changer's animated edge, since it
            // reads its measured bottom (Nagarro, 2026-11-30).
            let limitFromFloorChanger = proxy.size.height - (floorChangerBottom - proxy.frame(in: .named(Self.rootSpace)).minY) - Self.floorChangerGap
            let panelHeight = min(proxy.size.height * fraction, max(0, limitFromFloorChanger))
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 0) {
                    VStack(spacing: 14) {
                        Capsule()
                            .fill(Palette.ink.opacity(0.25))
                            .frame(width: 44, height: 5)
                        HStack(alignment: .firstTextBaseline) {
                            Text(title(of: panel)).textStyle(panel == .legend ? .bodySmallSemiBold : .cardTitle)
                            Spacer()
                            if case .list(let tab) = panel {
                                Text(summary(tab)).textStyle(.bodySmallRegular)
                            }
                        }
                    }
                    .padding(.top, 10)
                    .padding(.horizontal, 24)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 10).onEnded { value in
                        if value.translation.height > 60 { self.panel = nil }
                    })
                    ScrollView {
                        switch panel {
                        case .list(let tab): list(tab)
                        case .legend: legend
                        }
                    }
                    // The last row can scroll above the fade.
                    .scrollContentBottomMargin(Self.listFadeHeight)
                    // The rows fade out above the tab bar: its glass shows the text under it (PM,
                    // Monday "Explore museum: spaces list fade", 2026-10-28: 30 pt did not hide them).
                    .mask {
                        VStack(spacing: 0) {
                            Rectangle()
                            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: Self.listFadeHeight)
                            Color.clear.frame(height: proxy.safeAreaInsets.bottom + 16 + 50 + 6)
                        }
                    }
                }
                .foregroundStyle(Palette.ink)
                .frame(maxWidth: .infinity)
                .frame(height: panelHeight)
                .glassSurface(UnevenRoundedRectangle(topLeadingRadius: 40, topTrailingRadius: 40), strength: .frosted)
            }
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private func title(of panel: ExplorePanel) -> String {
        switch panel {
        case .list(let tab): tab.title
        case .legend: String(localized: "Map legend", bundle: .localized)
        }
    }

    /// The rows of `tab`, by level.
    private func list(_ tab: ExploreTab) -> some View {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            let groups = ExploreCatalog.byLevel(items(for: tab))
                            if groups.isEmpty {
                                Text(String(localized: "Nothing here yet.", bundle: .localized))
                                    .textStyle(.bodySmallRegular)
                                    .padding(.top, 20)
                            }
                            ForEach(groups) { group in
                                Text(String(localized: "Level \(Int(group.level))", bundle: .localized))
                                    .textStyle(.caption)
                                    .textCase(.uppercase)
                                    .tracking(1.5)
                                    .padding(.top, 20)
                                    .padding(.bottom, 4)
                                ForEach(group.items) { item in
                                    Button { show(item) } label: { ExploreRow(item: item, icons: amenityIcons) }
                                        .buttonStyle(.plain)
                                        .accessibilityIdentifier("exploreRow")
                                    Divider()
                                }
                            }
                        }
                        .padding(.horizontal, 24)
                        // Clear of the tab bar.
                        .padding(.bottom, 110)
                        // Field log only: the time from the tap on the tab to the list on screen.
                        .task(id: tab) {
                            guard let start = listRequestedAt else { return }
                            listRequestedAt = nil
                            FieldLog.log(MeasurementLog.listLine(tab: String(describing: tab), items: items(for: tab).count,
                                                                 milliseconds: MeasurementLog.milliseconds(since: start)))
                        }
    }

    /// The map legend of the PM's screen: the facilities and the galleries the museum's POIs use, with
    /// their map icons.
    private var legend: some View {
        HStack(alignment: .top, spacing: 20) {
            legendColumn(String(localized: "Facilities", bundle: .localized), catalog.legendFacilities)
            legendColumn(String(localized: "Galleries", bundle: .localized), catalog.legendGalleries)
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        // Clear of the tab bar.
        .padding(.bottom, 110)
    }

    private func legendColumn(_ title: String, _ entries: [ExploreLegendEntry]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).textStyle(.bodySmallRegular)
            ForEach(entries) { entry in
                HStack(spacing: 8) {
                    ExploreIcon.glyph(amenityID: entry.amenityID, title: entry.classification, icons: amenityIcons)
                        .frame(width: 30, height: 30)
                        .accessibilityHidden(true)
                    Text(entry.title).textStyle(.bodySmallBold)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func items(for tab: ExploreTab) -> [ExploreItem] {
        switch tab {
        case .spaces: catalog.spaces
        case .highlights: catalog.highlights
        case .amenities: catalog.amenities
        }
    }

    /// "8 spaces · 4 levels", "6 works", "12 amenities · 5 levels".
    private func summary(_ tab: ExploreTab) -> String {
        let items = items(for: tab)
        let levels = String(localized: "\(Set(items.map { $0.level.rounded() }).count) levels", bundle: .localized)
        switch tab {
        case .spaces: return String(localized: "\(items.count) spaces", bundle: .localized) + " · " + levels
        case .highlights: return String(localized: "\(items.count) works", bundle: .localized)
        case .amenities: return String(localized: "\(items.count) amenities", bundle: .localized) + " · " + levels
        }
    }

    // MARK: Map

    private func start() async {
        await MapStyle.waitForCanvas(of: session)
        session.onFeatureTap = { identifiers, coordinate in
            tapped(identifiers, at: ProximiioCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude))
        }
        mapLayers.attach(to: session)
        await load()
        // The lowest floor with a gallery, framed on the whole museum.
        show(level: catalog.spaces.map(\.level).min() ?? catalog.levels.first ?? 0)
        let outlines = catalog.spaces.map(\.framedPoints)
        let framed = PlaceFraming.nearTheMedianCentre(outlines, maximumMeters: venue.settings.exploreFramingMaximumMeters)
        let distances = PlaceFraming.distancesFromTheMedianCentre(of: outlines)
        let far = zip(catalog.spaces, distances).filter { $0.1 > (venue.settings.exploreFramingMaximumMeters ?? .infinity) }
            .map { "\($0.0.title) \(Int($0.1)) m" }
        FieldLog.log("explore frame: \(framed.count) of \(outlines.count) spaces · farthest \(Int(distances.max() ?? 0)) m"
            + (far.isEmpty ? "" : " · left out: " + far.joined(separator: ", ")))
        if let bounds = PlaceFraming.bounds(of: framed.flatMap { $0 }, minimumMeters: 60) {
            session.camera.fit(bounds: bounds, padding: mapInsets, animated: false)
        }
        isFramed = true
        await revealWhenDrawn()
    }

    /// Shows the map when the map library has nothing left to draw after the camera was set, or
    /// after `GADSettings.exploreMapRevealMaximumSeconds`.
    private func revealWhenDrawn() async {
        guard !isRevealed else { return }
        let framedAt = ContinuousClock.now
        // The library reports the idle map once. A map that was idle before the camera was set
        // draws the new frame without a report.
        let wasIdle = session.venueDrawing == .idle
        while !Task.isCancelled {
            let elapsed = Double(MeasurementLog.milliseconds(since: framedAt)) / 1000
            if let reason = Self.revealReason(elapsed: elapsed, isIdle: session.venueDrawing == .idle, wasIdleAtFrame: wasIdle,
                                              hasError: session.lastError != nil,
                                              maximumSeconds: venue.settings.exploreMapRevealMaximumSeconds) {
                return reveal(reason)
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    /// Seconds a map that was idle before the camera was set gets to draw the new frame.
    static let revealSettleSeconds: TimeInterval = 0.5

    /// Why the hidden map shows now, `elapsed` seconds after the camera was set; `nil` while it
    /// waits. Pure; covered by tests.
    static func revealReason(elapsed: TimeInterval, isIdle: Bool, wasIdleAtFrame: Bool, hasError: Bool, maximumSeconds: TimeInterval) -> String? {
        if hasError { return "map error" }
        if elapsed >= maximumSeconds { return "after the longest wait" }
        if wasIdleAtFrame { return elapsed >= revealSettleSeconds ? "drawn before the camera was set" : nil }
        return isIdle ? "venue drawn" : nil
    }

    private func reveal(_ reason: String) {
        guard !isRevealed else { return }
        isRevealed = true
        FieldLog.log("explore map shown: \(reason) · \(MeasurementLog.milliseconds(since: opened)) ms after the view started")
    }

    /// The lists, at the start and after a change of the venue data.
    private func load() async {
        let features = await venue.data.features()
        let geofences = await venue.data.geofences()
        let amenities = await venue.data.amenities()
        let allPlaces = VenuePlace.all(in: features, amenities: amenities)
        let entranceAmenityID = venue.settings.galleryEntranceAmenityID
        let places = VenuePlace.withoutGalleryEntrances(allPlaces, amenityID: entranceAmenityID)
        let scale = UIScreen.main.scale
        amenityIcons = Dictionary(amenities.compactMap { amenity in amenity.icon.flatMap { AmenityIcon.rasterImage($0, scale: scale) }.map { (amenity.id, $0) } },
                                  uniquingKeysWith: { first, _ in first })
        let categories = Dictionary(amenities.compactMap { amenity in amenity.title.map { (amenity.id, $0) } },
                                    uniquingKeysWith: { first, _ in first })
        let levelChangers = LevelChangerPlace.all(in: features)
        let usedAmenities = Set(allPlaces.compactMap(\.amenityID) + levelChangers.compactMap(\.amenityID))
        VenueTitles.update(amenities: amenities, used: usedAmenities, enabled: venue.settings.usesVenueAmenityTitles,
                           untaggedLanguage: venue.settings.venueDataLanguage)
        if VenueGlyphs.update(amenities: amenities, used: usedAmenities, icons: amenityIcons, enabled: venue.settings.usesVenueAmenityIcons) {
            mapLayers.kindGlyphsChanged()
        }
        let destinations = Gallery.destinations(geofences: geofences, places: places, features: features)
        let polygons = destinations.values.filter { $0.polygon != nil }.count
        FieldLog.log("explore: \(destinations.count) galleries · \(polygons) filled on their polygon, \(destinations.count - polygons) on their geofence · \(Gallery.polygonOutlines(features: features).count) gallery polygons in the venue data")
        // Legend and space category names in the app language: the amenity's title_i18n, else its
        // metadata.title_i18n, else its untagged title for the venue data language, else the English
        // title (T-2026, operator 2026-12-03). Galleries are still classified on the English title.
        let language = AppLanguage.current
        let names = Dictionary(amenities.compactMap { amenity -> (String, String)? in
            let titles = VenueTitles.titles(of: amenity, untaggedLanguage: venue.settings.venueDataLanguage)
            return (VenueTitles.title(in: titles, language: language) ?? amenity.title).map { (amenity.id, $0) }
        }, uniquingKeysWith: { first, _ in first })
        // The venue's names for the lift and staircase legend rows when the data has them, else the
        // package's text.
        let levelChangerTitles = ["elevator": VenueTitles.title(for: .elevator), "staircase": VenueTitles.title(for: .stairs)]
            .compactMapValues { $0 }
        catalog = ExploreCatalog(places: places, destinations: destinations,
                                 categories: categories, names: names,
                                 levelChangerTypes: Set(levelChangers.map(\.featureType)),
                                 levelChangerTitles: levelChangerTitles, facilities: .facilities(amenities))
        mapLayers.updateLevelChangers(levelChangers, amenityIcons: LevelChangerPlace.amenityIcons(of: amenities, icons: amenityIcons))
        mapLayers.updateCones(VenueCone.all(in: features))
        // The artworks are not drawn: the galleries and the Highlights list show them. Nor are the
        // amenities: the Amenities list and the callout show them (PM, Monday "Explore museum view:
        // default map view", 2026-10-26). Nor are the gallery entrances.
        let amenityPlaces = places.filter { place in !place.isArtwork && AmenityKind.allCases.contains { $0.matches(place) } }
        hiddenFeatureIDs = Set(levelChangers.map(\.id)).union(places.filter(\.isArtwork).map(\.id)).union(amenityPlaces.map(\.id))
            .union(VenuePlace.galleryEntranceIDs(in: allPlaces, amenityID: entranceAmenityID))
        applyHiddenFeatures()
        if let current = selected {
            selected = catalog.all.first { $0.id == current.id }
        }
        applyMapLayers()
    }

    private func show(level: Double) {
        session.select(floor: FloorKey(level: level))
        self.level = level
        if let selected, !VenueLevel.same(selected.level, level) { self.selected = nil }
        applyMapLayers()
    }

    /// Closes the list, shows `item`'s floor and opens its card. The place is framed around the
    /// callout's target point (`ExploreCalloutLayout`).
    private func show(_ item: ExploreItem) {
        panel = nil
        show(level: item.level)
        selected = item
        guard let bounds = PlaceFraming.bounds(of: ExploreCalloutLayout.framedPoints(of: item), minimumMeters: venue.settings.amenityFramingMinimumMeters) else { return }
        session.camera.fit(bounds: bounds, padding: ExploreCalloutLayout.framingInsets(in: mapSize), animated: true)
    }

    /// A tap on a POI of the lists or inside a gallery opens its card; elsewhere it closes the card.
    private func tapped(_ identifiers: [String], at coordinate: ProximiioCoordinate) {
        let all = catalog.all
        if let item = identifiers.lazy.compactMap({ id in all.first { $0.id == id } }).first
            ?? catalog.space(at: coordinate, level: level) {
            show(item)
        } else {
            panel = nil
            selected = nil
        }
    }

    /// The selected place's own POI is not drawn: the callout's dot marks it.
    private func applyHiddenFeatures() {
        session.hiddenFeatureIDs = hiddenFeatureIDs.union(selected.map { [$0.id] } ?? [])
    }

    /// The galleries of the shown floor. A selected place, an amenity too, is the callout's black dot
    /// (PM, Monday "Explore Museum view: gallery POI view", 2026-10-27: no red marker).
    private func applyMapLayers() {
        let focus = selected?.kind == .space ? selected?.id : nil
        let fills = catalog.spaces.compactMap { item -> JourneyMapLayers.GalleryFill? in
            item.gallery.map { JourneyMapLayers.GalleryFill(gallery: $0, style: focus == nil || focus == item.id ? .destination : .visited) }
        }
        mapLayers.update(fills: fills, level: level)
    }
}

/// A row of the lists: the icon, the title and its lines, and the level.
private struct ExploreRow: View {
    let item: ExploreItem
    let icons: [String: UIImage]

    var body: some View {
        HStack(spacing: 16) {
            if item.kind != .highlight {
                ExploreIcon(item: item, icons: icons)
            }
            ExploreText(item: item)
            Spacer(minLength: 8)
            Text(GuidanceText.floorLabel(item.level)).textStyle(.bodyBold)
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}

/// The card of a place picked on the map (PM, Monday "Explore Museum view: gallery POI view",
/// 2026-10-26): over the map above the place, a line down to the place, and the place as a black dot
/// in a translucent ring. The title is on the card only, not under the dot (operator, 2026-12-02).
/// In the design's 402 × 874 pt frame the place is at
/// (124.5, 657) and the card's bottom 55 pt above it, 32 pt from the sides. The map frames the place
/// there (`ExploreCalloutLayout`); the line and the dot follow the place when the visitor moves the map.
private struct ExploreCallout: View {
    let item: ExploreItem
    let session: ProximiioMapSession
    let icons: [String: UIImage]
    /// Where the place goes (`ExploreCalloutLayout.target(in:)`).
    let target: CGPoint
    /// Shows a "Play video" button on a gallery's card when set (threaded from `ProximiExploreView`).
    let onPlayVideo: ((String?, String) -> Void)?
    let onClose: () -> Void

    var body: some View {
        TimelineView(.animation) { _ in
            let point = projectedPoint ?? target
            let cardBottom = target.y - 55
            ZStack(alignment: .topLeading) {
                Group {
                    if point.y > cardBottom {
                        Rectangle()
                            .fill(Palette.ink)
                            .frame(width: 1, height: point.y - cardBottom)
                            .position(x: point.x, y: (cardBottom + point.y) / 2)
                    }
                    marker.position(point)
                }
                .foregroundStyle(Palette.ink)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                // The dot and line are placed with `.position(x:)` from the map view's screen
                // coordinates (`mapView.convert`, origin at the left). The map runs left to right
                // (`ProximiMapPresenter`), but in Arabic this overlay is right to left, where
                // `.position(x:)` measures from the right — so the dot mirrored to the wrong place
                // (Annina, 2026-12-02). Place these in left-to-right, like the map; the card below
                // keeps the app language.
                .environment(\.layoutDirection, .leftToRight)
                ExploreCard(item: item, icons: icons, onPlayVideo: onPlayVideo, onClose: onClose)
                    .padding(.horizontal, 32)
                    .frame(maxWidth: .infinity)
                    .frame(height: max(0, cardBottom), alignment: .bottom)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// The black dot in a ring at 30 % with a white border.
    private var marker: some View {
        ZStack {
            Circle().fill(Palette.ink.opacity(0.3)).frame(width: 21, height: 21)
            Circle().strokeBorder(Palette.white.opacity(0.7), lineWidth: 1).frame(width: 23, height: 23)
            Circle().fill(Palette.ink).frame(width: 8.27, height: 8.27)
        }
    }

    /// The place on the map view.
    private var projectedPoint: CGPoint? {
        guard let mapView = session.canvas?.mapView else { return nil }
        let coordinate = CLLocationCoordinate2D(latitude: item.coordinate.latitude, longitude: item.coordinate.longitude)
        return mapView.convert(coordinate, toPointTo: mapView)
    }
}

/// Where `ExploreCallout` puts the place.
enum ExploreCalloutLayout {
    /// Where the place goes on a map of `size`. Pure; covered by tests.
    static func target(in size: CGSize) -> CGPoint {
        CGPoint(x: size.width * 124.5 / 402, y: size.height * 657 / 874)
    }

    /// The item's framed points mirrored around its place, so the frame's centre is the place and the
    /// fit puts the place on the target. Pure; covered by tests.
    static func framedPoints(of item: ExploreItem) -> [ProximiioCoordinate] {
        let place = item.coordinate
        return item.framedPoints.flatMap { point in
            [point, ProximiioCoordinate(latitude: 2 * place.latitude - point.latitude, longitude: 2 * place.longitude - point.longitude)]
        }
    }

    /// The padding that frames the place in a box around `target(in:)`, clear of the level title
    /// and the tab bar. Pure; covered by tests.
    static func framingInsets(in size: CGSize) -> UIEdgeInsets {
        guard size.width > 100, size.height > 400 else { return UIEdgeInsets(top: 130, left: 30, bottom: 120, right: 30) }
        let point = target(in: size)
        let halfWidth = point.x - 16
        let halfHeight = max(40, min(point.y - 140, size.height - point.y - 110))
        return UIEdgeInsets(top: point.y - halfHeight, left: point.x - halfWidth,
                            bottom: size.height - point.y - halfHeight, right: size.width - point.x - halfWidth)
    }
}

/// The card of a place on the map: the icon, the title and its lines, the level and a close button.
private struct ExploreCard: View {
    let item: ExploreItem
    let icons: [String: UIImage]
    /// Set for a gallery with a "Play video" button; its action gets the gallery's id.
    let onPlayVideo: ((String?, String) -> Void)?
    let onClose: () -> Void

    /// Whether the card shows a "Play video" button: a gallery card with a video action set, when the
    /// gallery is open (`metadata.status` "open", operator T-2027). The action gets the gallery's
    /// `remote_id` (or `nil`) and the POI id (Nagarro, 2026-12-02).
    private var showsVideoButton: Bool {
        onPlayVideo != nil && item.kind == .space && item.galleryIsOpen
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                if item.kind != .highlight {
                    ExploreIcon(item: item, icons: icons)
                }
                ExploreText(item: item, isCard: true)
                Spacer(minLength: 8)
                Text(GuidanceText.floorLabel(item.level)).textStyle(.bodyBold)
            }
            .padding(.trailing, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            if showsVideoButton {
                Button {
                    FieldLog.log("explore: play video · remote_id \(item.remoteID ?? "none") · poi \(item.id)")
                    onPlayVideo?(item.remoteID, item.id)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "play.fill").font(.system(size: 13, weight: .semibold))
                        Text("Play video", bundle: .localized).textStyle(.bodyBold)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .foregroundStyle(Palette.white)
                    .background(Palette.ink, in: RoundedRectangle(cornerRadius: 12))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("explorePlayVideo")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topTrailing) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 36, height: 36)
            }
            .accessibilityLabel(Text("Close", bundle: .localized))
        }
        .foregroundStyle(Palette.ink)
        .glassSurface(RoundedRectangle(cornerRadius: 16), strength: .frosted)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("exploreCard")
    }
}

/// The title (italic for an artwork) and the lines under it. The card's text is larger than the
/// list's: Bold 18 and Regular 16 (Figma frame 12129:102006).
private struct ExploreText: View {
    let item: ExploreItem
    var isCard = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.title)
                .italic(item.kind == .highlight)
                .textStyle(isCard ? .largeBodyBold : .bodyBold)
            ForEach(item.lines, id: \.self) { line in
                Text(line).textStyle(isCard ? .bodyRegular : .bodySmallRegular)
            }
        }
        .multilineTextAlignment(.leading)
    }
}

/// The icon in a white circle: the glyph of an amenity kind (`GADIcon.image`), else the icon of the POI's
/// amenity in the venue data (the icon the map draws), else a symbol for the gallery's category.
private struct ExploreIcon: View {
    let item: ExploreItem
    let icons: [String: UIImage]

    var body: some View {
        Group {
            if case .amenity(let kind) = item.kind {
                kind.icon.image.resizable().scaledToFit().frame(width: 22, height: 22)
            } else if let id = item.amenityID, let image = icons[id] {
                // The data's icon is a 30 px marker, a white circle with the glyph: it fills the
                // circle.
                Image(uiImage: image).resizable().interpolation(.high).scaledToFit().frame(width: 44, height: 44)
            } else {
                Image(systemName: ExploreItem.symbol(for: item.categoryKey)).font(.system(size: 18, weight: .medium))
            }
        }
        .foregroundStyle(Palette.ink)
        .frame(width: 44, height: 44)
        .background(Palette.white, in: Circle())
        .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
        .accessibilityHidden(true)
    }
}

extension ExploreIcon {
    /// The legend's glyph of an amenity: the design's glyph of its kind, else its icon in the venue
    /// data, else a symbol for a gallery category.
    @ViewBuilder static func glyph(amenityID: String, title: String, icons: [String: UIImage]) -> some View {
        if let kind = AmenityKind.kind(forAmenityID: amenityID, title: title) {
            kind.icon.image.resizable().scaledToFit().foregroundStyle(Palette.ink).padding(4)
        } else if let image = icons[amenityID] {
            Image(uiImage: image).resizable().interpolation(.high).scaledToFit()
        } else {
            Image(systemName: ExploreItem.symbol(for: title)).resizable().scaledToFit().foregroundStyle(Palette.ink)
        }
    }
}
