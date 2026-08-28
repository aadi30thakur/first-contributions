import SwiftUI

private struct OpenDashColorSchemeKey: EnvironmentKey {
    static let defaultValue = OpenDashColorScheme.from(variant: openDashDefaultVariant)
}

extension EnvironmentValues {
    /// The resolved OpenDash colour roles, read by every ported view as `theme`.
    var odTheme: OpenDashColorScheme {
        get { self[OpenDashColorSchemeKey.self] }
        set { self[OpenDashColorSchemeKey.self] = newValue }
    }
}
