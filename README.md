# ProximiioGADKit

ProximiioGADKit is a Swift package with the museum map, the journey (map and list), the stop picker
and Manage journey of the Proximi GAD app (Guggenheim Abu Dhabi), and the wristband binding. It is
built on the Proximi.io iOS SDK and Map.

The host app uses one of two entry points:

- **`ProximiMap`** owns the SDK, the wristband session, the stored journey, the notifications and every
  screen and sheet of the package. The host app creates one `ProximiMap` and starts it, attaches
  `.proximiMap(_:)` to a view that stays on screen, opens screens with `open(_:)` and receives every
  change as a `ProximiMapEvent`. It scans the wristband's QR code itself and passes the code to
  `connectWristband(code:)`. The Proximi GAD app uses the package this way.
- **`ProximiMapView`** is the journey map alone, as a UI component on an SDK the host app has
  started. The host app owns the SDK, the wristband session and the journey, and moves the journey on.
  See [ProximiMapView](#proximimapview). **`ProximiExploreView`** is the Explore Museum map as a UI
  component on the same SDK (see [Explore Museum](#explore-museum)).

| Product | Add to | Content |
|---|---|---|
| `ProximiioGADKit` | The app target | `ProximiMap`, `ProximiMapView`, `ProximiExploreView` and their types, `GADConfiguration`, `GADSettings`, `FieldLog`. |
| `ProximiioGADLiveActivity` | The widget extension | `VisitActivityAttributes` and `VisitActivityWidget`. |

## Requirements

- iOS 16.4 or later. Swift 6 language mode (`swift-tools-version: 6.0`).
- SwiftUI host app.
- Built and tested with Xcode 26.3 and Xcode 27.
- Read access to this repository. The SDK and Map binary packages are public.

## Adding the package

In Xcode: File → Add Package Dependencies → `https://github.com/proximiio/proximiio-gadkit-ios`,
dependency rule "Up to Next Major Version" from `1.0.0`. The versions are the git tags of this
repository. From 1.0.0 a minor or patch version does not break the public API. New `ProximiMapEvent`
cases come in minor versions; a `switch` with `default` keeps compiling. The [Changelog](#changelog)
lists every change; changes that need a change in the host app are marked **Breaking**.

`Package.swift` pins `proximiio-sdk-ios-binary` 6.0.0-beta.77 and `proximiio-map-ios-binary`
6.0.0-beta.70 exactly. The host app needs no dependency on them. A host app that also depends on
these packages must use the same versions.

The package depends on `https://github.com/airbnb/lottie-spm` from 4.5.0, up to the next major
version, for the lift and stairs animations. A host app that uses Lottie adds the same package
(`lottie-spm`), so both share one `Lottie` module; `lottie-ios` next to it gives two modules with that
name.

A host app that draws its journey with the map library's `ProximiioMapView` and its own
`JourneyNavigator` moves to `ProximiMapView` with [MIGRATION.md](MIGRATION.md). It lists the SDK and
Map changes since SDK 6.0.0-beta.58 and Map 6.0.0-beta.43.

## Host app setup

### Info.plist

| Key | Why |
|---|---|
| `NSLocationWhenInUseUsageDescription` | `start()` requests location authorization. The relay-api needs a fix for a wristband take-over. |
| `NSLocationTemporaryUsageDescriptionDictionary` → `WristbandTakeover` | Asked when the visitor allowed approximate location only and a take-over needs a precise fix. |
| `NSCameraUsageDescription` | The host app's QR code scanner. |
| `UIBackgroundModes` → `location` | Positions keep arriving while the phone is locked. |
| `NSSupportsLiveActivities` = `YES` | The journey Live Activity. |
| `NSBluetoothAlwaysUsageDescription`, `NSMotionUsageDescription`, `NSLocationAlwaysAndWhenInUseUsageDescription`, `NSNearbyInteractionUsageDescription` | Never requested. App Store processing requires them because the SDK binary references these APIs (ITMS-90683). |

### Languages

The package ships English and Arabic strings. The host app also declares English and Arabic
(`CFBundleLocalizations`, or Known Regions in the project), so the language setting of the app applies
to the package screens too.

The package views show Arabic when the language is Arabic, else English. The language is:

- `GADSettings.language`, when the host app has set it (`"ar"` or `"en"`);
- else the language of the `\.locale` the host app gives `ProximiMapView`, `ProximiExploreView` or the
  screens of `.proximiMap(_:)`, when it is not the language the app started in;
- else the first of the app's `AppleLanguages` (iOS Settings, or an app that sets it itself).

A change applies at once, also to an open map: the package's texts, the texts of the venue data
(`title_i18n`, `description_i18n`, `metadata.artist_name`: POI titles, gallery names, journey stops,
search results), the layout direction of its views (right to left in Arabic) and the map labels. The
host app needs no restart for the package views. On iOS 16 the open package view is built again in the
new language: an open map starts again, at the journey's current state.

A host app that switches its language another way, such as its own string bundle, changes neither the
`\.locale` nor `AppleLanguages`, and the package views keep their language. The field log shows each
change the package takes: `app language <ar|en> (GADSettings.language <value>)`, `(host locale <id>)`
or `(AppleLanguages)`.

```swift
// A host app that sets the language of every package view itself. One value for the process:
// set it at the start of the app and at each change of the app's language. `nil` follows the app.
GADSettings.language = "ar"   // or "en"

// A host app that switches its language with the SwiftUI environment gives each package view
// the locale. A view without it keeps the language of `AppleLanguages`.
ProximiMapView(sdk: sdk, journey: $journey)
    .environment(\.locale, Locale(identifier: language))   // "ar" or "en"
ProximiExploreView(sdk: sdk)
    .environment(\.locale, Locale(identifier: language))
```

### Fonts

The package registers Guggenheim Sans Display and Guggenheim Arabic for its screens. The host app
lists no fonts. While the package's language is Arabic, the screens and the gallery names on the map
use Guggenheim Arabic (BETA v2) in the weight of the design. Guggenheim Sans Display has no Arabic
glyphs.

The widget extension does not register fonts. Add `GuggenheimSansDisplay-Regular.ttf`, `-Medium.ttf`
and `-Bold.ttf` from `Sources/ProximiioGADKit/Resources/Fonts` to the extension and list them in its
`UIAppFonts`. The widget does not use Guggenheim Arabic: iOS draws its Arabic text in the system
Arabic font.

## Quick start

```swift
import ProximiioGADKit
import SwiftUI

@main
struct MuseumApp: App {
    // One ProximiMap for the life of the app, for example from the DI container.
    @StateObject private var map = ProximiMap(configuration: GADConfiguration(
        apiBaseURL: URL(string: "https://api.example.com")!,
        applicationToken: applicationToken,
        relayAPIBaseURL: URL(string: "https://relay-api.example.com")!,
        relayAPIAppToken: relayAPIAppToken
    )!)

    var body: some Scene {
        WindowGroup {
            HomeView(map: map)
                .proximiMap(map)                    // the package's screens open over this view
                .task { try? await map.start() }
                .task {
                    for await event in map.events {
                        switch event {
                        case .artworkArrived(let stop): print("At \(stop.artworkID ?? stop.title)")
                        case .craftNewJourneyRequested: print("Show the audio guide")
                        default: break
                        }
                    }
                }
        }
    }
}

struct HomeView: View {
    @ObservedObject var map: ProximiMap

    var body: some View {
        Button("Museum map") { map.open(.museumMap) }
        Button("Start the guide's journey") {
            try? map.setJourney(JourneyPlan(title: "Light & Perception", artworks: ["GAD.2010.00033", "GAD.2018.00034"]))
            map.open(.journeyReady)
        }
    }
}
```

## ProximiMap

`ProximiMap` is `@MainActor` and an `ObservableObject`. Hold it with `@StateObject`, and pass it to
the views that read its properties as `@ObservedObject`; they update with them.

| Member | |
|---|---|
| `init(configuration:)` | Creates the wristband session. Starts nothing. |
| `start() async throws` | Starts the SDK, the wristband session and the notifications, and loads the venue. Asks for "While Using the App" location. A second call while starting waits for the first; after a failure it starts again. Throws `ProximiMapError.startFailed`. |
| `status` | `.idle`, `.starting`, `.ready` or `.failed(ProximiMapError)`. For a splash or a retry screen. |
| `connectWristband(code:) async throws` | See "Wristband". |
| `endVisit() async throws` | Ends the wristband session on the relay-api, for example when the visitor returns the wristband. |
| `wristband` | `WristbandStatus`: `.notConnected(notice:)`, `.connecting`, `.connected`. |
| `setJourney(_:) throws -> JourneySummary` | Stores a journey. See "Journeys". |
| `deleteJourney()` | Deletes the stored journey. |
| `journey` | `JourneySummary?` of the stored journey: title, summary, kind, `stopCount`, `remainingStopCount`, `isStarted`. It survives app launches. |
| `open(_:)` | Shows a screen. See "Screens". |
| `close()` | Closes the screen or sheet on screen. |
| `screen` | The screen or sheet on screen, or `nil`. |
| `events` | `AsyncStream<ProximiMapEvent>`. Each access returns a new stream; it ends when its task is cancelled. |
| `isAtMuseum` | `true` after a wristband or playback position, or a phone fix within 400 m of a place of the venue. |
| `isLocationDenied` | `true` when the visitor denied location for the app. The host app can show its own screen for it. |
| `routeAccessibility` | The visitor's accessibility needs for routes. See "Accessibility". |

`start()` creates the SDK (`ProximiioConfiguration.relayOnly`, no fallback host), authenticates,
starts positioning, loads the route network and attaches the wristband's position provider. Visitor
reporting is on. Call it at launch: the map style and the venue data are then loaded before the first
map screen. The package contacts `apiBaseURL`, the relay-api host and the host of the style's raster
tiles.

The maps draw the raster tiles of the organisation's style (map 6.0.0-beta.55): the style's
`metadata["proximiio:raster:tileurl"]` with the other `proximiio:raster:*` keys, as MapTap and the
portal read them. They are drawn below `proximiio:raster:beforelayer`, and below the floor plan
(`proximiio-floors`) when that key is empty. A style without `tileurl` draws no tiles. The tiles come
from the host in `tileurl` and get no token; in the GAD Sandbox style on 2026-10-28 it is
`fra1.digitaloceanspaces.com`.

Without a connection, `start()` succeeds on a phone where the API accepted the token before
(`ProximiioConfiguration.allowsOfflineStart`, SDK 6.0.0-beta.65). The route network then comes from
the features stored on the phone. The SDK syncs and uploads nothing until the API accepts the token
again. On a first launch without a connection, `start()` throws `startFailed`.

When the API has refused the token for at least two hours, the SDK stops and deletes the venue data
on the phone (SDK 6.0.0-beta.66). `ProximiMap` then closes its screens and `status` becomes
`.failed(.startFailed)`. The stored journey is kept. `start()` starts again once the API accepts the
token.

## ProximiMapView

`ProximiMapView` is the journey map as a UI component on an SDK the host app has started: the Map /
List toggle, search with the amenity shortcuts, the map with the floor button, "Centre on me", the
accessible routes button and the stop card, and the list. The host app owns the SDK, the wristband
session and the journey, and decides when a stop is visited or skipped. The view draws the journey
it gets, routes to the first stop still to visit and reports what the visitor does. A host app that
uses it needs no `ProximiMap`.

```swift
import Proximiio
import ProximiioGADKit
import SwiftUI

struct JourneyMapScreen: View {
    let sdk: Proximiio                      // started by the host app, wristband provider attached
    @Binding var journey: ProximiJourney    // owned, stored and moved on by the host app

    var body: some View {
        ProximiMapView(sdk: sdk, journey: $journey) { event in
            switch event {
            case .skipRequested(let stop):  // a swipe on a stop in the list
                // stop.id is the POI id, stop.artworkID the collection id. The host app asks, then
                // sets the stop to .skipped.
                skip(stop)
            default:
                break
            }
        }
    }
}

// A new journey from the audio guide: every stop pending.
journey = ProximiJourney(kind: .personalised, artworks: ["GAD.2010.00033", "GAD.2018.00034"])
// The visitor heard the artwork: the host app marks it visited, the route leads to the next stop.
journey.stops[0].state = .visited
```

| Parameter | |
|---|---|
| `sdk` | The host app's `Proximiio`, started, with the position provider of its wristband session attached. |
| `journey` | `Binding<ProximiJourney>`. The view applies every change to the open screen. It writes to the binding only with `.progress`. |
| `destination` | `Binding<ProximiDestination?>`, default `.constant(nil)`. A place to route the visitor to at once. See [Routing to a place](#routing-to-a-place). |
| `isPaused` | `Binding<Bool>`, default `.constant(false)`. Pauses and resumes the journey. See [Pausing the journey](#pausing-the-journey). |
| `options` | `ProximiMapView.Options`, default none. See below. The view reads them when it opens; a change applies to the next view. |
| `settings` | `GADSettings`, default `.standard`. The view reads them when it opens. `postsGeofenceNotifications` does not apply. |
| `routeAccessibility` | The visitor's accessibility needs for routes, default `.none`. See "Accessibility". |
| `mode` | `.map` (default) or `.list` when the view opens. |
| `onEvent` | `ProximiMapEvent`s of the journey screen, on the main actor. |
| `onClose` | Back on the bottom bar, "Leave the tour" and the close button of Journey Complete. Default `nil`: the bottom bar has no Back, "Leave the tour here" never shows, and the close button of Journey Complete returns to the map. |
| `onNavigator` | The map library's `JourneyNavigator` that draws the journey, on the main actor, before the journey starts and again each time the screen starts again. See [The navigator](#the-navigator). |

The host app:

- creates and starts the SDK and attaches the wristband's position provider. The view does not start,
  stop or configure the SDK and does not change the wristband session;
- uses `proximiio-sdk-ios-binary` 6.0.0-beta.77, the version this package pins;
- closes the view when the SDK stops on a refused token (`syncFailed(reason: "unauthorized")`,
  `tokenStatus == .rejected`). The map drops the venue and the navigator ends. After a new successful
  `authenticate()` and `start()`, a new view draws the journey again;
- turns on the SDK's privacy-zone option and passes the wristband's privacy signal to the SDK (see
  [Privacy zones](#privacy-zones));
- lays the view out and closes it; draws the background and the bottom bar (for example the audio
  guide's controls);
- stores the journey and moves it on. The view stores nothing but the accessible routes button
  (`UserDefaults`, key `ProximiioGADKit.accessibleRoutes`).

The first `ProximiMapView` or `ProximiExploreView` on an SDK installs the route network from the SDK's
feature cache, or downloads it when the cache has no path. The views keep the venue's features,
geofences and amenities in memory and follow the SDK's `venueDataChanges()`, also after they closed,
so the next view on the same SDK opens without reading them again (see "Venue data changes"). After
the SDK stopped, the next view installs the route network and reads the data again. The view
requests no permission and posts no notification.

`ProximiMapView.prepare(sdk:)` does the first view's work ahead. It is optional. Call it after the SDK
started, for example when the visitor finishes onboarding; the first view then opens like the later
ones. With the GAD venue a read of the features takes about 0.5 s on the simulator, and the map
library's own read of them waits behind it.

```swift
try await sdk.authenticate()
try await sdk.start()
await ProximiMapView.prepare(sdk: sdk)
```

### Options

Each option turns on something the view does beyond drawing the journey. `ProximiMap` uses `.all`.

| `ProximiMapView.Options` | With it | Without it (default) |
|---|---|---|
| `.bottomBar` | A bar with Back (with `onClose`) and a Map / List button. | No bar. The host app draws its own. |
| `.background` | The package's background image around the map card. | Transparent. |
| `.skipPrompt` | "Leave this artwork out?" after a swipe on a stop. "Skip it" reports `stopSkipped`; the stop is skipped with `.progress`, else the host app skips it. | A swipe reports `skipRequested` only. |
| `.offRoutePrompt` | "Looks like you've left your route" with "Dismiss", in place of the stop card, for `GADSettings.offRouteWarningSeconds` unless the visitor closes it. It shows `GADSettings.offRouteMeters` (12 m) off the leg to the current destination, also where a later leg of the journey passes, before any routing: the navigator routes nothing by itself. After it, with `.progress`, a personalised journey keeps the leg where the visitor left it until another open artwork is the nearest stop; then the stops ahead are ordered again from the visitor. A curated tour, and a journey without `.progress`, is routed again from the visitor. A visitor on a floor the route does not take for `GADSettings.wrongFloorSeconds` gets the warning too, and the leg is drawn again from the visitor: to the nearest open artwork in a personalised journey, to the next stop in a curated tour. | The view shows no warning. The leg is drawn again from the visitor `GADSettings.offRouteMeters` (12 m) off the leg to the current destination, also where a later leg of the journey passes (since 1.50.2). `offRoute` reports the visitor off the whole journey for `GADSettings.offRouteSeconds`. |
| `.uncertainPositionPrompt` | "Probably at …" when the position is uncertain near the active stop. | `positionUncertain` reports it. |
| `.leaveTourPrompt` | "Leave the tour here" after Back on the bottom bar during a journey in progress (with `.bottomBar` and `onClose`). | Back calls `onClose` at once. |
| `.prompts` | All four prompts above. | |
| `.progress` | The view moves the journey on and writes it to the binding: an artwork is visited when the visitor leaves it after the arrival in its geofence (`artworkArrived`, `artworkVisited`); in a personalised journey an artwork the visitor enters out of order becomes the active stop; a personalised journey is ordered floor by floor and gallery by gallery; a stop whose POI is deleted is skipped. | Only the host app's journey changes the stops. The view keeps the host app's order and writes nothing. |
| `.liveActivity` | The journey's Live Activity. The widget extension needs `ProximiioGADLiveActivity`. | No Live Activity. |
| `.journeyComplete` | Journey Complete when the last stop is done. | `journeyFinished` reports the end; nothing shows. |

### ProximiJourney

`ProximiJourney` is `Codable`: the host app can store it as JSON.

| Member | |
|---|---|
| `kind` | `.personalised` or `.curated`. See "Journeys". |
| `stops` | `[ProximiJourney.Stop]` in visit order. A stop has the `id` the host app gave (a collection id `remote_id` or a Proximi.io POI id) and a `state`: `.pending`, `.visited` or `.skipped`. |
| `init(kind:artworks:)` | A journey whose stops are all pending. |
| `init(kind:stops:)` | A journey with its progress. |
| `init(kind:journey:)` | The stops of a map library `Journey`, with their ids. `.done` is `.visited`, `.skipped` is `.skipped`, `.pending`, `.active` and `.reached` are `.pending`. Detour stops are left out. |

- The route leads to the first pending stop in the journey's order. In a `.personalised` journey it
  leads to the stop's gallery first (see "Gallery first").
- The open screen applies a change of the binding in place, with the navigator's `update(to:)`: a
  stop visited, skipped, pending again, added, removed or moved. The map, the camera, the navigator
  and the route of an unchanged leg stay. Changes apply one after another; while one applies, only
  the latest waits.
- These changes start the screen again (new map session, navigator, camera and mode): a new `kind`, a
  journey without a stop on the map, and the first journey on a map without one, because that map
  has no navigator.
- A journey without stops, or without a stop on the map, shows the map alone: search, floors and
  "Centre on me", no Map / List toggle and no stop card, in either `mode`. "Go here" on an amenity
  draws the route to it.
- A stop whose POI is deleted on the backend while the view is open is reported as
  `stopPlaceDeleted`. Without `.progress` it stays on the screen until the next change of the
  binding, which leaves it out.
- A stop whose POI changes on the backend while the view is open takes the new title, position,
  floor and gallery (see "Venue data changes").
- A stop whose id matches no POI, and a second stop of the same POI, are not on the map.
- Detours to amenities are not stops of `ProximiJourney`.

With `.progress` the view also writes:

- the journey after every change of the order or of a stop state. A personalised journey is ordered
  from the visitor at the start, so the first write can be the new order;
- `.visited` when the visitor leaves the artwork (`advancesOnArtworkExit`: more than
  `artworkVisitedMeters` from its geofence for `artworkVisitedSeconds`, or in another artwork's geofence), or
  `artworkAdvanceDelay` after the arrival without it. The stop the route leads to is `.pending`, also while
  the visitor is at it;
- the stops that match no POI unchanged, after the other stops;
- nothing at Journey Complete: the journey already holds the last states.

### Events of ProximiMapView

`onEvent` receives the journey screen's events of the [Events](#events) table: `trackingChanged`,
`nextStop`, `stopNearby`, `galleryNearby`, `positionUncertain`, `stopPlaceDeleted`, `skipRequested`, the amenity and
detour events, `destinationUnavailable`, `journeyPaused`, `journeyResumed`, `offRoute`, `backOnRoute`,
`journeyFinished`, the floor without positioning events, `modeChanged`, `recentred`,
`accessibleRoutesChanged` and `artworkVisited` (without `.progress` only with the cause `.app`); with `.skipPrompt` also `stopSkipped` and `skipCancelled`; with `.progress`
also `artworkArrived`, `artworkReached`, `artworkVisitedOutOfOrder` and `stopOrderChanged`; with `.bottomBar`,
`.leaveTourPrompt` and `onClose` also the exit events. Screen, wristband,
arrival, geofence and `journeyChanged` events come only from `ProximiMap`; geofence enter and exit
events are on the host app's SDK (`geofenceEvents()`).

`sdk.geofenceEvents()` reports changes only: a visitor who is inside a geofence when the stream opens
gets no enter event for it. `sdk.geofenceEvents(replayingEntered: true)` (SDK 6.0.0-beta.70) first
sends an enter event for every geofence and privacy zone the visitor is in, then the changes. A host
app whose flow starts on an enter event opens this stream when the journey starts and opens a new one
when a paused journey resumes. `sdk.geofenceEvents` as a function reference without a call is
ambiguous since SDK 6.0.0-beta.70; call it.

A host app that keeps its own list of the geofences the visitor is in replaces the list with the
replayed enters each time it opens `geofenceEvents(replayingEntered: true)`. The replay holds an
enter for each geofence the SDK counts as entered at that moment, and nothing for a geofence the
visitor left while no stream was read, for example during a pause. A list that only adds on an
enter and removes on an exit keeps such a geofence until the app starts again. The other way is to
keep no list: `await sdk.enteredGeofenceIds` is the SDK's own set at any time.

`ProximiMap` does this itself since 1.38.0: it opens a replayed stream when the journey screen opens and
when a paused journey resumes, so `geofenceEntered` and the geofence notification also come for a
geofence the visitor is already in. `ProximiMapView` opens no geofence stream.

### Geofence exit tolerance on the host's SDK

`ProximiMapView` and `ProximiExploreView` run on the host app's SDK, so the GAD geofence values
`ProximiMap` sets do not reach them. GAD's artwork geofences are close together, so a host that acts on
the SDK's geofence enter and exit events (or on arrivals it derives from them) sets the exit band to 0 and
keeps the 5 s exit delay, in its **own** `ProximiioConfiguration` (SDK 6.0.0-beta.77):

```swift
// helper
let configuration = ProximiioConfiguration(token: token).withGADGeofencing()

// by hand
var configuration = ProximiioConfiguration(token: token)
configuration.geofenceCircleExitTolerance = 0
configuration.geofencePolygonExitToleranceMeters = 0
configuration.geofenceExitDelay = 5
```

`withGADGeofencing(_:)` reads the values from `GADSettings` (the defaults are GAD's: both tolerances 0, the
exit delay 5 s). `ProximiMap` applies the same values, so both paths behave alike.

### Routing to a place

The host app sets `destination` to route the visitor to a place at once, for example the place of the
audio guide's proximiio-mcp answer (`route_to_place`, `route_to_nearest_amenity`). The visitor agreed
in the conversation, so no card and no prompt show.

```swift
@State private var destination: ProximiDestination?

ProximiMapView(sdk: sdk, journey: $journey, destination: $destination, routeAccessibility: needs) { event in
    if case .destinationUnavailable(let poiID, let reason) = event {
        guide.say(poiID, reason)            // .unknownPlace, .noRoute or .noPosition
    }
}

// The audio guide's "show the way", with the id of the MCP result:
destination = ProximiDestination(poiID: target.id)
```

- `poiID` is the feature id or its `properties.id`. On Proximi.io data the feature id is
  `<organisation id>:<properties.id>`, and proximiio-mcp returns `properties.id`. The events carry the
  feature id (`ProximiStop.id`).
- During a journey the place is a detour, as after "Go here": `detourStarted`, then `detourEnded`. A
  stop of the journey still to visit becomes the next stop instead (`nextStop`).
- Without a journey the map draws the route from the visitor, as "Go here" does. It needs a position
  (`.noPosition`).
- The route avoids what `routeAccessibility` and the accessible routes button avoid. Pass the same
  needs to proximiio-mcp (`avoid`), so the spoken route and the map's route match.
- The view sets `destination` back to `nil` when the route ends: "Resume your Journey", "Close",
  another place picked on the map, or `destinationUnavailable`. The host app sets it to `nil` to end
  the route; another destination replaces it.

### Pausing the journey

The host app sets `isPaused` to pause the journey, for example from the audio guide's pause button, and
back to `false` to resume it.

```swift
@State private var isPaused = false

ProximiMapView(sdk: sdk, journey: $journey, isPaused: $isPaused) { event in
    switch event {
    case .journeyPaused: guide.pause()       // "Add a stop" on an amenity
    case .journeyResumed: guide.resume()     // "Resume your Journey"
    default: break
    }
}

// The audio guide's pause button:
isPaused = true
```

- While paused, the dot moves and the route stays. No artwork is visited, no off-route warning or
  wrong floor shows, "Probably at …" does not ask, and the leg is not routed again. The view reports
  no `offRoute`, `backOnRoute` or `positionUncertain`. The stop card
  shows "Journey paused", the next stop and "Resume your Journey".
- On resume the leg is drawn again from the visitor. With `.progress` a personalised journey is
  ordered again from the visitor first, as after a detour.
- "Resume your Journey" on the card sets `isPaused` back to `false` and reports `journeyResumed`.
- "Add a stop" on an amenity sets `isPaused` to `true` and reports `journeyPaused` after
  `detourStarted`: the journey waits while the visitor goes there. The card shows the amenity and
  "Resume your Journey", not "Journey paused".
- After "Add a stop", the host app's `false` ends the detour as "Resume your Journey" on the detour's
  card does. That button sets `isPaused` to `false` and reports `journeyResumed`. When the detour ends
  otherwise, the view sets `isPaused` to `false`.
- "Add a stop" while the host app has paused the journey: the card shows "Journey paused". Its resume,
  on the card or by the host app, shows the detour's card, and the view sets `isPaused` to `true`
  again until the detour ends.
- A change of `isPaused` by the host app, and a detour to the host app's `destination`, report no
  event.

### The navigator

`onNavigator` gives the host app the map library's `JourneyNavigator` that draws the journey. The host
app reads its `events` and sets its `onCue` as on a navigator of its own.

```swift
@State private var navigatorTask: Task<Void, Never>?

ProximiMapView(sdk: sdk, journey: $journey, onNavigator: { navigator in
    let events = navigator.events           // read here: the stream gets every later event
    navigatorTask?.cancel()                 // a new navigator replaces the previous one
    navigatorTask = Task {
        for await event in events {
            switch event {
            case .stopSkipped(let stop): print("skipped", stop.id)
            case .offRouteTooLong(let duration): print("off route for", duration)
            case .journeyFinished: print("finished")
            default: break
            }
        }
    }
    navigator.onCue = { cue in
        if cue.kind == .approachingDestination { print("approaching", cue.text) }
    }
})
```

- The view calls `onNavigator` before the journey starts. Each time the screen starts again (see
  "ProximiJourney") it calls it with a new navigator, and the streams of the previous one finish.
  A change of the binding that the open screen takes goes to `update(to:)` of the same navigator.
- Every access to `events` returns a new stream. The view's own stream takes no events from it.
- The view sets neither `onCue` nor `cueRules`. `cueRules` is the map library's default
  (`.venueWalk`: a cue 15 m before each manoeuvre).
- The host app changes the journey through the `journey` binding only. The view does not see calls
  that change the navigator (`markDone(stopID:)`, `skip(stopID:)`, `reopen(stopID:)`, `add(_:)`,
  `move(stopID:toIndex:)`, `apply(_:)`, `detour(to:)`, `resumeJourney()`, `setRouteOptions(_:)`), and its
  next change of the journey can undo them.

The view's navigator differs from a navigator with the map library's default rules:

| | The view's navigator |
|---|---|
| `.stopSkipped`, `.legChanged`, `.journeyFinished` | Sent when the view applies a change of the binding (`update(to:)`). |
| `.leftRoute`, `.offRouteTooLong` | After `GADSettings.offRouteMeters` (12 m, for 3 fixes) off every leg still to walk, and `GADSettings.offRouteSeconds` (300 s). `.farFromRoute` at the map library's 30 m. The warning of `.offRoutePrompt` also follows the leg to the current destination (`RouteGuidance.isOffRoute`). |
| Off the route | With `.offRoutePrompt` the navigator routes nothing by itself (`deviationPolicy` `.askApp`); the view routes after the warning. Without it the navigator routes again off every leg still to walk (`.automatic`), and the view draws the leg again from a visitor who is off the leg to the current destination. |
| `.stopReached` and the cue `.arrived` | Only for a detour to an amenity. A leg to an artwork never reports an arrival (`arrivalDwellSeconds` is infinite): the visitor reaches an artwork by entering its geofence, which the host app's `geofenceEvents()` reports. |
| The cue `.approachingDestination` | 15 m before the end of the leg. In a personalised journey a leg to an artwork in another gallery ends at that gallery (see "Gallery first"); other legs end at the artwork. |

#### Any change of the journey

With `.progress`, `stopOrderChanged(ProximiJourney)` reports each new order the view gives the stops: from
the visitor's first position, after `artworkVisitedOutOfOrder` and after a detour. It carries the journey
in your ids, as the binding gets it. A change of the states alone sends no `stopOrderChanged`.

The navigator's `journey` (`@Published`) reports every change of the stops, with or without `.progress`:

- The map library republishes it when the stops change: a stop is added, removed, replaced, moved or
  changes state, or a detour starts or ends. A position fix does not republish it.
- A subscription gets the current value at once.
- Subscribe in each `onNavigator` call: a new navigator replaces the previous one.

```swift
@State private var journeyChanges: AnyCancellable?

ProximiMapView(sdk: sdk, journey: $journey, onNavigator: { navigator in
    journeyChanges = navigator.$journey.sink { journey in
        print("stops", journey.stops.map(\.id))
    }
})
```

With `.progress` the view also writes the `journey` binding: the order of the stops and the visited and
skipped stops, also the new order of a personalised journey. The binding has no detour stops, and an active
or reached stop is pending in it. Without `.progress` the view does not reorder the journey and does not
write the binding.

## Screens

`open(_:)` shows a screen over the view with `.proximiMap(_:)`. A screen already on screen closes
first. Nothing opens before `start()` has finished.

| `ProximiMap.Screen` | Shows | Inside the flow |
|---|---|---|
| `.museumMap` | The Explore Museum map, without the visitor's position: "Level N" and the floor changer, the galleries in the level colour, the Spaces, Highlights and Amenities lists, and a card for a picked place (see [Explore Museum](#explore-museum)). | Back closes it. |
| `.journeyReady` | Journey ready (02.10A): the journey's title and summary. Needs a stored journey. | "Start the Journey" (at the museum) opens the journey. "Go to Museum" (away from it) and "Back to Hub" close it. |
| `.journey` | The journey: map and list, the stop card, guidance from stop to stop, detours to amenities, the Live Activity, Journey Complete. Needs a stored journey. | Back on a journey in progress (a stop visited or skipped, not finished) asks "Leave the tour here" first; otherwise it closes. |
| `.planJourney` | The stop picker ("Plan your visit"). | "Start" stores a personalised journey and opens Journey ready. |
| `.manageJourney` | Manage journey (02.11). Needs a stored journey. | "Edit stops" opens the stop picker, or sends `curatedTourChangeRequested` for a curated tour. "Craft a new journey" sends `craftNewJourneyRequested`. "Delete journey", then "Delete this journey", deletes it. |

- The museum map, Journey ready and the journey are full-screen covers. The stop picker and Manage
  journey are sheets.
- `ProximiMapEvent.closed(_:)` follows when a screen closes.
- Call `open(_:)` from a sheet of the host app after that sheet has been dismissed (its `onDismiss`).
  Presenting while another presentation is dismissing can fail.
- The journey screen saves its progress on every change. Journey ready and the journey read the
  stored journey when they open.

## Journeys

```swift
let summary = try map.setJourney(JourneyPlan(
    title: "Light & Perception",
    summary: "6 artworks · 45 min",       // nil shows "6 stops"
    kind: .personalised,
    artworks: ["GAD.2010.00033", "GAD.2018.00034"]
))
map.open(.journeyReady)
```

- `artworks` are in visit order. Each one is an artwork's collection id (`remote_id`) or a Proximi.io
  POI id. Ids that match no POI are left out; `summary.stopCount` is the number kept.
- `setJourney(_:)` throws `ProximiMapError.notStarted` before `start()` has finished, and
  `.noKnownArtworks` when no id matches.
- A new journey replaces the stored one. `ProximiMapEvent.journeyChanged(_:)` follows every change.

A journey the visitor built with the guide is `.personalised`; a tour by the museum's curators is
`.curated` (Figma "Personalised" and "Guided"):

| | `.personalised` | `.curated` |
|---|---|---|
| Route | Leads to the gallery of the next artwork first, then to the artwork (see "Gallery first"). | Leads to the artwork. |
| Stop card | Names the gallery of the next stop until the visitor is in it, then the artwork. | Names the artwork. |
| List | Stops under gallery names. | Stops without gallery names. |
| Skip | The visitor can skip an artwork. | No skip. |
| Order | Ordered floor by floor and gallery by gallery from the visitor, at the start and after a detour or an artwork visited out of order. | The curators' order. |
| Another artwork | An artwork further on that the visitor enters becomes the active stop: `nextStop`, `artworkArrived`, and `artworkVisited` when the visitor leaves it. With `visitsOutOfOrderAtEntry` it counts as visited at the entry (`artworkVisited` with the cause `.outOfOrder`). | Ignored: only the next artwork counts. An artwork the visitor passes stays open. |

The map and the background are the same for both.

### Gallery first

In a personalised journey, a leg to an artwork in a gallery the visitor is not in ends at that
gallery. The artwork's `metadata.gallery_id` names the gallery: the gallery geofence
(`metadata.geofence_type` `gallery`) and the gallery's POI both have it in `remote_id`. A gallery
without a geofence uses its polygon feature (`type` `gallery`) with that id in `metadata.gallery_id`
as the outline. The route ends
at the POI. The map fills the gallery's polygon feature (else the geofence's outline) with the floor's
colour. At the POI it draws a red pill with a white border and the POI's title in white ("G303
Language"), no icon, and the numbered artwork markers are hidden (PM, Monday "Gallery numbers in
gallery navigation", 2026-10-28). The stop card names the POI with the icon of its amenity and no stop
number. Every other gallery's POI is a white pill with a black outline and the title; the POIs' own
icons are hidden. The gallery the visitor is in has no pill (PM, Monday "Navigation to a gallery",
2026-10-26) and no fill: the venue's own gallery colour, under the artworks and furniture, with the
artwork numbers (2026-10-28). The numbered artwork markers also stay hidden while the visitor is
outside every gallery, unless the active artwork is outside every gallery too. The destination
gallery is filled over the venue's artworks, furniture and inner walls (2026-10-27). Every other
gallery is filled with the venue style's gallery colour (`proximiio-gallery`) over its artworks and
furniture, under the inner walls: the artworks and furniture show only in the gallery the visitor is
in (PM, Monday "Artwork + furniture polygons", 2026-10-29).

A curated tour routes straight to the artwork, but shows the galleries as a personalised journey
does: the gallery of the active artwork is the destination, pill and fill (PM, Monday "Gallery
numbers in gallery navigation", 2026-10-29).

The numbered marker of an artwork in a gallery shows only while the visitor is in that gallery, in
every state: pending, active and visited. This applies to personalised journeys and curated tours (PM,
Monday "Gallery numbers in gallery navigation", 2026-10-29 and 2026-10-30). The markers of artworks
outside every gallery and of detours stay. A hidden marker keeps its number: with stop 1 hidden, the
next stop shows 2. GADKit sets `JourneyStopMarkerStyle.hiddenStopIDs` (map 6.0.0-beta.61) on each
change of the journey and of the visitor's gallery.

A gallery is visited when its artworks of the journey are all visited or skipped, at least one is
visited (the customer, 2026-10-28), and the visitor is out of it (PM, 2026-10-29): the map fills it
with the floor's light colour (level 0 #80FFD9, 1 #B7D3FF, 2 #DDC3F9, 3 #FFF291, 4 #FDC1A8), over the
venue's artworks, furniture and inner walls. Its POI is a white pill with a red outline and the title
(PM, Monday "Gallery numbers in gallery navigation", 2026-10-28).

The first fix inside the gallery geofence routes the leg again from the visitor, to the artwork. A
leg that starts in the artwork's gallery ends at the artwork. An artwork without `gallery_id`, or
whose gallery has no geofence polygon or no POI, is routed to directly. The GAD venue data on
2026-10-19 has 14 such galleries.

An artwork on another floor than its gallery, or more than `GADSettings.galleryFirstMarginMeters` (50 m)
outside the gallery's geofence, is routed to directly. In the GAD data of 2026-10-19, 34 artworks lie
5–29 m outside their gallery's geofence. When the gallery has no route from the visitor, the leg ends at
the artwork, and so do the later legs to that artwork. The field log names both cases ("gallery first:").

### Venue data changes

The backend changes POIs, paths, lifts and geofences while the app runs. The SDK's audit sync applies
the changes every `ProximiioConfiguration.syncInterval` (300 s by default). The screens follow
`Proximiio.venueDataChanges()` (SDK 6.0.0-beta.61) and download nothing themselves. The SDK names
changed features only while its store holds the whole feature collection, that is after a
`loadRouteNetwork()` on this install. The package keeps the features, geofences and amenities in
memory and reads a kind again only when `venueDataChanges()` names it. After a change:

- The open map draws the new POIs, amenity icons, floors, places and geofences (map 6.0.0-beta.47).
- The SDK has rebuilt the route network from the changed features. The open journey routes its legs
  again (`JourneyNavigator.routeNetworkChanged()`); a leg on the line already drawn stays as it is.
- The stop picker, the Explore Museum lists, the journey list, the galleries, the artwork geofences
  and the lift outlines use the new data. The amenity icons and lists also follow a change of the
  amenity catalogue (`.amenities`).
- On the open journey screen a stop whose POI changed takes the new title, position, floor and
  gallery (`JourneyNavigator.replace(_:)`), and the leg to it is routed again when it moved. A
  reached or done stop keeps its values.
- On the open journey screen of `ProximiMap` (and of `ProximiMapView` with `.progress`), a stop whose
  POI was deleted is skipped and reported as `stopPlaceDeleted`. The stored journey of `ProximiMap`
  removes it when the screen closes.
- The stored journey of `ProximiMap` follows its POIs. A done stop keeps its title and position.
  Another stop whose POI was deleted is removed; another stop whose POI changed takes the new title,
  position, floor and gallery. A journey with no stop left is deleted.
  `ProximiMapEvent.journeyChanged(_:)` follows.

## Wristband

The host app scans the wristband's QR code, or the visitor types the code printed on it:

```swift
do {
    try await map.connectWristband(code: scannedCode)
} catch {
    errorText = error.localizedDescription   // the text for the visitor, English or Arabic
}
```

- `connectWristband(code:)` trims the code and sends it to the relay-api, which resolves every label
  format. When the relay-api needs the phone's location for a take-over, the iOS location dialog comes
  first. It returns when the session is active. It throws `ProximiMapError.wristband` with the text
  for the visitor, for example "This wristband is already in use. Please ask the staff."
- A wristband that another phone follows is taken over when the relay-api allows it. The other phone's
  session ends; its `wristband` becomes `.notConnected(notice:)` with "Your wristband was scanned by
  another phone. Connect it again to follow it on this phone."
- A session that the relay-api gives no verdict on ends with `.sessionLost`: the
  `wristband` becomes `.notConnected(notice:)` with "The connection to your wristband was lost. Connect
  it again." The SDK does not bind again on its own (since SDK 6.0.0-beta.60); the visitor scans the
  wristband again.
- Positions arrive only while `wristband` is `.connected`. A session stored by the SDK is confirmed
  with the relay-api after `start()`.
- The package shows no wristband alerts. `ProximiMapEvent.wristbandChanged(_:)` and
  `trackingChanged(_:)` let the host app show its own. `.proximiMap(_:overlay:)` draws a view of the host
  app over the museum map, Journey ready and the journey, above the screen and below its sheets:

  ```swift
  RootView()
      .proximiMap(map) {
          // The host app's view, for example a notice while `map.wristband` is
          // `.notConnected(notice:)` on `map.screen == .journey`.
          WristbandNotice(map: map)
      }
  ```

- Without a live position the journey map shows the active stop on its floor at `startZoom`, also after
  "Centre on me". It does not show the SDK's last position when that position is older than
  `trackingLostAfter` and positioning has not been available in the journey, or when the wristband has been
  silent for `trackingLostAfter`. A live position moves the camera back to the visitor.

## Privacy zones

Privacy zones are drawn in the Proximi portal (Privacy zones), for example over the restrooms and the
prayer room. These rooms have no positioning anchors, so the wristband falls silent at the zone.

- relay-api (0.17.0 and later) syncs the organization's privacy zones every hour. A band that falls
  silent with its last position inside a privacy zone, or within the site's `privacy_margin_m` (3 m by
  default), gets the signal `private` instead of `lost`. While private, relay-api does not close the
  binding for silence (`TIMEOUT`) or for leaving the venue (`LEFT_VENUE`). The other end reasons stay.
- The SDK (since 6.0.0-beta.64) is private (`Proximiio.privacyZoneState`, `privacyZoneStateChanges()`)
  while its last fix is inside a privacy zone or the relay says `private`. With
  `ProximiioConfiguration.withholdsPositionsInPrivacyZones`, `positions()` yields no fix while private,
  and positioning stays available.
- The map (since 6.0.0-beta.51) holds the dot at the last fix before the zone, grey
  (`PositionStyle.privacy`), with the accuracy ring of that fix. While private the journey reports no
  off-route, re-route or arrival.
- The journey screen reports `trackingChanged(.privacyZone)` and no `lostPlace` or
  `stoppedResponding` while private.

`ProximiMap` turns the option on and passes the binding's signal to its SDK. A host app with
`ProximiMapView` does both on its own SDK:

```swift
var configuration = ProximiioConfiguration.relayOnly(token: token, runsInBackground: true)
configuration.withholdsPositionsInPrivacyZones = true

// In the loop over the wristband binding's states:
for await state in binding.stateChanges() {
    var privateSince: Date?
    if case let .active(_, _, .privacyZone(since)) = state { privateSince = since }
    await sdk.setPositioningSourcePrivate(since: privateSince)
}
```

## Explore Museum

`open(.museumMap)` shows the Explore Museum map (Figma "Explore Museum", node 12129:102006) with the
package's title "Explore Museum" and Back. `ProximiExploreView` is the same map as a UI component on
the host app's started SDK, without title, Back and background: the host app draws them.

```swift
ProximiExploreView(sdk: sdk)                           // settings: GADSettings, default .standard
```

`ProximiExploreView` reads the venue data the SDK holds and follows its `venueDataChanges()`. It does
not start, stop or configure the SDK and reports no event.

The visitor is not at the museum there: the map has no position dot, no route, and its camera does not
follow.

- At the top: "Level N" and the floor changer (the level in a tile of the level colour). A tap opens a
  glass button for each of the museum's levels, highest first, the shown level in bold. The map opens on
  the lowest level with a gallery, framed on the museum.
- The galleries of the shown level are filled with the level colour (`Palette.level(_:)`). Artworks
  have no marker.
- At the bottom: the legend button and the tabs Spaces, Highlights and Amenities. A tab opens its list
  over the map, grouped by level. The legend button opens the map legend: the facilities and the
  galleries the museum's POIs use, with their map icons, and "Elevator" and "Stairs" when the venue
  has lifts or staircases. A second tap, or a drag down on the panel's
  top, closes it.
- Icons: the icon of the POI's amenity in the venue data. An amenity kind (toilet, café, restaurant,
  help desk, prayer room, shop, theatre, stairs, lift) is tinted and falls back to the bundled glyph
  (`GADSettings.usesVenueAmenityIcons`).
  - Spaces: the galleries. The gallery geofence (`geofence_type` gallery) gives the outline, else the
    gallery's polygon feature with the id in `metadata.gallery_id`. The POI with the same `remote_id` gives the name, the level, the category (its amenity, such as "Thematic
    Gallery") and the description.
  - Highlights: the artworks that list the "Highlight" amenity in `included_amenities`
    (`VenuePlace.highlightAmenityID`), with `metadata.artist_name` and the gallery.
  - Amenities: toilet, café, help desk, prayer room and shop. Stairs and lifts are not listed.
  - Only the museum's POIs are listed: the `place_id` of the gallery POIs. The GAD organisation also
    holds the DCT office.
- The map draws no amenity icons: the Amenities list and the callout show them. A gallery's icon
  is on a circle of white at 30 % with a white border; an icon in the venue data without a circle of
  its own shows the design best. The circle has the data icon's size in points, which the style's
  `icon-size` scales: a 120 px icon at 0.2 is 24 pt, as in MapTap.
- A gallery is filled on its polygon feature (`type` `gallery`): the one whose `metadata.gallery_id`
  is the gallery's id, else the one around the gallery's POI. Without one, its geofence is filled.
- A row, or a tap on a gallery or a listed POI on the map, shows its level and frames the place at
  31 % of the width and 75 % of the height of the map. A card over the map names it, with its icon,
  its description (else a gallery's category) and its level; a line leads from the card to the place,
  drawn as a black dot in a ring with its title. The line follows the place when the visitor moves the
  map. With a gallery's card open, the other galleries are lighter. An amenity gets the same black dot.
- The texts and map labels follow a change of the app language at once (see [Languages](#languages)).
- The design's About the Building and Collections tabs are not in the package: their content is not in
  the venue data.

The map of Journey Complete (the map button of its bottom bar) is the museum map with the visitor's
position, search and routes.

## Events

`ProximiMap` performs every action itself; the events report them. They arrive on the main actor.

| Event | When |
|---|---|
| `opened(Screen)`, `closed(Screen)` | A screen opened or closed, by `open(_:)` or inside a flow. |
| `craftNewJourneyRequested` | "Craft a new journey" on Manage journey, after it closed. The host app shows its journey crafting. |
| `curatedTourChangeRequested` | "Edit stops" on Manage journey for a curated tour, after it closed. The host app shows its tour choice. |
| `arrivedAtMuseum` | `isAtMuseum` became `true`. Once per launch. |
| `wristbandChanged(WristbandStatus)` | The wristband session changed. |
| `trackingChanged(TrackingHealth)` | During a journey: the wristband's positions stopped (`lostPlace` after `trackingLostAfter`, `stoppedResponding` after `trackingStoppedAfter`), came back (`tracking`), or the visitor is in a privacy zone (`privacyZone`, never lost there). An ended wristband binding gives `stoppedResponding` at once. |
| `geofenceEntered(ProximiGeofence)`, `geofenceExited(ProximiGeofence)` | Every geofence enter and exit, with or without a journey. An artwork geofence has `type` `artwork` and the collection id in `artworkID`. An exit comes `GADSettings.geofenceExitDelay` (5 s) after the position left the geofence (SDK 6.0.0-beta.63). |
| `journeyChanged(JourneySummary?)` | A new, planned, edited or deleted (`nil`) journey, and the progress after the journey screen closed. |
| `nextStop(ProximiStop)` | The route leads to this stop now. |
| `stopNearby(ProximiStop)` | The active stop is less than `stopNearbyMeters` away on the visitor's level. Once per stop. The package posts no notification for it. |
| `galleryNearby(ProximiGallery, stop: ProximiStop)` | The gallery of the active stop is nearby: one of its entrances is less than `galleryNearbyMeters` away in a straight line on the visitor's level, or the visitor is inside the gallery's outline. An entrance is a POI with the amenity `galleryEntranceAmenityID` and the gallery's id in `metadata.gallery_id`; a gallery without an entrance POI uses its own POI. Since 1.42.0 it is also sent when the visitor enters another gallery that has an artwork of the journey still to visit, once per entry, with the first such artwork as `stop`, after the visitor has been inside for `otherGalleryNearbySeconds`. Sent once while the gallery stays the gallery of the active stop, also for a journey opened there. Two stops in a row in one gallery send it once; a journey that comes back to a gallery sends it again. Not sent during a pause or a detour; sent again when the journey resumes. |
| `positionUncertain(ProximiStop)` | `ProximiMapView` without `.uncertainPositionPrompt`: the position's accuracy is worse than `uncertainAccuracyMeters` and the active stop is within it. At most once per `locationQuestionQuietPeriod`. With `.uncertainPositionPrompt` the view asks "Probably at …" instead. |
| `artworkArrived(ProximiStop)` | The visitor is at an artwork of the journey. Once per visit of the artwork. The active stop: the visitor is in its artwork geofence (they entered it, a fix lies in it, or the SDK counts them inside it: `enteredGeofenceIds`, also for a journey opened inside it). With `advancesOnArtworkExit` `false` it comes at the same moment, before `artworkAdvanceDelay`. An artwork further down a personalised journey: after `outOfOrderDwell` inside its geofence it becomes the active stop (`nextStop`), then `artworkArrived` comes; with `visitsOutOfOrderAtEntry` it comes just before its `artworkVisited`. Not sent during a detour, while the journey is paused, for the other artworks of a curated tour, or for an artwork the host app marked visited. Every fix is checked, also on a leg without a route. `geofenceEntered` arrives at the enter. |
| `artworkVisited(ProximiStop, cause: ArtworkVisitCause)` | An artwork of the journey is visited: its stop is done. Sent for every cause: `.left` (the visitor was more than `artworkVisitedMeters` from the border of the geofence for `artworkVisitedSeconds`), `.enteredAnotherArtwork` (a fix outside the artwork's geofence and in the geofence of another open artwork of a personalised journey, or of the next artwork of a curated tour), `.advanceDelay` (`artworkAdvanceDelay` after the arrival, with `advancesOnArtworkExit` `false`), `.outOfOrder` (personalised journeys with `visitsOutOfOrderAtEntry`, or with `advancesOnArtworkExit` `false`: the visitor was at an artwork further down the journey; the stops ahead are ordered again), `.journeyMovedOn` (a detour ended or the visitor chose another stop while at the artwork) and `.app` (the host app set the stop to `.visited` through the `journey` binding of `ProximiMapView`). The host app does not set the stop to `.visited` again for this event. For one artwork the order is `artworkArrived`, `artworkVisited`, then `nextStop`, `stopOrderChanged` or `journeyFinished`. The SDK's `geofenceExited` of the artwork does not move the journey. |
| `artworkReached(ProximiStop)` | Deprecated: use `artworkVisited`. Sent after `artworkVisited` for every cause but `.outOfOrder` and `.app`. Removed in a later release. |
| `artworkVisitedOutOfOrder(ProximiStop)` | Deprecated: use `artworkVisited` with the cause `.outOfOrder`. Sent after it. Removed in a later release. |
| `stopOrderChanged(ProximiJourney)` | `ProximiMapView` with `.progress`: the view ordered the stops again, from the visitor's first position, after an artwork visited out of order or after a detour. The journey in the host app's ids and its new order; the `journey` binding already holds it. A change of the states alone does not send it. |
| `skipRequested`, `stopSkipped`, `skipCancelled` (`ProximiStop`) | A swipe on a stop in the list, "Skip it", "Keep it". `ProximiMapView` without `.skipPrompt` sends only `skipRequested`. `skipUndone` is not sent since 1.13.0. |
| `stopPlaceDeleted(ProximiStop)` | The stop's POI was deleted on the backend while the journey screen is open. Once per stop. With `.progress` (and in `ProximiMap`) the stop is skipped. |
| `amenitySelected(ProximiStop)` | An amenity picked on the map. A card shows it with "Go here"; the map marks it in red and shows it with the visitor, or its own floor around it (`amenityFramingMinimumMeters`). |
| `detourStarted(ProximiStop)`, `detourEnded(ProximiStop, completed:)` | "Add a stop" on an amenity's card during a journey, or the host app's `destination`; the detour reached (`completed`) or left. |
| `destinationUnavailable(poiID:reason:)` | `ProximiMapView` does not route to the host app's `destination`: `.unknownPlace`, `.noRoute` or `.noPosition`. `poiID` is the id the host app gave. The view sets the binding back to `nil`. |
| `journeyPaused` | "Add a stop" on an amenity's card during a journey, or a `destination` of the host app that became a detour (since 1.42.0), after `detourStarted`: the journey waits for "Resume your Journey" or the host app's `isPaused` `false`. `isPaused` is `true` before it. |
| `journeyResumed` | "Resume your Journey": after a detour, or on the card of a journey the host app paused (`ProximiMapView`'s `isPaused`). |
| `offRoute(duration:)`, `backOnRoute` | The visitor has been off the route for `offRouteSeconds`; the visitor is on the route again. |
| `journeyFinished` | Every stop is visited or skipped. Journey Complete shows with `ProximiMap` and with `ProximiMapView.Options.journeyComplete`. |
| `floorWithoutPositioningEntered(level:)`, `floorWithoutPositioningLeft(level:)` | See "Floors without positioning". |
| `modeChanged(VisitMode)`, `recentred`, `accessibleRoutesChanged(Bool)` | The Map / List toggle, "Centre on me", the accessible routes button. |
| `exitRequested`, `exitConfirmed`, `exitCancelled` | Back during a journey in progress (a stop visited or skipped, not finished), "Leave the tour", "Carry on". |

The museum map sends only `opened` and `closed`; the other screen events come from the journey screen.

`ProximiStop` has the POI `id`, the `title`, the artwork's collection id `artworkID` (`nil` for an
amenity), the `level` and the artwork's `gallery`.

`ProximiGallery` is the gallery of an artwork: the POI whose `remote_id` is the artwork's
`metadata.gallery_id`. It has the POI `id`, the `galleryID` (that `remote_id`), the `title`, the `level`
and the POI's `latitude` and `longitude`. `ProximiStop.gallery` is `nil` for an amenity, for an artwork
without a `gallery_id` and for a gallery without a POI.

`JourneyNavigator.activeStop` (`onNavigator`) is the map library's `JourneyStop`. It has the POI id
(`poiID`) and no `remote_id`. Take the collection id and the gallery from the `ProximiStop` of
`nextStop`, `stopNearby` and `galleryNearby`.

## Settings

Every time and distance of the screens is in `GADSettings`. Set them in the configuration:

```swift
var settings = GADSettings()
settings.offRouteMeters = 50
settings.postsGeofenceNotifications = false
let configuration = GADConfiguration(
    apiBaseURL: apiBaseURL, applicationToken: applicationToken,
    relayAPIBaseURL: relayAPIBaseURL, relayAPIAppToken: relayAPIAppToken,
    settings: settings
)
```

| Setting | Default | Effect |
|---|---|---|
| `trackingLostAfter` | 110 s | Seconds without positioning before `ProximiMapEvent.trackingChanged(.lostPlace)`. The SDK reports positioning unavailable about 10 s after the last fix: about 2 min. |
| `trackingStoppedAfter` | 170 s | Seconds without positioning before `ProximiMapEvent.trackingChanged(.stoppedResponding)` (about 3 min). |
| `advancesOnArtworkExit` | `true` | The journey moves to the next stop when the visitor leaves the active artwork: `artworkVisitedMeters` and `artworkVisitedSeconds`, or a fix in another artwork's geofence (Nagarro, 2026-10-30; GAD PM, 2026-11-15). Inside it the card and the destination marker keep the artwork, with no instruction, and the route shows the leg to the next stop (GAD PM and Nagarro, 2026-10-30). `false`: `artworkAdvanceDelay` after entering it. |
| `artworkAdvanceDelay` | 2 s | With `advancesOnArtworkExit` `false`: from the arrival at an artwork (its geofence) to the route to the next stop. |
| `artworkVisitedMeters` | 5 m | With `advancesOnArtworkExit`: the artwork the visitor arrived at is visited when they are more than this far from the border of its geofence for `artworkVisitedSeconds` (GAD PM, 2026-11-15). A visitor on another level counts as beyond it. |
| `artworkVisitedSeconds` | 2 s | The time beyond `artworkVisitedMeters`. One position beyond the distance does not end the visit. |
| `positionGapSeconds` | 5 s | A gap in the positions: more than this long without one. The first position after a gap runs no artwork rule of the journey (arrival, out-of-order visit, the time beyond `artworkVisitedMeters`) until the next position confirms it; that time starts again at the confirming position. 0 turns the rule off. |
| `positionGapAgreeMeters` | 5 m | The next position confirms the first position after a gap when it comes within `positionGapSeconds` and lies within this distance of it. A position that does not confirm waits for the next one in the same way. |
| `outOfOrderDwell` | 0 s | Time inside another artwork's geofence before it counts as entered out of order (personalised journeys only). |
| `fieldLogUploadInterval` | 900 s | `ProximiMap`: seconds between two uploads of the field log to the relay-api. 0 sends nothing. See "Log upload". |
| `visitsOutOfOrderAtEntry` | `false` | `false`: an artwork entered out of order becomes the active stop and is visited by the rules of any artwork the visitor arrived at. `true`: it is visited at the entry, as before 1.48.0. With `advancesOnArtworkExit` `false` it is always visited at the entry. |
| `amenityArrivalMinimumMeters`, `amenityArrivalMaximumMeters`, `amenityArrivalDwell` | 5 m, 10 m, 5 s | An amenity is reached within 2.5 × the position accuracy, within these bounds, for this time. |
| `positionBarriers` | `BarrierConfiguration()` | How barrier features stop a position that jumps through a wall (`ProximiioConfiguration.positioning.barriers`, SDK 6.0.0-beta.71): `isEnabled` (`true`), `armingPositions` (10 positions on a floor before any is stopped), `maxWalkingSpeed` (2 m/s), `wallMargin` (0.4 m), `releasePositions` (10) and `releaseMinimumDuration` (5 s). No effect in a venue without barrier features. `ProximiMap` sets it when it starts the SDK; `ProximiMapView` uses the host app's SDK configuration. |
| `geofenceExitDelay` | 5 s | Time outside an entered geofence or privacy zone before the SDK reports the exit (`ProximiioConfiguration.geofenceExitDelay`, SDK default 3 s). Enters are reported at once. `ProximiMap` sets it when it starts the SDK; `ProximiMapView` uses the host app's SDK configuration. 0 reports the exit at the first position outside. |
| `privacyZoneExitDelay` | 1 s | Time outside an entered privacy zone before the SDK reports its exit (`ProximiioConfiguration.privacyZoneExitDelay`, SDK 6.0.0-beta.72). The first position after a privacy zone comes after this time. `nil` uses `geofenceExitDelay`. Set by `ProximiMap`; `ProximiMapView` uses the host app's SDK configuration. |
| `stopNearbyMeters` | 5 m | The distance of `ProximiMapEvent.stopNearby`. |
| `galleryNearbyMeters` | 5 m | The distance of `ProximiMapEvent.galleryNearby`, from an entrance of the gallery, or from the gallery's POI when it has no entrance POI. |
| `otherGalleryNearbySeconds` | `nil` | Seconds inside a gallery that is not the gallery of the current artwork before `galleryNearby` reports it. `nil` takes `galleryEntryOrderSeconds`, the position that orders the journey again. 0 reports on the first position inside. |
| `galleryEntranceAmenityID` | the GAD entrance amenity | The amenity of the gallery entrance POIs. An entrance names its gallery in `metadata.gallery_id`; a gallery can have several (GAD PM, 2026-11-15). |
| `mapTopFadeHeight`, `mapBottomFadeHeight` | 110 pt, 170 pt | The heights over which the journey map fades out at the top and the bottom of its card. The faded part, and the whole card in List mode, show what the host app draws behind `ProximiMapView`. 0: no fade. |
| `offRouteMeters`, `offRouteSeconds` | 12 m, 300 s | "Looks like you've left your route": this far from the leg to the current destination, or off the journey this long. Back within two thirds of the distance the visitor is on the leg again. |
| `offRouteWarningSeconds` | 10 s | How long "Looks like you've left your route" stays open, unless the visitor closes it. |
| `refreshesRouteInGallery`, `galleryRouteRefreshMeters`, `galleryRouteRefreshSeconds` | `true`, 3 m, 3 s | Personalised journeys, the visitor in the gallery of the current artwork: this far off the leg, the stops ahead are ordered again from the visitor and the leg is drawn again from the visitor, at most this often. No warning shows. `false`: the leg stays until `offRouteMeters`. |
| `ordersAtGalleryEntry`, `galleryEntryOrderSeconds` | `true`, 3 s | Personalised journeys: when the visitor has been this long in a gallery that holds an artwork still to visit, and the current artwork is in another gallery, the stops ahead are ordered again from the visitor. Once per entry, no warning. An entry while paused, during a detour or at a reached artwork is checked when that state ends. |
| `ordersVisitorGalleryFirst` | `true` | Personalised journeys: every order from the visitor puts the artworks of the gallery the visitor is in (for `galleryEntryOrderSeconds`) first, also when an artwork of another gallery is nearer by the route. `false`: the nearest artwork by the route goes first, as in 1.51.0. |
| `ordersDoneStopsFirst` | `true` | `ProximiMapView` with `.progress`, personalised journeys: the visited and skipped stops of the journey the host app passes go before the pending ones, each group in the host app's order, and the view writes that order back. `false` keeps the host app's order. |
| `orderSwitchMinimumMeters` | 3 m | Personalised journeys, the checks that run while the visitor walks (the route refresh in the gallery, the order off the route): another artwork becomes the current stop only when it is this many metres nearer to the visitor than the current stop, in a straight line. An artwork of the visitor's gallery takes the place of one outside it at any distance. 0: every other order changes the stop, as in 1.52.0. |
| `artworkArrivalMarginMeters`, `artworkArrivalMarginSeconds` | 0 m (off), 3 s | With a distance above 0: the visitor has arrived at the current artwork after this time within this distance of its geofence, outside it and inside no geofence of another open artwork of the journey. 0 m: only a fix inside the geofence is the arrival. Keep it below `artworkVisitedMeters`. |
| `ordersNearestArtworkInGalleryFirst` | `true` | Personalised journeys: in the gallery of the current artwork, the nearest open artwork of that gallery becomes the current stop when it is `orderSwitchMinimumMeters` nearer to the visitor, in a straight line, also for a visitor on the leg. Checked at most every `galleryRouteRefreshSeconds`. `false`: the stop changes only off the leg. |
| `ordersInOpenArea`, `openAreaOrderMinimumMeters`, `openAreaOrderSeconds` | `true`, 15 m, 20 s | Personalised journeys, the visitor in no gallery of the journey: the stops ahead are ordered again from the visitor when that order starts with another artwork and saves this many metres of walking by the route. Checked at most this often. `false`: outside the galleries the order changes only after a visit and after a detour. |
| `followsAgainAtGalleryChange` | `true` | The journey map follows the visitor again each time they enter or leave a gallery, when a gesture left the camera free. Not while the journey is paused. `false`: only "Centre on me" takes the follow again. |
| `followsAgainAfterSeconds` | `5` | The journey map follows the visitor again this many seconds after the last pan, zoom or rotation that left the camera free. `0`: off. Not while the journey is paused, while the map shows a picked place, the stop without a position, the lift or stairs view or another floor than the visitor's. |
| `connectsRouteToPosition` | `false` | The journey map draws a line from the visitor to the nearest point of the route ahead, at every position, on the visitor's floor. The route is not computed again. No line within 2 m of the route's end or after the arrival. |
| `routeConnectorMaximumMeters` | 6 m | The longest line `connectsRouteToPosition` draws. Further from the route there is no line. |
| `visitsArtworkAtAnotherArtwork` | `true` | An artwork the visitor has arrived at is marked visited when the visitor enters the geofence of another artwork of the journey and is outside its own. `false`: only `artworkVisitedMeters` and `artworkVisitedSeconds` mark it visited. |
| `galleryLeftMeters` | 5 m | Gallery first: an artwork whose gallery the visitor has left, this far outside its outline or on another floor, leads to the gallery again. |
| `skipsWhilePaused` | `false` | Journey list while the journey is paused: `false`: a swipe on an artwork skips nothing, reports no event and shows "Resume your journey to skip the artwork" with "Dismiss"; the same text replaces the swipe hint. `true` keeps the swipe. |
| `skipsAtSwipe` | `true` | Journey list: a swipe on an artwork asks for the skip at once (`skipRequested`, and the dialog with `.skipPrompt`). `false`: the swipe reveals the skip button, and a tap on it asks for the skip. |
| `skipsAtSwipeBothWays` | `true` | With `skipsAtSwipe`: a swipe towards either edge asks for the skip. `false`: only a swipe towards the leading edge. |
| `wrongFloorSeconds` | 10 s | Time on a floor the route does not take before the visitor counts as off the route. |
| `routeSnapMeters` | 0.5 m | The dot is drawn on the route within this distance. Display only. |
| `progressCorridorMeters` | 3 m | The walked part of the route moves only while the position is within this distance of the leg. `nil`: at any distance. The remaining distance and the instructions follow every position. |
| `routeToStopMaximumMeters` | 15 m | A route ends where its stop projects onto the path network. The line goes on in a straight line to the stop when the stop is at most this far from that point; the remaining distance and the walking time include that segment. A leg to a gallery's POI (gallery first) ends on the path. 0: every route ends on the path. The SDK routes to a stop at most 15 m from a path, so 15 m extends every route. |
| `routeFromOriginMaximumMeters` | 15 m | A route starts where its origin projects onto the path network. The line starts at the origin, in a straight line to that point, when the origin is at most this far from it. The origin is the visitor's position when the route is computed; the segment does not move with later positions. 0: every route starts on the path. |
| `followZoom` | 19 | Zoom of "Centre on me", of the first position and of the follow, in personalised and curated journeys, while the visitor is in no gallery. |
| `galleryFollowZoom` | 20 | Zoom of the follow while the visitor is in a gallery, in personalised and curated journeys; `nil` for `followZoom`. A camera the visitor moved stays. |
| `startZoom` | 17 | The journey map shows the visitor at this zoom for `startZoomSeconds`, then follows them: when the journey starts, on the first fix and when the position comes back. `nil` follows at once. |
| `startZoomSeconds` | 2 | How long the journey map stays at `startZoom`. |
| `groupsStopMarkers` | `true` | Journey stop markers that would overlap show as one marker, with a black badge holding the number of the others. |
| `positionWithoutFixesOpacity` | 0.45 | The opacity of the position dot without new positions and in a privacy zone. The dot turns grey and stays; its accuracy ring does not grow. 0 hides the dot. |
| `showsStopDots` | `false` | `true` shows a journey artwork without a numbered marker as a dot without a number: an artwork in a gallery the visitor is not in, a skipped artwork, and every artwork while the route leads to a gallery. `true` in 1.43.0. |
| `showsStopIcons` | `true` | Draws a pin in the marker of a journey artwork on the map and in the badge of its row in the journey list (since 1.60.0) while `showsStopNumbers` is `false`: white on the red circle of the current artwork, dark in the others. `false` shows the circles alone. |
| `shapesGalleryLabelsByType` | `false` | Draws a gallery's name label on the journey map in the shape of the gallery's type: a pill for a single-artist gallery, a rectangle with square corners for a thematic one. The type is the title of the amenity of the gallery's POI. A gallery of no known type has the pill. `false` draws every label as a pill. |
| `showsStopNumbers` | `false` | `true` shows the number of a journey artwork in its marker on the map, on the stop card and in the list. `false` shows the same circles without the number. The badge of grouped markers keeps its count. |
| `ordersFromVisitorGallery` | `true` | `true` orders the stops ahead of a personalised journey again from the visitor when an artwork is marked visited while the visitor stands in another gallery than the next stop's, and that gallery has an artwork still to visit. |
| `bearingSettlingTime` | 1.5 s | Time the heading-up map takes to turn to a new heading (`MapOptions.bearingSettlingTime`, map default 0.9 s). |
| `bearingDeadband` | 5° | Heading changes smaller than this do not turn the map (`MapOptions.bearingDeadband`, map default 0°). |
| `minimumZoom`, `maximumZoom` | 15, 22 | The zoom levels the visitor cannot go beyond on every map of the package; `nil` for the map library's limits. The frames the map sets keep to them too (`MapOptions.minimumZoom`, `maximumZoom`, map 6.0.0-beta.52). |
| `cameraBounds` | `.guggenheimAbuDhabi` | The box the screen stays inside on the journey map and the Explore Museum map, for gestures and for every camera move; `nil` for no limit (`MapOptions.cameraBounds`, map 6.0.0-beta.62). The default is south-west 24.53557985, 54.39348543 and north-east 24.54644005, 54.40758853 (latitude, longitude). The map stops zooming out where the box covers the view: near zoom 15.6 on an upright iPhone of 390 × 844 pt and near 16.3 on an upright 13-inch iPad. A `minimumZoom` below that zoom is not reached. With the heading-up map a corner of the view can show past the box. |
| `ordersGalleriesByWalkingTime` | `true` | `true` picks the first gallery on a floor and the gallery after a finished one by routed walking time (`JourneyOrderStrategy.floorThenGalleryRouted`, map 6.0.0-beta.62). `false` picks them by straight-line distance. Which floor comes next and the order inside a gallery use straight-line distance in both. A stop without a route uses the straight line. The first proposal asks the SDK for the walking time between every pair of stops; the time on the GAD venue is not measured. |
| `smoothsPosition` | `false` | `true` slides the position dot toward each fix; `false` draws it on each fix, without the delay of the sliding. |
| `mapLoadingTimeout` | 20 s | The longest time a map shows its spinner while the venue's features are not on the map. |
| `exploreMapRevealMaximumSeconds` | 4 s | The Explore map stays hidden under its spinner until the map library has drawn the whole venue at the first frame of the camera, then fades in at once. This is the longest wait after the camera is set. `0`: the map shows from the start. |
| `amenityFramingMinimumMeters` | 40 m | The smallest area the map shows for an amenity picked in the menu. |
| `exploreFramingMaximumMeters` | 150 m | The Explore Museum map opens on the spaces whose centre is at most this far from the median centre of all spaces. `nil` frames every space. |
| `galleryFirstMarginMeters` | 50 m | Gallery first: an artwork farther than this outside its gallery's geofence, or on another floor, is routed to directly. |
| `liftRideDwell`, `liftExitFixes` | 3 s, 2 | Seconds of fixes inside a lift outline before the visitor counts as riding it, and the fixes outside that end the ride. The field log records the rides. |
| `levelsWithoutPositioning` | [0] | Floors without positioning. See "Floors without positioning". |
| `levelChangerReachedMeters` | 5 m | Distance from the lift or stairs to a floor without positioning at which the lift or stairs view shows. |
| `levelChangeViewSeconds` | 5 s | How long the lift or stairs view shows before the map shows the floor without positioning. |
| `rideFloorHoldMeters` | 20 m | After the lift or stairs view of a ride, the map shows the floor the ride ends on until a fix on another floor than the ride's start, or a fix on that floor this far from the lift or stairs. |
| `floorWithoutPositioningMaximumSeconds` | 1800 s | After this time on a floor without positioning with the same destination, the map follows the visitor again. |
| `uncertainAccuracyMeters`, `locationQuestionQuietPeriod` | 8 m, 120 s | "Probably at …": an uncertain position near the next stop, and how long an answered prompt stays quiet. |
| `firstFixWait`, `lateOrderWindow` | 5 s, 60 s | A new personalised journey waits this long for a fix before it is ordered without one, and the first fix within the window orders it again. |
| `liveActivityMinimumInterval` | 5 s | The shortest gap between two Live Activity updates of the instruction. |
| `postsGeofenceNotifications` | `true` | A notification for every enter and exit of a geofence with a name, and the notification authorization request once a wristband is connected. The package posts no "next stop" notification; a host app can post one for `ProximiMapEvent.stopNearby`. It sets the `UNUserNotificationCenter` delegate, which shows them in the foreground. A host app with its own delegate turns it off. |
| `notifiesGeofenceEvents` | `true` | With `postsGeofenceNotifications`: `false` posts no geofence notification; the authorization and the foreground banners stay. |
| `venueDataRefreshInterval` | 300 s | Deprecated, no effect since 1.8.0. The SDK's `ProximiioConfiguration.syncInterval` sets how often changes arrive. See "Venue data changes". |

## Artwork details in the list

A journey list row shows the artist and "AR" and audio badges from the artwork's POI
`properties.metadata`. Without `artist_name` the row shows the level. The stop card shows the same
badges while it names the artwork.

| Key | Value | Shows |
|---|---|---|
| `artist_name` | String, or an i18n object like `title_i18n` | The artist under the title. |
| `augmented_reality` or `has_ar` | `"enabled"` or `true` | "AR". |
| `audio` or `has_audio` | `"enabled"` or `true` | A note. |

In the GAD venue data on 2026-10-15 one artwork has `augmented_reality` and `audio` (Tongari-kun).

### Gallery headers

In a personalised journey the list shows a header before the stops of each gallery. The gallery of
an artwork is its `metadata.gallery_id`, named by the title of the POI whose
`remote_id` is that id ("G403 Weaving"). An artwork without one is under the gallery outline it lies
in, else under its level ("Level 4"). The GAD venue data on 2026-10-15 has `gallery_id` on artworks in
18 galleries; 14 of the 18 have a gallery POI.

## Floors without positioning

A floor in `GADSettings.levelsWithoutPositioning` has no positioning. In stage 1 that is the GAD
level 0, with the café and the prayer room. A route there, on the journey map and the museum map of
Journey Complete:

1. leads to the lift or stairs as usual;
2. within `levelChangerReachedMeters` of the lift or stairs, shows the lift or stairs view ("Take the
   stairs to level 0", "Hey, it looks like you’re on a level where I can’t locate you.") for `levelChangeViewSeconds`; a tap
   ends it;
3. shows that floor without the route, with the destination highlighted. The map does not follow the
   visitor there, no off-route warning shows, the position is not checked against artwork geofences
   (their enter events still count), and the card says that the position is not shown;
4. on the journey map, "Resume your Journey" there starts the way back: the map stays on that floor
   without the route and highlights the lift or stairs to the next stop's floor nearest the destination.
   The card reads "NEXT STOP IS LEVEL 1", the stop and "Head to Level 1 by lift or stairs". The first
   new fix ends it.

The map follows the visitor again when the destination changes (another stop or route), on "Centre on
me" or the floor button, after the way back, or after `floorWithoutPositioningMaximumSeconds`.
The journey screen sends `floorWithoutPositioningEntered(level:)` and `floorWithoutPositioningLeft(level:)`.
The view shows the lift or stairs icon until the animation from the design team exists.

## Accessibility

The host app sets the visitor's accessibility needs. Every route then avoids what they name, and a
change re-routes the route on screen:

```swift
map.routeAccessibility = RouteAccessibility(avoidsStairs: true, avoidsRevolvingDoors: true)
```

| Need | Avoids, where the venue data marks it |
|---|---|
| `avoidsStairs` | Level changers with `type` `staircase`. |
| `avoidsEscalators` | Level changers with `type` `escalator`. |
| `avoidsRevolvingDoors` | Path pieces within `radius` of a `door` point feature. |
| `avoidsInaccessiblePaths` | Routing paths with `narrowPath: true`. |

- The GAD venue data on 2026-10-14 has staircases and elevators. It has no escalators, no `door`
  features and no `narrowPath` paths, so only `avoidsStairs` changes routes until the data has them.
- The journey map and the museum map of Journey Complete have an accessible routes button (the ISA
  wheelchair of the design, with a black outline while on). While it is on, routes avoid all four (`RouteAccessibility.accessible`), whatever the host app set.
  Its state is kept on the device for both maps and later launches.
- When no route meets the needs, the museum map shows "No route from here with your accessibility
  settings." In a journey, the stop card shows "No route to this stop with your accessibility
  settings." and the stop keeps its place; in a personalised journey the visitor can skip it in the
  list.

## Live Activity

The journey screen starts, updates and ends the Live Activity. The widget extension shows it:

```swift
import ProximiioGADLiveActivity
import SwiftUI
import WidgetKit

@main
struct Widgets: WidgetBundle {
    var body: some Widget {
        VisitActivityWidget()
    }
}
```

## Field log

`FieldLog` writes relay positions, positions during a visit, tracking health, artwork arrivals, journey,
binding and `ProximiMap` events, and the state of each map when it changes (venue features on the map,
features left out, style source, floor, zoom, the style's fonts the glyph server does not have, last
error), to `Documents/gad-debug.log`. It does not write the SDK's geofence
events. It is on by default since 1.49.0. To turn it off, set `FieldLog.isEnabled = false` at launch,
before `start()` and before the first map view. `FieldLog.logLaunch()` writes the app version and build:

```swift
FieldLog.logLaunch()
```

### Log upload

The package sends the field log to the relay-api: `POST <relay base URL>/v1/app-logs` with the relay app
token as `Authorization: Bearer`. It sends the lines written since the last accepted upload, 10 s after
the start, every 15 minutes, and when the app goes to the background. The log goes only to the relay
base URL the host app uses, so a production build sends it to the relay of its installation. The log
holds positions, the wristband label and the binding id, and no token.

- With `ProximiMap`, `start()` starts the uploads with the relay base URL and app token of its
  `GADConfiguration`. `GADSettings.fieldLogUploadInterval` (900 s) is the interval; 0 sends nothing.
- With `ProximiMapView`, the host app owns the wristband binding. Call this once, after the binding is
  created:

```swift
FieldLog.startUploading(binding: binding)            // every 15 minutes
FieldLog.startUploading(binding: binding, interval: 300)
```

- `FieldLog.startUploading(relayURL:appToken:interval:)` takes the two values directly.
  `FieldLog.stopUploading()` stops the uploads.
- With `ProximiMapView`, bind the wristband with `FieldLog.bind(tagID:with:)` in place of
  `binding.bind(tagID:)`. It returns and throws the same, and writes
  `wristband bind: tag <label> · started` before the request and the result after it, so a bind
  that fails, is cancelled or does not return is in the log:

```swift
let session = try await FieldLog.bind(tagID: label, with: binding)
```

- With `FieldLog.isEnabled` `false` nothing is written and nothing is sent.
- An ended session of the binding of `startUploading(binding:)` or `bind(tagID:with:)` becomes
  `.unbound`: when the state becomes `.ended(reason)`, the package calls `forgetLocalSession()`.
  `stateChanges()` gives `.ended(reason)` first, then `.unbound`. This also works with `isEnabled`
  `false`. `FieldLog.forgetsEndedSession = false` turns it off (1.88.0).
- A chunk the relay did not accept is sent again unchanged, with the same sequence number
  (`X-Log-Seq`). The other headers are `X-Log-Install` (a random id per install), `X-Log-Platform`,
  `X-Log-App`, `X-Log-App-Build` and `X-Log-GADKit`. After `401` or `403` the uploads stop until the next
  start. The file keeps the last 4 to 8 MB; older lines that were not sent are lost.

`FieldLogShareButton()` opens the share sheet with the file. A line is `[GAD] <time stamp> <message>`;
the time stamp is ISO 8601 in UTC with the date and milliseconds (`FieldLog.timeStamp`).

Each bind writes `wristband bind: tag <label> · binding <id>`, or `tag <label> · failed: <error>`. The label
is the band's id as scanned; the relay team looks the band up by it.

Two lines time the start and each map:

- `map: ready · 237 places · start 4.92 s`: the time `start()` took.
- `map timing explore: style cache 0.01 s · features 968 1.32 s · camera ready 1.32 s · shown 1.32 s · drawn 1.80 s, 2.82 s after open()`:
  the time from the map view's appearance to each style the map took, the first venue features on the
  map, the camera framing the venue, and the first frame MapLibre drew with the venue's features,
  tiles, icons and labels (`drawn`, the map's `venueDrawing`, map 6.0.0-beta.56). `shown` is the last of
  the first venue style, the features and the camera. After a screen opened with `open(_:)`, the time
  from that call follows `drawn`. A view closed earlier writes `closed … before drawn`. A style the
  map takes later gets a line with `after drawn`, and a second drawing a line `drawn again`: the style
  was loaded twice.

## Debug builds

In the Debug configuration `start()` reads these launch arguments:

| Argument | Effect |
|---|---|
| `-journeyPlayback <journey id>` | Plays a journey stored on Proximi.io instead of the wristband. |
| `-journeySpeed <x>` | Playback speed. Default 1. |
| `-journeyLoop` | Restarts playback after the last waypoint. |
| `-listJourneys` | Prints the organisation's places and journeys with their ids. |
| `-pairWristband <code>` | Binds the wristband after the start. Ignored with `-journeyPlayback`. |
| `-visit "<title>,<title>,…"` | Stores a journey through the first place matching each title and opens it. |
| `-visitKind personalised\|curated` | With `-visit`: the kind of journey. Default personalised. |
| `-visitList` | The journey opens in List mode. |
| `-visitAutoAdvance` | The journey advances 5 m after the visitor leaves a stop. |
| `-openMap` | Opens the Explore Museum map. |
| `-hostedMap` | With `-visit` or alone: the journey in `ProximiMapView` with the default options and a debug bar. With `-openMap`: `ProximiExploreView`. |
| `-hostedDestination <title>` | With `-hostedMap`: after 5 s sets `destination` to the place with this title, else the first whose title contains it, by its `properties.id`. |
| `-routeTo <title>` | With `-openMap`: routes to the first place whose title matches, after the first position. |
| `-routeAvoid stairs,escalators,revolvingDoors,inaccessiblePaths` | Sets `routeAccessibility`. |

Sandbox data (GAD Sandbox organisation):

| Kind | Value |
|---|---|
| Hosts | `https://api.proximi.fi`, `https://relay-api-sandbox.proximi.fi` |
| Test wristbands | `1000054522`, `1000045550`, `1000045662` |

Journeys of the GAD Sandbox organisation on 2026-10-14, for `-journeyPlayback <journey id>`. Each one
passes the SDK's `ProximiioJourney.validate()`. `-listJourneys` prints the current list.

| Journey | Id | Waypoints | Path length |
|---|---|---|---|
| Guggenheim walk 1 | `7405e6e6-d9f6-4146-adda-de6adbf4a8a1:c77dfca6-07fd-4c19-bf76-fb92bfdf361c` | 21 | 131 m |
| Guggenheim walk 2 | `7405e6e6-d9f6-4146-adda-de6adbf4a8a1:8c42ce38-c787-4adf-b424-ae7a33a75cce` | 8 | 153 m |
| Guggenheim walk 3 | `7405e6e6-d9f6-4146-adda-de6adbf4a8a1:5bea514e-ad20-416a-bccc-dda10ea7e880` | 18 | 235 m |
| Guggenheim walk 4 | `7405e6e6-d9f6-4146-adda-de6adbf4a8a1:57fbece2-7e6f-4c60-a00d-68f9e8e8c0e3` | 12 | 242 m |
| Guggenheim walk 5 | `7405e6e6-d9f6-4146-adda-de6adbf4a8a1:09ecc5b7-ec2b-4362-849b-d9cc8f670919` | 17 | 200 m, two floors |
| Guggenheim walk 6 | `7405e6e6-d9f6-4146-adda-de6adbf4a8a1:0bc12bdf-c0e5-491e-b7af-ec743831b85a` | 3 | 98 m |
| Guggenheim walk 7 | `7405e6e6-d9f6-4146-adda-de6adbf4a8a1:5bebd389-4f28-4e53-814f-b1ef829fcc3c` | 26 | 131 m |
| Guggenheim walk Test | `7405e6e6-d9f6-4146-adda-de6adbf4a8a1:06ffcc22-d033-4186-af80-c65499902cd4` | 4 | 107 m |
| Guggenheim Highlighted Tour | `7405e6e6-d9f6-4146-adda-de6adbf4a8a1:6718c69c-37e6-4a28-bd44-00aa35c46b2f` | 25 | 495 m |
| DCT Office walk | `7405e6e6-d9f6-4146-adda-de6adbf4a8a1:99a3beee-65cc-43c4-9b35-9e6dbee06e09` | 8 | 34 m, at the DCT office, not the museum |
| Test DCT Walk_Pranav | `7405e6e6-d9f6-4146-adda-de6adbf4a8a1:b9aab2da-09fc-4371-bb46-7071fc010c2f` | 3 | 14 m, at the DCT office, not the museum |

## Privacy

- The SDK reports the visitor to `apiBaseURL`: a visitor id, positions at most every 10 s (or after
  5 m), and geofence enter and exit events. Positions are uploaded every 60 s, when the app goes to the
  background and when it terminates. Geofence enter and exit events are sent as they happen. Without
  network they wait on the device and go out once the network is back. The client requires no consent
  prompt for it.
- Every request to `apiBaseURL` carries the headers `X-Visitor-Id` (the visitor id) and
  `X-Proximiio-SDK` (the SDK version). The API limits the request rate per device by `X-Visitor-Id`. A
  proxy in front of an on-premises API must pass both headers through.
- The SDK's privacy manifest declares Precise Location (App Functionality, Analytics) and Device ID
  (App Functionality, Analytics), neither linked to the user nor used for tracking. Device ID is the
  anonymous visitor id (analytics and the rate limit) and the wristband binding id, which only the
  relay-api receives. The host app's App Store privacy details declare the same.
- `ProximiMap.start()` asks for "While Using the App" location only.
- The maps load the style's raster tiles from the host in `proximiio:raster:tileurl`, without the
  token and the visitor headers.

## Tests

```
xcodebuild test -scheme ProximiioGADKit-Package -destination 'platform=iOS Simulator,name=iPhone 17'
```

## Changelog

Every version is a git tag. **Breaking** marks a change that needs a change in the host app's code or
dependencies; the entry says what to change. Entries before 1.0.0 name the types of the API before
`ProximiMap`.

### 1.88.1 (2026-12-10)

- Fix: `ProximiMap` kept its ended session again. In 1.88.0 its pairing went through
  `FieldLog.bind(tagID:with:)`, so its binding became `.unbound` after `.ended(reason)` too, and
  `wristbandChanged` dropped the notice of the reason (SUPERSEDED, TIMEOUT). The pairing writes the
  same field log lines and is not followed (found by the Android port, T-2055). No change for a
  host app that calls `FieldLog.bind(tagID:with:)` or `FieldLog.startUploading(binding:)`. No pin
  change.

### 1.88.0 (2026-12-10)

- An ended wristband session of the host app becomes `.unbound` (K-84). When the state of the binding
  the host app hands to `FieldLog.startUploading(binding:)` or `FieldLog.bind(tagID:with:)` becomes
  `.ended(reason)`, the package calls `forgetLocalSession()` on it. `stateChanges()` then gives
  `.unbound` right after `.ended(reason)`, and `binding.state` reads `.unbound`. Every reason gets
  it: RETURNED, TIMEOUT, LEFT_VENUE, USER_ENDED, STAFF_REVOKED, EXPIRED, SUPERSEDED, REPLACED,
  SESSION_LOST and an unknown one. It works also while `FieldLog.isEnabled` is `false`.
- Cause: in the UAT test of 2026-12-09 a host app did not react to a session it had restored at
  launch and that then ended (RETURNED at the reception desk, and TIMEOUT). It kept the map and the
  guidance on the ended session for 1 h 38 min.
- A journey screen gets `trackingChanged(.stoppedResponding)` at once, as for `.ended`. After
  `forgetLocalSession()` the provider's connection is `unknown`; the package counts the session as
  ended until the binding binds again.
- Field log: `wristband: session forgotten after ended, <REASON>`, followed by `wristband: unbound`.
- The upload header `X-Log-GADKit` and the relay's install line name the package version again. They
  said 1.76.0 from 1.77.0 to 1.87.0.
- Added `FieldLog.forgetsEndedSession`, `true` by default; `false` gives the behaviour of 1.87.0.
  `ProximiMap` is not affected: it owns its binding. No pin change.

### 1.87.0 (2026-12-05)

- Journey: the first position after a gap in the positions counts for no artwork until the next
  position confirms it (T-2034). A gap is more than `GADSettings.positionGapSeconds` (5 s) without a
  position. The next position confirms when it comes within that time and lies within
  `positionGapAgreeMeters` (5 m). A position that does not confirm waits for the next one in the same
  way, without a time limit. While the rules wait, no arrival and no out-of-order visit is taken, and
  the time beyond `artworkVisitedMeters` does not run; it starts again at the confirming position, so
  a time that ran before the gap does not end the visit there. Cause: on 2026-12-05 a phone got no
  position for 11 s, then one 14.3 m from the visitor, then positions back at the artwork; one such
  position starts the 2 s that mark the artwork visited.
- The time of a position is the time the app got it. The dot, the route, the off-route check and
  the SDK's geofence events are unchanged. The usual cost is one position (about 1 s) after a gap.
- Field log: `position gap <s> s: artwork rules wait for a confirming position` and
  `position gap: confirmed · artwork rules run`.
- Added `GADSettings.positionGapSeconds` and `positionGapAgreeMeters`. Additive; `positionGapSeconds`
  0 gives the behaviour of 1.86.0. No pin change.

### 1.86.0 (2026-12-05)

- Field log: a `geofences inside:` line lists the geofences the SDK counts the visitor inside
  (T-2034): `geofences inside: <n> · <name> (<id>), …`, or `geofences inside: 0`. The journey map
  (`ProximiMapView` and the journey screen of `.proximiMap(_:)`) writes it when it opens and after
  each geofence event that changed the set. It reads `Proximiio.enteredGeofenceIds`, not a list kept
  from events.
- README, "Events": a host app that keeps its own list of entered geofences replaces it with the
  replayed enters when it opens `geofenceEvents(replayingEntered: true)`, or reads
  `sdk.enteredGeofenceIds`. A list that only adds and removes on events keeps a geofence the visitor
  left while no stream was read, for example during a pause (field log of 2026-12-05, T-2034).
  **Host apps on `ProximiMapView` with such a list: check it.**
- No API, setting or pin change.

### 1.85.0 (2026-12-05)

- Field log: a `network:` line names the phone's network, for a Wi-Fi coverage map of the museum
  (T-1936): `network: wifi|cellular|wired|other|none · expensive <bool> · constrained <bool>`. It is
  written at `FieldLog.logLaunch()`, when the log of a binding starts (`ProximiMap.start`,
  `FieldLog.startUploading(binding:)`) and at every change of one of the three values. The source is `NWPathMonitor`: `none` without a
  satisfied path, else the first of Wi-Fi, cellular and wired Ethernet the path uses, else `other`.
  `expensive` is `NWPath.isExpensive` and `constrained` is `NWPath.isConstrained` (Low Data Mode).
- Field log: the `relay position:` line ends with the network type:
  `relay position: ts <engine time, epoch ms> · age <ms> · net <type>`. A parser of the line before
  1.85.0 reads the same first two values.
- The lines hold no Wi-Fi signal strength, access-point address or network name: iOS gives them to
  no normal app. They are written only while `FieldLog.isEnabled` is `true`.
- Journey list: a row is white 50 % (`GlassStrength.row`), as the RPR frame "4 · + List" says
  (2026-12-05). Before, it was the frosted glass below iOS 26 and Apple's Regular glass on iOS 26 and
  later. The frame's blur 6 is not drawn. A row has the white border and no shadow: a shadow
  shows through the fill and turns the row grey. The skip panel keeps its glass.
- Journey list on iOS 26 and later: the Map / List toggle and the bottom bar are white 30 %
  (`GlassStrength.subtle`) in List mode, as below iOS 26 since 1.84.0. Before, they were Apple's
  Regular glass. `subtle` and `row` are the same white fill on every iOS version; the other strengths
  stay Apple's Regular glass on iOS 26 and later (Glass review, 2026-10-24). Map mode is unchanged.
- Added `@_spi(GADApp) GlassStrength.row`. Additive; no public API, setting, permission or pin change.

### 1.84.1 (2026-12-05)

- Journey map and list: the Map / List toggle is in the middle of the card's top in both modes (RPR
  frame "List · scrolling", T-2030, 2026-12-05). Before, it was at the leading edge. Its distance from
  the card's top (32 pt) is unchanged, and search stays at the trailing edge in Map mode.
- Journey list: rows that scroll up are cut by a hard edge 4 pt under the toggle, 86 pt from the
  card's top. Before, they passed under the toggle and faded. The first row stays 90 pt under the
  card's top. The list sheet (white 26 %) fills the card to its top without the top fade.
- `ProximiMapView.Options.progress`: the comment said an artwork is visited at the entry of its
  geofence. It is visited at the exit (`GADSettings.advancesOnArtworkExit`, T-1946). Comment only.
- No API or pin change. Same number as Android 1.84.1.

### 1.84.0 (2026-12-04)

- Journey list, List mode: a white wash over the background in place of the near-white middle (RPR
  review, T-2028, 2026-12-04). The wash is white 80 %, 34 pt in from the sides and 56 pt from the top
  and bottom, with a 22 pt feather, over the whole screen. The list sheet behind the rows is white 26 %
  (was 60 %). The Map / List toggle and the bottom bar are white 30 % (`GlassStrength.subtle`) in List
  mode; the rows keep the frosted glass; Map mode is unchanged. The wash is drawn whether or not the
  host draws a background (`BACKGROUND`), so a host that draws the tour's colour behind the transparent
  view shows the colour at the washed edges; a host without a background shows the colour behind the
  list, not white. The test apps draw the Home pastel (`BackgroundHub`) behind the list.
- Added `@_spi(GADApp) GlassStrength.subtle` (white 30 %). Additive; no public API or pin change.

### 1.83.0 (2026-12-03)

- Explore Museum map key: every legend name and the space category line now come from the amenity in
  the app language — `title_i18n`, then `metadata.title_i18n`, then the untagged `title` for
  `GADSettings.venueDataLanguage`, else the English title until the data has a translation (operator,
  2026-12-03). Galleries are still sorted from facilities and given their icon by the untranslated title
  or the amenity id, so the split holds once a title is Arabic. A lift or staircase row shows the venue's
  Elevator or Staircase amenity title when the data has one, else the package's text. No API or pin change.
- Explore Museum: a gallery card shows "Play video" only when the gallery POI's `metadata.status` is
  `"open"` (trimmed, case-insensitive); a closed, missing or other status hides it (operator, 2026-12-03).
  The button still needs the `onPlayVideo` action set. The map key, the lists and the drawing are
  unchanged. No API or pin change.
- Skip prompt: the Arabic copy of the buttons follows the client's Arabic review — "Skip it" is
  التخطّي and "Keep it" is الإبقاء عليه (Nagarro "Dec1 Arabic changes", 2026-12-01). No API or pin change.

### 1.82.2 (2026-12-02)

- Explore Museum: the selected place's title is no longer drawn under the dot on the map. The card
  already shows the title (operator, 2026-12-02). The dot and the line to the card stay, in a
  left-to-right layout like the map (the 1.82.1 fix), so they do not mirror in Arabic. No API or pin
  change.

### 1.82.1 (2026-12-02)

- Explore Museum, Arabic (right-to-left): the selected gallery's dot, line and title no longer mirror to
  the wrong place. They are placed with `.position(x:)` from the map view's screen coordinates (origin at
  the left), and the map runs left to right, but in Arabic the overlay was right to left, where
  `.position(x:)` measures from the right. `ExploreCallout` now places the dot, line and title in a
  left-to-right layout like the map; the card below keeps the app language (Annina, 2026-12-02). No API or
  pin change.

### 1.82.0 (2026-12-02)

Breaking: `proximiio-sdk-ios-binary` 6.0.0-beta.77 and `proximiio-map-ios-binary` 6.0.0-beta.70. A host
app bumps both.

- Geofence exits have no distance band for GAD. `GADSettings.geofenceCircleExitTolerance` (a fraction of
  the radius) and `GADSettings.geofencePolygonExitToleranceMeters` (metres beyond the ring) default to `0`
  and are passed to `ProximiioConfiguration` where `geofenceExitDelay` is set (`ProximiMap`). The 5 s
  `geofenceExitDelay` stays, so an exit is reported 5 s after the position leaves the geofence. GAD's
  artwork polygons are close — 74 of 83 within 2 m of a neighbour — so the SDK's default band (circle
  20 %, polygon 2 m) left them without an exit (Annina / DCT, infra DOC-15, 2026-12-02).
- A host that shows `ProximiMapView` or `ProximiExploreView` runs on its own SDK, so it sets these on its
  own `ProximiioConfiguration`: the helper `ProximiioConfiguration.withGADGeofencing(_:)`, or the two
  settings by hand. See [Geofence exit tolerance on the host's SDK](#geofence-exit-tolerance-on-the-hosts-sdk).
- Not changed: the `onPlayVideo` of 1.80.0, the AR badge of 1.81.0, the r8 fix of 1.81.1, and every other
  default. The SDK beta.77 adds the two settings; map beta.70 is the re-pin to it, no map logic change.

### 1.81.1 (2026-12-02)

- A host journey applied in place now orders again from the visitor's gallery. When the host app applies
  its journey (an echo of the order, or the current artwork marked visited) while the visitor stands in a
  gallery that still has an artwork to visit and the next stop is in another gallery, the route was going
  to the other gallery; it now stays in the visitor's gallery (buglist r8, field test 2026-11-30;
  production log T-2018). `performApply` calls `orderFromTheVisitorsGallery()` with the same conditions as
  after a visit (`ordersFromVisitorGallery` on, no detour or arrival, the visitor in the gallery of a later
  artwork). No API change; no SDK/map pin change.

### 1.81.0 (2026-12-02)

- An artwork's AR badge follows `metadata.has_ar_experience` only — the field Nagarro's system sends on
  every artwork (client/DCT decision, 2026-12-02). The editor's `metadata.augmented_reality` and the
  geo-api-derived `metadata.has_ar` are no longer read. The same `flag` parser applies (`true`, `"true"`,
  `"enabled"`, a non-zero number); a missing field means no AR. Up to 1.80.0 the badge showed when
  `augmented_reality` or `has_ar` was set, which let an artwork the editor had disabled still show AR.
- Not changed: the audio badge still reads `metadata.audio` / `metadata.has_audio`, the `onPlayVideo`
  change of 1.80.0, the SDK and map pins (SDK 6.0.0-beta.76 / map 6.0.0-beta.69), and every other default.

### 1.80.0 (2026-12-02)

Breaking: `ProximiExploreView`'s `onPlayVideo` closure now takes two values,
`(_ galleryRemoteID: String?, _ poiID: String)`, instead of one `(String)`. A host app that sets
`onPlayVideo` updates its closure.

- The Explore map "Play video" button passes the gallery's `remote_id` (its GUID) as the first value,
  as stored in the venue data (a GUID, or a temporary value such as `cone1` / `placeholder3`), and `nil`
  when the gallery POI has no `remote_id` or it is empty. Up to 1.79.0 the closure received the POI id
  (`<organisation>:<feature>`); that POI id is now the second value. The first value is never the POI id,
  so it cannot be mistaken for the gallery GUID (Nagarro, 2026-12-02).
- `nil` for the first value means the gallery has no GUID in the data; do not treat it as a GUID.
- Field log: `explore: play video · remote_id <value, or none> · poi <id>`.
- Not changed: the button shows only on a gallery's card, and stays off when `onPlayVideo` is unset
  (this app does not set it), the SDK and map pins (SDK 6.0.0-beta.76 / map 6.0.0-beta.69), and every
  other default.

### 1.79.0 (2026-12-01)

Breaking: `proximiio-sdk-ios-binary` 6.0.0-beta.76 and `proximiio-map-ios-binary` 6.0.0-beta.69. A
host app that depends on the packages moves to these versions. Map 6.0.0-beta.69 changes only its SDK
pin: each map binary pins one SDK version exactly. The move needs no source change (SDK MIGRATION
beta.75 → beta.76).

- New: `GADSettings.revalidatesFeatures` (default `true`), passed to
  `ProximiioConfiguration.revalidatesFeatures` (SDK 6.0.0-beta.76). `true`: when a map opens, the SDK
  sends one conditional request for the whole feature collection instead of one request per page
  (about 16 down to 1). `false`: the SDK sends no such request and trusts the audit feed; the features
  come from the store and the feed. Set `false` only where the feed delivers every feature edit. A
  host app that keeps the default is unchanged except for the request count.
- ⚠️ Changed by the SDK, with the default too: when the stored features become incomplete — a `410`
  from the feed, a reset, a feature without usable geometry, or a recreated store — the SDK starts one
  full feature download by itself in the background, if the app loaded the route network in this run
  and its token is not rejected. Up to now the features stayed partial until the host loaded the route
  network again.
- Not changed: a host app that keeps `revalidatesFeatures` at `true` keeps the per-map-open request;
  the screens and every other default.

### 1.78.0 (2026-11-30)

- Changed by default: on the Explore Museum map the open list or legend panel stays under the floor
  changer, so every level button is usable while the changer is open. Up to 1.77.0 the panel's top
  could sit behind the lowest level buttons and the close chevron when the changer was open, and only
  the floor changer's layer order kept them tappable (Nagarro, 2026-11-30).
- The panel keeps its height (`exploreListPanelHeightFraction` / `exploreLegendPanelHeightFraction`)
  while the floor changer is closed, and shrinks to clear it while it is open, following the changer's
  bottom edge. The fix measures the changer, so it holds on every screen size and level count.
- Not changed: the journey map, and the panel's height while the floor changer is closed.

### 1.77.0 (2026-11-30)

- New: `ProximiExploreView(sdk:settings:onPlayVideo:)`. The `onPlayVideo` closure, when set, adds a
  "Play video" button to a gallery's card on the Explore map. The button passes the gallery's POI id
  (`id`); the host app plays the video (Nagarro, 2026-11-30). `nil` hides the button, so a
  host app that does not set it is unchanged. The button shows only on a gallery's card, not on a
  highlight's or an amenity's.
- New: `GADSettings.exploreListPanelHeightFraction` (default `0.62`) and
  `exploreLegendPanelHeightFraction` (default `0.62`), the fraction of the map height the Explore
  Museum list and legend panels take. The list panel was `0.72` up to 1.76.0.
- Changed by default: the Explore Museum Spaces, Highlights and Amenities panel is shorter, and the
  floor changer stays above the open panel, so the level buttons are always usable (Nagarro,
  2026-11-30: the Spaces panel covered the lowest level button).
- Field log: `explore: play video · poi <id>` when the visitor taps the button.
- Not changed: the journey map.

### 1.76.0 (2026-11-27)

- Explore map (`ProximiExploreView`): the map stays hidden under its spinner until the map library
  has drawn the whole venue at the first frame of the camera, and then fades in at once, in 0.25 s.
  Up to 1.75.0 the spinner went when the venue's features reached the map: the visitor then saw
  the map at the camera of the style on level 0, the galleries about 0.5 s later, first in another
  colour, and the floor plan about 1 s after them (Nagarro's video, 2026-11-27).
- The map shows when the map library reports the idle map after the venue was drawn
  (`venueDrawing == .idle`): no camera move, tile load or fade is left. A map that was idle before
  the camera was set shows 0.5 s after it.
- New: `GADSettings.exploreMapRevealMaximumSeconds` (default 4 s), the longest wait after the
  camera is set; after it the map shows as it is. A map error shows the map at once, and
  `mapLoadingTimeout` shows it whatever the start does. `0`: the map shows from the start, as up to
  1.75.0.
- The level title of the Explore map shows when the first level is known. Before, it read
  "Level 0" until then.
- Field log: `explore map shown: <venue drawn | drawn before the camera was set | after the longest wait | map error | after the loading timeout> · <ms> ms after the view started`.
- Changed by default: the spinner of the Explore map stays longer, until the map is complete. In
  the simulator the map showed 1.7 s after the view started.
- Not changed: the journey map.

### 1.75.0 (2026-11-27)

- New: `GADSettings.followsAgainAfterSeconds` (default `5`). On the journey map, a pan, a zoom or a
  rotation leaves the camera free; the map follows the visitor again, on their floor, when the
  camera has not moved for this many seconds. The time counts from the last movement of the
  camera, so it starts again while the visitor moves the map. `0` turns it off: the camera stays
  free until "Centre on me" or a gallery change (`followsAgainAtGalleryChange`), as up to 1.74.0.
- The map does not follow again by this time while the journey is paused, while it shows a place
  the visitor picked in the search, the amenity list, the stop without a position, the journey
  list or the lift or stairs view, and while it shows another floor than the visitor's. The time
  starts when such a state ends.
- Changed by default: with the default of 5 s a host app's journey map follows again without a
  change in its code. `settings.followsAgainAfterSeconds = 0` keeps the behaviour of 1.74.0.
- Field log: `recentre (camera still for 5.0 s) · …` for each such follow.
- Not changed: the Explore map, which does not follow the visitor.

### 1.74.0 (2026-11-27)

Field log only, for the measurements of the contract KPIs (Metis T-1950). No change of behaviour, no
new API, no new setting, no pin change. A host app raises the version.

Added to the field log:

- `search category <title> (<screen>): <n> places · nearest <title> L<level> · <ms> ms` for each
  amenity category the visitor picks in the search of the journey map (`journey`): the count of the
  category's places, the place the map shows, and the time from the pick to the result.
- `explore list <spaces|highlights|amenities>: <n> items · shown in <ms> ms` for each list the visitor
  opens in `ProximiExploreView`: the time from the tap on the tab to the list on screen.
- `destination <title>: <outcome> in <ms> ms` for each `destination` the host app sets on
  `ProximiMapView`: the time from the change of the binding to the outcome. The outcome is `routed`,
  `journey stop made the next stop`, `no route` or `no position`. The package has no text search in
  `ProximiMapView` and `ProximiExploreView`: a host app measures its own search up to this change.
- `drawn position <journey|explore>: <lat>,<lng> L<level> · at <epoch ms> · fix <lat>,<lng> ts <epoch ms> · relay <lat>,<lng> ts <epoch ms>`,
  at most one line a second for each open map, and only while a value of the line changes. The first
  coordinate is the centre of the position dot in the last frame the map drew, `at` the time of the
  line. `fix` is the position of the SDK the dot moves toward, with its floor (`L`) and its time.
  `relay` is the last position of the relay-api the binding gave, with the time of the positioning
  engine (the relay-api `ts`); it links the line to the relay's history. Coordinates have 7 decimals.
  `relay -` means the log follows no binding: a host app on `ProximiMapView` gets the relay part
  after `FieldLog.startUploading(binding:)`.
- `network: <wifi|cellular|wired|other|none> · expensive <bool> · constrained <bool>` at
  `FieldLog.logLaunch()`, when the log of a binding starts and at every change of the phone's network (`NWPathMonitor`). The
  `relay position:` line ends with `net <type>`.
- `geofences inside: <n> · <name> (<id>), <name> (<id>), …` when the journey map opens and after
  each geofence event that changed the set; `geofences inside: 0` for none. The set is
  `Proximiio.enteredGeofenceIds`, ordered by name. A geofence whose exit waits for
  `geofenceExitDelay` is still in it. `?` is the name of an id that is not in the venue data.
- `relay positions: <n> in <s> s`, about once a minute: the positions the binding gave in that time.
  The line is written with the first position after the minute, so a gap shows as a longer time.
- `search text <n> chars (<screen>): <n> of <n> places · <ms> ms` for the text search of the screens of
  `.proximiMap(_:)`. The line holds the length of the query, not its text.

### 1.73.0 (2026-11-24)

- New: the package bundles Guggenheim Arabic (BETA v2; Light, Regular, Medium, SemiBold, Bold) and
  registers it with Guggenheim Sans Display. While the package's language is Arabic, every text of
  the package's screens and the gallery names on the map use it, in the weight of the design. Up to
  1.72.0 iOS drew Arabic text in the system Arabic font, because Guggenheim Sans Display has no
  Arabic glyphs (tester report "Arabic - Explore Museum > Museum Map", 2026-11-24).
- Latin text and digits in an Arabic screen come from Guggenheim Arabic too. Its Latin glyphs have
  the advance widths of Guggenheim Sans Display.
- Guggenheim Arabic has a line gap of 27 % of the point size. A text of more than one line is
  taller in Arabic than up to 1.72.0.
- Not changed: the labels the map style draws (they use the style's fonts from the glyph server),
  the stop numbers on the map, and the Live Activity widget.
- No change for a host app. The host app lists no fonts.

### 1.72.0 (2026-11-23)

- New: `GADSettings.language`, a static value: `"ar"`, `"en"` or `nil`. It sets the language of
  every package view of the process: the package's texts, the texts of the venue data, the layout
  direction and the map labels of `ProximiMapView`, `ProximiExploreView` and the screens of
  `.proximiMap(_:)`. It goes before the `\.locale` of a view and before `AppleLanguages`, and
  applies at once, also to open maps. `nil`, the default, is the behaviour up to 1.71.2
  (Nagarro's Explore map showed English in an Arabic app, 2026-11-23: a package view that does
  not get the `\.locale` keeps the language of `AppleLanguages`).
- New: `FieldLog.bind(tagID:with:)` binds through the host app's `BlueiotWristbandBinding`, as
  `binding.bind(tagID:)` does, and writes the attempt to the field log. A host app that binds
  itself calls it in place of `binding.bind(tagID:)`:

  ```swift
  let session = try await FieldLog.bind(tagID: label, with: binding)
  ```

  Lines: `wristband bind: tag <label> · started` before the request, then
  `wristband bind: tag <label> · binding <id>` or `wristband bind: tag <label> · failed: <error>`.
  Up to 1.71.2 a host app that called `binding.bind(tagID:)` itself left no line for a bind,
  and a failed, cancelled or hanging attempt was not in the log (Nagarro, 2026-11-22 and 23:
  "Tag not connecting", `CancellationError`).
- The bind of `ProximiMap` (the GAD app) writes the `started` line too.

### 1.71.2 (2026-11-23)

- Journey list: a swipe asks to skip the artwork of the row under the finger. On a phone the row
  of the last artwork asked to skip an artwork that was skipped before; the prompt named that
  artwork, "Skip it" did nothing and the row did not slide (Nagarro's video and field log,
  2026-11-23 08:22 UTC). From iOS 18 each row had its own pan recognizer. The swipe ran the
  action of a removed row; why it did is not known, and the fault was not reproduced in the
  simulator (iOS 26.3 and 27). The list now has one pan recognizer and finds the row by the
  place of the touch, so no row holds a recognizer or a stop.
- Journey list: the skip reads the stop again from the journey. A stop that is skipped or visited
  opens no prompt and sends no `skipRequested`; the field log has
  `list skip: <stop id> is not a stop to skip`.
- Journey list: a swipe can start on any part of a row, also where the row has no text or icon
  (Nagarro's screenshot, 2026-11-23).
- Field log: `list swipe: not begun · no row to skip at <x>, <y> pt` for a horizontal drag that
  starts on a header, on a visited row or between rows.

### 1.71.1 (2026-11-22)

- "Leave this artwork out?": the space between "Skip it" and "Keep it" is as before 1.71.0. The
  14 pt added in 1.71.0 are taken back (PM, 2026-11-22: no change of the design).

### 1.71.0 (2026-11-22)

- `ProximiMapEvent.galleryNearby` for a gallery that is not the gallery of the current artwork
  (the visitor walked into another gallery that holds an artwork still to visit) is sent after the
  visitor has been inside for `GADSettings.otherGalleryNearbySeconds`. The default `nil` takes
  `galleryEntryOrderSeconds` (3 s), so the event comes on the position that orders the journey
  again and sends `nextStop`. Before, the event came on the first position inside the outline: a
  visitor at a gallery's edge got the event and no new route (sandbox test, 2026-11-22: 52 s
  between the two). `otherGalleryNearbySeconds = 0` keeps the behaviour of 1.70.0. The gallery of
  the current artwork is reported as before, without a delay.
- The journey list: with `GADSettings.skipsAtSwipe`, a swipe towards either edge asks for the
  skip (`GADSettings.skipsAtSwipeBothWays`, default `true`). Before, only a swipe towards the
  leading edge did; a swipe the other way did nothing. `false` keeps the one direction.
- "Leave this artwork out?": 14 pt more space between "Skip it" and "Keep it".
- The name of an amenity is also read from `metadata.title_i18n` (an object of language code to
  text, for example `{"ar": "…"}`), for the languages the amenity's `title_i18n` does not have.
  This applies to the amenity kinds of 1.70.0 and to the other search shortcuts.
- `GADConfiguration.validate()` throws a `GADConfigurationError` for a backend value the SDK
  cannot start with: an API or relay-api base URL without a host (`api.example.com` without
  `https://`), a base URL that is not https (http is accepted for localhost), an empty token, a
  token with a space or a line break. The error's `localizedDescription` names the value, in
  English, for the developer; it holds no token.
- `ProximiMap.start()` runs the check first and throws `ProximiMapError.startFailed` with that
  text. Before, such a configuration reached the SDK: `Proximiio(configuration:)` of SDK
  6.0.0-beta.75 stops the process on a base URL that is not https (Nagarro, 2026-11-22).
- A host app that creates the SDK or the wristband binding itself checks its values with
  `GADConfiguration.validate(_: ProximiioConfiguration)` before `Proximiio(configuration:)`, and
  with `GADConfiguration.validate(_: BlueiotBindingConfiguration)` before
  `BlueiotWristbandBinding(configuration:)`:

  ```swift
  do {
      try GADConfiguration.validate(configuration)
      let proximiio = try Proximiio(configuration: configuration)
  } catch {
      // error.localizedDescription: The API base URL "api.example.com" has no host. …
  }
  ```

### 1.70.0 (2026-11-22)

- The amenity kinds the package knows (toilet, café, restaurant, help desk, prayer room, stairs,
  lift, museum shop, theatre) are named with the title of their amenity in the venue data, in the
  app language, in the search shortcuts and the amenity chips over the maps. The names are edited
  in the Proximi portal. Before, a kind always showed the package's own text, so
  an amenity renamed "Accessible Toilet" still showed "Toilet".
- The title of a language is the amenity's `title_i18n[language]` (the exact code, then the base
  language). The untagged `title` counts only for `GADSettings.venueDataLanguage` (default
  `"en"`): an Arabic app shows the package's Arabic text until the amenity has `title_i18n.ar`.
- The package's text stays when the data has no title in the app language, and when two
  amenities of one kind have a place (a women's and a men's restroom), as for the icons of
  1.68.0.
- `GADSettings.usesVenueAmenityTitles` (default `true`). `false` shows the package's texts, as up
  to 1.69.0.
- An amenity of no known kind is unchanged: it shows `ProximiioAmenity.title(language:)`, which
  falls back to the untagged `title`.

### 1.69.0 (2026-11-22)

Breaking: `proximiio-sdk-ios-binary` 6.0.0-beta.75 and `proximiio-map-ios-binary` 6.0.0-beta.68. A
host app that depends on the packages moves to these versions. Map 6.0.0-beta.68 changes only its
SDK pin: each map binary pins one SDK version exactly. A `switch` over `BlueiotBindingError` or
`BlueiotBindingTransport` without a `default` needs the new cases (`edgeChallenge`; `webSocket`,
`automatic`).

- SDK 6.0.0-beta.75:
  - `BlueiotBindingConfiguration.transport` has `.webSocket` and `.automatic` (WebSocket first;
    Server-Sent Events only when a WebSocket cannot be opened). The SDK's default stays
    `.serverSentEvents`.
  - A stream with no frame for 30 s is closed and opened again at once
    (`BlueiotBindingConfiguration.streamSilenceTimeout`; 45 s before). The first reconnect after a
    dropped stream is immediate.
  - A Cloudflare challenge on a relay call (`BlueiotBindingError.edgeChallenge`) is temporary and
    is tried again; it does not end the binding.
  - Released without the SDK's full test suite, at the operator's request; the WebSocket path had
    not run on a device at the release.
- `GADSettings.wristbandTransport` (default `.automatic`) sets the transport of the binding the
  package creates through `ProximiMap`. On the DCT production installation the client's Azure
  Application Gateway buffers Server-Sent Events: the positions came in bursts and the position
  dot went grey. WebSocket passes that path.
- **A host app that creates its own `BlueiotWristbandBinding` sets the transport itself:**
  `BlueiotBindingConfiguration(relayURL:appToken:transport: .automatic, runsInBackground:)`.
  Without it the binding stays on Server-Sent Events.
- The field log line `relay stream: open · binding <id> · ws` names the transport in use (`sse`,
  `ws` or `poll`).
- A bind that a proxy challenge held back shows "The museum's server is busy. Try again in a
  moment."

### 1.68.0 (2026-11-22)

No change is needed in the code of a host app.

- The icons of the amenity kinds come from the venue data, so they are edited in the Proximi
  portal (PM, 2026-11-22). The kinds are toilet, café, restaurant, help desk, prayer room, stairs,
  lift, museum shop and theatre. Up to 1.67.0 the package drew its bundled glyph for them and did
  not use the amenity's icon.
  - On the maps a POI of a kind has the design's marker, a white circle, around the icon of its own
    amenity. The marker has the size of the data icon, as before; the icon fills 16/30 of it.
  - In the search chips, the lists, the map legend, the stop card and the red marker of a picked
    amenity, a kind has the icon of its amenity, tinted. The package takes the one amenity of the
    kind that a POI or a level changer uses.
  - The bundled glyph is drawn when the amenity has no icon. In the chips, lists and legend it is
    also drawn when two amenities of one kind have a POI, as the women's and the men's restroom:
    the bundled "Toilet" glyph stays until the data has one amenity for it.
  - The data icon is a dark glyph on a transparent square, without a circle of its own (120 × 120
    px in the GAD data, the glyph about 100 px). An icon with its own circle or background is drawn
    as it is inside the marker and looks wrong.
- `GADSettings.usesVenueAmenityIcons` (default `true`). `false` draws the bundled glyphs, as up to
  1.67.0.
- The amenity chips of the place search sheet show the same icon as the chips on the map. Before,
  they showed a system symbol.

### 1.67.0 (2026-11-22)

No change is needed in the code of a host app.

- The icons of the lift, the stairs and the prayer room are the PM's set of 2026-11-22. They are
  bundled in the package, as glyphs of 16 pt and map markers of 30 pt, with the sizes of the first
  set. An amenity of one of the kinds below is drawn with the bundled icon on the maps, in the
  search and in the map legend; its icon in the venue data is not used.
- The women's and the men's restroom are one kind, "Toilet", with one icon. An amenity is of this
  kind when its title has "restroom", "toilet", "women", "men's", "ladies" or "gents". The search
  has one "Toilet" shortcut; it leads to the nearest place of the kind. Before, the search had
  "Women's restroom" and "Men's restroom".
- New kinds: "Restaurant" (title has "restaurant") and "Theatre" ("theatre" or "theater"), each with
  the PM's icon. They are search shortcuts only when the data sets `in_search` on their amenity.
- The icons of the café, the help desk and the museum shop, and the gallery icons from the venue
  data, did not change.

### 1.66.4 (2026-11-21)

No change is needed in the code of a host app.

- A `ProximiMapView` or `ProximiExploreView` that started while the phone was locked starts its map
  again when the phone is unlocked (`UIApplication.protectedDataDidBecomeAvailableNotification`).
  `ProximiMapView` starts with the journey as it is then and calls `onNavigator` again with a new
  navigator, as at every new start of the screen. The field log has `hosted map: started while the
  phone is locked` and `hosted map: start again · the phone was locked when the map started`
  (`explore map: …` for `ProximiExploreView`). `GADSettings.restartsMapAfterUnlock = false` keeps
  the map.
- Source: field log of a host app of 2026-11-21 (iPhone 16, map 6.0.0-beta.66, report "map became
  blank"). The host app created its journey map twice within 2 s, at 16:03:55 and 16:13:49 UTC. Both
  maps took the organisation's style in the same 10 ms, 75 s and 269 s later; the map library does
  that for a style it could not store on a locked phone. The map that stayed never drew the venue.
  A new start of the app drew it in 0.42 s.
- Not reproduced. Two maps created 1.4 s apart on an unlocked simulator both draw the venue
  (1.2 s and 2.3 s). The start on a locked phone is inferred from the log, and the simulator has no
  data protection. Checked with unit tests and builds.

### 1.66.3 (2026-11-21)

No change is needed in the code of a host app.

- Field log upload: an HTTP 401 or 403 that comes from a proxy in front of the relay no longer
  switches the uploads off. The answer counts as the proxy's when it carries the header
  `cf-mitigated` or an HTML body; the chunk is sent again at the next upload and the log has
  `log upload: <n> answered 403 · proxy challenge, not the relay`. A 401 or 403 of the relay
  itself still switches the uploads off until the next start. Seen on the production hosts on
  2026-11-21: Cloudflare answered part of the requests with a managed challenge.

### 1.66.2 (2026-11-21)

No change is needed in the code of a host app.

- Journey list: the section headers are as in 1.66.0 again. A header precedes each run of
  neighbouring rows of one gallery, and a gallery visited twice has two headers (PM, 2026-11-21:
  this is the agreed behaviour). The change of 1.66.1 is taken back.

### 1.66.1 (2026-11-21)

No change is needed in the code of a host app.

- Journey list: a gallery seen in part is one section. A visited artwork goes to the top of the
  section of its gallery that has an artwork still to visit. Visited artworks of a gallery without
  an artwork to visit are one section, before the sections with artworks to visit. The artworks
  still to visit keep their order: a gallery the route enters twice still gets two headers. Before,
  the header followed every change of gallery between neighbouring rows. When the visited stops
  moved before the others, a gallery seen in part had two headers (Nagarro, video of 2026-11-20
  15:32 UTC, build 253: "101 Pop Culture" above its three visited artworks and again above the two
  others, with "104 Abstractions" between them).

### 1.66.0 (2026-11-21)

Breaking: `proximiio-map-ios-binary` 6.0.0-beta.67. A host app that depends on the package moves to
this version. No change is needed in the code of a host app. The SDK stays 6.0.0-beta.74.

- Map 6.0.0-beta.67: a map canvas keeps its map view for one turn of the main queue when it is
  released. Before, a canvas released inside a MapLibre callback freed the map under MapLibre's own
  call: `SIGSEGV` at address 0 in `mln::style::Style::Impl::onSourceChanged`, with only MapLibre
  frames on the main thread (Nagarro crash report, 2026-11-21, two journey maps closed 230 ms
  apart). The crash was not reproduced; the fix follows from the report and the map's code.
- Show one `ProximiMapView` for a journey at a time. Two alive at once load the map twice and
  write every field log line twice.

### 1.65.3 (2026-11-21)

No change is needed in the code of a host app.

- Fixed: `FieldLog.log` ended the app with `NSFileHandleOperationException`,
  `-[_NSStdIOFileHandle writeData:]: Input/output error`, when the write to standard error
  failed (Nagarro crash report, 2026-11-20, a build started from Xcode). The line is now written
  with POSIX `write`, and a failure is ignored. The line still goes to `Documents/gad-debug.log`.
- A failed write to `Documents/gad-debug.log`, for example on a full disk, no longer raises an
  exception: the line is dropped.

### 1.65.2 (2026-11-20)

No change is needed in the code of a host app.

- `ProximiMapEvent.trackingChanged` reports `stoppedResponding` when the wristband binding has
  ended (superseded by another phone or app, unbound, or past its end time), at once and inside a
  privacy zone too. Before, a binding that ended inside a privacy zone kept `privacyZone` at every
  map start: no position arrives after the end, so the exit from the zone was never reported
  (field log, 2026-11-20). The connection is read at the map's start and every 5 s.

### 1.65.1 (2026-11-20)

No change is needed in the code of a host app.

- The stop card's caption "GALLERY · <name>" follows the gallery the map has the visitor in, found
  by the gallery's geofence. The card tested the drawn polygon itself, so near the polygon's edge
  the caption changed between "GALLERY · <name>" and "NEXT STOP" while the visitor stood in the
  gallery (PM, Monday 2026-11-20).
- `GADSettings.connectsRouteToPosition` is `false`, was `true` in 1.65.0 (PM, 2026-11-20: the
  item is parked). The setting and `routeConnectorMaximumMeters` stay.

### 1.65.0 (2026-11-20)

No change is needed in the code of a host app.

- `GADSettings.connectsRouteToPosition` (`true`). The journey map draws a line from the visitor to
  the nearest point of the route ahead, in the colour of the route's start. The line follows every
  position; the route is not computed again (PM, Monday "Route drawing feels off", 2026-11-20: the
  route did not start at the blue dot). On the visitor's floor only, not within 2 m of the route's
  end, not after the arrival. `false`: no line, as before.
- `GADSettings.routeConnectorMaximumMeters` (6 m). The longest line `connectsRouteToPosition`
  draws. Further from the route there is no line: a long one crosses walls.
- `GADSettings.mapTopFadeHeight` is 110 pt and `mapBottomFadeHeight` is 170 pt again (PM,
  2026-11-20). 1.64.0 had 40 pt and 60 pt.

### 1.64.0 (2026-11-20)

No change is needed in the code of a host app. Five defaults change; each keeps its setting.

- `GADSettings.skipsAtSwipe` is `true`, was `false` (PM and Nagarro, Monday "skip in three steps",
  2026-11-20). A swipe on an artwork of the journey list asks for the skip at once: `skipRequested`,
  and the dialog with `.skipPrompt`. The skip button shows during the swipe only. `false` brings
  the tap on the button back.
- `GADSettings.galleryFollowZoom` is 20, was 21.5 (PM, Monday "Zoom level", 2026-11-20).
- `GADSettings.shapesGalleryLabelsByType` is `false`, was `true` (PM, Monday "Disable pill shapes",
  2026-11-20). Every gallery label on the journey map is a pill again.
- `GADSettings.mapTopFadeHeight` is 40 pt, was 110, and `mapBottomFadeHeight` is 60 pt, was 170
  (PM, Monday "AR View text visible on map view", 2026-11-20). The map is transparent only near
  its top and bottom edge.

### 1.63.1 (2026-11-20)

No change is needed in the code of a host app. No behaviour change.

- Field log: `list touch: down · <x>, <y> pt` for every touch that reaches a row of the journey
  list (iOS 18 and later), and `list touch: up · moved <dx>, <dy> pt · no swipe` when the touch
  ends before the row's swipe was asked to begin. A swipe that moves no row and leaves no
  `list touch` line did not reach the row: a view of the host app took it. In a recording of
  2026-11-20 (Nagarro build 253, 1.59.2) two refused swipes left no `list swipe` line.

### 1.63.0 (2026-11-20)

No change is needed in the code of a host app.

- `GADSettings.followsAgainAtGalleryChange` (`true`). The journey map follows the visitor again,
  on their floor, each time they enter or leave a gallery, when a gesture left the camera free
  (PM, Monday "map doesn't follow user", 2026-11-20: testers touched the map by accident and it
  stood still from then on). The next gesture frees the camera again. Not while the journey is
  paused, on a floor without positioning or during the start zoom. `false` keeps the camera free
  until "Centre on me".
- Field log: `recentre (gallery entered)` and `recentre (gallery left)`.

### 1.62.0 (2026-11-20)

No change is needed in the code of a host app.

- The highlight red is `#BF3447` (was `#ED3731`; RPR colour scheme, PM 2026-11-20): the marker of
  the active stop and of the destination, the outline of a visited stop's marker, the end of the
  route gradient, the destination gallery label, the outline of a visited gallery's label, the filled badges of the journey list and the
  red text of the journey screens. Not changed: the blue of the position and of the route start
  (`#3F69FF`), the red of an input error, the colours of the galleries per level.

### 1.61.1 (2026-11-20)

No change is needed in the code of a host app. The order of a personalised journey changes in one
more case; `stopOrderChanged` and `nextStop` report it.

- `GADSettings.ordersInOpenArea` (`true`), `openAreaOrderMinimumMeters` (15 m), `openAreaOrderSeconds`
  (20 s). Personalised journeys, the visitor in no gallery of the journey: when the order of the
  stops ahead from the visitor starts with another artwork and saves 15 m of walking by the route,
  the journey is ordered again and leads to the nearer gallery (PM, 2026-11-20). Before, a visitor
  in front of another gallery was led on to the gallery of the current artwork until they entered
  a gallery. Checked at most every 20 s. Not while paused, during a detour, on a floor without
  positioning or at a reached artwork. `ordersInOpenArea = false` keeps the order as before.
- Field log: `open area: <artwork> goes before <artwork> · <m> shorter · journey ordered again`.

### 1.61.0 (2026-11-20)

Breaking: `proximiio-sdk-ios-binary` 6.0.0-beta.74 and `proximiio-map-ios-binary` 6.0.0-beta.66. A host
app that depends on these packages moves to the same versions. Neither has an API change.

- SDK 6.0.0-beta.74:
  - A wristband session whose end time has passed ends at once, without the relay.
    `BlueiotWristbandBinding` reports `.ended(.expired)` as soon as it is created with such a stored
    session (also before `restore()`), when the app returns to the foreground after the end time,
    and at the end time while the app runs. The stored session is removed from the Keychain. The
    host app shows the scan of a new wristband at once.
  - A relay position without an accuracy from the relay carries 1 m (was 3 m). The accuracy circle
    is smaller, and `GADSettings.uncertainAccuracyMeters` triggers less often.
  - Level changers that share `properties.group` and `type` route as one changer.
  - The binary's files carry the release date: Xcode no longer keeps the module of the previous
    version after an update.
- Map 6.0.0-beta.66: a map style the locked phone refused to store ("You don't have permission to
  save the file mapstyle-….json in the folder Caches") is no longer kept in
  `ProximiioMapSession.lastError`, and no fallback basemap is put up for it. The session stores the
  style once the phone is unlocked. The refusal on an unlocked phone is still reported.
- Map 6.0.0-beta.65: `JourneyRules.keepsReachedStopsOpen` (`false`). The package does not set it.

Host code that matches `artworkReached` or `artworkVisitedOutOfOrder` gets a deprecation warning,
and a build error when warnings are treated as errors. Match `artworkVisited` in their place.

- Event order: `artworkVisited` reaches the host app before the `nextStop` or `journeyFinished` of
  the same step. Before, the navigator's event came first: the navigator reports the new leg before
  it routes, and the package reported the visit after the navigator returned.
- One `nextStop` follows a visit, for the stop the visitor walks to after the package has ordered
  the stops ahead. Before, two `nextStop` came within 20 ms, the first for the next stop of the old
  order.
- No `nextStop` follows a visit that leaves the stop walked to unchanged (an artwork visited out of
  order). Before, a `nextStop` for the same stop came.
- The cause `.journeyMovedOn` keeps its order: the `nextStop` that moved the journey on comes first.
- `ProximiMapEvent.artworkReached` and `ProximiMapEvent.artworkVisitedOutOfOrder` carry
  `@available(*, deprecated)`. The package still sends both after `artworkVisited`.
- Field log: `journey event handed on after the visit: <event>` for each held event.
- `GADSettings.shapesGalleryLabelsByType` (`true`). On the journey map a gallery's name label has
  the shape of the gallery's type, as on the museum's floor plan: a pill for a single-artist
  gallery, a rectangle with square corners for a thematic one (operator, 2026-11-20). The type is
  the title of the amenity of the gallery's POI ("single", "thematic"). A gallery of no known type
  keeps the pill, and the field log names it: `gallery labels: no type, drawn as a pill · <names>`.
  Colours, sizes and states do not change. `false` draws every label as a pill.

### 1.60.0 (2026-11-20)

No change is needed in the code of a host app.

- Journey list: with `GADSettings.showsStopIcons` (`true`) and without numbers, the badge of each
  artwork's row holds the pin of the map's stop markers: white on the red badge of the current
  artwork and of a swiped row, dark on the others (PM, Monday "Icons for personalized routes":
  "also on list view"). `showsStopIcons = false` removes the pin from the map and from the list.
- The Arabic of "Resume your journey to skip the artwork" is the PM's text (Monday, 2026-11-20).

### 1.59.2 (2026-11-20)

No change is needed in the code of a host app. No behaviour changes.

- Field log: `list swipe: not begun · velocity <x>, <y> pt/s` is written for every drag on a row of
  the journey list that the row does not take, a vertical scroll of the list included. Before, the
  line was written only above 50 pt/s of horizontal speed, so a slow swipe the row refused left no
  line (PM, Monday "Swipe bug on iOS 27"). A swipe that moves no row and leaves no line did not
  reach the row.

### 1.59.1 (2026-11-20)

No change is needed in the code of a host app.

- Journey list while the journey is paused (`GADSettings.skipsWhilePaused` `false`): a swipe on an
  artwork shows a bottom sheet "Resume your journey to skip the artwork" with "Dismiss" as its only
  button (PM, Monday "Swipe to skip disabled when navigation is paused"). The swipe skips nothing
  and reports no event, with and without `.skipPrompt`. In 1.59.0 the row took no swipe.
- The text in place of the swipe hint is the same sentence. Its Arabic is not reviewed.
- Field log: `skip refused: the journey is paused · <stop id>`.

### 1.59.0 (2026-11-20)

No change is needed in the code of a host app. The defaults below change what the visitor sees.

- `GADSettings.galleryFollowZoom` is 21.5, was 22 (PM, Monday "Zoom level", 2026-11-20). A host
  app that sets the value keeps it.
- `GADSettings.showsStopIcons` (`true`). The marker of a journey artwork on the map has a pin while
  `showsStopNumbers` is `false`: white in the red marker of the current artwork, dark in the white
  markers of the visited and the open ones (RPR design; PM, Monday "Icons for personalized
  routes"). The detour's marker and a skipped artwork have none. `false` shows the circles alone.
- The gallery the visitor is in is found by the gallery geofence, on every position. Before, by
  the gallery polygon the map fills, so a visitor at the edge of the polygon and still inside the
  geofence got the gallery coloured as left (PM, Monday "Gallery blue colour"). A gallery without
  a geofence keeps its polygon. The gallery fills, the artwork markers of the visitor's gallery and
  the follow zoom use this gallery. Where two gallery geofences overlap, the polygon that holds the
  position decides.
- New fill colours of the destination gallery and of a visited gallery, by level, on the journey
  map and on the Explore Museum map (RPR colour scheme; PM, Monday "New colour scheme"): level 0
  `#2DE09C` and `#96F0CE`, level 1 `#36A8FE` and `#9BD4FF`, level 2 `#BC5AFF` and `#DEADFF`,
  level 3 `#FED41D` and `#FFEA8E`, level 4 `#FF7342` and `#FFB9A1`. The floor tint of the scheme
  is in the map style, not in the package.
- `GADSettings.skipsWhilePaused` (`false`). While the journey is paused (`isPaused`, "Add a stop")
  the journey list takes no swipe on an artwork and shows "Resume your journey to skip an artwork"
  in place of the swipe hint (PM, Monday "Swipe to skip disabled when navigation is paused"). The
  text is ours until the PM sends the wording; its Arabic is not reviewed. `true` keeps the swipe.

### 1.58.0 (2026-11-19)

- The follow zoom changes with the gallery outline that holds the visitor's position, on the same
  fix as the gallery fills. Before, it changed on the gallery geofence events, which arrive up to
  `geofenceExitDelay` (5 s) after the position leaves the gallery (PM, on site, 2026-11-19). The
  values stay `galleryFollowZoom` inside a gallery and `followZoom` outside.
- The Explore Museum map opens on the spaces near the building. A space whose centre is more than
  `GADSettings.exploreFramingMaximumMeters` (150 m) from the median centre of all spaces is left
  out of the first frame, so the museum fills the screen and sits in its centre. `nil` frames every
  space, as before. The field log line `explore frame:` names the spaces left out.

### 1.57.0 (2026-11-19)

No change is needed in the code of a host app. `ProximiMapView` with `.progress` may write another
order of the stops to the `journey` binding at its start.

- `GADSettings.ordersDoneStopsFirst` (`true`). `ProximiMapView` with `.progress`, personalised
  journeys: the view takes the states of the journey the host app passes and puts the visited and
  skipped stops before the pending ones, each group in the host app's order. It writes that order
  back and reports `stopOrderChanged`. Before, a host app that stored the states and passed its
  first order after a restart got a visited artwork behind open ones in the journey list. `false`
  keeps the host app's order. Field log line
  `hosted map: visited and skipped stops moved before the pending ones`.
- Fixed: a journey opened while the visitor is in a gallery kept the zoom of outside
  (`followZoom`) until the visitor entered a gallery again. The view now reads the gallery the
  visitor is in at its start and follows at `galleryFollowZoom`. Field log line
  `journey opened in a gallery: <name>`.

### 1.56.0 (2026-11-19)

No change is needed in the code of a host app. The defaults of three settings change; a host app
that sets them keeps its values.

- The follow zooms in when the visitor enters a gallery and out when the visitor leaves it:
  `GADSettings.galleryFollowZoom` is 22, was `nil`, and `followZoom` is 19, was 19.5.
  `galleryFollowZoom` now holds for curated tours too. `galleryFollowZoom = nil` and
  `followZoom = 19.5` keep the behaviour of 1.55.1.
- `GADSettings.maximumZoom` is 22, was 21.

### 1.55.1 (2026-11-18)

No change is needed in the code of a host app.

- `GADSettings.artworkArrivalMarginMeters` is 0 by default: an arrival needs a fix inside the
  geofence of the artwork, as in 1.54.0. The venue data gets larger artwork geofences instead. A
  host app that wants the arrival near the geofence sets a distance.

### 1.55.0 (2026-11-18)

No change is needed in the code of a host app.

- `GADSettings.artworkArrivalMarginMeters` (2.5 m) and `artworkArrivalMarginSeconds` (3 s). The
  visitor has arrived at the current artwork after 3 s within 2.5 m of its geofence. Before, only a
  fix inside the geofence was the arrival: a visitor 2 m to 3.6 m from an artwork whose geofence
  reaches 1.5 m got no arrival for a minute. 0 m keeps the behaviour of 1.54.0.
- Field log: `artwork arrival near its geofence: <title> · <m> m outside for <s> s`, and the swipe
  of a row of the journey list: `list swipe: began`, `ended · <pt> pt · skip asked|shown|hidden`,
  `cancelled`, `not begun · velocity <x>, <y> pt/s`.

### 1.54.0 (2026-11-18)

No change is needed in the code of a host app.

- `GADSettings.ordersNearestArtworkInGalleryFirst` (`true`). In the gallery of the current artwork,
  the nearest open artwork of that gallery becomes the current stop when it is
  `orderSwitchMinimumMeters` (3 m) nearer to the visitor. Before, the stop changed only for a
  visitor off the leg: a leg to an artwork 16.5 m away passed an open artwork 3.7 m away. `false`
  keeps the behaviour of 1.53.0.
- Field log: `gallery route: <id> is <m> m nearer than <title> in <gallery> · it is the current stop`.

### 1.53.0 (2026-11-18)

No change is needed in the code of a host app.

- `GADSettings.orderSwitchMinimumMeters` (3 m). While the visitor walks, another artwork becomes the
  current stop only when it is this many metres nearer than the current stop. In 1.52.0 every other
  order of the map changed the stop, also between two artworks at the same distance. 0 keeps the
  behaviour of 1.52.0.
- Field log: `hosted map: start` and `journey applied in place` end with
  `from the host app: <n> visited, <n> skipped`, the states of the journey the host app passed. New
  line `hosted map: journey written to the host app · <n> visited, <n> skipped of <n>` at every
  write to the `journey` binding. The lines `gallery route:` and `off route:` of a new order say how
  many metres nearer the new stop is.
- Debug builds: the launch arguments `-logPlayback <path>`, `-logDay`, `-logFrom`, `-logTo` play the
  positions of a field log as the position provider.

### 1.52.0 (2026-11-18)

No change is needed in the code of a host app. A personalised journey leads to the artworks of the
gallery the visitor is in before an artwork of another gallery.

Added:

- `GADSettings.ordersVisitorGalleryFirst` (`true`). Personalised journeys: every order from the
  visitor puts the artworks of the gallery the visitor is in first, also when an artwork of another
  gallery is nearer by the route. This holds at a gallery entry, after a resume, off the route,
  after a visited artwork and at the route refresh in a gallery. In 1.51.0 the order changed only
  when it saved walking time: a visitor who entered a gallery kept the leg to a nearer artwork of
  another gallery (PM's field test and Nagarro's bug list, 2026-11-18). `false` gives the order of
  1.51.0.
- `GADSettings.galleryEntryOrderSeconds` (3 s). The visitor counts as in a gallery once the position
  has been in it this long. A position that crosses a border for a shorter time changes no order.
- `GADSettings.visitsArtworkAtAnotherArtwork` (`true`). `false`: an artwork the visitor has arrived
  at is not marked visited at the entry of another artwork of the journey; only
  `artworkVisitedMeters` and `artworkVisitedSeconds` mark it visited. For venues whose artwork
  geofences overlap.

Changed:

- `ordersAtGalleryEntry` checks the order after `galleryEntryOrderSeconds` in the gallery, not at
  the first fix in it. An entry while the journey is paused, during a detour or at a reached artwork
  is checked when that state ends; 1.51.0 dropped it.
- Field log: `gallery entered: …` also says when the order stays and why. `host event: nextStop
  <title>` is written when `ProximiMapView` reports `nextStop`.
- Field log: a `device <model> · <system version>` line follows every `launch` line, and
  `journey gallery: <name>` is written when the gallery of an open artwork the visitor is in
  changes.

### 1.51.0 (2026-11-18)

No change is needed in the code of a host app. The route of a personalised journey changes more
often inside a gallery.

Added:

- `GADSettings.refreshesRouteInGallery` (`true`), `galleryRouteRefreshMeters` (3 m) and
  `galleryRouteRefreshSeconds` (3 s). Personalised journeys, while the visitor is in the gallery of
  the current artwork and more than 3 m off the leg to it: the stops ahead are ordered again from
  the visitor, so the nearest open artwork becomes the current stop, and the leg is drawn again
  from the visitor (PM's field test, 2026-11-17: the route stayed where it was drawn at the last
  stop change). No warning shows. At most every 3 s. Before, the leg stayed up to
  `offRouteMeters` (12 m), and with `.offRoutePrompt` also after the warning.
- `GADSettings.ordersAtGalleryEntry` (`true`). Personalised journeys with `.progress`: when the
  visitor enters a gallery that holds an artwork still to visit, and the current artwork is in
  another gallery, the stops ahead are ordered again from the visitor, so the leg leads to the
  nearest open artwork. Once per entry; no warning shows. Before, the order changed there only
  `offRouteMeters` (12 m) off the leg, at an artwork geofence, or after an artwork was visited.
  Field log line `gallery entered: <gallery> · <id> is nearer than <stop> · journey ordered again`.
- `GADSettings.skipsAtSwipe` (`false`). Journey list: `true` makes the swipe on an artwork ask for
  the skip at once, without the tap on the skip button (Nagarro, 2026-11-18).
- `GADSettings.galleryLeftMeters` (5 m). Gallery first: an artwork that was the current stop while
  the visitor was in its gallery led to the artwork for the rest of the visit. It now leads to its
  gallery again when the visitor is more than 5 m outside the gallery's outline or on another
  floor. When it is the current stop, the leg is drawn again from the visitor, and the card names
  the gallery. Field log line `gallery first: left <gallery> · leg to the gallery of <stop>`.
- With `.progress`, a new order reports `stopOrderChanged` and `nextStop`, as every new order does.
  Without `.progress` the order is kept and only the leg is drawn again.
- Field log lines `gallery route: <id> is nearer than <stop> · journey ordered again` and
  `gallery route: <n> m off the leg in <gallery> · leg drawn again from the visitor`.

Not changed: curated tours, the route outside the gallery of the current artwork, a detour, a
paused journey and a reached artwork. `refreshesRouteInGallery = false` and
`ordersAtGalleryEntry = false` turn the first two rules off.

### 1.50.5 (2026-11-17)

No change for the code of a host app.

Changed:

- The marker of a visited artwork in a gallery shows only while the visitor is in that gallery, as the
  markers of the other artworks do (operator's field test of 1.50.4, 2026-11-17). In 1.50.4 it showed
  everywhere. Inside the gallery it still shows while the leg ends at a gallery, which 1.50.4 added. A
  visited artwork outside every gallery keeps its marker.

Not verified on a device.

### 1.50.4 (2026-11-17)

No change for the code of a host app.

Changed:

- The marker of a visited artwork always shows (Figma "In-Gallery Map": "stop 1 dimmed as completed",
  "Gallery 2 finished"; operator, 2026-11-17, after the PM's "visited artworks disappear"). Before, it
  was hidden in two cases: while the leg ended at a gallery (gallery first), which starts when the last
  artwork of a gallery is visited, and while the visitor was outside the outline of the artwork's
  gallery. The markers of the artworks still to visit keep both rules. The markers show no numbers
  (`GADSettings.showsStopNumbers`, 1.50.0).
- A visited artwork has no stop dot (`GADSettings.showsStopDots`): its marker shows.
- 1.50.3 is taken back: a visited gallery the visitor enters again is the visitor's gallery, without
  the visited fill, so its artworks and furniture show (Figma shows no fill for the gallery the visitor
  is in). It is filled as visited again once the visitor is out of it.

Not verified on a device.

### 1.50.3 (2026-11-17)

Taken back in 1.50.4.

- A visited gallery stayed visited when the visitor entered it again: it kept the visited fill and
  name, and its artworks' markers stayed hidden.

### 1.50.2 (2026-11-17)

No change for the code of a host app. The route of a host without `.offRoutePrompt` changes more often.

Fixed:

- `ProximiMapView` without `Options.offRoutePrompt`: the route did not follow a visitor who left the
  leg to the current destination while a later leg of the journey was within
  `GADSettings.offRouteMeters` (12 m) (Nagarro, "Rerouting not working at all", 2026-11-17). The
  navigator measures against every leg still to walk. The view now also measures against the leg to
  the current destination (`RouteGuidance.isOffRoute`), as it does with the prompt since 1.21.1, and
  draws the leg again from the visitor. The field log line is "off route: … m off the leg to …", then
  "off route: leg drawn again from the visitor".
- Not changed: with `.offRoutePrompt` a personalised journey keeps its leg after the warning (PM,
  2026-10-28), and a curated tour is routed again. Between 3 m and 12 m off the leg nothing is routed.

Not verified on a device or in the simulator.

### 1.50.1 (2026-11-17)

No change for the code of a host app.

Fixed:

- A journey moved to the next stop at the arrival at an artwork (operator, 2026-11-17, at four artworks
  whose geofences overlap no other journey artwork). The cause is not confirmed by a log. An artwork
  geofence the SDK counts the visitor inside counted as "inside" at any distance: for
  `geofenceExitDelay` after the exit, and without an end when an exit event did not arrive. Such an
  artwork ended the visit of the artwork the visitor arrived at (`.enteredAnotherArtwork`), or became
  the current stop. It now counts only while the fix is within `GADSettings.artworkVisitedMeters` (5 m)
  of the border of its geofence.

Added:

- Field log line `artwork geofence of <title>: entered for the SDK, fix <n> m outside · not counted`,
  once per geofence until the fix is inside it again.

### 1.50.0 (2026-11-17)

No change for the code of a host app. The journey shows no artwork numbers by default (operator,
2026-11-17).

Fixed:

- An artwork whose geofence overlaps the geofence of another open journey artwork was marked visited at
  the arrival, cause `.enteredAnotherArtwork`, and the journey moved to the next stop. The same happened
  while the SDK still counted the visitor inside the geofence of another open journey artwork
  (`geofenceExitDelay`). The geofence of another artwork now ends the visit only when the
  visitor is outside the geofence of the artwork they arrived at. 180 pairs of artwork geofences overlap
  in the GAD data of 2026-11-17. The limit named in 1.48.0 is gone.

Changed:

- `GADSettings.showsStopNumbers` (`false`): the stop markers on the map, the icon of the stop card and
  the badges in the list are the same circles without the number. The circle of the stop card holds the
  arrow, or the gallery icon while the route leads to a gallery. `true` shows the numbers, as before
  1.50.0.

Not changed:

- The badge of grouped markers keeps its count (`groupsStopMarkers`).
- The Live Activity keeps "Stop 3 of 10".
- The order of the stops and the `VisitEvent`s.

### 1.49.2 (2026-11-16)

No change for the code of a host app. The field log gets the lines the relay-api needs for its wristband
timeline.

Added:

- `FieldLog.startUploading(binding:)` also writes the lines of the binding to the log: `wristband:` (state),
  `wristband session:` (binding id, end, token expiry) and `binding diagnostics:`. Before, a host app on
  `ProximiMapView` had none of them in its log, so the relay could not link the log to a wristband.
- `relay stream: open · binding <id> · <sse|ws|poll>` and `relay stream: closed · binding <id> · <cause>`
  when the binding's link goes online and when it leaves it.
- `relay position: ts <engine time, epoch ms> · age <ms>` for the first position, then at most every 5 s.
- `install <id>` when the uploads start, and `log upload: <n> chunks stored · <bytes> bytes` after an upload
  that stored chunks.

### 1.49.1 (2026-11-16)

No change for a host app. `@_spi(GADApp)` `ProximiMap.wristbandBinding` gives the Proximi GAD app the SDK's wristband
binding for its network test panel.

### 1.49.0 (2026-11-16)

No breaking change. The field log is on by default, and a host app on `ProximiMapView` adds one call
for the upload.

Changed:

- `FieldLog.isEnabled` is `true` by default. It was `false`. A host app that does not want the log sets
  it to `false` at launch. The log is written in every build configuration.

Added:

- The field log is sent to the relay-api every 15 minutes (operator, 2026-11-16: the logs of every tester
  on site are collected). See "Log upload" in "Field log".
- `FieldLog.startUploading(binding:interval:)`, `FieldLog.startUploading(relayURL:appToken:interval:)`
  and `FieldLog.stopUploading()`. A host app on `ProximiMapView` calls `startUploading(binding:)` once.
  `ProximiMap` starts the uploads itself in `start()`.
- `GADSettings.fieldLogUploadInterval` (900 s) for `ProximiMap`; 0 sends nothing.
- `FieldLog.packageVersion`.

The endpoint `POST /v1/app-logs` is in relay-api 0.23.0. A relay without it, or with app logs switched off for
the installation, answers `404`: the app keeps the lines and sends them later. The relay keeps the logs for
14 days by default. Not verified against a relay or in the running app.

### 1.48.0 (2026-11-16)

No breaking change. The order of the events changes for an artwork entered out of order.

Changed:

- A personalised journey: an artwork further down the journey that the visitor enters is no longer
  visited at the entry. It becomes the active stop: `nextStop`, then `artworkArrived`. It is visited by
  the rules of any artwork the visitor arrived at: more than `artworkVisitedMeters` from its geofence for
  `artworkVisitedSeconds` (`.left`), a fix in the geofence of another open artwork
  (`.enteredAnotherArtwork`), or the host app (`.app`). Before, `artworkArrived` and `artworkVisited` with
  the cause `.outOfOrder` came at the entry (GAD PM, 2026-11-16).
- The stops ahead are ordered again from the visitor when that artwork is visited. Before, they were
  ordered at the entry.
- `artworkVisitedOutOfOrder` and the cause `.outOfOrder` are sent only with `visitsOutOfOrderAtEntry`, or
  with `advancesOnArtworkExit` `false`.
- Where the geofences of two open artworks overlap, the visitor in the overlap arrives at one artwork and
  is in the other: the first is visited at once (`.enteredAnotherArtwork`), as since 1.41.0.

Added:

- `GADSettings.visitsOutOfOrderAtEntry` (`false`): `true` visits the artwork at the entry, as before
  1.48.0.

Not changed: an artwork the visitor is at when they add a stop or choose another stop is visited at that
moment (`.journeyMovedOn`). The map library decides this.

Not verified in the running app.

### 1.47.0 (2026-11-15)

No breaking change.

Changed:

- A level changer that is not on the route shows the icon of its amenity from the venue data when the
  amenity names neither stairs nor a lift: a ramp or an escalator with its own amenity shows that icon.
  Before, every level changer but a lift showed the stairs icon (GAD PM, Monday "Ramp icon is not visible",
  2026-11-12). Stairs and lifts keep the design's icons. The level changer of the route keeps its red marker.
- A point feature of type `ramp` or `hill` is a level changer on the map, as in the SDK router: it is drawn
  on every floor of its `levels`.

### 1.46.1 (2026-11-15)

No breaking change.

Changed:

- The field log names every skip: the stop, its state, the active stop, and a refused skip.

### 1.46.0 (2026-11-15)

No breaking change.

Changed:

- A personalised journey orders the stops ahead again from the visitor when an artwork is marked visited
  while the visitor stands in another gallery than the next stop's, and that gallery has an artwork still to
  visit. The leg then leads to an artwork in the visitor's gallery. Before, the leg led back to the next
  stop's gallery until the visitor entered an artwork geofence or was 12 m off the route (GAD PM, Monday
  "Re-routing going from gallery 104 to 102", 2026-11-15). A curated tour keeps its order.
- A resumed journey shows the visitor's floor and follows the visitor again: after "Resume your Journey" and
  after the host app sets `isPaused` to `false`. Before, a camera moved or a floor picked during the pause
  stayed, and the map stood still (GAD PM, Monday "after pause & resume not picking user's location",
  2026-11-15). Without a position the camera stays.

Added:

- `GADSettings.ordersFromVisitorGallery` (`true`): `false` keeps the order, as before 1.46.0.

### 1.45.0 (2026-11-15)

No breaking change.

Changed:

- Without new positions the position dot turns grey and stays. Before, it disappeared some seconds after the
  last position, which read as a lost position (Nagarro and GAD PM, 2026-11-15). The grey dot does not
  fade further and its accuracy ring does not grow. In a privacy zone the dot is the same grey, without
  the ring; before, the map drew none there.
- `GADSettings.positionWithoutFixesOpacity` (0.45): the opacity of that dot. 0 hides it, as before.

### 1.44.0 (2026-11-15)

No breaking change.

Added:

- A route starts at its origin. The SDK's route starts where the origin projects onto the path network;
  the line now has a first straight segment from the origin to that point when the origin is at most
  `GADSettings.routeFromOriginMaximumMeters` (15 m) from it. For a journey leg and a "Go here" route the
  origin is the visitor's position when the route is computed. The segment does not move with later
  positions. The remaining distance and the walking time include it. 0 turns it off (GAD PM,
  2026-11-15).

Changed:

- `GADSettings.showsStopDots` is `false` by default: the dots of 1.43.0 are on hold (GAD PM,
  2026-11-15).

### 1.43.0 (2026-11-15)

No breaking change.

Added:

- A journey artwork without a numbered marker shows as a 14 pt dot without a number, in the colours of
  its state: white with a grey ring for an artwork still to visit, white with a red ring for a visited
  one, red for the active one, grey for a skipped one. This applies to an artwork in a gallery the
  visitor is not in, to a skipped artwork, and to every artwork while the route leads to a gallery.
  Before, the map showed nothing there (Nagarro, GAD PM 2026-11-15).
- `GADSettings.showsStopDots` (`true`): `false` shows no dots.

Changed:

- The maps do not draw the gallery entrance POIs (`GADSettings.galleryEntranceAmenityID`), and the
  search does not list them (GAD PM, 2026-11-15). `galleryNearby` still measures from them.

### 1.42.0 (2026-11-15)

No breaking change.

Fixed:

- A `destination` that became a detour of a journey paused the journey on the map only. It now sets
  `isPaused` to `true` and reports `journeyPaused` after `detourStarted`, as "Add a stop" does. "Resume
  your Journey" sets `isPaused` to `false` and reports `journeyResumed` (Nagarro, 2026-11-15). A
  destination that is a stop of the journey still to visit becomes the next stop, without a pause.

Added:

- `GADSettings.galleryEntranceAmenityID`: the amenity of the gallery entrance POIs.

Changed:

- `galleryNearby` measures `galleryNearbyMeters` from the entrances of the gallery: the POIs with the
  entrance amenity and the gallery's id in `metadata.gallery_id`. A gallery without an entrance POI uses
  its own POI, as before (GAD PM, 2026-11-15).
- `galleryNearby` is also sent when the visitor enters another gallery that has an artwork of the journey
  still to visit. `stop` is the first such artwork. It is sent once per entry, and not again when that
  artwork becomes the next stop while the visitor is still inside.

Not verified in the running app.

### 1.41.0 (2026-11-15)

Breaking: `ProximiMapEvent` has two new cases, `artworkArrived` and `artworkVisited`. A host app that
switches over `ProximiMapEvent` without a `default` adds them. The pins are unchanged.

Added:

- `ProximiMapEvent.artworkArrived(ProximiStop)`: the visitor is at an artwork of the journey. Before
  1.41.0 no event came at the arrival.
- `ProximiMapEvent.artworkVisited(ProximiStop, cause: ArtworkVisitCause)`: an artwork of the journey is
  visited, for every cause. `ArtworkVisitCause`: `left`, `enteredAnotherArtwork`, `advanceDelay`,
  `outOfOrder`, `journeyMovedOn`, `app`.
- `artworkVisited` with the cause `.app` is also sent when the host app sets a stop to `.visited` through
  the `journey` binding of `ProximiMapView`, with or without `Options.progress` (GAD PM, 2026-11-15: the
  host app gets the event in every case). The host app does not set the stop again for this event.
- `GADSettings.artworkVisitedMeters` (5 m) and `GADSettings.artworkVisitedSeconds` (2 s).

Changed:

- With `advancesOnArtworkExit`, the artwork the visitor arrived at is visited when they are more than
  `artworkVisitedMeters` from the border of its geofence for `artworkVisitedSeconds` (GAD PM,
  2026-11-15). Before, it was visited on the SDK's `geofenceExited`, or after `geofenceExitDelay` (5 s)
  outside the geofence. A visitor who stands less than 5 m from the geofence keeps the artwork as the
  current stop.
- The SDK's `geofenceExited` of an artwork no longer moves the journey. `geofenceExitDelay` still sets
  when the SDK reports exits.
- A curated tour: a fix in the geofence of the next artwork ends the visit of the active one. Before,
  only personalised journeys did this, for every open artwork.
- `artworkReached` and `artworkVisitedOutOfOrder` are still sent, after `artworkVisited`. They are
  removed in a later release; use `artworkVisited`.

Not verified in the running app.

### 1.40.0 (2026-11-13)

Breaking: `proximiio-sdk-ios-binary` 6.0.0-beta.73 and `proximiio-map-ios-binary` 6.0.0-beta.64. A host
app that pins them sets these versions. No API of the package changed.

Added:

- `GADSettings.privacyZoneExitDelay` (1 s; `nil` uses `geofenceExitDelay`). `ProximiMap` passes it to
  `ProximiioConfiguration.privacyZoneExitDelay` (SDK 6.0.0-beta.72).

Changed:

- With `ProximiMap`, the first position after a privacy zone comes 1 s after the visitor left the zone.
  It was `geofenceExitDelay`, 5 s. Artwork geofences still report the exit after `geofenceExitDelay`.
  A host app on `ProximiMapView` sets `privacyZoneExitDelay` on its own `ProximiioConfiguration`.
- SDK 6.0.0-beta.73, no API change:
  - The venue data package is checked about once an hour. It was every 5 minutes while the change log
    was quiet. Edits still arrive through the change log within the sync interval. A deletion that never
    reaches the change log leaves the phone within about an hour; it was 5 to 15 minutes.
  - Visitor analytics that the server refuses for good are dropped. They were retried without end.
  - A failed upload waits before the next try: 60 s, doubling up to 30 min, dropped after 10 answered
    failures. The backlog leaves within 30 s after the network returns. Nothing queued offline is
    dropped for being offline.
  - The relay's polling fallback after 3 failed streams runs every 5 s. It was 1 s.
  - A failed API request waits a random time before the retry on the same server.

### 1.39.0 (2026-11-12)

Added:

- `GADSettings.positionBarriers` (`BarrierConfiguration`, the SDK's defaults): how barrier features stop
  a position that jumps through a wall. `ProximiMap` passes it to
  `ProximiioConfiguration.positioning.barriers`. `ProximiMapView` uses the host app's SDK configuration.

### 1.38.0 (2026-11-11)

Breaking: `proximiio-sdk-ios-binary` 6.0.0-beta.71 and `proximiio-map-ios-binary` 6.0.0-beta.63. A host
app that pins them sets these versions. No API of the package changed.

Changed:

- SDK 6.0.0-beta.71: in a venue with barrier features (a line or a polygon with
  `properties.metadata.type` `"barrier"` and `properties.level`), a position that jumps through a wall
  stops at the wall. The dot, the follow, the arrival and the geofence events use the stopped point, so
  a geofence behind a wall is entered later, or not at all. A venue without barrier features behaves as
  before; the GAD venue had none on 2026-11-11. To turn it off:
  `ProximiioConfiguration.positioning.barriers.isEnabled = false`. `ProximiMap` leaves it on.
- `ProximiMap` (not `ProximiMapView`): when the journey screen opens and when a paused journey resumes,
  `ProximiMap` opens its geofence stream again with `geofenceEvents(replayingEntered: true)`. The host
  app gets `geofenceEntered`, and the visitor the geofence notification, for every geofence the visitor
  is in at that moment. A geofence entered earlier is reported again. The notification replaces the one
  shown before for that geofence. Privacy zones post no notification, as before.

### 1.37.1 (2026-11-11)

Fixed (PM, Monday "Skipping in Arabic goes the wrong way" and "When all artworks skipped, remove 'skip
artwork' text"):

- In a right-to-left layout a stop in the journey list slides right to reveal the skip action, and the
  action is at the left. Before, the stop slid left in every layout.
- The hint under the journey list is "Swipe right to skip an artwork" in a right-to-left layout, in Arabic
  "إسحب لليمين لتخطي العمل الفني" (the PM's text).
- The hint is shown only while the list has a stop that can be skipped. With every artwork skipped or
  visited, it is hidden.

### 1.37.0 (2026-11-10)

Breaking: `proximiio-sdk-ios-binary` 6.0.0-beta.70 and `proximiio-map-ios-binary` 6.0.0-beta.62. A host
app that depends on them sets the same versions. A host app that switches over `ProximiMapEvent` without
`default` adds the case `galleryNearby`; one that switches over `JourneyOrderStrategy` adds
`floorThenGalleryRouted`. `sdk.geofenceEvents` as a function reference without a call is ambiguous. Map
6.0.0-beta.62 stops in a precondition when `MapCamera.fit` or a `MapCanvasCamera` member that reaches the
map view is called off the main thread, in Release builds too.

Added (SDK 6.0.0-beta.70, map 6.0.0-beta.62; PM, Monday "Sending entered geofences & approaching gallery
at start", "Zoom out limit" and "First stop over birds flight vs along the route"):

- `sdk.geofenceEvents(replayingEntered: true)` on the host app's SDK sends an enter event for every
  geofence the visitor is in when the stream opens. See "Events of ProximiMapView".
- `GADSettings.cameraBounds` (`GADCameraBounds`, default the PM's box around the museum): the screen
  stays inside the box on the journey map and the Explore Museum map.
- `GADSettings.ordersGalleriesByWalkingTime` (default `true`): the first gallery on a floor and the
  gallery after a finished one are picked by routed walking time, not by straight-line distance. The time
  of a proposal on the GAD venue is not measured.

Added (Nagarro, PM, Monday "Approaching gallery information" and "Sending entered geofences & approaching
gallery at start", 2026-11-10):

- `ProximiGallery`: the gallery POI of an artwork, with the POI `id`, the `galleryID` (`remote_id`), the
  `title`, the `level`, `latitude` and `longitude`.
- `ProximiStop.gallery`. The initializer takes `gallery:` with the default `nil`.
- `ProximiMapEvent.galleryNearby(ProximiGallery, stop:)` and `GADSettings.galleryNearbyMeters` (5 m). The
  event is sent for a journey opened near or inside the gallery of its active stop, and again when a paused
  journey resumes.
- `GADSettings.mapTopFadeHeight` (110 pt) and `mapBottomFadeHeight` (170 pt): the heights over which the
  journey map fades out at the top and the bottom of its card. The values are those of 1.20.0. The faded
  map and the List mode show what the host app draws behind `ProximiMapView`; a host app keeps only its
  background there (PM, Monday "Background transparency on map view" and "on list view", 2026-11-10).

Changed (PM, Monday "Translations / copy changes", 2026-11-10):

- The skip panel reads "Leave this artwork out?", "I’ll remove it from your route.", "Skip it" and
  "Keep it". Before: "Skip this artwork?", "It will be removed from your route. Artworks you have visited
  stay saved.", "Skip artwork".
- A floor without positioning reads "Hey, it looks like you’re on a level where I can’t locate you."
  Before: "Your position is not shown on this level."
- Arabic: "Spaces" is "المناطق" and the count is "مناطق". Before: "المساحات", "مساحات".

### 1.36.0 (2026-11-09)

No change for host apps' code.

Added:

- `GADSettings.routeToStopMaximumMeters` (15 m).

Changed:

- The route goes on from the end of the path to the stop. The SDK's route ends where the stop projects onto
  the path network, so the line ended short of an artwork beside the path (user, 2026-11-09). The journey
  legs to an artwork or an amenity and the "Go here" routes of the museum map and the journey map now end at
  the stop, with a straight segment from the path. The remaining distance, the walking time and the arrive
  instruction include the segment. The arrival radius of an amenity counts from the amenity, not from the
  end of the path. A leg to a gallery's POI (gallery first) ends on the path.

### 1.35.1 (2026-11-06)

No change for host apps' code.

Fixed:

- After a journey that started without a live position, the camera stayed at the stop when a fresh fix
  arrived before the SDK reported positioning available. The check read the previous tracking health with
  the fresh fix's age, so the state before the change counted as live. The journey screen now keeps the
  last result and acts when it turns live, on every change of the tracking health and of the position, in
  either order (guggenheim-android review).

### 1.35.0 (2026-11-06)

No change for host apps' code (field tests at the Guggenheim, 2026-11-06).

Added:

- `.proximiMap(_:overlay:)`: `.proximiMap(_:)` with a view of the host app over the museum map, Journey
  ready and the journey, for example a notice after the wristband session ended. The overlay is above the
  screen and below the screen's sheets.

Changed:

- Without a live position the journey map shows the active stop (or the detour, or the first stop not
  visited) on its floor at `startZoom`: when the journey starts and after "Centre on me". Before, the map
  showed the SDK's last position, which was 44 min old in the field test, or the style's camera (level 0,
  zoom 15) without any position. A position counts as live while positioning is available or was within
  `trackingLostAfter`, or in a privacy zone. Before positioning was available in the journey, only a
  position younger than `trackingLostAfter` counts. When the position is live again, the map shows the
  visitor at `startZoom` and follows them.

Fixed:

- The Live Activity did not start (`targetMaximumExceeded`) after the app had been killed during a few
  visits: each killed run left its activity running. The journey screen now continues one activity that an
  earlier run left and ends the others.

### 1.34.0 (2026-11-03)

No change for host apps' code.

Changed:

- `GADSettings.minimumZoom` is 15 and `maximumZoom` is 21, were `nil`. The visitor cannot zoom any map of
  the package out beyond 15 or in beyond 21. `nil` keeps the map library's limits.

### 1.33.0 (2026-11-02)

No change for host apps' code. `proximiio-map-ios-binary` 6.0.0-beta.61 (SDK 6.0.0-beta.68 unchanged). A
host app that depends on it moves to the same version. From beta.61 on, the map binary's files carry the
release's date, so Xcode rebuilds the module without Product > Clean Build Folder.

Changed (PM, Monday "Gallery numbers in gallery navigation", 2026-10-29 and 2026-10-30):

- The numbered marker of an artwork in a gallery shows only while the visitor is in that gallery, in every
  state, in personalised journeys and curated tours. Before, the markers of a visited gallery stayed until
  the visitor reached the next gallery. The markers of artworks outside every gallery and of detours stay,
  and a hidden marker keeps its number. GADKit sets the map's `JourneyStopMarkerStyle.hiddenStopIDs`.

### 1.32.0 (2026-11-02)

No change for host apps' code.

Changed (PM, Monday, 2026-10-30 to 2026-11-02):

- `GADSettings.startZoom` is 17, was 18, and `followZoom` is 19.5, was 18.8. `galleryFollowZoom` is `nil`,
  was 20: the follow keeps 19.5 inside galleries too, in personalised and curated journeys. At 19.5 the map
  style shows the artworks and the furniture ("Zoom level at start + navigation").
- In List mode the journey map is hidden: the list lies on the host app's background, with white at 60 %
  over it, as in the Figma list frame. The map stays loaded ("List view transparency").
- The accessible routes button shows the design's ISA wheelchair (19 × 20 pt, Figma node 16444:202832)
  in place of the SF Symbol `figure.roll` ("Accessible route icon").

Fixed:

- A gallery with a polygon feature (`type` `gallery`, `metadata.gallery_id`) and a POI with that
  `remote_id`, but no gallery geofence, was not a gallery: no fill, no pill on the maps, no gallery first.
  It now uses the polygon as its outline. The GAD venue data has 13 such galleries, such as "205"
  ("Explore Museum view: gallery highlighting").
- Right to left, the Map / List selection moved out of the control. Map is now the right part and List
  the left part, and the selection and a slide follow them ("Arabic toggle functions to the wrong
  direction").
- A long amenity list that scrolls ends at its top edge: no chip scrolls up over the search button ("Amenity
  search when list is long").

### 1.31.3 (2026-11-02)

No change for host apps' code.

Fixed (Nagarro, 2026-11-02: the language switching does not work correctly):

- The texts of the venue data follow a change of the app language at once: the POI titles, descriptions and
  artist names, the gallery names, the journey stops and the search results. Before, they kept the language
  the app launched in until the next launch. The 1.28.0 entry says "the package's texts"; it covered only
  the package's own strings.
- The journey stops take the new titles, the done stops too. A new title routes nothing. A done stop whose
  POI was renamed in the venue data keeps the title the visitor saw.
- `ProximiMap` gives the stored journey the titles in the app language.
- Field log: `journey: <n> stop titles in <ar|en>`.

### 1.31.2 (2026-10-30)

No change for host apps' code.

Fixed (owner, iPhone SE, 2026-10-30):

- On a small screen the open amenity list made the stop card lower: a title on two lines, such as "Take the
  stairs to level 2", was cut to one line. The buttons and the stop card now keep their height, on the journey
  map and on the museum map. The amenity list takes the height that is left and scrolls.
- UI test `AddStopUITests.testTheAmenityListLeavesTheStopCardsHeight` (iPhone SE simulator).

### 1.31.1 (2026-10-30)

No change for host apps' code.

Fixed:

- A visitor who reaches an artwork while already in the next artwork's gallery got the leg to the next
  artwork routed again at the first position after the exit. That leg already ends at the next artwork, so it
  is kept. The same happened in 1.29.0 and 1.30.x after every move to an artwork in the visitor's gallery.
- A visitor who reaches an artwork outside the next artwork's gallery sees the leg to that gallery, as gallery
  first draws it. After the exit, inside the gallery, the leg is routed to the artwork (field log:
  `gallery first: in … · leg to …` right after `artwork left`). This is unchanged.

### 1.31.0 (2026-10-30)

No change for host apps' code. `proximiio-map-ios-binary` 6.0.0-beta.60 (SDK 6.0.0-beta.68 unchanged). A
host app that depends on it moves to the same version. The map binary's interface files keep the zip's date, so
Xcode can keep the module it built from beta.59: an error such as "value of type 'JourneyNavigator' has no member
'drawsNextLegWhileReached'" goes away after Product > Clean Build Folder.

Changed (GAD PM and Nagarro, 2026-10-30):

- With `advancesOnArtworkExit`, entering the active artwork's geofence marks the stop reached
  (`JourneyNavigator.markReached(stopID:)`). The card keeps the artwork, without an instruction or a
  distance, and the artwork's marker stays the destination. The route shows the leg to the next stop from
  the visitor (`drawsNextLegWhileReached`). At the exit the stop is visited and that leg is the live leg,
  routed again only when the visitor is off it. `artworkReached` and the stop's `.visited` still come at the
  exit. At a reached artwork the off-route warning of `.offRoutePrompt` is off, and `stopNearby` measures
  the straight line to it.
- A detour or a stop chosen in the list while the visitor is at the artwork makes it visited, with
  `artworkReached`. At a reached amenity the route waits for "Resume your Journey", as before.

Added (PM, Monday "Route marked as walked too far", 2026-10-30):

- `GADSettings.progressCorridorMeters` (3 m): the walked part of the route moves only while the position is
  within this distance of the leg (`RouteFollowRules.progressCorridorMeters`). Before, a visitor a few metres
  beside the path, or cutting a corner, marked the route walked ahead of them. `nil` keeps the old
  behaviour.
- Field log: `artwork reached: … · route to …` and `artwork left (the journey moved on): …`.

### 1.30.1 (2026-10-30)

No change for host apps' code.

Fixed (PM, iPhone X and iPhone SE, 2026-10-30):

- On a 375 pt wide screen the amenity list under search pushed the journey map card past the screen's right
  edge: the Map / List control and the list's column stood in one row, and with the widest chip ("Learning &
  Engagement") they were wider than the card. The list now reaches under the control's column instead.
- On a screen wider than the background image's aspect (iPhone SE, 375 × 667 pt), the filled background made
  the screen taller than the display: the bottom bar and the bottom of the stop card were below it. The
  background now fills the screen without sizing it. The Hub and Journey Complete use the same background.
- Checked on an iPhone SE (3rd generation) simulator, iOS 26.3: the search button, the chips and the bottom bar
  are on the screen (`AddStopUITests.testTheAmenityListStaysOnScreen`).
- Debug builds: `-visitSearch` opens the journey with the amenity list open.

### 1.30.0 (2026-10-30)

**Breaking** (only for an app that uses `ProximiMap`; `ProximiMapView` and `ProximiExploreView` are
unchanged):
- `ProximiMap` is an `ObservableObject`, no longer `@Observable`. Hold it with `@StateObject` instead of
  `@State`, and pass it as `@ObservedObject` instead of `@Bindable` or a plain property.

Changed:

- The package and its Live Activity target support iOS 16.4 and later, was iOS 17 (owner, 2026-10-30:
  the PM tests on an iPhone X, whose last iOS is 16.7). The SDK and the map support iOS 15.
- The package's classes are `ObservableObject`s; Observation needs iOS 17.
- On iOS 16 a change of the app language builds the open package view again: an open map starts again,
  at the journey's current state. iOS 17 and later update the texts in place, as in 1.28.0.
- On iOS 16 the amenity list's chips are clipped at the list's edges, and the bottom space of the
  scrolling lists is a safe-area inset (`contentMargins` and `scrollClipDisabled` need iOS 17).

### 1.29.0 (2026-10-30)

No change for host apps' code.

Added:

- `GADSettings.advancesOnArtworkExit` (`true`): the journey moves to the next stop when the visitor leaves
  the active artwork's geofence, not when they enter it (Nagarro call, 2026-10-30: the next stop comes from
  the exit event). The audio guide can play while the visitor is at the artwork. It leaves on the SDK's
  `geofenceExited`, after `geofenceExitDelay` outside it without that event, or at once at a fix in
  another open artwork's geofence. `artworkReached` and the stop's `.visited` come at that moment. While
  the visitor is at the artwork, the card and the route still show it as the next stop. `false` keeps the
  move `artworkAdvanceDelay` after the enter.
- Field log: `artwork geofence arrival: … · next stop at the exit` and `artwork left (<exit event | outside
  for n s | in another artwork>): … · next stop`.

### 1.28.0 (2026-10-30)

No change for host apps' code. `ProximiMapView` now writes `isPaused` on "Add a stop".

Changed (Nagarro, 2026-10-30: after their play button the card still offered "Resume your Journey"):

- "Add a stop" sets `isPaused` to `true` before `journeyPaused`. The card shows the amenity and "Resume your
  Journey", not "Journey paused". The host app's `false` ends the detour as "Resume your Journey" does, and
  the card shows the next stop. "Resume your Journey" on the detour's card, and a detour that ends otherwise,
  set `isPaused` back to `false`. Before, a host app that set `isPaused` to `true` on `journeyPaused` got
  "Journey paused", and its `false` left the detour's card with "Resume your Journey".
- "Add a stop" while the host app has paused the journey: resuming the pause shows the detour's card, and
  `isPaused` is `true` again until the detour ends.

Changed (Nagarro, 2026-10-30: the language changed wrongly while the app ran):

- The package's texts follow a change of the app language at once, also on an open map. Before, only the
  map labels did; the texts changed at the next launch.
- The language is the one of the `\.locale` the host app gives a package view, when it is not the language
  the app started in, else the first of `AppleLanguages`. Before, the package read only `AppleLanguages`.
- The package views' layout direction follows the language: right to left in Arabic.
- Field log: `app language <ar|en> (host locale <id>)` or `(AppleLanguages)` on each change.

Changed: the journey map screen is laid out as the Figma frame 10889:108085 (iPhone 17 Pro, 402 × 874 pt). Each
value was measured on the simulator against the frame and is within 1 pt of it (owner, 2026-10-30: as close to
the design as possible).

- The map card starts 3 pt below the status bar (8 pt before). The bottom bar is 11.5 pt under the card (10 pt
  before), 93.5 pt high (93 pt), and ends 21 pt into the bottom safe area (14 pt). The card is 691 pt high on the
  iPhone 17 Pro (681 pt before).
- The card has the design's shadow outside it (blur 50, y −3, 15 % black), and its 1 pt white stroke is outside
  the card (inside before).
- The controls in the card are 21 pt from its sides (20 pt before). The stop card is 23 pt above the card's bottom
  edge (20 pt) and 12 pt under the compass, accessible routes and floor buttons (10 pt).
- The stop card's instruction line is 18.5 pt high, as in the design; the card is 105.5 pt high (101 pt before).
- The Map / List control keeps the style of the PM's 2026-10-28 frame (Monday "Native elements").

### 1.27.1 (2026-10-30)

No change for host apps' code.

Changed (Nagarro, 2026-10-30: the controls at the top of the journey map sat too close to the drag
handle):

- On the journey map the Map / List control and the search button are 32 pt below the card's top edge,
  as in the Figma frame 10889:108085. They were 22 pt below it, 8 pt under the handle; now 17 pt.
- The drag handle is drawn as in the design: 60 × 6 pt at 20 % black, a 2 pt white stroke outside it,
  9 pt below the card's top edge. Before, the white stroke was inside the 6 pt, so only 2 pt of grey
  showed.

### 1.27.0 (2026-10-30)

**Breaking:**
- `proximiio-map-ios-binary` 6.0.0-beta.59 (SDK 6.0.0-beta.68 unchanged). A host app that depends on it
  sets the same version.

Changed:

- The maps ask for no floor-plan tile outside the area and zoom range the venue style names. Map
  6.0.0-beta.59 reads `proximiio:raster:bounds` (`[west, south, east, north]` in degrees) from the style
  metadata; `proximiio:raster:minzoom` and `maxzoom` were read before. Before, the Explore Museum map asked
  on every launch for 3 tiles outside the GAD tiles, which the tile store refused, and MapLibre asked them
  again after 1, 2 and 4 s; above zoom 20.5 it asked for z22 tiles, which do not exist. The GAD style has
  bounds [54.393654, 24.535255, 54.40361, 24.543376], min zoom 9 and max zoom 21 since 2026-10-30.
  Explore Museum drawn 0.82–1.01 s after `open()` (0.92–1.69 s with map 6.0.0-beta.58; simulator, cold
  launch).

### 1.26.1 (2026-10-30)

No change for host apps' code.

Changed:

- The journey map puts its camera at the SDK's last position (`Proximiio.lastPosition`), at the start
  zoom and without animation, and selects that position's floor, before the venue's features are on the
  map (proposal of the proximiio-ios-sdk measurement, 2026-10-29). A position older than
  `GADSettings.trackingLostAfter` is not used. The start zoom's move to the visitor has no animation
  either. On the simulator, with the visitor on level 1, the drawn map came 0.74–0.98 s after the
  screen appeared (0.78–0.91 s with 1.26.0): no measurable change there.

### 1.26.0 (2026-10-29)

No change for host apps' code.

Changed:

- The maps' amenity search lists every amenity with `metadata.in_search` true that has a place, also
  one that is none of the built-in kinds (Women's restroom, Men's restroom, Café, Help Desk, Prayer
  Room, Stairs, Elevator, Museum Shop). Such an amenity shows with its title in the app language and
  its icon from the venue data, in its `search_order`, and the shortcut leads to its nearest place.
  Before, only the built-in kinds showed: "Learning & Engagement", "Single Artist Gallery",
  "Performance Gallery" and "Artwork" did not (PM, 2026-10-29). Without an amenity flagged true the
  shortcuts stay the built-in ones.
- A chip's title stays on one line.

### 1.25.0 (2026-10-29)

**Breaking:**
- `proximiio-sdk-ios-binary` 6.0.0-beta.68 and `proximiio-map-ios-binary` 6.0.0-beta.58. A host app that
  depends on them sets the same versions. SDK 6.0.0-beta.68 returns `features()` and `geofences()` from
  memory until the store changes; map 6.0.0-beta.58 reads `features()` once per map screen. With
  DerivedData of an earlier map version, the build reports "value of type 'JourneyStopMarkerStyle' has no
  member 'groupsOverlapping'"; Product › Clean Build Folder clears it.

Added:

- Journey stop markers that would overlap show as one marker: the active stop if it is in the group,
  else the first in journey order, with a 16 pt black badge at its top-right corner holding the number
  of the others in white (RPR design; PM, Monday "Clustering", 2026-10-29; map 6.0.0-beta.58). Only
  stops on the same floor group; the detour marker never does. A tap on a group zooms in until it
  splits. `GADSettings.groupsStopMarkers` (`true`) turns it off.
- `GADSettings.bearingSettlingTime` (1.5 s) and `bearingDeadband` (5°): the heading-up map turns more
  slowly and ignores small heading changes (Nagarro: the rotation is too fast, 2026-10-29). The map
  library's defaults are 0.9 s and 0°.

Changed:

- Map start with SDK 6.0.0-beta.68 and map 6.0.0-beta.58 (simulator, cold launch, from the screen's
  opening to the drawn map): journey 1.13–1.29 s (2.46–2.76 s with 1.22.2), Explore Museum 0.87–1.41 s
  (2.41–2.64 s), `ProximiMapView` 0.9–1.2 s without `prepare(sdk:)` (about 3.7 s). The venue's features
  are on the map 0.03–0.12 s after the screen appears. Installing the route network for a hosted view
  takes 0.01 s.
- The galleries' names give way to each other and to the stop markers: of names that would overlap, one
  shows, a visited gallery's first. The destination's name always shows. Zoomed out, every name showed
  over the others (the PM's screenshot, 2026-10-29).

### 1.24.1 (2026-10-29)

No change for host apps' code.

Changed:

- A long amenity list under the search button scrolls and fades out at the bottom, above the map's
  buttons, on the journey map and the museum map (PM, Monday "Amenity search when list is long",
  2026-10-29). A list that fits does not scroll.

### 1.24.0 (2026-10-29)

No change for host apps' code.

Added:

- `GADSettings.startZoom` (18) and `startZoomSeconds` (2): the journey map shows the visitor at zoom 18
  for 2 s, then follows them at the follow zoom. It does this when the journey starts, on the first fix
  and when the position comes back. `nil` follows at once (PM, Monday "Zoom level at start +
  navigation", 2026-10-29).

Changed (PM, Monday, 2026-10-29):

- The journey map fills every gallery but the visitor's: the gallery the leg ends at with the
  destination colour, a visited gallery with the visited colour, every other gallery with the venue
  style's gallery colour over its artworks and furniture. The artworks and furniture show only in the
  gallery the visitor is in; artworks outside the galleries show as before ("Artwork + furniture
  polygons").
- A curated tour shows the galleries' pills and fills as a personalised journey does: the gallery of
  the active artwork is the destination, a visited gallery is visited ("Gallery numbers in gallery
  navigation"). Its route, list and instructions are unchanged.
- A gallery is marked as visited once the visitor is out of it ("Visited gallery visualization").
- Field log: `gallery fills: visitor in <gallery> · destination <gallery> · <n> visited · <n> standard`
  on each change, and `start zoom (<reason>) · zoom <z> for <s> s`.

### 1.23.0 (2026-10-29)

No change for host apps' code.

Added:

- `ProximiMapView.prepare(sdk:)`: installs the route network and reads the venue's features,
  geofences and amenities for the `ProximiMapView`s and `ProximiExploreView`s on the SDK, before the
  first one opens. Optional; without it the first view does this when it opens. From the view's
  opening to the drawn map (simulator, cold launch, the host app's SDK started): `ProximiMapView`
  about 3.7 s with 1.22.2, 1.3–1.55 s after `prepare(sdk:)`; `ProximiExploreView` 2.41–2.64 s with
  1.22.2, 1.53–2.00 s after `prepare(sdk:)`.

Changed (Nagarro: "the map takes 2–2.5 s to start"):

- The package reads the venue's features, geofences and amenities from the SDK once and keeps them in
  memory. It reads a kind again only when `venueDataChanges()` names it. Each screen used to read them
  itself: the journey screen read the features two or three times. The SDK decodes every stored feature
  on each `features()` call (0.5 s for the GAD venue's 995 features on the simulator) and serves one
  call at a time, so the map library's own read of the features waited behind them. Venue on the map
  after the screen appeared (simulator, cold launch): Explore Museum 1.05–1.29 s before, 0.60–0.79 s
  after; journey 1.53–1.72 s before, 0.74–0.89 s after; `ProximiMapView` 1.55–1.75 s before,
  0.56–0.83 s after.
- `ProximiMapView` and `ProximiExploreView` keep the route network and the venue data for the next view
  on the same SDK. They follow `venueDataChanges()` also after they closed. The first view installs the
  route network; after the SDK stopped, the next view does it again.
- A change of the amenity catalogue (`.amenities` in `venueDataChanges()`) updates the screens' amenity
  icons and lists.
- Field log: `venue data: <n> features read in <s>` (also geofences and amenities; the time includes
  the wait for the SDK's earlier calls) and `hosted map: route network <n> paths in <s>`.

Fixed:

- Since 1.22.0 the map library never reported the venue as drawn (`ProximiioMapSession.venueDrawing`),
  so the field log's `map timing` line had no `drawn`. The cones of the other floors were hidden
  layers; MapLibre does not load the image source of a hidden layer, and a source that is not loaded
  keeps every frame from counting as fully rendered. The other floors' cones are now taken off the map.

### 1.22.2 (2026-10-29)

No change for host apps' code.

Changed:

- The cones' outline is a hairline, as in the Figma kiosk: 0.3 pt at zoom 16, 0.6 pt at 19 and 1.2 pt
  at 21 (1.22.1: 1.28 pt at every zoom, far stronger than the design; the user's comparison of
  2026-10-29).

### 1.22.1 (2026-10-29)

No change for host apps' code.

Changed (closer to the Figma kiosk "Spaces - level 3", the user's comparison of 2026-10-29):

- A cone image starts with the design's floor colour #FAFAFB under the gradient; the cones were grey
  where the venue's floor showed through.
- The cones are under the venue style's galleries (`proximiio-gallery`), so a cone that is a gallery
  keeps the gallery's colour on every map.
- The cones' outline is the design's: the style's `proximiio-cones` line in #95A6B5 at 48 % opacity,
  1.28 pt (was #B2B2B2, 1 px).
- The white edge inside the outline is 0.34 m, half the design's 3.2 px line.

### 1.22.0 (2026-10-29)

No change for host apps' code.

Added:

- The journey map, the Explore Museum map and the museum map fill the building's cones (polygon
  features of type `cone`) with the design's metal gradient: #D4DEE6, #F8FAFC, #E8EEF2, #CBD6DF,
  #AEBCC9 across the cone, at 32 % opacity, with a white edge inside the outline (Figma "0 - DPT Map
  Kiosk"; PM, Monday "Cone visualization", 2026-10-29). A map style fills a polygon with one colour
  only, so the package draws each cone as an image over the floor plan, under the gallery fills; the
  venue style keeps the cones' grey outline (`proximiio-cones`).

### 1.21.1 (2026-10-29)

No change for host apps' code.

Fixed:

- "Looks like you've left your route" follows the leg to the current destination: 12 m off it shows
  the warning, also where a later leg of the journey passes (Monday "Personalized tour: off-route and
  re-route behaviour"). The PM's log of 2026-10-28, 22:39 UTC: a visitor 56 m off the leg, heading to
  another artwork, got no warning, because the map library's `leftRoute` measures against every leg
  still to walk. 1.20.0 said the warning came at 12 m from the route to the current destination; it
  did not. The leg follow rules now use `GADSettings.offRouteMeters` too.

### 1.21.0 (2026-10-29)

No change for host apps' code. The items come from the GAD PM's Monday notes of 28 October evening.

Added:

- `GADSettings.rideFloorHoldMeters` (20 m). After the lift or stairs view the map shows the floor the
  ride ends on and keeps it until a fix on another floor than the ride's start, or a fix on that floor
  this far from the lift or stairs (Monday "Elevator/Staircase animation"). The PM drew privacy zones
  around the lifts and stairs, so the dot is hidden during the ride.
- The Map / List selection slides with the finger to the other part, as on the system's segmented
  control (Monday "Native elements").
- The field log names how many Explore Museum galleries are filled on their polygon and how many on
  their geofence.

Changed:

- Every gallery's POI is a pill with its title: red with a white border for the gallery the leg leads
  to, white with a red outline for a visited gallery, white with a black outline for the others. A
  curated tour shows every pill in the white style. Before, only the destination and the visited
  galleries had a marker, a visited one the amenity icon in a circle (Monday "Gallery numbers in
  gallery navigation").
- The gallery the visitor is in has no destination fill: the venue's own gallery colour, under the
  artworks and furniture, with the artwork numbers (Monday "Navigation to a gallery").

### 1.20.1 (2026-10-28)

No change for host apps' code.

Added:

- The field log names the band at each bind: `wristband bind: tag <label> · binding <id>` (relay-api,
  2026-10-28: the PM's log had the binding but not the band).

### 1.20.0 (2026-10-28)

**Breaking:**
- `proximiio-sdk-ios-binary` 6.0.0-beta.67 and `proximiio-map-ios-binary` 6.0.0-beta.57. A host app that
  depends on them sets the same versions. SDK 6.0.0-beta.67: venue records deleted on the server leave
  the phone within about 15 minutes. Map 6.0.0-beta.56: no second load of a stored style that equals the
  organisation's. With DerivedData of an earlier map version, Xcode 26.3 and 27.0 reported "value of type
  'ProximiioMapSession' has no member '$venueDrawing'"; Product › Clean Build Folder clears it.
- For a host app that depends on `lottie-ios`: the package depends on `lottie-spm` (from 4.5.0), the
  package Nagarro's app uses, in place of `lottie-ios` of 1.19.0. Such an app moves to `lottie-spm`.

Changed:

- The journey map draws the stop numbers over the visitor's dot (`drawsAbovePosition`, map
  6.0.0-beta.56; RPR, Monday "Stop markers.", 2026-10-28).
- Off the route (PM, Monday "Personalized tour: off-route and re-route behaviour" and "Curated tour:
  off-route and recalculation", 2026-10-28): "Looks like you've left your route" shows
  `GADSettings.offRouteMeters` off the route to the current destination, now 12 m (was 30 m), also when
  the visitor heads to another artwork. With `.offRoutePrompt` the navigator routes nothing by itself;
  the warning comes first, then a curated tour is routed again from the visitor and a personalised
  journey is ordered again when another artwork is nearer. Before, a curated tour was routed again every
  10 s before the warning.
- The lift or stairs view, with its animation and "Take the stairs to level 3", shows at every ride of
  the route, not only on the way to a floor without positioning (PM, Monday "Elevator/Staircase
  animation", 2026-10-28). "Hey, it looks like you’re on a level where I can’t locate you." stays for those floors.
- The amenity glyphs of the detour markers are added to the map style at every style load. Added once
  before the style had loaded, they were missing (PM, Monday "Amenity icon disappears sometimes").
- The floor on the journey map is a label, not a button (PM, Monday "Current level button").
- "Leave this artwork out?" has less space under "Keep it" (PM, Monday "Skip artwork popup too large").
- Explore Museum: the lists fade out over 90 pt above the tab bar, was 30 pt (PM, Monday "Explore museum:
  spaces list fade").
- The Map / List control is two buttons on glass with 16 pt corners; the selected part has a black
  outline (PM, Monday "Native elements", Figma frame of 2026-10-28).
- The map fades out under the controls at the top and the card at the bottom (RPR, Monday "Map fade at
  top & bottom").
- The field log's map timing ends at the first frame the map drew with the venue (`drawn`,
  `venueDrawing`).
- A gallery is visited when its artworks of the journey are all visited or skipped and at least one is
  visited (the customer, Monday "Visited gallery visualization", 2026-10-28). Before, one visited
  artwork was enough.
- The accessible routes button, when on, has a black outline and no blue fill (RPR, Monday "Accessible
  routing", 2026-10-28).
- The stop card keeps its instruction line while the route is routed again, so the card and the buttons
  above it no longer jump when the accessible routes button is pressed (same item).
- The glass buttons are `glassSurface` with a 1 pt ink outline while pressed or selected, not Apple's
  glass button style, which grew on a press (PM, Monday "Buttons to have black border when pressed",
  2026-10-28). The search shortcuts, "Centre on me" and the accessible routes button show the outline
  while pressed.
- The search shortcuts have a white haze behind them (RPR, Monday "White blur behind amenity list").
- `GADSettings.followZoom` is 18.8, was 19 (RPR, Monday "Need to determine correct zoom levels
  on-site").
- The destination gallery is a red pill with a white border and its title in white, no icon (RPR and
  the PM, Monday "Gallery numbers in gallery navigation", 2026-10-28).
- The journey map knows every gallery with a `gallery_id`, named by its POI. The gallery outlines were
  named by a POI whose title says "gallery"; after the GAD POIs were renamed ("G101 Pop Culture") only
  three galleries were known, so no other gallery showed as visited (PM, Monday "Visited gallery
  visualization").

### 1.19.0 (2026-10-28)

**Breaking** for a host app that depends on `lottie-spm`: the package now depends on `lottie-ios`
(from 4.5.0). Such an app moves to `lottie-ios`. Other host apps change nothing.

Added:

- The lift and stairs view on the way to a floor without positioning plays RPR's animation of a lift or
  stairs going up or down (Lottie; PM, Monday "Elevator/Staircase animation"). Escalators use the
  stairs.

Changed:

- Explore Museum: the floor changer opens a glass button for each level, highest first, the shown
  level in bold, with a chevron that closes it, not a menu of "Level N" rows (PM, Monday "Explore
  museum: Level selector dropdown", 2026-10-28).

### 1.18.1 (2026-10-28)

No change for host apps' code.

Changed (PM's answers, 2026-10-28):

- When an amenity has `metadata.in_search` true, the search shortcuts are only the amenities with it.
  Without one, they are the built-in ones (women's and men's restroom, café, help desk, prayer room,
  museum shop), without those whose flag is false. `in_facilities` does the same for the Explore Museum
  Amenities list and the legend's facilities. On 2026-10-28 only Museum Shop has `in_search` true.
- A gallery is visited when it holds a visited artwork of the journey. Being in the gallery no longer
  counts.

### 1.18.0 (2026-10-28)

No change for host apps' code.

Changed:

- The search shortcuts, the Explore Museum amenities and the legend find a place by its amenity, not
  by its title. The prayer room shortcut led to the artwork "Endless Prayers XIII" (PM, Monday "Amenity
  search & Map legend views", 2026-10-28).
- Gallery first: the gallery the leg ends at is the icon of the gallery POI's amenity in the red circle
  with its title under it, not the red label "G303" (PM, Monday "Gallery numbers in gallery
  navigation", 2026-10-28). The stop card shows the same icon (Monday "Gallery icons missing from
  instructions").
- A visited gallery is filled over the venue's artworks, furniture and inner walls, and its POI is the
  amenity's icon in the white circle with the red border, with its title (Monday "Visited gallery
  visualization").

### 1.17.0 (2026-10-28)

No change for host apps' code.

Added:

- `ProximiMapView(isPaused:)`: the host app pauses and resumes the journey, for example from the audio
  guide (Nagarro, 2026-10-28). See [Pausing the journey](#pausing-the-journey).
- `ProximiMapEvent.journeyPaused`: "Add a stop" on an amenity, after `detourStarted`. `journeyResumed`
  also comes from "Resume your Journey" on the card of a paused journey.

### 1.16.1 (2026-10-28)

No change for host apps' code.

Added:

- The field log times `start()` (`map: ready · … · start 4.92 s`) and each map, from the map view's
  appearance until it shows the venue (`map timing`). See "Field log".

### 1.16.0 (2026-10-28)

**Breaking:** `proximiio-map-ios-binary` 6.0.0-beta.55. A host app that depends on it sets the same
version.

Added:

- The maps draw the raster tiles of the organisation's style, the illustrated map of the GAD venue
  (map 6.0.0-beta.55; PM, Monday "Illustrated map not visible"). See "ProximiMap".
- The field log's map state names the style's fonts the glyph server does not have ("missing fonts").

Changed:

- Gallery first keeps hiding the artworks' numbers with the invisible style of 1.15.3, so the detour
  keeps its marker. Map 6.0.0-beta.55 takes the markers off the map with a stop marker style of `nil`.

### 1.15.4 (2026-10-27)

No change for host apps' code.

Changed:

- Explore Museum: a selected amenity is the black dot in a ring, as a gallery and an artwork, not the
  red marker with its icon (PM, Monday "Explore Museum view: gallery POI view", 2026-10-27).

### 1.15.3 (2026-10-27)

No change for host apps' code.

Added:

- `GADSettings.offRouteWarningSeconds` (10 s): "Looks like you've left your route" stays open this
  long, unless the visitor closes it. The routing after it no longer closes it (PM, Monday
  "Personalized tour: off-route and re-route behaviour" and "Curated tour: off-route and
  recalculation", 2026-10-27).
- `GADSettings.wrongFloorSeconds` (10 s): a visitor on a floor the route ahead does not take counts as
  off the route. The warning shows, and the leg is drawn again from the visitor: to the nearest open
  artwork in a personalised journey, to the next stop in a curated tour (PM, Monday "Wrong floor to
  trigger off-route and re-routing").

- The amenity's `metadata` chooses and orders the lists (PM, Monday "Amenity search & Map legend
  views", 2026-10-27): `in_search` and `search_order` the search shortcuts of the journey map and the
  museum map, `in_facilities` and `facilities_order` the Explore Museum map's Amenities list (within a
  level) and the legend's facilities. Metadata and both keys are optional: a flag `false` leaves an
  amenity out, `true` puts in one the list does not show by itself, and an amenity without an order
  comes after the ordered ones in the list's own order. The legend's galleries keep the data's order.

Changed:

- Gallery first: the numbers of the artworks are hidden while the visitor is outside every gallery and
  the active artwork is in a gallery, as well as while the leg ends at a gallery. A detour keeps its
  marker (PM, Monday "Navigation to a gallery", 2026-10-27).
- The destination gallery is filled over the venue's artworks, furniture and inner walls
  (`proximiio-inner_wall`), not only over the floor fills (same item).
- "Add a stop" takes the map back to the visitor (PM, Monday "Adding amenity -> focus back on my
  location").
- While the next stop is on another floor, the stop card shows the lift or stairs icon of the next
  level change (PM, Monday "Stairs&elevator icon disappeared from instructions").
- Map icons from the venue data take one point per pixel, as MapTap and the portal draw them, so the
  style's `icon-size` gives the same size on both: a 120 px icon at `icon-size` 0.2 is 24 pt. Before,
  the icon took the screen's scale and was a third of that size (PM, 2026-10-27: gallery icons at 0.2
  were dots). The design's amenity markers and the Explore Museum circles take the size of the data
  icon they replace.

Fixed:

- The artworks' numbers showed on every floor after the leg had once ended at a gallery (PM, Monday
  "Artwork numbers shown on all the floors"). The view no longer sets the map's stop marker style to
  `nil`: map 6.0.0-beta.54 then keeps the marker layer on the map with the floor it showed. It hides
  the markers with an invisible style instead.

### 1.15.2 (2026-10-27)

No change for host apps' code.

Added:

- Field log: the state of each map when it changes, checked every second: "map state journey:
  features 968 · dropped 0 · style organization · L1 · zoom 19.0 · camera ready true", with the last
  error when there is one. The journey map, the museum map and the Explore Museum map write it (PM,
  Monday "Floorplan disappears zometimes", 2026-10-27).

### 1.15.1 (2026-10-27)

No change for host apps' code.

Fixed:

- Arabic texts of the strings added in 1.15.0: "Add a stop", "Looks like you've left your route", "Your
  next stop is …", "Head back to your route.", "Rerouting you…", "NEXT STOP IS LEVEL n" and "Head to
  Level n by lift or stairs". In 1.15.0 they showed in English in Arabic.

### 1.15.0 (2026-10-27)

Breaking:

- SDK 6.0.0-beta.66 and Map 6.0.0-beta.54. A host app that depends on these packages moves to the
  same versions. No source change: the SDK and the map add API only. SDK 6.0.0-beta.65 is not for end
  users (it deletes the venue data at the first refused token); 6.0.0-beta.66 replaces it.

Added:

- `ProximiMapEvent.stopOrderChanged(ProximiJourney)`: `ProximiMapView` with `.progress` reports a new order
  of the stops (Nagarro, 2026-10-26). A `switch` over `ProximiMapEvent` with `default` keeps compiling.
- README "The navigator" → "Any change of the journey": `stopOrderChanged` and the navigator's `journey`.
- `ProximiMap.start()` without a connection, on a phone where the API accepted the token before. The
  route network comes from the stored features. See [ProximiMap](#proximimap).
- One `ProximiMapView.Options` per prompt (Nagarro, 2026-10-27): `.skipPrompt`, `.offRoutePrompt`,
  `.uncertainPositionPrompt` and `.leaveTourPrompt`. `.prompts` is all four; code that passes it keeps
  compiling.
- `GADSettings.galleryFollowZoom` (20): the follow zooms in while the visitor is in a gallery during a
  personalised journey (PM, Monday "Navigation to a gallery", 2026-10-27).
- "Rerouting you…" in the middle of the map while the journey is routed again for longer than 0.5 s
  (PM, Monday "Rerouting calculation view").
- The open maps take a new `AppleLanguages` at once, for an app that switches its language itself
  (PM, Monday "Language switching option missing", 2026-10-26). The package's texts follow at the
  next launch.
- `ProximiMapView(destination:)`: the host app routes the visitor to a place at once, for example from
  the audio guide's proximiio-mcp answer, and `ProximiMapEvent.destinationUnavailable(poiID:reason:)`.
  The place's id can be the feature id or its `properties.id`, which proximiio-mcp returns. See
  [Routing to a place](#routing-to-a-place).
- `ProximiExploreView`: the Explore Museum map as a UI component on the host app's SDK, without title,
  Back and background (Nagarro, 2026-10-27). See [Explore Museum](#explore-museum).

Changed:

- During a journey the amenity card has "Add a stop" and "Close". "Add a stop" starts the detour at
  once; "Change your route?" is gone (PM, Monday "Add stop confirmation", 2026-10-26).
- Off the route (`.offRoutePrompt`): "Looks like you've left your route" with "Dismiss" takes the
  stop card's place, instead of the "You've left your route" sheet with "Show the route from here".
  A personalised journey keeps the leg until another open artwork is the nearest stop, then orders
  the stops ahead again from the visitor; a curated tour is routed again from the visitor (PM, Monday
  "Personalized tour: off-route and re-route behaviour" and "Curated tour: off-route and
  recalculation", 2026-10-26).
- An artwork visited out of order moves before the stops still to visit: the numbers in the list and
  on the map follow the visit order (1 A, 2 C, 3 B; PM, Monday "Personalized tour: renumbering
  artworks", 2026-10-26). `nextStop` is not sent for the moment the navigator walks to that artwork.
- `GADSettings.followZoom` is 19, was 21 (PM, Monday "Curated tours: zoom level", 2026-10-27).
- Explore Museum (PM, Monday, 2026-10-26): the card of a picked place is over the map with a line to
  the place, drawn as a black dot; the text under a gallery's name is its description; the map draws
  no amenity icons and larger gallery icons; a gallery is filled on its polygon, not its geofence;
  the legend's title is SemiBold 14.
- The position dot disappears when the position is lost, and in a privacy zone, instead of turning
  grey (PM, Monday "Privacy zone to have the same position marker as position disappearing").
- Floors without positioning (PM, Monday "POIs on floors with no positioning", 2026-10-26): the floor
  shows no route, with the destination highlighted; "Resume your Journey" there starts the way back,
  with the lift or stairs to the next stop's floor highlighted. See [Floors without
  positioning](#floors-without-positioning).
- Gallery first (PM, Monday "Navigation to a gallery", 2026-10-26): no numbered artwork markers while
  the leg ends at a gallery, the gallery's polygon is filled, and the POI of the gallery the visitor is
  in is not drawn.
- The top 44 pt of the map card, around its handle, do not pan the map. With `.bottomBar` and
  `onClose`, a drag down there is Back; otherwise a sheet that holds the view can be pulled down
  there (PM, Monday "More space for the pull down functionality", 2026-10-26).
- A token the API has refused for at least two hours: the SDK deletes the venue data, `ProximiMap`
  closes its screens and `status` becomes `.failed(.startFailed)`. `start()` starts again.
  `ProximiMapView`: the host app closes the view (see [ProximiMapView](#proximimapview)).
- `GADSettings.minimumZoom` and `maximumZoom` are `MapOptions.minimumZoom` and `maximumZoom`. The
  opening frame, "Centre on me", the follow and the journey's leg frames keep to them too.

Fixed:

- iOS 26: since 1.14.0 the glass took touches only where its content was. The accessible routes button
  took a tap only on its symbol (Monday "Accessible routing", 2026-10-27), a drag on the empty part of a
  journey list row did not reveal Skip, and the Skip panel took no tap. The glass surfaces take touches
  on their whole shape again; iOS 27 is unchanged.

From SDK 6.0.0-beta.65 and 6.0.0-beta.66, without a change in this package:

- `authenticate()` gives up after 30 s.
- `ProximiioAmenity.metadata`, `title(language:)` and `titleTranslations` (`title_i18n`). The package
  does not read them yet.

### 1.14.0 (2026-10-26)

No change for host apps' code. The look changes on iOS 26 and later.

Changed:

- On iOS 26 and later the buttons are Apple's glass button style (`.buttonStyle(.glass)`), and the
  cards, bars and panels are Apple's Regular glass (`glassEffect(.regular)`). The design's gradient,
  white border and shadow are gone. The system draws the pressed state. A selected button has a 1 pt
  ink outline; a disabled one is at 40 % (RPR, Figma "Glass review: iOS 26, iOS 27 and Android",
  2026-10-24: the app uses native iOS components). iOS 17 and 18 keep the design's glass.
- The Map / List toggle of the journey map is the system's segmented control.
- The Explore Museum lists fade out above the tab bar, so the rows do not show through its glass.

### 1.13.1 (2026-10-26)

No change for host apps' code.

Added:

- `GADSettings.mapLoadingTimeout` (default 20 s): the longest time the maps show their loading spinner.

Changed:

- The journey map, the Explore Museum map and the museum map show the spinner in the middle until
  the venue's features are on the map, the map reports an error or `mapLoadingTimeout` passes. Before,
  only the journey map had a spinner, and only while the first leg was routed (PM, Monday "Spinner on
  map loading center", 2026-10-26).

### 1.13.0 (2026-10-26)

No change for host apps' code. The behaviour changes below need a look.

Added:

- `ProximiMapView.Options.journeyComplete`: Journey Complete when the last stop is done. Before, it came
  with `.prompts` (Nagarro, Monday "Journey finished view", 2026-10-26). `.all` includes it.
- `GADSettings.minimumZoom` and `maximumZoom` (default `nil`): zoom limits for every map of the package.
- `GADSettings.smoothsPosition` (default `false`) and `notifiesGeofenceEvents` (default `true`).
- The Explore Museum map legend: the button left of the tabs opens it (PM, Monday "Explore Museum: Map
  legend missing"). The lists, the cards and the legend use the amenity icons of the venue data, the
  icons the map draws (PM, Monday "Explore Museum: thematic gallery icon").

Changed:

- `.prompts` no longer shows Journey Complete; add `.journeyComplete` to keep it.
- The position dot is drawn on each fix, not slid toward it (PM, Monday "Visual delay", 2026-10-23).
  `smoothsPosition = true` restores the sliding.
- While the first leg is routed, a spinner shows in the middle of the screen; the stop card shows an
  arrow (PM, Monday "Spinner on map loading center", 2026-10-26).

Removed:

- "Undo skip" in the journey list (PM, Monday "Undo skip removed", 2026-10-23).
  `ProximiMapEvent.skipUndone` is deprecated and not sent.

### 1.12.0 (2026-10-24)

No change for host apps' code.

Changed:

- A curated tour ignores the artworks further on (PM, Monday "Curated tours: ignore other artworks",
  2026-10-23). Only the next artwork counts as visited; an artwork the visitor passes or stays at
  out of order stays open, and no `artworkVisitedOutOfOrder` is sent. Personalised journeys are
  unchanged. Applies to `ProximiMap` and to `ProximiMapView` with `.progress`.

### 1.11.2 (2026-10-23)

No change for host apps' code.

Fixed:

- The Explore Museum map shows its floor changer once the museum's levels are loaded. Before, a tap
  right after the map opened showed an empty menu.

### 1.11.1 (2026-10-23)

No change for host apps' code.

Changed:

- The journey map and the Explore Museum map fade out over about 28 pt at every edge, so the background
  behind the view shows through (Figma map card; PM 2026-10-23). The cards and buttons over the map do
  not fade. Taps on the faded edge still reach the map.

Fixed:

- `ProximiMapView` without `.background` shows its spinner in the middle of the view while the venue
  loads, not at the leading edge (Nagarro, 2026-10-23).

### 1.11.0 (2026-10-23)

No change for host apps' code.

Changed:

- `open(.museumMap)` shows the [Explore Museum](#explore-museum) map of the PM's screens (2026-10-23):
  "Explore Museum" with the back button, "Level N" and a new floor changer, the galleries in the level
  colour, the Spaces, Highlights and Amenities lists and a card for a picked place. It has no position
  dot, no route, no search and no gallery legend.

Added:

- `VenuePlace.includedAmenityIDs` and `isHighlight` (internal): the "Highlight" amenity in
  `included_amenities`.

### 1.10.0 (2026-10-23)

Breaking:

- SDK 6.0.0-beta.64 and Map 6.0.0-beta.51. A host app that depends on these packages moves to the
  same versions. The SDK adds `BlueiotBindingSignal.privacyZone(since:)` and
  `ProximiioDiagnostics.NoPositionReason.privacyZone`, the map `PositionStage.privacyZone`: a `switch`
  over them without `default` adds the case.
- New `TrackingHealth.privacyZone`. A `switch` over `TrackingHealth` without `default` adds the case.

Added:

- [Privacy zones](#privacy-zones): `ProximiMap` turns on `withholdsPositionsInPrivacyZones` and passes
  the wristband binding's `private` signal to the SDK (`setPositioningSourcePrivate(since:)`). The map
  holds a grey dot at the last fix before the zone.
- `trackingChanged(.privacyZone)` while the visitor is in a privacy zone, instead of `lostPlace` or
  `stoppedResponding`.

### 1.9.0 (2026-10-22)

No change for host apps' code. SDK 6.0.0-beta.63 and Map 6.0.0-beta.50, as in 1.8.0.

Added:

- `GADSettings.geofenceExitDelay` (default 5 s): the time outside an entered geofence or privacy zone
  before the SDK reports the exit. `ProximiMap` sets it in the SDK's configuration
  (`ProximiioConfiguration.geofenceExitDelay`). `ProximiMapView` runs on the host app's SDK and does
  not change it.

Changed:

- `ProximiMap`: a geofence exit comes 5 s after the position left the geofence, not 3 s (the SDK
  default in 1.8.0).

### 1.8.0 (2026-10-22)

Breaking:

- SDK 6.0.0-beta.63 and Map 6.0.0-beta.50. A host app that depends on these packages moves to the
  same versions. [MIGRATION.md](MIGRATION.md) lists the changes since SDK 6.0.0-beta.58 and Map
  6.0.0-beta.43.

Changed:

- The screens follow `Proximiio.venueDataChanges()`. The package no longer downloads the venue's
  features every 300 s and when the app returns to the foreground. The SDK's audit sync brings the
  changes (`ProximiioConfiguration.syncInterval`, 300 s by default).
  `GADSettings.venueDataRefreshInterval` is deprecated and has no effect.
- After a change of features the open journey routes its legs again
  (`JourneyNavigator.routeNetworkChanged()`). A stop whose POI changed takes the new title,
  position, floor and gallery on the open screen (`replace(_:)`), not only when the screen closes.
- `ProximiMapView` hands every change of the binding to the navigator's `update(to:)`. A stop the
  host app removes leaves the open screen; the screen no longer starts again and `onNavigator` is
  not called again. The navigator keeps a detour and the steps it has already made.

From SDK 6.0.0-beta.61 to beta.63 and Map 6.0.0-beta.46 to beta.50, without a change in this package:

- A geofence or privacy-zone exit comes `ProximiioConfiguration.geofenceExitDelay` (3 s by default)
  after the position left it. A position back inside within the delay emits nothing.
  `geofenceExited` comes later, and `enteredGeofenceIds` keeps the geofence until then. With
  `GADSettings.outOfOrderDwell` above 0 an artwork the visitor crosses counts as inside up to 3 s
  longer. `geofenceExitDelay = 0` restores the exit at the first position outside.
- A venue feature whose coordinates are not in degrees is not drawn. Map 6.0.0-beta.45 ended the app
  on such a feature when it framed the venue. The GAD venue data had four lift outlines in
  projected metres from 2026-10-20 to 2026-10-22.
- `loadRouteNetwork()` sends `If-None-Match`; unchanged pages answer 304 and nothing is downloaded.
- The map opens on the style the SDK stored, without waiting for the network. The SDK checks the
  service once per run, and the open map draws a changed style.
- The first launch on SDK 6.0.0-beta.61 replays the audit feed once: `syncEvents()` reports every
  record in it.
- `journeys()` returns every journey, not the 100 most recently edited.

### 1.7.0 (2026-10-21)

No change for host apps' code. SDK 6.0.0-beta.60 and Map 6.0.0-beta.45, as in 1.6.0.

Added:

- `ProximiMapView`'s `onNavigator`: the `JourneyNavigator` that draws the journey. The host app reads
  its `events` and sets `onCue` itself. See [The navigator](#the-navigator).
- `ProximiJourney.init(kind:journey:)`: a `ProximiJourney` from a map library `Journey`.
- [MIGRATION.md](MIGRATION.md): moving from `ProximiioMapView` and an own `JourneyNavigator` on SDK
  6.0.0-beta.58 and Map 6.0.0-beta.43 to `ProximiMapView`.

### 1.6.0 (2026-10-19)

No change for host apps' code. Fixes from the GAD field test of 2026-10-19 in the DCT test area.

Added:

- `GADSettings.galleryFirstMarginMeters` (50 m).

Changed:

- The arrival at an artwork and out of order are checked on every fix. Before, they were checked only
  when the map updated its guidance, which it does only on a leg with a route: on a leg without a route
  a visitor inside an artwork's geofence was not marked.
- A geofence that the SDK counts the visitor inside (`Proximiio.enteredGeofenceIds`) counts as inside.
  The SDK leaves a geofence only beyond 1.2 × its radius, and its events do not repeat a geofence
  entered before the journey opened. A journey opened inside the first artwork's geofence now marks the
  arrival.
- Gallery first: a leg ends at the artwork when its gallery has no route from the visitor, or when the
  artwork lies on another floor or more than `galleryFirstMarginMeters` outside the gallery's geofence.
- The arrival, out of order, gallery first and "Resume your Journey" change the journey one after
  another. Before, an order proposed before an artwork visited out of order was marked could make it
  active again for a moment.

### 1.5.1 (2026-10-19)

Documentation only: the README describes `.sessionLost` in "Wristband" (since 1.4.0), the gallery first
route in "ProximiJourney" and the amenity marker in the `amenitySelected` event (since 1.5.0).

### 1.5.0 (2026-10-19)

No change for host apps' code.

Added:

- Gallery first in personalised journeys (PM, Monday "Navigation to a gallery"): a leg to an artwork
  in another gallery ends at the gallery's POI, with the gallery filled and a red label on the map;
  the first fix inside the gallery routes the leg to the artwork. See "Gallery first".
- An amenity picked in the menu of the journey map or the museum map gets the red marker with its
  white icon. On the visitor's floor the map shows the visitor and the amenity; on another floor it
  shows the amenity's floor around the amenity (PM, Monday "When selecting an amenity from the menu,
  zoom to location"). `GADSettings.amenityFramingMinimumMeters`, 40 m.
- "AR" and audio badges on the stop card.

Changed:

- The badges also read `metadata.augmented_reality` and `metadata.audio` with the value
  `"enabled"`, the keys of the GAD venue data.
- The stop card names the gallery of the next artwork only while the leg ends at that gallery. The
  gallery comes from the artwork's `gallery_id`, not from the gallery outline that holds the artwork.

### 1.4.2 (2026-10-19)

- `FieldLog` time stamps have the date: `2026-10-19T12:52:10.123Z` instead of `12:52:10.123Z`.
  `FieldLog.timeStamp` is their format.
- `FieldLog` no longer writes the SDK's geofence events during a visit. The Proximi GAD app writes every
  geofence and privacy zone event itself.
- `ProximiMap.sdk` is `@_spi(GADApp)`: the Proximi GAD app logs the SDK's events from it.

### 1.4.1 (2026-10-19)

No change for host apps. `ProximiMap.wristbandBindingStates()` is `@_spi(GADApp)`: the Proximi GAD app
reads the relay signal of the wristband from it for a test notification.

### 1.4.0 (2026-10-19)

Breaking:

- SDK 6.0.0-beta.60 and Map 6.0.0-beta.45. A host app that depends on these packages moves to the
  same versions.

Changed:

- A lift, staircase or escalator is drawn on the floors in its `properties.levels` only, the floors the
  SDK router connects it to since 6.0.0-beta.60. Its own floor is used only when `levels` is missing,
  empty or unreadable. 1.3.0 also drew it on its own floor: in the GAD data lift 9f411e5a and stairs
  488d5bd3 (level 0, `levels` [1, 2, 3, 4]) showed on level 0.

From SDK 6.0.0-beta.60 and Map 6.0.0-beta.45, without a change in this package:

- A level changer with `properties.levels` connects exactly those floors. Routes in a venue whose
  changers carry `levels` can change. A place without a route shows "No route from here." on the
  museum map; a journey stop without a route has no route line.
- A ride over several floors is one level change. The map draws one floor-change marker for it and
  nothing on the floors in between.
- A wristband session that the relay-api gives no verdict on ends with `.sessionLost`, where the SDK
  used to bind again. `ProximiMap.wristband` becomes `.notConnected(notice:)` with "The connection to
  your wristband was lost. Connect it again." The visitor scans the wristband again.

### 1.3.0 (2026-10-16)

`ProximiMapView` is a UI component: the host app moves the journey on (2026-10-16: Nagarro handles
visits, prompts, the bottom bar and the background itself).

Added:

- `ProximiMapView.Options`: `.bottomBar`, `.background`, `.prompts`, `.progress`, `.liveActivity`,
  `.all`. See "ProximiMapView".
- The open screen applies a change of the journey binding in place (visited, skipped, pending again,
  added, moved). 1.2.0 started the screen again.
- A journey without stops, or without a stop on the map, shows the map alone. 1.2.0 showed "None of
  these artworks is on the museum map."
- `ProximiMapEvent.positionUncertain(ProximiStop)` and `stopPlaceDeleted(ProximiStop)`.
- `onClose` of `ProximiMapView` is optional (default `nil`): without it there is no Back.

Changed:

- `ProximiMapView` has none of the options by default: no bottom bar, no background, no prompts, no
  journey logic, no Live Activity. 1.2.0 had all of them; `options: .all` gives the 1.2.0 behaviour.
- Without `.progress` the view writes nothing to the journey binding; the host app marks stops visited
  and skipped. A swipe in the list reports `skipRequested` only.
- The package posts no "next stop nearby" notification. `ProximiMapEvent.stopNearby` is unchanged; the
  Proximi GAD app posts the notification itself.

Not breaking for Nagarro's app: the public API is source compatible, and the changed defaults concern
only the `ProximiMapView` of 1.2.0, which no host app had integrated. The notification change concerns
hosts of `ProximiMap`; only the Proximi GAD app is one.

### 1.2.0 (2026-10-16)

Added:

- `ProximiMapView`: the journey screen on the host app's SDK, with the journey in a binding (Nagarro,
  2026-10-16: "one UI component for the map view … that plugs into our existing SDK session and event
  setup"). See "ProximiMapView".
- `ProximiJourney`: the journey and its progress for `ProximiMapView`.

Fixed:

- The journey screen starts its journey once. Before, its start ran again when the screen appeared
  again after a full-screen cover over it closed.

Not breaking. `ProximiMap` is unchanged.

### 1.1.0 (2026-10-16)

Added:

- Venue data changes while the app runs: the features are downloaded every 300 s in the foreground
  and when the app returns to the foreground; routes, screens and the stored journey follow. See
  "Venue data changes".
- `GADSettings.venueDataRefreshInterval` (default 300 s; 0 turns the downloads off).

Changed:

- The stored journey drops a stop whose POI was deleted and moves a stop whose POI moved. Before, it
  kept the stop as it was when the journey was planned.
- Journey ready → "Start the Journey" starts the stored journey, not the one shown when the screen
  opened.

Not breaking. One download of `GET /v7/geo/features` is about 90 KB compressed (450 KB of JSON, GAD data of 2026-10-16).

### 1.0.1 (2026-10-16)

Fixed (documentation only):

- `artworkReached` arrives `artworkAdvanceDelay` after the arrival, when the stop is done.
- `artworkVisitedOutOfOrder` orders the stops ahead again in a personalised journey only.
- Back asks first only on a journey in progress; the button is "Leave the tour".
- "Delete journey" asks "Delete this journey" first.
- `postsGeofenceNotifications`: geofences with a name only; the "next stop" notification does not
  depend on it.
- On a floor without positioning only the position check against artwork geofences stops.
- The museum map sends only `opened` and `closed`.

### 1.0.0 (2026-10-16)

One entry point, `ProximiMap`, replaces the screens and services of 0.15.0 (Nagarro, 2026-10-16: "a
single exposed wrapper component that encapsulates all internal UI components and logic"). From
1.0.0 a minor or patch version does not break the public API.

Breaking:

- The dependency rule is "Up to Next Major Version" from `1.0.0`.
- These are no longer public; `ProximiMap` does what they did:

  | 0.15.0 | 1.0.0 |
  |---|---|
  | `VenueService.start(configuration:binding:)`, `WristbandSession(configuration:)` + `run()` | `ProximiMap(configuration:)` + `start()` |
  | `venue.sdk` | `ProximiMapEvent` (for example `geofenceEntered`, `artworkReached`). The host app does not use the SDK. |
  | `WristbandSession.connect(code:)`, `end()`, `state`, `endNotice`, `WristbandCopy.message(for:)` | `connectWristband(code:)`, `endVisit()`, `wristband`, `error.localizedDescription` |
  | `MuseumMapScreen`, `VisitView`, `JourneyReadyView`, `VisitPlanPicker`, `ManageJourneySheet` | `.proximiMap(_:)` and `open(.museumMap)`, `.journey`, `.journeyReady`, `.planJourney`, `.manageJourney` |
  | `VisitPlan.journey(poiIDs:places:)`, `VisitStore`, `VisitMeta` | `setJourney(JourneyPlan)`, `deleteJourney()`, `journey` |
  | `.onVisitEvent { VisitEvent }` | `for await event in map.events { ProximiMapEvent }` |
  | `.routeAccessibility(_:)` | `map.routeAccessibility` |
  | `GeofenceNotifier` | `GADSettings.postsGeofenceNotifications` (default `true`) |
  | `DebugLaunch.current.run(with:wristband:)` | `start()` reads the launch arguments in Debug builds. |
  | `VenuePlace`, `Gallery`, `VisitMeta`, `WristbandPairing`, `WristbandPairingView`, the design system (`Palette`, `TextStyle`, button styles, `GADFonts`) | Not for host apps. |

- `ProximiMapEvent` payloads are package types (`ProximiStop`, `ProximiGeofence`) instead of the map
  library's `JourneyStop` and `JourneyEvent`.

Added:

- `ProximiMap`: `start()`, `status`, `connectWristband(code:)`, `endVisit()`, `wristband`,
  `setJourney(_:)`, `deleteJourney()`, `journey`, `open(_:)`, `close()`, `screen`, `events`,
  `isAtMuseum`, `isLocationDenied`, `routeAccessibility`.
- `.proximiMap(_:)` presents the screens and sheets; one at a time, the next after the dismissal of the
  previous.
- Journeys by artwork collection id (`remote_id`) or POI id (`JourneyPlan.artworks`).
- `ProximiMapEvent.geofenceEntered` and `geofenceExited` for every geofence, with or without a journey.
- `nextStop`, `detourEnded`, `offRoute`, `backOnRoute` and `journeyFinished` events from the journey
  navigator.
- Manage journey sends `craftNewJourneyRequested` and, for a curated tour, `curatedTourChangeRequested`.
- `GADConfiguration(apiBaseURL:applicationToken:relayAPIBaseURL:relayAPIAppToken:settings:)` with a URL;
  the host app needs no SDK import.
- `GADSettings.postsGeofenceNotifications`.

- `isAtMuseum` and `arrivedAtMuseum`, moved from the Proximi GAD app. A phone fix counts within 400 m of
  any place of the venue. The app compared it with the mean of all places, which for the two GAD venues
  11 km apart is near neither.

### 0.15.0 (2026-10-15)

Breaking:

- SDK 6.0.0-beta.59 and Map 6.0.0-beta.44. A host app that depends on these packages moves to the
  same versions.
- The SDK's `BlueiotBindingError` has the cases `swapBandsApart`, `swapAtReception` and
  `signingUnavailable(retryAfter:)`. A `switch` over `BlueiotBindingError` without `default` needs the
  cases.
- The App Store privacy details declare Device ID for App Functionality as well as Analytics (see
  "Privacy").

Added:

- `WristbandCopy.message(for:)` has text for the three new binding errors: a refused swap to a new
  wristband ("Hold your current wristband next to the new one and scan again.", "Your wristband isn't
  reachable. Please swap it at the reception desk.") and the relay-api's signing outage ("The
  museum’s server is busy. Try again in a moment.").

Removed:

- The clear map background from 0.4.1. Map 6.0.0-beta.44 draws a clear background by default.

### 0.14.0 (2026-10-15)

Breaking:

- New `VisitEvent.floorWithoutPositioningEntered(level:)` and `floorWithoutPositioningLeft(level:)`. A
  `switch` over `VisitEvent` without `default` needs the cases.

Added:

- Floors without positioning (see the section): the lift or stairs view at the lift or stairs, then
  the map of that floor with the rest of the route, on the journey map and the museum map.
  `GADSettings.levelsWithoutPositioning` ([0]), `levelChangerReachedMeters` (5 m),
  `levelChangeViewSeconds` (5 s) and `floorWithoutPositioningMaximumSeconds` (1800 s).

Fixed:

- An amenity button picks the nearest place in the venue of the nearest one, then prefers the
  visitor's level. From level 1 of the Guggenheim the café button chose the DCT office café, on level 1
  but 11 km away, over the Guggenheim café on level 0.

### 0.13.0 (2026-10-15)

Breaking:

- `VisitView(venue:journey:kind:onClose:)` takes no `wristband`. Remove the argument.
- `wristbandConnectionScreen(_:)` is removed: `VisitView` no longer offers "Connect a wristband".
  Remove the modifier.
- New `VisitEvent.trackingChanged(TrackingHealth)`. A `switch` over `VisitEvent` without `default`
  needs the case.

Removed:

- The tracking alerts "We've lost your place" and "Your wristband has stopped responding", and the
  "Your wristband is no longer connected" sheet with its route to the Welcome Desk. The host app
  handles the wristband states (PM 2026-10-15).
- The level change animation over the map. The map still moves to the visitor's floor.

Added:

- `VisitEvent.trackingChanged(TrackingHealth)`: `tracking`, `lostPlace` after
  `GADSettings.trackingLostAfter`, `stoppedResponding` after `trackingStoppedAfter`.
- `.small(selected:strength:)`: the glass strength of `SmallButtonStyle`, `.light` by default.

Changed:

- Gallery headers in the journey list show the title of the POI whose `remote_id` is the artwork's
  `gallery_id` ("G403 Weaving"), not the name of the gallery geofence.
- The stop card and the instruction name the floor where a ride in one staircase or lift ends ("Take
  the stairs to level 4"). The SDK router splits a ride into one level change per floor, and the card
  named the first one ("level 3").
- Lifts, staircases and escalators show on their floor and on every floor in their `levels`, on the
  journey map and the museum map. The route's next one stays red.
- The amenity menu buttons use the frosted glass.

Fixed:

- An artwork with several geofences of the same `remote_id` is reached in any of them. Each DCT test
  artwork shares its `remote_id` with the Guggenheim artwork, and only the first geofence counted, so
  a visitor in the DCT geofence did not reach "DCT Mother/Earth", at the start of a journey or out of
  order.

### 0.12.0 (2026-10-15)

Added:

- `VenuePlace.galleryID`: the artwork's `metadata.gallery_id`.

Changed:

- Gallery headers in the journey list come from the artwork's `gallery_id`, named by the gallery
  geofence with that `remote_id`; else the gallery outline the stop lies in; else its level ("Level 4").

Fixed:

- The journey list is one flat list. After the journey was ordered again it showed rows of the older
  order (two rows numbered 25).

### 0.11.0 (2026-10-15)

Breaking:

- `VisitEvent.stopChosen` and `VisitEvent.galleryChosen` are removed. Remove these cases from a
  `switch`.
- `GADSettings.nearbyGalleryMeters` is removed.

Added:

- `GADSettings.liftRideDwell` (3 s) and `liftExitFixes` (2).

Changed:

- While the next stop is on another floor, the card names the route's next level change ("Take the
  stairs to level 3"), and the map marks that lift or stairs in red.
- The lift animation takes its floor from the route only when the route uses that lift.
- The amenity detour marker shows the amenity's icon.
- "Change your route?" is a card on the map with "Go here" and "Close", not a bottom sheet.
- A visit closes after its "Journey Complete", exit or wristband sheet is dismissed.

Removed:

- "Which one are you in?" and "Pick my stop manually".

### 0.10.0 (2026-10-14)

Added:

- `GADSettings`: every time and distance of the screens. `GADConfiguration(…, settings:)`, default
  `.standard`, and `VenueService.settings`.

### 0.9.2 (2026-10-14)

Changed:

- Map amenities of a kind the design draws (restrooms, café, help desk, prayer room, shop, stairs,
  elevator) use the design's 30 pt markers.

### 0.9.1 (2026-10-14)

Fixed:

- The journey list scrolls when a drag starts on a row (iOS 18 and later).

### 0.9.0 (2026-10-14)

Added:

- `JourneyKind.keepsOrder`.

Changed:

- A curated tour keeps the curators' order.

### 0.8.0 (2026-10-14)

Breaking:

- New `VisitEvent.accessibleRoutesChanged(Bool)`. A `switch` over `VisitEvent` without `default`
  needs the case.

Added:

- The accessible routes button on both maps, `RouteAccessibility.accessible` and
  `RouteAccessibility.accessibleRoutesKey`.
- Artist and AR and audio badges in the journey list from `metadata` (`VenuePlace.artist`, `hasAR`,
  `hasAudio`).

Removed:

- The tour colour background of curated tours (0.7.0).

### 0.7.0 (2026-10-14)

Added:

- `JourneyKind` and `VisitView(kind:)`, default `.personalised`; `VisitMeta.kind`.

Changed:

- Curated tours go straight to the artwork, list no galleries and have no skip.
- After an artwork visited out of order, the leg to the next stop starts from the visitor.

### 0.6.0 (2026-10-14)

Added:

- `RouteAccessibility` and `routeAccessibility(_:)`: avoid stairs, escalators, revolving doors and
  inaccessible paths.

### 0.5.0 (2026-10-14)

Breaking:

- SDK 6.0.0-beta.58 and Map 6.0.0-beta.43. A host app that depends on these packages moves to the
  same versions.

Changed:

- Geofence events are sent as they happen. See "Privacy".

### 0.4.1 (2026-10-14)

Changed:

- `VenueService.start` caches the map style.
- The map is clear instead of black until MapLibre draws its first frame.

### 0.4.0 (2026-10-14)

Breaking:

- The package is in this repository, not in `proximiio/guggenheim-ios`. Change the package URL.
- `DebugLaunch.openScreen` is removed.

### 0.1.0–0.3.0

Tags of `proximiio/guggenheim-ios`.
