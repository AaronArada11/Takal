import SwiftData
import SwiftUI

public struct MealPlannerView: View {
    @Environment(AppContainer.self) private var container
    @Query private var plans: [MealPlanRecord]
    @Query private var plannedMeals: [PlannedMealRecord]
    @Query private var recipes: [RecipeRecord]
    @Query private var profiles: [UserProfileRecord]

    @State private var selectedDayIndex: Int = AppContainer.currentWeekdayIndex()
    @State private var mealToSwap: PlannedMealRecord?
    @State private var selectedRecipe: RecipeRecord?
    @State private var showCookbook = false

    private let weekdayLabels = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    public init() {}

    private var activePlan: MealPlanRecord? { plans.first }
    private var profile: UserProfileRecord { profiles.first ?? UserProfileRecord() }

    private var recipesByID: [String: RecipeRecord] {
        Dictionary(uniqueKeysWithValues: recipes.map { ($0.id, $0) })
    }

    private var selectedDayMeals: [PlannedMealRecord] {
        plannedMeals
            .filter { $0.dayIndex == selectedDayIndex }
            .sorted { $0.slot.sortOrder < $1.slot.sortOrder }
    }

    private var selectedDayCalories: Double {
        selectedDayMeals.reduce(0) { acc, meal in
            guard let recipe = recipesByID[meal.recipeID] else { return acc }
            return acc + (recipe.caloriesPerServing * meal.servings)
        }
    }

    private var selectedDayProtein: Double {
        selectedDayMeals.reduce(0) { acc, meal in
            guard let recipe = recipesByID[meal.recipeID] else { return acc }
            return acc + (recipe.proteinPerServingG * meal.servings)
        }
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: TakalSpacing.large) {
                    weeklySummaryCard
                    if let notice = container.lastRebalanceNotice {
                        HStack(spacing: 10) {
                            Image(systemName: "sparkles")
                                .foregroundStyle(TakalColors.accentPrimary)
                            Text(notice)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(TakalColors.inkPrimary)
                            Spacer(minLength: 4)
                            Button {
                                container.lastRebalanceNotice = nil
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(TakalColors.inkSecondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Dismiss adjustment notice")
                        }
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(TakalColors.accentPrimary.opacity(0.1))
                        )
                    }
                    daySelectorBar
                    dayActionsRow
                    mealsList
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, TakalSpacing.standard)
                .padding(.top, TakalSpacing.small)
                .padding(.bottom, TakalSpacing.xLarge)
            }
            .background(TakalColors.canvas.ignoresSafeArea())
            .navigationTitle("Planner")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cookbook", systemImage: "book.closed.fill") {
                        showCookbook = true
                    }
                    .tint(TakalColors.accentPrimary)
                    .accessibilityIdentifier("planner.cookbookButton")
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task {
                            await container.generateWeeklyPlanWithAI()
                        }
                    } label: {
                        if container.isGeneratingPlan {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Label("Generate Week", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                    .disabled(container.isGeneratingPlan)
                    .tint(TakalColors.accentPrimary)
                    .accessibilityIdentifier("planner.generateWeekButton")
                }
            }
            .sheet(item: $mealToSwap) { meal in
                SwapMealSheet(meal: meal, recipes: recipes) { newRecipe in
                    container.swapMeal(meal, with: newRecipe)
                }
            }
            .navigationDestination(item: $selectedRecipe) { recipe in
                RecipeDetailView(recipe: recipe)
            }
            .navigationDestination(isPresented: $showCookbook) {
                CookbookView()
            }
            .onAppear {
                openPendingSwapIfNeeded()
            }
            .onChange(of: container.pendingSwapSlot) { _, _ in
                openPendingSwapIfNeeded()
            }
        }
    }

    private func openPendingSwapIfNeeded() {
        guard let slot = container.pendingSwapSlot else { return }
        let todayIndex = AppContainer.currentWeekdayIndex()
        selectedDayIndex = todayIndex
        if let meal = plannedMeals.first(where: { $0.dayIndex == todayIndex && $0.slot == slot }) {
            mealToSwap = meal
        }
        container.pendingSwapSlot = nil
    }

    private var weeklySummaryCard: some View {
        let weeklyCost = activePlan?.estimatedWeeklyCostPHP ?? 0
        let budget = profile.weeklyBudgetPHP
        let withinBudget = weeklyCost <= budget

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Weekly Plan Estimate")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(TakalColors.inkSecondary)
                    Text(TakalFormatters.php(weeklyCost))
                        .font(.title2.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(withinBudget ? TakalColors.accentPrimary : TakalColors.accentWarmText)
                }
                Spacer()
                TagPill(
                    withinBudget ? "Within \(TakalFormatters.php(budget)) budget" : "Budget: \(TakalFormatters.php(budget))",
                    systemImage: withinBudget ? "checkmark.circle.fill" : "exclamationmark.triangle.fill",
                    tone: withinBudget ? .primary : .warm
                )
            }

            HStack(spacing: 16) {
                Label("Avg \(Int((activePlan?.averageDailyCalories ?? 0).rounded())) kcal/day", systemImage: "flame.fill")
                Label("Avg \(Int((activePlan?.averageDailyProteinG ?? 0).rounded())) g protein", systemImage: "bolt.fill")
            }
            .font(.caption.weight(.medium))
            .monospacedDigit()
            .foregroundStyle(TakalColors.inkSecondary)

            if let note = activePlan?.planNote {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(TakalColors.accentWarmText)
            }
        }
        .takalCard()
    }

    private var daySelectorBar: some View {
        HStack(spacing: 6) {
            ForEach(0..<7, id: \.self) { index in
                let isSelected = selectedDayIndex == index
                let isPlanned = profile.activePlannedDays.contains(index)
                Button {
                    selectedDayIndex = index
                } label: {
                    VStack(spacing: 3) {
                        Text(weekdayLabels[index])
                            .font(.subheadline.weight(isSelected ? .bold : .medium))
                        Circle()
                            .fill(isSelected ? TakalColors.accentOnPrimary : (isPlanned ? TakalColors.accentPrimary : Color.clear))
                            .frame(width: 4, height: 4)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(
                        isSelected
                            ? TakalColors.accentOnPrimary
                            : (isPlanned ? TakalColors.inkPrimary : TakalColors.inkSecondary.opacity(0.6))
                    )
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(isSelected ? TakalColors.accentPrimary : TakalColors.surface)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("planner.day.\(weekdayLabels[index])")
            }
        }
    }

    private var dayActionsRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(weekdayLabels[selectedDayIndex]) Total")
                    .font(.headline)
                    .foregroundStyle(TakalColors.inkPrimary)
                Text("\(Int(selectedDayCalories.rounded())) kcal · \(Int(selectedDayProtein.rounded())) g protein")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(TakalColors.inkSecondary)
            }
            Spacer()
            Button("Regenerate Day", systemImage: "shuffle") {
                container.regenerateDay(selectedDayIndex)
            }
            .buttonStyle(TakalSecondaryButtonStyle())
            .accessibilityIdentifier("planner.regenerateDayButton")
        }
    }

    private var mealsList: some View {
        VStack(spacing: TakalSpacing.medium) {
            if !profile.activePlannedDays.contains(selectedDayIndex) && selectedDayMeals.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Rest Day — Not in Your Plan", systemImage: "calendar.badge.minus")
                        .font(.headline)
                        .foregroundStyle(TakalColors.inkPrimary)
                    Text("\(weekdayLabels[selectedDayIndex]) is currently excluded from your meal plan schedule (\(profile.plannedDaysSummary)).")
                        .font(.subheadline)
                        .foregroundStyle(TakalColors.inkSecondary)
                    Button("Include \(weekdayLabels[selectedDayIndex]) in Plan", systemImage: "plus.circle") {
                        container.includeDayInPlan(selectedDayIndex)
                    }
                    .buttonStyle(TakalSecondaryButtonStyle())
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .takalCard()
            } else {
                ForEach(selectedDayMeals, id: \.id) { meal in
                    if let recipe = recipesByID[meal.recipeID] {
                        plannerMealCard(meal: meal, recipe: recipe)
                    }
                }
            }
        }
    }

    private func plannerMealCard(meal: PlannedMealRecord, recipe: RecipeRecord) -> some View {
        let scaled = NutritionCalculator.scaleRecipeNutrition(perServing: recipe.perServing, servings: meal.servings)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 14) {
                Button {
                    selectedRecipe = recipe
                } label: {
                    RecipeImageView(recipeID: recipe.id, title: recipe.title, cornerRadius: 12)
                        .frame(width: 64, height: 64)
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Label(meal.slot.displayName, systemImage: meal.slot.symbolName)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(TakalColors.accentPrimary)

                        if meal.isLeftover {
                            TagPill("Leftover", systemImage: "arrow.triangle.2.circlepath", tone: .secondary)
                        }
                        if meal.isLocked {
                            TagPill("Locked", systemImage: "lock.fill", tone: .warm)
                        }
                    }

                    Button {
                        selectedRecipe = recipe
                    } label: {
                        Text(recipe.title)
                            .font(.headline)
                            .foregroundStyle(TakalColors.inkPrimary)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                    }
                    .buttonStyle(.plain)

                    HStack(spacing: 6) {
                        Text("\(Int(scaled.calories.rounded())) kcal")
                        Text("·")
                        Text("\(Int(scaled.proteinG.rounded())) g P")
                        Text("·")
                        Text(TakalFormatters.php(recipe.estimatedCostPerServingPHP * meal.servings))
                            .foregroundStyle(TakalColors.accentWarmText)
                    }
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(TakalColors.inkSecondary)
                }

                Spacer(minLength: 4)

                Button {
                    container.toggleLock(meal)
                } label: {
                    Image(systemName: meal.isLocked ? "lock.fill" : "lock.open")
                        .foregroundStyle(meal.isLocked ? TakalColors.accentWarmText : TakalColors.inkSecondary)
                        .frame(minWidth: 36, minHeight: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(meal.isLocked ? "Unlock meal" : "Lock meal")
            }

            Divider()

            HStack(spacing: 14) {
                Button("Swap", systemImage: "arrow.left.arrow.right") {
                    mealToSwap = meal
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(TakalColors.accentPrimary)

                Button("Cook", systemImage: "flame") {
                    selectedRecipe = recipe
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(TakalColors.inkPrimary)

                Menu {
                    Button("Show Less Often", systemImage: "clock.arrow.circlepath") {
                        container.applyQuickPreference(.lessOften, for: meal, recipe: recipe)
                    }
                    Button("Don't Eat This (Swap Out)", systemImage: "hand.thumbsdown", role: .destructive) {
                        container.applyQuickPreference(.never, for: meal, recipe: recipe)
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.subheadline)
                        .foregroundStyle(TakalColors.inkSecondary)
                }
                .accessibilityLabel("Food preference options for \(recipe.title)")

                Spacer()

                HStack(spacing: 6) {
                    Text("\(meal.servings.formatted(.number.precision(.fractionLength(0...1))))x")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(TakalColors.inkSecondary)

                    Stepper(
                        "\(meal.servings.formatted(.number.precision(.fractionLength(0...1))))x",
                        value: Binding(
                            get: { meal.servings },
                            set: { container.updateMealServings(meal, servings: $0) }
                        ),
                        in: 0.5...4.0,
                        step: 0.5
                    )
                    .labelsHidden()
                    .fixedSize()
                }
            }
        }
        .takalCard(padding: 16)
    }
}
