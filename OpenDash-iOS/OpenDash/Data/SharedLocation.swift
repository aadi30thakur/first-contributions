import Foundation

struct SharedLocation: Hashable {
    var name: String
    var lat: Double?
    var lng: Double?
    var url: String?
    var needsExpansion: Bool = false
}

/// A destination the rider saved to navigate to again. Persisted in SQLite.
struct SavedLocation: Identifiable, Hashable {
    var id: Int64 = 0
    var name: String
    var lat: Double
    var lng: Double
    var note: String = ""
    var createdMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    /// Stable cross-device id (Firestore doc id).
    var sid: String = ""
}

// MARK: - Store change notifications
//
// The Android build exposes `StateFlow`s from Kotlin `object`s. Foundation has no
// direct equivalent that also compiles off-Apple platforms, so the core stores post
// these notifications and the SwiftUI layer (`AppEnvironment`) republishes them as
// `@Published` properties.
extension Notification.Name {
    static let openDashVehiclesChanged = Notification.Name("opendash.vehicles.changed")
    static let openDashCurrencyChanged = Notification.Name("opendash.currency.changed")
    static let openDashThemeChanged = Notification.Name("opendash.theme.changed")
    static let openDashMapboxSettingsChanged = Notification.Name("opendash.mapbox.changed")
    /// Bumped on every local OR remote data change so view models reload.
    static let openDashDataChanged = Notification.Name("opendash.data.changed")
    static let openDashAuthChanged = Notification.Name("opendash.auth.changed")
    /// Posted when a destination arrives from the share extension, a `geo:` link or a paste.
    static let openDashSharedTextReceived = Notification.Name("opendash.sharedtext.received")
}
