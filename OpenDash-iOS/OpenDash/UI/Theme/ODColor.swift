import Foundation

/// A plain sRGB colour value.
///
/// The Android theme derives most surfaces by interpolating between the variant background
/// and its text colour (`lerp(background, text, 0.055f)` and friends). Keeping the raw
/// components here lets the port reproduce those derivations exactly instead of guessing
/// hex values per variant.
struct ODColor: Hashable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double

    init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    /// `0xAARRGGBB`, matching the Android `Color(0xFF101014)` literals.
    init(argb: UInt32) {
        alpha = Double((argb >> 24) & 0xFF) / 255.0
        red = Double((argb >> 16) & 0xFF) / 255.0
        green = Double((argb >> 8) & 0xFF) / 255.0
        blue = Double(argb & 0xFF) / 255.0
    }

    func opacity(_ value: Double) -> ODColor {
        ODColor(red: red, green: green, blue: blue, alpha: value)
    }

    /// Component-wise sRGB interpolation — the counterpart of Compose's `lerp(Color, Color, Float)`.
    func lerp(to other: ODColor, _ fraction: Double) -> ODColor {
        let t = min(max(fraction, 0), 1)
        return ODColor(
            red: red + (other.red - red) * t,
            green: green + (other.green - green) * t,
            blue: blue + (other.blue - blue) * t,
            alpha: alpha + (other.alpha - alpha) * t
        )
    }

    /// Relative luminance, used to pick a readable status-bar style per theme.
    var luminance: Double {
        func channel(_ value: Double) -> Double {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(red) + 0.7152 * channel(green) + 0.0722 * channel(blue)
    }

    static let black = ODColor(argb: 0xFF00_0000)
    static let white = ODColor(argb: 0xFFFF_FFFF)
}
