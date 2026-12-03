//
//  ArtworkMetadataTests.swift
//  ProximiioGADKitTests
//
import Foundation
import Proximiio
import Testing
@testable import ProximiioGADKit

struct ArtworkMetadataTests {
    private func place(metadata: String) throws -> VenuePlace {
        let json = """
        {"type": "Feature", "id": "a", "geometry": {"type": "Point", "coordinates": [54.4, 24.5]},
         "properties": {"type": "poi", "title": "Untitled (Mirrored Room)", "level": 1, "metadata": \(metadata)}}
        """
        let feature = try JSONDecoder().decode(ProximiioFeature.self, from: Data(json.utf8))
        return try #require(VenuePlace(feature: feature))
    }

    @Test func readsTheGalleryID() throws {
        let place = try place(metadata: #"{"artwork_id": "x", "gallery_id": "e07fe5d7"}"#)
        #expect(place.galleryID == "e07fe5d7")
    }

    @Test func readsTheGalleryStatus() throws {
        #expect(try place(metadata: #"{"status": "open"}"#).isOpenGallery)
        // Trimmed and case-insensitive.
        #expect(try place(metadata: #"{"status": " Open "}"#).isOpenGallery)
        #expect(try !place(metadata: #"{"status": "closed"}"#).isOpenGallery)
        // A missing status or any other value is not open.
        #expect(try !place(metadata: #"{"artwork_id": "x"}"#).isOpenGallery)
        #expect(try place(metadata: #"{"status": "open"}"#).status == "open")
    }

    @Test func readsArtistAndBadges() throws {
        let place = try place(metadata: #"{"artist_name": "Lucas Samaras", "has_ar_experience": true, "has_audio": "true"}"#)
        #expect(place.artist == "Lucas Samaras")
        #expect(place.hasAR)
        #expect(place.hasAudio)
    }

    @Test func arFollowsHasARExperienceAsAString() throws {
        let place = try place(metadata: #"{"has_ar_experience": "true"}"#)
        #expect(place.hasAR)
    }

    @Test func arExperienceFalseGivesNoAR() throws {
        let place = try place(metadata: #"{"has_ar_experience": false}"#)
        #expect(!place.hasAR)
    }

    @Test func readsTheEditorKeyForAudio() throws {
        let place = try place(metadata: #"{"status": "draft", "audio": "enabled"}"#)
        #expect(place.hasAudio)
    }

    @Test func ignoresTheEditorAndDerivedARKeys() throws {
        // Client/DCT decision 2026-12-02: AR follows `has_ar_experience` only. The editor's
        // `augmented_reality` and the geo-api-derived `has_ar` are no longer read, so an artwork the
        // editor shows as disabled no longer shows AR. Audio keeps the editor's `audio` key.
        let place = try place(metadata: #"{"augmented_reality": "enabled", "has_ar": true, "has_ar_experience": false, "audio": "enabled"}"#)
        #expect(!place.hasAR)
        #expect(place.hasAudio)
    }

    @Test func withoutTheKeysThereIsNoArtistAndNoBadge() throws {
        let place = try place(metadata: #"{"artwork_id": "x", "artist_id": "y"}"#)
        #expect(place.artist == nil)
        #expect(!place.hasAR)
        #expect(!place.hasAudio)
    }

    @Test func flagValues() {
        #expect(VenuePlace.flag(.bool(true)))
        #expect(VenuePlace.flag(.string("TRUE")))
        #expect(VenuePlace.flag(.string("Enabled")))
        #expect(!VenuePlace.flag(.string("disabled")))
        #expect(VenuePlace.flag(.number(1)))
        #expect(!VenuePlace.flag(.bool(false)))
        #expect(!VenuePlace.flag(.string("yes")))
        #expect(!VenuePlace.flag(.number(0)))
        #expect(!VenuePlace.flag(nil))
    }
}
