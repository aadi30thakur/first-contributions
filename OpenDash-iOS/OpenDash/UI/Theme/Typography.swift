import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The Android build pulls Geist / Geist Mono from the Google Fonts provider at runtime.
/// iOS has no equivalent provider, so OpenDash uses bundled Geist faces when they are
/// present and otherwise falls back to the system faces with matching design
/// (rounded-neutral for text, monospaced for figures). Drop the .ttf files into
/// `OpenDash/Resources/Fonts/` and list them in `Config/OpenDash-Info.plist` to enable them.
enum ODFont {

    private static let sansName = "Geist"
    private static let monoName = "GeistMono-Regular"

    private static let hasSans: Bool = isAvailable(sansName)
    private static let hasMono: Bool = isAvailable(monoName)

    private static func isAvailable(_ name: String) -> Bool {
        #if canImport(UIKit)
        return UIFont(name: name, size: 12) != nil
        #else
        return false
        #endif
    }

    static func sans(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        hasSans
            ? .custom(sansName, size: size).weight(weight)
            : .system(size: size, weight: weight, design: .default)
    }

    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        hasMono
            ? .custom(monoName, size: size).weight(weight)
            : .system(size: size, weight: weight, design: .monospaced)
    }

    // Named styles mirroring the Android `Typography` block.
    static var displayLarge: Font { mono(44, .semibold) }
    static var headlineLarge: Font { sans(32, .bold) }
    static var headlineMedium: Font { sans(28, .bold) }
    static var headlineSmall: Font { sans(24, .semibold) }
    static var titleLarge: Font { sans(22, .bold) }
    static var titleMedium: Font { sans(16, .semibold) }
    static var titleSmall: Font { sans(14, .semibold) }
    static var bodyLarge: Font { sans(16) }
    static var bodyMedium: Font { sans(14) }
    static var labelLarge: Font { sans(14, .semibold) }
    static var labelSmall: Font { mono(11) }
}
