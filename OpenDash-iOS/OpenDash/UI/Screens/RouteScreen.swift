import SwiftUI
import UIKit

struct RouteScreen: View {
    @Environment(\.odTheme) private var theme
    @ObservedObject var routeViewModel: RouteViewModel
    @ObservedObject private var location = LocationService.shared

    let onBack: () -> Void

    @State private var sheet: RouteSheet?
    @State private var pasteError: String?

    private var destination: SharedLocation? { routeViewModel.state.destination }

    private var destinationName: String {
        let name = destination?.name ?? ""
        return name.isEmpty ? "Shared location" : name
    }

    private var destinationSub: String {
        if let lat = destination?.lat, let lng = destination?.lng {
            return String(format: "%.5f, %.5f", lat, lng)
        }
        if destination?.url != nil { return "Maps link" }
        return ""
    }

    private var hasDestination: Bool {
        destination?.lat != nil && destination?.lng != nil && !routeViewModel.state.isResolving
    }

    private var hasRouteStats: Bool {
        let state = routeViewModel.state
        return state.routing || state.distanceText != nil || state.durationText != nil || state.etaText != nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                Spacer().frame(height: 10)
                mapPanel
                Spacer().frame(height: 16)
                destinationPanel
                Spacer().frame(height: 18)
                pastePanel
                Spacer().frame(height: 18)
                locationPanel
                statsPanel
                actionPanel
                savedPanel
            }
            .padding(18)
            .padding(.bottom, 24)
        }
        .background(Color(theme.background))
        .sheet(item: $sheet) { route in
            switch route {
            case .save:
                SaveLocationSheet(
                    title: "Save destination",
                    defaultName: destinationName,
                    defaultNote: "",
                    showsDelete: false,
                    onSave: { name, note in
                        routeViewModel.saveCurrentDestination(name: name, note: note)
                        sheet = nil
                    },
                    onDelete: nil,
                    onDismiss: { sheet = nil }
                )
            case .edit(let saved):
                SaveLocationSheet(
                    title: "Edit destination",
                    defaultName: saved.name,
                    defaultNote: saved.note,
                    showsDelete: true,
                    onSave: { name, note in
                        routeViewModel.renameSaved(saved, name: name, note: note)
                        sheet = nil
                    },
                    onDelete: {
                        routeViewModel.deleteSaved(saved)
                        sheet = nil
                    },
                    onDismiss: { sheet = nil }
                )
            }
        }
    }

    private var header: some View {
        ScreenHeader(title: "Route preview", onBack: onBack) {
            if routeViewModel.state.routing {
                OpenDashChip("Routing", tone: .gold, dot: true)
            }
        }
    }

    private var mapPanel: some View {
        OpenDashMap(
            riderLat: nil,
            riderLng: nil,
            dest: destinationCoordinate,
            routePoints: routeViewModel.state.route?.geometry ?? [],
            fitRoute: true
        )
        .frame(height: 200)
        .background(Color(OpenDashPalette.mapBase))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color(theme.outlineVariant), lineWidth: 1)
        )
    }

    private var destinationCoordinate: (lat: Double, lng: Double)? {
        guard let lat = destination?.lat, let lng = destination?.lng else { return nil }
        return (lat: lat, lng: lng)
    }

    @ViewBuilder
    private var destinationPanel: some View {
        Eyebrow("Destination").padding(.bottom, 6)
        OpenDashCard(padding: 12) {
            HStack(alignment: .top, spacing: 0) {
                ODIconView(icon: .locationPin, size: 20)
                    .foregroundStyle(Color(theme.primary))
                    .frame(width: 40, height: 40)
                    .background(Color(theme.primaryContainer))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                Spacer().frame(width: 13)
                VStack(alignment: .leading, spacing: 3) {
                    Text(routeViewModel.state.isResolving ? "Resolving..." : destinationName)
                        .font(ODFont.sans(17, .bold))
                        .foregroundStyle(Color(theme.onSurface))
                        .multilineTextAlignment(.leading)
                    if !destinationSub.isEmpty {
                        Text(destinationSub)
                            .font(ODFont.mono(13))
                            .foregroundStyle(Color(theme.onSurfaceVariant))
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    /// iOS has no "share into an app" intent filter, so a map link can also be pasted
    /// straight in. The bundled share extension covers the Android share flow.
    @ViewBuilder
    private var pastePanel: some View {
        OpenDashBtn(
            "Paste a map link",
            icon: .symbol("doc.on.clipboard"),
            variant: .secondary,
            size: .md,
            fillWidth: true
        ) {
            pasteFromClipboard()
        }
        if let pasteError {
            Text(pasteError)
                .font(ODFont.sans(12))
                .foregroundStyle(Color(theme.onSurfaceVariant))
                .padding(.top, 8)
        }
    }

    @ViewBuilder
    private var locationPanel: some View {
        if hasDestination && !location.isLocationUsable {
            LocationDisabledCard(onEnableLocation: enableLocation)
            Spacer().frame(height: 18)
        }
    }

    @ViewBuilder
    private var statsPanel: some View {
        if hasRouteStats {
            let state = routeViewModel.state
            HStack(spacing: 8) {
                RouteStat(
                    value: state.routing ? "..." : (state.distanceText ?? ""),
                    label: "Distance",
                    icon: .symbol(OpenDashIcons.route)
                )
                RouteStat(
                    value: state.routing ? "..." : (state.durationText ?? ""),
                    label: "Duration",
                    icon: .symbol(OpenDashIcons.clock)
                )
                RouteStat(
                    value: state.routing ? "..." : (state.etaText ?? ""),
                    label: "Arrive",
                    icon: .symbol(OpenDashIcons.cal)
                )
            }
            Spacer().frame(height: 16)
        }
    }

    @ViewBuilder
    private var actionPanel: some View {
        let needsLocation = hasDestination && !location.isLocationUsable
        OpenDashBtn(
            needsLocation ? "Enable location" : "Refresh route",
            icon: .symbol(needsLocation ? OpenDashIcons.recenter : OpenDashIcons.route),
            variant: .secondary,
            size: .md,
            enabled: hasDestination,
            fillWidth: true
        ) {
            if needsLocation {
                enableLocation()
            } else {
                routeViewModel.refreshRouteIfPossible()
            }
        }

        if hasDestination {
            Spacer().frame(height: 10)
            OpenDashBtn(
                "Save this destination",
                icon: .symbol(OpenDashIcons.pin),
                variant: .primary,
                size: .md,
                fillWidth: true
            ) {
                sheet = .save
            }
        }
    }

    @ViewBuilder
    private var savedPanel: some View {
        if !routeViewModel.saved.isEmpty {
            Spacer().frame(height: 22)
            Eyebrow("Saved destinations")
                .padding(.bottom, 6)
                .padding(.leading, 4)
            OpenDashCard(padding: 6) {
                ForEach(Array(routeViewModel.saved.enumerated()), id: \.element.id) { index, saved in
                    if index > 0 {
                        OpenDashDivider(horizontalPadding: 4)
                    }
                    SavedDestinationRow(
                        saved: saved,
                        onSelect: { routeViewModel.selectSaved(saved) },
                        onEdit: { sheet = .edit(saved) }
                    )
                }
            }
        }
    }

    private func pasteFromClipboard() {
        pasteError = nil
        let pasteboard = UIPasteboard.general
        let text = pasteboard.string ?? pasteboard.url?.absoluteString ?? ""
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            pasteError = "Clipboard is empty — copy a map link or geo: link first."
            return
        }
        let parsed = LocationParser.parse(text)
        guard parsed.url != nil || (parsed.lat != nil && parsed.lng != nil) else {
            pasteError = "That isn't a supported map link. Copy a Google Maps, OpenStreetMap or geo: link."
            return
        }
        routeViewModel.handleSharedText(text)
    }

    /// Prompts for location the first time, and afterwards deep-links into Settings —
    /// the iOS counterpart of Android's `ACTION_LOCATION_SOURCE_SETTINGS` intent.
    private func enableLocation() {
        if location.needsPermissionPrompt {
            routeViewModel.requestLocationAccess()
            return
        }
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}

private enum RouteSheet: Identifiable {
    case save
    case edit(SavedLocation)

    var id: String {
        switch self {
        case .save: return "save"
        case .edit(let saved): return "edit-\(saved.id)-\(saved.sid)"
        }
    }
}

private struct RouteStat: View {
    @Environment(\.odTheme) private var theme
    let value: String
    let label: String
    let icon: ODIcon

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ODIconView(icon: icon, size: 17)
                .foregroundStyle(Color(theme.primary))
            Text(value)
                .font(ODFont.mono(18, .semibold))
                .foregroundStyle(Color(theme.onSurface))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Eyebrow(label).padding(.top, 3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .background(Color(theme.surfaceContainer))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color(theme.outlineVariant), lineWidth: 1)
        )
    }
}

private struct SavedDestinationRow: View {
    @Environment(\.odTheme) private var theme
    let saved: SavedLocation
    let onSelect: () -> Void
    let onEdit: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onSelect) {
                HStack(spacing: 0) {
                    ODIconView(icon: .locationPin, size: 20)
                        .foregroundStyle(Color(theme.primary))
                    Spacer().frame(width: 13)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(saved.name)
                            .font(ODFont.sans(14.5, .semibold))
                            .foregroundStyle(Color(theme.onSurface))
                            .lineLimit(1)
                        Text(
                            saved.note.isEmpty
                                ? String(format: "%.4f, %.4f", saved.lat, saved.lng)
                                : saved.note
                        )
                        .font(ODFont.mono(12))
                        .foregroundStyle(Color(theme.onSurfaceVariant))
                        .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onEdit) {
                ODIconView(icon: .symbol(OpenDashIcons.edit), size: 18)
                    .foregroundStyle(Color(theme.onSurfaceVariant))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Edit \(saved.name)")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 12)
    }
}

private struct LocationDisabledCard: View {
    @Environment(\.odTheme) private var theme
    let onEnableLocation: () -> Void

    var body: some View {
        OpenDashCard(padding: 14) {
            HStack(spacing: 0) {
                ODIconView(icon: .symbol(OpenDashIcons.recenter), size: 22)
                    .foregroundStyle(Color(theme.primary))
                Spacer().frame(width: 12)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Location is off")
                        .font(ODFont.sans(15, .semibold))
                        .foregroundStyle(Color(theme.onSurface))
                    Text("Enable location to refresh route distance and ETA.")
                        .font(ODFont.sans(12))
                        .foregroundStyle(Color(theme.onSurfaceVariant))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 10)
                OpenDashBtn("Enable", variant: .secondary, size: .sm, action: onEnableLocation)
            }
        }
    }
}

struct SaveLocationSheet: View {
    let title: String
    let defaultName: String
    let defaultNote: String
    let showsDelete: Bool
    let onSave: (String, String) -> Void
    let onDelete: (() -> Void)?
    let onDismiss: () -> Void

    @State private var name: String
    @State private var note: String

    init(
        title: String,
        defaultName: String,
        defaultNote: String,
        showsDelete: Bool,
        onSave: @escaping (String, String) -> Void,
        onDelete: (() -> Void)?,
        onDismiss: @escaping () -> Void
    ) {
        self.title = title
        self.defaultName = defaultName
        self.defaultNote = defaultNote
        self.showsDelete = showsDelete
        self.onSave = onSave
        self.onDelete = onDelete
        self.onDismiss = onDismiss
        _name = State(initialValue: defaultName)
        _note = State(initialValue: defaultNote)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                TextField(showsDelete ? "Note" : "Note (optional)", text: $note)
                if showsDelete, let onDelete {
                    Button("Delete", role: .destructive, action: onDelete)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onDismiss) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(
                            name.trimmingCharacters(in: .whitespacesAndNewlines),
                            note.trimmingCharacters(in: .whitespacesAndNewlines)
                        )
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
