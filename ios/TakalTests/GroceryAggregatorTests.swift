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

    func testSmartPantryAliasMatchingRemovesCoveredItemsFromGroceryList() {
        let adobo = SeedFilipinoCatalog.recipes.first { $0.id == "fil-chicken-adobo" }!
        let recipesByID = [adobo.id: adobo]

        let meals = [
            GeneratedPlannedMeal(
                dayIndex: 0,
                slot: .dinner,
                recipeID: adobo.id,
                servings: 2.0,
                isLocked: false,
                isLeftover: false,
                batchGroupID: nil
            )
        ]

        // User logs casual Filipino/English names in Pantry: "Toyo", "Garlic", "Rice"
        let pantry = [
            PantryStockInput(ingredientName: "Toyo", availableGrams: 500),
            PantryStockInput(ingredientName: "Garlic", availableGrams: 200),
            PantryStockInput(ingredientName: "Rice", availableGrams: 1000)
        ]

        let aggregated = GroceryAggregatorService.aggregate(
            plannedMeals: meals,
            recipesByID: recipesByID,
            pantryStock: pantry
        )

        // Soy Sauce (Toyo), Garlic (Bawang), and White Rice (uncooked) should all be auto-removed!
        XCTAssertFalse(aggregated.contains { $0.name.localizedCaseInsensitiveContains("Soy Sauce") })
        XCTAssertFalse(aggregated.contains { $0.name.localizedCaseInsensitiveContains("Garlic") })
        XCTAssertFalse(aggregated.contains { $0.name.localizedCaseInsensitiveContains("White Rice") })

        // Chicken Thigh and Cane Vinegar were not in pantry so they remain on the list
        XCTAssertTrue(aggregated.contains { $0.name.localizedCaseInsensitiveContains("Chicken Thigh") })
        XCTAssertTrue(aggregated.contains { $0.name.localizedCaseInsensitiveContains("Vinegar") })
    }

    func testCompoundSplittingDeduplicationAndUsageNotes() {
        let recipesByID = Dictionary(uniqueKeysWithValues: SeedFilipinoCatalog.recipes.map { ($0.id, $0) })

        let meals = [
            GeneratedPlannedMeal(dayIndex: 0, slot: .breakfast, recipeID: "fil-tuna-pandesal", servings: 2, isLocked: false, isLeftover: false, batchGroupID: nil),
            GeneratedPlannedMeal(dayIndex: 0, slot: .lunch, recipeID: "fil-tokwat-baboy", servings: 3, isLocked: false, isLeftover: false, batchGroupID: nil),
            GeneratedPlannedMeal(dayIndex: 0, slot: .dinner, recipeID: "fil-ginisang-munggo", servings: 4, isLocked: false, isLeftover: false, batchGroupID: nil),
            GeneratedPlannedMeal(dayIndex: 1, slot: .lunch, recipeID: "fil-sinigang-baboy", servings: 4, isLocked: false, isLeftover: false, batchGroupID: nil),
            GeneratedPlannedMeal(dayIndex: 1, slot: .dinner, recipeID: "fil-pinakbet", servings: 4, isLocked: false, isLeftover: false, batchGroupID: nil),
            GeneratedPlannedMeal(dayIndex: 2, slot: .breakfast, recipeID: "fil-tortang-talong", servings: 2, isLocked: false, isLeftover: false, batchGroupID: nil),
            GeneratedPlannedMeal(dayIndex: 2, slot: .dinner, recipeID: "fil-arroz-caldo", servings: 4, isLocked: false, isLeftover: false, batchGroupID: nil),
            GeneratedPlannedMeal(dayIndex: 3, slot: .lunch, recipeID: "fil-tinolang-manok", servings: 4, isLocked: false, isLeftover: false, batchGroupID: nil)
        ]

        // Pantry has Garlic (Bawang) — should deduct ONLY garlic, not tomatoes/onion/ginger
        let pantry = [
            PantryStockInput(ingredientName: "Garlic (Bawang)", availableGrams: 200)
        ]

        let aggregated = GroceryAggregatorService.aggregate(
            plannedMeals: meals,
            recipesByID: recipesByID,
            pantryStock: pantry
        )

        // Zero compound names should remain
        XCTAssertFalse(aggregated.contains { $0.name.contains("&") })

        // Onion compiled from Tuna Pandesal, Tokwa't Baboy, and Ginisang Munggo into ONE entry
        let onions = aggregated.filter { $0.name == "Onion (Sibuyas)" }
        XCTAssertEqual(onions.count, 1)
        XCTAssertEqual(onions.first?.usedInRecipes, ["Tuna Pandesal", "Tokwa't Baboy", "Ginisang Munggo"])
        XCTAssertEqual(onions.first?.usageNote, "For Tuna Pandesal, Tokwa't Baboy, Ginisang Munggo")

        // Sitaw compiled from Sinigang na Baboy and Pinakbet into ONE entry
        let sitaw = aggregated.filter { $0.name == "String Beans (Sitaw)" }
        XCTAssertEqual(sitaw.count, 1)
        XCTAssertEqual(sitaw.first?.usedInRecipes, ["Sinigang na Baboy", "Pinakbet"])
        XCTAssertEqual(sitaw.first?.usageNote, "For Sinigang na Baboy, Pinakbet")

        // Eggplant compiled from Pinakbet (Talong) and Tortang Talong (Eggplant (Talong))
        let eggplant = aggregated.filter { $0.name == "Eggplant (Talong)" }
        XCTAssertEqual(eggplant.count, 1)
        XCTAssertEqual(eggplant.first?.usedInRecipes, ["Pinakbet", "Tortang Talong"])

        // Pork Shoulder compiled from Tokwa't Baboy (Lean Pork Shoulder) and Sinigang na Baboy (Pork Shoulder (Kasim))
        let pork = aggregated.filter { $0.name == "Pork Shoulder (Kasim)" }
        XCTAssertEqual(pork.count, 1)
        XCTAssertEqual(pork.first?.usedInRecipes, ["Tokwa't Baboy", "Sinigang na Baboy"])

        // Eggs compiled from Tortang Talong (Chicken Eggs) and Arroz Caldo (Chicken Eggs (boiled))
        let eggs = aggregated.filter { $0.name == "Chicken Eggs" }
        XCTAssertEqual(eggs.count, 1)
        XCTAssertEqual(eggs.first?.usedInRecipes, ["Tortang Talong", "Arroz Caldo"])

        // Calamansi compiled from Tuna Pandesal and Arroz Caldo
        let calamansi = aggregated.filter { $0.name == "Calamansi" }
        XCTAssertEqual(calamansi.count, 1)
        XCTAssertEqual(calamansi.first?.usedInRecipes, ["Tuna Pandesal", "Arroz Caldo"])

        // Chicken Thigh & Breast split cleanly and Breast merged with Arroz Caldo
        let chickenBreast = aggregated.filter { $0.name == "Chicken Breast" }
        XCTAssertEqual(chickenBreast.count, 1)
        XCTAssertEqual(chickenBreast.first?.usedInRecipes, ["Arroz Caldo", "Tinolang Manok"])

        // Glutinous & White Rice Mix split cleanly: Glutinous Rice separate, White Rice merged
        XCTAssertTrue(aggregated.contains { $0.name == "Glutinous Rice (Malagkit)" })
        let whiteRice = aggregated.filter { $0.name == "White Rice" }
        XCTAssertEqual(whiteRice.count, 1)
        XCTAssertEqual(whiteRice.first?.usageNote, "For Ginisang Munggo, Sinigang na Baboy, Pinakbet +3 more")

        // Parenthetical alternative preserved without splitting
        XCTAssertTrue(aggregated.contains { $0.name == "Green Papaya (or Sayote)" })

        // Garlic deducted cleanly from pantry without wiping out Tomatoes or Onion
        XCTAssertFalse(aggregated.contains { $0.name == "Garlic (Bawang)" })
        XCTAssertTrue(aggregated.contains { $0.name == "Tomatoes (Kamatis)" })
    }
}
