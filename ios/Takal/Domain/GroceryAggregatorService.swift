import Foundation

public struct PantryStockInput: Equatable, Sendable {
    public let ingredientName: String
    public let availableGrams: Double

    public init(ingredientName: String, availableGrams: Double) {
        self.ingredientName = ingredientName
        self.availableGrams = availableGrams
    }
}

public struct AggregatedGroceryItem: Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let category: GroceryCategory
    public let requiredGrams: Double
    public let pantryDeductedGrams: Double
    public let netNeededGrams: Double
    public let suggestedPurchaseLabel: String
    public let estimatedPricePHP: Double
    public let unitLabel: String

    public var neededDisplayLabel: String {
        let neededText = GroceryAggregatorService.formatGramsOrKg(netNeededGrams)
        return "\(neededText) needed · Buy \(suggestedPurchaseLabel)"
    }
}

public enum GroceryAggregatorService {
    /// Aggregates weekly planned meals into a grocery list.
    /// - Deduplicates batch leftovers that reference an already-counted primary cook batch when `deduplicateBatchLeftovers` is true
    ///   (or counts each serving proportionally while merging identical ingredients).
    /// - Deducts available pantry stock.
    /// - Rounds suggested purchase quantities to practical Philippine market/grocery pack sizes.
    public static func aggregate(
        plannedMeals: [GeneratedPlannedMeal],
        recipesByID: [String: CatalogRecipeDTO],
        pantryStock: [PantryStockInput]
    ) -> [AggregatedGroceryItem] {
        struct Accumulator {
            var displayName: String
            var category: GroceryCategory
            var totalGrams: Double
            var totalPricePHP: Double
            var unit: String
        }

        var map: [String: Accumulator] = [:]
        var countedBatchGroups: Set<String> = []

        for meal in plannedMeals {
            guard let recipe = recipesByID[meal.recipeID] else { continue }

            // When a meal is marked as a leftover from an already-cooked batch group whose full batch
            // was already counted, skip double-counting its base batch ingredients.
            if meal.isLeftover, let batchID = meal.batchGroupID, countedBatchGroups.contains(batchID) {
                continue
            }

            let servingScale: Double
            if let batchID = meal.batchGroupID, !meal.isLeftover {
                countedBatchGroups.insert(batchID)
                let batchServingsCount = plannedMeals
                    .filter { $0.batchGroupID == batchID }
                    .reduce(0.0) { $0 + $1.servings }
                servingScale = batchServingsCount / Double(max(recipe.defaultServings, 1))
            } else {
                servingScale = meal.servings / Double(max(recipe.defaultServings, 1))
            }

            for ingredient in recipe.ingredients {
                let key = normalizeKey(ingredient.name)
                let grams = ingredient.gramsEquivalent * servingScale
                let price = ingredient.estimatedPricePHP * servingScale

                if var existing = map[key] {
                    existing.totalGrams += grams
                    existing.totalPricePHP += price
                    map[key] = existing
                } else {
                    map[key] = Accumulator(
                        displayName: ingredient.name,
                        category: ingredient.category,
                        totalGrams: grams,
                        totalPricePHP: price,
                        unit: ingredient.unit
                    )
                }
            }
        }

        let pantryLookup = Dictionary(
            pantryStock.map { (normalizeKey($0.ingredientName), max(0, $0.availableGrams)) },
            uniquingKeysWith: +
        )

        var items: [AggregatedGroceryItem] = []
        for (key, acc) in map {
            let pantryGrams = pantryLookup[key] ?? 0
            let deducted = min(acc.totalGrams, pantryGrams)
            let netGrams = max(0, acc.totalGrams - deducted)
            guard netGrams > 0.5 else { continue }

            let priceRatio = acc.totalGrams > 0 ? (netGrams / acc.totalGrams) : 1.0
            let netPrice = (acc.totalPricePHP * priceRatio).rounded()
            let purchaseLabel = suggestedPurchasePack(grams: netGrams, category: acc.category)

            items.append(
                AggregatedGroceryItem(
                    id: key,
                    name: acc.displayName,
                    category: acc.category,
                    requiredGrams: acc.totalGrams,
                    pantryDeductedGrams: deducted,
                    netNeededGrams: netGrams,
                    suggestedPurchaseLabel: purchaseLabel,
                    estimatedPricePHP: max(5, netPrice),
                    unitLabel: acc.unit
                )
            )
        }

        return items.sorted { lhs, rhs in
            if lhs.category.sortOrder != rhs.category.sortOrder {
                return lhs.category.sortOrder < rhs.category.sortOrder
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    public static func formatGramsOrKg(_ grams: Double) -> String {
        if grams >= 1000 {
            let kg = grams / 1000.0
            if abs(kg.rounded() - kg) < 0.05 {
                return "\(Int(kg.rounded())) kg"
            }
            return "\(kg.formatted(.number.precision(.fractionLength(1)))) kg"
        }
        return "\(Int(grams.rounded())) g"
    }

    public static func suggestedPurchasePack(grams: Double, category: GroceryCategory) -> String {
        switch category {
        case .meatPoultry, .fishSeafood:
            if grams <= 250 { return "250 g" }
            if grams <= 500 { return "500 g" }
            if grams <= 750 { return "750 g" }
            if grams <= 1000 { return "1 kg" }
            let halfKilos = ceil(grams / 500.0) * 0.5
            return "\(halfKilos.formatted(.number.precision(.fractionLength(1)))) kg"
        case .riceGrains:
            if grams <= 500 { return "500 g" }
            if grams <= 1000 { return "1 kg" }
            let kilos = Int(ceil(grams / 1000.0))
            return "\(kilos) kg"
        case .eggsDairy:
            if grams <= 360 { return "6 pcs / 1 pack" }
            if grams <= 720 { return "1 dozen" }
            return "1 tray (18–30 pcs)"
        case .cannedGoods:
            let cans = max(1, Int(ceil(grams / 155.0)))
            return cans == 1 ? "1 can" : "\(cans) cans"
        case .seasoningsCondiments:
            return grams <= 250 ? "1 small bottle" : "1 bottle (500 ml)"
        case .vegetables, .fruits, .pantryEssentials:
            if grams <= 100 { return "100 g / 1 bundle" }
            if grams <= 250 { return "250 g" }
            if grams <= 500 { return "500 g" }
            if grams <= 1000 { return "1 kg" }
            let kilos = Int(ceil(grams / 1000.0))
            return "\(kilos) kg"
        }
    }

    public static func normalizeKey(_ name: String) -> String {
        name
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "  ", with: " ")
    }
}
