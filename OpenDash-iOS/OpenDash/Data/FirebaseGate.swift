import Foundation

#if canImport(FirebaseCore)
import FirebaseCore
#endif

/// Single source of truth for "is cloud sync available?".
///
/// Sync is bring-your-own-project. If the Firebase SDK is not linked, or no
/// `GoogleService-Info.plist` configured an app for this bundle id, every auth/sync path
/// stays disabled and OpenDash remains local-only — the same contract as Android's
/// `FirebaseGate`.
enum FirebaseGate {

    /// Call once at launch. No-op when the SDK is absent or no plist is bundled.
    static func configureIfPossible() {
        #if canImport(FirebaseCore)
        guard FirebaseApp.app() == nil else { return }
        guard Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist") != nil else {
            DebugLog.i("FirebaseGate") { "No GoogleService-Info.plist — running local only" }
            return
        }
        FirebaseApp.configure()
        #endif
    }

    static var isConfigured: Bool {
        #if canImport(FirebaseCore)
        return FirebaseApp.app() != nil
        #else
        return false
        #endif
    }

    static var canUseGoogleSignIn: Bool {
        #if canImport(GoogleSignIn)
        return isConfigured && !AppConfig.googleIOSClientID.isEmpty
        #else
        return false
        #endif
    }

    // MARK: - Backend selection

    static func makeCloudSync() -> CloudSync {
        #if canImport(FirebaseFirestore) && canImport(FirebaseAuth) && canImport(FirebaseCore)
        if isConfigured { return FirebaseCloudSync() }
        #endif
        return NoopCloudSync()
    }

    static func makeCloudAuth() -> CloudAuth {
        #if canImport(FirebaseFirestore) && canImport(FirebaseAuth) && canImport(FirebaseCore)
        if isConfigured { return FirebaseCloudAuth() }
        #endif
        return NoopCloudAuth()
    }
}
