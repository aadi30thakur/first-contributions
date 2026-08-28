import Foundation

#if canImport(UIKit)
import UIKit
#endif
#if canImport(GoogleSignIn)
import GoogleSignIn
#endif

struct GoogleSignInTokens {
    let idToken: String
    let accessToken: String?
}

struct GoogleSignInUnavailable: LocalizedError {
    let reason: String
    var errorDescription: String? { reason }
}

/// The iOS counterpart of Android's Credential Manager `GetSignInWithGoogleOption` flow.
///
/// Compiles to a clear "not configured" error unless the GoogleSignIn SPM package is linked
/// and `OD_GOOGLE_IOS_CLIENT_ID` is set, so the base app builds with no dependencies.
@MainActor
final class GoogleSignInService {

    static let shared = GoogleSignInService()

    func presentSignIn() async throws -> GoogleSignInTokens {
        #if canImport(GoogleSignIn) && canImport(UIKit)
        let clientID = AppConfig.googleIOSClientID
        guard !clientID.isEmpty else {
            throw GoogleSignInUnavailable(reason: "Google sign-in is not configured for this build")
        }
        guard let presenter = Self.topViewController() else {
            throw GoogleSignInUnavailable(reason: "No window is available to present sign-in")
        }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(
            clientID: clientID,
            serverClientID: AppConfig.googleWebClientID.isEmpty ? nil : AppConfig.googleWebClientID
        )
        let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
        guard let idToken = result.user.idToken?.tokenString else {
            throw GoogleSignInUnavailable(reason: "Google sign-in returned no ID token")
        }
        return GoogleSignInTokens(idToken: idToken, accessToken: result.user.accessToken.tokenString)
        #else
        throw GoogleSignInUnavailable(reason: "Google sign-in is not configured for this build")
        #endif
    }

    func signOut() {
        #if canImport(GoogleSignIn)
        GIDSignIn.sharedInstance.signOut()
        #endif
    }

    /// Forwards the OAuth callback URL. Wired from `OpenDashApp.onOpenURL`.
    @discardableResult
    func handle(url: URL) -> Bool {
        #if canImport(GoogleSignIn)
        return GIDSignIn.sharedInstance.handle(url)
        #else
        return false
        #endif
    }

    #if canImport(UIKit)
    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
            ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var controller = scene?.windows.first(where: \.isKeyWindow)?.rootViewController
            ?? scene?.windows.first?.rootViewController
        while let presented = controller?.presentedViewController {
            controller = presented
        }
        return controller
    }
    #endif
}
