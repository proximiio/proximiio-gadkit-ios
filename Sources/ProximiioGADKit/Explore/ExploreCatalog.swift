//
//  ExploreCatalog.swift
//  ProximiioGADKit
//
//  The lists of the Explore Museum map (Figma "Explore Museum", node 12129:102006; PM screens
//  2026-10-23), each grouped by level:
//
//  - Spaces: the galleries. The gallery geofence (`geofence_type` gallery) gives the outline; the
//    POI with the same `remote_id` gives the name, the level, the category (its amenity, such as
//    "Thematic Gallery") and the description (`Gallery.destinations`).
//  - Highlights: the artworks that list the highlight amenity in `included_amenities`.
//  - Amenities: the POIs of an `AmenityKind` other than stairs and lifts.
//  - The map legend: each amenity a museum POI uses, other than artworks. Galleries are the amenities
//    of the spaces and the amenities named "… Gallery", "… Exhibition" or "Learning …"; the others are
//    facilities, with "Elevator" and "Stairs" when the venue has lifts or staircases
//    (`LevelChangerPlace`, features of their own, not POIs).
//
//  The GAD organisation also holds the DCT office. Only the POIs with the `place_id` of the gallery
//  POIs are listed.
//
import Foundation
import Proximiio

/// A row of the Explore Museum lists and the place its card shows.
struct ExploreItem: Identifiable, Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case space
        case highlight
        case amenity(AmenityKind)
    }

    /// The POI's id.
    let id: String
    /// The POI's `remote_id` (the gallery GUID). `nil` when the POI has none or it is empty.
    var remoteID: String?
    let kind: Kind
    let title: String
    /// The lines under the title: a space's category and description; a highlight's artist and
    /// gallery.
    let lines: [String]
    let level: Double
    let coordinate: ProximiioCoordinate
    /// A space's outline: its polygon feature, else its geofence (`GalleryDestination.shown`).
    var gallery: Gallery?
    /// A space's category line, the title of its POI's amenity in the app language.
    var category: String?
    /// The untranslated title of the category, for `symbol(for:)` and classification.
    var categoryKey: String?
    /// The POI's amenity, for its icon in the venue data.
    var amenityID: String?
    /// A space whose gallery POI is open (`metadata.status` "open"): its card may show "Play video"
    /// (operator, T-2027). `false` for a closed gallery, a missing status, highlights and amenities.
    var galleryIsOpen: Bool = false

    /// The points the map frames for this item: the outline of a space, else the POI.
    var framedPoints: [ProximiioCoordinate] {
        if let ring = gallery?.ring, !ring.isEmpty { return ring }
        return [coordinate]
    }
    /// The SF Symbol of a space's category: a palette for a single-artist gallery, a grid for a
    /// thematic one, a star for Learning & Engagement, columns for any other space. Pure; covered by
    /// tests.
    static func symbol(for category: String?) -> String {
        let category = category?.lowercased() ?? ""
        if category.contains("single") { return "paintpalette.fill" }
        if category.contains("thematic") { return "square.grid.2x2.fill" }
        if category.contains("learning") { return "star.circle.fill" }
        return "building.columns.fill"
    }
}

/// An amenity of the map legend.
struct ExploreLegendEntry: Identifiable, Equatable, Sendable {
    let amenityID: String
    /// Shown in the legend, in the app language.
    let title: String
    /// The untranslated amenity title, for classifying the entry and choosing its glyph.
    let classification: String

    var id: String { amenityID }
}

/// The Explore Museum lists of the museum.
struct ExploreCatalog: Equatable, Sendable {
    var spaces: [ExploreItem] = []
    var highlights: [ExploreItem] = []
    var amenities: [ExploreItem] = []
    var legendGalleries: [ExploreLegendEntry] = []
    var legendFacilities: [ExploreLegendEntry] = []

    /// `categories` maps an amenity id to its untranslated title, used to classify galleries and to
    /// choose a gallery's symbol. `names` maps the same ids to the title in the app language, shown in
    /// the legend and the space category line; it falls back to `categories` for an id it lacks.
    /// `levelChangerTypes` are the feature types of the venue's lifts and staircases, and
    /// `levelChangerTitles` their names in the app language (keys `elevator`, `staircase`), else the
    /// package's text. `facilities` chooses and orders the Amenities list and the legend's facilities
    /// (`in_facilities`, `facilities_order`). Pure; covered by tests.
    init(places: [VenuePlace], destinations: [String: GalleryDestination], categories: [String: String],
         names: [String: String] = [:], levelChangerTypes: Set<String> = [], levelChangerTitles: [String: String] = [:],
         facilities: AmenityListing = .all) {
        let byID = Dictionary(places.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let museum = Self.museumPlaceID(destinations: destinations, places: byID)
        let inMuseum = { (place: VenuePlace) in museum == nil || place.placeID == museum }

        spaces = destinations.values.compactMap { destination in
            guard let poi = byID[destination.placeID], inMuseum(poi) else { return nil }
            let categoryKey = poi.amenityID.flatMap { categories[$0] }
            let category = poi.amenityID.flatMap { names[$0] } ?? categoryKey
            // The POI's description, else its category (PM, Monday "Explore Museum view: gallery POI
            // view", 2026-10-26).
            let line = poi.details ?? category
            return ExploreItem(
                id: poi.id, remoteID: poi.remoteID, kind: .space, title: destination.gallery.name,
                lines: line.map { [$0] } ?? [],
                level: poi.level, coordinate: destination.entry, gallery: destination.shown, category: category,
                categoryKey: categoryKey, amenityID: poi.amenityID, galleryIsOpen: poi.isOpenGallery
            )
        }
        .sorted(by: Self.order)

        // By the gallery's id (`gallery_id`): the outline can be the gallery's polygon feature.
        let galleryNames = Dictionary(destinations.values.compactMap { destination -> (String, String)? in
            guard let poi = byID[destination.placeID], inMuseum(poi) else { return nil }
            return (destination.id, destination.gallery.name)
        }, uniquingKeysWith: { first, _ in first })
        highlights = places.filter { $0.isHighlight && inMuseum($0) }.map { place in
            ExploreItem(
                id: place.id, kind: .highlight, title: place.title,
                lines: [place.artist, place.galleryID.flatMap { galleryNames[$0] }].compactMap { $0 },
                level: place.level, coordinate: place.coordinate
            )
        }
        .sorted(by: Self.order)

        amenities = places.compactMap { place in
            guard !place.isArtwork, inMuseum(place),
                  let kind = AmenityKind.allCases.first(where: { $0.matches(place) }),
                  kind != .stairs, kind != .elevator, facilities.rank(of: place.amenityID) != nil else { return nil }
            return ExploreItem(id: place.id, kind: .amenity(kind), title: place.title, lines: place.details.map { [$0] } ?? [],
                               level: place.level, coordinate: place.coordinate, amenityID: place.amenityID)
        }
        .sorted { a, b in
            // Level, then the data's order, then title.
            if a.level != b.level { return a.level < b.level }
            let rankA = facilities.rank(of: a.amenityID) ?? 0, rankB = facilities.rank(of: b.amenityID) ?? 0
            if rankA != rankB { return rankA < rankB }
            return Self.order(a, b)
        }

        let galleryAmenities = Set(spaces.compactMap(\.amenityID))
        let used = Set(places.filter { !$0.isArtwork && inMuseum($0) }.compactMap(\.amenityID))
        let entries = used.compactMap { id -> ExploreLegendEntry? in
            guard let classification = categories[id] else { return nil }
            return ExploreLegendEntry(amenityID: id, title: names[id] ?? classification, classification: classification)
        }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        // Classify on the untranslated title so the gallery regex still matches once the title is Arabic.
        let isGallery = { (entry: ExploreLegendEntry) in
            galleryAmenities.contains(entry.amenityID)
                || entry.classification.range(of: #"gallery|exhibition|learning"#, options: [.regularExpression, .caseInsensitive]) != nil
        }
        legendGalleries = entries.filter(isGallery)
        let classifications = Set(entries.map { $0.classification.lowercased() })
        // A lift or staircase entry ranks as the amenity named after its feature type. It shows the
        // venue's name for the type when the data has one (`levelChangerTitles`), else the package's text.
        let changers = [("elevator", String(localized: "Elevator", bundle: .localized)),
                        ("staircase", String(localized: "Stairs", bundle: .localized))]
            .filter { levelChangerTypes.contains($0.0) && !classifications.contains($0.1.lowercased()) }
            .compactMap { type, english in
                facilities.rank(ofTitle: type).map { rank in
                    (ExploreLegendEntry(amenityID: "level-changer-\(type)", title: levelChangerTitles[type] ?? english,
                                        classification: english), rank)
                }
            }
        let ranked = entries.filter { !isGallery($0) }.compactMap { entry in facilities.rank(of: entry.amenityID).map { (entry, $0) } }
        legendFacilities = (ranked + changers)
            .sorted { $0.1 != $1.1 ? $0.1 < $1.1 : $0.0.title.localizedStandardCompare($1.0.title) == .orderedAscending }
            .map(\.0)
    }

    init() {}

    /// The levels with a space or an amenity, lowest first.
    var levels: [Double] {
        Array(Set((spaces + amenities + highlights).map { $0.level.rounded() })).sorted()
    }

    /// Every item of the catalogue, for a tap on the map.
    var all: [ExploreItem] { spaces + highlights + amenities }

    /// The space whose outline holds `coordinate` on `level`.
    func space(at coordinate: ProximiioCoordinate, level: Double) -> ExploreItem? {
        spaces.first { $0.gallery?.contains(coordinate, level: level) == true }
    }

    /// The items of one level.
    struct LevelGroup: Identifiable, Equatable {
        let level: Double
        let items: [ExploreItem]

        var id: Double { level }
    }

    /// `items` by level, lowest first. Pure; covered by tests.
    static func byLevel(_ items: [ExploreItem]) -> [LevelGroup] {
        Dictionary(grouping: items, by: { $0.level.rounded() })
            .sorted { $0.key < $1.key }
            .map { LevelGroup(level: $0.key, items: $0.value) }
    }

    /// The `place_id` most of the gallery POIs share: the museum.
    private static func museumPlaceID(destinations: [String: GalleryDestination], places: [String: VenuePlace]) -> String? {
        let counts = destinations.values.compactMap { places[$0.placeID]?.placeID }.reduce(into: [String: Int]()) { $0[$1, default: 0] += 1 }
        return counts.max { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) }?.key
    }

    /// Level, then title.
    private static func order(_ a: ExploreItem, _ b: ExploreItem) -> Bool {
        if a.level != b.level { return a.level < b.level }
        return a.title.localizedStandardCompare(b.title) == .orderedAscending
    }
}
