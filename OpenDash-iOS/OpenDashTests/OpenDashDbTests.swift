import XCTest
@testable import OpenDash

/// Port of `OpenDashDbMigrationTest.kt` plus round-trip coverage for every table.
final class OpenDashDbTests: XCTestCase {

    private var directory: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("opendash-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
        try super.tearDownWithError()
    }

    private func makeDb(_ name: String = "opendash.db") throws -> OpenDashDb {
        try OpenDashDb(path: directory.appendingPathComponent(name).path)
    }

    // MARK: - Fresh install

    func testFreshDatabaseIsAtTheCurrentSchemaVersion() throws {
        let db = try makeDb()
        XCTAssertEqual(db.db.userVersion, OpenDashDb.schemaVersion)
        XCTAssertEqual(db.db.userVersion, 7)
    }

    func testFreshDatabaseSeedsTheOfficialSchedule() throws {
        let items = try makeDb().maintenanceItems()
        XCTAssertEqual(items.count, 8)
        XCTAssertEqual(items.first?.sid, "seed-oil")
        XCTAssertEqual(items.first { $0.sid == "seed-oil" }?.intervalKm, 10_000)
        XCTAssertEqual(items.first { $0.sid == "seed-chain" }?.intervalKm, 500)
        XCTAssertEqual(items.first { $0.sid == "seed-chain" }?.name, "Drive chain")
    }

    func testFreshDatabaseSeedsTheDefaultOdometer() throws {
        XCTAssertEqual(try makeDb().odometer(), OpenDashDb.defaultOdometer)
    }

    func testOnlyTheDefaultVehicleIsSeeded() throws {
        let db = try makeDb()
        db.ensureMaintenanceForVehicle("another-bike")
        XCTAssertTrue(db.maintenanceItems(vehicleId: "another-bike").isEmpty)
    }

    // MARK: - Round trips

    func testFuelRoundTripAndOrdering() throws {
        let db = try makeDb()
        db.upsertFuel(FuelFillup(dateMs: 1_000, litres: 10, cost: 800, odometerKm: 400, location: "Shell", sid: "f1"))
        db.upsertFuel(FuelFillup(dateMs: 2_000, litres: 12, cost: 960, odometerKm: 700, location: "BP", sid: "f2"))

        XCTAssertEqual(db.fuelFills().map(\.sid), ["f2", "f1"], "highest odometer first")

        db.upsertFuel(FuelFillup(dateMs: 2_500, litres: 13, cost: 1_000, odometerKm: 700, location: "BP2", sid: "f2"))
        XCTAssertEqual(db.fuelFills().count, 2, "upsert by sid must not duplicate")
        XCTAssertEqual(db.fuelFills().first { $0.sid == "f2" }?.location, "BP2")

        db.deleteFuel(sid: "f1")
        XCTAssertEqual(db.fuelFills().count, 1)
    }

    func testExpenseRoundTripAndOrdering() throws {
        let db = try makeDb()
        db.upsertExpense(Expense(dateMs: 5_000, category: "Fuel", amount: 900, note: "n", sid: "e1"))
        db.upsertExpense(Expense(dateMs: 9_000, category: "Food", amount: 120, sid: "e2"))

        XCTAssertEqual(db.expenses().map(\.sid), ["e2", "e1"], "newest first")
        db.deleteExpense(sid: "e2")
        XCTAssertEqual(db.expenses().count, 1)
    }

    func testSavedLocationRoundTrip() throws {
        let db = try makeDb()
        db.upsertSaved(SavedLocation(name: "Home", lat: 12.9, lng: 77.6, createdMs: 10, sid: "s1"))
        db.upsertSaved(SavedLocation(name: "Work", lat: 13.0, lng: 77.7, note: "x", createdMs: 20, sid: "s2"))

        XCTAssertEqual(db.savedLocations().map(\.name), ["Work", "Home"], "newest first")
        db.deleteSaved(sid: "s1")
        XCTAssertEqual(db.savedLocations().count, 1)
    }

    func testRideRoundTrip() throws {
        let db = try makeDb()
        let ride = Ride(
            startMs: 1, endMs: 2, distanceMeters: 1_234.5, durationSec: 60,
            avgSpeedMps: 20, maxSpeedMps: 30, trackPolyline: "abc",
            startLat: 1, startLng: 2, endLat: 3, endLng: 4, sid: "r1"
        )
        db.upsertRide(ride)
        let stored = try XCTUnwrap(db.rides().first)
        XCTAssertEqual(stored.distanceMeters, 1_234.5)
        XCTAssertEqual(stored.endLng, 4)
        XCTAssertEqual(stored.trackPolyline, "abc")

        db.upsertRide(ride)
        XCTAssertEqual(db.rides().count, 1, "upsert by sid must not duplicate")
        db.deleteRide(sid: "r1")
        XCTAssertTrue(db.rides().isEmpty)
    }

    func testOdometerIsPerVehicle() throws {
        let db = try makeDb()
        db.setOdometer(999)
        db.setOdometer(1_200, vehicleId: "bike-2")
        XCTAssertEqual(db.odometer(), 999)
        XCTAssertEqual(db.odometer(vehicleId: "bike-2"), 1_200)
    }

    // MARK: - Normalisation

    func testLegacyOfficialIntervalsAreCorrectedOnWrite() throws {
        let db = try makeDb()
        var oil = try XCTUnwrap(db.maintenanceItems().first { $0.sid == "seed-oil" })
        oil.intervalKm = 5_000
        db.upsertMaintenance(oil)
        XCTAssertEqual(db.maintenanceItems().first { $0.sid == "seed-oil" }?.intervalKm, 10_000)
    }

    func testUserEditedIntervalsAreLeftAlone() throws {
        let db = try makeDb()
        var oil = try XCTUnwrap(db.maintenanceItems().first { $0.sid == "seed-oil" })
        oil.intervalKm = 7_500
        db.upsertMaintenance(oil)
        XCTAssertEqual(db.maintenanceItems().first { $0.sid == "seed-oil" }?.intervalKm, 7_500)
    }

    func testDuplicateNamesCollapseToTheFurthestAlongCopy() throws {
        let db = try makeDb()
        db.upsertMaintenance(
            MaintenanceItem(
                name: "Engine Oil", iconKey: "drop", intervalKm: 10_000,
                lastDoneOdoKm: 5_000, lastDoneDateMs: 1, sid: "dup-oil"
            )
        )
        let items = db.maintenanceItems()
        let oils = items.filter { $0.name.lowercased() == "engine oil" }
        XCTAssertEqual(oils.count, 1)
        XCTAssertEqual(oils.first?.lastDoneOdoKm, 5_000)
    }

    // MARK: - Migrations

    func testUpgradesLegacySchemasToCurrentVersionWithoutDroppingSeededRows() throws {
        for version in 1...6 {
            let path = directory.appendingPathComponent("legacy-v\(version).db").path
            try createLegacyDatabase(at: path, version: version)

            let db = try OpenDashDb(path: path)
            let raw = db.db

            XCTAssertEqual(raw.userVersion, 7, "version \(version)")
            XCTAssertTrue(hasColumn(raw, "fuel_fillup", "sid"), "fuel sid column v\(version)")
            XCTAssertTrue(hasColumn(raw, "fuel_fillup", "vehicle_id"), "fuel vehicle column v\(version)")
            XCTAssertTrue(hasColumn(raw, "maintenance_item", "vehicle_id"), "maintenance vehicle column v\(version)")
            XCTAssertTrue(hasTable(raw, "vehicle_state"), "vehicle state table v\(version)")
            XCTAssertTrue(hasTable(raw, "ride"), "ride table v\(version)")
            XCTAssertTrue(hasTable(raw, "expense"), "expense table v\(version)")
            XCTAssertEqual(count(raw, "fuel_fillup"), 1, "fuel row retained v\(version)")
            XCTAssertGreaterThanOrEqual(count(raw, "maintenance_item"), 1, "seed retained v\(version)")
            XCTAssertEqual(db.odometer(), 123, "odometer carried over v\(version)")

            if version >= 3 {
                XCTAssertEqual(
                    db.maintenanceItems().first { $0.sid == "seed-chain" }?.intervalKm, 500,
                    "legacy chain re-intervalled v\(version)"
                )
            }
        }
    }

    // MARK: - Legacy fixtures

    private func createLegacyDatabase(at path: String, version: Int) throws {
        let raw = try SQLiteDatabase(path: path)
        raw.exec("""
            CREATE TABLE fuel_fillup(id INTEGER PRIMARY KEY AUTOINCREMENT, date_ms INTEGER NOT NULL,
            litres REAL NOT NULL, cost REAL NOT NULL, odometer_km INTEGER NOT NULL,
            location TEXT NOT NULL DEFAULT '')
            """)
        raw.exec("""
            CREATE TABLE maintenance_item(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
            icon_key TEXT NOT NULL, interval_km INTEGER NOT NULL, last_done_odo_km INTEGER NOT NULL,
            last_done_date_ms INTEGER NOT NULL)
            """)
        raw.exec("CREATE TABLE bike_state(id INTEGER PRIMARY KEY, odometer_km INTEGER NOT NULL)")
        raw.exec("INSERT INTO bike_state(id, odometer_km) VALUES (0, 123)")
        raw.exec("""
            INSERT INTO fuel_fillup(date_ms, litres, cost, odometer_km, location)
            VALUES (1000, 10.0, 800.0, 123, 'test')
            """)
        raw.exec("""
            INSERT INTO maintenance_item(name, icon_key, interval_km, last_done_odo_km, last_done_date_ms)
            VALUES ('Chain sprocket', 'chain', 15000, 0, 1000)
            """)
        if version >= 2 {
            raw.exec("""
                CREATE TABLE saved_location(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
                lat REAL NOT NULL, lng REAL NOT NULL, note TEXT NOT NULL DEFAULT '',
                created_ms INTEGER NOT NULL)
                """)
        }
        if version >= 3 {
            raw.exec("ALTER TABLE fuel_fillup ADD COLUMN sid TEXT NOT NULL DEFAULT ''")
            raw.exec("ALTER TABLE maintenance_item ADD COLUMN sid TEXT NOT NULL DEFAULT ''")
            raw.exec("UPDATE fuel_fillup SET sid='legacy-fuel'")
            raw.exec("UPDATE maintenance_item SET sid='seed-chain'")
            if version >= 2 {
                raw.exec("ALTER TABLE saved_location ADD COLUMN sid TEXT NOT NULL DEFAULT ''")
            }
        }
        if version >= 4 {
            raw.exec("""
                CREATE TABLE ride(id INTEGER PRIMARY KEY AUTOINCREMENT, sid TEXT NOT NULL DEFAULT '',
                start_ms INTEGER NOT NULL, end_ms INTEGER NOT NULL, distance_m REAL NOT NULL,
                duration_s INTEGER NOT NULL, avg_speed REAL NOT NULL, max_speed REAL NOT NULL,
                track TEXT NOT NULL DEFAULT '', start_lat REAL NOT NULL DEFAULT 0,
                start_lng REAL NOT NULL DEFAULT 0, end_lat REAL NOT NULL DEFAULT 0,
                end_lng REAL NOT NULL DEFAULT 0)
                """)
        }
        if version >= 5 {
            raw.exec("""
                CREATE TABLE expense(id INTEGER PRIMARY KEY AUTOINCREMENT, sid TEXT NOT NULL DEFAULT '',
                date_ms INTEGER NOT NULL, category TEXT NOT NULL, amount REAL NOT NULL,
                note TEXT NOT NULL DEFAULT '')
                """)
        }
        if version >= 6 {
            raw.exec("ALTER TABLE fuel_fillup ADD COLUMN vehicle_id TEXT NOT NULL DEFAULT 'default'")
            raw.exec("ALTER TABLE maintenance_item ADD COLUMN vehicle_id TEXT NOT NULL DEFAULT 'default'")
            raw.exec("ALTER TABLE expense ADD COLUMN vehicle_id TEXT NOT NULL DEFAULT 'default'")
            raw.exec("CREATE TABLE vehicle_state(vehicle_id TEXT PRIMARY KEY, odometer_km INTEGER NOT NULL)")
        }
        raw.userVersion = version
    }

    private func hasColumn(_ db: SQLiteDatabase, _ table: String, _ column: String) -> Bool {
        db.query("PRAGMA table_info(\(table))").contains { $0.string(1) == column }
    }

    private func hasTable(_ db: SQLiteDatabase, _ table: String) -> Bool {
        !db.query("SELECT name FROM sqlite_master WHERE type='table' AND name=?", [.text(table)]).isEmpty
    }

    private func count(_ db: SQLiteDatabase, _ table: String) -> Int {
        db.query("SELECT COUNT(*) FROM \(table)").first?.int(0) ?? -1
    }
}
