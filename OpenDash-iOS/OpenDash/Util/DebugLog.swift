import Foundation

/// Debug-only logging, matching the Android `DebugLog` object: messages are built lazily
/// and dropped entirely in release builds so route URLs, coordinates and account ids never
/// reach a shipped log.
enum DebugLog {
    #if DEBUG
    static let isEnabled = true
    #else
    static let isEnabled = false
    #endif

    static func d(_ tag: String, _ message: () -> String) { emit("D", tag, message) }
    static func i(_ tag: String, _ message: () -> String) { emit("I", tag, message) }
    static func w(_ tag: String, _ message: () -> String) { emit("W", tag, message) }

    static func e(_ tag: String, _ message: () -> String, error: Error? = nil) {
        guard isEnabled else { return }
        if let error {
            print("E/\(tag): \(message()) — \(error)")
        } else {
            print("E/\(tag): \(message())")
        }
    }

    private static func emit(_ level: String, _ tag: String, _ message: () -> String) {
        guard isEnabled else { return }
        print("\(level)/\(tag): \(message())")
    }
}
