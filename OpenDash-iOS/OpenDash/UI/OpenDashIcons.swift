import SwiftUI

/// SF Symbol names matching the Android `OpenDashIcons` aliases one-for-one, plus the three
/// custom vectors (`dash`, `chain`, `locationPin`) drawn as SwiftUI `Shape`s the way the
/// Android build builds them from SVG path data.
enum OpenDashIcons {
    static let home = "house"
    static let route = "point.topleft.down.to.point.bottomright.curvepath"
    static let navi = "location.north.fill"
    static let wrench = "wrench.and.screwdriver"
    static let fuel = "fuelpump"
    static let history = "clock.arrow.circlepath"
    static let gear = "gearshape"
    static let bt = "wave.3.right"
    static let wifi = "wifi"
    static let chevronRight = "chevron.right"
    static let chevronLeft = "chevron.left"
    static let chevronDown = "chevron.down"
    static let plus = "plus"
    static let minus = "minus"
    static let recenter = "location"
    static let cross = "scope"
    static let mic = "mic"
    static let bell = "bell"
    static let check = "checkmark"
    static let close = "xmark"
    static let arrowUp = "location.north.fill"
    static let gauge = "speedometer"
    static let cal = "calendar"
    static let pin = "mappin.and.ellipse"
    static let share = "square.and.arrow.up"
    static let power = "power"
    static let person = "person"
    static let palette = "paintpalette"
    static let search = "magnifyingglass"
    static let lock = "lock"
    static let mail = "envelope"
    static let chart = "chart.bar"
    static let speaker = "speaker.wave.2"
    static let speakerOff = "speaker.slash"
    static let drop = "drop"
    static let trend = "chart.line.uptrend.xyaxis"
    static let moon = "moon"
    static let sync = "arrow.triangle.2.circlepath"
    static let motor = "bicycle"
    static let flag = "flag"
    static let clock = "clock"
    static let road = "ruler"
    static let target = "scope"
    static let thermo = "thermometer.medium"
    static let edit = "square.and.pencil"
    static let zap = "bolt"
    static let units = "ruler"
    static let trash = "trash"
    static let doc = "doc.text"
    static let importDoc = "square.and.arrow.down"
}

// MARK: - Custom vector icons

/// Concentric rings — the round bike-dash mark used on the login screen.
struct DashMarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        path.addEllipse(in: CGRect(
            x: center.x - side * 0.375, y: center.y - side * 0.375,
            width: side * 0.75, height: side * 0.75
        ))
        path.addEllipse(in: CGRect(
            x: center.x - side * 0.1667, y: center.y - side * 0.1667,
            width: side / 3, height: side / 3
        ))
        return path
    }
}

/// Two interlocking half-links — the drive-chain maintenance icon.
struct ChainShape: Shape {
    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let unit = side / 24
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * unit, y: rect.minY + y * unit)
        }
        var path = Path()
        path.move(to: point(9, 12))
        path.addArc(
            center: point(12, 12), radius: 3 * unit,
            startAngle: .degrees(180), endAngle: .degrees(0), clockwise: true
        )
        path.move(to: point(15, 12))
        path.addArc(
            center: point(12, 12), radius: 3 * unit,
            startAngle: .degrees(0), endAngle: .degrees(180), clockwise: true
        )
        return path
    }
}

/// Teardrop pin with a hollow centre — the saved-destination marker.
struct LocationPinShape: Shape {
    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let unit = side / 24
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * unit, y: rect.minY + y * unit)
        }
        var path = Path()
        path.move(to: point(12, 21))
        path.addCurve(to: point(5, 10), control1: point(8, 17), control2: point(5, 13))
        path.addArc(
            center: point(12, 10), radius: 7 * unit,
            startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false
        )
        path.addCurve(to: point(12, 21), control1: point(19, 13), control2: point(16, 17))
        path.closeSubpath()
        path.addEllipse(in: CGRect(
            x: point(12, 10).x - 3 * unit, y: point(12, 10).y - 3 * unit,
            width: 6 * unit, height: 6 * unit
        ))
        return path
    }
}

/// Renders one of the custom vectors as a stroked icon, sized like an SF Symbol.
struct ODVectorIcon: View {
    enum Kind { case dash, chain, locationPin }

    let kind: Kind
    var size: CGFloat = 24
    var lineWidth: CGFloat = 1.7

    var body: some View {
        Group {
            switch kind {
            case .dash: DashMarkShape().stroke(style: strokeStyle)
            case .chain: ChainShape().stroke(style: strokeStyle)
            case .locationPin: LocationPinShape().stroke(style: strokeStyle)
            }
        }
        .frame(width: size, height: size)
    }

    private var strokeStyle: StrokeStyle {
        StrokeStyle(lineWidth: lineWidth * (size / 24), lineCap: .round, lineJoin: .round)
    }
}

/// An icon that is either an SF Symbol or one of the custom vectors, so call sites can pass
/// a single value the way Compose passes an `ImageVector`.
enum ODIcon: Hashable {
    case symbol(String)
    case dash
    case chain
    case locationPin

    static func from(_ name: String) -> ODIcon { .symbol(name) }
}

struct ODIconView: View {
    let icon: ODIcon
    var size: CGFloat = 20

    var body: some View {
        switch icon {
        case .symbol(let name):
            Image(systemName: name)
                .font(.system(size: size * 0.86, weight: .medium))
                .frame(width: size, height: size)
        case .dash:
            ODVectorIcon(kind: .dash, size: size)
        case .chain:
            ODVectorIcon(kind: .chain, size: size)
        case .locationPin:
            ODVectorIcon(kind: .locationPin, size: size)
        }
    }
}
