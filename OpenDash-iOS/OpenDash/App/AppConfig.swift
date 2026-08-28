import Foundation

/// The iOS counterpart of Android's generated `BuildConfig`.
///
/// Values come from `Info.plist` keys, which `Config/OpenDash.xcconfig` fills in from build
/// settings — so a token or client id is configured exactly once, outside source control,
/// the same way `local.properties` / Gradle properties work on Android.
enum AppConfig {

    static var versionName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.3.5"
    }

    static var versionCode: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }

    static var bundleIdentifier: String { Bundle.main.bundleIdentifier ?? "com.opendash.app" }

    #if DEBUG
    static let isDebug = true
    static let buildType = "debug"
    #else
    static let isDebug = false
    static let buildType = "release"
    #endif

    /// OAuth client id for Google sign-in. Blank disables every Google sign-in path,
    /// exactly as a blank `GOOGLE_WEB_CLIENT_ID` does on Android.
    static var googleWebClientID: String { string("ODGoogleWebClientID") }

    /// Reverse-DNS client id GoogleSignIn needs for its URL scheme. Blank when unused.
    static var googleIOSClientID: String { string("ODGoogleIOSClientID") }

    /// Mirrors `USE_MAPBOX_NAVIGATION`: turns the Mapbox provider (and its Settings row) on.
    static var useMapboxNavigation: Bool { bool("ODUseMapboxNavigation") }

    static var mapboxAccessToken: String { string("ODMapboxAccessToken") }

    /// Mirrors `CRASHLYTICS_ENABLED`. Only meaningful when the Firebase SDK is linked.
    static var crashlyticsEnabled: Bool { bool("ODCrashlyticsEnabled") }

    /// Custom URL scheme the share extension uses to hand a destination to the app.
    static let appURLScheme = "opendash"

    // MARK: - Info.plist access

    private static func string(_ key: String) -> String {
        let raw = Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // An unset xcconfig variable expands to the literal "$(NAME)" placeholder.
        return trimmed.hasPrefix("$(") ? "" : trimmed
    }

    private static func bool(_ key: String) -> Bool {
        if let value = Bundle.main.object(forInfoDictionaryKey: key) as? Bool { return value }
        let raw = string(key).lowercased()
        return raw == "yes" || raw == "true" || raw == "1"
    }
}
