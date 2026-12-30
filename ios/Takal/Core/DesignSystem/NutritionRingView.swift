import SwiftUI

public struct NutritionRingView: View {
    public let consumed: Double
    public let target: Double
    public let title: String
    public let subtitle: String
    public var size: CGFloat = 156
    public var lineWidth: CGFloat = 14

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        consumed: Double,
        target: Double,
        title: String,
        subtitle: String,
        size: CGFloat = 156,
        lineWidth: CGFloat = 14
    ) {
        self.consumed = consumed
        self.target = target
        self.title = title
        self.subtitle = subtitle
        self.size = size
        self.lineWidth = lineWidth
    }

    private var progress: Double {
        guard target > 0 else { return 0 }
        return min(max(consumed / target, 0), 1.0)
    }

    private var isOverTarget: Bool {
        target > 0 && consumed > target
    }

    public var body: some View {
        ZStack {
            Circle()
                .stroke(TakalColors.surfaceSecondary, lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    isOverTarget ? TakalColors.accentWarm : TakalColors.accentPrimary,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .snappy(duration: 0.35), value: progress)

            VStack(spacing: 2) {
                Text(title)
                    .font(.title2.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(TakalColors.inkPrimary)
                    .minimumScaleFactor(0.75)
                    .lineLimit(1)

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(TakalColors.inkSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .padding(.horizontal, lineWidth + 6)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(subtitle): \(title)")
        .accessibilityValue("\(Int(consumed.rounded())) of \(Int(target.rounded())) kilocalories")
    }
}
