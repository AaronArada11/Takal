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
}
