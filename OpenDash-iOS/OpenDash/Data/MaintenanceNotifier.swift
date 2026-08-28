import Foundation
import UserNotifications

/// Posts a reminder when a maintenance item comes due. There's no continuous background
/// service (lean, single-user app), so this is called whenever the data changes — on app
/// open and after any odometer/service edit (see `GarageViewModel` and `OpenDashApp`).
///
/// De-dupe: we remember which items we've already flagged as due, so we only buzz when a
/// NEW item crosses into due — not on every reload. Servicing an item clears it, so it can
/// remind again next interval.
enum MaintenanceNotifier {

    private static let categoryID = "maintenance"
    private static let requestID = "opendash.maintenance.4201"
    private static let keyNotified = "maint_notify.notified_sids"

    static func requestAuthorizationIfNeeded() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            guard settings.authorizationStatus == .notDetermined else { return }
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, error in
                if let error {
                    DebugLog.w("MaintenanceNotifier") { "authorization failed: \(error.localizedDescription)" }
                }
            }
        }
    }

    static func check(
        items: [MaintenanceItem],
        odometer: Int,
        defaults: UserDefaults = .standard,
        center: UNUserNotificationCenter = .current()
    ) {
        let due = items.filter { MaintenanceDue.isDue($0, odometer: odometer) }
        let dueSids = Set(due.map(\.sid))

        let notified = Set(defaults.stringArray(forKey: keyNotified) ?? [])
        // Drop serviced items from the remembered set so they can remind again next interval,
        // but keep still-due items we've ALREADY flagged. Crucially, don't mark newly-due items
        // as notified until we actually post — otherwise a reminder is lost when notifications
        // are off, and never fires once they're turned on.
        let stillKnownDue = notified.intersection(dueSids)
        let newlyDue = dueSids.subtracting(notified)

        guard !newlyDue.isEmpty else {
            defaults.set(Array(stillKnownDue), forKey: keyNotified)
            return
        }

        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
                // Not flagged → can fire later, once the rider allows notifications.
                defaults.set(Array(stillKnownDue), forKey: keyNotified)
                return
            }
            // Posting now → remember all due.
            defaults.set(Array(dueSids), forKey: keyNotified)

            let text = MaintenanceDue.text(for: due, odometer: odometer)
            let content = UNMutableNotificationContent()
            content.title = text.title
            content.body = text.body
            content.sound = .default
            content.categoryIdentifier = categoryID

            let request = UNNotificationRequest(identifier: requestID, content: content, trigger: nil)
            center.add(request) { error in
                if let error {
                    DebugLog.w("MaintenanceNotifier") { "notify failed: \(error.localizedDescription)" }
                }
            }
        }
    }
}
