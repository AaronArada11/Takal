import SwiftUI

public struct TagPill: View {
    public enum Tone {
        case primary
        case secondary
        case warm
        case neutral
        case caution
    }

    public let text: String
    public let systemImage: String?
    public let tone: Tone

    public init(_ text: String, systemImage: String? = nil, tone: Tone = .neutral) {
        self.text = text
        self.systemImage = systemImage
        self.tone = tone
    }

    private var backgroundColor: Color {
        switch tone {
        case .primary: TakalColors.accentPrimary.opacity(0.14)
        case .secondary: TakalColors.accentSecondary.opacity(0.24)
        case .warm: TakalColors.accentWarm.opacity(0.22)
        case .neutral: TakalColors.surfaceSecondary
        case .caution: TakalColors.statusCaution.opacity(0.16)
        }
    }

    private var foregroundColor: Color {
        switch tone {
        case .primary: TakalColors.accentPrimary
        case .secondary: TakalColors.inkPrimary
        case .warm: TakalColors.accentWarmText
        case .neutral: TakalColors.inkSecondary
        case .caution: TakalColors.statusCaution
        }
    }

    public var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption2.weight(.semibold))
            }
            Text(text)
                .font(.caption.weight(.medium))
                .lineLimit(1)
        }
        .foregroundStyle(foregroundColor)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: TakalSpacing.pillRadius, style: .continuous)
                .fill(backgroundColor)
        )
    }
}
