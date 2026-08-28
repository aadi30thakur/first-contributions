import SwiftUI

struct BarEntry: Identifiable, Hashable {
    let label: String
    let value: Double

    var id: String { label }
}

/// Compact bar chart with the best bar highlighted — port of the Android `OpenDashBarChart`.
struct OpenDashBarChart: View {
    @Environment(\.odTheme) private var theme

    let data: [BarEntry]
    var height: CGFloat = 108

    var body: some View {
        if data.isEmpty {
            EmptyView()
        } else {
            let peak = data.map(\.value).max() ?? 0
            let scale = peak * 1.12
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(data) { entry in
                    let isBest = entry.value == peak
                    let fraction = scale > 0 ? entry.value / scale : 0
                    VStack(spacing: 0) {
                        Text(formatted(entry.value))
                            .font(ODFont.mono(11, .semibold))
                            .foregroundStyle(Color(isBest ? theme.primary : theme.onSurfaceVariant))
                            .padding(.bottom, 7)
                        Group {
                            if isBest {
                                LinearGradient(
                                    colors: [Color(theme.primary), Color(theme.primary.opacity(0.72))],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            } else {
                                Color(theme.surfaceContainerHighest)
                            }
                        }
                        .frame(height: max((height - 26) * fraction, 2))
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        Text(entry.label)
                            .font(ODFont.mono(10.5))
                            .foregroundStyle(Color(theme.onSurfaceVariant))
                            .padding(.top, 7)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: height)
            .padding(.top, 8)
        }
    }

    private func formatted(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value)
    }
}
