import SwiftUI

/// Debug surface for the primary navigation provider — the port of the Android
/// `MapboxNavigationDebugScreen`. Only reachable in debug builds with Mapbox enabled.
struct MapboxNavigationDebugScreen: View {
    @Environment(\.odTheme) private var theme

    var originLat: Double?
    var originLng: Double?
    let onBack: () -> Void

    @State private var provider = MapboxNavigationProvider()
    @State private var destinationLat = ""
    @State private var destinationLng = ""
    @State private var progress: NavigationProgress?
    @State private var status = "Idle"
    @State private var route: DashRoute?

    private var canRequest: Bool {
        Double(destinationLat) != nil && Double(destinationLng) != nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ScreenHeader(title: "Mapbox debug", onBack: onBack)

                Text(
                    AppConfig.useMapboxNavigation
                        ? "Primary provider enabled"
                        : "Primary provider disabled"
                )
                .font(ODFont.sans(14))
                .foregroundStyle(Color(theme.onSurfaceVariant))

                TextField("Destination latitude", text: $destinationLat)
                    .keyboardType(.numbersAndPunctuation)
                    .textFieldStyle(.roundedBorder)
                TextField("Destination longitude", text: $destinationLng)
                    .keyboardType(.numbersAndPunctuation)
                    .textFieldStyle(.roundedBorder)

                OpenDashBtn(
                    "Request route",
                    icon: .symbol(OpenDashIcons.route),
                    variant: .primary,
                    size: .md,
                    enabled: canRequest,
                    fillWidth: true
                ) {
                    requestRoute()
                }

                OpenDashBtn(
                    "Start guidance",
                    icon: .symbol(OpenDashIcons.navi),
                    variant: .secondary,
                    size: .md,
                    enabled: route != nil,
                    fillWidth: true
                ) {
                    guard let route else { return }
                    provider.observeProgress { update in
                        Task { @MainActor in progress = update }
                    }
                    provider.startGuidance(route: route)
                    status = "Guidance running"
                }

                OpenDashBtn(
                    "Stop guidance",
                    icon: .symbol(OpenDashIcons.close),
                    variant: .ghost,
                    size: .md,
                    fillWidth: true
                ) {
                    provider.stopGuidance()
                    status = "Stopped"
                }

                OpenDashCard(padding: 14) {
                    Text("Status: \(status)")
                        .font(ODFont.sans(13))
                        .foregroundStyle(Color(theme.onSurface))
                    if let originLat, let originLng {
                        Text(String(format: "Origin: %.5f, %.5f", originLat, originLng))
                            .font(ODFont.mono(12))
                            .foregroundStyle(Color(theme.onSurfaceVariant))
                            .padding(.top, 4)
                    }
                    if let route {
                        Text("Route \(route.routeId)")
                            .font(ODFont.mono(12))
                            .foregroundStyle(Color(theme.onSurfaceVariant))
                            .padding(.top, 4)
                        Text(String(format: "Distance %.0f m · %.0f s", route.totalDistanceMeters, route.totalDurationSeconds))
                            .font(ODFont.mono(12))
                            .foregroundStyle(Color(theme.onSurfaceVariant))
                        Text("\(route.maneuvers.count) maneuvers")
                            .font(ODFont.mono(12))
                            .foregroundStyle(Color(theme.onSurfaceVariant))
                    }
                    if let progress {
                        Text(progress.nextManeuver?.instruction ?? "No next maneuver")
                            .font(ODFont.sans(13, .semibold))
                            .foregroundStyle(Color(theme.onSurface))
                            .padding(.top, 8)
                        Text(String(format: "In %.0f m", progress.distanceToNextManeuverMeters))
                            .font(ODFont.mono(12))
                            .foregroundStyle(Color(theme.onSurfaceVariant))
                        Text(String(format: "Remaining %.0f m", progress.remainingDistanceMeters))
                            .font(ODFont.mono(12))
                            .foregroundStyle(Color(theme.onSurfaceVariant))
                        Text("ETA \(Self.formatEta(progress.etaEpochMillis))")
                            .font(ODFont.mono(12))
                            .foregroundStyle(Color(theme.onSurfaceVariant))
                    }
                }
            }
            .padding(20)
        }
        .background(Color(theme.background))
        .onDisappear { provider.stopGuidance() }
    }

    private func requestRoute() {
        guard let lat = Double(destinationLat), let lng = Double(destinationLng) else { return }
        status = "Requesting…"
        Task {
            do {
                var originLatitude = originLat ?? 0
                var originLongitude = originLng ?? 0
                if originLat == nil || originLng == nil,
                   let fix = await LocationService.shared.currentLocation() {
                    originLatitude = fix.coordinate.latitude
                    originLongitude = fix.coordinate.longitude
                }
                let requested = try await provider.requestRoute(
                    originLat: originLatitude, originLng: originLongitude,
                    destinationLat: lat, destinationLng: lng
                )
                route = requested
                status = "Route ready"
            } catch {
                route = nil
                status = error.localizedDescription
            }
        }
    }

    private static func formatEta(_ millis: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.timeStyle = .short
        return formatter.string(from: Date(timeIntervalSince1970: Double(millis) / 1000))
    }
}
