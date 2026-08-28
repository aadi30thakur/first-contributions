import SwiftUI

struct RidesScreen: View {
    @Environment(\.odTheme) private var theme
    @ObservedObject var ridesViewModel: RidesViewModel
    var onBack: (() -> Void)?

    @State private var ridePendingDelete: Ride?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenHeader(title: "Ride history", eyebrow: "Telemetry", onBack: onBack)

                if ridesViewModel.rides.isEmpty {
                    EmptyRides()
                } else {
                    RideTotals(rides: ridesViewModel.rides)
                    Spacer().frame(height: 14)
                    ForEach(ridesViewModel.rides) { ride in
                        RideCard(ride: ride) { ridePendingDelete = ride }
                        Spacer().frame(height: 12)
                    }
                }
            }
            .padding(18)
            .padding(.bottom, 24)
        }
        .background(Color(theme.background))
        .alert(
            "Delete ride?",
            isPresented: Binding(
                get: { ridePendingDelete != nil },
                set: { if !$0 { ridePendingDelete = nil } }
            ),
            presenting: ridePendingDelete
        ) { ride in
            Button("Delete", role: .destructive) {
                ridesViewModel.deleteRide(ride)
                ridePendingDelete = nil
            }
            Button("Cancel", role: .cancel) { ridePendingDelete = nil }
        } message: { _ in
            Text("This removes the saved ride from this device.")
        }
    }
}

private struct RideTotals: View {
    let rides: [Ride]

    var body: some View {
        let totalKm = rides.reduce(0) { $0 + $1.distanceKm }
        let totalSec = rides.reduce(0) { $0 + $1.durationSec }
        OpenDashCard(padding: 18) {
            HStack {
                Stat(value: "\(rides.count)", label: "rides")
                Spacer()
                Stat(value: String(format: "%.0f", totalKm), label: "km total")
                Spacer()
                Stat(value: formatRideDuration(totalSec), label: "time")
            }
            .frame(maxWidth: .infinity)
        }
    }
}

private struct Stat: View {
    @Environment(\.odTheme) private var theme
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 0) {
            Text(value)
                .font(ODFont.sans(22, .bold))
                .foregroundStyle(Color(theme.primary))
            Text(label)
                .font(ODFont.sans(12))
                .foregroundStyle(Color(theme.onSurfaceVariant))
        }
    }
}

private struct RideCard: View {
    @Environment(\.odTheme) private var theme
    let ride: Ride
    let onDelete: () -> Void

    private var track: [GeoPoint] {
        ride.trackPolyline.isEmpty ? [] : PolylineCodec.decode(ride.trackPolyline)
    }

    var body: some View {
        OpenDashCard(padding: 16) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    ZStack {
                        if track.count >= 2 {
                            TrackSketch(points: track).padding(8)
                        } else {
                            ODIconView(icon: .symbol(OpenDashIcons.route), size: 22)
                                .foregroundStyle(Color(theme.onSurfaceVariant))
                        }
                    }
                    .frame(width: 64, height: 64)
                    .background(Color(theme.surfaceContainerHighest))
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

                    Spacer().frame(width: 14)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(formatRideDate(ride.startMs))
                            .font(ODFont.sans(15, .semibold))
                            .foregroundStyle(Color(theme.onSurface))
                        Text("\(formatRideTime(ride.startMs)) – \(formatRideTime(ride.endMs))")
                            .font(ODFont.sans(12))
                            .foregroundStyle(Color(theme.onSurfaceVariant))
                    }
                    Spacer(minLength: 8)
                    Text(String(format: "%.1f km", ride.distanceKm))
                        .font(ODFont.sans(18, .bold))
                        .foregroundStyle(Color(theme.primary))
                }

                Spacer().frame(height: 12)
                HStack {
                    MiniStat(value: formatRideDuration(ride.durationSec), label: "duration")
                    Spacer()
                    MiniStat(value: String(format: "%.0f km/h", ride.avgSpeedKmh), label: "avg")
                    Spacer()
                    MiniStat(value: String(format: "%.0f km/h", ride.maxSpeedKmh), label: "max")
                    Spacer()
                    Button(action: onDelete) {
                        ODIconView(icon: .symbol(OpenDashIcons.close), size: 16)
                            .foregroundStyle(Color(theme.onSurfaceVariant))
                            .frame(width: 34, height: 34)
                            .background(Color(theme.surfaceContainerHighest))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Delete ride")
                }
            }
        }
    }
}

private struct MiniStat: View {
    @Environment(\.odTheme) private var theme
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value)
                .font(ODFont.sans(14, .semibold))
                .foregroundStyle(Color(theme.onSurface))
            Text(label)
                .font(ODFont.sans(11))
                .foregroundStyle(Color(theme.onSurfaceVariant))
        }
    }
}

/// Square-ish sketch of the recorded track, as drawn by the Android `Canvas` version.
private struct TrackSketch: View {
    @Environment(\.odTheme) private var theme
    let points: [GeoPoint]

    var body: some View {
        Canvas { context, size in
            guard points.count >= 2 else { return }
            let minLat = points.map(\.lat).min() ?? 0
            let maxLat = points.map(\.lat).max() ?? 0
            let minLng = points.map(\.lng).min() ?? 0
            let maxLng = points.map(\.lng).max() ?? 0
            let span = max(max(maxLat - minLat, 1e-6), max(maxLng - minLng, 1e-6))

            func project(_ point: GeoPoint) -> CGPoint {
                CGPoint(
                    x: (point.lng - minLng) / span * size.width,
                    y: size.height - (point.lat - minLat) / span * size.height
                )
            }

            var path = Path()
            for (index, point) in points.enumerated() {
                let projected = project(point)
                if index == 0 { path.move(to: projected) } else { path.addLine(to: projected) }
            }
            context.stroke(
                path,
                with: .color(Color(theme.primary)),
                style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
            )

            // start (neutral) + end (accent) dots
            let start = project(points[0])
            let end = project(points[points.count - 1])
            context.fill(
                Path(ellipseIn: CGRect(x: start.x - 2.5, y: start.y - 2.5, width: 5, height: 5)),
                with: .color(Color(theme.onSurface))
            )
            context.fill(
                Path(ellipseIn: CGRect(x: end.x - 2.5, y: end.y - 2.5, width: 5, height: 5)),
                with: .color(Color(theme.primary))
            )
        }
    }
}

private struct EmptyRides: View {
    @Environment(\.odTheme) private var theme

    var body: some View {
        OpenDashCard(padding: 28) {
            VStack(spacing: 0) {
                ODIconView(icon: .symbol(OpenDashIcons.route), size: 26)
                    .foregroundStyle(Color(theme.onSurfaceVariant))
                    .frame(width: 56, height: 56)
                    .background(Color(theme.surfaceContainerHighest))
                    .clipShape(Circle())
                Spacer().frame(height: 14)
                Text("No rides recorded yet")
                    .font(ODFont.sans(15, .semibold))
                    .foregroundStyle(Color(theme.onSurface))
                Spacer().frame(height: 6)
                Text("Ride history will appear here when rides are recorded by app-only features.")
                    .font(ODFont.sans(13))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color(theme.onSurfaceVariant))
                    .padding(.horizontal, 8)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

func formatRideDate(_ ms: Int64) -> String {
    let formatter = DateFormatter()
    formatter.locale = .current
    formatter.dateFormat = "EEE, d MMM yyyy"
    return formatter.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
}

func formatRideTime(_ ms: Int64) -> String {
    let formatter = DateFormatter()
    formatter.locale = .current
    formatter.dateFormat = "HH:mm"
    return formatter.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
}

func formatRideDuration(_ seconds: Int64) -> String {
    let hours = seconds / 3600
    let minutes = (seconds % 3600) / 60
    return hours > 0 ? "\(hours)h \(minutes)m" : "\(minutes)m"
}
