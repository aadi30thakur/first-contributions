import Foundation

struct VehicleProfile: Identifiable, Hashable, Codable {
    var id: String
    var title: String
    var nickname: String
    var puc: String
    var insurance: String
    var service: String
}

struct VehicleStoreSnapshot: Hashable {
    var vehicles: [VehicleProfile]
    var activeVehicleId: String
}

/// Vehicle profiles + the active vehicle, persisted in `UserDefaults`
/// (the iOS counterpart of the Android `SharedPreferences` store).
///
/// Mutations post `.openDashVehiclesChanged`; `AppEnvironment` republishes that for SwiftUI.
final class VehicleStore: @unchecked Sendable {

    static let defaultVehicleID = "default"
    static let shared = VehicleStore()

    private static let keyVehicles = "vehicle_profiles.vehicles"
    private static let keyActive = "vehicle_profiles.active_vehicle"

    private static let defaultVehicle = VehicleProfile(
        id: VehicleStore.defaultVehicleID,
        title: "Himalayan 450",
        nickname: "Default vehicle",
        puc: "Not set",
        insurance: "Not set",
        service: "Not set"
    )

    private let lock = NSRecursiveLock()
    private let defaults: UserDefaults
    private var _vehicles: [VehicleProfile]
    private var _activeVehicleId: String
    private var initialized = false

    /// Called after a user-driven change so the cloud mirror can push the new profile set.
    /// Wired by `SyncRepository` to avoid a retain cycle between the two stores.
    var onUserChange: (() -> Void)?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self._vehicles = [VehicleStore.defaultVehicle]
        self._activeVehicleId = VehicleStore.defaultVehicleID
    }

    var vehicles: [VehicleProfile] {
        lock.lock(); defer { lock.unlock() }
        return _vehicles
    }

    var activeVehicleId: String {
        lock.lock(); defer { lock.unlock() }
        return _activeVehicleId
    }

    func initialize() {
        lock.lock()
        if initialized { lock.unlock(); return }
        var loaded: [VehicleProfile] = []
        if let data = defaults.data(forKey: Self.keyVehicles),
           let decoded = try? JSONDecoder().decode([VehicleProfile].self, from: data) {
            loaded = decoded.map { raw in
                VehicleProfile(
                    id: raw.id.isEmpty ? UUID().uuidString : raw.id,
                    title: raw.title.isEmpty ? "Motorcycle" : raw.title,
                    nickname: raw.nickname,
                    puc: raw.puc.isEmpty ? "Not set" : raw.puc,
                    insurance: raw.insurance.isEmpty ? "Not set" : raw.insurance,
                    service: raw.service.isEmpty ? "Not set" : raw.service
                )
            }
        }
        if loaded.isEmpty { loaded = [Self.defaultVehicle] }
        _vehicles = loaded
        let savedActive = defaults.string(forKey: Self.keyActive)
        _activeVehicleId = (savedActive.flatMap { id in loaded.contains(where: { $0.id == id }) ? id : nil })
            ?? loaded[0].id
        initialized = true
        lock.unlock()
        persist(userDriven: false)
    }

    func activeVehicle() -> VehicleProfile {
        lock.lock(); defer { lock.unlock() }
        return _vehicles.first(where: { $0.id == _activeVehicleId }) ?? _vehicles[0]
    }

    func vehicle(withId id: String) -> VehicleProfile? {
        lock.lock(); defer { lock.unlock() }
        return _vehicles.first(where: { $0.id == id })
    }

    func add(_ profile: VehicleProfile) {
        lock.lock()
        let created = VehicleProfile(
            id: profile.id.isEmpty ? UUID().uuidString : profile.id,
            title: profile.title,
            nickname: profile.nickname,
            puc: profile.puc,
            insurance: profile.insurance,
            service: profile.service
        )
        _vehicles.append(created)
        _activeVehicleId = created.id
        lock.unlock()
        persist(userDriven: true)
    }

    func update(_ profile: VehicleProfile) {
        lock.lock()
        _vehicles = _vehicles.map { $0.id == profile.id ? profile : $0 }
        lock.unlock()
        persist(userDriven: true)
    }

    func select(vehicleId: String) {
        lock.lock()
        guard _vehicles.contains(where: { $0.id == vehicleId }) else { lock.unlock(); return }
        _activeVehicleId = vehicleId
        lock.unlock()
        persist(userDriven: true)
    }

    func snapshot() -> VehicleStoreSnapshot {
        lock.lock(); defer { lock.unlock() }
        return VehicleStoreSnapshot(vehicles: _vehicles, activeVehicleId: _activeVehicleId)
    }

    func applySnapshot(_ snapshot: VehicleStoreSnapshot) {
        lock.lock()
        let loaded = snapshot.vehicles.isEmpty ? [Self.defaultVehicle] : snapshot.vehicles
        _vehicles = loaded
        _activeVehicleId = loaded.contains(where: { $0.id == snapshot.activeVehicleId })
            ? snapshot.activeVehicleId
            : loaded[0].id
        lock.unlock()
        persist(userDriven: false)
    }

    private func persist(userDriven: Bool) {
        lock.lock()
        let vehicles = _vehicles
        let active = _activeVehicleId
        lock.unlock()

        if let data = try? JSONEncoder().encode(vehicles) {
            defaults.set(data, forKey: Self.keyVehicles)
        }
        defaults.set(active, forKey: Self.keyActive)
        NotificationCenter.default.post(name: .openDashVehiclesChanged, object: nil)
        if userDriven { onUserChange?() }
    }
}
