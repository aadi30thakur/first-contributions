import Foundation

/// Mirrors the Android `MapboxNavigationSettings` object, including the migration from the
/// legacy `experimental_navigation` preference domain.
final class MapboxNavigationSettings: @unchecked Sendable {
    static let shared = MapboxNavigationSettings()

    private static let key = "mapbox_navigation.mapbox_navigation_enabled"
    private static let legacyKey = "experimental_navigation.mapbox_navigation_enabled"

    private let defaults: UserDefaults
    private let lock = NSLock()
    private var _enabled = false
    private var initialized = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var mapboxNavigationEnabled: Bool {
        lock.lock(); defer { lock.unlock() }
        return _enabled
    }

    func initialize() {
        lock.lock()
        guard !initialized else { lock.unlock(); return }
        let legacyDefault = defaults.object(forKey: Self.legacyKey) as? Bool ?? true
        let stored = defaults.object(forKey: Self.key) as? Bool ?? legacyDefault
        _enabled = AppConfig.useMapboxNavigation && stored
        initialized = true
        lock.unlock()
    }

    func setMapboxNavigationEnabled(_ enabled: Bool) {
        guard AppConfig.useMapboxNavigation else { return }
        defaults.set(enabled, forKey: Self.key)
        lock.lock()
        _enabled = enabled
        lock.unlock()
        NotificationCenter.default.post(name: .openDashMapboxSettingsChanged, object: nil)
    }

    /// True only when the build enables Mapbox, the rider left it on, and a token is present.
    func isMapboxNavigationEnabled() -> Bool {
        AppConfig.useMapboxNavigation && mapboxNavigationEnabled && !AppConfig.mapboxAccessToken.isEmpty
    }
}
