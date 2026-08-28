import Combine
import Foundation

struct AuthState: Equatable {
    var isSignedIn: Bool = false
    var loading: Bool = false
    var error: String?
    var email: String?
    var displayName: String?
    var uid: String?
    /// False when no cloud backend is configured for this build.
    var syncAvailable: Bool = true
    var syncActive: Bool = false
    var syncStatus: String = "Local only"
}

@MainActor
final class AuthViewModel: ObservableObject {

    @Published private(set) var state: AuthState

    private let sync: SyncRepository
    private let auth: CloudAuth
    private let googleSignIn: GoogleSignInService
    private let observers = ObserverBag()

    private let firebaseConfigured: Bool
    private let googleSignInConfigured: Bool

    init(
        sync: SyncRepository = .shared,
        auth: CloudAuth? = nil,
        googleSignIn: GoogleSignInService = .shared
    ) {
        self.sync = sync
        let resolvedAuth = auth ?? FirebaseGate.makeCloudAuth()
        self.auth = resolvedAuth
        self.googleSignIn = googleSignIn
        firebaseConfigured = resolvedAuth.isConfigured
        googleSignInConfigured = FirebaseGate.canUseGoogleSignIn

        let status: String
        if !resolvedAuth.isConfigured {
            status = "Add GoogleService-Info.plist to enable cloud sync"
        } else if !FirebaseGate.canUseGoogleSignIn {
            status = "Add OD_GOOGLE_IOS_CLIENT_ID to enable Google sign-in"
        } else {
            status = "Ready to sync"
        }
        state = AuthState(syncAvailable: FirebaseGate.canUseGoogleSignIn, syncStatus: status)

        observers.keep(
            resolvedAuth.addStateListener { [weak self] user in
                Task { @MainActor in self?.apply(user: user) }
            }
        )
        apply(user: resolvedAuth.currentUser)
    }

    /// Presents the Google sign-in sheet and exchanges the resulting token for a session.
    /// Mirrors the Android Credential Manager flow.
    func signInWithGoogle() async {
        guard googleSignInConfigured else {
            state.loading = false
            state.error = "Google sign-in is not configured for this build"
            state.syncAvailable = googleSignInConfigured
            state.syncActive = false
            return
        }
        state.loading = true
        state.error = nil
        state.syncStatus = "Signing in..."
        do {
            let tokens = try await googleSignIn.presentSignIn()
            try await auth.signInWithGoogle(idToken: tokens.idToken, accessToken: tokens.accessToken)
            sync.async {
                self.sync.startSync()
                self.sync.pushProfileSettings()
            }
            state.loading = false
            state.error = nil
            state.syncStatus = "Sync active"
        } catch {
            state.loading = false
            state.error = error.localizedDescription
            state.syncStatus = "Sign-in failed"
            CrashReporter.recordNonFatal(source: "auth", reason: "google_sign_in_failed", error: error)
        }
    }

    func syncNow() {
        guard firebaseConfigured, auth.currentUser != nil else {
            state.error = "Sign in to sync OpenDash data"
            return
        }
        state.loading = true
        state.error = nil
        state.syncStatus = "Syncing..."
        sync.async {
            self.sync.pushProfileSettings()
            self.sync.startSync()
            Task { @MainActor in
                self.state.loading = false
                self.state.syncStatus = "Sync active"
            }
        }
    }

    func signOut() {
        sync.stopSync()
        auth.signOut()
        googleSignIn.signOut()
        CrashReporter.setUser(uid: nil, email: nil)
        state.isSignedIn = false
        state.loading = false
        state.error = nil
        state.email = nil
        state.displayName = nil
        state.uid = nil
        state.syncActive = false
        if googleSignInConfigured { state.syncStatus = "Signed out" }
    }

    private func apply(user: CloudUser?) {
        guard let user else {
            CrashReporter.setUser(uid: nil, email: nil)
            state.isSignedIn = false
            state.loading = false
            state.email = nil
            state.displayName = nil
            state.uid = nil
            state.syncActive = false
            state.syncAvailable = googleSignInConfigured
            if googleSignInConfigured { state.syncStatus = "Ready to sync" }
            return
        }
        CrashReporter.setUser(uid: user.uid, email: user.email)
        sync.async { self.sync.startSync() }
        state.isSignedIn = true
        state.loading = false
        state.error = nil
        state.email = user.email
        state.displayName = user.displayName
        state.uid = user.uid
        state.syncAvailable = googleSignInConfigured
        state.syncActive = true
        state.syncStatus = "Sync active"
    }
}
