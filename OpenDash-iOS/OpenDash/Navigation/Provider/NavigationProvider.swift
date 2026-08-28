import Foundation

enum DashManeuverType: String, Hashable {
    case depart, arrive
    case turnLeft, turnRight
    case slightLeft, slightRight
    case sharpLeft, sharpRight
    case uTurn, roundabout, straight, merge, fork, unknown
}

struct DashManeuver: Hashable {
    let instruction: String
    let roadName: String
    let distanceFromStartMeters: Double
    let type: DashManeuverType
    let modifier: String?
    let locationLat: Double
    let locationLng: Double
}

struct DashRoute: Hashable {
    let routeId: String
    let geometry: [GeoPoint]
    let totalDistanceMeters: Double
    let totalDurationSeconds: Double
    let maneuvers: [DashManeuver]
}

struct NavigationProgress: Hashable {
    let routeId: String
    let nextManeuver: DashManeuver?
    let distanceToNextManeuverMeters: Double
    let remainingDistanceMeters: Double
    let remainingDurationSeconds: Double
    let etaEpochMillis: Int64
    let offRoute: Bool
}

protocol NavigationProvider: AnyObject {
    func requestRoute(
        originLat: Double,
        originLng: Double,
        destinationLat: Double,
        destinationLng: Double
    ) async throws -> DashRoute

    func startGuidance(route: DashRoute)
    func stopGuidance()
    func observeProgress(_ callback: @escaping (NavigationProgress) -> Void)
}

enum MapboxManeuverMapper {
    static func toDashType(type: String?, modifier: String?) -> DashManeuverType {
        let t = normalized(type)
        let m = normalized(modifier)
        switch t {
        case "depart": return .depart
        case "arrive": return .arrive
        case "roundabout", "rotary": return .roundabout
        case "merge", "on ramp", "off ramp": return .merge
        case "fork": return .fork
        case "turn", "end of road", "new name", "continue":
            switch m {
            case "left": return .turnLeft
            case "right": return .turnRight
            case "slight left": return .slightLeft
            case "slight right": return .slightRight
            case "sharp left": return .sharpLeft
            case "sharp right": return .sharpRight
            case "uturn": return .uTurn
            case "straight": return .straight
            default: return .straight
            }
        default: return .unknown
        }
    }

    private static func normalized(_ value: String?) -> String {
        (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
