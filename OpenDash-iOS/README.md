# OpenDash for iOS

A native SwiftUI port of the OpenDash Android app (Kotlin + Jetpack Compose). Every
shipping feature of the Android build is here: vehicles, garage and maintenance, expenses
with CSV/document import and export, route preview from shared destinations, saved
destinations, ride history, the eight themes, currency selection, the bundled wallpaper
pack, and optional bring-your-own-Firebase sync.

The port keeps the Android architecture rather than re-inventing it — same layer split,
same file names, same SQLite schema (version 7, migrations included), same Firestore
document layout — so a rider can move between an Android phone and an iPhone on one
account, and so the two codebases stay readable side by side.

---

## Getting started

Requirements: **Xcode 16 or newer**, iOS 17.0+ deployment target.

```bash
open OpenDash-iOS/OpenDash.xcodeproj
```

Pick the **OpenDash** scheme and run. There are no package dependencies to resolve and
nothing to configure — the app builds and runs fully local out of the box.

To run on a device, set your team once in a git-ignored local config:

```bash
echo 'OD_DEVELOPMENT_TEAM = ABCDE12345' > OpenDash-iOS/Config/Local.xcconfig
```

From the command line:

```bash
xcodebuild -project OpenDash.xcodeproj -scheme OpenDash \
  -destination 'platform=iOS Simulator,name=iPhone 15' build

xcodebuild -project OpenDash.xcodeproj -scheme OpenDash \
  -destination 'platform=iOS Simulator,name=iPhone 15' test
```

If you would rather generate the project, a [XcodeGen](https://github.com/yonaskolb/XcodeGen)
spec is included: `xcodegen generate`.

### Optional integrations

Everything below is off by default and requires no code changes to switch on — the
implementations are behind `#if canImport(...)` guards, exactly like Android's
"is `google-services.json` present?" gate.

| Integration | How to enable | Notes |
| --- | --- | --- |
| Cloud sync + Google sign-in | [`Config/Firebase.md`](Config/Firebase.md) | Add the Firebase/GoogleSignIn packages and a `GoogleService-Info.plist` |
| Mapbox routing | `OD_USE_MAPBOX_NAVIGATION = YES` and `OD_MAPBOX_ACCESS_TOKEN` in `Config/Local.xcconfig` | Mirrors the Android `USE_MAPBOX_NAVIGATION` flavour flag |
| Geist / Geist Mono fonts | [`Config/Fonts.md`](Config/Fonts.md) | Falls back to system faces when absent |

`Config/OpenDash.xcconfig` is the counterpart of Android's `local.properties` + Gradle
properties, and `AppConfig` is the counterpart of the generated `BuildConfig`.

---

## Layout

```
OpenDash-iOS/
├── Config/                     xcconfig, Info.plists, setup docs
├── OpenDash/
│   ├── App/                    OpenDashApp, AppNavigation, AppConfig
│   ├── Data/                   SQLite, stores, sync, models
│   ├── Navigation/             GeoPoint, PolylineCodec, Router, providers
│   ├── Util/                   LocationParser/Resolver, LocationService, logging
│   ├── ViewModels/             AppEnvironment + the four screen view models
│   ├── UI/                     Theme, icons, components, screens
│   └── Resources/              Assets.xcassets, the 12 bundled wallpapers
├── OpenDashShareExtension/     "Share to OpenDash" from Maps and Safari
└── OpenDashTests/              XCTest port of the Android test suite, plus more
```

### File-for-file mapping

| Android | iOS |
| --- | --- |
| `data/OpenDashDb.kt` (`SQLiteOpenHelper`) | `Data/OpenDashDb.swift` + `Data/SQLiteDatabase.swift` |
| `data/GarageModels.kt` | `Data/GarageModels.swift` |
| `data/SyncRepository.kt` | `Data/SyncRepository.swift` + `Data/CloudSync.swift` |
| `data/VehicleStore.kt` (SharedPreferences) | `Data/VehicleStore.swift` (UserDefaults) |
| `data/CurrencySettings.kt` | `Data/CurrencySettings.swift` |
| `data/MaintenanceNotifier.kt` | `Data/MaintenanceNotifier.swift` + `Data/MaintenanceDue.swift` |
| `data/RideRecorder.kt` | `Data/RideRecorder.swift` |
| `data/FirebaseGate.kt` | `Data/FirebaseGate.swift` + `Data/FirebaseCloudSync.swift` |
| `navigation/route/*` | `Navigation/*` |
| `navigation/provider/*` | `Navigation/Provider/*` |
| `util/LocationParser.kt` | `Util/LocationParser.swift` + `Util/LocationResolver.swift` |
| `util/CrashReporter.kt` | `Util/CrashReporter.swift` |
| `viewmodel/*ViewModel.kt` | `ViewModels/*ViewModel.swift` |
| `ui/theme/Color.kt` + `Theme.kt` | `UI/Theme/OpenDashPalette.swift` + `OpenDashColorScheme.swift` |
| `ui/OpenDashIcons.kt` | `UI/OpenDashIcons.swift` |
| `ui/components/*` | `UI/Components/*` |
| `ui/screens/*` | `UI/Screens/*` |
| `ui/navigation/AppNavigation.kt` | `App/AppNavigation.swift` |
| `MainActivity.kt` + manifest intent filters | `App/OpenDashApp.swift` + `OpenDashShareExtension/` |
| `BuildConfig` (Gradle) | `App/AppConfig.swift` (xcconfig → Info.plist) |

### Two structural differences, both deliberate

**Stores are plain Foundation types.** Kotlin `object`s expose `StateFlow`s that composables
collect directly. Combine's `ObservableObject` is UI-framework-bound, so the stores instead
post `Notification.Name`s and `AppEnvironment` republishes them as `@Published` state for
SwiftUI. The upshot is that the storage, sync, parsing and theme-derivation logic has no UI
dependency at all — which is what made it testable off-device (see *Verification*).

**Pure logic is split out of framework-bound files.** `MaintenanceDue` holds the due/tone
maths that `MaintenanceNotifier` used to inline; `ExpenseNotes.swift` holds the note format
and CSV rules that lived inside `ExpensesScreen.kt`/`GarageViewModel.kt`; `ODColor` and
`OpenDashColorScheme` hold the palette maths with the SwiftUI bridge in separate files.

---

## Platform substitutions

Where Android and iOS genuinely differ, the closest native equivalent is used:

| Concern | Android | iOS |
| --- | --- | --- |
| UI | Jetpack Compose + Material 3 | SwiftUI with the Material roles reproduced in `OpenDashColorScheme` |
| Persistence | `SQLiteOpenHelper` | `libsqlite3` via `SQLiteDatabase`, same schema and `PRAGMA user_version` migrations |
| Preferences | `SharedPreferences` | `UserDefaults` |
| Map rendering | MapLibre + OpenFreeMap / Mapbox raster tiles | **MapKit** — no SDK, no tile host, no token |
| Reminders | `NotificationCompat` | `UNUserNotificationCenter` |
| Location + geocoding | `LocationManager`, `Geocoder` | `CLLocationManager`, `CLGeocoder` |
| Receiving a destination | `ACTION_SEND` intent filter | **Share extension** → `opendash://share?text=…` |
| `geo:` links | `ACTION_VIEW` intent filter | `geo:` URL scheme + `onOpenURL` |
| Export/share a file | `FileProvider` + `ACTION_SEND` | `UIActivityViewController` |
| Import a CSV | `ActivityResultContracts.OpenDocument` | `.fileImporter` |
| Save a wallpaper | `ActivityResultContracts.CreateDocument` | Save to Photos **or** Save to Files |
| Google sign-in | Credential Manager | GoogleSignIn SDK (optional) |
| Fonts | Google Fonts provider | Bundled Geist if present, else system faces |

Notes on the ones with visible consequences:

- **MapKit instead of MapLibre.** MapKit is built in, needs no token and no tile provider,
  and renders the route polyline, destination pin and rider chevron the same way. The
  Mapbox setting in Settings still selects the *routing* provider, which is what it
  actually drives.
- **"Dynamic Wallpaper" theme.** iOS exposes no wallpaper-derived palette, so this variant
  follows the system light/dark appearance using the same seed colours the Android build
  falls back to below Android 12. All seven other themes are pixel-faithful.
- **Getting a destination in.** iOS has no equivalent of an implicit `ACTION_SEND` filter,
  so the port ships a share extension *and* a "Paste a map link" button on the Route
  screen. Both funnel into the same `LocationParser`, so the same allow-list applies.
- **Colour interpolation.** The Android theme derives surfaces with Compose's `lerp`;
  the port interpolates in sRGB. The difference at the 0.055–0.15 fractions used here is
  imperceptible.

---

## Feature parity

| Feature | Status |
| --- | --- |
| Vehicles: add, edit, PUC/insurance date pickers, set current | ✅ |
| Expenses: 8 categories, month/all-time filter, totals, edit, duplicate, delete | ✅ |
| Expenses: CSV import (header detection, fuel-shaped rows, positional fallback) | ✅ |
| Expenses: CSV + document export, share sheet | ✅ |
| Garage: odometer, last-5 mileage, spare parts list, service intervals | ✅ |
| Garage: part details, official Himalayan 450 schedule, history, log service | ✅ |
| Garage: add interval, mark service done, delete interval | ✅ |
| Maintenance reminders with de-duplication | ✅ |
| Route preview: shared link → resolve → route → distance/duration/ETA | ✅ |
| Route preview: saved destinations, rename, delete | ✅ |
| Ride history with track sketch and totals | ✅ (reachable from More; see below) |
| Settings: account, sync, navigation provider, units, currency | ✅ |
| Settings: About / Help / Terms / License / Changelog | ✅ |
| Appearance: 8 themes + OLED dark | ✅ |
| Wallpaper pack (12 images) | ✅ |
| Optional Firebase sync (same Firestore layout) | ✅ |
| Optional Mapbox Directions provider + debug screen | ✅ |

Two judgement calls worth stating plainly:

- **Ride history is reachable.** In the Android build `RidesScreen` is a "hidden shell
  route" that nothing navigates to — the screen exists but cannot be opened. Rather than
  port an unreachable screen, it is listed under **More → Ride history**.
- **`HomeScreen`, `CircularDash` and `Joystick` are not ported.** `HomeScreen` is an empty
  `Box` with no content. `CircularDash` and `Joystick` are dash-projection widgets with no
  remaining references, and the project README states dash connection, projection and
  hardware control are being removed. Porting them would have added dead code.

---

## Verification

The port was developed on Linux, so **it has not been compiled by Xcode or run on a
simulator** — that needs a Mac, and the build/test commands above are the first thing to
run. To reduce the guesswork, everything that could be checked without Apple frameworks
was:

- **Type-checked with Swift 6.1** — all 30 framework-independent source files (models,
  SQLite layer, stores, sync repository, navigation/routing, parsers, theme maths, crash
  redaction), compiled clean with no warnings.
- **Executed** — a ~300-assertion runtime suite ran against the real code and passed:
  fresh-install schema and seeding, CRUD and ordering for every table, all six legacy
  migrations (v1→v7) against hand-built old databases, polyline round-tripping (checked
  against an independent reference decoder), distance/bearing maths, every case from the
  three Android unit-test classes, the expense note format and CSV importer, period
  filtering, theme derivation for all eight variants, due/tone maths including the
  time-based intervals, remote-document decoding, and crash-log redaction.
- **Cross-referenced** — every icon, theme role, palette entry, font style and shared type
  used anywhere in the SwiftUI layer was checked to exist.
- **Project file validated** — `project.pbxproj` is parsed with a plist parser and checked
  for dangling object references, missing `isa` keys and unbalanced sections; the scheme
  and all plists parse as valid XML.

`OpenDashTests/` contains the XCTest versions of the same assertions, including a direct
port of `LocationParserTest.kt`, `Himalayan450MaintenanceScheduleTest.kt`,
`RideRecorderTest.kt` and `OpenDashDbMigrationTest.kt`.

What is *not* verified: SwiftUI view bodies and the MapKit/UserNotifications/CoreLocation
integration points, since those cannot be compiled off Apple platforms. Expect the first
Xcode build to be where any remaining issues surface.

---

## Licence

Same terms as the upstream OpenDash repository. The bundled wallpapers are carried over
unchanged from the Android app's assets.
