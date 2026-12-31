import SwiftUI

public struct ImportRecipeSheet: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss

    @State private var rawInput: String
    @State private var draft: ParsedRecipeDraft?
    @State private var isParsing: Bool = false
    @State private var selectedCollection: String = "TikTok Recipes"
    @State private var addToTodayPlan: Bool = false
    @State private var targetSlot: MealSlot = .dinner
    @FocusState private var isInputFocused: Bool

    private let collections = ["TikTok Recipes", "High-Protein", "Budget Meals", "Filipino Classics"]

    public init(initialInput: String = "") {
        _rawInput = State(initialValue: initialInput)
    }

    private var canSave: Bool {
        guard let draft, !isParsing else { return false }
        let hasTitle = !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return hasTitle && !draft.ingredients.isEmpty
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section("Paste URL, TikTok / IG Caption, or Transcript") {
                    TextEditor(text: $rawInput)
                        .frame(minHeight: 110)
                        .focused($isInputFocused)
                        .accessibilityIdentifier("importRecipe.inputEditor")

                    Button {
                        triggerParse()
                    } label: {
                        HStack(spacing: 8) {
                            if isParsing {
                                ProgressView()
                                    .controlSize(.small)
                                Text("Fetching & Parsing…")
                            } else {
                                Label("Parse & Calculate Nutrition", systemImage: "wand.and.stars")
                            }
                        }
                    }
                    .disabled(isParsing || rawInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .foregroundStyle(TakalColors.accentPrimary)
                    .accessibilityIdentifier("importRecipe.parseButton")
                }

                if let currentDraft = draft {
                    if let warning = currentDraft.warningMessage {
                        Section {
                            Label {
                                Text(warning)
                                    .font(.subheadline)
                                    .foregroundStyle(TakalColors.inkPrimary)
                            } icon: {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(TakalColors.statusWarning)
                            }
                            .accessibilityIdentifier("importRecipe.warningBanner")
                        }
                    }

                    Section("Extracted Details (Review & Edit)") {
                        HStack {
                            TextField("Recipe Title", text: Binding(
                                get: { currentDraft.title },
                                set: { draft?.title = $0 }
                            ))
                            confidenceBadge(currentDraft.titleConfidence)
                        }

                        Text(currentDraft.sourceAttribution)
                            .font(.caption)
                            .foregroundStyle(TakalColors.inkSecondary)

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
                        if currentDraft.ingredients.isEmpty {
                            Text("No ingredients matched yet. Paste the recipe caption or ingredient list above and tap Parse again.")
                                .font(.subheadline)
                                .foregroundStyle(TakalColors.inkSecondary)
                        } else {
                            ForEach(currentDraft.ingredients) { item in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.name)
                                            .font(.subheadline.weight(.medium))
                                        Text("\(item.measureLabel) · \(Int(item.grams.rounded())) g")
                                            .font(.caption)
                                            .monospacedDigit()
                                            .foregroundStyle(TakalColors.inkSecondary)
                                    }
                                    Spacer()
                                    confidenceBadge(item.confidence)
                                }
                            }
                            .onDelete { offsets in
                                draft?.ingredients.remove(atOffsets: offsets)
                            }
                        }
                    }

                    if !currentDraft.ingredients.isEmpty {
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
                    .disabled(!canSave)
                    .accessibilityIdentifier("importRecipe.saveButton")
                }
            }
            .task {
                if !rawInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && draft == nil {
                    await parseCurrentInput()
                }
            }
        }
    }

    private func triggerParse() {
        isInputFocused = false
        Task {
            await parseCurrentInput()
        }
    }

    private func parseCurrentInput() async {
        let inputSnapshot = rawInput
        guard !inputSnapshot.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        isParsing = true
        let parsed = await RecipeImportParser.parseAsync(
            input: inputSnapshot,
            llmClient: container.geminiClient
        )
        draft = parsed
        isParsing = false
    }

    private func confidenceBadge(_ score: Double) -> some View {
        let percent = Int((score * 100).rounded())
        let tone: TagPill.Tone = score >= 0.8 ? .primary : .warm
        return TagPill("\(percent)%", tone: tone)
    }
}
