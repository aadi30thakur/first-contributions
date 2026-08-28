import Foundation

/// OSRM route preview — the app's default, token-free routing provider.
enum Router {
    private static let tag = "Router"
    private static let base = "https://router.project-osrm.org/route/v1/driving"

    private static var userAgent: String { "OpenDash/\(AppConfig.versionName) route-preview" }

    static func route(from: GeoPoint, to: GeoPoint) async -> Route? {
        let urlString = "\(base)/\(from.lng),\(from.lat);\(to.lng),\(to.lat)"
            + "?overview=full&geometries=polyline&steps=true&annotations=false"
        guard let url = URL(string: urlString) else { return nil }
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 10
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            return parse(data)
        } catch {
            DebugLog.w(tag) { "route() failed: \(error.localizedDescription)" }
            return nil
        }
    }

    static func parse(_ data: Data) -> Route? {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        guard (root["code"] as? String) == "Ok" else { return nil }
        guard let routes = root["routes"] as? [[String: Any]], let first = routes.first else { return nil }
        guard let encoded = first["geometry"] as? String else { return nil }
        let geometry = PolylineCodec.decode(encoded)
        guard geometry.count >= 2 else { return nil }

        var cumulative = [Double](repeating: 0, count: geometry.count)
        for index in 1..<geometry.count {
            cumulative[index] = cumulative[index - 1] + GeoPoint.distMeters(geometry[index - 1], geometry[index])
        }

        var maneuvers: [Maneuver] = []
        if let legs = first["legs"] as? [[String: Any]] {
            for leg in legs {
                guard let steps = leg["steps"] as? [[String: Any]] else { continue }
                for step in steps {
                    guard let raw = step["maneuver"] as? [String: Any],
                          let location = raw["location"] as? [Double], location.count >= 2
                    else { continue }
                    let point = GeoPoint(location[1], location[0])
                    let type = ManeuverType.fromOsrm(
                        type: raw["type"] as? String,
                        modifier: raw["modifier"] as? String
                    )
                    let rawName = (step["name"] as? String) ?? ""
                    let name = rawName.isEmpty ? "road" : rawName
                    maneuvers.append(
                        Maneuver(
                            type: type,
                            instruction: buildInstruction(type, road: name),
                            location: point,
                            cumulativeMeters: nearestCumulative(point, geometry, cumulative)
                        )
                    )
                }
            }
        }

        return Route(
            geometry: geometry,
            maneuvers: maneuvers,
            totalMeters: (first["distance"] as? Double) ?? cumulative[cumulative.count - 1],
            totalSeconds: (first["duration"] as? Double) ?? 0,
            cumulative: cumulative
        )
    }

    static func buildInstruction(_ type: ManeuverType, road: String) -> String {
        switch type {
        case .depart: return "Head out on \(road)"
        case .arrive: return "Arrive at destination"
        case .turnLeft: return "Turn left onto \(road)"
        case .turnRight: return "Turn right onto \(road)"
        case .slightLeft: return "Slight left onto \(road)"
        case .slightRight: return "Slight right onto \(road)"
        case .sharpLeft: return "Sharp left onto \(road)"
        case .sharpRight: return "Sharp right onto \(road)"
        case .uTurn: return "Make a U-turn"
        case .roundabout: return "At the roundabout, take \(road)"
        case .continue: return "Continue on \(road)"
        }
    }

    static func nearestCumulative(_ point: GeoPoint, _ geometry: [GeoPoint], _ cumulative: [Double]) -> Double {
        var best = 0.0
        var bestDistance = Double.greatestFiniteMagnitude
        for index in geometry.indices {
            let distance = GeoPoint.distMeters(point, geometry[index])
            if distance < bestDistance {
                bestDistance = distance
                best = cumulative[index]
            }
        }
        return best
    }
}
