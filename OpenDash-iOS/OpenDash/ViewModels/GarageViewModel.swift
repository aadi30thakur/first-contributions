import Combine
import Foundation

struct FuelRow: Identifiable, Hashable {
    let fill: FuelFillup
    let kmpl: Double?

    var id: String { fill.sid.isEmpty ? String(fill.id) : fill.sid }
}

struct MaintRow: Identifiable, Hashable {
    let item: MaintenanceItem
    let remainingKm: Int
    let remainingDays: Int64?
    let tone: String
    let officialSchedule: OfficialMaintenanceSchedule?

    var id: String { item.sid.isEmpty ? String(item.id) : item.sid }
}

struct GarageUi: Equatable {
    var activeVehicleId: String = VehicleStore.defaultVehicleID
    var activeVehicleName: String = "Himalayan 450"
    var odometerKm: Int = 0
    /// Newest first; `kmpl` is measured against the prior fill.
    var fuel: [FuelRow] = []
    var maint: [MaintRow] = []
    var expenses: [Expense] = []
    var avgKmpl30: Double?
    var avgKmplLast5: Double?
    var spent30: Double = 0
    var litres30: Double = 0
    var fills30: Int = 0
    var expensesTotal: Double = 0
    var expenses30: Double = 0
}

@MainActor
final class GarageViewModel: ObservableObject {

    @Published private(set) var ui = GarageUi()

    private let repo: SyncRepository
    private let vehicles: VehicleStore
    private let observers = ObserverBag()

    init(repo: SyncRepository = .shared, vehicles: VehicleStore = .shared) {
        self.repo = repo
        self.vehicles = vehicles
        vehicles.initialize()
        reload()
        // Reload whenever local OR synced-from-cloud data changes.
        observe(.openDashDataChanged) { [weak self] in self?.reload() }
        // Seed the new vehicle's intervals, then reload, exactly as the Android VM does.
        observe(.openDashVehiclesChanged) { [weak self] in
            guard let self else { return }
            let vehicleId = self.vehicles.activeVehicleId
            self.repo.async { self.repo.ensureMaintenance(vehicleId: vehicleId) }
            self.reload()
        }
    }

    private func observe(_ name: Notification.Name, _ handler: @escaping @MainActor () -> Void) {
        observers.observe(name) { MainActor.assumeIsolated { handler() } }
    }

    func reload() {
        let repo = repo
        let vehicles = vehicles
        Task.detached(priority: .userInitiated) {
            let computed = Self.compute(repo: repo, vehicles: vehicles)
            await MainActor.run { self.ui = computed }
            // Buzz if a service just crossed into "due" (de-duped inside the notifier).
            MaintenanceNotifier.check(items: computed.maint.map(\.item), odometer: computed.odometerKm)
        }
    }

    nonisolated private static func compute(repo: SyncRepository, vehicles: VehicleStore) -> GarageUi {
        let vehicle = vehicles.activeVehicle()
        let fills = repo.fuelFills(vehicleId: vehicle.id)   // highest odometer (newest) first
        let odo = max(repo.odometer(vehicleId: vehicle.id), fills.map(\.odometerKm).max() ?? 0)
        let expenses = repo.expenses(vehicleId: vehicle.id)
        let fuelRows: [FuelRow] = fills.enumerated().map { index, fill in
            let previous = index + 1 < fills.count ? fills[index + 1] : nil   // next-lower odometer fill
            let kmpl: Double?
            if let previous, fill.litres > 0, fill.odometerKm > previous.odometerKm {
                kmpl = Double(fill.odometerKm - previous.odometerKm) / fill.litres
            } else {
                kmpl = nil
            }
            return FuelRow(fill: fill, kmpl: kmpl)
        }
        let now = SyncRepository.nowMs()
        let cutoff = now - 30 * 24 * 3600 * 1000
        let recent = fuelRows.filter { $0.fill.dateMs >= cutoff }
        let kmpls = recent.compactMap(\.kmpl)
        let maint: [MaintRow] = repo.maintenanceItems(vehicleId: vehicle.id).map { item in
            let official = Himalayan450MaintenanceSchedule.forItem(item)
            let remaining = MaintenanceDue.remainingKm(for: item, odometer: odo)
            let remainingDays = official?.intervalMonths.flatMap {
                MaintenanceDue.remainingDays(for: item, months: $0, now: now)
            }
            return MaintRow(
                item: item,
                remainingKm: remaining,
                remainingDays: remainingDays,
                tone: MaintenanceDue.tone(item, odometer: odo, now: now),
                officialSchedule: official
            )
        }
        let lastFive = fuelRows.compactMap(\.kmpl).prefix(5)
        return GarageUi(
            activeVehicleId: vehicle.id,
            activeVehicleName: vehicle.title,
            odometerKm: odo,
            fuel: fuelRows,
            maint: maint,
            expenses: expenses,
            avgKmpl30: kmpls.isEmpty ? nil : kmpls.reduce(0, +) / Double(kmpls.count),
            avgKmplLast5: lastFive.isEmpty ? nil : lastFive.reduce(0, +) / Double(lastFive.count),
            spent30: recent.reduce(0) { $0 + $1.fill.cost },
            litres30: recent.reduce(0) { $0 + $1.fill.litres },
            fills30: recent.count,
            expensesTotal: expenses.reduce(0) { $0 + $1.amount },
            expenses30: expenses.filter { $0.dateMs >= cutoff }.reduce(0) { $0 + $1.amount }
        )
    }

    // MARK: - Mutations

    func addFuel(litres: Double, cost: Double, odometerKm: Int, location: String) {
        repo.async { self.repo.addFuel(litres: litres, cost: cost, odoKm: odometerKm, location: location) }
    }

    func deleteFuel(_ fill: FuelFillup) {
        repo.async { self.repo.deleteFuel(fill) }
    }

    func addExpense(category: String, amount: Double, note: String, dateMs: Int64? = nil) {
        repo.async { self.repo.addExpense(category: category, amount: amount, note: note, dateMs: dateMs) }
    }

    func updateExpense(_ expense: Expense, category: String, amount: Double, note: String, dateMs: Int64) {
        repo.async {
            var updated = expense
            updated.category = category
            updated.amount = amount
            updated.note = note
            updated.dateMs = dateMs
            self.repo.upsertExpense(updated)
        }
    }

    func duplicateExpense(_ expense: Expense) {
        repo.async {
            self.repo.addExpense(
                category: expense.category,
                amount: expense.amount,
                note: expense.note,
                dateMs: expense.dateMs,
                vehicleId: expense.vehicleId
            )
        }
    }

    func deleteExpense(_ expense: Expense) {
        repo.async { self.repo.deleteExpense(expense) }
    }

    func markServiceDone(_ item: MaintenanceItem, odoKm: Int) {
        repo.async { self.repo.markServiceDone(item, odoKm: odoKm) }
    }

    func logService(_ item: MaintenanceItem, odoKm: Int, intervalKm: Int) {
        repo.async { self.repo.logService(item, odoKm: odoKm, intervalKm: intervalKm) }
    }

    func addService(name: String, iconKey: String, intervalKm: Int) {
        repo.async {
            self.repo.addMaintenance(
                name: name, icon: iconKey, intervalKm: intervalKm, lastDoneOdoKm: self.repo.odometer()
            )
        }
    }

    func deleteService(_ item: MaintenanceItem) {
        repo.async { self.repo.deleteMaintenance(item) }
    }

    func setOdometer(_ km: Int) {
        repo.async { self.repo.setOdometer(km) }
    }

    // MARK: - Export

    func exportExpensesCsv(
        _ expenses: [Expense]? = nil,
        periodLabel: String = "all-time",
        currency: OpenDashCurrency = .inr
    ) throws -> URL {
        let selected = expenses ?? repo.expenses()
        let url = Self.exportFile("opendash-expenses-\(periodLabel).csv")
        var text = "Date,Odometer_km,Distance_Covered_km,Fuel_L,Cost_\(currency.code),"
            + "Fuel_Price_per_L_\(currency.code),Category,Note\n"
        for expense in selected {
            let fuel = ExpenseNote.fuelFields(expense.note)
            let cells = [
                Self.exportDate(expense.dateMs),
                fuel["odometer"] ?? "",
                fuel["distance"] ?? "",
                fuel["fuel"] ?? "",
                String(format: "%.2f", expense.amount),
                fuel["price"] ?? "",
                expense.category,
                expense.note,
            ]
            text += cells.map(Self.csvCell).joined(separator: ",") + "\n"
        }
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    func exportExpensesDoc(
        _ expenses: [Expense]? = nil,
        periodLabel: String = "All time",
        currency: OpenDashCurrency = .inr
    ) throws -> URL {
        let selected = expenses ?? repo.expenses()
        let fileLabel = periodLabel.lowercased().replacingOccurrences(of: " ", with: "-")
        let url = Self.exportFile("opendash-expenses-\(fileLabel).doc")
        let total = selected.reduce(0) { $0 + $1.amount }
        var text = "<html><head><meta charset=\"utf-8\"><title>OpenDash Expenses</title></head><body>\n"
        text += "<h1>OpenDash Expenses - \(Self.html(periodLabel))</h1>\n"
        text += "<p>Total: \(Self.html(formatCurrencyAmount(total, currency, decimals: 2)))</p>\n"
        text += "<table border=\"1\" cellspacing=\"0\" cellpadding=\"6\">\n"
        text += "<tr><th>Date</th><th>Category</th><th>Amount</th><th>Note</th></tr>\n"
        for expense in selected {
            text += "<tr><td>\(Self.exportDate(expense.dateMs))</td>"
                + "<td>\(Self.html(expense.category))</td>"
                + "<td>\(Self.html(formatCurrencyAmount(expense.amount, currency, decimals: 2)))</td>"
                + "<td>\(Self.html(expense.note))</td></tr>\n"
        }
        text += "</table></body></html>\n"
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private static func exportFile(_ name: String) -> URL {
        let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("exports", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent(name)
    }

    private static func exportDate(_ ms: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }

    private static func csvCell(_ value: String) -> String {
        "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static func html(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    // MARK: - Import

    /// Returns (imported count, error message).
    func importExpensesCsv(from url: URL) -> (Int, String?) {
        let needsScope = url.startAccessingSecurityScopedResource()
        defer { if needsScope { url.stopAccessingSecurityScopedResource() } }
        guard let raw = try? String(contentsOf: url, encoding: .utf8) else {
            return (0, "Could not read the CSV file")
        }
        let result = ExpenseCsvImporter.parse(raw, vehicleId: vehicles.activeVehicleId)
        guard !result.expenses.isEmpty else { return (0, result.error ?? "No valid expenses found") }
        let repo = repo
        for expense in result.expenses {
            repo.addExpense(
                category: expense.category,
                amount: expense.amount,
                note: expense.note,
                dateMs: expense.dateMs,
                vehicleId: expense.vehicleId
            )
        }
        return (result.expenses.count, nil)
    }
}
