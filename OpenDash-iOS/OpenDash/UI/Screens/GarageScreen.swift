import SwiftUI

func garageIcon(for key: String) -> ODIcon {
    switch key {
    case "chain": return .chain
    case "drop": return .symbol(OpenDashIcons.drop)
    case "gauge": return .symbol(OpenDashIcons.gauge)
    case "thermo": return .symbol(OpenDashIcons.thermo)
    case "fuel": return .symbol(OpenDashIcons.fuel)
    default: return .symbol(OpenDashIcons.wrench)
    }
}

func dueText(for row: MaintRow) -> String {
    if row.tone == "alert" { return "Overdue" }
    let verb = row.officialSchedule?.action.verb ?? "Service"
    return "\(verb) in \(grouped(max(row.remainingKm, 0))) km"
}

/// `"%,d"`-style grouping, matching the Android number formatting.
func grouped(_ value: Int) -> String {
    let formatter = NumberFormatter()
    formatter.numberStyle = .decimal
    formatter.groupingSeparator = ","
    formatter.locale = Locale(identifier: "en_US")
    return formatter.string(from: NSNumber(value: value)) ?? String(value)
}

struct GarageScreen: View {
    @Environment(\.odTheme) private var theme
    @EnvironmentObject private var app: AppEnvironment
    @ObservedObject var vm: GarageViewModel

    @State private var sheet: GarageSheet?

    var body: some View {
        let ui = vm.ui
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenHeader(title: "Garage")

                OpenDashCard(padding: 14) {
                    Eyebrow("Active vehicle")
                    Text(ui.activeVehicleName)
                        .font(ODFont.sans(18, .semibold))
                        .foregroundStyle(Color(theme.onSurface))
                        .padding(.top, 4)
                    Text("\(grouped(ui.odometerKm)) km on odometer")
                        .font(ODFont.sans(13))
                        .foregroundStyle(Color(theme.onSurfaceVariant))
                        .padding(.top, 2)
                }

                Spacer().frame(height: 14)

                OpenDashCard(padding: 18) {
                    HStack(spacing: 0) {
                        ODIconView(icon: .symbol(OpenDashIcons.gauge), size: 26)
                            .foregroundStyle(Color(theme.primary))
                            .frame(width: 52, height: 52)
                            .background(Color(theme.primaryContainer))
                            .clipShape(Circle())
                        Spacer().frame(width: 16)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Latest odometer reading")
                                .font(ODFont.sans(13))
                                .foregroundStyle(Color(theme.onSurfaceVariant))
                            Text("\(grouped(ui.odometerKm)) km")
                                .font(ODFont.mono(24, .semibold))
                                .foregroundStyle(Color(theme.primary))
                        }
                        Spacer(minLength: 8)
                        OpenDashIconBtn(
                            icon: .symbol(OpenDashIcons.edit),
                            action: { sheet = .odometer },
                            accessibilityLabel: "Set odometer"
                        )
                    }
                }

                Spacer().frame(height: 24)
                MileageSummary(avgKmpl: ui.avgKmplLast5)
                GarageSectionHeader(
                    title: "Spare parts",
                    subtitle: "Condition and service distance for \(ui.activeVehicleName)"
                )
                MaintenanceTab(
                    ui: ui,
                    onSelect: { sheet = .part($0) },
                    onLog: { sheet = .logService },
                    onAdd: { sheet = .addService }
                )
            }
            .padding(18)
            .padding(.bottom, 24)
        }
        .background(Color(theme.background))
        .sheet(item: $sheet) { route in
            sheetContent(route, ui: ui)
        }
    }

    @ViewBuilder
    private func sheetContent(_ route: GarageSheet, ui: GarageUi) -> some View {
        switch route {
        case .addService:
            AddServiceSheet(
                onAdd: { name, icon, interval in
                    vm.addService(name: name, iconKey: icon, intervalKm: interval)
                    sheet = nil
                },
                onDismiss: { sheet = nil }
            )
        case .logService:
            LogServiceSheet(
                rows: ui.maint,
                odometer: ui.odometerKm,
                onMark: { vm.markServiceDone($0, odoKm: ui.odometerKm) },
                onDelete: { vm.deleteService($0) },
                onAddNew: {
                    sheet = nil
                    DispatchQueue.main.async { sheet = .addService }
                },
                onDismiss: { sheet = nil }
            )
        case .odometer:
            OdometerSheet(
                current: ui.odometerKm,
                onSet: {
                    vm.setOdometer($0)
                    sheet = nil
                },
                onDismiss: { sheet = nil }
            )
        case .part(let row):
            SparePartDetailsSheet(
                row: row,
                odometerKm: ui.odometerKm,
                onLogService: { interval in
                    vm.logService(row.item, odoKm: ui.odometerKm, intervalKm: interval)
                    sheet = nil
                },
                onDismiss: { sheet = nil }
            )
        }
    }
}

/// SwiftUI drives one `.sheet` per view reliably, so every Garage sheet goes through here.
private enum GarageSheet: Identifiable {
    case addService
    case logService
    case odometer
    case part(MaintRow)

    var id: String {
        switch self {
        case .addService: return "addService"
        case .logService: return "logService"
        case .odometer: return "odometer"
        case .part(let row): return "part-\(row.id)"
        }
    }
}

private struct MileageSummary: View {
    @Environment(\.odTheme) private var theme
    let avgKmpl: Double?

    var body: some View {
        OpenDashCard(padding: 18) {
            HStack(spacing: 0) {
                ODIconView(icon: .symbol(OpenDashIcons.fuel), size: 26)
                    .foregroundStyle(Color(theme.primary))
                    .frame(width: 52, height: 52)
                    .background(Color(theme.primaryContainer))
                    .clipShape(Circle())
                Spacer().frame(width: 16)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Avg. mileage of last 5 fuel-ups")
                        .font(ODFont.sans(13))
                        .foregroundStyle(Color(theme.onSurfaceVariant))
                    Text(avgKmpl.map { String(format: "%.2f km/l", $0) } ?? "Not enough fuel data")
                        .font(ODFont.mono(22, .semibold))
                        .foregroundStyle(Color(theme.primary))
                        .padding(.top, 3)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

private struct GarageSectionHeader: View {
    @Environment(\.odTheme) private var theme
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(ODFont.sans(18, .semibold))
                .foregroundStyle(Color(theme.onBackground))
            Text(subtitle)
                .font(ODFont.sans(12.5))
                .foregroundStyle(Color(theme.onSurfaceVariant))
        }
        .padding(.top, 22)
        .padding(.bottom, 10)
        .padding(.horizontal, 2)
    }
}

private struct MaintenanceTab: View {
    @Environment(\.odTheme) private var theme
    let ui: GarageUi
    let onSelect: (MaintRow) -> Void
    let onLog: () -> Void
    let onAdd: () -> Void

    private func toneColor(_ tone: String) -> ODColor {
        switch tone {
        case "warn": return OpenDashPalette.warn
        case "alert": return theme.error
        default: return theme.primary
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow("Service intervals")
                .padding(.bottom, 8)
                .padding(.leading, 4)

            OpenDashCard(padding: 6) {
                if ui.maint.isEmpty {
                    Text("No intervals yet — add one below.")
                        .font(ODFont.sans(13))
                        .foregroundStyle(Color(theme.onSurfaceVariant))
                        .padding(14)
                }
                ForEach(Array(ui.maint.enumerated()), id: \.element.id) { index, row in
                    if index > 0 {
                        OpenDashDivider(horizontalPadding: 4)
                    }
                    Button {
                        onSelect(row)
                    } label: {
                        HStack(spacing: 0) {
                            ODIconView(icon: garageIcon(for: row.item.iconKey), size: 20)
                                .foregroundStyle(Color(toneColor(row.tone)))
                                .frame(width: 40, height: 40)
                                .background(Color(theme.surfaceContainerHigh))
                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .stroke(Color(theme.outlineVariant), lineWidth: 1)
                                )
                            Spacer().frame(width: 13)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.item.name)
                                    .font(ODFont.sans(14.5, .semibold))
                                    .foregroundStyle(Color(theme.onSurface))
                                    .multilineTextAlignment(.leading)
                                Text("Last · \(grouped(row.item.lastDoneOdoKm)) km")
                                    .font(ODFont.sans(12))
                                    .foregroundStyle(Color(theme.onSurfaceVariant))
                            }
                            Spacer(minLength: 8)
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(dueText(for: row))
                                    .font(ODFont.mono(12.5, .semibold))
                                    .foregroundStyle(Color(toneColor(row.tone)))
                                if let days = row.remainingDays {
                                    Text("or \(max(0, days)) days")
                                        .font(ODFont.sans(11))
                                        .foregroundStyle(Color(theme.onSurfaceVariant))
                                }
                                ODIconView(icon: .symbol(OpenDashIcons.chevronRight), size: 18)
                                    .foregroundStyle(Color(theme.onSurfaceVariant))
                                    .padding(.top, 4)
                            }
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer().frame(height: 14)
            HStack(spacing: 10) {
                OpenDashBtn(
                    "Log a service",
                    icon: .symbol(OpenDashIcons.check),
                    variant: .ghost,
                    size: .md,
                    fillWidth: true,
                    action: onLog
                )
                OpenDashBtn(
                    "Add interval",
                    icon: .symbol(OpenDashIcons.plus),
                    variant: .ghost,
                    size: .md,
                    fillWidth: true,
                    action: onAdd
                )
            }
        }
    }
}

// MARK: - Spare part details

private struct SparePartDetailsSheet: View {
    @Environment(\.odTheme) private var theme

    let row: MaintRow
    let odometerKm: Int
    let onLogService: (Int) -> Void
    let onDismiss: () -> Void

    @State private var interval: String

    init(row: MaintRow, odometerKm: Int, onLogService: @escaping (Int) -> Void, onDismiss: @escaping () -> Void) {
        self.row = row
        self.odometerKm = odometerKm
        self.onLogService = onLogService
        self.onDismiss = onDismiss
        _interval = State(initialValue: String(row.item.intervalKm))
    }

    private var parsedInterval: Int? { Int(interval) }
    private var distanceUsed: Int { max(odometerKm - row.item.lastDoneOdoKm, 0) }

    private var status: (label: String, color: ODColor) {
        switch row.tone {
        case "alert": return ("Overdue", theme.error)
        case "warn": return ("Due soon", OpenDashPalette.warn)
        default: return ("Good", theme.primary)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center) {
                    Text(row.item.name)
                        .font(ODFont.sans(24, .semibold))
                        .foregroundStyle(Color(theme.onSurface))
                    Spacer(minLength: 8)
                    Text(status.label)
                        .font(ODFont.sans(12.5, .semibold))
                        .foregroundStyle(Color(status.color))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color(status.color.opacity(0.14)))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                Spacer().frame(height: 22)
                HStack(alignment: .top, spacing: 24) {
                    PartMetric(label: "Distance used", value: "\(grouped(distanceUsed)) km")
                    PartMetric(
                        label: "Remaining",
                        value: {
                            var text = "\(grouped(max(row.remainingKm, 0))) km"
                            if let days = row.remainingDays { text += " or \(max(0, days)) days" }
                            return text
                        }()
                    )
                }

                Spacer().frame(height: 18)
                Text(row.officialSchedule?.action.intervalLabel ?? "Service interval (km)")
                    .font(ODFont.sans(12.5))
                    .foregroundStyle(Color(theme.onSurfaceVariant))
                    .padding(.bottom, 4)
                TextField("", text: $interval)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                    .onChange(of: interval) { _, value in
                        interval = value.filter(\.isNumber)
                    }

                Text(
                    row.officialSchedule?.guidance
                        ?? "Adjust the service interval for your riding style, terrain, and usage."
                )
                .font(ODFont.sans(12.5))
                .foregroundStyle(Color(theme.onSurfaceVariant))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color(theme.surfaceContainerHigh))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.top, 12)

                if let official = row.officialSchedule {
                    Text(
                        "Official source: \(official.manualPages). Schedule is whichever comes earlier; "
                            + "shorten it for severe or dusty conditions."
                    )
                    .font(ODFont.sans(11.5))
                    .foregroundStyle(Color(theme.onSurfaceVariant))
                    .padding(.top, 10)
                }

                Spacer().frame(height: 22)
                Text("History")
                    .font(ODFont.sans(17, .semibold))
                    .foregroundStyle(Color(theme.onSurface))
                HStack(alignment: .top, spacing: 14) {
                    Circle().fill(Color(theme.primary)).frame(width: 10, height: 10).padding(.top, 6)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(Self.historyDate(row.item.lastDoneDateMs))
                            .font(ODFont.sans(13))
                            .foregroundStyle(Color(theme.onSurface))
                        Text("\(grouped(row.item.lastDoneOdoKm)) km")
                            .font(ODFont.sans(13))
                            .foregroundStyle(Color(theme.onSurfaceVariant))
                    }
                    Spacer(minLength: 0)
                }
                .padding(.top, 14)
                .padding(.leading, 4)

                Spacer().frame(height: 24)
                OpenDashBtn(
                    "Log service",
                    icon: .symbol(OpenDashIcons.check),
                    enabled: (parsedInterval ?? 0) > 0,
                    fillWidth: true
                ) {
                    if let value = parsedInterval, value > 0 { onLogService(value) }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 20)
        }
        .background(Color(theme.surfaceContainer))
        .presentationDetents([.large])
    }

    private static func historyDate(_ ms: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.dateFormat = "d MMM yyyy"
        return formatter.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }
}

private struct PartMetric: View {
    @Environment(\.odTheme) private var theme
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(ODFont.sans(12))
                .foregroundStyle(Color(theme.onSurfaceVariant))
            Text(value)
                .font(ODFont.sans(17))
                .foregroundStyle(Color(theme.onSurface))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Sheets

private struct AddServiceSheet: View {
    @Environment(\.odTheme) private var theme

    let onAdd: (String, String, Int) -> Void
    let onDismiss: () -> Void

    @State private var name = ""
    @State private var interval = ""
    @State private var icon = "wrench"

    private let icons = ["wrench", "chain", "drop", "gauge", "thermo", "fuel"]
    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && (Int(interval) ?? 0) > 0
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                    TextField("Interval (km)", text: $interval)
                        .keyboardType(.numberPad)
                }
                Section("Icon") {
                    HStack(spacing: 8) {
                        ForEach(icons, id: \.self) { key in
                            Button {
                                icon = key
                            } label: {
                                ODIconView(icon: garageIcon(for: key), size: 18)
                                    .foregroundStyle(Color(key == icon ? theme.primary : theme.onSurfaceVariant))
                                    .frame(width: 38, height: 38)
                                    .background(Color(key == icon ? theme.primaryContainer : theme.surfaceContainerHigh))
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .stroke(
                                                Color(key == icon ? theme.primary : theme.outlineVariant),
                                                lineWidth: 1
                                            )
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .navigationTitle("Add interval")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onDismiss) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        onAdd(name.trimmingCharacters(in: .whitespacesAndNewlines), icon, Int(interval) ?? 0)
                    }
                    .disabled(!isValid)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct LogServiceSheet: View {
    @Environment(\.odTheme) private var theme

    let rows: [MaintRow]
    let odometer: Int
    let onMark: (MaintenanceItem) -> Void
    let onDelete: (MaintenanceItem) -> Void
    let onAddNew: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Marks the item done at \(grouped(odometer)) km.")
                        .font(ODFont.sans(12))
                        .foregroundStyle(Color(theme.onSurfaceVariant))
                }
                ForEach(rows) { row in
                    HStack(spacing: 10) {
                        ODIconView(icon: garageIcon(for: row.item.iconKey), size: 18)
                            .foregroundStyle(Color(theme.onSurfaceVariant))
                        Text(row.item.name)
                            .font(ODFont.sans(13.5))
                            .foregroundStyle(Color(theme.onSurface))
                        Spacer(minLength: 8)
                        Button("Done") { onMark(row.item) }
                            .font(ODFont.sans(13))
                            .foregroundStyle(Color(theme.primary))
                            .buttonStyle(.plain)
                        Button {
                            onDelete(row.item)
                        } label: {
                            ODIconView(icon: .symbol(OpenDashIcons.trash), size: 16)
                                .foregroundStyle(Color(theme.onSurfaceVariant))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Delete \(row.item.name)")
                    }
                }
            }
            .navigationTitle("Mark a service done")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close", action: onDismiss) }
                ToolbarItem(placement: .confirmationAction) { Button("Add interval", action: onAddNew) }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct OdometerSheet: View {
    let current: Int
    let onSet: (Int) -> Void
    let onDismiss: () -> Void

    @State private var odo: String

    init(current: Int, onSet: @escaping (Int) -> Void, onDismiss: @escaping () -> Void) {
        self.current = current
        self.onSet = onSet
        self.onDismiss = onDismiss
        _odo = State(initialValue: String(current))
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Odometer (km)", text: $odo)
                    .keyboardType(.numberPad)
            }
            .navigationTitle("Set odometer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onDismiss) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { if let value = Int(odo) { onSet(value) } }
                        .disabled(Int(odo) == nil)
                }
            }
        }
        .presentationDetents([.height(200), .medium])
    }
}
