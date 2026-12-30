import SwiftUI

public struct MacroProgressBar: View {
    public let label: String
    public let symbolName: String
    public let current: Double
    public let target: Double
    public let unit: String
    public let tint: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        label: String,
        symbolName: String,
        current: Double,
        target: Double,
        unit: String = "g",
        tint: Color
    ) {
        self.label = label
        self.symbolName = symbolName
        self.current = current
        self.target = target
        self.unit = unit
        self.tint = tint
    }

    private var ratio: Double {
        guard target > 0 else { return 0 }
        return min(max(current / target, 0), 1.0)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(label, systemImage: symbolName)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(TakalColors.inkPrimary)

                Spacer()

                Text("\(Int(current.rounded())) / \(Int(target.rounded())) \(unit)")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(TakalColors.inkSecondary)
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(TakalColors.surfaceSecondary)
                        .frame(height: 8)

                    Capsule()
                        .fill(tint)
                        .frame(width: proxy.size.width * ratio, height: 8)
                        .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: ratio)
                }
            }
            .frame(height: 8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(Int(current.rounded())) of \(Int(target.rounded())) \(unit)")
    }
}
