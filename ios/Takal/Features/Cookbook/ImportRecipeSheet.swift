import SwiftUI

public struct ImportRecipeSheet: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss

    @State private var rawInput: String
    @State private var draft: ParsedRecipeDraft?
    @State private var selectedCollection: String = "TikTok Recipes"
    @State private var addToTodayPlan: Bool = false
    @State private var targetSlot: MealSlot = .dinner

    private let collections = ["TikTok Recipes", "High-Protein", "Budget Meals", "Filipino Classics"]

    public init(initialInput: String = "") {
        _rawInput = State(initialValue: initialInput)
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section("Paste URL, TikTok / IG Caption, or Transcript") {
                    TextEditor(text: $rawInput)
                        .frame(minHeight: 110)
                        .accessibilityIdentifier("importRecipe.inputEditor")

                    Button("Parse & Calculate Nutrition", systemImage: "wand.and.stars") {
                        draft = RecipeImportParser.parse(input: rawInput)
                    }
                    .disabled(rawInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .foregroundStyle(TakalColors.accentPrimary)
                    .accessibilityIdentifier("importRecipe.parseButton")
                }

                if let currentDraft = draft {
                    Section("Extracted Details (Review & Edit)") {
                        HStack {
                            TextField("Recipe Title", text: Binding(
                                get: { currentDraft.title },
                                set: { draft?.title = $0 }
                            ))
                            confidenceBadge(currentDraft.titleConfidence)
                        }

                        HStack {
                            Stepper("Servings: \(currentDraft.servings)", value: Binding(
                                get: { currentDraft.servings },
                                set: { draft?.servings = $0 }
                            ), in: 1...12)
                            .monospacedDigit()
                            confidenceBadge(currentDraft.servingsConfidence)
                        }

                        Picker("Collection", selection: $selectedCollection) {
                            ForEach(collections, id: \.self) { name in
                                Text(name).tag(name)
                            }
                        }
                    }

                    Section("Matched Ingredients") {
                        ForEach(currentDraft.ingredients.indices, id: \.self) { idx in
                            let item = currentDraft.ingredients[idx]
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name)
                                        .font(.subheadline.weight(.medium))
                                    Text("\(Int(item.grams)) g")
                                        .font(.caption)
                                        .monospacedDigit()
                                        .foregroundStyle(TakalColors.inkSecondary)
                                }
                                Spacer()
                                confidenceBadge(item.confidence)
                            }
                        }
                    }

                    Section("Deterministic Nutrition (Per Serving)") {
                        let summary = currentDraft.perServingNutrition
                        HStack {
                            Text("Calories")
                            Spacer()
                            Text("\(Int(summary.calories.rounded())) kcal")
                                .fontWeight(.semibold)
                                .monospacedDigit()
                        }
                        HStack {
                            Text("Protein / Carbs / Fat")
                            Spacer()
                            Text("\(Int(summary.proteinG.rounded()))g · \(Int(summary.carbsG.rounded()))g · \(Int(summary.fatG.rounded()))g")
                                .monospacedDigit()
                                .foregroundStyle(TakalColors.inkSecondary)
                        }
                    }

                    Section("Weekly Plan") {
                        Toggle("Also add to Today's Meal Plan", isOn: $addToTodayPlan)
                            .tint(TakalColors.accentPrimary)
                        if addToTodayPlan {
                            Picker("Meal Slot", selection: $targetSlot) {
                                ForEach(MealSlot.allCases) { slot in
                                    Text(slot.displayName).tag(slot)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Import Recipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save to Cookbook") {
                        if let finalDraft = draft {
                            container.saveImportedDraft(
                                finalDraft,
                                collection: selectedCollection,
                                addToTodaySlot: addToTodayPlan ? targetSlot : nil
                            )
                            dismiss()
                        }
                    }
                    .disabled(draft == nil)
                    .accessibilityIdentifier("importRecipe.saveButton")
                }
            }
            .onAppear {
                if !rawInput.isEmpty && draft == nil {
                    draft = RecipeImportParser.parse(input: rawInput)
                }
            }
        }
    }

    private func confidenceBadge(_ score: Double) -> some View {
        let percent = Int((score * 100).rounded())
        let tone: TagPill.Tone = score >= 0.8 ? .primary : .warm
        return TagPill("\(percent)%", tone: tone)
    }
}
