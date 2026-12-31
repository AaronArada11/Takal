import SwiftData
import SwiftUI

public struct TodayDashboardView: View {
    @Environment(AppContainer.self) private var container
    @Query private var profiles: [UserProfileRecord]
    @Query private var plannedMeals: [PlannedMealRecord]
    @Query private var recipes: [RecipeRecord]
    @Query private var foodLogs: [FoodLogRecord]

    @State private var showQuickLog = false
    @State private var selectedRecipe: RecipeRecord?
    @State private var isScrolled = false

    public init() {}

    private var profile: UserProfileRecord {
        profiles.first ?? UserProfileRecord()
    }

    private var todayKey: String {
        FoodLogRecord.dateKey()
    }

    private var todayIndex: Int {
        AppContainer.currentWeekdayIndex()
    }

    private var todayPlannedMeals: [PlannedMealRecord] {
        plannedMeals
            .filter { $0.dayIndex == todayIndex }
            .sorted { $0.slot.sortOrder < $1.slot.sortOrder }
    }

    private var todayLogs: [FoodLogRecord] {
        foodLogs.filter { $0.dateKey == todayKey }
    }

    private var recipesByID: [String: RecipeRecord] {
        Dictionary(uniqueKeysWithValues: recipes.map { ($0.id, $0) })
    }

    private var consumedSummary: NutritionSummary {
        todayLogs.reduce(.zero) { acc, log in
            acc + NutritionSummary(
                calories: log.calories,
                proteinG: log.proteinG,
                carbsG: log.carbsG,
                fatG: log.fatG
            )
        }
    }

    private var plannedSummary: NutritionSummary {
        todayPlannedMeals.reduce(.zero) { acc, meal in
            guard let recipe = recipesByID[meal.recipeID] else { return acc }
            return acc + NutritionCalculator.scaleRecipeNutrition(perServing: recipe.perServing, servings: meal.servings)
        }
    }

    private var dailyBalance: DailyBalance {
        NutritionCalculator.calculateDailyBalance(
            targetCalories: Double(profile.dailyCalorieTarget),
            targetProteinG: profile.dailyProteinTargetG,
            consumedCalories: consumedSummary.calories,
            consumedProteinG: consumedSummary.proteinG,
            targetCarbsG: profile.dailyCarbsTargetG,
            consumedCarbsG: consumedSummary.carbsG,
            targetFatG: profile.dailyFatTargetG,
            consumedFatG: consumedSummary.fatG
        )
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: .now)
        let salutation: String
        switch hour {
        case 5..<12: salutation = "Magandang umaga"
        case 12..<18: salutation = "Magandang hapon"
        default: salutation = "Magandang gabi"
        }
        return "\(salutation), \(profile.displayName)"
    }

    private var insightMessage: String {
        if todayLogs.isEmpty {
            return "Tap Log Meal on any planned dish below once you eat it. Planned meals stay separate from eaten totals until confirmed."
        }
        if dailyBalance.remainingCalories < 0 {
            let over = Int(abs(dailyBalance.remainingCalories).rounded())
            return "You're \(over) kcal above today's target — totally fine. Consistency across the week matters more than any single day."
        }
        if dailyBalance.remainingProteinG > 25 {
            return "You have \(Int(dailyBalance.remainingProteinG.rounded())) g protein left today. Pairing your next meal with chicken, fish, eggs, or tokwa helps close the gap."
        }
        return "Steady pace today. You're right on track with your planned Filipino meals."
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: TakalSpacing.large) {
                    headerSection
                    nutritionSummaryCard
                    plannedVsConsumedBanner
                    todaysMealsSection
                    insightCard
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, TakalSpacing.standard)
                .padding(.top, TakalSpacing.small)
                .padding(.bottom, TakalSpacing.xLarge)
            }
            .background(TakalColors.canvas.ignoresSafeArea())
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 16
            } action: { _, scrolled in
                withAnimation(.easeInOut(duration: 0.2)) {
                    isScrolled = scrolled
                }
            }
            .navigationTitle("Today")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if #available(iOS 26.0, *) {
                    ToolbarItem(placement: .topBarLeading) {
                        Text("Today")
                            .font(.largeTitle.bold())
                            .foregroundStyle(TakalColors.inkPrimary)
                            .fixedSize()
                            .opacity(isScrolled ? 0 : 1)
                            .accessibilityHidden(true)
                    }
                    .sharedBackgroundVisibility(.hidden)
                } else {
                    ToolbarItem(placement: .topBarLeading) {
                        Text("Today")
                            .font(.largeTitle.bold())
                            .foregroundStyle(TakalColors.inkPrimary)
                            .fixedSize()
                            .opacity(isScrolled ? 0 : 1)
                            .accessibilityHidden(true)
                    }
                }
                ToolbarItem(placement: .principal) {
                    Text("Today")
                        .font(.headline)
                        .foregroundStyle(TakalColors.inkPrimary)
                        .opacity(isScrolled ? 1 : 0)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Quick Log", systemImage: "plus") {
                        showQuickLog = true
                    }
                    .tint(TakalColors.accentPrimary)
                    .accessibilityIdentifier("today.quickLogButton")
                }
            }
            .sheet(isPresented: $showQuickLog) {
                QuickLogSheet()
            }
            .navigationDestination(item: $selectedRecipe) { recipe in
                RecipeDetailView(recipe: recipe)
            }
        }
    }

    private var headerSection: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(greeting)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(TakalColors.inkPrimary)
                Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.subheadline)
                    .foregroundStyle(TakalColors.inkSecondary)
            }
            Spacer()
            if container.syncQueue.pendingCount > 0 {
                TagPill("Saved locally", systemImage: "icloud.and.arrow.up", tone: .neutral)
            }
        }
    }

    private var nutritionSummaryCard: some View {
        VStack(spacing: TakalSpacing.standard) {
            HStack(spacing: TakalSpacing.large) {
                NutritionRingView(
                    consumed: consumedSummary.calories,
                    target: Double(profile.dailyCalorieTarget),
                    title: "\(Int(dailyBalance.remainingCalories.rounded()))",
                    subtitle: dailyBalance.remainingCalories >= 0 ? "kcal left" : "kcal over",
                    size: 144,
                    lineWidth: 13
                )

                VStack(alignment: .leading, spacing: 10) {
                    metricRow(label: "Target", value: TakalFormatters.calories(Double(profile.dailyCalorieTarget)))
                    metricRow(label: "Eaten", value: TakalFormatters.calories(consumedSummary.calories))
                    metricRow(label: "Planned", value: TakalFormatters.calories(plannedSummary.calories))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()

            VStack(spacing: 12) {
                MacroProgressBar(
                    label: "Protein",
                    symbolName: "bolt.fill",
                    current: consumedSummary.proteinG,
                    target: profile.dailyProteinTargetG,
                    tint: TakalColors.accentPrimary
                )
                MacroProgressBar(
                    label: "Carbs",
                    symbolName: "leaf.fill",
                    current: consumedSummary.carbsG,
                    target: profile.dailyCarbsTargetG,
                    tint: TakalColors.accentWarm
                )
                MacroProgressBar(
                    label: "Fat",
                    symbolName: "drop.fill",
                    current: consumedSummary.fatG,
                    target: profile.dailyFatTargetG,
                    tint: TakalColors.inkSecondary
                )
            }
        }
        .takalCard()
        .accessibilityIdentifier("today.nutritionSummaryCard")
    }

    private var plannedVsConsumedBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.seal.fill")
                .foregroundStyle(TakalColors.accentPrimary)
            Text("Planned: \(Int(plannedSummary.calories.rounded())) kcal · Confirmed Eaten: \(Int(consumedSummary.calories.rounded())) kcal")
                .font(.caption.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(TakalColors.inkSecondary)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(TakalColors.surfaceSecondary)
        )
    }

    private var todaysMealsSection: some View {
        VStack(alignment: .leading, spacing: TakalSpacing.medium) {
            HStack {
                Text("Today's Planned Meals")
                    .font(.headline)
                    .foregroundStyle(TakalColors.inkPrimary)
                Spacer()
                Button("Open Planner") {
                    container.selectedTab = .planner
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(TakalColors.accentPrimary)
            }

            if todayPlannedMeals.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    if !profile.activePlannedDays.contains(todayIndex) {
                        Text("Today is outside your planned schedule (\(profile.plannedDaysSummary)).")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(TakalColors.inkPrimary)
                        HStack(spacing: 10) {
                            Button("Include Today") {
                                container.includeDayInPlan(todayIndex)
                            }
                            .buttonStyle(TakalSecondaryButtonStyle())
                            Button("Quick Log") {
                                showQuickLog = true
                            }
                            .buttonStyle(TakalSecondaryButtonStyle())
                        }
                    } else {
                        Text("No meals planned for today yet.")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(TakalColors.inkPrimary)
                        Button("Generate Weekly Plan") {
                            container.generateWeeklyPlan()
                        }
                        .buttonStyle(TakalSecondaryButtonStyle())
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .takalCard()
            } else {
                ForEach(todayPlannedMeals, id: \.id) { meal in
                    if let recipe = recipesByID[meal.recipeID] {
                        PlannedMealRowView(
                            meal: meal,
                            recipe: recipe,
                            onOpenRecipe: { selectedRecipe = recipe },
                            onLogMeal: { container.togglePlannedMealLog(meal, recipe: recipe) },
                            onAdjustServing: { delta in
                                container.updateMealServings(meal, servings: meal.servings + delta)
                            }
                        )
                    }
                }
            }
        }
    }

    private var insightCard: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "sparkles")
                .foregroundStyle(TakalColors.accentWarmText)
                .font(.title3)
            VStack(alignment: .leading, spacing: 4) {
                Text("Daily Check-In")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(TakalColors.inkPrimary)
                Text(insightMessage)
                    .font(.subheadline)
                    .foregroundStyle(TakalColors.inkSecondary)
            }
        }
        .takalCard()
    }

    private func metricRow(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.caption)
                .foregroundStyle(TakalColors.inkSecondary)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(TakalColors.inkPrimary)
        }
    }
}
