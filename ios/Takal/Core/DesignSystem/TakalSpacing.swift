import SwiftUI

public enum TakalSpacing {
    public static let xSmall: CGFloat = 4
    public static let small: CGFloat = 8
    public static let medium: CGFloat = 12
    public static let standard: CGFloat = 16
    public static let large: CGFloat = 20
    public static let xLarge: CGFloat = 28

    public static let cardRadius: CGFloat = 16
    public static let pillRadius: CGFloat = 10
    public static let controlMinTapTarget: CGFloat = 44
}

public struct TakalCardModifier: ViewModifier {
    var padding: CGFloat

    public func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: TakalSpacing.cardRadius, style: .continuous)
                    .fill(TakalColors.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: TakalSpacing.cardRadius, style: .continuous)
                    .strokeBorder(TakalColors.borderSubtle, lineWidth: 1)
            )
    }
}

public extension View {
    func takalCard(padding: CGFloat = TakalSpacing.standard) -> some View {
        modifier(TakalCardModifier(padding: padding))
    }
}

public struct TakalPrimaryButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(TakalColors.accentOnPrimary)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 48)
            .padding(.horizontal, TakalSpacing.standard)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(TakalColors.accentPrimary.opacity(configuration.isPressed ? 0.85 : 1.0))
            )
            .contentShape(Rectangle())
    }
}

public struct TakalSecondaryButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(TakalColors.accentPrimary)
            .frame(minHeight: 44)
            .padding(.horizontal, TakalSpacing.standard)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(TakalColors.surfaceSecondary.opacity(configuration.isPressed ? 0.75 : 1.0))
            )
            .contentShape(Rectangle())
    }
}
