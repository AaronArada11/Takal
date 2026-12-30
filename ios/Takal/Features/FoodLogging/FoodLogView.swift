import SwiftData
import SwiftUI

public struct FoodLogView: View {
    @Environment(AppContainer.self) private var container
    @Query(sort: \FoodLogRecord.loggedAt, order: .reverse) private var allLogs: [FoodLogRecord]
    @Query private var profiles: [UserProfileRecord]
    @Query private var recipes: [RecipeRecord]

    @State private var searchText = ""
    @State private var showQuickLog = false

    public init() {}

    private var profile: UserProfileRecord {
        profiles.first ?? UserProfileRecord()
    }

    private var todayKey: String {
        FoodLogRecord.dateKey()
    }

    private var todayLogs: [FoodLogRecord] {
        allLogs.filter { $0.dateKey == todayKey }
    }

    private var consumedCalories: Double {
        todayLogs.reduce(0) { $0 + $1.calories }
    }

    private var consumedProtein: Double {
        todayLogs.reduce(0) { $0 + $1.proteinG }
    }

    private var balance: DailyBalance {
        NutritionCalculator.calculateDailyBalance(
            targetCalories: Double(profile.dailyCalorieTarget),
            targetProteinG: profile.dailyProteinTargetG,
            consumedCalories: consumedCalories,
            consumedProteinG: consumedProtein
        )
    }

    private var matchingFoods: [RecipeRecord] {
        guard !searchText.isEmpty else { return [] }
        return recipes.filter {
            $0.title.localizedCaseInsensitiveContains(searchText)
            || $0.subtitle.localizedCaseInsensitiveContains(searchText)
        }
    }

    public var body: some View {
        NavigationStack {
            List {
                Section {
                    balanceSummaryCard
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                if !searchText.isEmpty {
                    Section("Quick Add from Catalog") {
                        if matchingFoods.isEmpty {
                            Button("Log \"\(searchText)\" as Carinderia / Custom Estimate") {
                                showQuickLog = true
                            }
                            .foregroundStyle(TakalColors.accentPrimary)
                        } else {
                            ForEach(matchingFoods, id: \.id) { recipe in
                                Button {
                                    container.logQuickFood(
                                        title: recipe.title,
                                        slot: .lunch,
                                        servings: 1.0,
                                        calories: recipe.caloriesPerServing,
                                        proteinG: recipe.proteinPerServingG,
                                        carbsG: recipe.carbsPerServingG,
                                        fatG: recipe.fatPerServingG,
                                        isEstimate: false,
                                        recipeID: recipe.id
                                    )
                                    searchText = ""
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(recipe.title)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(TakalColors.inkPrimary)
                                            Text("\(Int(recipe.caloriesPerServing.rounded())) kcal · \(Int(recipe.proteinPerServingG.rounded())) g protein")
                                                .font(.caption)
                                                .monospacedDigit()
                                                .foregroundStyle(TakalColors.inkSecondary)
                                        }
                                        Spacer()
                                        Image(systemName: "plus.circle.fill")
                                            .foregroundStyle(TakalColors.accentPrimary)
                                    }
                                }
                            }
                        }
                    }
                }

                Section("Confirmed Today") {
                    if todayLogs.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Nothing logged yet today")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(TakalColors.inkPrimary)
                            Text("Search a Filipino dish above, tap Log Meal from Today, or add a carinderia estimate.")
                                .font(.caption)
                                .foregroundStyle(TakalColors.inkSecondary)
                        }
                        .padding(.vertical, 8)
                    } else {
                        ForEach(todayLogs, id: \.id) { log in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(log.title)
                                        .font(.headline)
                                        .foregroundStyle(TakalColors.inkPrimary)
                                    Spacer()
                                    Text("\(Int(log.calories.rounded())) kcal")
                                        .font(.subheadline.weight(.semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(TakalColors.inkPrimary)
                                }

                                HStack(spacing: 8) {
                                    Label(log.slot.displayName, systemImage: log.slot.symbolName)
                                    Text("·")
                                    Text("\(Int(log.proteinG.rounded())) g P")
                                    Text("·")
                                    Text("\(log.servings.formatted(.number.precision(.fractionLength(0...1))))x")
                                    if log.isEstimate {
                                        TagPill("Estimate", systemImage: "waveform.path.ecg", tone: .warm)
                                    }
                                }
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(TakalColors.inkSecondary)
                            }
                            .swipeActions(edge: .trailing) {
                                Button("Delete", role: .destructive) {
                                    container.deleteFoodLog(log)
                                }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(TakalColors.canvas.ignoresSafeArea())
            .searchable(text: $searchText, prompt: "Search Adobo, Sinigang, Tuna Pandesal...")
            .navigationTitle("Log")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Custom / Carinderia", systemImage: "plus") {
                        showQuickLog = true
                    }
                    .tint(TakalColors.accentPrimary)
                    .accessibilityIdentifier("log.addCustomButton")
                }
            }
            .sheet(isPresented: $showQuickLog) {
                QuickLogSheet(initialTitle: searchText)
            }
        }
    }

    private var balanceSummaryCard: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Remaining Calories")
                    .font(.caption)
                    .foregroundStyle(TakalColors.inkSecondary)
                Text("\(Int(balance.remainingCalories.rounded())) kcal")
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(balance.remainingCalories < 0 ? TakalColors.accentWarmText : TakalColors.accentPrimary)
                if balance.remainingCalories < 0 {
                    Text("Above daily target — no worries")
                        .font(.caption2)
                        .foregroundStyle(TakalColors.inkSecondary)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                Text("Remaining Protein")
                    .font(.caption)
                    .foregroundStyle(TakalColors.inkSecondary)
                Text("\(Int(balance.remainingProteinG.rounded())) g")
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(TakalColors.inkPrimary)
                Text("\(Int(consumedProtein.rounded())) / \(Int(profile.dailyProteinTargetG.rounded())) g eaten")
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(TakalColors.inkSecondary)
            }
        }
        .takalCard()
        .padding(.vertical, 4)
    }
}
