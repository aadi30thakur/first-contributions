import Foundation

/// On-device SQLite — the source of truth for the Garage (maintenance + fuel), saved
/// destinations, expenses, rides and the odometer.
///
/// Straight port of the Android `OpenDashDb` (`SQLiteOpenHelper`, schema version 7),
/// including every `onUpgrade` step, so a rider moving between the two builds sees the
/// same tables, the same seeded rows and the same deterministic seed ids.
///
/// Every syncable row carries a stable `sid` (a UUID = its Firestore doc id) so the same
/// record maps 1:1 across devices. `SyncRepository` mirrors these rows to the cloud and
/// applies remote changes back via the upsert / delete-by-sid methods. All calls are
/// synchronous; callers run them off the main thread.
final class OpenDashDb {

    static let schemaVersion = 7
    /// Seeded from the bike's current ODO; user-editable.
    static let defaultOdometer = 325

    static let shared: OpenDashDb = {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("opendash.db")
        do {
            return try OpenDashDb(path: url.path)
        } catch {
            // A database we cannot open is unrecoverable for a local-first app; fall back to
            // an in-memory store so the UI still runs rather than crashing on launch.
            DebugLog.e("OpenDashDb", { "Falling back to in-memory database" }, error: error)
            // swiftlint:disable:next force_try
            return try! OpenDashDb(path: ":memory:")
        }
    }()

    static func newSid() -> String { UUID().uuidString }

    let db: SQLiteDatabase

    init(path: String) throws {
        db = try SQLiteDatabase(path: path)
        migrate()
    }

    // MARK: - Schema

    private static let createRide = """
        CREATE TABLE IF NOT EXISTS ride(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          sid TEXT NOT NULL DEFAULT '',
          start_ms INTEGER NOT NULL,
          end_ms INTEGER NOT NULL,
          distance_m REAL NOT NULL,
          duration_s INTEGER NOT NULL,
          avg_speed REAL NOT NULL,
          max_speed REAL NOT NULL,
          track TEXT NOT NULL DEFAULT '',
          start_lat REAL NOT NULL DEFAULT 0,
          start_lng REAL NOT NULL DEFAULT 0,
          end_lat REAL NOT NULL DEFAULT 0,
          end_lng REAL NOT NULL DEFAULT 0)
        """

    private static let createExpense = """
        CREATE TABLE IF NOT EXISTS expense(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          sid TEXT NOT NULL DEFAULT '',
          date_ms INTEGER NOT NULL,
          category TEXT NOT NULL,
          amount REAL NOT NULL,
          note TEXT NOT NULL DEFAULT '',
          vehicle_id TEXT NOT NULL DEFAULT 'default')
        """

    private func migrate() {
        let current = db.userVersion
        if current == 0 && !tableExists("fuel_fillup") {
            onCreate()
            db.userVersion = Self.schemaVersion
            return
        }
        if current < Self.schemaVersion {
            onUpgrade(from: current)
            db.userVersion = Self.schemaVersion
        }
    }

    private func tableExists(_ name: String) -> Bool {
        !db.query("SELECT name FROM sqlite_master WHERE type='table' AND name=?", [.text(name)]).isEmpty
    }

    private func onCreate() {
        db.exec("""
            CREATE TABLE fuel_fillup(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              sid TEXT NOT NULL DEFAULT '',
              date_ms INTEGER NOT NULL,
              litres REAL NOT NULL,
              cost REAL NOT NULL,
              odometer_km INTEGER NOT NULL,
              location TEXT NOT NULL DEFAULT '',
              vehicle_id TEXT NOT NULL DEFAULT 'default')
            """)
        db.exec("""
            CREATE TABLE maintenance_item(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              sid TEXT NOT NULL DEFAULT '',
              name TEXT NOT NULL,
              icon_key TEXT NOT NULL,
              interval_km INTEGER NOT NULL,
              last_done_odo_km INTEGER NOT NULL,
              last_done_date_ms INTEGER NOT NULL,
              vehicle_id TEXT NOT NULL DEFAULT 'default')
            """)
        db.exec("CREATE TABLE bike_state(id INTEGER PRIMARY KEY, odometer_km INTEGER NOT NULL)")
        db.exec("INSERT INTO bike_state(id, odometer_km) VALUES (0, \(Self.defaultOdometer))")
        db.exec("CREATE TABLE vehicle_state(vehicle_id TEXT PRIMARY KEY, odometer_km INTEGER NOT NULL)")
        db.exec("INSERT INTO vehicle_state(vehicle_id, odometer_km) VALUES ('default', \(Self.defaultOdometer))")
        db.exec("""
            CREATE TABLE saved_location(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              sid TEXT NOT NULL DEFAULT '',
              name TEXT NOT NULL,
              lat REAL NOT NULL,
              lng REAL NOT NULL,
              note TEXT NOT NULL DEFAULT '',
              created_ms INTEGER NOT NULL)
            """)
        db.exec(Self.createRide)
        db.exec(Self.createExpense)
        seedMaintenance(vehicleId: VehicleStore.defaultVehicleID)
    }

    private func onUpgrade(from oldVersion: Int) {
        if oldVersion < 2 {
            db.exec("""
                CREATE TABLE IF NOT EXISTS saved_location(
                  id INTEGER PRIMARY KEY AUTOINCREMENT,
                  name TEXT NOT NULL, lat REAL NOT NULL, lng REAL NOT NULL,
                  note TEXT NOT NULL DEFAULT '', created_ms INTEGER NOT NULL)
                """)
        }
        if oldVersion < 3 {
            // Add sid columns + backfill existing rows with random UUID-like ids.
            for table in ["fuel_fillup", "maintenance_item", "saved_location"] {
                db.exec("ALTER TABLE \(table) ADD COLUMN sid TEXT NOT NULL DEFAULT ''")
                db.exec("UPDATE \(table) SET sid = lower(hex(randomblob(16))) WHERE sid IS NULL OR sid = ''")
            }
        }
        if oldVersion < 4 { db.exec(Self.createRide) }
        if oldVersion < 5 { db.exec(Self.createExpense) }
        if oldVersion < 6 {
            for table in ["fuel_fillup", "maintenance_item", "expense"] {
                db.exec("ALTER TABLE \(table) ADD COLUMN vehicle_id TEXT NOT NULL DEFAULT 'default'")
            }
            db.exec("CREATE TABLE IF NOT EXISTS vehicle_state(vehicle_id TEXT PRIMARY KEY, odometer_km INTEGER NOT NULL)")
            db.exec("""
                INSERT OR IGNORE INTO vehicle_state(vehicle_id, odometer_km) \
                SELECT 'default', odometer_km FROM bike_state WHERE id=0
                """)
            db.exec("UPDATE maintenance_item SET name='Chain sprocket' WHERE sid='seed-chain'")
            db.exec("UPDATE maintenance_item SET name='Brake pads - front' WHERE sid='seed-brakes'")
            seedMaintenance(vehicleId: VehicleStore.defaultVehicleID)
        }
        if oldVersion < 7 {
            // Correct only untouched legacy defaults. User-edited intervals remain unchanged.
            db.exec("UPDATE maintenance_item SET interval_km=10000 WHERE vehicle_id='default' AND sid='seed-oil' AND interval_km=5000")
            db.exec("UPDATE maintenance_item SET interval_km=10000 WHERE vehicle_id='default' AND sid='seed-oilfilter' AND interval_km=5000")
            db.exec("UPDATE maintenance_item SET interval_km=10000 WHERE vehicle_id='default' AND sid='seed-airfilter' AND interval_km=8000")
            db.exec("UPDATE maintenance_item SET interval_km=10000 WHERE vehicle_id='default' AND sid IN ('seed-brakes','seed-brakes-rear') AND interval_km=6000")
            db.exec("UPDATE maintenance_item SET interval_km=10000 WHERE vehicle_id='default' AND sid IN ('seed-front-tyre','seed-rear-tyre') AND interval_km=15000")
            db.exec("UPDATE maintenance_item SET name='Drive chain', interval_km=500 WHERE vehicle_id='default' AND sid='seed-chain' AND interval_km=15000")
        }
    }

    private struct Seed {
        let sid: String
        let name: String
        let icon: String
        let interval: Int
    }

    private func seedMaintenance(vehicleId: String) {
        // The bundled schedule is sourced specifically for the default Himalayan 450.
        // Other vehicles remain empty until the rider adds model-appropriate intervals.
        guard vehicleId == VehicleStore.defaultVehicleID else { return }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        // DETERMINISTIC sids: every fresh install seeds the same ids, so when two devices
        // sync these dedupe (upsert by sid) instead of producing duplicates.
        let seeds = [
            Seed(sid: "seed-oil", name: "Engine oil", icon: "drop", interval: 10000),
            Seed(sid: "seed-oilfilter", name: "Oil filter", icon: "fuel", interval: 10000),
            Seed(sid: "seed-brakes", name: "Brake pads - front", icon: "gauge", interval: 10000),
            Seed(sid: "seed-brakes-rear", name: "Brake pads - rear", icon: "gauge", interval: 10000),
            Seed(sid: "seed-front-tyre", name: "Front tyre", icon: "gauge", interval: 10000),
            Seed(sid: "seed-rear-tyre", name: "Rear tyre", icon: "gauge", interval: 10000),
            Seed(sid: "seed-airfilter", name: "Air filter", icon: "wrench", interval: 10000),
            Seed(sid: "seed-chain", name: "Drive chain", icon: "chain", interval: 500),
        ]
        for seed in seeds {
            db.run(
                """
                INSERT OR IGNORE INTO maintenance_item
                  (sid, name, icon_key, interval_km, last_done_odo_km, last_done_date_ms, vehicle_id)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                """,
                [
                    .text(seed.sid), .text(seed.name), .text(seed.icon), .from(seed.interval),
                    .int(0), .int(now), .text(vehicleId),
                ]
            )
        }
    }

    func ensureMaintenanceForVehicle(_ vehicleId: String) {
        seedMaintenance(vehicleId: vehicleId)
    }

    // MARK: - Odometer (synced as a single doc)

    func odometer(vehicleId: String = VehicleStore.defaultVehicleID) -> Int {
        let stored = db.query(
            "SELECT odometer_km FROM vehicle_state WHERE vehicle_id=?", [.text(vehicleId)]
        ).first?.int(0)
        if let stored { return stored }
        let rows = db.query(
            "SELECT MAX(odometer_km) FROM fuel_fillup WHERE vehicle_id=?", [.text(vehicleId)]
        )
        let fuelOdo = (rows.first.map { $0.isNull(0) ? 0 : $0.int(0) }) ?? 0
        setOdometer(fuelOdo, vehicleId: vehicleId)
        return fuelOdo
    }

    func setOdometer(_ km: Int, vehicleId: String = VehicleStore.defaultVehicleID) {
        db.run(
            "INSERT OR REPLACE INTO vehicle_state(vehicle_id, odometer_km) VALUES (?, ?)",
            [.text(vehicleId), .from(km)]
        )
    }

    // MARK: - Fuel

    func fuelFills(vehicleId: String = VehicleStore.defaultVehicleID) -> [FuelFillup] {
        db.query(
            """
            SELECT id,sid,date_ms,litres,cost,odometer_km,location,vehicle_id FROM fuel_fillup \
            WHERE vehicle_id=? ORDER BY odometer_km DESC, date_ms DESC
            """,
            [.text(vehicleId)]
        ).map { row in
            FuelFillup(
                id: row.int64(0),
                dateMs: row.int64(2),
                litres: row.double(3),
                cost: row.double(4),
                odometerKm: row.int(5),
                location: row.string(6),
                sid: row.string(1),
                vehicleId: row.string(7).isEmpty ? VehicleStore.defaultVehicleID : row.string(7)
            )
        }
    }

    /// Insert or update by sid.
    func upsertFuel(_ fill: FuelFillup) {
        let changed = db.run(
            """
            UPDATE fuel_fillup SET sid=?, date_ms=?, litres=?, cost=?, odometer_km=?, location=?, vehicle_id=? \
            WHERE sid=?
            """,
            [
                .text(fill.sid), .int(fill.dateMs), .double(fill.litres), .double(fill.cost),
                .from(fill.odometerKm), .text(fill.location), .text(fill.vehicleId), .text(fill.sid),
            ]
        )
        if changed == 0 {
            db.run(
                """
                INSERT INTO fuel_fillup(sid, date_ms, litres, cost, odometer_km, location, vehicle_id) \
                VALUES (?, ?, ?, ?, ?, ?, ?)
                """,
                [
                    .text(fill.sid), .int(fill.dateMs), .double(fill.litres), .double(fill.cost),
                    .from(fill.odometerKm), .text(fill.location), .text(fill.vehicleId),
                ]
            )
        }
    }

    @discardableResult
    func deleteFuel(sid: String) -> Int {
        db.run("DELETE FROM fuel_fillup WHERE sid=?", [.text(sid)])
    }

    // MARK: - Expenses

    func expenses(vehicleId: String = VehicleStore.defaultVehicleID) -> [Expense] {
        db.query(
            """
            SELECT id,sid,date_ms,category,amount,note,vehicle_id FROM expense \
            WHERE vehicle_id=? ORDER BY date_ms DESC
            """,
            [.text(vehicleId)]
        ).map { row in
            Expense(
                id: row.int64(0),
                dateMs: row.int64(2),
                category: row.string(3),
                amount: row.double(4),
                note: row.string(5),
                sid: row.string(1),
                vehicleId: row.string(6).isEmpty ? VehicleStore.defaultVehicleID : row.string(6)
            )
        }
    }

    func upsertExpense(_ expense: Expense) {
        let changed = db.run(
            "UPDATE expense SET sid=?, date_ms=?, category=?, amount=?, note=?, vehicle_id=? WHERE sid=?",
            [
                .text(expense.sid), .int(expense.dateMs), .text(expense.category),
                .double(expense.amount), .text(expense.note), .text(expense.vehicleId), .text(expense.sid),
            ]
        )
        if changed == 0 {
            db.run(
                "INSERT INTO expense(sid, date_ms, category, amount, note, vehicle_id) VALUES (?, ?, ?, ?, ?, ?)",
                [
                    .text(expense.sid), .int(expense.dateMs), .text(expense.category),
                    .double(expense.amount), .text(expense.note), .text(expense.vehicleId),
                ]
            )
        }
    }

    @discardableResult
    func deleteExpense(sid: String) -> Int {
        db.run("DELETE FROM expense WHERE sid=?", [.text(sid)])
    }

    // MARK: - Maintenance

    func maintenanceItems(vehicleId: String = VehicleStore.defaultVehicleID) -> [MaintenanceItem] {
        let all = db.query(
            """
            SELECT id,sid,name,icon_key,interval_km,last_done_odo_km,last_done_date_ms,vehicle_id \
            FROM maintenance_item WHERE vehicle_id=? ORDER BY id ASC
            """,
            [.text(vehicleId)]
        ).map { row in
            MaintenanceItem(
                id: row.int64(0),
                name: row.string(2),
                iconKey: row.string(3),
                intervalKm: row.int(4),
                lastDoneOdoKm: row.int(5),
                lastDoneDateMs: row.int64(6),
                sid: row.string(1),
                vehicleId: row.string(7).isEmpty ? VehicleStore.defaultVehicleID : row.string(7)
            )
        }
        // Collapse duplicates by name (first-seen order preserved, as Kotlin's groupBy does),
        // keeping whichever copy is furthest along.
        var order: [String] = []
        var groups: [String: [MaintenanceItem]] = [:]
        for item in all {
            let key = item.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if groups[key] == nil {
                order.append(key)
                groups[key] = []
            }
            groups[key]?.append(item)
        }
        return order.compactMap { key -> MaintenanceItem? in
            guard let duplicates = groups[key], var best = duplicates.first else { return nil }
            // `maxWithOrNull` keeps the first element among equal candidates.
            for candidate in duplicates.dropFirst() {
                if (best.lastDoneOdoKm, best.lastDoneDateMs) < (candidate.lastDoneOdoKm, candidate.lastDoneDateMs) {
                    best = candidate
                }
            }
            return best
        }
    }

    func upsertMaintenance(_ item: MaintenanceItem) {
        let normalized = Self.normalizeOfficialDefault(item)
        let changed = db.run(
            """
            UPDATE maintenance_item SET sid=?, name=?, icon_key=?, interval_km=?, \
            last_done_odo_km=?, last_done_date_ms=?, vehicle_id=? WHERE sid=?
            """,
            [
                .text(normalized.sid), .text(normalized.name), .text(normalized.iconKey),
                .from(normalized.intervalKm), .from(normalized.lastDoneOdoKm),
                .int(normalized.lastDoneDateMs), .text(normalized.vehicleId), .text(normalized.sid),
            ]
        )
        if changed == 0 {
            db.run(
                """
                INSERT INTO maintenance_item \
                  (sid, name, icon_key, interval_km, last_done_odo_km, last_done_date_ms, vehicle_id) \
                VALUES (?, ?, ?, ?, ?, ?, ?)
                """,
                [
                    .text(normalized.sid), .text(normalized.name), .text(normalized.iconKey),
                    .from(normalized.intervalKm), .from(normalized.lastDoneOdoKm),
                    .int(normalized.lastDoneDateMs), .text(normalized.vehicleId),
                ]
            )
        }
    }

    static func normalizeOfficialDefault(_ item: MaintenanceItem) -> MaintenanceItem {
        guard item.vehicleId == VehicleStore.defaultVehicleID else { return item }
        var copy = item
        switch item.sid {
        case "seed-oil" where item.intervalKm == 5000,
             "seed-oilfilter" where item.intervalKm == 5000,
             "seed-airfilter" where item.intervalKm == 8000:
            copy.intervalKm = 10000
        case "seed-brakes" where item.intervalKm == 6000,
             "seed-brakes-rear" where item.intervalKm == 6000:
            copy.intervalKm = 10000
        case "seed-front-tyre" where item.intervalKm == 15000,
             "seed-rear-tyre" where item.intervalKm == 15000:
            copy.intervalKm = 10000
        case "seed-chain" where item.intervalKm == 15000:
            copy.name = "Drive chain"
            copy.intervalKm = 500
        default:
            return item
        }
        return copy
    }

    @discardableResult
    func deleteMaintenance(sid: String) -> Int {
        db.run("DELETE FROM maintenance_item WHERE sid=?", [.text(sid)])
    }

    // MARK: - Saved destinations

    func savedLocations() -> [SavedLocation] {
        db.query(
            "SELECT id,sid,name,lat,lng,note,created_ms FROM saved_location ORDER BY created_ms DESC"
        ).map { row in
            SavedLocation(
                id: row.int64(0),
                name: row.string(2),
                lat: row.double(3),
                lng: row.double(4),
                note: row.string(5),
                createdMs: row.int64(6),
                sid: row.string(1)
            )
        }
    }

    func upsertSaved(_ saved: SavedLocation) {
        let changed = db.run(
            "UPDATE saved_location SET sid=?, name=?, lat=?, lng=?, note=?, created_ms=? WHERE sid=?",
            [
                .text(saved.sid), .text(saved.name), .double(saved.lat), .double(saved.lng),
                .text(saved.note), .int(saved.createdMs), .text(saved.sid),
            ]
        )
        if changed == 0 {
            db.run(
                "INSERT INTO saved_location(sid, name, lat, lng, note, created_ms) VALUES (?, ?, ?, ?, ?, ?)",
                [
                    .text(saved.sid), .text(saved.name), .double(saved.lat), .double(saved.lng),
                    .text(saved.note), .int(saved.createdMs),
                ]
            )
        }
    }

    @discardableResult
    func deleteSaved(sid: String) -> Int {
        db.run("DELETE FROM saved_location WHERE sid=?", [.text(sid)])
    }

    // MARK: - Rides

    func rides() -> [Ride] {
        db.query(
            """
            SELECT id,sid,start_ms,end_ms,distance_m,duration_s,avg_speed,max_speed,\
            track,start_lat,start_lng,end_lat,end_lng FROM ride ORDER BY start_ms DESC
            """
        ).map { row in
            Ride(
                id: row.int64(0),
                startMs: row.int64(2),
                endMs: row.int64(3),
                distanceMeters: row.double(4),
                durationSec: row.int64(5),
                avgSpeedMps: row.double(6),
                maxSpeedMps: row.double(7),
                trackPolyline: row.string(8),
                startLat: row.double(9),
                startLng: row.double(10),
                endLat: row.double(11),
                endLng: row.double(12),
                sid: row.string(1)
            )
        }
    }

    func upsertRide(_ ride: Ride) {
        let values: [SQLValue] = [
            .text(ride.sid), .int(ride.startMs), .int(ride.endMs), .double(ride.distanceMeters),
            .int(ride.durationSec), .double(ride.avgSpeedMps), .double(ride.maxSpeedMps),
            .text(ride.trackPolyline), .double(ride.startLat), .double(ride.startLng),
            .double(ride.endLat), .double(ride.endLng),
        ]
        let changed = db.run(
            """
            UPDATE ride SET sid=?, start_ms=?, end_ms=?, distance_m=?, duration_s=?, avg_speed=?, \
            max_speed=?, track=?, start_lat=?, start_lng=?, end_lat=?, end_lng=? WHERE sid=?
            """,
            values + [.text(ride.sid)]
        )
        if changed == 0 {
            db.run(
                """
                INSERT INTO ride(sid, start_ms, end_ms, distance_m, duration_s, avg_speed, max_speed, \
                track, start_lat, start_lng, end_lat, end_lng) \
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                values
            )
        }
    }

    @discardableResult
    func deleteRide(sid: String) -> Int {
        db.run("DELETE FROM ride WHERE sid=?", [.text(sid)])
    }
}
