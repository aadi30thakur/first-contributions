import Foundation

/// A single fuel fill-up. Mileage (km/l) is derived from the odometer gap to the prior fill.
struct FuelFillup: Identifiable, Hashable {
    var id: Int64 = 0
    var dateMs: Int64
    var litres: Double
    var cost: Double
    var odometerKm: Int
    var location: String = ""
    /// Stable cross-device id (Firestore doc id).
    var sid: String = ""
    var vehicleId: String = VehicleStore.defaultVehicleID
}

/// A manually logged expense for the bike or ride.
struct Expense: Identifiable, Hashable {
    var id: Int64 = 0
    var dateMs: Int64
    var category: String
    var amount: Double
    var note: String = ""
    var sid: String = ""
    var vehicleId: String = VehicleStore.defaultVehicleID
}

/// One recorded ride. Stats are computed from the GPS track as it streams;
/// `trackPolyline` is the encoded path (for the map snapshot on RidesScreen).
struct Ride: Identifiable, Hashable {
    var id: Int64 = 0
    var startMs: Int64
    var endMs: Int64
    var distanceMeters: Double
    var durationSec: Int64
    var avgSpeedMps: Double
    var maxSpeedMps: Double
    /// Google/OSRM-encoded lat/lng path.
    var trackPolyline: String = ""
    var startLat: Double = 0
    var startLng: Double = 0
    var endLat: Double = 0
    var endLng: Double = 0
    /// Stable cross-device id (Firestore doc id).
    var sid: String = ""

    var avgSpeedKmh: Double { avgSpeedMps * 3.6 }
    var maxSpeedKmh: Double { maxSpeedMps * 3.6 }
    var distanceKm: Double { distanceMeters / 1000.0 }
}

/// A recurring maintenance item with its interval and when it was last serviced.
struct MaintenanceItem: Identifiable, Hashable {
    var id: Int64 = 0
    var name: String
    /// "chain" | "drop" | "wrench" | "gauge" | "thermo" | "fuel"
    var iconKey: String
    var intervalKm: Int
    var lastDoneOdoKm: Int
    var lastDoneDateMs: Int64
    /// Stable cross-device id (Firestore doc id).
    var sid: String = ""
    var vehicleId: String = VehicleStore.defaultVehicleID
}

enum MaintenanceAction: Hashable {
    case replace
    case inspect
    case maintain

    var intervalLabel: String {
        switch self {
        case .replace: return "Replacement interval (km)"
        case .inspect: return "Inspection interval (km)"
        case .maintain: return "Maintenance interval (km)"
        }
    }

    var verb: String {
        switch self {
        case .replace: return "Replace"
        case .inspect: return "Inspect"
        case .maintain: return "Maintain"
        }
    }
}

struct OfficialMaintenanceSchedule: Hashable {
    let action: MaintenanceAction
    let intervalKm: Int
    let intervalMonths: Int?
    let guidance: String
    let manualPages: String
}

/// Official UK Himalayan 450 owner's manual, Periodical Maintenance, printed pp. 122-127.
enum Himalayan450MaintenanceSchedule {
    private static let sourcePages = "Owner's Manual, Periodical Maintenance, pp. 122-127"

    static func forItem(_ item: MaintenanceItem) -> OfficialMaintenanceSchedule? {
        guard item.vehicleId == VehicleStore.defaultVehicleID else { return nil }
        switch item.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "engine oil":
            return OfficialMaintenanceSchedule(
                action: .replace, intervalKm: 10_000, intervalMonths: 12,
                guidance: "Replace every 10,000 km or 12 months after the initial 500 km service. Check the oil level every 1,000 km.",
                manualPages: sourcePages
            )
        case "oil filter", "engine oil filter":
            return OfficialMaintenanceSchedule(
                action: .replace, intervalKm: 10_000, intervalMonths: 12,
                guidance: "Replace every 10,000 km or 12 months after the initial 500 km service.",
                manualPages: sourcePages
            )
        case "air filter", "air filter element":
            return OfficialMaintenanceSchedule(
                action: .replace, intervalKm: 10_000, intervalMonths: 12,
                guidance: "Replace every 10,000 km or 12 months. Clean or replace more frequently in dusty conditions.",
                manualPages: sourcePages
            )
        case "brake pads - front", "brake pads - rear":
            return OfficialMaintenanceSchedule(
                action: .inspect, intervalKm: 10_000, intervalMonths: 12,
                guidance: "Inspect at each scheduled service and replace if necessary; the manual specifies no fixed replacement distance.",
                manualPages: sourcePages
            )
        case "front tyre", "rear tyre":
            return OfficialMaintenanceSchedule(
                action: .inspect, intervalKm: 10_000, intervalMonths: 12,
                guidance: "Inspect tyre wear at each scheduled service and replace if necessary; the manual specifies no fixed replacement distance.",
                manualPages: sourcePages
            )
        case "chain sprocket", "drive chain", "rear wheel drive chain":
            return OfficialMaintenanceSchedule(
                action: .maintain, intervalKm: 500, intervalMonths: nil,
                guidance: "Clean, lubricate, and adjust every 500 km or earlier, and after wet, dusty, or muddy riding. Replace worn parts as necessary.",
                manualPages: sourcePages
            )
        default:
            return nil
        }
    }
}
