# Optional cloud sync and Google sign-in

OpenDash is local-first. Everything works with **no** backend: vehicles, garage,
maintenance, expenses, saved destinations, route preview, wallpapers and themes all run
against the on-device SQLite database.

This mirrors the Android build, where Firebase is bring-your-own-project and the app builds
and runs fully local when `google-services.json` is absent.

## What the code does without Firebase

`FirebaseGate` selects `NoopCloudSync` / `NoopCloudAuth`, so every mirror, listener and
sign-in call is a no-op. The Settings screen shows "Local only" and hides the sign-in
button. Nothing needs to be commented out and no package needs to be linked.

## Turning sync on

1. Create a Firebase project and register an iOS app with the bundle id you build with
   (`OD_BUNDLE_ID`, default `com.opendash.app`).
2. Download `GoogleService-Info.plist` and drop it into `OpenDash/` (it is git-ignored).
   Xcode's synchronised group picks it up automatically.
3. In Xcode, **File → Add Package Dependencies…** and add
   `https://github.com/firebase/firebase-ios-sdk`, selecting these products for the
   **OpenDash** target:
   - `FirebaseAuth`
   - `FirebaseFirestore`
   - `FirebaseCrashlytics` (optional — only if you also set `OD_CRASHLYTICS_ENABLED = YES`)
4. For Google sign-in, also add `https://github.com/google/GoogleSignIn-iOS`
   (product `GoogleSignIn`), then set in `Config/Local.xcconfig`:

   ```
   OD_GOOGLE_IOS_CLIENT_ID = 1234567890-abcdef.apps.googleusercontent.com
   OD_GOOGLE_WEB_CLIENT_ID = 1234567890-webclient.apps.googleusercontent.com
   OD_GOOGLE_REVERSED_CLIENT_ID = com.googleusercontent.apps.1234567890-abcdef
   ```

   The reversed client id becomes the OAuth callback URL scheme, and is read straight out
   of the `GoogleService-Info.plist` key `REVERSED_CLIENT_ID`.

The `#if canImport(...)` guards in `FirebaseCloudSync.swift`, `FirebaseGate.swift`,
`GoogleSignInService.swift` and `CrashReporter.swift` compile the real implementations in
as soon as those packages are present — there is no other switch to flip.

## Firestore layout

Identical to the Android build, so the same account syncs between an Android phone and an
iPhone:

```
users/{uid}/fuel/{sid}          dateMs, litres, cost, odometerKm, location, vehicleId
users/{uid}/maintenance/{sid}   name, iconKey, intervalKm, lastDoneOdoKm, lastDoneDateMs, vehicleId
users/{uid}/expenses/{sid}      dateMs, category, amount, note, vehicleId
users/{uid}/saved/{sid}         name, lat, lng, note, createdMs
users/{uid}/rides/{sid}         startMs, endMs, distanceMeters, durationSec, avgSpeedMps,
                                maxSpeedMps, track, startLat, startLng, endLat, endLng
users/{uid}/state/bike-{vid}    odometerKm, vehicleId
users/{uid}/settings/vehicles   activeVehicleId, updatedMs, vehicles[]
```
