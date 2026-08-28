import Foundation

/// Straight port of the Android `Color.kt` palette.
enum OpenDashPalette {
    static let bg0 = ODColor(argb: 0xFF07_0707)
    static let bg1 = ODColor(argb: 0xFF10_1010)
    static let surf1 = ODColor(argb: 0xFF1A_1A1B)
    static let surf2 = ODColor(argb: 0xFF24_2426)
    static let surf3 = ODColor(argb: 0xFF30_2B25)

    static let gold = ODColor(argb: 0xFFB7_8B4B)
    static let goldBright = ODColor(argb: 0xFFC6_A46A)
    static let goldDeep = ODColor(argb: 0xFF8B_6439)
    static let goldTint = ODColor(argb: 0x33B7_8B4B)
    static let goldTint2 = ODColor(argb: 0x22C6_A46A)
    static let goldGlow = ODColor(argb: 0x55C6_A46A)
    static let onGold = ODColor(argb: 0xFF07_0707)

    static let textHi = ODColor(argb: 0xFFC8_C4BD)
    static let textMid = ODColor(argb: 0xFFA8_9B88)
    static let textLo = ODColor(argb: 0xFF71_6A61)

    static let line = ODColor(argb: 0x2EC6_A46A)
    static let line2 = ODColor(argb: 0x1FC8_C4BD)
    static let line3 = ODColor(argb: 0x383F_3327)
    static let mapBase = ODColor(argb: 0xFF11_1315)
    static let offline = ODColor(argb: 0xFF89_8989)

    static let alert = ODColor(argb: 0xFFFF_6B6B)
    static let warn = ODColor(argb: 0xFFFF_C857)
    static let danger = ODColor(argb: 0xFFFF_6B6B)
    static let ok = ODColor(argb: 0xFF5E_E0A0)
}

/// One selectable appearance. `colors` holds the six seed values in the same order as the
/// Android definition, and the derived roles reproduce its `get()` accessors verbatim.
struct OpenDashThemeVariant: Identifiable, Hashable {
    let name: String
    let theme: String
    let colors: [ODColor]

    var id: String { name }

    init(name: String, theme: String, colors: [UInt32]) {
        self.name = name
        self.theme = theme
        self.colors = colors.map { ODColor(argb: $0) }
    }

    var background: ODColor { colors[0] }

    var text: ODColor {
        switch name {
        case "Kamet White": return colors[4]
        case "Slate Himalayan Salt", "Slate Poppy Blue": return colors[3]
        case "Kaza Brown": return colors[4]
        default: return colors[5]
        }
    }

    var textMid: ODColor {
        switch name {
        case "Kamet White": return colors[3]
        case "Slate Himalayan Salt", "Slate Poppy Blue": return colors[2]
        case "Kaza Brown": return colors[3]
        default: return background.lerp(to: text, 0.68)
        }
    }

    var surfaceLow: ODColor { background.lerp(to: text, 0.055) }
    var surface: ODColor { background.lerp(to: text, 0.095) }
    var surfaceHigh: ODColor { background.lerp(to: text, 0.15) }

    var accent: ODColor {
        switch name {
        case "Slate Himalayan Salt", "Slate Poppy Blue": return colors[4]
        case "Kamet White": return colors[3]
        default: return colors[3]
        }
    }

    var accentStrong: ODColor {
        switch name {
        case "Slate Himalayan Salt", "Slate Poppy Blue": return colors[4]
        case "Kamet White": return colors[4]
        default: return colors[4]
        }
    }

    /// Variants that track the system light/dark setting rather than defining their own palette.
    var followsSystemAppearance: Bool {
        name == "Auto Day/Night" || name == "Dynamic Wallpaper"
    }
}

let openDashThemeVariants: [OpenDashThemeVariant] = [
    OpenDashThemeVariant(
        name: "Dynamic Wallpaper",
        theme: "System accent palette",
        colors: [0xFF10_1014, 0xFF2A_2630, 0xFF62_5B71, 0xFF67_50A4, 0xFFD0_BCFF, 0xFFE6_E1E5]
    ),
    OpenDashThemeVariant(
        name: "Auto Day/Night",
        theme: "System black and white",
        colors: [0xFF00_0000, 0xFF20_2124, 0xFF5F_6368, 0xFF9A_A0A6, 0xFFE8_EAED, 0xFFFF_FFFF]
    ),
    OpenDashThemeVariant(
        name: "Mana Black",
        theme: "Monochrome camo / stealth grey",
        colors: [0xFF0B_0C0E, 0xFF1F_2225, 0xFF3F_4448, 0xFF7D_8588, 0xFFB4_B9BA, 0xFFC9_C7C3]
    ),
    OpenDashThemeVariant(
        name: "Hanle Black",
        theme: "Black + bronze adventure",
        colors: [0xFF07_0707, 0xFF24_2426, 0xFF8B_6439, 0xFFB7_8B4B, 0xFFC6_A46A, 0xFFC8_C4BD]
    ),
    OpenDashThemeVariant(
        name: "Kamet White",
        theme: "Ice white / grey camo",
        colors: [0xFFE6_E6DD, 0xFFC9_CBC5, 0xFF8D_918D, 0xFF34_383A, 0xFF0A_0B0C, 0xFFBF_C0BC]
    ),
    OpenDashThemeVariant(
        name: "Slate Himalayan Salt",
        theme: "Grey camo + red accent",
        colors: [0xFF08_090A, 0xFF22_2629, 0xFF5E_6364, 0xFFAE_B3AF, 0xFFE0_5257, 0xFF9A_3B43]
    ),
    OpenDashThemeVariant(
        name: "Slate Poppy Blue",
        theme: "Grey slate + blue accent",
        colors: [0xFF08_090A, 0xFF20_2428, 0xFF4E_565A, 0xFF7B_8285, 0xFF3F_78B7, 0xFF18_3E68]
    ),
    OpenDashThemeVariant(
        name: "Kaza Brown",
        theme: "Desert cream / neutral adventure",
        colors: [0xFF09_0A0A, 0xFF25_282A, 0xFF68_6B66, 0xFFC8_C4B0, 0xFFE6_E2D0, 0xFFC7_C4BA]
    ),
]

let openDashDefaultVariant = openDashThemeVariants.first { $0.name == "Hanle Black" } ?? openDashThemeVariants[0]
