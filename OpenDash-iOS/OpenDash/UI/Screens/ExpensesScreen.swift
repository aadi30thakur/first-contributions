import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ExpensesScreen: View {
    @Environment(\.odTheme) private var theme
    @EnvironmentObject private var app: AppEnvironment
    @ObservedObject var vm: GarageViewModel

    @State private var selectedCategory = "All Expenses"
    @State private var periods: [ExpensePeriod] = ExpensePeriod.all()
    @State private var selectedPeriod: ExpensePeriod = ExpensePeriod(label: "All time")
    @State private var sheet: ExpenseSheet?
    @State private var showImporter = false
    @State private var selectedExpense: Expense?
    @State private var importMessage: String?
    @State private var exportError: String?

    private let categories = [
        "All Expenses", "Fuel", "Repairs", "Accessories", "Riding Gear", "Food", "Stay", "Transport", "Others",
    ]

    private var periodExpenses: [Expense] {
        vm.ui.expenses.filter { selectedPeriod.includes($0.dateMs) }
    }

    private var shown: [Expense] {
        selectedCategory == "All Expenses"
            ? periodExpenses
            : periodExpenses.filter { $0.category == selectedCategory }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScreenHeader(title: "My Expenses")

                    OpenDashCard(padding: 16) {
                        HStack(alignment: .center, spacing: 10) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text("Total")
                                    .font(ODFont.sans(12))
                                    .foregroundStyle(Color(theme.onSurfaceVariant))
                                Text(formatCurrencyAmount(shown.reduce(0) { $0 + $1.amount }, app.currency))
                                    .font(ODFont.mono(30, .semibold))
                                    .foregroundStyle(Color(theme.primary))
                                    .minimumScaleFactor(0.6)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            ExpensePeriodSelector(
                                periods: periods,
                                selected: $selectedPeriod
                            )
                            .frame(width: 156)
                        }
                    }

                    HStack(spacing: 10) {
                        OpenDashBtn(
                            "Import CSV",
                            icon: .symbol(OpenDashIcons.importDoc),
                            variant: .secondary,
                            size: .sm,
                            fillWidth: true
                        ) {
                            showImporter = true
                        }
                        exportMenu
                    }
                    .padding(.top, 12)

                    if let importMessage {
                        Text(importMessage)
                            .font(ODFont.sans(12))
                            .foregroundStyle(Color(theme.onSurfaceVariant))
                            .padding(.top, 8)
                    }
                    if let exportError {
                        Text(exportError)
                            .font(ODFont.sans(12))
                            .foregroundStyle(Color(theme.error))
                            .padding(.top, 8)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(categories, id: \.self) { category in
                                ExpenseFilterChip(
                                    label: category,
                                    selected: selectedCategory == category,
                                    color: categoryColor(category, theme: theme)
                                ) {
                                    selectedCategory = category
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .padding(.vertical, 16)

                    OpenDashCard(padding: 6) {
                        if shown.isEmpty {
                            Text("No expenses for this category and period.")
                                .font(ODFont.sans(13))
                                .foregroundStyle(Color(theme.onSurfaceVariant))
                                .padding(14)
                        }
                        ForEach(Array(shown.enumerated()), id: \.element.id) { index, expense in
                            if index > 0 {
                                OpenDashDivider(horizontalPadding: 4)
                            }
                            ExpenseListRow(expense: expense, currency: app.currency) {
                                selectedExpense = expense
                            }
                        }
                    }
                }
                .padding(18)
                .padding(.bottom, 96)
            }

            OpenDashBtn(
                "Add expense",
                icon: .symbol(OpenDashIcons.plus),
                variant: .primary,
                size: .md,
                fillWidth: true
            ) {
                sheet = .add
            }
            .padding(18)
        }
        .background(Color(theme.background))
        .onAppear {
            periods = ExpensePeriod.all()
            if let match = periods.first(where: { $0.label == selectedPeriod.label }) {
                selectedPeriod = match
            }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.commaSeparatedText, .plainText, .text],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                let outcome = vm.importExpensesCsv(from: url)
                importMessage = outcome.1
                    ?? "Imported \(outcome.0) expense\(outcome.0 == 1 ? "" : "s")"
            case .failure(let error):
                importMessage = error.localizedDescription
            }
        }
        .sheet(item: $sheet) { route in
            sheetContent(route)
        }
        .confirmationDialog(
            selectedExpense.map { "\($0.category) · \(formatCurrencyAmount($0.amount, app.currency))" } ?? "",
            isPresented: Binding(
                get: { selectedExpense != nil },
                set: { if !$0 { selectedExpense = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Edit entry") {
                let expense = selectedExpense
                selectedExpense = nil
                // Let the dialog finish dismissing before the sheet is presented.
                guard let expense else { return }
                DispatchQueue.main.async { sheet = .edit(expense) }
            }
            Button("Duplicate entry") {
                if let expense = selectedExpense { vm.duplicateExpense(expense) }
                selectedExpense = nil
            }
            Button("Delete entry", role: .destructive) {
                if let expense = selectedExpense { vm.deleteExpense(expense) }
                selectedExpense = nil
            }
            Button("Close", role: .cancel) { selectedExpense = nil }
        }
    }

    private var exportMenu: some View {
        Menu {
            Button("Excel / CSV") { export(asDoc: false) }
            Button("Document") { export(asDoc: true) }
        } label: {
            HStack(spacing: 9) {
                ODIconView(icon: .symbol(OpenDashIcons.share), size: 17)
                Text("Export").font(ODFont.sans(13.5, .semibold))
            }
            .foregroundStyle(Color(shown.isEmpty ? theme.onSurfaceVariant.opacity(0.55) : theme.onSurface))
            .frame(maxWidth: .infinity)
            .frame(minHeight: 40)
            .overlay(
                RoundedRectangle(cornerRadius: ODShape.button, style: .continuous)
                    .stroke(Color(theme.outline), lineWidth: 1)
            )
        }
        .disabled(shown.isEmpty)
    }

    @ViewBuilder
    private func sheetContent(_ route: ExpenseSheet) -> some View {
        switch route {
        case .add:
            AddExpenseSheet(
                vehicleName: vm.ui.activeVehicleName,
                currency: app.currency,
                expense: nil,
                onSave: { category, amount, note, dateMs in
                    vm.addExpense(category: category, amount: amount, note: note, dateMs: dateMs)
                    sheet = nil
                },
                onDismiss: { sheet = nil }
            )
        case .edit(let expense):
            AddExpenseSheet(
                vehicleName: vm.ui.activeVehicleName,
                currency: app.currency,
                expense: expense,
                onSave: { category, amount, note, dateMs in
                    vm.updateExpense(expense, category: category, amount: amount, note: note, dateMs: dateMs)
                    sheet = nil
                },
                onDismiss: { sheet = nil }
            )
        case .share(let url):
            ShareSheet(items: [url])
        }
    }

    private func export(asDoc: Bool) {
        exportError = nil
        do {
            let url = asDoc
                ? try vm.exportExpensesDoc(shown, periodLabel: selectedPeriod.label, currency: app.currency)
                : try vm.exportExpensesCsv(shown, periodLabel: selectedPeriod.fileLabel, currency: app.currency)
            sheet = .share(url)
        } catch {
            exportError = "Could not create the export: \(error.localizedDescription)"
        }
    }
}

/// One presentation route per screen: SwiftUI only reliably drives a single `.sheet`
/// modifier per view, so every sheet on this screen goes through this enum.
enum ExpenseSheet: Identifiable {
    case add
    case edit(Expense)
    case share(URL)

    var id: String {
        switch self {
        case .add: return "add"
        case .edit(let expense): return "edit-\(expense.id)-\(expense.sid)"
        case .share(let url): return "share-\(url.absoluteString)"
        }
    }
}

/// `UIActivityViewController` bridge — the iOS equivalent of Android's `ACTION_SEND` chooser.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

// MARK: - Rows and chips

private struct ExpenseFilterChip: View {
    @Environment(\.odTheme) private var theme
    let label: String
    let selected: Bool
    let color: ODColor
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 8) {
                Circle()
                    .fill(Color(label == "All Expenses" ? theme.onSurface : color))
                    .frame(width: 12, height: 12)
                Text(label)
                    .font(ODFont.sans(14))
                    .foregroundStyle(Color(selected ? theme.onSurface : theme.onSurfaceVariant))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Color(selected ? theme.surfaceContainerHigh : theme.background.opacity(0)))
            .clipShape(Capsule())
            .overlay(
                Capsule().stroke(Color(selected ? theme.primary : theme.outlineVariant), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct ExpenseListRow: View {
    @Environment(\.odTheme) private var theme
    let expense: Expense
    let currency: OpenDashCurrency
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(expense.category)
                        .font(ODFont.sans(16))
                        .foregroundStyle(Color(theme.onSurface))
                    Text(ExpenseNote.summary(expense, currency: currency))
                        .font(ODFont.sans(12.5))
                        .foregroundStyle(Color(theme.onSurfaceVariant))
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 3) {
                    Text(formatCurrencyAmount(expense.amount, currency))
                        .font(ODFont.mono(16, .semibold))
                        .foregroundStyle(Color(theme.onSurface))
                    Text(ExpenseDates.displayDate(expense.dateMs))
                        .font(ODFont.sans(11.5))
                        .foregroundStyle(Color(theme.onSurfaceVariant))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct ExpensePeriodSelector: View {
    @Environment(\.odTheme) private var theme
    let periods: [ExpensePeriod]
    @Binding var selected: ExpensePeriod

    var body: some View {
        Menu {
            ForEach(periods) { period in
                Button {
                    selected = period
                } label: {
                    if period.label == selected.label {
                        Label(period.label, systemImage: OpenDashIcons.check)
                    } else {
                        Text(period.label)
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                ODIconView(icon: .symbol(OpenDashIcons.cal), size: 17)
                    .foregroundStyle(Color(theme.primary))
                Text(selected.label)
                    .font(ODFont.sans(12))
                    .foregroundStyle(Color(theme.onSurface))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(9)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color(theme.outline), lineWidth: 1)
            )
        }
    }
}

func categoryColor(_ category: String, theme: OpenDashColorScheme) -> ODColor {
    switch category {
    case "Fuel": return theme.primary
    case "Repairs": return ODColor(argb: 0xFFB9_5A68)
    case "Accessories": return ODColor(argb: 0xFF7E_A7C8)
    case "Riding Gear": return ODColor(argb: 0xFFA8_8FD8)
    case "Food": return ODColor(argb: 0xFFE2_A85C)
    case "Stay": return ODColor(argb: 0xFF89_B985)
    case "Transport": return ODColor(argb: 0xFF9B_B3D9)
    default: return theme.onSurfaceVariant
    }
}

// MARK: - Add / edit sheet

struct AddExpenseSheet: View {
    @Environment(\.odTheme) private var theme

    let vehicleName: String
    let currency: OpenDashCurrency
    let expense: Expense?
    let onSave: (String, Double, String, Int64) -> Void
    let onDismiss: () -> Void

    @State private var category: String
    @State private var date: Date
    @State private var amount: String
    @State private var odometer: String
    @State private var fuelQty: String
    @State private var distanceCovered: String
    @State private var fuelPricePerL: String
    @State private var fullTank: Bool
    @State private var storeName: String
    @State private var details: String
    @State private var description: String
    @State private var partsReplaced: Bool

    private let categories = ExpenseNote.categories

    init(
        vehicleName: String,
        currency: OpenDashCurrency,
        expense: Expense?,
        onSave: @escaping (String, Double, String, Int64) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.vehicleName = vehicleName
        self.currency = currency
        self.expense = expense
        self.onSave = onSave
        self.onDismiss = onDismiss

        let initial = expense.map(ExpenseFormState.from)
        _category = State(initialValue: initial?.category ?? ExpenseNote.categories[0])
        _date = State(initialValue: expense.map { Date(timeIntervalSince1970: Double($0.dateMs) / 1000) } ?? Date())
        _amount = State(initialValue: expense.map { Self.trimAmount($0.amount) } ?? "")
        _odometer = State(initialValue: initial?.odometer ?? "")
        _fuelQty = State(initialValue: initial?.fuelQty ?? "")
        _distanceCovered = State(initialValue: initial?.distanceCovered ?? "")
        _fuelPricePerL = State(initialValue: initial?.fuelPricePerL ?? "")
        _fullTank = State(initialValue: initial?.fullTank ?? false)
        _storeName = State(initialValue: initial?.storeName ?? "")
        _details = State(initialValue: initial?.details ?? "")
        _description = State(initialValue: initial?.description ?? "")
        _partsReplaced = State(initialValue: initial?.partsReplaced ?? (initial?.category != "Repairs"))
    }

    private static func trimAmount(_ value: Double) -> String {
        var text = String(format: "%.2f", value)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }

    private var isValid: Bool { (Double(amount) ?? 0) > 0 }

    private var storeLabel: String {
        switch category {
        case "Repairs", "Accessories", "Riding Gear": return "Store name (optional)"
        default: return "Shop / establishment name (optional)"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Category") {
                    ForEach(Array(stride(from: 0, to: categories.count, by: 2)), id: \.self) { index in
                        HStack(spacing: 8) {
                            categoryButton(categories[index])
                            if index + 1 < categories.count {
                                categoryButton(categories[index + 1])
                            } else {
                                Spacer().frame(maxWidth: .infinity)
                            }
                        }
                        .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
                    }
                }

                Section {
                    DatePicker("Date & time", selection: $date)
                }

                if category == "Fuel" {
                    Section("Fuel") {
                        Toggle(fullTank ? "Full tank" : "Partial tank", isOn: $fullTank)
                        LabeledContent("Motorcycle", value: vehicleName)
                        TextField("Odometer (km)", text: $odometer).keyboardType(.numberPad)
                        TextField("Fuel quantity", text: $fuelQty).keyboardType(.decimalPad)
                        TextField("Distance covered (km)", text: $distanceCovered).keyboardType(.decimalPad)
                        TextField("Fuel price/L (\(currency.symbol))", text: $fuelPricePerL)
                            .keyboardType(.decimalPad)
                        TextField("Fuel station name (optional)", text: $storeName)
                    }
                } else {
                    Section {
                        if category == "Repairs" {
                            Picker("Did you replace any parts?", selection: $partsReplaced) {
                                Text("Yes").tag(true)
                                Text("No").tag(false)
                            }
                            .pickerStyle(.segmented)
                        }
                        TextField(storeLabel, text: $storeName)
                        switch category {
                        case "Repairs": TextField("Parts replaced (optional)", text: $details)
                        case "Accessories": TextField("Accessories (optional)", text: $details)
                        case "Riding Gear": TextField("Riding gear (optional)", text: $details)
                        default: EmptyView()
                        }
                    }
                }

                Section {
                    TextField("Amount (\(currency.symbol))", text: $amount)
                        .keyboardType(.decimalPad)
                }

                Section {
                    TextField("Description (optional)", text: $description, axis: .vertical)
                        .lineLimit(2...6)
                        .onChange(of: description) { _, value in
                            if value.count > 500 { description = String(value.prefix(500)) }
                        }
                    Text("\(description.count)/500")
                        .font(ODFont.sans(11))
                        .foregroundStyle(Color(theme.onSurfaceVariant))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .navigationTitle(
                expense == nil ? "\(category) expense" : "Edit \(category.lowercased())"
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onDismiss) }
                ToolbarItem(placement: .confirmationAction) {
                    Button(expense == nil ? "Add" : "Save", action: save).disabled(!isValid)
                }
            }
        }
    }

    @ViewBuilder
    private func categoryButton(_ option: String) -> some View {
        OpenDashBtn(
            option,
            variant: category == option ? .primary : .secondary,
            size: .sm,
            fillWidth: true
        ) {
            category = option
        }
    }

    private func save() {
        let dateText = ExpenseDates.formatter("d-MMM-yyyy").string(from: date)
        let timeText = ExpenseDates.formatter("hh:mm a").string(from: date)
        let note = ExpenseNote.build(
            category: category,
            date: dateText,
            time: timeText,
            vehicle: vehicleName,
            odometer: odometer,
            fuelQty: fuelQty,
            distanceCovered: distanceCovered,
            fuelPricePerL: fuelPricePerL,
            currency: currency,
            fullTank: fullTank,
            storeName: storeName,
            details: details,
            description: description,
            partsReplaced: partsReplaced
        )
        onSave(
            category,
            Double(amount) ?? 0,
            note,
            Int64(date.timeIntervalSince1970 * 1000)
        )
    }
}
