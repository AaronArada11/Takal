import SwiftUI

public struct PlannedMealRowView: View {
    public let meal: PlannedMealRecord
    public let recipe: RecipeRecord
    public let onOpenRecipe: () -> Void
    public let onLogMeal: () -> Void
    public let onAdjustServing: (Double) -> Void

    public init(
        meal: PlannedMealRecord,
        recipe: RecipeRecord,
        onOpenRecipe: @escaping () -> Void,
        onLogMeal: @escaping () -> Void,
        onAdjustServing: @escaping (Double) -> Void
    ) {
        self.meal = meal
        self.recipe = recipe
        self.onOpenRecipe = onOpenRecipe
        self.onLogMeal = onLogMeal
        self.onAdjustServing = onAdjustServing
    }

    private var scaledNutrition: NutritionSummary {
        NutritionCalculator.scaleRecipeNutrition(perServing: recipe.perServing, servings: meal.servings)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: onOpenRecipe) {
                HStack(alignment: .center, spacing: 14) {
                    RecipeImageView(recipeID: recipe.id, title: recipe.title, cornerRadius: 12)
                        .frame(width: 68, height: 68)

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Label(meal.slot.displayName, systemImage: meal.slot.symbolName)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(TakalColors.accentPrimary)

                            if meal.isLeftover {
                                TagPill("Leftover", systemImage: "arrow.triangle.2.circlepath", tone: .secondary)
                            }
                        }

                        Text(recipe.title)
                            .font(.headline)
                            .foregroundStyle(TakalColors.inkPrimary)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)

                        HStack(spacing: 6) {
                            Text("\(Int(scaledNutrition.calories.rounded())) kcal")
                            Text("·")
                            Text("\(Int(scaledNutrition.proteinG.rounded())) g P")
                            Text("·")
                            Text(TakalFormatters.php(recipe.estimatedCostPerServingPHP * meal.servings))
                                .foregroundStyle(TakalColors.accentWarmText)
                        }
                        .font(.caption.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(TakalColors.inkSecondary)
                    }

                    Spacer(minLength: 4)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(TakalColors.inkSecondary.opacity(0.6))
                }
            }
            .buttonStyle(.plain)

            Divider()

            HStack(spacing: 12) {
                HStack(spacing: 6) {
                    Text("Portion")
                        .font(.caption)
                        .foregroundStyle(TakalColors.inkSecondary)

                    Button("Decrease portion", systemImage: "minus.circle") {
                        onAdjustServing(-0.5)
                    }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(TakalColors.inkSecondary)
                    .frame(minWidth: 32, minHeight: 32)

                    Text("\(meal.servings.formatted(.number.precision(.fractionLength(0...1))))x")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(TakalColors.inkPrimary)
                        .frame(minWidth: 28)

                    Button("Increase portion", systemImage: "plus.circle") {
                        onAdjustServing(0.5)
                    }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(TakalColors.accentPrimary)
                    .frame(minWidth: 32, minHeight: 32)
                }

                Spacer()

                Button {
                    onLogMeal()
                } label: {
                    Label(meal.isLoggedToday ? "Logged" : "Log Meal", systemImage: meal.isLoggedToday ? "checkmark.circle.fill" : "plus.circle.fill")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 14)
                        .frame(minHeight: 36)
                        .foregroundStyle(meal.isLoggedToday ? TakalColors.accentPrimary : TakalColors.accentOnPrimary)
                        .background(
                            Capsule()
                                .fill(meal.isLoggedToday ? TakalColors.accentPrimary.opacity(0.14) : TakalColors.accentPrimary)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("today.logMeal.\(meal.slot.rawValue)")
            }
        }
        .takalCard(padding: 16)
    }
}
