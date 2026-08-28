import XCTest
@testable import OpenDash

/// Port of `Himalayan450MaintenanceScheduleTest.kt`.
final class Himalayan450MaintenanceScheduleTests: XCTestCase {

    private func item(_ name: String, vehicleId: String = VehicleStore.defaultVehicleID) -> MaintenanceItem {
        MaintenanceItem(
            name: name,
            iconKey: "wrench",
            intervalKm: 1,
            lastDoneOdoKm: 0,
            lastDoneDateMs: 0,
            vehicleId: vehicleId
        )
    }

    func testReplacementItemsUseOfficialRecurringSchedule() throws {
        for name in ["Engine oil", "Oil filter", "Air filter"] {
            let schedule = try XCTUnwrap(Himalayan450MaintenanceSchedule.forItem(item(name)))
            XCTAssertEqual(schedule.action, .replace, name)
            XCTAssertEqual(schedule.intervalKm, 10_000, name)
            XCTAssertEqual(schedule.intervalMonths, 12, name)
        }
    }

    func testWearItemsAreInspectionsNotFixedReplacementClaims() throws {
        for name in ["Brake pads - front", "Brake pads - rear", "Front tyre", "Rear tyre"] {
            let schedule = try XCTUnwrap(Himalayan450MaintenanceSchedule.forItem(item(name)))
            XCTAssertEqual(schedule.action, .inspect, name)
            XCTAssertEqual(schedule.intervalKm, 10_000, name)
            XCTAssertEqual(schedule.intervalMonths, 12, name)
        }
    }

    func testDriveChainUsesFiveHundredKilometreMaintenanceSchedule() throws {
        let schedule = try XCTUnwrap(Himalayan450MaintenanceSchedule.forItem(item("Drive chain")))
        XCTAssertEqual(schedule.action, .maintain)
        XCTAssertEqual(schedule.intervalKm, 500)
        XCTAssertNil(schedule.intervalMonths)
    }

    func testManualIsNotClaimedForOtherVehicles() {
        XCTAssertNil(Himalayan450MaintenanceSchedule.forItem(item("Engine oil", vehicleId: "another-bike")))
    }

    func testUnknownItemsHaveNoOfficialSchedule() {
        XCTAssertNil(Himalayan450MaintenanceSchedule.forItem(item("Handlebar grips")))
    }
}

/// The due/tone maths behind the Garage list and the reminder notifier.
final class MaintenanceDueTests: XCTestCase {

    private let now = Int64(Date().timeIntervalSince1970 * 1000)

    private func oil(lastDoneOdoKm: Int, lastDoneDateMs: Int64? = nil) -> MaintenanceItem {
        MaintenanceItem(
            name: "Engine oil",
            iconKey: "drop",
            intervalKm: 10_000,
            lastDoneOdoKm: lastDoneOdoKm,
            lastDoneDateMs: lastDoneDateMs ?? now,
            sid: "seed-oil"
        )
    }

    func testFreshServiceIsNotDue() {
        let item = oil(lastDoneOdoKm: 10_000)
        XCTAssertEqual(MaintenanceDue.tone(item, odometer: 10_100, now: now), "ok")
        XCTAssertFalse(MaintenanceDue.isDue(item, odometer: 10_100, now: now))
    }

    func testRemainingKilometres() {
        XCTAssertEqual(MaintenanceDue.remainingKm(for: oil(lastDoneOdoKm: 10_000), odometer: 12_000), 8_000)
    }

    func testLastQuarterOfTheIntervalWarns() {
        let item = oil(lastDoneOdoKm: 0)
        XCTAssertEqual(MaintenanceDue.tone(item, odometer: 8_000, now: now), "warn")
        XCTAssertTrue(MaintenanceDue.isDue(item, odometer: 8_000, now: now))
    }

    func testPastTheIntervalAlerts() {
        let item = oil(lastDoneOdoKm: 0)
        XCTAssertEqual(MaintenanceDue.tone(item, odometer: 11_000, now: now), "alert")
        XCTAssertTrue(MaintenanceDue.line(for: item, odometer: 11_000, now: now).contains("overdue 1000 km"))
    }

    func testTimeIntervalAloneCanMakeAnItemDue() {
        // Serviced 11 months ago at the current odometer: distance is fine, the clock is not.
        let elevenMonthsAgo = Calendar.current.date(byAdding: .month, value: -11, to: Date()) ?? Date()
        let item = oil(lastDoneOdoKm: 10_000, lastDoneDateMs: Int64(elevenMonthsAgo.timeIntervalSince1970 * 1000))
        XCTAssertEqual(MaintenanceDue.tone(item, odometer: 10_100, now: now), "warn")
        XCTAssertTrue(MaintenanceDue.isDue(item, odometer: 10_100, now: now))
    }

    func testOverdueByDateIsReportedAsSuch() {
        let thirteenMonthsAgo = Calendar.current.date(byAdding: .month, value: -13, to: Date()) ?? Date()
        let item = oil(lastDoneOdoKm: 10_000, lastDoneDateMs: Int64(thirteenMonthsAgo.timeIntervalSince1970 * 1000))
        XCTAssertEqual(MaintenanceDue.tone(item, odometer: 10_100, now: now), "alert")
        XCTAssertEqual(MaintenanceDue.line(for: item, odometer: 10_100, now: now), "Engine oil — overdue by date")
    }

    func testDistanceOnlyItemsIgnoreTheCalendar() {
        let chain = MaintenanceItem(
            name: "Drive chain", iconKey: "chain", intervalKm: 500,
            lastDoneOdoKm: 0, lastDoneDateMs: 0, sid: "seed-chain"
        )
        XCTAssertEqual(MaintenanceDue.line(for: chain, odometer: 100, now: now), "Drive chain — due in 400 km")
    }

    func testBatchTitleCountsDueServices() {
        let item = oil(lastDoneOdoKm: 0)
        let text = MaintenanceDue.text(for: [item, item], odometer: 11_000, now: now)
        XCTAssertEqual(text.title, "2 services due")
        XCTAssertEqual(text.body.components(separatedBy: "\n").count, 2)

        let single = MaintenanceDue.text(for: [item], odometer: 11_000, now: now)
        XCTAssertEqual(single.title, "Maintenance due")
    }
}
