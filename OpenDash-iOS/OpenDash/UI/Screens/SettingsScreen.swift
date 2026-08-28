import SwiftUI

private enum SettingsSheet: Identifiable {
    case share(URL)
    case rides

    var id: String {
        switch self {
        case .share(let url): return "share-\(url.absoluteString)"
        case .rides: return "rides"
        }
    }
}

enum MorePage: String, Identifiable, Hashable {
    case root, settings, appearance, about, help, terms, license, changelog

    var id: String { rawValue }

    var title: String {
        switch self {
        case .root: return "More"
        case .settings: return "Settings"
        case .appearance: return "Appearance"
        case .about: return "About"
        case .help: return "Help"
        case .terms: return "Terms & Conditions"
        case .license: return "License"
        case .changelog: return "Changelog"
        }
    }
}

struct SettingsScreen: View {
    @Environment(\.odTheme) private var theme
    @EnvironmentObject private var app: AppEnvironment
    @ObservedObject var authViewModel: AuthViewModel
    @ObservedObject var ridesViewModel: RidesViewModel

    let onSignedOut: () -> Void
    var onOpenMapboxDebug: (() -> Void)?

    @State private var page: MorePage = .root
    @State private var units = "Kilometres"
    @State private var accountError: String?
    @State private var updateMessage: String?
    @State private var wallpaperStatus: String?
    @State private var sheet: SettingsSheet?

    var body: some View {
        Group {
            switch page {
            case .root, .settings:
                mainPage
            case .appearance:
                AppearancePage(onBack: { page = .root })
            case .about, .help, .terms, .license, .changelog:
                MoreInformationPage(page: page, onBack: { page = .root })
            }
        }
        .background(Color(theme.background))
        .sheet(item: $sheet) { route in
            switch route {
            case .share(let url):
                ShareSheet(items: [url])
            case .rides:
                RidesScreen(ridesViewModel: ridesViewModel, onBack: { sheet = nil })
                    .environment(\.odTheme, theme)
            }
        }
    }

    // MARK: - Root / Settings

    private var mainPage: some View {
        let auth = authViewModel.state
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    if page == .settings {
                        OpenDashIconBtn(
                            icon: .symbol(OpenDashIcons.chevronLeft),
                            action: { page = .root },
                            accessibilityLabel: "Back"
                        )
                        Spacer().frame(width: 10)
                    }
                    Text(page.title)
                        .font(ODFont.sans(26, .medium))
                        .foregroundStyle(Color(theme.onBackground))
                    Spacer(minLength: 0)
                }
                .padding(.top, 10)
                .padding(.bottom, 22)

                if page == .root {
                    rootContent
                } else {
                    settingsContent(auth: auth)
                }
            }
            .padding(18)
            .padding(.bottom, 24)
        }
    }

    @ViewBuilder
    private var rootContent: some View {
        SettingsGroup(padding: 6) {
            SettingRow(
                icon: .symbol(OpenDashIcons.sync),
                title: "Update from GitHub",
                sub: updateMessage ?? "Check the latest OpenDash release",
                last: true
            ) {
                OpenDashBtn("Check", variant: .secondary, size: .sm) {
                    updateMessage = "OpenDash \(AppConfig.versionName) is installed. "
                        + "Check GitHub Releases for newer builds."
                }
            }
        }

        SectionLabel("General")
        SettingsGroup(padding: 6) {
            DisclosureSettingRow(
                icon: .symbol(OpenDashIcons.gear),
                title: "Settings",
                sub: "Account, navigation, wallpapers, units"
            ) { page = .settings }
            DisclosureSettingRow(
                icon: .symbol(OpenDashIcons.palette),
                title: "Appearance",
                sub: "\(app.variant.name) · \(app.variant.theme)"
            ) { page = .appearance }
            DisclosureSettingRow(
                icon: .symbol(OpenDashIcons.history),
                title: "Ride history",
                sub: "Distance, duration and track for recorded rides"
            ) { sheet = .rides }
            if AppConfig.isDebug, AppConfig.useMapboxNavigation, let onOpenMapboxDebug {
                DisclosureSettingRow(
                    icon: .symbol(OpenDashIcons.navi),
                    title: "Mapbox debug",
                    sub: "Inspect the primary navigation provider"
                ) { onOpenMapboxDebug() }
            }
            DisclosureSettingRow(
                icon: .dash,
                title: "About",
                sub: "OpenDash v\(AppConfig.versionName)"
            ) { page = .about }
            DisclosureSettingRow(
                icon: .symbol(OpenDashIcons.bell),
                title: "Help",
                sub: "Navigation, vehicles, garage, and expenses"
            ) { page = .help }
            DisclosureSettingRow(
                icon: .symbol(OpenDashIcons.lock),
                title: "Terms & Conditions",
                sub: "Usage terms"
            ) { page = .terms }
            DisclosureSettingRow(
                icon: .symbol(OpenDashIcons.flag),
                title: "License",
                sub: "Open source notices"
            ) { page = .license }
            DisclosureSettingRow(
                icon: .symbol(OpenDashIcons.cal),
                title: "Changelog",
                sub: "App-only cleanup build",
                last: true
            ) { page = .changelog }
        }
    }

    /// Split into small builders so each view body stays cheap for the type checker.
    @ViewBuilder
    private func settingsContent(auth: AuthState) -> some View {
        accountSection(auth: auth)
        navigationProviderSection
        wallpapersSection
        unitsSection
        currencySection
        syncSection(auth: auth)
    }

    @ViewBuilder
    private func accountSection(auth: AuthState) -> some View {
        SectionLabel("Account")
        SettingsGroup(padding: 14) {
            HStack(spacing: 0) {
                SettingsIconBubble(icon: .symbol(OpenDashIcons.person))
                Spacer().frame(width: 14)
                VStack(alignment: .leading, spacing: 5) {
                    Text(auth.email ?? "Not signed in")
                        .font(ODFont.sans(15.5, .semibold))
                        .foregroundStyle(Color(theme.onSurface))
                    Text(auth.error ?? accountError ?? auth.syncStatus)
                        .font(ODFont.sans(12))
                        .foregroundStyle(Color(accountMessageColor(auth: auth)))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                OpenDashChip(
                    auth.syncActive ? "Sync on" : (auth.syncAvailable ? "Cloud" : "Local"),
                    tone: auth.syncActive ? .gold : .off,
                    dot: true
                )
            }
            Spacer().frame(height: 12)
            accountActions(auth: auth)
        }
    }

    private func accountMessageColor(auth: AuthState) -> ODColor {
        auth.error != nil || accountError != nil ? theme.error : theme.onSurfaceVariant
    }

    @ViewBuilder
    private func accountActions(auth: AuthState) -> some View {
        if auth.isSignedIn {
            HStack(spacing: 10) {
                OpenDashBtn(
                    "Sync now",
                    icon: .symbol(OpenDashIcons.sync),
                    variant: .secondary,
                    size: .sm,
                    enabled: !auth.loading,
                    fillWidth: true
                ) {
                    authViewModel.syncNow()
                }
                OpenDashBtn(
                    "Sign out",
                    variant: .danger,
                    size: .sm,
                    enabled: !auth.loading,
                    fillWidth: true
                ) {
                    authViewModel.signOut()
                    onSignedOut()
                }
            }
        } else if auth.syncAvailable {
            OpenDashBtn(
                auth.loading ? "Signing in..." : "Continue with Google",
                icon: .symbol(OpenDashIcons.sync),
                variant: .primary,
                size: .sm,
                enabled: !auth.loading,
                fillWidth: true
            ) {
                accountError = nil
                Task { await authViewModel.signInWithGoogle() }
            }
        }
    }

    @ViewBuilder
    private var navigationProviderSection: some View {
        if AppConfig.useMapboxNavigation {
            SectionLabel("Navigation provider")
            SettingsGroup(padding: 6) {
                SettingRow(
                    icon: .symbol(OpenDashIcons.navi),
                    title: "Mapbox navigation",
                    sub: AppConfig.mapboxAccessToken.isEmpty
                        ? "Token missing; set OD_MAPBOX_ACCESS_TOKEN and rebuild"
                        : "Primary route preview uses Mapbox",
                    last: true
                ) {
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { app.mapboxNavigationEnabled && !AppConfig.mapboxAccessToken.isEmpty },
                            set: { app.setMapboxNavigationEnabled($0) }
                        )
                    )
                    .labelsHidden()
                    .tint(Color(theme.primary))
                }
            }
        }
    }

    @ViewBuilder
    private var wallpapersSection: some View {
        SectionLabel("Wallpapers")
        SettingsGroup(padding: 6) {
            ForEach(Array(WallpaperCatalog.all.enumerated()), id: \.element.id) { index, asset in
                SettingRow(
                    icon: .symbol(OpenDashIcons.palette),
                    title: asset.title,
                    sub: asset.outputName,
                    last: index == WallpaperCatalog.all.count - 1
                ) {
                    wallpaperMenu(for: asset)
                }
            }
        }
        if let wallpaperStatus {
            Text(wallpaperStatus)
                .font(ODFont.sans(12))
                .foregroundStyle(Color(theme.onSurfaceVariant))
                .padding(.leading, 4)
                .padding(.top, 8)
        }
    }

    private func wallpaperMenu(for asset: WallpaperAsset) -> some View {
        Menu {
            Button("Save to Photos") { saveWallpaperToPhotos(asset) }
            Button("Save to Files\u{2026}") { shareWallpaper(asset) }
        } label: {
            HStack(spacing: 6) {
                ODIconView(icon: .symbol(OpenDashIcons.importDoc), size: 15)
                Text("Download").font(ODFont.sans(13.5, .semibold))
            }
            .foregroundStyle(Color(theme.onSurface))
            .padding(.horizontal, 14)
            .frame(height: 40)
            .overlay(
                RoundedRectangle(cornerRadius: ODShape.button, style: .continuous)
                    .stroke(Color(theme.outline), lineWidth: 1)
            )
        }
    }

    @ViewBuilder
    private var unitsSection: some View {
        SectionLabel("Units")
        SettingsGroup(padding: 14) {
            OpenDashSegmented(options: ["Kilometres", "Miles"], selection: $units)
        }
    }

    @ViewBuilder
    private var currencySection: some View {
        SectionLabel("Currency")
        SettingsGroup(padding: 6) {
            SettingRow(
                icon: .symbol(OpenDashIcons.chart),
                title: app.currency.code,
                sub: "\(app.currency.displayName) \u{00b7} \(app.currency.symbol)",
                last: true
            ) {
                currencyMenu
            }
        }
    }

    private var currencyMenu: some View {
        Menu {
            ForEach(OpenDashCurrency.allCases) { currency in
                Button {
                    app.selectCurrency(currency)
                } label: {
                    if currency == app.currency {
                        Label("\(currency.code) \u{2014} \(currency.displayName)", systemImage: OpenDashIcons.check)
                    } else {
                        Text("\(currency.code) \u{2014} \(currency.displayName)")
                    }
                }
            }
        } label: {
            ODIconView(icon: .symbol(OpenDashIcons.chevronRight), size: 18)
                .foregroundStyle(Color(theme.onSurfaceVariant))
        }
        .accessibilityLabel("Choose currency")
    }

    @ViewBuilder
    private func syncSection(auth: AuthState) -> some View {
        SectionLabel("Sync")
        SettingsGroup(padding: 6) {
            let syncText = syncSummary(auth: auth)
            SettingRow(
                icon: .symbol(OpenDashIcons.sync),
                title: syncText.title,
                sub: syncText.sub,
                last: true
            ) {
                OpenDashChip(auth.isSignedIn ? "On" : "Off", tone: auth.isSignedIn ? .gold : .off, dot: true)
            }
        }

        Text("OpenDash v\(AppConfig.versionName) \u{00b7} \(syncFooter(auth: auth))")
            .font(ODFont.mono(11))
            .foregroundStyle(Color(theme.onSurfaceVariant))
            .frame(maxWidth: .infinity)
            .padding(.top, 24)
    }

    private func syncFooter(auth: AuthState) -> String {
        if !auth.syncAvailable { return "local only" }
        return auth.isSignedIn ? "sync on" : "sync off"
    }

    private func syncSummary(auth: AuthState) -> (title: String, sub: String) {
        if !auth.syncAvailable {
            return ("Local only", "Add your own Firebase project to sync across devices")
        }
        if auth.isSignedIn {
            return ("Synced", auth.email ?? "Signed in")
        }
        return ("Not signed in", "Sign in to sync across devices; data stays local until then")
    }

    private func saveWallpaperToPhotos(_ asset: WallpaperAsset) {
        WallpaperCatalog.saveToPhotos(asset) { result in
            DispatchQueue.main.async {
                switch result {
                case .saved: wallpaperStatus = "Saved \(asset.title) to Photos"
                case .failed(let message): wallpaperStatus = message
                }
            }
        }
    }

    private func shareWallpaper(_ asset: WallpaperAsset) {
        guard let url = WallpaperCatalog.shareableCopy(of: asset) else {
            wallpaperStatus = "Could not save \(asset.title)"
            return
        }
        wallpaperStatus = nil
        sheet = .share(url)
    }
}

// MARK: - Appearance

private struct AppearancePage: View {
    @Environment(\.odTheme) private var theme
    @EnvironmentObject private var app: AppEnvironment
    let onBack: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenHeader(title: "Appearance", onBack: onBack)

                SectionLabel("Theme")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(openDashThemeVariants) { variant in
                            ThemePreviewCard(
                                variant: variant,
                                selected: app.variant.name == variant.name
                            ) {
                                app.selectTheme(variant)
                            }
                        }
                    }
                    .padding(.vertical, 8)
                }

                SectionLabel("Display")
                SettingsGroup(padding: 6) {
                    SettingRow(
                        icon: .symbol(OpenDashIcons.moon),
                        title: "OLED dark mode",
                        sub: "Use pure black surfaces where possible",
                        last: true
                    ) {
                        Toggle(
                            "",
                            isOn: Binding(get: { app.oledDark }, set: { app.setOledDark($0) })
                        )
                        .labelsHidden()
                        .tint(Color(theme.primary))
                    }
                }
            }
            .padding(18)
            .padding(.bottom, 24)
        }
        .background(Color(theme.background))
    }
}

private struct ThemePreviewCard: View {
    @Environment(\.odTheme) private var theme
    let variant: OpenDashThemeVariant
    let selected: Bool
    let onTap: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Button(action: onTap) {
                ZStack(alignment: .topLeading) {
                    Color(variant.background)
                    VStack(alignment: .leading, spacing: 0) {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(variant.surfaceHigh))
                            .frame(width: 88, height: 24)
                        Spacer()
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Color(variant.surface))
                            .frame(width: 72, height: 82)
                        Spacer()
                        HStack(spacing: 10) {
                            ZStack {
                                Circle().fill(Color(variant.accent)).frame(width: 28, height: 28)
                                if selected {
                                    Image(systemName: OpenDashIcons.check)
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(Color(variant.background))
                                }
                            }
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(variant.textMid.opacity(0.8)))
                                .frame(height: 24)
                        }
                    }
                    .padding(14)
                }
                .frame(width: 140, height: 190)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(
                            Color(selected ? variant.accent : variant.textMid.opacity(0.42)),
                            lineWidth: 3
                        )
                )
            }
            .buttonStyle(.plain)

            Text(variant.name)
                .font(ODFont.sans(13, selected ? .semibold : .regular))
                .foregroundStyle(Color(selected ? theme.primary : theme.onSurfaceVariant))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .padding(.top, 10)
        }
        .frame(width: 140)
    }
}

// MARK: - Information pages

private struct MoreInformationPage: View {
    @Environment(\.odTheme) private var theme
    let page: MorePage
    let onBack: () -> Void

    private var sections: [(String, String)] {
        switch page {
        case .about:
            return [
                (
                    "OpenDash v\(AppConfig.versionName)",
                    "Open-source route preview, ride management, vehicle, garage, maintenance, "
                        + "expense, and wallpaper download tools."
                ),
                (
                    "Privacy",
                    "OpenDash works locally by default. Your ride, vehicle, and expense data stays "
                        + "on this device unless sync is enabled."
                ),
            ]
        case .help:
            return [
                ("Navigation", "Share a destination or geo link, then review the route before you ride."),
                ("Vehicles", "Track vehicles, PUC and insurance dates, odometer, and service information."),
                ("Garage", "Log fuel, parts, maintenance, and service history."),
                ("Wallpapers", "Open Settings, choose a wallpaper, and save it to Photos or Files."),
                ("Expenses", "Track ride and ownership costs with monthly and all-time views."),
            ]
        case .terms:
            return [
                ("Independent project", "OpenDash is independent and community-built."),
                (
                    "Ride responsibly",
                    "Configure the app before riding. Do not interact with the phone in motion, and "
                        + "always follow local laws and road conditions."
                ),
                (
                    "No warranty",
                    "The software is provided without warranty. Compatibility can vary by device and "
                        + "connected applications."
                ),
            ]
        case .license:
            return [
                ("OpenDash", "Distributed under the license included with the source repository."),
                (
                    "Open-source components",
                    "OpenDash for iOS uses Swift, SwiftUI, MapKit, SQLite, and OSRM under their "
                        + "respective licenses."
                ),
                ("Source", "github.com/subtlesayak/open-dash"),
            ]
        case .changelog:
            return [
                (
                    "1.3.5 cleanup",
                    [
                        "Removed dash connection, projection, protocol, and dash wallpaper surfaces.",
                        "Kept app-only features: vehicles, garage, maintenance, expenses, saved "
                            + "destinations, route preview, and sync.",
                        "Added bundled wallpaper downloads in Settings.",
                        "Home screen is hidden; navigation uses four tabs.",
                    ].map { "- \($0)" }.joined(separator: "\n")
                ),
            ]
        default:
            return []
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenHeader(title: page.title, onBack: onBack)
                ForEach(sections, id: \.0) { title, body in
                    SettingsGroup(padding: 16) {
                        Text(title)
                            .font(ODFont.sans(16, .semibold))
                            .foregroundStyle(Color(theme.onSurface))
                        Text(body)
                            .font(ODFont.sans(13))
                            .foregroundStyle(Color(theme.onSurfaceVariant))
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 6)
                    }
                    .padding(.bottom, 12)
                }
            }
            .padding(18)
            .padding(.bottom, 24)
        }
        .background(Color(theme.background))
    }
}

struct SectionLabel: View {
    @Environment(\.odTheme) private var theme
    let label: String

    init(_ label: String) { self.label = label }

    var body: some View {
        Text(label)
            .font(ODFont.sans(13, .semibold))
            .foregroundStyle(Color(theme.primary))
            .padding(.top, 22)
            .padding(.bottom, 9)
            .padding(.leading, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
