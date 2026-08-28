import MapKit
import SwiftUI

/// In-app map.
///
/// The Android build renders MapLibre with OpenFreeMap (or Mapbox raster) tiles. iOS ships
/// MapKit, which needs no tile provider, no token and no third-party SDK, so that is what
/// OpenDash uses here — the Mapbox setting continues to select the *routing* provider.
///
/// Modes: `fitRoute` frames the whole route; `navMode` tilts/zooms/rotates to heading with a
/// rider chevron; default follows the rider north-up.
struct OpenDashMap: View {
    @Environment(\.odTheme) private var theme

    var riderLat: Double?
    var riderLng: Double?
    var dest: (lat: Double, lng: Double)?
    var routePoints: [GeoPoint] = []
    var fitRoute: Bool = false
    var navMode: Bool = false
    var riderBearing: Double = 0

    @State private var camera: MapCameraPosition = .automatic

    private static let followZoomMeters: Double = 2_500
    private static let navZoomMeters: Double = 350
    private static let navTilt: Double = 30

    private var routeCoordinates: [CLLocationCoordinate2D] {
        routePoints.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lng) }
    }

    var body: some View {
        Map(position: $camera, interactionModes: [.pan, .zoom]) {
            if routeCoordinates.count >= 2 {
                MapPolyline(coordinates: routeCoordinates)
                    .stroke(Color(red: 0.259, green: 0.522, blue: 0.957), lineWidth: 5.5)
            }
            if let dest {
                Annotation("Destination", coordinate: CLLocationCoordinate2D(latitude: dest.lat, longitude: dest.lng)) {
                    DestinationPin()
                }
                .annotationTitles(.hidden)
            }
            if navMode, let riderLat, let riderLng {
                Annotation("Rider", coordinate: CLLocationCoordinate2D(latitude: riderLat, longitude: riderLng)) {
                    RiderChevron().rotationEffect(.degrees(riderBearing))
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
        .onAppear(perform: updateCamera)
        .onChange(of: routePoints.count) { _, _ in updateCamera() }
        .onChange(of: dest?.lat) { _, _ in updateCamera() }
        .onChange(of: riderLat) { _, _ in updateCamera() }
        .onChange(of: navMode) { _, _ in updateCamera() }
    }

    private func updateCamera() {
        if fitRoute, routeCoordinates.count >= 2 {
            withAnimation(.easeInOut(duration: 0.4)) {
                camera = .region(region(fitting: routeCoordinates))
            }
            return
        }
        if let riderLat, let riderLng {
            let center = CLLocationCoordinate2D(latitude: riderLat, longitude: riderLng)
            withAnimation(.easeInOut(duration: 0.6)) {
                camera = .camera(
                    MapCamera(
                        centerCoordinate: center,
                        distance: navMode ? Self.navZoomMeters : Self.followZoomMeters,
                        heading: navMode ? riderBearing : 0,
                        pitch: navMode ? Self.navTilt : 0
                    )
                )
            }
            return
        }
        if let dest {
            let center = CLLocationCoordinate2D(latitude: dest.lat, longitude: dest.lng)
            withAnimation(.easeInOut(duration: 0.4)) {
                camera = .camera(MapCamera(centerCoordinate: center, distance: 20_000, heading: 0, pitch: 0))
            }
        }
    }

    /// Bounding box around every point, with the same generous padding the Android build
    /// passes to `newLatLngBounds(bounds, 110)`.
    private func region(fitting coordinates: [CLLocationCoordinate2D]) -> MKCoordinateRegion {
        let lats = coordinates.map(\.latitude)
        let lngs = coordinates.map(\.longitude)
        guard let minLat = lats.min(), let maxLat = lats.max(),
              let minLng = lngs.min(), let maxLng = lngs.max()
        else {
            return MKCoordinateRegion(
                center: coordinates[0],
                span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
            )
        }
        let center = CLLocationCoordinate2D(
            latitude: (minLat + maxLat) / 2,
            longitude: (minLng + maxLng) / 2
        )
        let span = MKCoordinateSpan(
            latitudeDelta: max((maxLat - minLat) * 1.35, 0.005),
            longitudeDelta: max((maxLng - minLng) * 1.35, 0.005)
        )
        return MKCoordinateRegion(center: center, span: span)
    }
}

/// Blue chevron-in-a-circle, pointing "up" (rotated to heading by the caller).
private struct RiderChevron: View {
    var body: some View {
        ZStack {
            Circle().fill(.white).frame(width: 28, height: 28)
            Circle().fill(Color(red: 0.259, green: 0.522, blue: 0.957)).frame(width: 25, height: 25)
            Image(systemName: "location.north.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
        }
        .shadow(radius: 2)
    }
}

/// Simple red destination pin (white ring + red fill + white centre).
private struct DestinationPin: View {
    var body: some View {
        ZStack {
            Circle().fill(.white).frame(width: 22, height: 22)
            Circle().fill(Color(red: 0.918, green: 0.263, blue: 0.208)).frame(width: 17, height: 17)
            Circle().fill(.white).frame(width: 6, height: 6)
        }
        .shadow(radius: 2)
    }
}
