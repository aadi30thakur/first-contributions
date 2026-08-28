import SwiftUI

@main
struct OpenDashApp: App {

    @StateObject private var appEnvironment = AppEnvironment()
    @StateObject private var authViewModel = AuthViewModel()
    @StateObject private var routeViewModel = RouteViewModel()
    @StateObject private var garageViewModel = GarageViewModel()
    @StateObject private var ridesViewModel = RidesViewModel()

    init() {
        // Cloud sync is optional and bring-your-own-project; this is a no-op without a
        // GoogleService-Info.plist, exactly as the Android build is without google-services.json.
        FirebaseGate.configureIfPossible()
        CrashReporter.initialize()
        VehicleStore.shared.initialize()
        MaintenanceNotifier.requestAuthorizationIfNeeded()

        // Maintenance reminders on app open (fires even if the Garage screen is never opened).
        let repo = SyncRepository.shared
        repo.async {
            MaintenanceNotifier.check(items: repo.maintenanceItems(), odometer: repo.odometer())
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView(
                authViewModel: authViewModel,
                routeViewModel: routeViewModel,
                garageViewModel: garageViewModel,
                ridesViewModel: ridesViewModel
            )
            .environmentObject(appEnvironment)
            .onOpenURL(perform: handle(url:))
        }
    }

    /// Handles the three inbound URL shapes:
    /// - `geo:12.97,77.59` links, the direct counterpart of the Android `geo` intent filter
    /// - `opendash://share?text=…` from the share extension (Android's `ACTION_SEND`)
    /// - the Google sign-in OAuth callback, when that SDK is linked
    private func handle(url: URL) {
        if GoogleSignInService.shared.handle(url: url) { return }

        let scheme = url.scheme?.lowercased()
        if scheme == "geo" {
            routeViewModel.handleSharedText(url.absoluteString)
            return
        }
        if scheme == AppConfig.appURLScheme {
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            if let text = components?.queryItems?.first(where: { $0.name == "text" })?.value, !text.isEmpty {
                routeViewModel.handleSharedText(text)
            }
            return
        }
        // A shared https map link opened directly.
        routeViewModel.handleSharedText(url.absoluteString)
    }
}

private struct RootView: View {
    @EnvironmentObject private var app: AppEnvironment
    @Environment(\.colorScheme) private var systemColorScheme

    @ObservedObject var authViewModel: AuthViewModel
    @ObservedObject var routeViewModel: RouteViewModel
    @ObservedObject var garageViewModel: GarageViewModel
    @ObservedObject var ridesViewModel: RidesViewModel

    var body: some View {
        // Only the two system-following variants consult `systemColorScheme`, and those are
        // exactly the ones that leave `preferredColorScheme` unset — so setting the scheme
        // below can never feed back into the value read here.
        let theme = app.colorScheme(systemDark: systemColorScheme == .dark)
        ZStack {
            Color(theme.background).ignoresSafeArea()
            AppNavigation(
                authViewModel: authViewModel,
                routeViewModel: routeViewModel,
                garageViewModel: garageViewModel,
                ridesViewModel: ridesViewModel
            )
        }
        .environment(\.odTheme, theme)
        .preferredColorScheme(preferredColorScheme)
    }

    /// Custom palettes pin light/dark so system chrome (keyboards, sheets, the tab bar)
    /// matches them. The system-following variants return nil and let iOS decide.
    private var preferredColorScheme: ColorScheme? {
        if app.oledDark { return .dark }
        if app.variant.followsSystemAppearance { return nil }
        return OpenDashColorScheme.from(variant: app.variant).isDark ? .dark : .light
    }
}
