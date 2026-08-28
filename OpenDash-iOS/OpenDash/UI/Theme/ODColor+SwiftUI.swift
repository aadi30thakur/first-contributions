import SwiftUI

extension ODColor {
    /// SwiftUI bridge, kept apart from the value type so the palette maths stays testable
    /// without a UI framework.
    var color: Color {
        Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }
}

extension Color {
    init(_ value: ODColor) { self = value.color }
}
