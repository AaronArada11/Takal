import XCTest
@testable import Takal

final class MealPlanGeneratorTests: XCTestCase {
    func testAllergenExclusionAndLockedMealPreservation() {
        let locked = LockedMealSlot(
            dayIndex: 0,
            slot: .dinner,
            recipeID: "fil-tinolang-manok",
            servings: 1.5
        )

        let request = MealPlanGenerationRequest(
            dailyCalorieTarget: 2000,
            dailyProteinTargetG: 130,
            weeklyBudgetPHP: 2400,
            excludedAllergens: ["Fish", "Shellfish"],
            lockedMeals: [locked],
            seedOffset: 0
        )

        let result = MealPlanGeneratorService.generateWeek(
            catalog: SeedFilipinoCatalog.recipes,
            request: request
        )

        XCTAssertGreaterThanOrEqual(result.meals.count, 21)

        // Verify locked meal stayed intact
        let day0Dinner = result.meals.first { $0.dayIndex == 0 && $0.slot == .dinner }
        XCTAssertEqual(day0Dinner?.recipeID, "fil-tinolang-manok")
        XCTAssertEqual(day0Dinner?.servings, 1.5)
        XCTAssertEqual(day0Dinner?.isLocked, true)

        // Verify no Fish or Shellfish recipes were scheduled
        let recipeMap = Dictionary(uniqueKeysWithValues: SeedFilipinoCatalog.recipes.map { ($0.id, $0) })
        for meal in result.meals {
            let allergens = Set((recipeMap[meal.recipeID]?.allergens ?? []).map { $0.lowercased() })
            XCTAssertFalse(allergens.contains("fish"), "Fish allergen leaked into meal \(meal.recipeID)")
            XCTAssertFalse(allergens.contains("shellfish"), "Shellfish allergen leaked into meal \(meal.recipeID)")
        }
    }

    func testCustomPlannedDaysMondayToFridayOnly() {
        let weekdays: Set<Int> = [0, 1, 2, 3, 4]
        let request = MealPlanGenerationRequest(
            dailyCalorieTarget: 2000,
            dailyProteinTargetG: 130,
            weeklyBudgetPHP: 1800,
            excludedAllergens: [],
            plannedDayIndices: weekdays,
            seedOffset: 0
        )

        let result = MealPlanGeneratorService.generateWeek(
            catalog: SeedFilipinoCatalog.recipes,
            request: request
        )

        let scheduledDays = Set(result.meals.map(\.dayIndex))
        XCTAssertEqual(scheduledDays, weekdays)
        XCTAssertFalse(scheduledDays.contains(5), "Saturday should not have planned meals")
        XCTAssertFalse(scheduledDays.contains(6), "Sunday should not have planned meals")
        XCTAssertGreaterThan(result.averageDailyCalories, 1000)
    }

    func testRebalanceSubsequentMealsAdjustsLaterMealsAndPreservesEarlierAndLocked() {
        let catalog = SeedFilipinoCatalog.recipes
        let recipeMap = Dictionary(uniqueKeysWithValues: catalog.map { ($0.id, $0) })

        // Start with a heavy 2.5x breakfast + unlocked lunch/dinner + locked merienda
        let dayMeals = [
            GeneratedPlannedMeal(dayIndex: 0, slot: .breakfast, recipeID: "fil-tapsilog", servings: 2.0, isLocked: false, isLeftover: false, batchGroupID: nil),
            GeneratedPlannedMeal(dayIndex: 0, slot: .lunch, recipeID: "fil-pork-sinigang", servings: 2.0, isLocked: false, isLeftover: false, batchGroupID: nil),
            GeneratedPlannedMeal(dayIndex: 0, slot: .dinner, recipeID: "fil-chicken-adobo", servings: 2.0, isLocked: false, isLeftover: false, batchGroupID: nil),
            GeneratedPlannedMeal(dayIndex: 0, slot: .merienda, recipeID: "fil-saba-peanut-butter", servings: 1.0, isLocked: true, isLeftover: false, batchGroupID: nil)
        ]

        let targetCal = 2000
        let targetPro = 135.0

        func totals(for meals: [GeneratedPlannedMeal]) -> (cal: Double, pro: Double) {
            meals.reduce((0.0, 0.0)) { acc, meal in
                guard let r = recipeMap[meal.recipeID] else { return acc }
                return (acc.0 + r.perServing.calories * meal.servings, acc.1 + r.perServing.proteinG * meal.servings)
            }
        }

        let before = totals(for: dayMeals)
        let rebalanced = MealPlanGeneratorService.rebalanceSubsequentMeals(
            dayMeals: dayMeals,
            changedSlot: .breakfast,
            catalog: catalog,
            dailyCalorieTarget: targetCal,
            dailyProteinTargetG: targetPro,
            excludedAllergens: []
        )
        let after = totals(for: rebalanced)

        // Breakfast (changed meal) and Merienda (locked meal) must remain untouched
        XCTAssertEqual(rebalanced.first { $0.slot == .breakfast }?.recipeID, "fil-tapsilog")
        XCTAssertEqual(rebalanced.first { $0.slot == .breakfast }?.servings, 2.0)
        XCTAssertEqual(rebalanced.first { $0.slot == .merienda }?.recipeID, "fil-saba-peanut-butter")
        XCTAssertEqual(rebalanced.first { $0.slot == .merienda }?.isLocked, true)

        // Day totals after rebalancing should be significantly closer to targets than before
        let beforeErr = abs(before.cal - Double(targetCal)) / Double(targetCal) + abs(before.pro - targetPro) / targetPro
        let afterErr = abs(after.cal - Double(targetCal)) / Double(targetCal) + abs(after.pro - targetPro) / targetPro
        XCTAssertLessThan(afterErr, beforeErr)
    }

    func testDislikedFoodsAndLessOftenPreferencesAreRespected() {
        let catalog = SeedFilipinoCatalog.recipes
        let recipeMap = Dictionary(uniqueKeysWithValues: catalog.map { ($0.id, $0) })

        let request = MealPlanGenerationRequest(
            dailyCalorieTarget: 2000,
            dailyProteinTargetG: 130,
            weeklyBudgetPHP: 2500,
            excludedAllergens: [],
            dislikedFoods: ["Pork", "Fish"],
            lessOftenFoods: ["Tofu"],
            dislikedRecipeIDs: ["fil-chicken-adobo"],
            lessOftenRecipeIDs: ["fil-tapsilog"],
            seedOffset: 0
        )

        let result = MealPlanGeneratorService.generateWeek(catalog: catalog, request: request)
        XCTAssertFalse(result.meals.isEmpty)

        for meal in result.meals {
            XCTAssertNotEqual(meal.recipeID, "fil-chicken-adobo", "Explicitly excluded recipe should never appear")
            if let recipe = recipeMap[meal.recipeID] {
                XCTAssertFalse(
                    MealPlanGeneratorService.matchesFoodKeywords(recipe, keywords: ["Pork", "Fish"]),
                    "Disliked food leaked into \(recipe.title)"
                )
            }
        }

        // Less-often recipe should be avoided when plenty of regular alternatives exist
        let tapsilogCount = result.meals.filter { $0.recipeID == "fil-tapsilog" }.count
        XCTAssertEqual(tapsilogCount, 0)
    }
}
