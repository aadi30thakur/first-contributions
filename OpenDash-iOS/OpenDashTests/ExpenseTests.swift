import XCTest
@testable import OpenDash

/// The ` · `-joined expense note format, shared by the add/edit form, the list summary and
/// CSV export/import.
final class ExpenseNoteTests: XCTestCase {

    func testBuildsAFuelNote() {
        let note = ExpenseNote.build(
            category: "Fuel",
            date: "4-Jul-2025",
            time: "09:30 AM",
            vehicle: "Himalayan 450",
            odometer: "12000",
            fuelQty: "9.5",
            distanceCovered: "310",
            fuelPricePerL: "104.2",
            currency: .inr,
            fullTank: true,
            storeName: "HP Petrol",
            details: "",
            description: "morning fill",
            partsReplaced: true
        )
        XCTAssertEqual(
            note,
            "4-Jul-2025 09:30 AM · Vehicle: Himalayan 450 · Odometer: 12000 km · "
                + "Distance covered: 310 km · Fuel: 9.5 L · Fuel price/L: ₹104.2 · Full tank · "
                + "Store: HP Petrol · morning fill"
        )
    }

    func testFuelFieldsAreRecoveredForCsvExport() {
        let note = "4-Jul-2025 09:30 AM · Odometer: 12000 km · Distance covered: 310 km · "
            + "Fuel: 9.5 L · Fuel price/L: ₹104.2 · Full tank"
        let fields = ExpenseNote.fuelFields(note)
        XCTAssertEqual(fields["odometer"], "12000")
        XCTAssertEqual(fields["distance"], "310")
        XCTAssertEqual(fields["fuel"], "9.5")
        XCTAssertEqual(fields["price"], "104.2")
    }

    func testFuelPrefixDoesNotSwallowTheFuelPriceField() {
        let fields = ExpenseNote.fuelFields("Fuel price/L: ₹104.2")
        XCTAssertNil(fields["fuel"])
        XCTAssertEqual(fields["price"], "104.2")
    }

    func testRepairNoteRecordsPartsReplaced() {
        let note = ExpenseNote.build(
            category: "Repairs", date: "1-Jan-2025", time: "10:00 AM", vehicle: "X",
            odometer: "", fuelQty: "", distanceCovered: "", fuelPricePerL: "",
            currency: .inr, fullTank: false, storeName: "Service Centre",
            details: "Clutch cable", description: "", partsReplaced: false
        )
        XCTAssertEqual(note, "1-Jan-2025 10:00 AM · No parts replaced · Store: Service Centre · Clutch cable")
    }

    func testFormStateRoundTripsARepairNote() {
        let expense = Expense(
            dateMs: 0,
            category: "Repairs",
            amount: 1_200,
            note: "1-Jan-2025 10:00 AM · Parts replaced · Store: Service Centre · Clutch cable · went well"
        )
        let state = ExpenseFormState.from(expense)
        XCTAssertEqual(state.category, "Repairs")
        XCTAssertTrue(state.partsReplaced)
        XCTAssertEqual(state.storeName, "Service Centre")
        XCTAssertEqual(state.details, "Clutch cable")
        XCTAssertEqual(state.description, "went well")
    }

    func testFormStateRoundTripsAFuelNote() {
        let expense = Expense(
            dateMs: 0,
            category: "Fuel",
            amount: 990,
            note: "4-Jul-2025 09:30 AM · Vehicle: Himalayan 450 · Odometer: 12000 km · "
                + "Distance covered: 310 km · Fuel: 9.5 L · Fuel price/L: ₹104.2 · Full tank"
        )
        let state = ExpenseFormState.from(expense)
        XCTAssertEqual(state.odometer, "12000")
        XCTAssertEqual(state.distanceCovered, "310")
        XCTAssertEqual(state.fuelQty, "9.5")
        XCTAssertEqual(state.fuelPricePerL, "104.2")
        XCTAssertTrue(state.fullTank)
        XCTAssertEqual(state.description, "")
    }

    func testSummaryDropsTheLeadingTimestamp() {
        let expense = Expense(
            dateMs: 0, category: "Food", amount: 220,
            note: "4-Jul-2025 09:30 AM · Store: Dhaba · thali"
        )
        XCTAssertEqual(ExpenseNote.summary(expense, currency: .inr), "Store: Dhaba · thali")
    }

    func testSummaryFallsBackToTheDateForABlankNote() {
        let expense = Expense(dateMs: 1_700_000_000_000, category: "Food", amount: 1, note: "  ")
        XCTAssertEqual(
            ExpenseNote.summary(expense, currency: .inr),
            ExpenseDates.displayDate(1_700_000_000_000)
        )
    }

    func testCategoryNormalisation() {
        XCTAssertEqual(ExpenseNote.normalizeCategory("fuel"), "Fuel")
        XCTAssertEqual(ExpenseNote.normalizeCategory("  Riding Gear "), "Riding Gear")
        XCTAssertEqual(ExpenseNote.normalizeCategory("Nonsense"), "Others")
        XCTAssertEqual(ExpenseNote.normalizeCategory(""), "Others")
    }

    func testCurrencySymbolStripping() {
        XCTAssertEqual(ExpenseNote.stripCurrencySymbols("₹104.2"), "104.2")
        XCTAssertEqual(ExpenseNote.stripCurrencySymbols("AED 88"), "88")
        XCTAssertEqual(ExpenseNote.stripCurrencySymbols("$12"), "12")
    }
}

/// CSV import, matching the Android importer's header detection and column fallbacks.
final class ExpenseCsvImporterTests: XCTestCase {

    func testParsesTheAppsOwnExportFormat() throws {
        let csv = """
        Date,Odometer_km,Distance_Covered_km,Fuel_L,Cost_INR,Fuel_Price_per_L_INR,Category,Note
        "2025-07-04","12000","310","9.5","990.00","104.2","Fuel","4-Jul-2025 · Full tank"
        """
        let result = ExpenseCsvImporter.parse(csv, vehicleId: "default")
        XCTAssertNil(result.error)
        XCTAssertEqual(result.expenses.count, 1)
        let expense = try XCTUnwrap(result.expenses.first)
        XCTAssertEqual(expense.category, "Fuel")
        XCTAssertEqual(expense.amount, 990.0)
        XCTAssertTrue(expense.note.contains("Odometer: 12000 km"))
        XCTAssertTrue(expense.note.contains("Fuel: 9.5 L"))
    }

    func testParsesASimpleDateCategoryAmountNoteFile() throws {
        let csv = """
        Date,Category,Amount,Note
        2025-01-02,Food,250,Lunch
        2025-01-03,Nonsense,"1,500","Quoted, note"
        """
        let result = ExpenseCsvImporter.parse(csv, vehicleId: "v1")
        XCTAssertEqual(result.expenses.count, 2)
        XCTAssertEqual(result.expenses[0].category, "Food")
        XCTAssertEqual(result.expenses[0].amount, 250)
        XCTAssertEqual(result.expenses[0].note, "Lunch")
        XCTAssertEqual(result.expenses[1].category, "Others", "unknown categories fall back")
        XCTAssertEqual(result.expenses[1].amount, 1_500, "thousands separators are stripped")
        XCTAssertEqual(result.expenses[1].note, "Quoted, note")
        XCTAssertEqual(result.expenses[0].vehicleId, "v1")
    }

    func testCurrencySymbolsInAmountsAreStripped() {
        let csv = "Date,Category,Amount,Note\n2025-01-02,Food,₹250,Lunch"
        XCTAssertEqual(ExpenseCsvImporter.parse(csv, vehicleId: "default").expenses.first?.amount, 250)
    }

    func testRowsWithoutAPositiveAmountAreSkipped() {
        let csv = """
        Date,Category,Amount,Note
        2025-01-02,Food,0,Free
        2025-01-02,Food,-5,Refund
        2025-01-02,Food,,Blank
        """
        let result = ExpenseCsvImporter.parse(csv, vehicleId: "default")
        XCTAssertTrue(result.expenses.isEmpty)
        XCTAssertEqual(result.error, "No valid expenses found")
    }

    func testEmptyFileIsReported() {
        XCTAssertEqual(ExpenseCsvImporter.parse("   \n\n", vehicleId: "default").error, "CSV file is empty")
    }

    func testHeaderlessFilesUsePositionalColumns() {
        let csv = "2025-01-02,Food,250,Lunch"
        let result = ExpenseCsvImporter.parse(csv, vehicleId: "default")
        XCTAssertEqual(result.expenses.count, 1)
        XCTAssertEqual(result.expenses[0].amount, 250)
    }

    func testCsvLineSplitterHandlesQuotesAndEscapes() {
        XCTAssertEqual(ExpenseCsvImporter.parseLine("a,b,c"), ["a", "b", "c"])
        XCTAssertEqual(ExpenseCsvImporter.parseLine(#""a,1",b"#), ["a,1", "b"])
        XCTAssertEqual(ExpenseCsvImporter.parseLine(#""say ""hi""",b"#), [#"say "hi""#, "b"])
        XCTAssertEqual(ExpenseCsvImporter.parseLine("a,,c"), ["a", "", "c"])
    }

    func testDatesParseInEveryAcceptedFormat() {
        for value in ["2025-07-04", "4-Jul-2025", "04/07/2025", "04-07-2025"] {
            XCTAssertNotNil(ExpenseDates.parseImportDate(value), value)
        }
        XCTAssertNil(ExpenseDates.parseImportDate(""))
        XCTAssertNil(ExpenseDates.parseImportDate("not a date"))
    }
}

/// Currency selection and formatting.
final class CurrencyTests: XCTestCase {

    func testFormatting() {
        XCTAssertEqual(formatCurrencyAmount(1_234.56, .inr), "₹1,235")
        XCTAssertEqual(formatCurrencyAmount(1_234.5, .inr, decimals: 2), "₹1,234.50")
        XCTAssertEqual(formatCurrencyAmount(99, .usd), "$99")
        XCTAssertEqual(formatCurrencyAmount(1_200, .aed), "AED 1,200", "multi-character symbols get a space")
    }

    func testEveryCurrencyIsAddressableByCode() {
        XCTAssertEqual(OpenDashCurrency.allCases.count, 8)
        for currency in OpenDashCurrency.allCases {
            XCTAssertEqual(OpenDashCurrency.from(code: currency.code), currency)
        }
        XCTAssertNil(OpenDashCurrency.from(code: "XXX"))
    }

    func testSelectionPersists() {
        let defaults = UserDefaults(suiteName: "opendash.tests.currency.\(UUID().uuidString)")!
        let settings = CurrencySettings(defaults: defaults)
        settings.initialize()
        XCTAssertEqual(settings.currency, .inr, "the Android default")
        settings.select(.gbp)

        let reloaded = CurrencySettings(defaults: defaults)
        reloaded.initialize()
        XCTAssertEqual(reloaded.currency, .gbp)
    }
}

/// Period filtering on the Expenses screen.
final class ExpensePeriodTests: XCTestCase {

    func testAllTimeIncludesEverything() {
        let period = ExpensePeriod(label: "All time")
        XCTAssertTrue(period.includes(0))
        XCTAssertTrue(period.includes(Int64.max))
    }

    func testMonthBoundsAreHalfOpen() {
        let periods = ExpensePeriod.all()
        XCTAssertEqual(periods.count, 13, "All time plus twelve months")
        let january = periods[1]
        let start = try? XCTUnwrap(january.startMs)
        let end = try? XCTUnwrap(january.endMs)
        XCTAssertTrue(january.includes(start!))
        XCTAssertFalse(january.includes(end!), "the end bound belongs to the next month")
        XCTAssertTrue(january.includes(end! - 1))
    }

    func testFileLabelIsSlugified() {
        XCTAssertEqual(ExpensePeriod(label: "March 2025").fileLabel, "march-2025")
        XCTAssertEqual(ExpensePeriod(label: "All time").fileLabel, "all-time")
    }
}
