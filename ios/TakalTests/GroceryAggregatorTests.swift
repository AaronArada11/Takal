import XCTest
@testable import Takal

final class GroceryAggregatorTests: XCTestCase {
    func testLeftoverDeduplicationAndPantryDeduction() {
        let adobo = SeedFilipinoCatalog.recipes.first { $0.id == "fil-chicken-adobo" }!
        let recipesByID = [adobo.id: adobo]

        // 1 batch cook for Dinner (1 serving) + 1 leftover Lunch (1 serving) in same batch group = 2 servings total (half of 4-serving recipe)
        let meals = [
            GeneratedPlannedMeal(
                dayIndex: 0,
                slot: .dinner,
                recipeID: adobo.id,
                servings: 1.0,
                isLocked: false,
                isLeftover: false,
                batchGroupID: "batch-adobo-1"
            ),
            GeneratedPlannedMeal(
                dayIndex: 1,
                slot: .lunch,
                recipeID: adobo.id,
                servings: 1.0,
                isLocked: false,
                isLeftover: true,
                batchGroupID: "batch-adobo-1"
            )
        ]

        // Pantry has 100g of White Rice (uncooked) (recipe needs 240 * 0.5 = 120g -> net 20g)
        let pantry = [
            PantryStockInput(ingredientName: "White Rice (uncooked)", availableGrams: 100)
        ]

        let aggregated = GroceryAggregatorService.aggregate(
            plannedMeals: meals,
            recipesByID: recipesByID,
            pantryStock: pantry
        )

        let chicken = aggregated.first { $0.name.contains("Chicken Thigh") }
        XCTAssertNotNil(chicken)
        // 600g * (2/4) = 300g, NOT 600g (proves leftover was not double-counted)
        XCTAssertEqual(chicken?.requiredGrams ?? 0, 300, accuracy: 0.1)
        XCTAssertEqual(chicken?.suggestedPurchaseLabel, "500 g")

        let rice = aggregated.first { $0.name.contains("White Rice") }
        XCTAssertNotNil(rice)
        XCTAssertEqual(rice?.requiredGrams ?? 0, 120, accuracy: 0.1)
        XCTAssertEqual(rice?.pantryDeductedGrams ?? 0, 100, accuracy: 0.1)
        XCTAssertEqual(rice?.netNeededGrams ?? 0, 20, accuracy: 0.1)
    }

    func testSuggestedPurchaseRounding() {
        XCTAssertEqual(GroceryAggregatorService.suggestedPurchasePack(grams: 850, category: .meatPoultry), "1 kg")
        XCTAssertEqual(GroceryAggregatorService.formatGramsOrKg(850), "850 g")
        XCTAssertEqual(GroceryAggregatorService.suggestedPurchasePack(grams: 310, category: .cannedGoods), "2 cans")
    }
}
