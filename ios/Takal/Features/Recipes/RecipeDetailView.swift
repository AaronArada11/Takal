import SwiftData
import SwiftUI

public struct RecipeDetailView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.modelContext) private var modelContext

    @Bindable public var recipe: RecipeRecord

    @State private var desiredServings: Double
    @State private var showCookingMode = false
    @State private var showAddToPlanConfirmation = false

    public init(recipe: RecipeRecord) {
        self.recipe = recipe
        _desiredServings = State(initialValue: Double(max(recipe.defaultServings, 1)))
    }

    private var scaleFactor: Double {
        desiredServings / Double(max(recipe.defaultServings, 1))
    }

    private var totalNutrition: NutritionSummary {
        NutritionCalculator.scaleRecipeNutrition(perServing: recipe.perServing, servings: desiredServings)
    }

    public var body: some View {
        ZStack {
            TakalColors.canvas.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: TakalSpacing.standard) {
                    RecipeImageView(recipeID: recipe.id, title: recipe.title, cornerRadius: 18)
                        .frame(maxWidth: .infinity)
                        .frame(height: 220)
                    headerCard
                    servingsScalerCard
                    nutritionCard
                    ingredientsCard
                    stepsPreviewCard
                    startCookingButton
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, TakalSpacing.standard)
                .padding(.top, TakalSpacing.small)
                .padding(.bottom, TakalSpacing.xLarge)
            }
        }
        .navigationTitle(recipe.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(recipe.isFavorite ? "Unfavorite" : "Favorite", systemImage: recipe.isFavorite ? "heart.fill" : "heart") {
                    recipe.isFavorite.toggle()
                    try? modelContext.save()
                }
                .tint(TakalColors.accentPrimary)
            }
        }
        .fullScreenCover(isPresented: $showCookingMode) {
            CookingModeView(recipe: recipe, servings: desiredServings)
        }
        .confirmationDialog("Add to Today's Plan", isPresented: $showAddToPlanConfirmation) {
            ForEach(MealSlot.allCases) { slot in
                Button("Add as \(slot.displayName)") {
                    container.addRecipeToPlan(recipe, dayIndex: AppContainer.currentWeekdayIndex(), slot: slot)
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(recipe.title)
                .font(.title2.weight(.bold))
                .foregroundStyle(TakalColors.inkPrimary)

            Text(recipe.subtitle)
                .font(.subheadline)
                .foregroundStyle(TakalColors.inkSecondary)

            HStack(spacing: 12) {
                Label("\(recipe.prepMinutes + recipe.cookMinutes) min", systemImage: "clock")
                Label(TakalFormatters.php(recipe.estimatedCostPerServingPHP) + "/serving", systemImage: "pesosign.circle")
                    .foregroundStyle(TakalColors.accentWarmText)
            }
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(TakalColors.inkSecondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    TagPill(recipe.sourceType.displayName, systemImage: "checkmark.seal", tone: .primary)
                    ForEach(recipe.tags, id: \.self) { tag in
                        TagPill(tag, tone: .neutral)
                    }
                    ForEach(recipe.allergens, id: \.self) { allergen in
                        TagPill("Contains \(allergen)", systemImage: "exclamationmark.triangle.fill", tone: .caution)
                    }
                }
            }

            Text("Source: \(recipe.sourceAttribution)")
                .font(.caption2)
                .foregroundStyle(TakalColors.inkSecondary)
        }
        .takalCard()
    }

    private var servingsScalerCard: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Servings")
                    .font(.headline)
                    .foregroundStyle(TakalColors.inkPrimary)
                Text("Ingredients scale automatically")
                    .font(.caption)
                    .foregroundStyle(TakalColors.inkSecondary)
            }
            Spacer()
            Stepper(
                "\(desiredServings.formatted(.number.precision(.fractionLength(0...1))))",
                value: $desiredServings,
                in: 1...12,
                step: 1
            )
            .monospacedDigit()
            .fixedSize()
        }
        .takalCard()
    }

    private var nutritionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Nutrition")
                .font(.headline)
                .foregroundStyle(TakalColors.inkPrimary)

            HStack {
                nutritionColumn(
                    title: "Per Serving",
                    summary: recipe.perServing
                )
                Divider()
                nutritionColumn(
                    title: "Total (\(Int(desiredServings))x)",
                    summary: totalNutrition
                )
            }
        }
        .takalCard()
    }

    private func nutritionColumn(title: String, summary: NutritionSummary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(TakalColors.accentPrimary)
            Text("\(Int(summary.calories.rounded())) kcal")
                .font(.headline)
                .monospacedDigit()
                .foregroundStyle(TakalColors.inkPrimary)
            Text("P \(Int(summary.proteinG.rounded()))g · C \(Int(summary.carbsG.rounded()))g · F \(Int(summary.fatG.rounded()))g")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(TakalColors.inkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var ingredientsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Ingredients")
                .font(.headline)
                .foregroundStyle(TakalColors.inkPrimary)

            ForEach(recipe.ingredients) { item in
                HStack {
                    Text(item.name)
                        .font(.subheadline)
                        .foregroundStyle(TakalColors.inkPrimary)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(TakalFormatters.quantity(item.amount * scaleFactor, unit: item.unit))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(TakalColors.inkPrimary)
                        if let local = item.localMeasure {
                            Text(local)
                                .font(.caption2)
                                .foregroundStyle(TakalColors.inkSecondary)
                        }
                    }
                }
                if item.id != recipe.ingredients.last?.id {
                    Divider()
                }
            }
        }
        .takalCard()
    }

    private var stepsPreviewCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Steps")
                .font(.headline)
                .foregroundStyle(TakalColors.inkPrimary)

            ForEach(recipe.steps) { step in
                HStack(alignment: .top, spacing: 10) {
                    Text("\(step.stepNumber)")
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(TakalColors.accentOnPrimary)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(TakalColors.accentPrimary))

                    VStack(alignment: .leading, spacing: 4) {
                        Text(step.instruction)
                            .font(.subheadline)
                            .foregroundStyle(TakalColors.inkPrimary)
                        if let seconds = step.timerSeconds {
                            TagPill("\(seconds / 60) min timer", systemImage: "timer", tone: .neutral)
                        }
                    }
                }
            }
        }
        .takalCard()
    }

    private var startCookingButton: some View {
        VStack(spacing: 10) {
            Button("Start Cooking", systemImage: "flame.fill") {
                showCookingMode = true
            }
            .buttonStyle(TakalPrimaryButtonStyle())
            .accessibilityIdentifier("recipe.startCookingButton")

            Button("Add to Weekly Plan", systemImage: "calendar.badge.plus") {
                showAddToPlanConfirmation = true
            }
            .buttonStyle(TakalSecondaryButtonStyle())
            .frame(maxWidth: .infinity)
        }
    }
}
