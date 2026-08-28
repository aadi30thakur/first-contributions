import Foundation

/// Single store the Garage + saved-location view models talk to. Local SQLite is the
/// source of truth; every mutation is mirrored to the cloud under `users/{uid}/…` and live
/// snapshot listeners apply remote changes back into SQLite — so data syncs across the
/// rider's devices (and works offline via the backend's local cache).
///
/// Sync model (single user, last-write-wins): each row has a stable `sid` = its remote doc
/// id, so the same record maps 1:1 everywhere. On `startSync()` each collection is uploaded
/// once IF the cloud copy is empty (lets an existing device seed the cloud), then kept live.
/// Conflicts are rare for one rider and resolve last-write-wins.
final class SyncRepository: @unchecked Sendable {

    static let shared = SyncRepository()

    private let tag = "SyncRepository"
    private let db: OpenDashDb
    private let vehicles: VehicleStore
    private let cloud: CloudSync
    private let io = DispatchQueue(label: "com.opendash.sync", qos: .utility)
    private let lock = NSLock()
    private var listeners: [CloudListener] = []

    /// Bumped on every local OR remote data change so view models reload.
    private(set) var revision: Int64 = 0

    init(
        db: OpenDashDb = .shared,
        vehicles: VehicleStore = .shared,
        cloud: CloudSync? = nil
    ) {
        self.db = db
        self.vehicles = vehicles
        self.cloud = cloud ?? FirebaseGate.makeCloudSync()
        vehicles.onUserChange = { [weak self] in
            guard let self else { return }
            self.io.async { self.pushProfileSettings() }
        }
    }

    private func bump() {
        lock.lock()
        revision &+= 1
        lock.unlock()
        NotificationCenter.default.post(name: .openDashDataChanged, object: nil)
    }

    private var activeVehicleId: String { vehicles.activeVehicleId }

    // MARK: - Reads (local)

    func odometer(vehicleId: String? = nil) -> Int {
        db.odometer(vehicleId: vehicleId ?? activeVehicleId)
    }

    func fuelFills(vehicleId: String? = nil) -> [FuelFillup] {
        db.fuelFills(vehicleId: vehicleId ?? activeVehicleId)
    }

    func expenses(vehicleId: String? = nil) -> [Expense] {
        db.expenses(vehicleId: vehicleId ?? activeVehicleId)
    }

    func maintenanceItems(vehicleId: String? = nil) -> [MaintenanceItem] {
        db.maintenanceItems(vehicleId: vehicleId ?? activeVehicleId)
    }

    func ensureMaintenance(vehicleId: String? = nil) {
        db.ensureMaintenanceForVehicle(vehicleId ?? activeVehicleId)
        bump()
    }

    func savedLocations() -> [SavedLocation] { db.savedLocations() }

    func rides() -> [Ride] { db.rides() }

    // MARK: - Mutations (local write-through + cloud mirror)

    func setOdometer(_ km: Int, vehicleId: String? = nil) {
        let vehicle = vehicleId ?? activeVehicleId
        db.setOdometer(km, vehicleId: vehicle)
        pushOdometer(km, vehicleId: vehicle)
        bump()
    }

    func addFuel(litres: Double, cost: Double, odoKm: Int, location: String, vehicleId: String? = nil) {
        let vehicle = vehicleId ?? activeVehicleId
        let previousOdo = db.odometer(vehicleId: vehicle)
        let fill = FuelFillup(
            dateMs: Self.nowMs(),
            litres: litres,
            cost: cost,
            odometerKm: odoKm,
            location: location,
            sid: OpenDashDb.newSid(),
            vehicleId: vehicle
        )
        db.upsertFuel(fill)
        pushFuel(fill)
        if odoKm > previousOdo {
            db.setOdometer(odoKm, vehicleId: vehicle)
            pushOdometer(odoKm, vehicleId: vehicle)
        }
        bump()
    }

    func deleteFuel(_ fill: FuelFillup) {
        db.deleteFuel(sid: fill.sid)
        cloud.delete(collection: "fuel", document: fill.sid)
        bump()
    }

    func addExpense(
        category: String,
        amount: Double,
        note: String,
        dateMs: Int64? = nil,
        vehicleId: String? = nil
    ) {
        let expense = Expense(
            dateMs: dateMs ?? Self.nowMs(),
            category: category,
            amount: amount,
            note: note,
            sid: OpenDashDb.newSid(),
            vehicleId: vehicleId ?? activeVehicleId
        )
        db.upsertExpense(expense)
        pushExpense(expense)
        bump()
    }

    func upsertExpense(_ expense: Expense) {
        db.upsertExpense(expense)
        pushExpense(expense)
        bump()
    }

    func deleteExpense(_ expense: Expense) {
        db.deleteExpense(sid: expense.sid)
        cloud.delete(collection: "expenses", document: expense.sid)
        bump()
    }

    func addMaintenance(
        name: String,
        icon: String,
        intervalKm: Int,
        lastDoneOdoKm: Int,
        vehicleId: String? = nil
    ) {
        let item = MaintenanceItem(
            name: name,
            iconKey: icon,
            intervalKm: intervalKm,
            lastDoneOdoKm: lastDoneOdoKm,
            lastDoneDateMs: Self.nowMs(),
            sid: OpenDashDb.newSid(),
            vehicleId: vehicleId ?? activeVehicleId
        )
        db.upsertMaintenance(item)
        pushMaintenance(item)
        bump()
    }

    func markServiceDone(_ item: MaintenanceItem, odoKm: Int) {
        logService(item, odoKm: odoKm, intervalKm: item.intervalKm)
    }

    func logService(_ item: MaintenanceItem, odoKm: Int, intervalKm: Int) {
        var updated = item
        updated.intervalKm = intervalKm
        updated.lastDoneOdoKm = odoKm
        updated.lastDoneDateMs = Self.nowMs()
        db.upsertMaintenance(updated)
        pushMaintenance(updated)
        bump()
    }

    func deleteMaintenance(_ item: MaintenanceItem) {
        db.deleteMaintenance(sid: item.sid)
        cloud.delete(collection: "maintenance", document: item.sid)
        bump()
    }

    func addSaved(name: String, lat: Double, lng: Double, note: String) {
        let saved = SavedLocation(name: name, lat: lat, lng: lng, note: note, sid: OpenDashDb.newSid())
        db.upsertSaved(saved)
        pushSaved(saved)
        bump()
    }

    func renameSaved(_ saved: SavedLocation, name: String, note: String) {
        var updated = saved
        updated.name = name
        updated.note = note
        db.upsertSaved(updated)
        pushSaved(updated)
        bump()
    }

    func deleteSaved(_ saved: SavedLocation) {
        db.deleteSaved(sid: saved.sid)
        cloud.delete(collection: "saved", document: saved.sid)
        bump()
    }

    /// Persist a finished ride (local + cloud).
    func addRide(_ ride: Ride) {
        db.upsertRide(ride)
        pushRide(ride)
        bump()
    }

    func deleteRide(_ ride: Ride) {
        db.deleteRide(sid: ride.sid)
        cloud.delete(collection: "rides", document: ride.sid)
        bump()
    }

    // MARK: - Cloud push helpers

    private func pushOdometer(_ km: Int, vehicleId: String) {
        cloud.set(
            collection: "state",
            document: "bike-\(vehicleId)",
            fields: ["odometerKm": km, "vehicleId": vehicleId]
        )
    }

    private func pushFuel(_ fill: FuelFillup) {
        cloud.set(collection: "fuel", document: fill.sid, fields: [
            "dateMs": fill.dateMs, "litres": fill.litres, "cost": fill.cost,
            "odometerKm": fill.odometerKm, "location": fill.location, "vehicleId": fill.vehicleId,
        ])
    }

    private func pushMaintenance(_ item: MaintenanceItem) {
        cloud.set(collection: "maintenance", document: item.sid, fields: [
            "name": item.name, "iconKey": item.iconKey, "intervalKm": item.intervalKm,
            "lastDoneOdoKm": item.lastDoneOdoKm, "lastDoneDateMs": item.lastDoneDateMs,
            "vehicleId": item.vehicleId,
        ])
    }

    private func pushExpense(_ expense: Expense) {
        cloud.set(collection: "expenses", document: expense.sid, fields: [
            "dateMs": expense.dateMs, "category": expense.category, "amount": expense.amount,
            "note": expense.note, "vehicleId": expense.vehicleId,
        ])
    }

    private func pushSaved(_ saved: SavedLocation) {
        cloud.set(collection: "saved", document: saved.sid, fields: [
            "name": saved.name, "lat": saved.lat, "lng": saved.lng,
            "note": saved.note, "createdMs": saved.createdMs,
        ])
    }

    private func pushRide(_ ride: Ride) {
        cloud.set(collection: "rides", document: ride.sid, fields: [
            "startMs": ride.startMs, "endMs": ride.endMs, "distanceMeters": ride.distanceMeters,
            "durationSec": ride.durationSec, "avgSpeedMps": ride.avgSpeedMps,
            "maxSpeedMps": ride.maxSpeedMps, "track": ride.trackPolyline,
            "startLat": ride.startLat, "startLng": ride.startLng,
            "endLat": ride.endLat, "endLng": ride.endLng,
        ])
    }

    func pushProfileSettings() {
        guard cloud.currentUserID != nil else { return }
        pushVehicleSettings()
    }

    private func pushVehicleSettings() {
        let snapshot = vehicles.snapshot()
        cloud.set(collection: "settings", document: "vehicles", fields: [
            "activeVehicleId": snapshot.activeVehicleId,
            "updatedMs": Self.nowMs(),
            "vehicles": snapshot.vehicles.map { vehicle in
                [
                    "id": vehicle.id,
                    "title": vehicle.title,
                    "nickname": vehicle.nickname,
                    "puc": vehicle.puc,
                    "insurance": vehicle.insurance,
                    "service": vehicle.service,
                ]
            },
        ])
    }

    // MARK: - Sync lifecycle

    func startSync() {
        guard cloud.currentUserID != nil else { return }
        stopSync()
        DebugLog.i(tag) { "startSync for uid=\(cloud.currentUserID ?? "?")" }

        listen(
            collection: "fuel",
            uploadLocal: { [weak self] in
                guard let self else { return }
                self.vehicles.vehicles.flatMap { self.db.fuelFills(vehicleId: $0.id) }.forEach(self.pushFuel)
            },
            apply: { [weak self] id, fields in self?.db.upsertFuel(remoteFuelFillup(sid: id, fields: fields)) },
            remove: { [weak self] id in self?.db.deleteFuel(sid: id) }
        )

        listen(
            collection: "maintenance",
            uploadLocal: { [weak self] in
                guard let self else { return }
                self.vehicles.vehicles.flatMap { self.db.maintenanceItems(vehicleId: $0.id) }
                    .forEach(self.pushMaintenance)
            },
            apply: { [weak self] id, fields in
                self?.db.upsertMaintenance(remoteMaintenanceItem(sid: id, fields: fields))
            },
            remove: { [weak self] id in self?.db.deleteMaintenance(sid: id) }
        )

        listen(
            collection: "expenses",
            uploadLocal: { [weak self] in
                guard let self else { return }
                self.vehicles.vehicles.flatMap { self.db.expenses(vehicleId: $0.id) }.forEach(self.pushExpense)
            },
            apply: { [weak self] id, fields in self?.db.upsertExpense(remoteExpense(sid: id, fields: fields)) },
            remove: { [weak self] id in self?.db.deleteExpense(sid: id) }
        )

        listen(
            collection: "saved",
            uploadLocal: { [weak self] in
                guard let self else { return }
                self.db.savedLocations().forEach(self.pushSaved)
            },
            apply: { [weak self] id, fields in self?.db.upsertSaved(remoteSavedLocation(sid: id, fields: fields)) },
            remove: { [weak self] id in self?.db.deleteSaved(sid: id) }
        )

        listen(
            collection: "rides",
            uploadLocal: { [weak self] in
                guard let self else { return }
                self.db.rides().forEach(self.pushRide)
            },
            apply: { [weak self] id, fields in self?.db.upsertRide(remoteRide(sid: id, fields: fields)) },
            remove: { [weak self] id in self?.db.deleteRide(sid: id) }
        )

        // Odometer: single doc. Pull if present, else seed the cloud from local.
        let vehicleId = activeVehicleId
        if let listener = cloud.listenDocument(
            collection: "state",
            document: "bike-\(vehicleId)",
            onChange: { [weak self] fields in
                guard let self else { return }
                self.io.async {
                    if let km = fields?.fieldLong("odometerKm") {
                        self.db.setOdometer(Int(km), vehicleId: vehicleId)
                        self.bump()
                    } else {
                        self.pushOdometer(self.db.odometer(vehicleId: vehicleId), vehicleId: vehicleId)
                    }
                }
            }
        ) {
            append(listener)
        }

        syncProfileSettings()
    }

    func stopSync() {
        lock.lock()
        let current = listeners
        listeners.removeAll()
        lock.unlock()
        current.forEach { $0.remove() }
    }

    private func append(_ listener: CloudListener) {
        lock.lock()
        listeners.append(listener)
        lock.unlock()
    }

    private func listen(
        collection: String,
        uploadLocal: @escaping () -> Void,
        apply: @escaping (String, [String: Any]) -> Void,
        remove: @escaping (String) -> Void
    ) {
        // One-time: if the cloud copy is empty, push our local rows up to seed it.
        cloud.isCollectionEmpty(collection) { [weak self] isEmpty in
            guard let self, isEmpty else { return }
            self.io.async { uploadLocal() }
        }
        guard let listener = cloud.listen(collection: collection, onChanges: { [weak self] changes in
            guard let self else { return }
            self.io.async {
                for change in changes {
                    switch change.kind {
                    case .upserted: apply(change.id, change.fields)
                    case .removed: remove(change.id)
                    }
                }
                if !changes.isEmpty { self.bump() }
            }
        }) else { return }
        append(listener)
    }

    private func syncProfileSettings() {
        cloud.documentExists(collection: "settings", document: "vehicles") { [weak self] exists in
            guard let self, !exists else { return }
            self.io.async { self.pushVehicleSettings() }
        }
        guard let listener = cloud.listenDocument(
            collection: "settings",
            document: "vehicles",
            onChange: { [weak self] fields in
                guard let self, let fields, let snapshot = remoteVehicleSnapshot(from: fields) else { return }
                self.io.async {
                    self.vehicles.applySnapshot(snapshot)
                    self.bump()
                }
            }
        ) else { return }
        append(listener)
    }

    // MARK: - Helpers

    static func nowMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    /// Runs `work` off the main thread. All repository calls are synchronous, so UI code
    /// funnels writes through here exactly as the Android view models use `Dispatchers.IO`.
    func async(_ work: @escaping @Sendable () -> Void) {
        io.async(execute: work)
    }
}
