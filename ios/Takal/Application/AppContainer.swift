import Foundation
import Observation
import SwiftData

@Observable
@MainActor
public final class AppContainer {
    public let modelContainer: ModelContainer
    public let apiClient: TakalAPIClientProtocol
    public let geminiClient: GeminiLLMClientProtocol
    public let reminderScheduler: MealReminderScheduler
    public let keychain: KeychainStoring
    public let syncQueue: SyncQueueManager
    public let isUITesting: Bool

    public var pendingSharePayload: SharedImportPayload?
    public var showImportSheet: Bool = false
    public var pendingSwapSlot: MealSlot?
    public var selectedTab: RootTab = .today
    public var isGeneratingPlan: Bool = false
    public var lastPlanUsedAI: Bool = false
    public var lastRebalanceNotice: String?
    public var reminderSummary: String = "Off"

    public init(isUITesting: Bool = ProcessInfo.processInfo.arguments.contains("-uitesting")) {
        self.isUITesting = isUITesting
        let keychainStore: KeychainStoring = isUITesting ? InMemoryKeychainStore() : KeychainStore()
        self.keychain = keychainStore
        let client = APIClient(keychain: keychainStore)
        self.apiClient = client
        self.geminiClient = GeminiLLMClient(keychain: keychainStore)
        let notificationCenter: NotificationCenterManaging = isUITesting ? NoOpNotificationCenterManager() : SystemNotificationCenterManager()
        let scheduler = MealReminderScheduler(center: notificationCenter)
        self.reminderScheduler = scheduler
        self.reminderSummary = scheduler.loadSettings().summaryLabel
        self.syncQueue = SyncQueueManager(apiClient: client)

        do {
            self.modelContainer = try TakalModelContainer.make(inMemory: isUITesting)
        } catch {
            fatalError("Failed to create SwiftData ModelContainer: \(error)")
        }

        bootstrapIfNeeded()
        checkPendingShareImport()
    }

    public var mainContext: ModelContext {
        modelContainer.mainContext
    }

    public func bootstrapIfNeeded() {
        let context = mainContext

        // 1. Seed built-in Filipino catalog recipes
        let existingRecipes = (try? context.fetch(FetchDescriptor<RecipeRecord>())) ?? []
        if existingRecipes.isEmpty {
            for dto in SeedFilipinoCatalog.recipes {
                let record = RecipeRecord(from: dto, isFavorite: dto.id == "fil-chicken-adobo" || dto.id == "fil-tinolang-manok")
                context.insert(record)
            }
        }

        // 2. Seed default pantry staples
        let existingPantry = (try? context.fetch(FetchDescriptor<PantryItemRecord>())) ?? []
        if existingPantry.isEmpty {
            for staple in SeedFilipinoCatalog.defaultPantryStaples {
                let item = PantryItemRecord(
                    name: staple.name,
                    category: staple.category,
                    availableGrams: staple.grams,
                    quantityLabel: staple.label,
                    isInStock: true
                )
                context.insert(item)
            }
        }

        // 3. Seed user profile if absent
        let profiles = (try? context.fetch(FetchDescriptor<UserProfileRecord>())) ?? []
        if profiles.isEmpty {
            let profile = UserProfileRecord(onboardingCompleted: false)
            context.insert(profile)
        }

        // 4. Seed baseline weight history for Swift Charts
        let weights = (try? context.fetch(FetchDescriptor<WeightLogRecord>())) ?? []
        if weights.isEmpty {
            let calendar = Calendar.current
            let sampleWeights: [(Int, Double)] = [(-21, 71.4), (-14, 70.9), (-7, 70.4), (0, 70.0)]
            for (dayOffset, kg) in sampleWeights {
                let date = calendar.date(byAdding: .day, value: dayOffset, to: .now) ?? .now
                context.insert(WeightLogRecord(recordedAt: date, weightKg: kg))
            }
        }

        try? context.save()

        // 5. Generate initial weekly plan if none exists
        let plans = (try? context.fetch(FetchDescriptor<MealPlanRecord>())) ?? []
        if plans.isEmpty {
            generateWeeklyPlan(seedOffset: 0)
        } else {
            let groceryItems = (try? context.fetch(FetchDescriptor<GroceryItemRecord>())) ?? []
            if groceryItems.contains(where: { !$0.isCustom && $0.usageNote == nil }) {
                rebuildGroceryList()
            }
        }

        syncQueue.refreshPendingCount(in: context)
    }

    public func checkPendingShareImport() {
        if let payload = SharedImportBridge.loadPendingImport() {
            pendingSharePayload = payload
        }
    }

    public func consumePendingShareImport() -> String? {
        let text = pendingSharePayload?.rawText ?? pendingSharePayload?.sourceURL
        SharedImportBridge.clearPendingImport()
        pendingSharePayload = nil
        return text
    }

    // MARK: - Meal Planning

    public func currentProfile() -> UserProfileRecord {
        let profiles = (try? mainContext.fetch(FetchDescriptor<UserProfileRecord>())) ?? []
        if let existing = profiles.first {
            return existing
        }
        let created = UserProfileRecord()
        mainContext.insert(created)
        try? mainContext.save()
        return created
    }

    public func generateWeeklyPlanWithAI(seedOffset: Int? = nil) async {
        guard !isGeneratingPlan else { return }
        isGeneratingPlan = true
        defer { isGeneratingPlan = false }

        let profile = currentProfile()
        let recipes = (try? mainContext.fetch(FetchDescriptor<RecipeRecord>())) ?? []
        let catalog = recipes.map(\.toDTO)

        var scores: [String: Double] = [:]
        if geminiClient.isConfigured, !isUITesting {
            scores = await geminiClient.rankRecipeCandidates(goal: profile.goal, candidates: catalog) ?? [:]
        }

        lastPlanUsedAI = !scores.isEmpty
        generateWeeklyPlan(seedOffset: seedOffset, preferenceScores: scores)
    }

    public func generateWeeklyPlan(seedOffset: Int? = nil, preferenceScores: [String: Double] = [:]) {
        let context = mainContext
        let profile = currentProfile()
        let recipes = (try? context.fetch(FetchDescriptor<RecipeRecord>())) ?? []
        let catalog = recipes.map(\.toDTO)

        let existingMeals = (try? context.fetch(FetchDescriptor<PlannedMealRecord>())) ?? []
        let lockedSlots = existingMeals.filter(\.isLocked).map { meal in
            LockedMealSlot(
                dayIndex: meal.dayIndex,
                slot: meal.slot,
                recipeID: meal.recipeID,
                servings: meal.servings,
                isLeftover: meal.isLeftover,
                batchGroupID: meal.batchGroupID
            )
        }

        let existingPlans = (try? context.fetch(FetchDescriptor<MealPlanRecord>())) ?? []
        let activePlan = existingPlans.first ?? {
            let plan = MealPlanRecord()
            context.insert(plan)
            return plan
        }()

        let nextOffset = seedOffset ?? (activePlan.seedOffset + 1)

        let request = MealPlanGenerationRequest(
            dailyCalorieTarget: profile.dailyCalorieTarget,
            dailyProteinTargetG: profile.dailyProteinTargetG,
            weeklyBudgetPHP: profile.weeklyBudgetPHP,
            excludedAllergens: Set(profile.excludedAllergens),
            dislikedFoods: Set(profile.dislikedFoods),
            lessOftenFoods: Set(profile.lessOftenFoods),
            dislikedRecipeIDs: Set(profile.dislikedRecipeIDs),
            lessOftenRecipeIDs: Set(profile.lessOftenRecipeIDs),
            plannedDayIndices: profile.activePlannedDays,
            lockedMeals: lockedSlots,
            seedOffset: nextOffset,
            preferenceScores: preferenceScores
        )

        let result = MealPlanGeneratorService.generateWeek(catalog: catalog, request: request)

        for oldMeal in existingMeals {
            context.delete(oldMeal)
        }

        for generated in result.meals {
            let record = PlannedMealRecord(
                mealPlanID: activePlan.id,
                dayIndex: generated.dayIndex,
                slot: generated.slot,
                recipeID: generated.recipeID,
                servings: generated.servings,
                isLocked: generated.isLocked,
                isLeftover: generated.isLeftover,
                batchGroupID: generated.batchGroupID
            )
            context.insert(record)
        }

        activePlan.estimatedWeeklyCostPHP = result.estimatedWeeklyCostPHP
        activePlan.averageDailyCalories = result.averageDailyCalories
        activePlan.averageDailyProteinG = result.averageDailyProteinG
        activePlan.planNote = result.note
        activePlan.seedOffset = nextOffset
        activePlan.updatedAt = .now

        try? context.save()
        rebuildGroceryList()
        syncQueue.enqueue(method: "POST", path: "/meal-plans/generate", in: context)
        rescheduleMealReminders()
    }

    public func regenerateDay(_ dayIndex: Int) {
        let context = mainContext
        let profile = currentProfile()
        let recipes = (try? context.fetch(FetchDescriptor<RecipeRecord>())) ?? []
        let excluded = Set(profile.excludedAllergens.map { $0.lowercased() })
        let dislikedFoods = Set(profile.dislikedFoods)
        let lessOftenFoods = Set(profile.lessOftenFoods)
        let dislikedRecipes = Set(profile.dislikedRecipeIDs)
        let lessOftenRecipes = Set(profile.lessOftenRecipeIDs)

        let safeRecipes = recipes.filter { recipe in
            let dto = recipe.toDTO
            guard Set(recipe.allergens.map { $0.lowercased() }).isDisjoint(with: excluded) else { return false }
            guard !dislikedRecipes.contains(recipe.id) else { return false }
            guard !MealPlanGeneratorService.matchesFoodKeywords(dto, keywords: dislikedFoods) else { return false }
            return true
        }
        let pool = safeRecipes.isEmpty ? recipes : safeRecipes
        let regularPool = pool.filter { recipe in
            !lessOftenRecipes.contains(recipe.id)
                && !MealPlanGeneratorService.matchesFoodKeywords(recipe.toDTO, keywords: lessOftenFoods)
        }
        let preferredPool = regularPool.isEmpty ? pool : regularPool

        let meals = (try? context.fetch(FetchDescriptor<PlannedMealRecord>())) ?? []
        let dayMeals = meals.filter { $0.dayIndex == dayIndex && !$0.isLocked }

        for meal in dayMeals {
            let preferredCandidates = preferredPool.filter { $0.toDTO.mealSlots.contains(meal.slot) && $0.id != meal.recipeID }
            let fallbackCandidates = pool.filter { $0.toDTO.mealSlots.contains(meal.slot) && $0.id != meal.recipeID }
            if let replacement = preferredCandidates.randomElement() ?? fallbackCandidates.randomElement() ?? pool.randomElement() {
                meal.recipeID = replacement.id
                meal.isLeftover = false
                meal.batchGroupID = nil
            }
        }

        recalculatePlanSummary()
        try? context.save()
        rebuildGroceryList()
        syncQueue.enqueue(method: "POST", path: "/meal-plans/active-week/regenerate", in: context)
        rescheduleMealReminders()
    }

    public func swapMeal(_ meal: PlannedMealRecord, with recipe: RecipeRecord) {
        meal.recipeID = recipe.id
        meal.isLeftover = false
        meal.batchGroupID = nil
        rebalanceMealsAfter(dayIndex: meal.dayIndex, changedSlot: meal.slot)
        recalculatePlanSummary()
        try? mainContext.save()
        rebuildGroceryList()
        syncQueue.enqueue(method: "POST", path: "/meal-plans/active-week/swap-meal", in: mainContext)
        rescheduleMealReminders()
    }

    public func updateMealServings(_ meal: PlannedMealRecord, servings: Double) {
        meal.servings = min(max(servings, 0.5), 4.0)
        rebalanceMealsAfter(dayIndex: meal.dayIndex, changedSlot: meal.slot)
        recalculatePlanSummary()
        try? mainContext.save()
        rebuildGroceryList()
        rescheduleMealReminders()
    }

    public func rebalanceMealsAfter(dayIndex: Int, changedSlot: MealSlot) {
        let context = mainContext
        let profile = currentProfile()
        let recipes = (try? context.fetch(FetchDescriptor<RecipeRecord>())) ?? []
        let allMeals = (try? context.fetch(FetchDescriptor<PlannedMealRecord>())) ?? []
        let dayRecords = allMeals
            .filter { $0.dayIndex == dayIndex }
            .sorted { $0.slot.sortOrder < $1.slot.sortOrder }

        let dayDTOs = dayRecords.map {
            GeneratedPlannedMeal(
                dayIndex: $0.dayIndex,
                slot: $0.slot,
                recipeID: $0.recipeID,
                servings: $0.servings,
                isLocked: $0.isLocked,
                isLeftover: $0.isLeftover,
                batchGroupID: $0.batchGroupID
            )
        }

        let rebalanced = MealPlanGeneratorService.rebalanceSubsequentMeals(
            dayMeals: dayDTOs,
            changedSlot: changedSlot,
            catalog: recipes.map(\.toDTO),
            dailyCalorieTarget: profile.dailyCalorieTarget,
            dailyProteinTargetG: profile.dailyProteinTargetG,
            excludedAllergens: Set(profile.excludedAllergens),
            dislikedFoods: Set(profile.dislikedFoods),
            lessOftenFoods: Set(profile.lessOftenFoods),
            dislikedRecipeIDs: Set(profile.dislikedRecipeIDs),
            lessOftenRecipeIDs: Set(profile.lessOftenRecipeIDs)
        )

        let bySlot = Dictionary(uniqueKeysWithValues: rebalanced.map { ($0.slot, $0) })
        var adjustedSlotNames: [String] = []

        for record in dayRecords where record.slot.sortOrder > changedSlot.sortOrder && !record.isLocked {
            guard let updated = bySlot[record.slot] else { continue }
            let recipeChanged = record.recipeID != updated.recipeID
            let servingsChanged = abs(record.servings - updated.servings) > 0.01
            if recipeChanged || servingsChanged {
                record.recipeID = updated.recipeID
                record.servings = updated.servings
                record.isLeftover = updated.isLeftover
                record.batchGroupID = updated.batchGroupID
                adjustedSlotNames.append(record.slot.displayName)
            }
        }

        if adjustedSlotNames.isEmpty {
            lastRebalanceNotice = nil
        } else {
            let slotsText = adjustedSlotNames.joined(separator: " & ")
            lastRebalanceNotice = "Auto-adjusted \(slotsText) to stay close to \(profile.dailyCalorieTarget) kcal · \(Int(profile.dailyProteinTargetG))g protein."
        }
    }

    public func toggleLock(_ meal: PlannedMealRecord) {
        meal.isLocked.toggle()
        try? mainContext.save()
    }

    public func recalculatePlanSummary() {
        let context = mainContext
        let meals = (try? context.fetch(FetchDescriptor<PlannedMealRecord>())) ?? []
        let recipes = (try? context.fetch(FetchDescriptor<RecipeRecord>())) ?? []
        let recipeMap = Dictionary(uniqueKeysWithValues: recipes.map { ($0.id, $0) })

        var totalCost = 0.0
        var totalCal = 0.0
        var totalPro = 0.0

        for meal in meals {
            guard let recipe = recipeMap[meal.recipeID] else { continue }
            totalCost += recipe.estimatedCostPerServingPHP * meal.servings
            totalCal += recipe.caloriesPerServing * meal.servings
            totalPro += recipe.proteinPerServingG * meal.servings
        }

        if let plan = (try? context.fetch(FetchDescriptor<MealPlanRecord>()))?.first {
            let activeDays = Double(max(currentProfile().activePlannedDays.count, 1))
            plan.estimatedWeeklyCostPHP = totalCost
            plan.averageDailyCalories = totalCal / activeDays
            plan.averageDailyProteinG = totalPro / activeDays
            plan.updatedAt = .now
        }
    }

    public func updatePlanningPreferences(plannedDays: Set<Int>, weeklyBudgetPHP: Double) {
        let context = mainContext
        let profile = currentProfile()
        let sanitized = plannedDays.filter { (0...6).contains($0) }.sorted()
        profile.plannedDayIndices = sanitized.isEmpty ? [0, 1, 2, 3, 4, 5, 6] : sanitized
        profile.weeklyBudgetPHP = max(0, weeklyBudgetPHP)
        profile.updatedAt = .now
        try? context.save()
        generateWeeklyPlan(seedOffset: 0)
    }

    public func includeDayInPlan(_ dayIndex: Int) {
        let profile = currentProfile()
        var days = profile.activePlannedDays
        days.insert(dayIndex)
        updatePlanningPreferences(plannedDays: days, weeklyBudgetPHP: profile.weeklyBudgetPHP)
    }

    // MARK: - Food & Recipe Preferences

    public func foodPreference(for food: String) -> FoodPreferenceLevel {
        let key = food.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let profile = currentProfile()
        if profile.dislikedFoods.contains(where: { $0.lowercased() == key }) {
            return .never
        }
        if profile.lessOftenFoods.contains(where: { $0.lowercased() == key }) {
            return .lessOften
        }
        return .normal
    }

    public func setFoodPreference(_ food: String, level: FoodPreferenceLevel) {
        let clean = food.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let key = clean.lowercased()
        let profile = currentProfile()

        profile.dislikedFoods.removeAll { $0.lowercased() == key }
        profile.lessOftenFoods.removeAll { $0.lowercased() == key }

        switch level {
        case .normal:
            break
        case .lessOften:
            profile.lessOftenFoods.append(clean)
        case .never:
            profile.dislikedFoods.append(clean)
        }
        profile.updatedAt = .now
        try? mainContext.save()
    }

    public func recipePreference(for recipeID: String) -> FoodPreferenceLevel {
        let profile = currentProfile()
        if profile.dislikedRecipeIDs.contains(recipeID) {
            return .never
        }
        if profile.lessOftenRecipeIDs.contains(recipeID) {
            return .lessOften
        }
        return .normal
    }

    public func setRecipePreference(_ recipeID: String, level: FoodPreferenceLevel) {
        let profile = currentProfile()
        profile.dislikedRecipeIDs.removeAll { $0 == recipeID }
        profile.lessOftenRecipeIDs.removeAll { $0 == recipeID }

        switch level {
        case .normal:
            break
        case .lessOften:
            profile.lessOftenRecipeIDs.append(recipeID)
        case .never:
            profile.dislikedRecipeIDs.append(recipeID)
        }
        profile.updatedAt = .now
        try? mainContext.save()
    }

    /// Marks a meal's recipe as "Never" or "Show Less Often" and immediately replaces it in the plan
    /// if marked "Never", then rebalances subsequent meals on that day.
    public func applyQuickPreference(_ level: FoodPreferenceLevel, for meal: PlannedMealRecord, recipe: RecipeRecord) {
        setRecipePreference(recipe.id, level: level)

        if level == .never {
            let profile = currentProfile()
            let recipes = (try? mainContext.fetch(FetchDescriptor<RecipeRecord>())) ?? []
            let excluded = Set(profile.excludedAllergens.map { $0.lowercased() })
            let dislikedFoods = Set(profile.dislikedFoods)
            let dislikedRecipes = Set(profile.dislikedRecipeIDs)

            let candidates = recipes.filter { candidate in
                guard candidate.id != recipe.id else { return false }
                guard candidate.toDTO.mealSlots.contains(meal.slot) else { return false }
                guard Set(candidate.allergens.map { $0.lowercased() }).isDisjoint(with: excluded) else { return false }
                guard !dislikedRecipes.contains(candidate.id) else { return false }
                guard !MealPlanGeneratorService.matchesFoodKeywords(candidate.toDTO, keywords: dislikedFoods) else { return false }
                return true
            }

            if let replacement = candidates.first {
                swapMeal(meal, with: replacement)
                lastRebalanceNotice = "Excluded \(recipe.title) and swapped to \(replacement.title)."
            } else {
                lastRebalanceNotice = "Marked \(recipe.title) as Don't Show Again."
            }
        } else if level == .lessOften {
            lastRebalanceNotice = "\(recipe.title) will show up less often in future plans."
        }
    }

    // MARK: - Pantry Management

    public func addOrUpdatePantryItem(
        name: String,
        category: GroceryCategory,
        grams: Double
    ) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }

        let context = mainContext
        let key = GroceryAggregatorService.normalizeKey(clean)
        let existing = ((try? context.fetch(FetchDescriptor<PantryItemRecord>())) ?? [])
            .first { GroceryAggregatorService.normalizeKey($0.name) == key }

        let safeGrams = max(50, grams)
        if let existing {
            existing.availableGrams = max(existing.availableGrams, safeGrams)
            existing.quantityLabel = GroceryAggregatorService.formatGramsOrKg(existing.availableGrams)
            existing.isInStock = true
            existing.updatedAt = .now
        } else {
            let item = PantryItemRecord(
                name: clean,
                category: category,
                availableGrams: safeGrams,
                quantityLabel: GroceryAggregatorService.formatGramsOrKg(safeGrams),
                isInStock: true
            )
            context.insert(item)
        }

        try? context.save()
        rebuildGroceryList()
    }

    public func markGroceryItemInPantry(_ item: GroceryItemRecord) {
        let stockGrams = max(item.requiredGrams, item.netNeededGrams, 250).rounded()
        addOrUpdatePantryItem(
            name: item.name,
            category: item.category,
            grams: stockGrams
        )
        if item.isCustom {
            mainContext.delete(item)
            try? mainContext.save()
        }
    }

    // MARK: - Grocery Aggregation

    public func rebuildGroceryList() {
        let context = mainContext
        let plannedMeals = (try? context.fetch(FetchDescriptor<PlannedMealRecord>())) ?? []
        let recipes = (try? context.fetch(FetchDescriptor<RecipeRecord>())) ?? []
        let pantry = (try? context.fetch(FetchDescriptor<PantryItemRecord>())) ?? []
        let existingItems = (try? context.fetch(FetchDescriptor<GroceryItemRecord>())) ?? []

        let preservedState = Dictionary(
            uniqueKeysWithValues: existingItems.filter { !$0.isCustom }.map {
                (GroceryAggregatorService.normalizeKey($0.name), ($0.isChecked, $0.actualPricePHP))
            }
        )

        for item in existingItems where !item.isCustom {
            context.delete(item)
        }

        let recipeDTOs = Dictionary(uniqueKeysWithValues: recipes.map { ($0.id, $0.toDTO) })
        let plannedDTOs = plannedMeals.map {
            GeneratedPlannedMeal(
                dayIndex: $0.dayIndex,
                slot: $0.slot,
                recipeID: $0.recipeID,
                servings: $0.servings,
                isLocked: $0.isLocked,
                isLeftover: $0.isLeftover,
                batchGroupID: $0.batchGroupID
            )
        }
        let pantryInputs = pantry.filter(\.isInStock).map {
            PantryStockInput(ingredientName: $0.name, availableGrams: $0.availableGrams)
        }

        let aggregated = GroceryAggregatorService.aggregate(
            plannedMeals: plannedDTOs,
            recipesByID: recipeDTOs,
            pantryStock: pantryInputs
        )

        for item in aggregated {
            let key = GroceryAggregatorService.normalizeKey(item.name)
            let prev = preservedState[key]
            let record = GroceryItemRecord(
                name: item.name,
                category: item.category,
                requiredGrams: item.requiredGrams,
                pantryDeductedGrams: item.pantryDeductedGrams,
                netNeededGrams: item.netNeededGrams,
                suggestedPurchaseLabel: item.suggestedPurchaseLabel,
                estimatedPricePHP: item.estimatedPricePHP,
                actualPricePHP: prev?.1,
                isChecked: prev?.0 ?? false,
                isCustom: false,
                usageNote: item.usageNote
            )
            context.insert(record)
        }

        try? context.save()
    }

    // MARK: - Food Logging

    public func togglePlannedMealLog(_ meal: PlannedMealRecord, recipe: RecipeRecord, servings: Double? = nil) {
        if meal.isLoggedToday {
            unlogPlannedMeal(meal)
        } else {
            logPlannedMeal(meal, recipe: recipe, servings: servings)
        }
    }

    public func logPlannedMeal(_ meal: PlannedMealRecord, recipe: RecipeRecord, servings: Double? = nil) {
        let count = servings ?? meal.servings
        let scaled = NutritionCalculator.scaleRecipeNutrition(perServing: recipe.perServing, servings: count)
        let log = FoodLogRecord(
            dateKey: FoodLogRecord.dateKey(),
            title: recipe.title,
            slot: meal.slot,
            recipeID: recipe.id,
            plannedMealID: meal.id,
            servings: count,
            calories: scaled.calories,
            proteinG: scaled.proteinG,
            carbsG: scaled.carbsG,
            fatG: scaled.fatG,
            isEstimate: false
        )
        mainContext.insert(log)
        meal.isLoggedToday = true
        try? mainContext.save()
        syncQueue.enqueue(method: "POST", path: "/food-logs", in: mainContext)
        rescheduleMealReminders()
    }

    public func unlogPlannedMeal(_ meal: PlannedMealRecord) {
        let todayKey = FoodLogRecord.dateKey()
        let logs = (try? mainContext.fetch(FetchDescriptor<FoodLogRecord>())) ?? []
        let todayLogs = logs.filter { $0.dateKey == todayKey }

        var matchingLogs = todayLogs.filter { $0.plannedMealID == meal.id }
        if matchingLogs.isEmpty,
           let legacyMatch = todayLogs
            .filter({ $0.plannedMealID == nil && $0.slotRaw == meal.slotRaw && $0.recipeID == meal.recipeID && !$0.isEstimate })
            .max(by: { $0.loggedAt < $1.loggedAt }) {
            matchingLogs = [legacyMatch]
        }

        for log in matchingLogs {
            let logID = log.id
            mainContext.delete(log)
            syncQueue.enqueue(method: "DELETE", path: "/food-logs/\(logID)", in: mainContext)
        }

        meal.isLoggedToday = false
        try? mainContext.save()
        rescheduleMealReminders()
    }

    public func logQuickFood(
        title: String,
        slot: MealSlot,
        servings: Double,
        calories: Double,
        proteinG: Double,
        carbsG: Double,
        fatG: Double,
        isEstimate: Bool,
        recipeID: String? = nil
    ) {
        let log = FoodLogRecord(
            dateKey: FoodLogRecord.dateKey(),
            title: title,
            slot: slot,
            recipeID: recipeID,
            servings: servings,
            calories: calories,
            proteinG: proteinG,
            carbsG: carbsG,
            fatG: fatG,
            isEstimate: isEstimate
        )
        mainContext.insert(log)
        try? mainContext.save()
        syncQueue.enqueue(method: "POST", path: "/food-logs", in: mainContext)
        rescheduleMealReminders()
    }

    public func deleteFoodLog(_ log: FoodLogRecord) {
        let logID = log.id
        let logDateKey = log.dateKey
        let plannedMealID = log.plannedMealID

        mainContext.delete(log)

        if let plannedMealID, logDateKey == FoodLogRecord.dateKey() {
            let remainingLogs = (try? mainContext.fetch(FetchDescriptor<FoodLogRecord>())) ?? []
            let stillLogged = remainingLogs.contains {
                $0.id != logID && $0.dateKey == logDateKey && $0.plannedMealID == plannedMealID
            }
            if !stillLogged {
                let meals = (try? mainContext.fetch(FetchDescriptor<PlannedMealRecord>())) ?? []
                if let meal = meals.first(where: { $0.id == plannedMealID }) {
                    meal.isLoggedToday = false
                }
            }
        }

        try? mainContext.save()
        syncQueue.enqueue(method: "DELETE", path: "/food-logs/\(logID)", in: mainContext)
        rescheduleMealReminders()
    }

    // MARK: - Eating Reminder Notifications

    public func updateReminderSettings(_ settings: MealReminderSettings) {
        reminderScheduler.saveSettings(settings)
        reminderSummary = settings.summaryLabel
        rescheduleMealReminders()
    }

    public func rescheduleMealReminders() {
        let context = mainContext
        let profile = currentProfile()
        let plannedMeals = (try? context.fetch(FetchDescriptor<PlannedMealRecord>())) ?? []
        let recipes = (try? context.fetch(FetchDescriptor<RecipeRecord>())) ?? []
        let recipeByID = Dictionary(uniqueKeysWithValues: recipes.map { ($0.id, $0) })

        let todayKey = FoodLogRecord.dateKey()
        let todayLogs = ((try? context.fetch(FetchDescriptor<FoodLogRecord>())) ?? [])
            .filter { $0.dateKey == todayKey }
        let consumedProtein = todayLogs.reduce(0.0) { $0 + $1.proteinG }
        let remainingProtein = max(0.0, profile.dailyProteinTargetG - consumedProtein)
        let loggedSlots = Set(todayLogs.map(\.slot))

        let mealInfos: [PlannedMealNotificationInfo] = plannedMeals.compactMap { meal in
            guard let recipe = recipeByID[meal.recipeID] else { return nil }
            let scaled = NutritionCalculator.scaleRecipeNutrition(perServing: recipe.perServing, servings: meal.servings)
            return PlannedMealNotificationInfo(
                dayIndex: meal.dayIndex,
                slot: meal.slot,
                plannedMealID: meal.id,
                recipeID: recipe.id,
                title: recipe.title,
                calories: Int(scaled.calories.rounded()),
                proteinG: Int(scaled.proteinG.rounded()),
                isLoggedToday: meal.isLoggedToday
            )
        }

        let activeDays = profile.activePlannedDays
        let scheduler = reminderScheduler
        Task {
            await scheduler.reschedule(
                plannedMeals: mealInfos,
                plannedDayIndices: activeDays,
                alreadyLoggedSlotsToday: loggedSlots,
                remainingProteinTodayG: remainingProtein
            )
        }
    }

    public func handleNotificationAction(
        actionIdentifier: String,
        title: String,
        body: String,
        userInfo: [String: String]
    ) {
        let slotRaw = userInfo["slot"]
        let slot = slotRaw.flatMap(MealSlot.init(rawValue:))

        switch actionIdentifier {
        case MealReminderIdentifiers.logAction:
            guard userInfo["isTest"] == nil else { return }
            let meals = (try? mainContext.fetch(FetchDescriptor<PlannedMealRecord>())) ?? []
            let recipes = (try? mainContext.fetch(FetchDescriptor<RecipeRecord>())) ?? []
            let todayIndex = Self.currentWeekdayIndex()
            let plannedMealID = userInfo["plannedMealID"]
            let targetMeal = meals.first { meal in
                if let plannedMealID, meal.id == plannedMealID { return true }
                return meal.dayIndex == todayIndex && meal.slot == slot
            }
            if let meal = targetMeal,
               !meal.isLoggedToday,
               let recipe = recipes.first(where: { $0.id == meal.recipeID }) {
                logPlannedMeal(meal, recipe: recipe)
            }

        case MealReminderIdentifiers.snooze15Action:
            let scheduler = reminderScheduler
            Task {
                await scheduler.scheduleSnooze(title: title, body: body, userInfo: userInfo, minutes: 15)
            }

        case MealReminderIdentifiers.swapAction:
            selectedTab = .planner
            pendingSwapSlot = slot

        default:
            selectedTab = .today
        }
    }

    // MARK: - Cookbook & Recipe Import

    @discardableResult
    public func saveImportedDraft(
        _ draft: ParsedRecipeDraft,
        collection: String = "TikTok Recipes",
        addToTodaySlot: MealSlot? = nil
    ) -> RecipeRecord {
        let ingredients = draft.ingredients.map { item in
            RecipeIngredientItem(
                name: item.name,
                amount: item.grams,
                unit: "g",
                localMeasure: item.measureLabel,
                gramsEquivalent: item.grams,
                category: .pantryEssentials,
                estimatedPricePHP: 45
            )
        }
        let steps = draft.steps.enumerated().map { idx, text in
            RecipeStepItem(stepNumber: idx + 1, instruction: text)
        }
        let dto = CatalogRecipeDTO(
            id: "imp-\(UUID().uuidString.prefix(8))",
            title: draft.title,
            subtitle: draft.sourceAttribution,
            mealSlots: [.lunch, .dinner],
            defaultServings: draft.servings,
            prepMinutes: 10,
            cookMinutes: 20,
            perServing: draft.perServingNutrition,
            estimatedCostPerServingPHP: draft.estimatedCostPerServingPHP,
            allergens: [],
            tags: ["Imported"],
            collections: [collection],
            ingredients: ingredients,
            steps: steps,
            sourceType: .imported,
            sourceAttribution: draft.sourceAttribution,
            supportsBatchLeftovers: true
        )

        let record = RecipeRecord(from: dto)
        mainContext.insert(record)

        if let slot = addToTodaySlot {
            let todayIndex = Self.currentWeekdayIndex()
            let meals = (try? mainContext.fetch(FetchDescriptor<PlannedMealRecord>())) ?? []
            if let existing = meals.first(where: { $0.dayIndex == todayIndex && $0.slot == slot }) {
                existing.recipeID = record.id
                existing.isLeftover = false
            } else {
                mainContext.insert(PlannedMealRecord(dayIndex: todayIndex, slot: slot, recipeID: record.id))
            }
            recalculatePlanSummary()
            rebuildGroceryList()
        }

        try? mainContext.save()
        syncQueue.enqueue(method: "POST", path: "/cookbook/recipes", in: mainContext)
        return record
    }

    public func addRecipeToPlan(_ recipe: RecipeRecord, dayIndex: Int, slot: MealSlot) {
        let meals = (try? mainContext.fetch(FetchDescriptor<PlannedMealRecord>())) ?? []
        if let existing = meals.first(where: { $0.dayIndex == dayIndex && $0.slot == slot }) {
            existing.recipeID = recipe.id
            existing.isLeftover = false
            existing.batchGroupID = nil
        } else {
            mainContext.insert(PlannedMealRecord(dayIndex: dayIndex, slot: slot, recipeID: recipe.id))
        }
        rebalanceMealsAfter(dayIndex: dayIndex, changedSlot: slot)
        recalculatePlanSummary()
        try? mainContext.save()
        rebuildGroceryList()
    }

    // MARK: - Helpers

    public static func currentWeekdayIndex(date: Date = .now) -> Int {
        // Calendar weekday: 1 = Sunday, 2 = Monday ... 7 = Saturday -> map to 0 = Mon ... 6 = Sun
        let weekday = Calendar.current.component(.weekday, from: date)
        return (weekday + 5) % 7
    }

    public func exportUserDataSummary() -> String {
        let profile = currentProfile()
        let logs = (try? mainContext.fetch(FetchDescriptor<FoodLogRecord>())) ?? []
        let weights = (try? mainContext.fetch(FetchDescriptor<WeightLogRecord>())) ?? []
        let recipes = (try? mainContext.fetch(FetchDescriptor<RecipeRecord>())) ?? []

        return """
        Takal Data Export (\(Date.now.formatted(date: .abbreviated, time: .shortened)))
        Profile: \(profile.displayName)
        Goal: \(profile.goal.displayName)
        Targets: \(profile.dailyCalorieTarget) kcal/day · \(Int(profile.dailyProteinTargetG))g protein · \(TakalFormatters.php(profile.weeklyBudgetPHP))/week
        Saved Recipes: \(recipes.count)
        Food Logs Recorded: \(logs.count)
        Weight Entries: \(weights.count)
        """
    }

    public func resetAllLocalData() {
        let context = mainContext
        try? context.delete(model: FoodLogRecord.self)
        try? context.delete(model: GroceryItemRecord.self)
        try? context.delete(model: PlannedMealRecord.self)
        try? context.delete(model: MealPlanRecord.self)
        try? context.delete(model: PantryItemRecord.self)
        try? context.delete(model: WeightLogRecord.self)
        try? context.delete(model: PendingSyncMutation.self)
        try? context.delete(model: RecipeRecord.self)
        try? context.delete(model: UserProfileRecord.self)
        try? context.save()
        bootstrapIfNeeded()
    }
}

public enum FoodPreferenceLevel: String, CaseIterable, Identifiable, Sendable {
    case normal = "Normal"
    case lessOften = "Less Often"
    case never = "Never"

    public var id: String { rawValue }
}

public enum RootTab: Hashable, Sendable {
    case today
    case planner
    case log
    case grocery
    case you
}
