import SwiftUI

// MARK: - Shape constants

enum ODShape {
    static let card: CGFloat = 20
    static let button: CGFloat = 16
    static let input: CGFloat = 16
    static let group: CGFloat = 24
}

// MARK: - Card

struct OpenDashCard<Content: View>: View {
    @Environment(\.odTheme) private var theme

    var glow: Bool = false
    var padding: CGFloat = 18
    var onTap: (() -> Void)?
    @ViewBuilder var content: () -> Content

    var body: some View {
        let card = VStack(alignment: .leading, spacing: 0) { content() }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(theme.surfaceContainer))
            .clipShape(RoundedRectangle(cornerRadius: ODShape.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: ODShape.card, style: .continuous)
                    .stroke(
                        Color(glow ? theme.primary.opacity(0.4) : theme.outlineVariant),
                        lineWidth: 1
                    )
            )
            .shadow(color: .black.opacity(glow ? 0.18 : 0), radius: glow ? 6 : 0, y: glow ? 2 : 0)

        if let onTap {
            Button(action: onTap) { card }.buttonStyle(.plain)
        } else {
            card
        }
    }
}

struct OpenDashSurfaceCard<Content: View>: View {
    @Environment(\.odTheme) private var theme

    var padding: CGFloat = 18
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(theme.surfaceContainerLow))
            .clipShape(RoundedRectangle(cornerRadius: ODShape.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: ODShape.card, style: .continuous)
                    .stroke(Color(theme.outlineVariant), lineWidth: 1)
            )
    }
}

/// The rounded grouped container used by the Settings pages.
struct SettingsGroup<Content: View>: View {
    @Environment(\.odTheme) private var theme

    var padding: CGFloat = 0
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(theme.surfaceContainerHigh))
            .clipShape(RoundedRectangle(cornerRadius: ODShape.group, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: ODShape.group, style: .continuous)
                    .stroke(Color(theme.outlineVariant), lineWidth: 1)
            )
    }
}

// MARK: - Buttons

enum BtnVariant { case primary, secondary, ghost, danger }
enum BtnSize {
    case lg, md, sm

    var height: CGFloat {
        switch self {
        case .lg: return 58
        case .md: return 50
        case .sm: return 40
        }
    }

    var fontSize: CGFloat {
        switch self {
        case .lg: return 16
        case .md: return 15
        case .sm: return 13.5
        }
    }

    var iconSize: CGFloat { self == .sm ? 17 : 20 }
}

struct OpenDashBtn: View {
    @Environment(\.odTheme) private var theme

    let label: String
    let action: () -> Void
    var icon: ODIcon?
    var variant: BtnVariant = .primary
    var size: BtnSize = .md
    var enabled: Bool = true
    var fillWidth: Bool = false

    init(
        _ label: String,
        icon: ODIcon? = nil,
        variant: BtnVariant = .primary,
        size: BtnSize = .md,
        enabled: Bool = true,
        fillWidth: Bool = false,
        action: @escaping () -> Void
    ) {
        self.label = label
        self.icon = icon
        self.variant = variant
        self.size = size
        self.enabled = enabled
        self.fillWidth = fillWidth
        self.action = action
    }

    private var enabledContentColor: ODColor {
        switch variant {
        case .primary: return theme.onPrimary
        case .secondary: return theme.onSurface
        case .ghost: return theme.onSurfaceVariant
        case .danger: return theme.error
        }
    }

    private var contentColor: ODColor {
        enabled ? enabledContentColor : theme.onSurfaceVariant.opacity(0.55)
    }

    private var background: ODColor {
        switch variant {
        case .primary: return enabled ? theme.primary : theme.surfaceContainerHigh
        case .secondary, .ghost, .danger: return theme.background.opacity(0)
        }
    }

    private var border: ODColor? {
        switch variant {
        case .primary, .ghost: return nil
        case .secondary: return theme.outline
        case .danger: return theme.error.opacity(0.45)
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                if let icon {
                    ODIconView(icon: icon, size: size.iconSize)
                }
                Text(label)
                    .font(ODFont.sans(size.fontSize, .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(Color(contentColor))
            .frame(maxWidth: fillWidth ? .infinity : nil)
            .frame(minHeight: size.height)
            .padding(.horizontal, size == .sm ? 14 : 20)
            .background(Color(background))
            .clipShape(RoundedRectangle(cornerRadius: ODShape.button, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: ODShape.button, style: .continuous)
                    .stroke(Color(border ?? theme.background.opacity(0)), lineWidth: border == nil ? 0 : 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

/// Circular icon button.
struct OpenDashIconBtn: View {
    @Environment(\.odTheme) private var theme

    let icon: ODIcon
    let action: () -> Void
    var size: CGFloat = 44
    var active: Bool = false
    var tint: ODColor?
    var accessibilityLabel: String?

    var body: some View {
        Button(action: action) {
            ODIconView(icon: icon, size: 20)
                .foregroundStyle(Color(tint ?? (active ? theme.primary : theme.onSurfaceVariant)))
                .frame(width: size, height: size)
                .background(Color(active ? theme.primaryContainer : theme.surfaceContainerHigh))
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel ?? "")
    }
}

// MARK: - Chip

enum ChipTone { case gold, warn, alert, off, neutral }

struct OpenDashChip: View {
    @Environment(\.odTheme) private var theme

    let label: String
    var tone: ChipTone = .neutral
    var dot: Bool = false
    var icon: ODIcon?

    private var colors: (container: ODColor, label: ODColor, outline: ODColor) {
        switch tone {
        case .gold:
            return (theme.primaryContainer, theme.primary, theme.primary.opacity(0.38))
        case .warn:
            return (OpenDashPalette.warn.opacity(0.13), OpenDashPalette.warn, OpenDashPalette.warn.opacity(0.3))
        case .alert:
            return (theme.errorContainer, theme.error, theme.error.opacity(0.32))
        case .off:
            return (theme.surfaceContainerLow, theme.outline, theme.outlineVariant)
        case .neutral:
            return (theme.surfaceContainerHigh, theme.onSurfaceVariant, theme.outlineVariant)
        }
    }

    var body: some View {
        let palette = colors
        HStack(spacing: 7) {
            if dot {
                Circle().fill(Color(palette.label)).frame(width: 7, height: 7)
            }
            if let icon {
                ODIconView(icon: icon, size: 14).foregroundStyle(Color(palette.label))
            }
            Text(label)
                .font(ODFont.sans(12.5, .semibold))
                .foregroundStyle(Color(palette.label))
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .frame(height: 32)
        .background(Color(palette.container))
        .clipShape(Capsule())
        .overlay(Capsule().stroke(Color(palette.outline), lineWidth: 1))
    }
}

// MARK: - Toggle

struct OpenDashToggle: View {
    @Environment(\.odTheme) private var theme
    @Binding var isOn: Bool

    var body: some View {
        Toggle("", isOn: $isOn)
            .labelsHidden()
            .tint(Color(theme.primary))
    }
}

// MARK: - Segmented control

struct OpenDashSegmented: View {
    @Environment(\.odTheme) private var theme

    let options: [String]
    @Binding var selection: String

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.element) { index, option in
                let active = option == selection
                Button {
                    selection = option
                } label: {
                    Text(option)
                        .font(ODFont.sans(13, .semibold))
                        .foregroundStyle(Color(active ? theme.primary : theme.onSurfaceVariant))
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(Color(active ? theme.primaryContainer : theme.surfaceContainerLow))
                }
                .buttonStyle(.plain)
                if index < options.count - 1 {
                    Rectangle().fill(Color(theme.outlineVariant)).frame(width: 1)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: ODShape.button, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: ODShape.button, style: .continuous)
                .stroke(Color(theme.outlineVariant), lineWidth: 1)
        )
    }
}

// MARK: - Divider

struct OpenDashDivider: View {
    @Environment(\.odTheme) private var theme
    var horizontalPadding: CGFloat = 0

    var body: some View {
        Rectangle()
            .fill(Color(theme.outlineVariant))
            .frame(height: 1)
            .padding(.horizontal, horizontalPadding)
    }
}

// MARK: - Eyebrow label

struct Eyebrow: View {
    @Environment(\.odTheme) private var theme
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(ODFont.mono(11))
            .tracking(0.16)
            .foregroundStyle(Color(theme.onSurfaceVariant))
    }
}

// MARK: - List row

enum IconTone { case neutral, gold, warn, alert }

struct OpenDashRow: View {
    @Environment(\.odTheme) private var theme

    let title: String
    var icon: ODIcon?
    var iconTone: IconTone = .neutral
    var sub: String?
    var right: String?
    var rightSub: String?
    var accentRight: Bool = false
    var trailingIcon: Bool = false
    var onTap: (() -> Void)?

    private var toneColors: (bg: ODColor, fg: ODColor) {
        switch iconTone {
        case .gold: return (theme.primaryContainer, theme.primary)
        case .alert: return (OpenDashPalette.alert.opacity(0.13), OpenDashPalette.alert)
        case .warn: return (OpenDashPalette.warn.opacity(0.13), OpenDashPalette.warn)
        case .neutral: return (theme.surfaceContainerHigh, theme.onSurfaceVariant)
        }
    }

    var body: some View {
        let row = HStack(spacing: 0) {
            if let icon {
                ODIconView(icon: icon, size: 20)
                    .foregroundStyle(Color(toneColors.fg))
                    .frame(width: 42, height: 42)
                    .background(Color(toneColors.bg))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color(theme.outlineVariant), lineWidth: 1)
                    )
                Spacer().frame(width: 14)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(ODFont.sans(15.5, .semibold))
                    .tracking(-0.15)
                    .foregroundStyle(Color(theme.onSurface))
                    .lineLimit(1)
                if let sub {
                    Text(sub)
                        .font(ODFont.sans(13))
                        .foregroundStyle(Color(theme.onSurfaceVariant))
                }
            }
            Spacer(minLength: 8)
            if right != nil || rightSub != nil {
                VStack(alignment: .trailing, spacing: 2) {
                    if let right {
                        Text(right)
                            .font(ODFont.mono(14.5, .medium))
                            .foregroundStyle(Color(accentRight ? theme.primary : theme.onSurface))
                    }
                    if let rightSub {
                        Text(rightSub)
                            .font(ODFont.sans(11.5))
                            .foregroundStyle(Color(theme.onSurfaceVariant))
                    }
                }
            }
            if trailingIcon || (onTap != nil && right == nil) {
                Spacer().frame(width: 8)
                ODIconView(icon: .symbol(OpenDashIcons.chevronRight), size: 18)
                    .foregroundStyle(Color(theme.onSurfaceVariant))
            }
        }
        .padding(.vertical, 13)
        .padding(.horizontal, 4)
        .contentShape(Rectangle())

        if let onTap {
            Button(action: onTap) { row }.buttonStyle(.plain)
        } else {
            row
        }
    }
}

// MARK: - Screen header

struct ScreenHeader<Trailing: View>: View {
    @Environment(\.odTheme) private var theme

    var title: String?
    var eyebrow: String?
    var wordmark: Bool = false
    var onBack: (() -> Void)?
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 0) {
            if let onBack {
                OpenDashIconBtn(
                    icon: .symbol(OpenDashIcons.chevronLeft),
                    action: onBack,
                    accessibilityLabel: "Back"
                )
                Spacer().frame(width: 12)
            }
            if wordmark {
                HStack(spacing: 8) {
                    Text("OpenDash")
                        .font(ODFont.mono(21, .bold))
                        .tracking(0.14)
                        .foregroundStyle(Color(theme.onSurface))
                    Circle().fill(Color(theme.primary)).frame(width: 6, height: 6)
                }
                Spacer(minLength: 0)
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    if let eyebrow { Eyebrow(eyebrow) }
                    if let title {
                        Text(title)
                            .font(ODFont.sans(30, .bold))
                            .foregroundStyle(Color(theme.onSurface))
                    }
                }
                Spacer(minLength: 0)
            }
            trailing()
        }
        .frame(minHeight: 56)
        .padding(.top, 4)
        .padding(.bottom, 20)
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(title: String? = nil, eyebrow: String? = nil, wordmark: Bool = false, onBack: (() -> Void)? = nil) {
        self.init(title: title, eyebrow: eyebrow, wordmark: wordmark, onBack: onBack) { EmptyView() }
    }
}

// MARK: - Settings row

struct SettingsIconBubble: View {
    @Environment(\.odTheme) private var theme
    let icon: ODIcon
    var size: CGFloat = 46

    var body: some View {
        ODIconView(icon: icon, size: size * 0.46)
            .foregroundStyle(Color(theme.primary))
            .frame(width: size, height: size)
            .background(Color(theme.primaryContainer))
            .clipShape(Circle())
    }
}

struct SettingRow<Control: View>: View {
    @Environment(\.odTheme) private var theme

    let icon: ODIcon
    let title: String
    var sub: String?
    var last: Bool = false
    var onTap: (() -> Void)?
    @ViewBuilder var control: () -> Control

    var body: some View {
        VStack(spacing: 0) {
            let row = HStack(spacing: 0) {
                SettingsIconBubble(icon: icon, size: 42)
                Spacer().frame(width: 14)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(ODFont.sans(14.5, .semibold))
                        .foregroundStyle(Color(theme.onSurface))
                        .multilineTextAlignment(.leading)
                    if let sub {
                        Text(sub)
                            .font(ODFont.sans(12))
                            .foregroundStyle(Color(theme.onSurfaceVariant))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 10)
                control()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 13)
            .contentShape(Rectangle())

            if let onTap {
                Button(action: onTap) { row }.buttonStyle(.plain)
            } else {
                row
            }

            if !last {
                OpenDashDivider(horizontalPadding: 12)
            }
        }
    }
}

struct DisclosureSettingRow: View {
    @Environment(\.odTheme) private var theme

    let icon: ODIcon
    let title: String
    var sub: String?
    var last: Bool = false
    let onTap: () -> Void

    var body: some View {
        SettingRow(icon: icon, title: title, sub: sub, last: last, onTap: onTap) {
            ODIconView(icon: .symbol(OpenDashIcons.chevronRight), size: 18)
                .foregroundStyle(Color(theme.onSurfaceVariant))
        }
    }
}
