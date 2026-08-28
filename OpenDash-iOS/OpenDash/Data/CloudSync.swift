import Foundation

/// A signed-in cloud account.
struct CloudUser: Hashable {
    let uid: String
    let email: String?
    let displayName: String?
}

/// One remote document change, as delivered by a live collection listener.
struct CloudDocChange {
    enum Kind { case upserted, removed }
    let kind: Kind
    let id: String
    let fields: [String: Any]
}

/// Handle for a live listener; call `remove()` to stop it.
protocol CloudListener: AnyObject {
    func remove()
}

/// The slice of a document database `SyncRepository` needs.
///
/// Cloud sync is bring-your-own-project, exactly as on Android. With no backend linked the
/// `NoopCloudSync` implementation is used and every mirror/listen call is a no-op — the app
/// runs fully local. Add the Firebase SPM packages and a `GoogleService-Info.plist` and
/// `FirebaseCloudSync` takes over automatically. See `Config/Firebase.md`.
protocol CloudSync: AnyObject {
    var isConfigured: Bool { get }
    var currentUserID: String? { get }

    func set(collection: String, document: String, fields: [String: Any])
    func delete(collection: String, document: String)
    func isCollectionEmpty(_ collection: String, completion: @escaping (Bool) -> Void)
    func documentExists(collection: String, document: String, completion: @escaping (Bool) -> Void)

    func listen(collection: String, onChanges: @escaping ([CloudDocChange]) -> Void) -> CloudListener?
    func listenDocument(
        collection: String,
        document: String,
        onChange: @escaping ([String: Any]?) -> Void
    ) -> CloudListener?
}

/// The slice of an auth backend `AuthViewModel` needs.
protocol CloudAuth: AnyObject {
    var isConfigured: Bool { get }
    var currentUser: CloudUser? { get }

    func signInWithGoogle(idToken: String, accessToken: String?) async throws
    func signOut()
    func addStateListener(_ listener: @escaping (CloudUser?) -> Void) -> CloudListener?
}

// MARK: - Local-only fallbacks

final class NoopCloudListener: CloudListener {
    func remove() {}
}

final class NoopCloudSync: CloudSync {
    var isConfigured: Bool { false }
    var currentUserID: String? { nil }

    func set(collection: String, document: String, fields: [String: Any]) {}
    func delete(collection: String, document: String) {}
    func isCollectionEmpty(_ collection: String, completion: @escaping (Bool) -> Void) { completion(false) }
    func documentExists(collection: String, document: String, completion: @escaping (Bool) -> Void) {
        completion(false)
    }
    func listen(collection: String, onChanges: @escaping ([CloudDocChange]) -> Void) -> CloudListener? { nil }
    func listenDocument(
        collection: String,
        document: String,
        onChange: @escaping ([String: Any]?) -> Void
    ) -> CloudListener? { nil }
}

struct CloudAuthUnavailable: LocalizedError {
    var errorDescription: String? { "Cloud sync is not configured for this build" }
}

final class NoopCloudAuth: CloudAuth {
    var isConfigured: Bool { false }
    var currentUser: CloudUser? { nil }

    func signInWithGoogle(idToken: String, accessToken: String?) async throws {
        throw CloudAuthUnavailable()
    }

    func signOut() {}

    func addStateListener(_ listener: @escaping (CloudUser?) -> Void) -> CloudListener? {
        listener(nil)
        return nil
    }
}

// MARK: - Field readers
//
// Firestore hands back `[String: Any]`; these mirror the Kotlin `Map<*, *>.string/long/double`
// helpers so remote documents are read with the same coercion rules on both platforms.

extension Dictionary where Key == String, Value == Any {
    func fieldString(_ key: String) -> String { self[key] as? String ?? "" }

    func fieldLong(_ key: String) -> Int64? {
        switch self[key] {
        case let value as Int64: return value
        case let value as Int: return Int64(value)
        case let value as Double: return Int64(value)
        case let value as NSNumber: return value.int64Value
        default: return nil
        }
    }

    func fieldDouble(_ key: String) -> Double? {
        switch self[key] {
        case let value as Double: return value
        case let value as Float: return Double(value)
        case let value as Int64: return Double(value)
        case let value as Int: return Double(value)
        case let value as NSNumber: return value.doubleValue
        default: return nil
        }
    }

    func fieldBool(_ key: String) -> Bool? { self[key] as? Bool }
}

func remoteFuelFillup(sid: String, fields: [String: Any]) -> FuelFillup {
    let vehicleId = fields.fieldString("vehicleId")
    return FuelFillup(
        dateMs: fields.fieldLong("dateMs") ?? 0,
        litres: fields.fieldDouble("litres") ?? 0,
        cost: fields.fieldDouble("cost") ?? 0,
        odometerKm: Int(fields.fieldLong("odometerKm") ?? 0),
        location: fields.fieldString("location"),
        sid: sid,
        vehicleId: vehicleId.isEmpty ? VehicleStore.defaultVehicleID : vehicleId
    )
}

func remoteExpense(sid: String, fields: [String: Any]) -> Expense {
    let category = fields.fieldString("category")
    let vehicleId = fields.fieldString("vehicleId")
    return Expense(
        dateMs: fields.fieldLong("dateMs") ?? 0,
        category: category.isEmpty ? "Others" : category,
        amount: fields.fieldDouble("amount") ?? 0,
        note: fields.fieldString("note"),
        sid: sid,
        vehicleId: vehicleId.isEmpty ? VehicleStore.defaultVehicleID : vehicleId
    )
}

func remoteMaintenanceItem(sid: String, fields: [String: Any]) -> MaintenanceItem {
    let icon = fields.fieldString("iconKey")
    let vehicleId = fields.fieldString("vehicleId")
    return MaintenanceItem(
        name: fields.fieldString("name"),
        iconKey: icon.isEmpty ? "wrench" : icon,
        intervalKm: Int(fields.fieldLong("intervalKm") ?? 0),
        lastDoneOdoKm: Int(fields.fieldLong("lastDoneOdoKm") ?? 0),
        lastDoneDateMs: fields.fieldLong("lastDoneDateMs") ?? 0,
        sid: sid,
        vehicleId: vehicleId.isEmpty ? VehicleStore.defaultVehicleID : vehicleId
    )
}

func remoteSavedLocation(sid: String, fields: [String: Any]) -> SavedLocation {
    SavedLocation(
        name: fields.fieldString("name"),
        lat: fields.fieldDouble("lat") ?? 0,
        lng: fields.fieldDouble("lng") ?? 0,
        note: fields.fieldString("note"),
        createdMs: fields.fieldLong("createdMs") ?? Int64(Date().timeIntervalSince1970 * 1000),
        sid: sid
    )
}

func remoteRide(sid: String, fields: [String: Any]) -> Ride {
    Ride(
        startMs: fields.fieldLong("startMs") ?? 0,
        endMs: fields.fieldLong("endMs") ?? 0,
        distanceMeters: fields.fieldDouble("distanceMeters") ?? 0,
        durationSec: fields.fieldLong("durationSec") ?? 0,
        avgSpeedMps: fields.fieldDouble("avgSpeedMps") ?? 0,
        maxSpeedMps: fields.fieldDouble("maxSpeedMps") ?? 0,
        trackPolyline: fields.fieldString("track"),
        startLat: fields.fieldDouble("startLat") ?? 0,
        startLng: fields.fieldDouble("startLng") ?? 0,
        endLat: fields.fieldDouble("endLat") ?? 0,
        endLng: fields.fieldDouble("endLng") ?? 0,
        sid: sid
    )
}

func remoteVehicleSnapshot(from fields: [String: Any]) -> VehicleStoreSnapshot? {
    guard let raw = fields["vehicles"] as? [Any] else { return nil }
    let vehicles: [VehicleProfile] = raw.compactMap { entry in
        guard let map = entry as? [String: Any] else { return nil }
        let id = map.fieldString("id")
        guard !id.isEmpty else { return nil }
        let title = map.fieldString("title")
        let puc = map.fieldString("puc")
        let insurance = map.fieldString("insurance")
        let service = map.fieldString("service")
        return VehicleProfile(
            id: id,
            title: title.isEmpty ? "Motorcycle" : title,
            nickname: map.fieldString("nickname"),
            puc: puc.isEmpty ? "Not set" : puc,
            insurance: insurance.isEmpty ? "Not set" : insurance,
            service: service.isEmpty ? "Not set" : service
        )
    }
    guard !vehicles.isEmpty else { return nil }
    let active = fields.fieldString("activeVehicleId")
    return VehicleStoreSnapshot(
        vehicles: vehicles,
        activeVehicleId: active.isEmpty ? vehicles[0].id : active
    )
}
