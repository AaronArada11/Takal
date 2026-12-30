import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public struct RecipeImageView: View {
    public let recipeID: String
    public let title: String
    public let cornerRadius: CGFloat

    public init(recipeID: String, title: String, cornerRadius: CGFloat = 12) {
        self.recipeID = recipeID
        self.title = title
        self.cornerRadius = cornerRadius
    }

    private var assetName: String {
        "recipe-\(recipeID)"
    }

    public var body: some View {
        Color.clear
            .overlay {
                #if canImport(UIKit)
                if let uiImage = UIImage(named: assetName) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                } else {
                    placeholderView
                }
                #else
                placeholderView
                #endif
            }
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(TakalColors.borderSubtle, lineWidth: 0.5)
            )
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .accessibilityHidden(true)
    }

    private var placeholderView: some View {
        ZStack {
            TakalColors.surfaceSecondary
            Image(systemName: "fork.knife")
                .font(.title3.weight(.medium))
                .foregroundStyle(TakalColors.accentPrimary.opacity(0.65))
        }
    }
}
