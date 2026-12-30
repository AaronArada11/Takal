import SwiftUI

public struct SwapMealSheet: View {
    @Environment(\.dismiss) private var dismiss

    public let meal: PlannedMealRecord
    public let recipes: [RecipeRecord]
    public let onSelect: (RecipeRecord) -> Void

    @State private var searchText = ""

    public init(
        meal: PlannedMealRecord,
        recipes: [RecipeRecord],
        onSelect: @escaping (RecipeRecord) -> Void
    ) {
        self.meal = meal
        self.recipes = recipes
        self.onSelect = onSelect
    }

    private var filteredRecipes: [RecipeRecord] {
        recipes.filter { recipe in
            if searchText.isEmpty { return true }
            return recipe.title.localizedCaseInsensitiveContains(searchText)
                || recipe.tags.contains(where: { $0.localizedCaseInsensitiveContains(searchText) })
        }
    }

    public var body: some View {
        NavigationStack {
            List(filteredRecipes, id: \.id) { recipe in
                Button {
                    onSelect(recipe)
                    dismiss()
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(recipe.title)
                                .font(.headline)
                                .foregroundStyle(TakalColors.inkPrimary)
                            Text("\(Int(recipe.caloriesPerServing.rounded())) kcal · \(Int(recipe.proteinPerServingG.rounded())) g protein · \(TakalFormatters.php(recipe.estimatedCostPerServingPHP))")
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(TakalColors.inkSecondary)
                        }
                        Spacer()
                        if recipe.id == meal.recipeID {
                            Image(systemName: "checkmark")
                                .foregroundStyle(TakalColors.accentPrimary)
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Search Filipino or everyday meals")
            .navigationTitle("Swap \(meal.slot.displayName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}
