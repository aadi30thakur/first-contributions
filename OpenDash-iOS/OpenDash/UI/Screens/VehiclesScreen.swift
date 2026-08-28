import SwiftUI

struct VehiclesScreen: View {
    @Environment(\.odTheme) private var theme
    @EnvironmentObject private var app: AppEnvironment

    @State private var sheet: VehicleSheet?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenHeader(title: "Vehicles")

                SectionTitle("My Vehicles")

                OpenDashCard(padding: 16) {
                    ForEach(Array(app.vehicles.enumerated()), id: \.element.id) { index, vehicle in
                        if index > 0 {
                            OpenDashDivider().padding(.vertical, 14)
                        }
                        VehicleBlock(
                            vehicle: vehicle,
                            active: vehicle.id == app.activeVehicleId,
                            onSelect: { app.selectVehicle(vehicle.id) },
                            onEdit: { sheet = .edit(vehicle) }
                        )
                    }
                }

                Spacer().frame(height: 14)

                OpenDashBtn(
                    "Add vehicle",
                    icon: .symbol(OpenDashIcons.plus),
                    variant: .primary,
                    size: .md,
                    fillWidth: true
                ) {
                    sheet = .add
                }
            }
            .padding(18)
            .padding(.bottom, 24)
        }
        .background(Color(theme.background))
        .sheet(item: $sheet) { route in
            switch route {
            case .add:
                EditVehicleSheet(
                    dialogTitle: "Add vehicle",
                    vehicle: VehicleProfile(
                        id: "", title: "", nickname: "",
                        puc: "Not set", insurance: "Not set", service: "Not set"
                    ),
                    onSave: { updated in
                        app.addVehicle(updated)
                        sheet = nil
                    },
                    onDismiss: { sheet = nil }
                )
            case .edit(let vehicle):
                EditVehicleSheet(
                    dialogTitle: "Edit vehicle",
                    vehicle: vehicle,
                    onSave: { updated in
                        app.updateVehicle(updated)
                        sheet = nil
                    },
                    onDismiss: { sheet = nil }
                )
            }
        }
    }
}

private enum VehicleSheet: Identifiable {
    case add
    case edit(VehicleProfile)

    var id: String {
        switch self {
        case .add: return "add"
        case .edit(let vehicle): return "edit-\(vehicle.id)"
        }
    }
}

private struct SectionTitle: View {
    @Environment(\.odTheme) private var theme
    let label: String

    init(_ label: String) { self.label = label }

    var body: some View {
        Text(label)
            .font(ODFont.sans(18, .medium))
            .foregroundStyle(Color(theme.onBackground))
            .padding(.top, 22)
            .padding(.bottom, 10)
            .padding(.leading, 2)
    }
}

private struct VehicleBlock: View {
    @Environment(\.odTheme) private var theme

    let vehicle: VehicleProfile
    let active: Bool
    let onSelect: () -> Void
    let onEdit: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ODIconView(icon: .symbol(OpenDashIcons.motor), size: 30)
                .foregroundStyle(Color(theme.onSurfaceVariant))
                .padding(.top, 5)
            Spacer().frame(width: 14)
            VStack(alignment: .leading, spacing: 0) {
                Text(vehicle.title)
                    .font(ODFont.sans(16.5, .semibold))
                    .foregroundStyle(Color(theme.primary))
                if !vehicle.nickname.isEmpty {
                    Text(vehicle.nickname)
                        .font(ODFont.sans(13))
                        .foregroundStyle(Color(theme.onSurfaceVariant))
                        .padding(.top, 2)
                }
                Spacer().frame(height: 14)
                VehicleMeta(label: "PUC", value: vehicle.puc, alert: isProblemValue(vehicle.puc))
                VehicleMeta(label: "Insurance", value: vehicle.insurance, alert: isProblemValue(vehicle.insurance))
                VehicleMeta(label: "Service", value: vehicle.service)
                Spacer().frame(height: 12)
                if active {
                    OpenDashChip("Current vehicle", tone: .gold, icon: .symbol(OpenDashIcons.check))
                } else {
                    OpenDashBtn(
                        "Set current",
                        icon: .symbol(OpenDashIcons.check),
                        variant: .secondary,
                        size: .sm,
                        action: onSelect
                    )
                }
            }
            Spacer(minLength: 8)
            OpenDashIconBtn(
                icon: .symbol(OpenDashIcons.edit),
                action: onEdit,
                size: 34,
                accessibilityLabel: "Edit \(vehicle.title)"
            )
        }
    }

    private func isProblemValue(_ value: String) -> Bool {
        value.caseInsensitiveCompare("expired") == .orderedSame
            || value.caseInsensitiveCompare("na") == .orderedSame
    }
}

private struct VehicleMeta: View {
    @Environment(\.odTheme) private var theme
    let label: String
    let value: String
    var alert: Bool = false

    var body: some View {
        HStack(spacing: 0) {
            Text(label)
                .font(ODFont.sans(13))
                .foregroundStyle(Color(theme.onSurfaceVariant))
                .frame(width: 90, alignment: .leading)
            Text(":")
                .font(ODFont.sans(13))
                .foregroundStyle(Color(theme.onSurfaceVariant))
            Spacer().frame(width: 8)
            Text(value)
                .font(ODFont.sans(13))
                .foregroundStyle(Color(alert ? OpenDashPalette.alert : theme.onSurfaceVariant))
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Edit sheet

struct EditVehicleSheet: View {
    @Environment(\.odTheme) private var theme

    let dialogTitle: String
    let vehicle: VehicleProfile
    let onSave: (VehicleProfile) -> Void
    let onDismiss: () -> Void

    @State private var title: String
    @State private var nickname: String
    @State private var pucDate: Date
    @State private var insuranceDate: Date
    @State private var service: String

    init(
        dialogTitle: String,
        vehicle: VehicleProfile,
        onSave: @escaping (VehicleProfile) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.dialogTitle = dialogTitle
        self.vehicle = vehicle
        self.onSave = onSave
        self.onDismiss = onDismiss
        _title = State(initialValue: vehicle.title)
        _nickname = State(initialValue: vehicle.nickname)
        _pucDate = State(initialValue: VehicleDates.parse(vehicle.puc))
        _insuranceDate = State(initialValue: VehicleDates.parse(vehicle.insurance))
        _service = State(initialValue: vehicle.service)
    }

    private var isValid: Bool { !title.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Vehicle name", text: $title)
                    TextField("Nickname", text: $nickname)
                }
                Section {
                    DatePicker("PUC expiry", selection: $pucDate, displayedComponents: .date)
                    DatePicker("Insurance expiry", selection: $insuranceDate, displayedComponents: .date)
                }
                Section {
                    TextField("Service", text: $service)
                }
            }
            .navigationTitle(dialogTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onDismiss)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let trimmedService = service.trimmingCharacters(in: .whitespacesAndNewlines)
                        onSave(
                            VehicleProfile(
                                id: vehicle.id,
                                title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                                nickname: nickname.trimmingCharacters(in: .whitespacesAndNewlines),
                                puc: VehicleDates.format(pucDate),
                                insurance: VehicleDates.format(insuranceDate),
                                service: trimmedService.isEmpty ? "Not set" : trimmedService
                            )
                        )
                    }
                    .disabled(!isValid)
                }
            }
        }
    }
}

/// `dd-MMM-yyyy` vehicle dates, with the same clamping the Android form applies.
enum VehicleDates {
    static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    static func formatter(_ locale: Locale = .current) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateFormat = "dd-MMM-yyyy"
        formatter.isLenient = false
        return formatter
    }

    static func format(_ date: Date) -> String {
        formatter().string(from: date)
    }

    /// Parses a stored value, falling back to the Android default of 01-Jan-2030.
    static func parse(_ value: String) -> Date {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        for locale in [Locale.current, Locale(identifier: "en_US_POSIX")] {
            if let parsed = formatter(locale).date(from: trimmed) { return parsed }
        }
        var components = DateComponents()
        components.year = 2030
        components.month = 1
        components.day = 1
        return Calendar.current.date(from: components) ?? Date()
    }
}
