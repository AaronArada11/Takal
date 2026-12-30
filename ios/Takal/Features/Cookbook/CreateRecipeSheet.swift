import SwiftData
import SwiftUI

public struct CreateRecipeSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var title: String = ""
    @State private var subtitle: String = ""
    @State private var servings: Int = 2
    @State private var caloriesText: String = "420"
    @State private var proteinText: String = "30"
    @State private var carbsText: String = "42"
    @State private var fatText: String = "14"
    @State private var costText: String = "85"

    public init() {}

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section("Recipe Info") {
                    TextField("e.g. Nanay's Pork Nilaga", text: $title)
                    TextField("Short description", text: $subtitle)
                    Stepper("Default Servings: \(servings)", value: $servings, in: 1...12)
                        .monospacedDigit()
                }

                Section("Per-Serving Nutrition & Cost") {
                    numericRow("Calories (kcal)", text: $caloriesText)
                    numericRow("Protein (g)", text: $proteinText)
                    numericRow("Carbs (g)", text: $carbsText)
                    numericRow("Fat (g)", text: $fatText)
                    numericRow("Est. Cost (₱)", text: $costText)
                }
            }
            .navigationTitle("New Recipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let dto = CatalogRecipeDTO(
                            id: "usr-\(UUID().uuidString.prefix(8))",
                            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                            subtitle: subtitle.isEmpty ? "Personal cookbook recipe" : subtitle,
                            mealSlots: [.lunch, .dinner],
                            defaultServings: servings,
                            prepMinutes: 10,
                            cookMinutes: 25,
                            perServing: NutritionSummary(
                                calories: Double(caloriesText) ?? 420,
                                proteinG: Double(proteinText) ?? 30,
                                carbsG: Double(carbsText) ?? 42,
                                fatG: Double(fatText) ?? 14
                            ),
                            estimatedCostPerServingPHP: Double(costText) ?? 85,
                            allergens: [],
                            tags: ["Homemade"],
                            collections: ["My Recipes"],
                            ingredients: [
                                RecipeIngredientItem(
                                    name: "Main Ingredients",
                                    amount: 300,
                                    unit: "g",
                                    localMeasure: "2 tasa",
                                    gramsEquivalent: 300,
                                    category: .pantryEssentials,
                                    estimatedPricePHP: (Double(costText) ?? 85) * Double(servings)
                                )
                            ],
                            steps: [
                                RecipeStepItem(stepNumber: 1, instruction: "Prepare and cook ingredients according to your family recipe.")
                            ],
                            sourceType: .userCreated,
                            sourceAttribution: "Created by you",
                            supportsBatchLeftovers: true
                        )
                        modelContext.insert(RecipeRecord(from: dto))
                        try? modelContext.save()
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
        }
    }

    private func numericRow(_ label: String, text: Binding<String>) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField("0", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
        }
    }
}
