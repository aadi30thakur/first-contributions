import SwiftUI

/// The four bottom tabs. `Route`, `Rides` and `Home` exist as pushed/presented destinations
/// rather than tabs, mirroring the Android shell where they are "hidden shell routes".
enum ShellTab: Hashable {
    case vehicles, expenses, garage, more
}

enum ShellRoute: Hashable {
    case route
    case mapboxDebug
}

struct AppNavigation: View {
    @Environment(\.odTheme) private var theme

    @ObservedObject var authViewModel: AuthViewModel
    @ObservedObject var routeViewModel: RouteViewModel
    @ObservedObject var garageViewModel: GarageViewModel
    @ObservedObject var ridesViewModel: RidesViewModel

    @State private var showingLogin = true
    @State private var selectedTab: ShellTab = .vehicles
    @State private var vehiclesPath: [ShellRoute] = []
    @State private var morePath: [ShellRoute] = []

    var body: some View {
        Group {
            if showingLogin {
                LoginScreen(
                    authViewModel: authViewModel,
                    onSignedIn: { showingLogin = false },
                    onSkip: { showingLogin = false }
                )
            } else {
                shell
            }
        }
        .onChange(of: routeViewModel.state.pendingNavigate) { _, pending in
            guard pending else { return }
            openRoutePreview()
        }
        .onAppear {
            if routeViewModel.state.pendingNavigate { openRoutePreview() }
        }
    }

    private var shell: some View {
        TabView(selection: $selectedTab) {
            NavigationStack(path: $vehiclesPath) {
                VehiclesScreen()
                    .navigationDestination(for: ShellRoute.self) { destination in
                        destinationView(destination)
                    }
            }
            .tabItem { Label("Vehicles", systemImage: OpenDashIcons.motor) }
            .tag(ShellTab.vehicles)

            NavigationStack {
                ExpensesScreen(vm: garageViewModel)
            }
            .tabItem { Label("Expenses", systemImage: OpenDashIcons.chart) }
            .tag(ShellTab.expenses)

            NavigationStack {
                GarageScreen(vm: garageViewModel)
            }
            .tabItem { Label("Garage", systemImage: OpenDashIcons.wrench) }
            .tag(ShellTab.garage)

            NavigationStack(path: $morePath) {
                SettingsScreen(
                    authViewModel: authViewModel,
                    ridesViewModel: ridesViewModel,
                    onSignedOut: {
                        morePath.removeAll()
                        vehiclesPath.removeAll()
                        selectedTab = .vehicles
                        showingLogin = true
                    },
                    onOpenMapboxDebug: { morePath.append(.mapboxDebug) }
                )
                .navigationDestination(for: ShellRoute.self) { destination in
                    destinationView(destination)
                }
            }
            .tabItem { Label("More", systemImage: OpenDashIcons.gear) }
            .tag(ShellTab.more)
        }
        .tint(Color(theme.primary))
    }

    @ViewBuilder
    private func destinationView(_ destination: ShellRoute) -> some View {
        switch destination {
        case .route:
            RouteScreen(routeViewModel: routeViewModel, onBack: closeRoutePreview)
                .toolbar(.hidden, for: .navigationBar)
        case .mapboxDebug:
            MapboxNavigationDebugScreen(
                originLat: nil,
                originLng: nil,
                onBack: { morePath.removeLast() }
            )
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    /// Android navigates to the Route destination whenever a share arrives; the iOS shell
    /// pushes it onto the Vehicles tab so the tab bar stays put, same as the Compose shell.
    private func openRoutePreview() {
        showingLogin = false
        selectedTab = .vehicles
        if vehiclesPath.last != .route {
            vehiclesPath.append(.route)
        }
        routeViewModel.onNavigated()
    }

    private func closeRoutePreview() {
        if vehiclesPath.last == .route { vehiclesPath.removeLast() }
    }
}
