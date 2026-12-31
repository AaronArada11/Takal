import SwiftData
import SwiftUI

public struct FoodPreferencesView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \RecipeRecord.title) private var recipes: [RecipeRecord]
    @Query private var profiles: [UserProfileRecord]

    @State private var customFoodText: String = ""
    @State private var customFoodLevel: FoodPreferenceLevel = .never
    @State private var searchText: String = ""

    private let commonFoods: [String] = [
        "Pork",
        "Beef",
        "Chicken",
        "Fish",
        "Shrimp",
        "Sardines",
        "Tuna",
        "Eggs",
        "Tofu",
        "Eggplant",
        "Munggo",
        "Peanuts",
        "Dairy"
    ]

    public init() {}

    private var profile: UserProfileRecord {
        profiles.first ?? UserProfileRecord()
    }

    private var allTrackedFoods: [String] {
        var result = commonFoods
        let existingLower = Set(result.map { $0.lowercased() })
        let custom = (profile.dislikedFoods + profile.lessOftenFoods)
            .filter { !existingLower.contains($0.lowercased()) }
        var seen: Set<String> = []
        for item in custom where seen.insert(item.lowercased()).inserted {
            result.append(item)
        }
        return result
    }

    private var filteredFoods: [String] {
        guard !searchText.isEmpty else { return allTrackedFoods }
        return allTrackedFoods.filter { $0.localizedCaseInsensitiveContains(searchText) }
    }

    private var filteredRecipes: [RecipeRecord] {
        guard !searchText.isEmpty else { return recipes }
        return recipes.filter { $0.title.localizedCaseInsensitiveContains(searchText) }
    }

    public var body: some View {
        List {
            Section {
                Text("Choose foods or dishes you never want to eat, or mark them as Less Often so Takal only suggests them rarely.")
                    .font(.caption)
                    .foregroundStyle(TakalColors.inkSecondary)
            }

            Section("Add Any Food or Ingredient") {
                HStack(spacing: 8) {
                    TextField("e.g. Ampalaya, Okra, Liempo", text: $customFoodText)
                        .textInputAutocapitalization(.words)
                        .accessibilityIdentifier("foodPrefs.customInput")

                    Picker("Rule", selection: $customFoodLevel) {
                        Text("Never").tag(FoodPreferenceLevel.never)
                        Text("Less").tag(FoodPreferenceLevel.lessOften)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 130)

                    Button("Add") {
                        let clean = customFoodText.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !clean.isEmpty else { return }
                        container.setFoodPreference(clean, level: customFoodLevel)
                        customFoodText = ""
                    }
                    .disabled(customFoodText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .foregroundStyle(TakalColors.accentPrimary)
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("foodPrefs.addButton")
                }
            }

            Section("Ingredients & Food Groups") {
                ForEach(filteredFoods, id: \.self) { food in
                    preferenceRow(
                        title: food,
                        level: container.foodPreference(for: food),
                        onChange: { container.setFoodPreference(food, level: $0) }
                    )
                }
            }

            Section("Specific Dishes") {
                ForEach(filteredRecipes, id: \.id) { recipe in
                    preferenceRow(
                        title: recipe.title,
                        level: container.recipePreference(for: recipe.id),
                        onChange: { container.setRecipePreference(recipe.id, level: $0) }
                    )
                }
            }

            Section {
                Button("Update This Week's Meal Plan", systemImage: "arrow.triangle.2.circlepath") {
                    container.generateWeeklyPlan()
                    dismiss()
                }
                .foregroundStyle(TakalColors.accentPrimary)
                .fontWeight(.semibold)
                .accessibilityIdentifier("foodPrefs.updatePlanButton")
            }
        }
        .scrollContentBackground(.hidden)
        .background(TakalColors.canvas.ignoresSafeArea())
        .searchable(text: $searchText, prompt: "Search foods or dishes")
        .navigationTitle("Food Preferences")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func preferenceRow(
        title: String,
        level: FoodPreferenceLevel,
        onChange: @escaping (FoodPreferenceLevel) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(level == .never ? TakalColors.inkSecondary : TakalColors.inkPrimary)
                    .strikethrough(level == .never)
                Spacer()
                if level != .normal {
                    TagPill(
                        level == .never ? "Excluded" : "Less Often",
                        tone: level == .never ? .warm : .secondary
                    )
                }
            }

            Picker(title, selection: Binding(
                get: { level },
                set: { onChange($0) }
            )) {
                ForEach(FoodPreferenceLevel.allCases) { option in
                    Text(option.rawValue).tag(option)
                }
            }
            .pickerStyle(.segmented)
        }
        .padding(.vertical, 2)
    }
}
