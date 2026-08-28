import Foundation

struct MapboxNavigationError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Mapbox Directions provider. Talks to the public Directions REST API directly — no SDK
/// dependency — which is exactly what the Android provider does once its reflective SDK
/// probe finds nothing, so both platforms behave identically out of the box.
final class MapboxNavigationProvider: NavigationProvider {

    private let tag = "MapboxNavigationProvider"
    // Mapbox Directions has no public motorcycle profile. Use automotive routing with
    // motorcycle-sized constraints as OpenDash's default motorcycle mode.
    private let routeProfile = "mapbox/driving"
    private let maxHeightMeters = "1.5"
    private let maxWidthMeters = "0.9"
    private let maxWeightTons = "0.4"
    private let alleyBias = "0.25"

    private var callback: ((NavigationProgress) -> Void)?
    private var guidanceTask: Task<Void, Never>?
    private var activeRoute: DashRoute?

    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    deinit { guidanceTask?.cancel() }

    func requestRoute(
        originLat: Double,
        originLng: Double,
        destinationLat: Double,
        destinationLng: Double
    ) async throws -> DashRoute {
        try ensureEnabled()
        let token = AppConfig.mapboxAccessToken
        guard !token.isEmpty else {
            throw MapboxNavigationError(message: "MAPBOX_ACCESS_TOKEN is missing")
        }
        guard let url = URL(string: directionsURL(
            originLat: originLat, originLng: originLng,
            destinationLat: destinationLat, destinationLng: destinationLng,
            token: token
        )) else {
            throw MapboxNavigationError(message: "Could not build the Mapbox Directions URL")
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue("OpenDash/\(AppConfig.versionName) MapboxPrimary", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await session.data(for: request)
        return try parseDirectionsRoute(data)
    }

    func startGuidance(route: DashRoute) {
        guard (try? ensureEnabled()) != nil else { return }
        activeRoute = route
        guidanceTask?.cancel()
        let startMs = SyncRepository.nowMs()
        guidanceTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let elapsed = Double(SyncRepository.nowMs() - startMs) / 1000.0
                self.callback?(self.progress(from: route, elapsedSeconds: elapsed))
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    func stopGuidance() {
        guidanceTask?.cancel()
        guidanceTask = nil
        activeRoute = nil
    }

    func observeProgress(_ callback: @escaping (NavigationProgress) -> Void) {
        self.callback = callback
    }

    private func ensureEnabled() throws {
        guard AppConfig.useMapboxNavigation else {
            throw MapboxNavigationError(
                message: "Mapbox navigation is disabled for this build. Set OD_USE_MAPBOX_NAVIGATION=YES."
            )
        }
    }

    func directionsURL(
        originLat: Double,
        originLng: Double,
        destinationLat: Double,
        destinationLng: Double,
        token: String
    ) -> String {
        let encodedToken = token.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? token
        return "https://api.mapbox.com/directions/v5/\(routeProfile)/"
            + "\(originLng),\(originLat);\(destinationLng),\(destinationLat)"
            + "?alternatives=true"
            + "&geometries=polyline"
            + "&overview=full"
            + "&steps=true"
            + "&voice_units=metric"
            + "&max_height=\(maxHeightMeters)"
            + "&max_width=\(maxWidthMeters)"
            + "&max_weight=\(maxWeightTons)"
            + "&alley_bias=\(alleyBias)"
            + "&access_token=\(encodedToken)"
    }

    func parseDirectionsRoute(_ data: Data) throws -> DashRoute {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw MapboxNavigationError(message: "Mapbox route response was not JSON")
        }
        guard let routes = root["routes"] as? [[String: Any]] else {
            throw MapboxNavigationError(message: "Mapbox route response has no routes")
        }
        guard let route = routes.first else {
            throw MapboxNavigationError(message: "Mapbox returned no routes")
        }
        guard let encoded = route["geometry"] as? String else {
            throw MapboxNavigationError(message: "Mapbox route geometry is empty")
        }
        let geometry = PolylineCodec.decode(encoded)
        guard geometry.count >= 2 else {
            throw MapboxNavigationError(message: "Mapbox route geometry is empty")
        }
        let cumulative = cumulativeMeters(geometry)
        let uuid = (route["uuid"] as? String) ?? ""
        return DashRoute(
            routeId: uuid.isEmpty ? UUID().uuidString : uuid,
            geometry: geometry,
            totalDistanceMeters: (route["distance"] as? Double) ?? (cumulative.last ?? 0),
            totalDurationSeconds: (route["duration"] as? Double) ?? 0,
            maneuvers: parseManeuvers(route, geometry: geometry, cumulative: cumulative)
        )
    }

    private func parseManeuvers(
        _ route: [String: Any],
        geometry: [GeoPoint],
        cumulative: [Double]
    ) -> [DashManeuver] {
        guard let legs = route["legs"] as? [[String: Any]] else { return [] }
        var out: [DashManeuver] = []
        for leg in legs {
            guard let steps = leg["steps"] as? [[String: Any]] else { continue }
            for step in steps {
                guard let maneuver = step["maneuver"] as? [String: Any],
                      let location = maneuver["location"] as? [Double], location.count >= 2
                else { continue }
                let type = maneuver["type"] as? String
                let rawModifier = maneuver["modifier"] as? String
                let modifier = (rawModifier?.isEmpty ?? true) ? nil : rawModifier
                let point = GeoPoint(location[1], location[0])
                let rawName = (step["name"] as? String) ?? ""
                let roadName = rawName.isEmpty ? "road" : rawName
                let rawInstruction = (maneuver["instruction"] as? String) ?? ""
                out.append(
                    DashManeuver(
                        instruction: rawInstruction.isEmpty
                            ? instruction(for: type, modifier: modifier, roadName: roadName)
                            : rawInstruction,
                        roadName: roadName,
                        distanceFromStartMeters: Router.nearestCumulative(point, geometry, cumulative),
                        type: MapboxManeuverMapper.toDashType(type: type, modifier: modifier),
                        modifier: modifier,
                        locationLat: point.lat,
                        locationLng: point.lng
                    )
                )
            }
        }
        return out
    }

    func progress(from route: DashRoute, elapsedSeconds: Double) -> NavigationProgress {
        let fraction = route.totalDurationSeconds > 0
            ? min(max(elapsedSeconds / route.totalDurationSeconds, 0), 1)
            : 0
        let traveled = route.totalDistanceMeters * fraction
        let next = route.maneuvers.first { $0.distanceFromStartMeters >= traveled }
        let remainingSeconds = max(0, route.totalDurationSeconds - elapsedSeconds)
        return NavigationProgress(
            routeId: route.routeId,
            nextManeuver: next,
            distanceToNextManeuverMeters: next.map { max(0, $0.distanceFromStartMeters - traveled) } ?? 0,
            remainingDistanceMeters: max(0, route.totalDistanceMeters - traveled),
            remainingDurationSeconds: remainingSeconds,
            etaEpochMillis: SyncRepository.nowMs() + Int64(remainingSeconds * 1000),
            offRoute: false
        )
    }

    private func cumulativeMeters(_ geometry: [GeoPoint]) -> [Double] {
        var cumulative = [Double](repeating: 0, count: geometry.count)
        guard geometry.count > 1 else { return cumulative }
        for index in 1..<geometry.count {
            cumulative[index] = cumulative[index - 1] + GeoPoint.distMeters(geometry[index - 1], geometry[index])
        }
        return cumulative
    }

    private func instruction(for type: String?, modifier: String?, roadName: String) -> String {
        switch MapboxManeuverMapper.toDashType(type: type, modifier: modifier) {
        case .depart: return "Head out on \(roadName)"
        case .arrive: return "Arrive at destination"
        case .turnLeft: return "Turn left onto \(roadName)"
        case .turnRight: return "Turn right onto \(roadName)"
        case .slightLeft: return "Slight left onto \(roadName)"
        case .slightRight: return "Slight right onto \(roadName)"
        case .sharpLeft: return "Sharp left onto \(roadName)"
        case .sharpRight: return "Sharp right onto \(roadName)"
        case .uTurn: return "Make a U-turn"
        case .roundabout: return "At the roundabout, continue onto \(roadName)"
        case .merge: return "Merge onto \(roadName)"
        case .fork: return "Keep toward \(roadName)"
        case .straight, .unknown: return "Continue on \(roadName)"
        }
    }
}
