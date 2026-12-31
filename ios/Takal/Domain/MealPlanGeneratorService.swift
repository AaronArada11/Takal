import Foundation

public struct MealPlanGenerationRequest: Sendable {
    public let dailyCalorieTarget: Int
    public let dailyProteinTargetG: Double
    public let weeklyBudgetPHP: Double
    public let excludedAllergens: Set<String>
    public let dislikedFoods: Set<String>
    public let lessOftenFoods: Set<String>
    public let dislikedRecipeIDs: Set<String>
    public let lessOftenRecipeIDs: Set<String>
    public let plannedDayIndices: Set<Int>
    public let lockedMeals: [LockedMealSlot]
    public let seedOffset: Int
    public let preferenceScores: [String: Double]

    public init(
        dailyCalorieTarget: Int,
        dailyProteinTargetG: Double,
        weeklyBudgetPHP: Double,
        excludedAllergens: Set<String>,
        dislikedFoods: Set<String> = [],
        lessOftenFoods: Set<String> = [],
        dislikedRecipeIDs: Set<String> = [],
        lessOftenRecipeIDs: Set<String> = [],
        plannedDayIndices: Set<Int> = Set(0..<7),
        lockedMeals: [LockedMealSlot] = [],
        seedOffset: Int = 0,
        preferenceScores: [String: Double] = [:]
    ) {
        self.dailyCalorieTarget = dailyCalorieTarget
        self.dailyProteinTargetG = dailyProteinTargetG
        self.weeklyBudgetPHP = weeklyBudgetPHP
        self.excludedAllergens = excludedAllergens
        self.dislikedFoods = dislikedFoods
        self.lessOftenFoods = lessOftenFoods
        self.dislikedRecipeIDs = dislikedRecipeIDs
        self.lessOftenRecipeIDs = lessOftenRecipeIDs
        let validDays = plannedDayIndices.filter { (0..<7).contains($0) }
        self.plannedDayIndices = validDays.isEmpty ? Set(0..<7) : validDays
        self.lockedMeals = lockedMeals
        self.seedOffset = seedOffset
        self.preferenceScores = preferenceScores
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
            guard recipeAllergens.isDisjoint(with: normalizedExclusions) else { return false }
            guard !request.dislikedRecipeIDs.contains(recipe.id) else { return false }
            guard !matchesFoodKeywords(recipe, keywords: request.dislikedFoods) else { return false }
            return true
        }

        let pool = safeRecipes.isEmpty ? catalog : safeRecipes
        let lessOftenIDs = Set(
            pool.filter { recipe in
                request.lessOftenRecipeIDs.contains(recipe.id)
                    || matchesFoodKeywords(recipe, keywords: request.lessOftenFoods)
            }.map(\.id)
        )

        let breakfastPool = pool.filter { $0.mealSlots.contains(.breakfast) }
        let lunchPool = pool.filter { $0.mealSlots.contains(.lunch) }
        let dinnerPool = pool.filter { $0.mealSlots.contains(.dinner) }
        let meriendaPool = pool.filter { $0.mealSlots.contains(.merienda) }

        let fallbackBreakfast = preferredSubset(breakfastPool.isEmpty ? pool : breakfastPool, lessOftenIDs: lessOftenIDs)
        let fallbackLunch = preferredSubset(lunchPool.isEmpty ? pool : lunchPool, lessOftenIDs: lessOftenIDs)
        let fallbackDinner = preferredSubset(dinnerPool.isEmpty ? pool : dinnerPool, lessOftenIDs: lessOftenIDs)
        let fallbackMerienda = preferredSubset(meriendaPool.isEmpty ? pool : meriendaPool, lessOftenIDs: lessOftenIDs)

        let activeDays = request.plannedDayIndices.sorted()
        let activeDayCount = Double(max(activeDays.count, 1))
        let dailyBudgetCap = request.weeklyBudgetPHP / activeDayCount
        let sortedBreakfast = sortByFit(fallbackBreakfast, budgetShare: dailyBudgetCap * 0.22, preferenceScores: request.preferenceScores, lessOftenIDs: lessOftenIDs)
        let sortedLunch = sortByFit(fallbackLunch, budgetShare: dailyBudgetCap * 0.34, preferenceScores: request.preferenceScores, lessOftenIDs: lessOftenIDs)
        let sortedDinner = sortByFit(fallbackDinner, budgetShare: dailyBudgetCap * 0.32, preferenceScores: request.preferenceScores, lessOftenIDs: lessOftenIDs)
        let sortedMerienda = sortByFit(fallbackMerienda, budgetShare: dailyBudgetCap * 0.12, preferenceScores: request.preferenceScores, lessOftenIDs: lessOftenIDs)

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
            note = "Your food exclusions and allergy filters excluded every recipe. Showing full catalog for review."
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

    /// Rebalances unlocked meals occurring *after* `changedSlot` on the same day so the day's
    /// total calories and protein stay as close as possible to the user's daily targets.
    /// Earlier meals, the changed meal itself, and any locked meals remain untouched.
    public static func rebalanceSubsequentMeals(
        dayMeals: [GeneratedPlannedMeal],
        changedSlot: MealSlot,
        catalog: [CatalogRecipeDTO],
        dailyCalorieTarget: Int,
        dailyProteinTargetG: Double,
        excludedAllergens: Set<String>,
        dislikedFoods: Set<String> = [],
        lessOftenFoods: Set<String> = [],
        dislikedRecipeIDs: Set<String> = [],
        lessOftenRecipeIDs: Set<String> = []
    ) -> [GeneratedPlannedMeal] {
        let sortedDay = dayMeals.sorted { $0.slot.sortOrder < $1.slot.sortOrder }
        let adjustableIndices = sortedDay.indices.filter { idx in
            let meal = sortedDay[idx]
            return meal.slot.sortOrder > changedSlot.sortOrder && !meal.isLocked
        }
        guard !adjustableIndices.isEmpty else { return sortedDay }

        let recipeMap = Dictionary(uniqueKeysWithValues: catalog.map { ($0.id, $0) })
        let normalizedExclusions = Set(excludedAllergens.map { $0.lowercased() })
        let safeRecipes = catalog.filter { recipe in
            guard Set(recipe.allergens.map { $0.lowercased() }).isDisjoint(with: normalizedExclusions) else { return false }
            guard !dislikedRecipeIDs.contains(recipe.id) else { return false }
            guard !matchesFoodKeywords(recipe, keywords: dislikedFoods) else { return false }
            return true
        }
        let pool = safeRecipes.isEmpty ? catalog : safeRecipes
        let lessOftenIDs = Set(
            pool.filter { recipe in
                lessOftenRecipeIDs.contains(recipe.id)
                    || matchesFoodKeywords(recipe, keywords: lessOftenFoods)
            }.map(\.id)
        )

        // Sum fixed meals (earlier slots, the changed slot itself, and any locked later slots)
        var fixedCalories = 0.0
        var fixedProtein = 0.0
        var fixedRecipeIDs: Set<String> = []
        for (idx, meal) in sortedDay.enumerated() where !adjustableIndices.contains(idx) {
            fixedRecipeIDs.insert(meal.recipeID)
            if let recipe = recipeMap[meal.recipeID] {
                fixedCalories += recipe.perServing.calories * meal.servings
                fixedProtein += recipe.perServing.proteinG * meal.servings
            }
        }

        let targetCal = max(Double(dailyCalorieTarget), 1.0)
        let targetPro = max(dailyProteinTargetG, 1.0)
        let servingSteps: [Double] = [0.5, 1.0, 1.5, 2.0]

        struct CandidateChoice {
            let recipeID: String
            let servings: Double
            let calories: Double
            let protein: Double
            let churnCost: Double
        }

        struct BeamState {
            var choices: [CandidateChoice]
            var totalCal: Double
            var totalPro: Double
            var usedIDs: Set<String>
            var penalty: Double
        }

        var beam: [BeamState] = [
            BeamState(
                choices: [],
                totalCal: fixedCalories,
                totalPro: fixedProtein,
                usedIDs: fixedRecipeIDs,
                penalty: 0.0
            )
        ]

        for mealIndex in adjustableIndices {
            let currentMeal = sortedDay[mealIndex]
            let slotRecipes = pool.filter { $0.mealSlots.contains(currentMeal.slot) }
            var candidates = slotRecipes.isEmpty ? pool : slotRecipes
            if let currentRecipe = recipeMap[currentMeal.recipeID],
               !candidates.contains(where: { $0.id == currentRecipe.id }) {
                candidates.append(currentRecipe)
            }

            var nextBeam: [BeamState] = []
            for state in beam {
                for recipe in candidates {
                    let isSameRecipe = recipe.id == currentMeal.recipeID
                    let duplicatePenalty = state.usedIDs.contains(recipe.id) ? 0.08 : 0.0
                    let lessOftenPenalty = lessOftenIDs.contains(recipe.id) ? 0.35 : 0.0
                    for servings in servingSteps {
                        let isSameServings = abs(servings - currentMeal.servings) < 0.01
                        var churn = duplicatePenalty + lessOftenPenalty
                        if !isSameRecipe { churn += 0.025 }
                        if !isSameServings { churn += 0.006 }

                        let choice = CandidateChoice(
                            recipeID: recipe.id,
                            servings: servings,
                            calories: recipe.perServing.calories * servings,
                            protein: recipe.perServing.proteinG * servings,
                            churnCost: churn
                        )
                        var updatedIDs = state.usedIDs
                        updatedIDs.insert(recipe.id)
                        nextBeam.append(
                            BeamState(
                                choices: state.choices + [choice],
                                totalCal: state.totalCal + choice.calories,
                                totalPro: state.totalPro + choice.protein,
                                usedIDs: updatedIDs,
                                penalty: state.penalty + churn
                            )
                        )
                    }
                }
            }

            // Rank partial/complete states by proximity to daily targets + small churn tie-breaker
            let isLastSlot = mealIndex == adjustableIndices.last
            nextBeam.sort { lhs, rhs in
                let lhsLoss = Self.rebalanceLoss(
                    totalCal: lhs.totalCal,
                    totalPro: lhs.totalPro,
                    targetCal: targetCal,
                    targetPro: targetPro,
                    penalty: lhs.penalty,
                    isFinal: isLastSlot
                )
                let rhsLoss = Self.rebalanceLoss(
                    totalCal: rhs.totalCal,
                    totalPro: rhs.totalPro,
                    targetCal: targetCal,
                    targetPro: targetPro,
                    penalty: rhs.penalty,
                    isFinal: isLastSlot
                )
                return lhsLoss < rhsLoss
            }
            beam = Array(nextBeam.prefix(32))
        }

        guard let best = beam.first, best.choices.count == adjustableIndices.count else {
            return sortedDay
        }

        var updated = sortedDay
        for (offset, mealIndex) in adjustableIndices.enumerated() {
            let original = sortedDay[mealIndex]
            let choice = best.choices[offset]
            let changedRecipe = choice.recipeID != original.recipeID
            updated[mealIndex] = GeneratedPlannedMeal(
                dayIndex: original.dayIndex,
                slot: original.slot,
                recipeID: choice.recipeID,
                servings: choice.servings,
                isLocked: original.isLocked,
                isLeftover: changedRecipe ? false : original.isLeftover,
                batchGroupID: changedRecipe ? nil : original.batchGroupID
            )
        }
        return updated
    }

    private static func rebalanceLoss(
        totalCal: Double,
        totalPro: Double,
        targetCal: Double,
        targetPro: Double,
        penalty: Double,
        isFinal: Bool
    ) -> Double {
        if isFinal {
            let calErr = abs(totalCal - targetCal) / targetCal
            let proErr = abs(totalPro - targetPro) / targetPro
            return (calErr * 1.25) + (proErr * 1.25) + penalty
        } else {
            // For intermediate slots, penalize overshooting more than undershooting
            let calOver = max(0, totalCal - targetCal) / targetCal
            let proOver = max(0, totalPro - targetPro) / targetPro
            let calUnder = max(0, targetCal - totalCal) / targetCal
            let proUnder = max(0, targetPro - totalPro) / targetPro
            return (calOver * 2.0) + (proOver * 1.5) + (calUnder * 0.4) + (proUnder * 0.4) + penalty
        }
    }

    public static func matchesFoodKeywords(_ recipe: CatalogRecipeDTO, keywords: Set<String>) -> Bool {
        let normalizedKeywords = keywords
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
        guard !normalizedKeywords.isEmpty else { return false }

        let haystackParts = [
            recipe.title,
            recipe.subtitle
        ] + recipe.tags + recipe.allergens + recipe.ingredients.map(\.name)
        let haystack = haystackParts.joined(separator: " ").lowercased()

        for keyword in normalizedKeywords {
            let synonyms = foodSynonyms(for: keyword)
            for term in synonyms {
                let escaped = NSRegularExpression.escapedPattern(for: term)
                let pattern = #"\b"# + escaped + #"\b"#
                if haystack.range(of: pattern, options: .regularExpression) != nil {
                    return true
                }
            }
        }
        return false
    }

    private static func foodSynonyms(for keyword: String) -> [String] {
        switch keyword {
        case "pork", "baboy":
            ["pork", "baboy", "liempo", "kasim"]
        case "beef", "baka":
            ["beef", "baka", "tapa", "sirloin", "brisket"]
        case "chicken", "manok":
            ["chicken", "manok", "tinola"]
        case "fish", "isda":
            ["fish", "isda", "bangus", "milkfish", "tilapia", "galunggong", "tuna", "sardines", "sardinas", "salmon"]
        case "shrimp", "shellfish", "hipon":
            ["shrimp", "shellfish", "hipon", "bagoong", "prawns"]
        case "egg", "eggs", "itlog":
            ["egg", "eggs", "itlog"]
        case "tofu", "tokwa":
            ["tofu", "tokwa"]
        case "eggplant", "talong":
            ["eggplant", "talong"]
        case "munggo", "mung beans":
            ["munggo", "mung"]
        case "peanuts", "peanut":
            ["peanut", "peanuts"]
        case "dairy", "milk", "cheese":
            ["dairy", "milk", "cheese", "yogurt", "butter"]
        case "sardines", "sardinas":
            ["sardines", "sardinas"]
        case "tuna":
            ["tuna"]
        default:
            [keyword]
        }
    }

    /// When a slot has enough regular (non-less-often) recipes to cover variety, prefer those
    /// so "Show Less Often" items rarely appear unless needed for variety.
    private static func preferredSubset(_ recipes: [CatalogRecipeDTO], lessOftenIDs: Set<String>) -> [CatalogRecipeDTO] {
        guard !lessOftenIDs.isEmpty else { return recipes }
        let regular = recipes.filter { !lessOftenIDs.contains($0.id) }
        return regular.count >= 2 ? regular : recipes
    }

    private static func sortByFit(
        _ recipes: [CatalogRecipeDTO],
        budgetShare: Double,
        preferenceScores: [String: Double],
        lessOftenIDs: Set<String> = []
    ) -> [CatalogRecipeDTO] {
        recipes.sorted { lhs, rhs in
            let lhsPref = ((preferenceScores[lhs.id] ?? 0.5) - 0.5) * 1.5
                - (lessOftenIDs.contains(lhs.id) ? 4.0 : 0.0)
            let rhsPref = ((preferenceScores[rhs.id] ?? 0.5) - 0.5) * 1.5
                - (lessOftenIDs.contains(rhs.id) ? 4.0 : 0.0)
            let lhsScore = (lhs.perServing.proteinG / max(lhs.estimatedCostPerServingPHP, 1))
                - max(0, lhs.estimatedCostPerServingPHP - budgetShare) * 0.05
                + lhsPref
            let rhsScore = (rhs.perServing.proteinG / max(rhs.estimatedCostPerServingPHP, 1))
                - max(0, rhs.estimatedCostPerServingPHP - budgetShare) * 0.05
                + rhsPref
            if abs(lhsScore - rhsScore) < 0.001 {
                return lhs.id < rhs.id
            }
            return lhsScore > rhsScore
        }
    }
}
