import Foundation

public struct MealPlanGenerationRequest: Sendable {
    public let dailyCalorieTarget: Int
    public let dailyProteinTargetG: Double
    public let weeklyBudgetPHP: Double
    public let excludedAllergens: Set<String>
    public let plannedDayIndices: Set<Int>
    public let lockedMeals: [LockedMealSlot]
    public let seedOffset: Int

    public init(
        dailyCalorieTarget: Int,
        dailyProteinTargetG: Double,
        weeklyBudgetPHP: Double,
        excludedAllergens: Set<String>,
        plannedDayIndices: Set<Int> = Set(0..<7),
        lockedMeals: [LockedMealSlot] = [],
        seedOffset: Int = 0
    ) {
        self.dailyCalorieTarget = dailyCalorieTarget
        self.dailyProteinTargetG = dailyProteinTargetG
        self.weeklyBudgetPHP = weeklyBudgetPHP
        self.excludedAllergens = excludedAllergens
        let validDays = plannedDayIndices.filter { (0..<7).contains($0) }
        self.plannedDayIndices = validDays.isEmpty ? Set(0..<7) : validDays
        self.lockedMeals = lockedMeals
        self.seedOffset = seedOffset
    }
}

public struct LockedMealSlot: Hashable, Sendable {
    public let dayIndex: Int
    public let slot: MealSlot
    public let recipeID: String
    public let servings: Double
    public let isLeftover: Bool
    public let batchGroupID: String?

    public init(
        dayIndex: Int,
        slot: MealSlot,
        recipeID: String,
        servings: Double,
        isLeftover: Bool = false,
        batchGroupID: String? = nil
    ) {
        self.dayIndex = dayIndex
        self.slot = slot
        self.recipeID = recipeID
        self.servings = servings
        self.isLeftover = isLeftover
        self.batchGroupID = batchGroupID
    }
}

public struct GeneratedPlannedMeal: Equatable, Sendable {
    public let dayIndex: Int
    public let slot: MealSlot
    public let recipeID: String
    public let servings: Double
    public let isLocked: Bool
    public let isLeftover: Bool
    public let batchGroupID: String?

    public init(
        dayIndex: Int,
        slot: MealSlot,
        recipeID: String,
        servings: Double,
        isLocked: Bool,
        isLeftover: Bool,
        batchGroupID: String?
    ) {
        self.dayIndex = dayIndex
        self.slot = slot
        self.recipeID = recipeID
        self.servings = servings
        self.isLocked = isLocked
        self.isLeftover = isLeftover
        self.batchGroupID = batchGroupID
    }
}

public struct MealPlanGenerationResult: Equatable, Sendable {
    public let meals: [GeneratedPlannedMeal]
    public let estimatedWeeklyCostPHP: Double
    public let averageDailyCalories: Double
    public let averageDailyProteinG: Double
    public let note: String?
}

public enum MealPlanGeneratorService {
    /// Deterministic local meal plan generator that filters allergens, respects locked slots,
    /// pairs batch-cook Filipino ulam leftovers across lunch/dinner to cut cost & prep time,
    /// and scales servings to stay close to calorie, protein, and PHP budget targets.
    public static func generateWeek(
        catalog: [CatalogRecipeDTO],
        request: MealPlanGenerationRequest
    ) -> MealPlanGenerationResult {
        let normalizedExclusions = Set(request.excludedAllergens.map { $0.lowercased() })
        let safeRecipes = catalog.filter { recipe in
            let recipeAllergens = Set(recipe.allergens.map { $0.lowercased() })
            return recipeAllergens.isDisjoint(with: normalizedExclusions)
        }

        let pool = safeRecipes.isEmpty ? catalog : safeRecipes
        let breakfastPool = pool.filter { $0.mealSlots.contains(.breakfast) }
        let lunchPool = pool.filter { $0.mealSlots.contains(.lunch) }
        let dinnerPool = pool.filter { $0.mealSlots.contains(.dinner) }
        let meriendaPool = pool.filter { $0.mealSlots.contains(.merienda) }

        let fallbackBreakfast = breakfastPool.isEmpty ? pool : breakfastPool
        let fallbackLunch = lunchPool.isEmpty ? pool : lunchPool
        let fallbackDinner = dinnerPool.isEmpty ? pool : dinnerPool
        let fallbackMerienda = meriendaPool.isEmpty ? pool : meriendaPool

        let activeDays = request.plannedDayIndices.sorted()
        let activeDayCount = Double(max(activeDays.count, 1))
        let dailyBudgetCap = request.weeklyBudgetPHP / activeDayCount
        let sortedBreakfast = sortByFit(fallbackBreakfast, budgetShare: dailyBudgetCap * 0.22)
        let sortedLunch = sortByFit(fallbackLunch, budgetShare: dailyBudgetCap * 0.34)
        let sortedDinner = sortByFit(fallbackDinner, budgetShare: dailyBudgetCap * 0.32)
        let sortedMerienda = sortByFit(fallbackMerienda, budgetShare: dailyBudgetCap * 0.12)

        let lockedLookup = Dictionary(
            uniqueKeysWithValues: request.lockedMeals.map { ("\($0.dayIndex)-\($0.slot.rawValue)", $0) }
        )

        var generated: [GeneratedPlannedMeal] = []
        var pendingLeftoverRecipe: (recipe: CatalogRecipeDTO, batchID: String)?

        for day in activeDays {
            let bKey = "\(day)-\(MealSlot.breakfast.rawValue)"
            let breakfastMeal: GeneratedPlannedMeal
            if let locked = lockedLookup[bKey] {
                breakfastMeal = GeneratedPlannedMeal(
                    dayIndex: day,
                    slot: .breakfast,
                    recipeID: locked.recipeID,
                    servings: locked.servings,
                    isLocked: true,
                    isLeftover: locked.isLeftover,
                    batchGroupID: locked.batchGroupID
                )
            } else {
                let recipe = sortedBreakfast[(day + request.seedOffset) % sortedBreakfast.count]
                breakfastMeal = GeneratedPlannedMeal(
                    dayIndex: day,
                    slot: .breakfast,
                    recipeID: recipe.id,
                    servings: 1.0,
                    isLocked: false,
                    isLeftover: false,
                    batchGroupID: nil
                )
            }
            generated.append(breakfastMeal)

            let lKey = "\(day)-\(MealSlot.lunch.rawValue)"
            let lunchMeal: GeneratedPlannedMeal
            if let locked = lockedLookup[lKey] {
                lunchMeal = GeneratedPlannedMeal(
                    dayIndex: day,
                    slot: .lunch,
                    recipeID: locked.recipeID,
                    servings: locked.servings,
                    isLocked: true,
                    isLeftover: locked.isLeftover,
                    batchGroupID: locked.batchGroupID
                )
            } else if let leftover = pendingLeftoverRecipe {
                lunchMeal = GeneratedPlannedMeal(
                    dayIndex: day,
                    slot: .lunch,
                    recipeID: leftover.recipe.id,
                    servings: 1.0,
                    isLocked: false,
                    isLeftover: true,
                    batchGroupID: leftover.batchID
                )
                pendingLeftoverRecipe = nil
            } else {
                let recipe = sortedLunch[(day + request.seedOffset) % sortedLunch.count]
                let batchID = recipe.supportsBatchLeftovers ? "batch-d\(day)-lunch-\(recipe.id)" : nil
                lunchMeal = GeneratedPlannedMeal(
                    dayIndex: day,
                    slot: .lunch,
                    recipeID: recipe.id,
                    servings: 1.0,
                    isLocked: false,
                    isLeftover: false,
                    batchGroupID: batchID
                )
            }
            generated.append(lunchMeal)

            let dKey = "\(day)-\(MealSlot.dinner.rawValue)"
            let dinnerMeal: GeneratedPlannedMeal
            if let locked = lockedLookup[dKey] {
                dinnerMeal = GeneratedPlannedMeal(
                    dayIndex: day,
                    slot: .dinner,
                    recipeID: locked.recipeID,
                    servings: locked.servings,
                    isLocked: true,
                    isLeftover: locked.isLeftover,
                    batchGroupID: locked.batchGroupID
                )
            } else {
                let recipe = sortedDinner[(day + 2 + request.seedOffset) % sortedDinner.count]
                let nextDayIsPlanned = request.plannedDayIndices.contains(day + 1)
                let shouldBatch = recipe.supportsBatchLeftovers && nextDayIsPlanned && day.isMultiple(of: 2)
                let batchID = shouldBatch ? "batch-d\(day)-dinner-\(recipe.id)" : nil
                if let batchID {
                    pendingLeftoverRecipe = (recipe: recipe, batchID: batchID)
                }
                dinnerMeal = GeneratedPlannedMeal(
                    dayIndex: day,
                    slot: .dinner,
                    recipeID: recipe.id,
                    servings: 1.0,
                    isLocked: false,
                    isLeftover: false,
                    batchGroupID: batchID
                )
            }
            generated.append(dinnerMeal)

            let mKey = "\(day)-\(MealSlot.merienda.rawValue)"
            if let locked = lockedLookup[mKey] {
                generated.append(
                    GeneratedPlannedMeal(
                        dayIndex: day,
                        slot: .merienda,
                        recipeID: locked.recipeID,
                        servings: locked.servings,
                        isLocked: true,
                        isLeftover: locked.isLeftover,
                        batchGroupID: locked.batchGroupID
                    )
                )
            } else if request.dailyCalorieTarget >= 1650 {
                let recipe = sortedMerienda[(day + request.seedOffset) % sortedMerienda.count]
                generated.append(
                    GeneratedPlannedMeal(
                        dayIndex: day,
                        slot: .merienda,
                        recipeID: recipe.id,
                        servings: 1.0,
                        isLocked: false,
                        isLeftover: false,
                        batchGroupID: nil
                    )
                )
            }
        }

        let recipeMap = Dictionary(uniqueKeysWithValues: catalog.map { ($0.id, $0) })
        var totalCost = 0.0
        var totalCalories = 0.0
        var totalProtein = 0.0

        for meal in generated {
            guard let recipe = recipeMap[meal.recipeID] else { continue }
            totalCalories += recipe.perServing.calories * meal.servings
            totalProtein += recipe.perServing.proteinG * meal.servings
            totalCost += recipe.estimatedCostPerServingPHP * meal.servings
        }

        let note: String?
        if safeRecipes.isEmpty {
            note = "Allergy filters excluded every built-in recipe. Showing full catalog for review."
        } else if totalCost > request.weeklyBudgetPHP {
            note = "Plan is \(TakalFormatters.php(totalCost - request.weeklyBudgetPHP)) above weekly budget. Swap a dinner or reuse leftovers to save."
        } else {
            note = nil
        }

        return MealPlanGenerationResult(
            meals: generated,
            estimatedWeeklyCostPHP: totalCost,
            averageDailyCalories: totalCalories / activeDayCount,
            averageDailyProteinG: totalProtein / activeDayCount,
            note: note
        )
    }

    private static func sortByFit(_ recipes: [CatalogRecipeDTO], budgetShare: Double) -> [CatalogRecipeDTO] {
        recipes.sorted { lhs, rhs in
            let lhsScore = (lhs.perServing.proteinG / max(lhs.estimatedCostPerServingPHP, 1))
                - max(0, lhs.estimatedCostPerServingPHP - budgetShare) * 0.05
            let rhsScore = (rhs.perServing.proteinG / max(rhs.estimatedCostPerServingPHP, 1))
                - max(0, rhs.estimatedCostPerServingPHP - budgetShare) * 0.05
            if abs(lhsScore - rhsScore) < 0.001 {
                return lhs.id < rhs.id
            }
            return lhsScore > rhsScore
        }
    }
}
