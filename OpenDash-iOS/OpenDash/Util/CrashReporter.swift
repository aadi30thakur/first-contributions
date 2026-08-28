import Foundation

#if canImport(FirebaseCrashlytics)
import FirebaseCrashlytics
#endif

/// Optional crash reporting, with the same redaction rules as the Android `CrashReporter`:
/// coordinates, SSIDs, emails, phone numbers, API keys and IPs never leave the device in a
/// crash key. Every call is a no-op unless Crashlytics is linked AND enabled.
enum CrashReporter {

    private static let maxValueLength = 80
    private static var initialized = false

    static func initialize() {
        guard AppConfig.crashlyticsEnabled else { return }
        #if canImport(FirebaseCrashlytics)
        guard FirebaseGate.isConfigured else { return }
        Crashlytics.crashlytics().setCrashlyticsCollectionEnabled(true)
        initialized = true
        #endif
    }

    static func setKey(_ key: String, _ value: String) {
        guard initialized else { return }
        #if canImport(FirebaseCrashlytics)
        Crashlytics.crashlytics().setCustomValue(sanitizeValue(value), forKey: sanitizeKey(key))
        #endif
    }

    static func setUser(uid: String?, email: String?) {
        guard initialized else { return }
        #if canImport(FirebaseCrashlytics)
        let crashlytics = Crashlytics.crashlytics()
        crashlytics.setUserID(uid ?? "")
        if let email, !email.isEmpty {
            crashlytics.setCustomValue(sanitizeValue(email), forKey: "user_email")
        }
        #endif
    }

    static func recordNonFatal(source: String, reason: String, error: Error? = nil) {
        let safeSource = sanitizeKey(source)
        let safeReason = sanitizeValue(reason)
        DebugLog.w("CrashReporter") { "\(safeSource): \(safeReason)" }
        guard initialized else { return }
        #if canImport(FirebaseCrashlytics)
        let crashlytics = Crashlytics.crashlytics()
        crashlytics.setCustomValue(safeSource, forKey: "source")
        crashlytics.setCustomValue(safeReason, forKey: "reason")
        var info: [String: Any] = [NSLocalizedDescriptionKey: "\(safeSource): \(safeReason)"]
        if let error { info["causeType"] = String(describing: type(of: error)) }
        crashlytics.record(error: NSError(domain: "OpenDash", code: 1, userInfo: info))
        #endif
    }

    static func sanitizeKey(_ raw: String) -> String {
        let lowered = raw.lowercased()
        let replaced = RegexHelper("[^a-z0-9_\\-]").replacingMatches(in: lowered, with: "_")
        let trimmed = replaced.trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        let clipped = String(trimmed.prefix(maxValueLength))
        return clipped.isEmpty ? "event" : clipped
    }

    static func sanitizeValue(_ raw: String) -> String {
        var compact = RegexHelper("[\\r\\n\\t]+").replacingMatches(in: raw, with: " ")
        compact = RegexHelper("SSID matches '[^']+'", options: [.caseInsensitive])
            .replacingMatches(in: compact, with: "SSID matches [redacted]")
        compact = RegexHelper("[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}")
            .replacingMatches(in: compact, with: "[email]")
        compact = RegexHelper("\\+?\\d[\\d .()\\-]{7,}\\d")
            .replacingMatches(in: compact, with: "[number]")
        compact = RegexHelper("AIza[0-9A-Za-z_\\-]{20,}")
            .replacingMatches(in: compact, with: "AIza****")
        compact = RegexHelper("(password|token|secret|key|ssid)=\\S+", options: [.caseInsensitive])
            .replacingMatches(in: compact, with: "$1=[redacted]")
        compact = RegexHelper("\\b(?:\\d{1,3}\\.){3}\\d{1,3}\\b")
            .replacingMatches(in: compact, with: "[ip]")
        compact = compact.trimmingCharacters(in: .whitespacesAndNewlines)
        let clipped = String(compact.prefix(maxValueLength))
        return clipped.isEmpty ? "unspecified" : clipped
    }
}
