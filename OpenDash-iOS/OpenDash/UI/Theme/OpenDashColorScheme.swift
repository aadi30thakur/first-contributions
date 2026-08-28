import Foundation

/// The Material 3 colour roles the screens use, resolved to concrete colours.
/// Named after the Compose `ColorScheme` members so the ported views read the same.
struct OpenDashColorScheme {
    var primary: ODColor
    var onPrimary: ODColor
    var primaryContainer: ODColor
    var onPrimaryContainer: ODColor
    var secondary: ODColor
    var onSecondary: ODColor
    var tertiary: ODColor
    var onTertiary: ODColor
    var tertiaryContainer: ODColor
    var onTertiaryContainer: ODColor
    var background: ODColor
    var onBackground: ODColor
    var surface: ODColor
    var onSurface: ODColor
    var surfaceDim: ODColor
    var surfaceBright: ODColor
    var surfaceContainerLowest: ODColor
    var surfaceContainerLow: ODColor
    var surfaceContainer: ODColor
    var surfaceContainerHigh: ODColor
    var surfaceContainerHighest: ODColor
    var surfaceVariant: ODColor
    var onSurfaceVariant: ODColor
    var outline: ODColor
    var outlineVariant: ODColor
    var error: ODColor
    var onError: ODColor
    var errorContainer: ODColor
    var onErrorContainer: ODColor
    var scrim: ODColor
    var isDark: Bool

    /// The `withOledDark` transform: pure-black surfaces where possible.
    func withOledDark(_ enabled: Bool) -> OpenDashColorScheme {
        guard enabled else { return self }
        let black = ODColor.black
        let lifted = ODColor(argb: 0xFF05_0505)
        let raised = ODColor(argb: 0xFF0A_0A0A)
        var copy = self
        copy.background = black
        copy.surface = black
        copy.surfaceDim = black
        copy.surfaceContainerLowest = black
        copy.surfaceContainerLow = lifted
        copy.surfaceContainer = raised
        copy.surfaceVariant = raised
        return copy
    }

    static func autoDayNight(dark: Bool) -> OpenDashColorScheme {
        if dark {
            return OpenDashColorScheme(
                primary: .white,
                onPrimary: .black,
                primaryContainer: ODColor(argb: 0xFF30_3134),
                onPrimaryContainer: .white,
                secondary: ODColor(argb: 0xFFBD_C1C6),
                onSecondary: .black,
                tertiary: OpenDashPalette.warn,
                onTertiary: OpenDashPalette.bg1,
                tertiaryContainer: OpenDashPalette.warn.opacity(0.18),
                onTertiaryContainer: OpenDashPalette.warn,
                background: .black,
                onBackground: .white,
                surface: ODColor(argb: 0xFF15_1515),
                onSurface: .white,
                surfaceDim: .black,
                surfaceBright: ODColor(argb: 0xFF30_3134),
                surfaceContainerLowest: .black,
                surfaceContainerLow: ODColor(argb: 0xFF10_1010),
                surfaceContainer: ODColor(argb: 0xFF1D_1D1F),
                surfaceContainerHigh: ODColor(argb: 0xFF26_2628),
                surfaceContainerHighest: ODColor(argb: 0xFF30_3134),
                surfaceVariant: ODColor(argb: 0xFF30_3134),
                onSurfaceVariant: ODColor(argb: 0xFFBD_C1C6),
                outline: ODColor.white.opacity(0.28),
                outlineVariant: ODColor.white.opacity(0.14),
                error: OpenDashPalette.alert,
                onError: .white,
                errorContainer: OpenDashPalette.alert.opacity(0.16),
                onErrorContainer: OpenDashPalette.alert,
                scrim: .black,
                isDark: true
            )
        }
        return OpenDashColorScheme(
            primary: .black,
            onPrimary: .white,
            primaryContainer: ODColor(argb: 0xFFE8_EAED),
            onPrimaryContainer: .black,
            secondary: ODColor(argb: 0xFF3C_4043),
            onSecondary: .white,
            tertiary: OpenDashPalette.warn,
            onTertiary: OpenDashPalette.bg1,
            tertiaryContainer: OpenDashPalette.warn.opacity(0.18),
            onTertiaryContainer: OpenDashPalette.warn,
            background: .white,
            onBackground: .black,
            surface: ODColor(argb: 0xFFF8_F9FA),
            onSurface: .black,
            surfaceDim: ODColor(argb: 0xFFDA_DCE0),
            surfaceBright: .white,
            surfaceContainerLowest: .white,
            surfaceContainerLow: ODColor(argb: 0xFFF8_F9FA),
            surfaceContainer: ODColor(argb: 0xFFF1_F3F4),
            surfaceContainerHigh: ODColor(argb: 0xFFE8_EAED),
            surfaceContainerHighest: ODColor(argb: 0xFFDA_DCE0),
            surfaceVariant: ODColor(argb: 0xFFDA_DCE0),
            onSurfaceVariant: ODColor(argb: 0xFF3C_4043),
            outline: ODColor.black.opacity(0.26),
            outlineVariant: ODColor.black.opacity(0.13),
            error: OpenDashPalette.alert,
            onError: .white,
            errorContainer: OpenDashPalette.alert.opacity(0.16),
            onErrorContainer: OpenDashPalette.alert,
            scrim: .black,
            isDark: false
        )
    }

    static func from(variant: OpenDashThemeVariant) -> OpenDashColorScheme {
        OpenDashColorScheme(
            primary: variant.accentStrong,
            onPrimary: variant.background,
            primaryContainer: variant.accent.opacity(0.28),
            onPrimaryContainer: variant.accentStrong,
            secondary: variant.textMid,
            onSecondary: variant.background,
            tertiary: OpenDashPalette.warn,
            onTertiary: OpenDashPalette.bg1,
            tertiaryContainer: OpenDashPalette.warn.opacity(0.18),
            onTertiaryContainer: OpenDashPalette.warn,
            background: variant.background,
            onBackground: variant.text,
            surface: variant.surface,
            onSurface: variant.text,
            surfaceDim: variant.background,
            surfaceBright: variant.surfaceHigh,
            surfaceContainerLowest: variant.background,
            surfaceContainerLow: variant.surfaceLow,
            surfaceContainer: variant.surface,
            surfaceContainerHigh: variant.surfaceHigh,
            surfaceContainerHighest: variant.surfaceHigh,
            surfaceVariant: variant.surfaceHigh,
            onSurfaceVariant: variant.textMid,
            outline: variant.textMid.opacity(0.28),
            outlineVariant: variant.textMid.opacity(0.14),
            error: OpenDashPalette.alert,
            onError: variant.text,
            errorContainer: OpenDashPalette.alert.opacity(0.16),
            onErrorContainer: OpenDashPalette.alert,
            scrim: .black,
            isDark: variant.background.luminance < 0.5
        )
    }

    static func resolve(variant: OpenDashThemeVariant, systemDark: Bool, oledDark: Bool) -> OpenDashColorScheme {
        let base: OpenDashColorScheme
        switch variant.name {
        case "Dynamic Wallpaper", "Auto Day/Night":
            // iOS exposes no wallpaper-derived palette, so both system-following variants use
            // the neutral day/night scheme; "Dynamic Wallpaper" keeps its seed accent below.
            base = autoDayNight(dark: systemDark)
        default:
            base = from(variant: variant)
        }
        if variant.name == "Dynamic Wallpaper" {
            var tinted = base
            tinted.primary = systemDark ? variant.colors[4] : variant.colors[3]
            tinted.onPrimary = systemDark ? variant.colors[0] : .white
            tinted.primaryContainer = variant.colors[3].opacity(systemDark ? 0.28 : 0.18)
            tinted.onPrimaryContainer = systemDark ? variant.colors[4] : variant.colors[3]
            return tinted.withOledDark(oledDark)
        }
        return base.withOledDark(oledDark)
    }
}

/// Persisted appearance choice. Mirrors the Android `OpenDashThemeController` object.
final class OpenDashThemeController: @unchecked Sendable {
    static let shared = OpenDashThemeController()

    private static let keyVariant = "appearance.theme_variant"
    private static let keyOledDark = "appearance.oled_dark"

    private let defaults: UserDefaults
    private let lock = NSLock()
    private var _variant = openDashDefaultVariant
    private var _oledDark = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var variant: OpenDashThemeVariant {
        lock.lock(); defer { lock.unlock() }
        return _variant
    }

    var oledDark: Bool {
        lock.lock(); defer { lock.unlock() }
        return _oledDark
    }

    func initialize() {
        let saved = defaults.string(forKey: Self.keyVariant) ?? openDashDefaultVariant.name
        lock.lock()
        _variant = openDashThemeVariants.first { $0.name == saved } ?? openDashDefaultVariant
        _oledDark = defaults.bool(forKey: Self.keyOledDark)
        lock.unlock()
    }

    func select(_ variant: OpenDashThemeVariant) {
        lock.lock()
        _variant = variant
        lock.unlock()
        defaults.set(variant.name, forKey: Self.keyVariant)
        NotificationCenter.default.post(name: .openDashThemeChanged, object: nil)
    }

    func setOledDark(_ enabled: Bool) {
        lock.lock()
        _oledDark = enabled
        lock.unlock()
        defaults.set(enabled, forKey: Self.keyOledDark)
        NotificationCenter.default.post(name: .openDashThemeChanged, object: nil)
    }
}
