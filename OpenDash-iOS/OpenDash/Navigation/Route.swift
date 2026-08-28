import Foundation

enum ManeuverType: String, Hashable {
    case `continue`, turnLeft, turnRight, slightLeft, slightRight
    case sharpLeft, sharpRight, uTurn, roundabout, depart, arrive

    static func fromOsrm(type: String?, modifier: String?) -> ManeuverType {
        switch type {
        case "depart": return .depart
        case "arrive": return .arrive
        case "roundabout", "rotary": return .roundabout
        case "fork", "end of road", "turn", "new name", "continue", "merge", "on ramp", "off ramp":
            switch modifier {
            case "left": return .turnLeft
            case "right": return .turnRight
            case "slight left": return .slightLeft
            case "slight right": return .slightRight
            case "sharp left": return .sharpLeft
            case "sharp right": return .sharpRight
            case "uturn": return .uTurn
            default: return .continue
            }
        default: return .continue
        }
    }
}

struct Maneuver: Hashable {
    let type: ManeuverType
    let instruction: String
    let location: GeoPoint
    let cumulativeMeters: Double
}

struct Route: Hashable {
    let geometry: [GeoPoint]
    let maneuvers: [Maneuver]
    let totalMeters: Double
    let totalSeconds: Double
    let cumulative: [Double]

    var destination: GeoPoint? { geometry.last }
}
