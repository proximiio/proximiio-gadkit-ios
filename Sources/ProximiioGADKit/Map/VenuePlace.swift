//
//  VenuePlace.swift
//  ProximiioGADKit
//
//  A point of interest the visitor can open and route to. Built from
//  `Proximiio.features()`, the local cache that `loadRouteNetwork()` fills. Same rules as
//  proximiio-blueiot-minimal-ios `VenuePOI`. Title, description and artist are read from
//  `title_i18n`, `description_i18n` and `metadata.artist_name` for the app language
//  (`AppLanguage.current`) when the feature has them. A change of the app language needs the
//  places read again.
//
import Foundation
import Proximiio

struct VenuePlace: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    /// Every title of the POI: the values of `title_i18n`, `title` and `name`. A journey stop with
    /// one of them takes `title` (`VisitPlan.retitled`).
    var titles: Set<String> = []
    /// Feature `description`, if set in Proximi.io Portal.
    let details: String?
    let coordinate: ProximiioCoordinate
    /// Floor level. `computeRoute` takes it as `toLevel`.
    let level: Double
    /// Amenity id, `<category>:<amenity>`, or `nil`.
    let amenityID: String?
    /// The customer's id (`remote_id`): an artwork's collection id such as "GAD.2010.00033".
    /// The artwork's geofence holds the same value.
    var remoteID: String?
    /// True for an artwork: the artwork amenity, an `artwork_id` in `metadata`, or a collection id
    /// in `remote_id`.
    var isArtwork = false
    /// First entry of the feature's `images` property, if it is an absolute URL.
    var imageURL: URL?
    /// `metadata.artist_name`: the artist shown under an artwork's title. A string, or an i18n
    /// object like `title_i18n`.
    var artist: String?
    /// `metadata.augmented_reality` or `metadata.has_ar`: the artwork has an AR view ("AR" in the
    /// journey list and on the stop card).
    var hasAR = false
    /// `metadata.audio` or `metadata.has_audio`: the artwork has audio (a note in the journey list
    /// and on the stop card).
    var hasAudio = false
    /// `place_id`: the venue (building) of the POI. The GAD organisation has the Guggenheim and the
    /// DCT office.
    var placeID: String?
    /// `metadata.gallery_id`: the gallery of an artwork. The gallery's POI holds the same value in
    /// `remote_id` (`Gallery.names(places:)`).
    var galleryID: String?
    /// `metadata.status` of a gallery POI ("open" or "closed"). The Explore card shows "Play video"
    /// only for an open gallery (operator, T-2027, 2026-12-03). An artwork's status ("published") does
    /// not apply.
    var status: String?
    /// `included_amenities`: the amenity ids the POI is also listed under, such as the highlight
    /// amenity (`highlightAmenityID`).
    var includedAmenityIDs: [String] = []
    /// The design's kind of the POI's amenity (`AmenityKind.kinds(of:)`), from the amenity catalogue.
    /// The search shortcuts, the Explore Museum amenities and the legend match POIs by it, never by
    /// the POI's title (PM, Monday "Amenity search & Map legend views", 2026-10-28: the prayer room
    /// shortcut led to the artwork "Endless Prayers XIII").
    var amenityKind: AmenityKind?

    /// The "Highlight" amenity of the GAD data: a highlight artwork lists it in
    /// `included_amenities` (PM, Monday "Explore museum view", 2026-10-15).
    static let highlightAmenityID = "7405e6e6-d9f6-4146-adda-de6adbf4a8a1:d2eeebf0-1987-4fe8-80d2-842680bdb0dc"

    /// True for a highlight artwork of the Explore Museum map.
    var isHighlight: Bool { includedAmenityIDs.contains(Self.highlightAmenityID) }

    /// The POI's `metadata.status` is "open" (trimmed, case-insensitive): an open gallery whose Explore
    /// card may show "Play video" (T-2027). A missing status or any other value is not open.
    var isOpenGallery: Bool { status?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "open" }

    /// Every point POI in `features`, sorted by title, with the kind of its amenity among `amenities`.
    static func all(in features: [ProximiioFeature], amenities: [ProximiioAmenity]) -> [VenuePlace] {
        let places = features
            .compactMap(VenuePlace.init(feature:))
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        return withAmenityKinds(places, amenities: amenities)
    }

    /// `places` with `amenityKind` set from `amenities`. Pure; covered by tests.
    static func withAmenityKinds(_ places: [VenuePlace], amenities: [ProximiioAmenity]) -> [VenuePlace] {
        let kinds = AmenityKind.kinds(of: amenities)
        return places.map { place in
            var place = place
            place.amenityKind = place.amenityID.flatMap { kinds[$0] }
            return place
        }
    }

    /// The place under a map tap. `identifiers` are the feature ids from
    /// `ProximiioMapSession.onFeatureTap`, topmost first. The first id that matches wins.
    static func place(under identifiers: [String], in places: [VenuePlace]) -> VenuePlace? {
        for identifier in identifiers {
            if let place = places.first(where: { $0.id == identifier }) { return place }
        }
        return nil
    }

    /// The place with `id`: the feature id, or the feature's `properties.id`. On Proximi.io data the
    /// feature id is `<organisation id>:<properties.id>`; proximiio-mcp returns `properties.id`
    /// (GAD data, 2026-10-27). Pure; covered by tests.
    static func place(withID id: String, in places: [VenuePlace]) -> VenuePlace? {
        places.first { $0.id == id } ?? places.first { $0.id.hasSuffix(":" + id) }
    }

    /// `places` without the gallery entrance POIs (amenity `amenityID`,
    /// `GADSettings.galleryEntranceAmenityID`). The maps and the search do not show them; `galleryNearby`
    /// measures from them (PM, Monday "Entry POIs, connected to gallery", 2026-11-15). Pure; covered by
    /// tests.
    static func withoutGalleryEntrances(_ places: [VenuePlace], amenityID: String) -> [VenuePlace] {
        places.filter { $0.amenityID != amenityID }
    }

    /// The ids of the gallery entrance POIs of `places` (amenity `amenityID`). Pure; covered by tests.
    static func galleryEntranceIDs(in places: [VenuePlace], amenityID: String) -> Set<String> {
        Set(places.filter { $0.amenityID == amenityID }.map(\.id))
    }

    /// Case- and diacritic-insensitive substring match on the title. An empty query matches all.
    static func matching(_ query: String, in places: [VenuePlace]) -> [VenuePlace] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return places }
        return places.filter { $0.title.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    /// The amenity of artwork POIs in the GAD organisation (PM, Monday 2026-10-12).
    static let artworkAmenityID = "7405e6e6-d9f6-4146-adda-de6adbf4a8a1:f2d78fac-23be-4f24-b5aa-571809e9e99d"

    /// True for a POI with the artwork amenity, an `artwork_id` in `metadata`, or a collection id
    /// ("GAD.2018.00034") in `remote_id`. Test artworks have no `artwork_id`. Gallery and amenity
    /// POIs have none of the three.
    static func isArtwork(amenityID: String? = nil, metadata: JSONValue?, remoteID: String? = nil) -> Bool {
        if amenityID == artworkAmenityID { return true }
        if let remoteID, remoteID.wholeMatch(of: /GAD\.\d{4}\.\d+/) != nil { return true }
        guard case .object(let metadata)? = metadata else { return false }
        return text(metadata["artwork_id"]) != nil
    }

    /// `nil` for every feature that is not a point POI.
    init?(feature: ProximiioFeature) {
        guard feature.propertyType == "poi",
              let geometry = feature.geometry,
              geometry.type == "Point",
              let pair = geometry.coordinates.arrayValue,
              pair.count >= 2,
              // GeoJSON order is [longitude, latitude].
              let longitude = pair[0].doubleValue,
              let latitude = pair[1].doubleValue,
              longitude.isFinite, latitude.isFinite
        else { return nil }

        id = feature.id
        let properties = feature.properties
        title = Self.localized(properties?["title_i18n"])
            ?? Self.text(properties?["title"])
            ?? Self.text(properties?["name"])
            ?? feature.id
        titles = Self.titles([properties?["title_i18n"], properties?["title"], properties?["name"]])
        details = Self.localized(properties?["description_i18n"]) ?? Self.text(properties?["description"])
        coordinate = ProximiioCoordinate(latitude: latitude, longitude: longitude)
        level = feature.level ?? 0
        amenityID = Self.text(feature.properties?["amenity"])
        remoteID = Self.text(properties?["remote_id"])
        placeID = Self.text(properties?["place_id"])
        isArtwork = Self.isArtwork(amenityID: amenityID, metadata: properties?["metadata"], remoteID: remoteID)
        if case .object(let metadata)? = properties?["metadata"] {
            artist = Self.localized(metadata["artist_name"]) ?? Self.text(metadata["artist_name"])
            // AR follows `has_ar_experience` only: the field Nagarro's system sends on every artwork
            // (client/DCT decision, 2026-12-02). The editor's `augmented_reality` and the geo-api-derived
            // `has_ar` are no longer read; they caused artworks disabled in the editor to still show AR.
            hasAR = Self.flag(metadata["has_ar_experience"])
            // Audio keeps the editor's `audio`/`has_audio` keys ("enabled" since 2026-10-15).
            hasAudio = Self.flag(metadata["audio"]) || Self.flag(metadata["has_audio"])
            galleryID = Self.text(metadata["gallery_id"])
            status = Self.text(metadata["status"])
        }
        if case .array(let included)? = properties?["included_amenities"] {
            includedAmenityIDs = included.compactMap(Self.text)
        }
        if case .array(let images)? = properties?["images"], let first = images.first.flatMap(Self.text),
           let url = URL(string: first), url.scheme != nil {
            imageURL = url
        }
    }

    init(id: String, title: String, details: String? = nil, coordinate: ProximiioCoordinate, level: Double,
         amenityID: String? = nil, remoteID: String? = nil) {
        self.id = id
        self.title = title
        self.details = details
        self.coordinate = coordinate
        self.level = level
        self.amenityID = amenityID
        self.remoteID = remoteID
    }

    /// The non-empty strings among `values`: strings, and the values of i18n objects. Pure; covered
    /// by tests.
    static func titles(_ values: [JSONValue?]) -> Set<String> {
        Set(values.flatMap { value -> [String] in
            if case .object(let translations)? = value { return translations.values.compactMap(text) }
            return text(value).map { [$0] } ?? []
        })
    }

    /// The value for the app language (`AppLanguage.current`) from an i18n object such as
    /// `{"en": "Café", "ar": "المقهى"}`. `nil` when the object has no non-empty value for it.
    static func localized(_ value: JSONValue?, language: String? = AppLanguage.current) -> String? {
        guard case .object(let translations)? = value, let language else { return nil }
        let base = String(language.prefix(while: { $0 != "-" }))
        return text(translations[language]) ?? text(translations[base])
    }

    /// `true`, `"true"`, `"enabled"` or a non-zero number. Pure; covered by tests.
    static func flag(_ value: JSONValue?) -> Bool {
        switch value {
        case .bool(let flag)?: flag
        case .string(let text)?: ["true", "enabled"].contains(text.trimmingCharacters(in: .whitespaces).lowercased())
        case .number(let number)?: number != 0
        default: false
        }
    }

    private static func text(_ value: JSONValue?) -> String? {
        guard let text = value?.stringValue, !text.isEmpty else { return nil }
        return text
    }
}
