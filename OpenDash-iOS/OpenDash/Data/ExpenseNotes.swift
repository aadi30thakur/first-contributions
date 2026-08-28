import Foundation

/// Shared date formats for expenses. The Android build uses `SimpleDateFormat` with the
/// device locale for display and a fixed list for import; these mirror that.
enum ExpenseDates {
    static let separator = " · "

    static func displayDate(_ ms: Int64) -> String {
        formatter("d-MMM-yyyy").string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }

    static func displayTime(_ ms: Int64) -> String {
        formatter("hh:mm a").string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }

    static func formatter(_ pattern: String, locale: Locale = .current) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateFormat = pattern
        formatter.isLenient = false
        return formatter
    }

    /// "d-MMM-yyyy" + "hh:mm a" back to epoch millis, as the add/edit expense sheet writes it.
    static func parseDateTime(date: String, time: String) -> Int64? {
        let combined = "\(date.trimmingCharacters(in: .whitespaces)) \(time.trimmingCharacters(in: .whitespaces))"
        for locale in [Locale.current, Locale(identifier: "en_US_POSIX")] {
            if let parsed = formatter("d-MMM-yyyy hh:mm a", locale: locale).date(from: combined) {
                return Int64(parsed.timeIntervalSince1970 * 1000)
            }
        }
        return nil
    }

    /// Import-side date parsing: the Android format list, tried against the device locale
    /// and then a fixed English locale so a CSV exported on another phone still loads.
    static func parseImportDate(_ value: String) -> Int64? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let patterns = ["yyyy-MM-dd", "d-MMM-yyyy", "d-MMM-yyyy hh:mm a", "dd/MM/yyyy", "dd-MM-yyyy"]
        for pattern in patterns {
            for locale in [Locale.current, Locale(identifier: "en_US_POSIX")] {
                if let parsed = formatter(pattern, locale: locale).date(from: trimmed) {
                    return Int64(parsed.timeIntervalSince1970 * 1000)
                }
            }
        }
        return nil
    }
}

/// The expense "note" is a ` · `-joined field list, so one text column carries the fuel and
/// repair detail the Android forms collect. These helpers build and read it back.
enum ExpenseNote {

    static let categories = ["Fuel", "Repairs", "Accessories", "Riding Gear", "Food", "Stay", "Transport", "Others"]

    private static let currencySymbols = RegexHelper(
        "[₹€£$]|\\b(INR|USD|EUR|GBP|AUD|CAD|SGD|AED)\\b",
        options: [.caseInsensitive]
    )

    private static let dateTimeStamp = RegexHelper(
        "\\d{1,2}-[A-Za-z]{3}-\\d{4}\\s+\\d{1,2}:\\d{2}\\s+[AP]M",
        options: [.caseInsensitive]
    )

    static func stripCurrencySymbols(_ value: String) -> String {
        var result = value
        for currency in OpenDashCurrency.allCases {
            result = result.replacingOccurrences(of: currency.symbol, with: "", options: .caseInsensitive)
            result = result.replacingOccurrences(of: currency.code, with: "", options: .caseInsensitive)
        }
        return RegexHelper("[₹€£$]").replacingMatches(in: result, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func parts(_ note: String) -> [String] {
        note.components(separatedBy: ExpenseDates.separator)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private static func value(after part: String) -> String {
        guard let index = part.firstIndex(of: ":") else { return "" }
        return String(part[part.index(after: index)...]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func hasPrefix(_ part: String, _ prefix: String) -> Bool {
        part.lowercased().hasPrefix(prefix.lowercased())
    }

    /// Structured fuel columns pulled back out of a note, for CSV export.
    static func fuelFields(_ note: String) -> [String: String] {
        var out: [String: String] = [:]
        for part in note.components(separatedBy: ExpenseDates.separator)
            .map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) }) {
            if hasPrefix(part, "Odometer:") {
                out["odometer"] = value(after: part)
                    .replacingOccurrences(of: "km", with: "", options: .caseInsensitive)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            } else if hasPrefix(part, "Distance covered:") {
                out["distance"] = value(after: part)
                    .replacingOccurrences(of: "km", with: "", options: .caseInsensitive)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            } else if hasPrefix(part, "Fuel price/L:") {
                out["price"] = stripCurrencySymbols(value(after: part))
            } else if hasPrefix(part, "Fuel:") {
                out["fuel"] = value(after: part)
                    .replacingOccurrences(of: "L", with: "", options: .caseInsensitive)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return out
    }

    /// Builds the note the add/edit expense sheet saves.
    static func build(
        category: String,
        date: String,
        time: String,
        vehicle: String,
        odometer: String,
        fuelQty: String,
        distanceCovered: String,
        fuelPricePerL: String,
        currency: OpenDashCurrency,
        fullTank: Bool,
        storeName: String,
        details: String,
        description: String,
        partsReplaced: Bool
    ) -> String {
        var out: [String] = ["\(date) \(time)"]
        func trimmed(_ value: String) -> String { value.trimmingCharacters(in: .whitespacesAndNewlines) }
        if category == "Fuel" {
            if !trimmed(vehicle).isEmpty { out.append("Vehicle: \(trimmed(vehicle))") }
            if !trimmed(odometer).isEmpty { out.append("Odometer: \(trimmed(odometer)) km") }
            if !trimmed(distanceCovered).isEmpty { out.append("Distance covered: \(trimmed(distanceCovered)) km") }
            if !trimmed(fuelQty).isEmpty { out.append("Fuel: \(trimmed(fuelQty)) L") }
            if !trimmed(fuelPricePerL).isEmpty {
                out.append("Fuel price/L: \(currency.symbol)\(trimmed(fuelPricePerL))")
            }
            out.append(fullTank ? "Full tank" : "Partial tank")
        }
        if category == "Repairs" { out.append(partsReplaced ? "Parts replaced" : "No parts replaced") }
        if !trimmed(storeName).isEmpty { out.append("Store: \(trimmed(storeName))") }
        if !trimmed(details).isEmpty { out.append(trimmed(details)) }
        if !trimmed(description).isEmpty { out.append(trimmed(description)) }
        return out.joined(separator: ExpenseDates.separator)
    }

    /// The note assembled for a fuel-shaped CSV import row.
    static func buildFuelImportNote(
        date: String,
        odometer: String,
        distance: String,
        fuel: String,
        fuelPrice: String,
        note: String
    ) -> String {
        var out: [String] = []
        func trimmed(_ value: String) -> String { value.trimmingCharacters(in: .whitespacesAndNewlines) }
        if !date.isEmpty { out.append(date) }
        if !odometer.isEmpty { out.append("Odometer: \(trimmed(odometer)) km") }
        if !distance.isEmpty { out.append("Distance covered: \(trimmed(distance)) km") }
        if !fuel.isEmpty { out.append("Fuel: \(trimmed(fuel)) L") }
        if !fuelPrice.isEmpty { out.append("Fuel price/L: \(trimmed(fuelPrice))") }
        if !note.isEmpty { out.append(trimmed(note)) }
        return out.joined(separator: ExpenseDates.separator)
    }

    /// One-line summary shown under an expense row in the list.
    static func summary(_ expense: Expense, currency: OpenDashCurrency) -> String {
        guard !expense.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return ExpenseDates.displayDate(expense.dateMs)
        }
        let allParts = parts(expense.note)
        if expense.category == "Fuel" {
            let odometer = allParts.first { hasPrefix($0, "Odometer:") }
            let distance = allParts.first { hasPrefix($0, "Distance covered:") }
            let fuel = allParts.first { hasPrefix($0, "Fuel:") }
            let price = allParts.first { hasPrefix($0, "Fuel price/L:") }
                .map { stripCurrencySymbols(value(after: $0)) }
                .flatMap { $0.isEmpty ? nil : "Fuel price/L: \(currency.symbol)\($0)" }
            let tank = allParts.first {
                $0.caseInsensitiveCompare("Full tank") == .orderedSame
                    || $0.caseInsensitiveCompare("Partial tank") == .orderedSame
            }
            let joined = [odometer, distance, fuel, price, tank]
                .compactMap { $0 }
                .joined(separator: ExpenseDates.separator)
            return joined.isEmpty ? ExpenseDates.displayDate(expense.dateMs) : joined
        }
        let joined = Array(allParts.drop(while: { dateTimeStamp.matches($0) }))
            .joined(separator: ExpenseDates.separator)
        return joined.isEmpty ? ExpenseDates.displayDate(expense.dateMs) : joined
    }

    static func normalizeCategory(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return categories.first { $0.caseInsensitiveCompare(trimmed) == .orderedSame } ?? "Others"
    }
}

/// The add/edit expense sheet's field values, recovered from a saved note.
struct ExpenseFormState: Equatable {
    var category: String
    var odometer: String = ""
    var fuelQty: String = ""
    var distanceCovered: String = ""
    var fuelPricePerL: String = ""
    var fullTank: Bool = false
    var storeName: String = ""
    var details: String = ""
    var description: String = ""
    var partsReplaced: Bool = true

    static func from(_ expense: Expense) -> ExpenseFormState {
        let stamp = RegexHelper(
            "\\d{1,2}-[A-Za-z]{3}-\\d{4}\\s+\\d{1,2}:\\d{2}\\s+[AP]M",
            options: [.caseInsensitive]
        )
        func hasPrefix(_ part: String, _ prefix: String) -> Bool {
            part.lowercased().hasPrefix(prefix.lowercased())
        }
        func value(after part: String) -> String {
            guard let index = part.firstIndex(of: ":") else { return "" }
            return String(part[part.index(after: index)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        var state = ExpenseFormState(category: expense.category)
        var leftovers: [String] = []
        for part in ExpenseNote.parts(expense.note) {
            if stamp.matches(part) { continue }
            if hasPrefix(part, "Vehicle:") { continue }
            if hasPrefix(part, "Odometer:") {
                state.odometer = value(after: part)
                    .replacingOccurrences(of: "km", with: "", options: .caseInsensitive)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            } else if hasPrefix(part, "Distance covered:") {
                state.distanceCovered = value(after: part)
                    .replacingOccurrences(of: "km", with: "", options: .caseInsensitive)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            } else if hasPrefix(part, "Fuel price/L:") {
                state.fuelPricePerL = ExpenseNote.stripCurrencySymbols(value(after: part))
            } else if hasPrefix(part, "Fuel:") {
                state.fuelQty = value(after: part)
                    .replacingOccurrences(of: "L", with: "", options: .caseInsensitive)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            } else if part.caseInsensitiveCompare("Full tank") == .orderedSame {
                state.fullTank = true
            } else if part.caseInsensitiveCompare("Partial tank") == .orderedSame {
                state.fullTank = false
            } else if part.caseInsensitiveCompare("Parts replaced") == .orderedSame {
                state.partsReplaced = true
            } else if part.caseInsensitiveCompare("No parts replaced") == .orderedSame {
                state.partsReplaced = false
            } else if hasPrefix(part, "Store:") {
                state.storeName = value(after: part)
            } else {
                leftovers.append(part)
            }
        }
        let detailCategories: Set<String> = ["Repairs", "Accessories", "Riding Gear"]
        state.details = detailCategories.contains(expense.category) ? (leftovers.first ?? "") : ""
        state.description = state.details.isEmpty
            ? leftovers.joined(separator: ExpenseDates.separator)
            : Array(leftovers.dropFirst()).joined(separator: ExpenseDates.separator)
        return state
    }
}

/// CSV import, matching the Android importer's header detection, column fallbacks and
/// fuel-shaped-row handling exactly.
enum ExpenseCsvImporter {

    struct Result {
        var expenses: [Expense] = []
        var error: String?
    }

    private static let currencySymbols = RegexHelper(
        "[₹€£$]|\\b(INR|USD|EUR|GBP|AUD|CAD|SGD|AED)\\b",
        options: [.caseInsensitive]
    )

    private static let headerKeys: Set<String> = ["date", "category", "amount", "note", "odometer_km", "cost_rs"]
    private static let fuelKeys: Set<String> = ["odometer_km", "fuel_l", "cost_rs", "fuel_price_per_l_rs"]

    static func parse(_ raw: String, vehicleId: String, now: Int64 = SyncRepository.nowMs()) -> Result {
        let rows = raw
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard let first = rows.first else { return Result(error: "CSV file is empty") }

        let header = parseLine(first).map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        let hasHeader = header.contains { headerKeys.contains($0) }
        let dataRows = hasHeader ? Array(rows.dropFirst()) : rows
        let fuelShaped = hasHeader && header.contains { fuelKeys.contains($0) }

        var expenses: [Expense] = []
        for line in dataRows {
            let cells = parseLine(line)
            if cells.isEmpty { continue }
            func value(_ key: String, _ fallbackIndex: Int) -> String {
                let index = hasHeader ? (header.firstIndex(of: key) ?? fallbackIndex) : fallbackIndex
                guard index >= 0, index < cells.count else { return "" }
                return cells[index].trimmingCharacters(in: .whitespaces)
            }

            let date = value("date", 0)
            let odometer = value("odometer_km", 1)
            let distance = value("distance_covered_km", 2)
            let fuel = value("fuel_l", 3)
            let cost = value("cost_rs", 4)
            let fuelPrice = value("fuel_price_per_l_rs", 5)
            let categoryRaw = value("category", 6)
            let noteRaw = value("note", 7)

            let category = ExpenseNote.normalizeCategory(
                fuelShaped && categoryRaw.isEmpty ? "Fuel" : categoryRaw
            )
            let amountRaw = fuelShaped ? cost : value("amount", 2)
            let cleanedAmount = currencySymbols
                .replacingMatches(in: amountRaw.replacingOccurrences(of: "₹", with: ""), with: "")
                .replacingOccurrences(of: ",", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard let amount = Double(cleanedAmount), amount > 0 else { continue }

            let note: String
            if fuelShaped {
                note = ExpenseNote.buildFuelImportNote(
                    date: date, odometer: odometer, distance: distance,
                    fuel: fuel, fuelPrice: fuelPrice, note: noteRaw
                )
            } else {
                note = noteRaw.isEmpty ? value("note", 3) : noteRaw
            }

            expenses.append(
                Expense(
                    dateMs: ExpenseDates.parseImportDate(date) ?? now,
                    category: category,
                    amount: amount,
                    note: note,
                    vehicleId: vehicleId
                )
            )
        }
        return expenses.isEmpty ? Result(error: "No valid expenses found") : Result(expenses: expenses)
    }

    /// RFC-4180-ish splitter: honours quoted cells and doubled quotes.
    static func parseLine(_ line: String) -> [String] {
        var out: [String] = []
        var cell = ""
        var quoted = false
        let characters = Array(line)
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if character == "\"", quoted, index + 1 < characters.count, characters[index + 1] == "\"" {
                cell.append("\"")
                index += 1
            } else if character == "\"" {
                quoted.toggle()
            } else if character == ",", !quoted {
                out.append(cell)
                cell = ""
            } else {
                cell.append(character)
            }
            index += 1
        }
        out.append(cell)
        return out
    }
}
