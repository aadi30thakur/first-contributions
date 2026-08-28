import Foundation

/// Pure "is this service due?" rules, shared by the Garage screen and the reminder
/// scheduler. Split out of `MaintenanceNotifier` so the maths is testable without
/// UserNotifications.
enum MaintenanceDue {

    static let msPerDay = 86_400_000.0

    /// Calendar-months due date for an item, or nil when the manual gives no time interval.
    static func dueDateMs(for item: MaintenanceItem, months: Int, calendar: Calendar = .current) -> Int64? {
        let lastDone = Date(timeIntervalSince1970: Double(item.lastDoneDateMs) / 1000.0)
        guard let due = calendar.date(byAdding: .month, value: months, to: lastDone) else { return nil }
        return Int64(due.timeIntervalSince1970 * 1000)
    }

    /// Whole days left before the time-based interval expires; negative once overdue.
    static func remainingDays(
        for item: MaintenanceItem,
        months: Int,
        now: Int64,
        calendar: Calendar = .current
    ) -> Int64? {
        guard let dueAt = dueDateMs(for: item, months: months, calendar: calendar) else { return nil }
        return Int64(ceil(Double(dueAt - now) / msPerDay))
    }

    /// Distance left before the km interval expires; negative once overdue.
    static func remainingKm(for item: MaintenanceItem, odometer: Int) -> Int {
        item.lastDoneOdoKm + item.intervalKm - odometer
    }

    /// An item is "due" once it's within the last 25% of its interval — by distance, or by
    /// time when the official schedule gives a month interval. Matches the UI warn/alert tone.
    static func isDue(
        _ item: MaintenanceItem,
        odometer: Int,
        now: Int64 = Int64(Date().timeIntervalSince1970 * 1000),
        calendar: Calendar = .current
    ) -> Bool {
        let distanceDue = Double(remainingKm(for: item, odometer: odometer)) < Double(item.intervalKm) * 0.25
        guard let months = Himalayan450MaintenanceSchedule.forItem(item)?.intervalMonths else {
            return distanceDue
        }
        guard let days = remainingDays(for: item, months: months, now: now, calendar: calendar) else {
            return distanceDue
        }
        return distanceDue || Double(days) < Double(months) * 30 * 0.25
    }

    /// "ok" | "warn" | "alert" — the tone the Garage list paints a row with.
    static func tone(
        _ item: MaintenanceItem,
        odometer: Int,
        now: Int64 = Int64(Date().timeIntervalSince1970 * 1000),
        calendar: Calendar = .current
    ) -> String {
        let remaining = remainingKm(for: item, odometer: odometer)
        let months = Himalayan450MaintenanceSchedule.forItem(item)?.intervalMonths
        let days = months.flatMap { remainingDays(for: item, months: $0, now: now, calendar: calendar) }
        let timeWarning: Bool = {
            guard let months, let days else { return false }
            return Double(days) < Double(months) * 30 * 0.25
        }()
        if remaining < 0 || (days.map { $0 < 0 } ?? false) { return "alert" }
        if Double(remaining) < Double(item.intervalKm) * 0.25 || timeWarning { return "warn" }
        return "ok"
    }

    /// Notification body line for one due item.
    static func line(
        for item: MaintenanceItem,
        odometer: Int,
        now: Int64 = Int64(Date().timeIntervalSince1970 * 1000),
        calendar: Calendar = .current
    ) -> String {
        let remaining = remainingKm(for: item, odometer: odometer)
        let months = Himalayan450MaintenanceSchedule.forItem(item)?.intervalMonths
        let days = months.flatMap { remainingDays(for: item, months: $0, now: now, calendar: calendar) }
        if let days, days < 0 { return "\(item.name) — overdue by date" }
        if remaining < 0 { return "\(item.name) — overdue \(-remaining) km" }
        if let days { return "\(item.name) — due in \(remaining) km or \(max(0, days)) days" }
        return "\(item.name) — due in \(remaining) km"
    }

    /// Title + body for a batch of due items.
    static func text(
        for due: [MaintenanceItem],
        odometer: Int,
        now: Int64 = Int64(Date().timeIntervalSince1970 * 1000),
        calendar: Calendar = .current
    ) -> (title: String, body: String) {
        if due.count == 1 {
            return ("Maintenance due", line(for: due[0], odometer: odometer, now: now, calendar: calendar))
        }
        let body = due.map { line(for: $0, odometer: odometer, now: now, calendar: calendar) }
            .joined(separator: "\n")
        return ("\(due.count) services due", body)
    }
}
