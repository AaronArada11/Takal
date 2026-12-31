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
    public let usedInRecipes: [String]

    public init(
        id: String,
        name: String,
        category: GroceryCategory,
        requiredGrams: Double,
        pantryDeductedGrams: Double,
        netNeededGrams: Double,
        suggestedPurchaseLabel: String,
        estimatedPricePHP: Double,
        unitLabel: String,
        usedInRecipes: [String] = []
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.requiredGrams = requiredGrams
        self.pantryDeductedGrams = pantryDeductedGrams
        self.netNeededGrams = netNeededGrams
        self.suggestedPurchaseLabel = suggestedPurchaseLabel
        self.estimatedPricePHP = estimatedPricePHP
        self.unitLabel = unitLabel
        self.usedInRecipes = usedInRecipes
    }

    public var neededDisplayLabel: String {
        let neededText = GroceryAggregatorService.formatGramsOrKg(netNeededGrams)
        return "\(neededText) needed · Buy \(suggestedPurchaseLabel)"
    }

    public var usageNote: String? {
        GroceryAggregatorService.formatUsageNote(recipes: usedInRecipes)
    }
}

public enum GroceryAggregatorService {
    private struct CanonicalIngredient: Sendable {
        let key: String
        let displayName: String
        let category: GroceryCategory?
    }

    private static let canonicalCatalog: [String: CanonicalIngredient] = {
        let entries: [(aliases: [String], key: String, displayName: String, category: GroceryCategory?)] = [
            (["onion", "onions", "red onion", "red onions", "white onion", "white onions", "yellow onion", "yellow onions", "sibuyas"], "onion", "Onion (Sibuyas)", .vegetables),
            (["scallion", "scallions", "spring onion", "spring onions", "green onion", "green onions", "sibuyas dahon"], "scallions", "Scallions (Spring Onion)", .vegetables),
            (["garlic", "bawang", "garlic cloves"], "garlic", "Garlic (Bawang)", .vegetables),
            (["ginger", "luya"], "ginger", "Ginger (Luya)", .vegetables),
            (["tomato", "tomatoes", "kamatis"], "tomatoes", "Tomatoes (Kamatis)", .vegetables),
            (["calamansi", "kalamansi", "calamansi juice"], "calamansi", "Calamansi", .vegetables),
            (["sitaw", "string bean", "string beans", "yardlong bean", "yardlong beans"], "sitaw", "String Beans (Sitaw)", .vegetables),
            (["labanos", "radish", "white radish", "daikon"], "labanos", "Radish (Labanos)", .vegetables),
            (["kalabasa", "squash", "kabocha"], "kalabasa", "Squash (Kalabasa)", .vegetables),
            (["talong", "eggplant", "eggplants"], "eggplant", "Eggplant (Talong)", .vegetables),
            (["okra"], "okra", "Okra", .vegetables),
            (["kangkong", "water spinach"], "kangkong", "Kangkong (Water Spinach)", .vegetables),
            (["pechay", "bok choy"], "pechay", "Pechay (Bok Choy)", .vegetables),
            (["malunggay", "malunggay leaves", "moringa", "moringa leaves"], "malunggay", "Malunggay Leaves", .vegetables),
            (["cucumber", "pipino"], "cucumber", "Cucumber (Pipino)", .vegetables),
            (["white rice", "rice", "bigas"], "white rice", "White Rice", .riceGrains),
            (["glutinous rice", "malagkit", "sticky rice"], "glutinous rice", "Glutinous Rice (Malagkit)", .riceGrains),
            (["soy sauce", "toyo"], "soy sauce", "Soy Sauce (Toyo)", .seasoningsCondiments),
            (["vinegar", "cane vinegar", "suka", "white vinegar"], "vinegar", "Cane Vinegar (Suka)", .seasoningsCondiments),
            (["cooking oil", "vegetable oil", "oil", "mantika"], "cooking oil", "Cooking Oil", .pantryEssentials),
            (["chicken egg", "chicken eggs", "egg", "eggs", "itlog"], "chicken eggs", "Chicken Eggs", .eggsDairy),
            (["chicken thigh", "chicken thighs"], "chicken thigh", "Chicken Thigh", .meatPoultry),
            (["chicken breast", "chicken breasts", "chicken breast fillet", "chicken breast fillets"], "chicken breast", "Chicken Breast", .meatPoultry),
            (["pork shoulder", "lean pork shoulder", "kasim"], "pork shoulder", "Pork Shoulder (Kasim)", .meatPoultry),
            (["bangus", "milkfish"], "bangus", "Bangus (Milkfish)", .fishSeafood),
            (["firm tofu", "tofu", "tokwa"], "tofu", "Firm Tofu (Tokwa)", .pantryEssentials),
            (["mung bean", "mung beans", "munggo", "monggo"], "mung beans", "Mung Beans (Munggo)", .pantryEssentials),
            (["shrimp paste", "bagoong", "bagoong alamang"], "shrimp paste", "Shrimp Paste (Bagoong Alamang)", .seasoningsCondiments),
        ]

        var table: [String: CanonicalIngredient] = [:]
        for entry in entries {
            let canonical = CanonicalIngredient(
                key: entry.key,
                displayName: entry.displayName,
                category: entry.category
            )
            for alias in entry.aliases {
                table[alias] = canonical
            }
        }
        return table
    }()

    /// Aggregates weekly planned meals into a grocery list.
    /// - Splits compound ingredients (e.g. "Red Onion & Calamansi", "Kalabasa, Sitaw, Okra & Talong")
    ///   and merges duplicate/synonym variants deterministically.
    /// - Tracks which recipes each grocery item is for.
    /// - Deduplicates batch leftovers that reference an already-counted primary cook batch.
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
            var usedInRecipes: [String]
        }

        var map: [String: Accumulator] = [:]
        var countedBatchGroups: Set<String> = []

        let orderedMeals = plannedMeals.sorted { lhs, rhs in
            if lhs.dayIndex != rhs.dayIndex { return lhs.dayIndex < rhs.dayIndex }
            return lhs.slot.sortOrder < rhs.slot.sortOrder
        }

        for meal in orderedMeals {
            guard let recipe = recipesByID[meal.recipeID] else { continue }

            // When a meal is marked as a leftover from an already-cooked batch group whose full batch
            // was already counted, skip double-counting its base batch ingredients.
            if meal.isLeftover, let batchID = meal.batchGroupID, countedBatchGroups.contains(batchID) {
                continue
            }

            let servingScale: Double
            if let batchID = meal.batchGroupID, !meal.isLeftover {
                countedBatchGroups.insert(batchID)
                let batchServingsCount = orderedMeals
                    .filter { $0.batchGroupID == batchID }
                    .reduce(0.0) { $0 + $1.servings }
                servingScale = batchServingsCount / Double(max(recipe.defaultServings, 1))
            } else {
                servingScale = meal.servings / Double(max(recipe.defaultServings, 1))
            }

            for ingredient in recipe.ingredients {
                let components = splitCompoundIngredient(ingredient.name)
                let splitCount = Double(max(components.count, 1))
                let gramsPerComponent = (ingredient.gramsEquivalent * servingScale) / splitCount
                let pricePerComponent = (ingredient.estimatedPricePHP * servingScale) / splitCount

                for rawComponent in components {
                    let canonical = canonicalizeIngredient(rawComponent, fallbackCategory: ingredient.category)
                    let key = canonical.key

                    if var existing = map[key] {
                        existing.totalGrams += gramsPerComponent
                        existing.totalPricePHP += pricePerComponent
                        if !existing.usedInRecipes.contains(recipe.title) {
                            existing.usedInRecipes.append(recipe.title)
                        }
                        map[key] = existing
                    } else {
                        map[key] = Accumulator(
                            displayName: canonical.displayName,
                            category: canonical.category ?? ingredient.category,
                            totalGrams: gramsPerComponent,
                            totalPricePHP: pricePerComponent,
                            unit: ingredient.unit,
                            usedInRecipes: [recipe.title]
                        )
                    }
                }
            }
        }

        // Build mutable pantry pool so shared staples (e.g. "White Rice") deduct accurately across
        // multiple recipe variants (e.g. "White Rice (uncooked)" & "White Rice (for Sinangag)")
        var pantryPool: [(key: String, aliases: [String], remainingGrams: Double)] = []
        var consolidatedPantry: [String: (aliases: Set<String>, grams: Double)] = [:]
        for stock in pantryStock where stock.availableGrams > 0 {
            let canonical = canonicalizeIngredient(stock.ingredientName, fallbackCategory: .pantryEssentials)
            let rawAliases = extractAliases(from: normalizeKey(stock.ingredientName))
            let canonicalAliases = extractAliases(from: normalizeKey(canonical.displayName))
            var allAliases = Set(rawAliases + canonicalAliases + [canonical.key])
            if let existing = consolidatedPantry[canonical.key] {
                allAliases.formUnion(existing.aliases)
                consolidatedPantry[canonical.key] = (aliases: allAliases, grams: existing.grams + stock.availableGrams)
            } else {
                consolidatedPantry[canonical.key] = (aliases: allAliases, grams: stock.availableGrams)
            }
        }
        for (key, entry) in consolidatedPantry.sorted(by: { $0.key < $1.key }) {
            pantryPool.append((key: key, aliases: Array(entry.aliases).sorted(), remainingGrams: entry.grams))
        }

        var items: [AggregatedGroceryItem] = []
        for (key, acc) in map.sorted(by: { $0.key < $1.key }) {
            let itemAliases = Array(Set(extractAliases(from: normalizeKey(acc.displayName)) + [key]))
            var deducted = 0.0

            // 1. Exact canonical key match first
            if let exactIdx = pantryPool.firstIndex(where: { $0.key == key && $0.remainingGrams > 0 }) {
                let used = min(acc.totalGrams, pantryPool[exactIdx].remainingGrams)
                deducted += used
                pantryPool[exactIdx].remainingGrams -= used
            }

            // 2. Smart alias / Filipino-English / parenthetical match if still needed
            if acc.totalGrams - deducted > 0.5 {
                for idx in pantryPool.indices where pantryPool[idx].remainingGrams > 0 && pantryPool[idx].key != key {
                    if aliasesMatch(itemAliases: itemAliases, pantryAliases: pantryPool[idx].aliases) {
                        let remainingNeed = acc.totalGrams - deducted
                        let used = min(remainingNeed, pantryPool[idx].remainingGrams)
                        deducted += used
                        pantryPool[idx].remainingGrams -= used
                        if acc.totalGrams - deducted <= 0.5 {
                            break
                        }
                    }
                }
            }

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
                    unitLabel: acc.unit,
                    usedInRecipes: acc.usedInRecipes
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

    public static func formatUsageNote(recipes: [String]) -> String? {
        guard !recipes.isEmpty else { return nil }
        if recipes.count <= 3 {
            return "For \(recipes.joined(separator: ", "))"
        }
        let shown = recipes.prefix(3).joined(separator: ", ")
        return "For \(shown) +\(recipes.count - 3) more"
    }

    /// Splits compound ingredient names (outside parentheses) into atomic ingredients.
    /// Examples:
    /// - "Kalabasa, Sitaw, Okra & Talong" -> ["Kalabasa", "Sitaw", "Okra", "Talong"]
    /// - "Sitaw & Labanos Mix" -> ["Sitaw", "Labanos"]
    /// - "Chicken Thigh & Breast" -> ["Chicken Thigh", "Chicken Breast"]
    /// - "Glutinous & White Rice Mix" -> ["Glutinous Rice", "White Rice"]
    /// - "Bangus (Milkfish, sliced)" -> ["Bangus (Milkfish, sliced)"] (parenthetical preserved)
    internal static func splitCompoundIngredient(_ rawName: String) -> [String] {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        // Split on top-level "," or "&" or " and " outside parentheses
        var parts: [String] = []
        var current = ""
        var parenDepth = 0
        let chars = Array(trimmed)
        var i = 0

        while i < chars.count {
            let ch = chars[i]
            if ch == "(" {
                parenDepth += 1
                current.append(ch)
                i += 1
            } else if ch == ")" {
                parenDepth = max(0, parenDepth - 1)
                current.append(ch)
                i += 1
            } else if parenDepth == 0 && (ch == "," || ch == "&") {
                let piece = current.trimmingCharacters(in: .whitespacesAndNewlines)
                if !piece.isEmpty { parts.append(piece) }
                current = ""
                i += 1
            } else if parenDepth == 0 && ch == " " {
                // Check for " and " (case-insensitive)
                if i + 5 <= chars.count {
                    let slice = String(chars[i..<(i + 5)]).lowercased()
                    if slice == " and " {
                        let piece = current.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !piece.isEmpty { parts.append(piece) }
                        current = ""
                        i += 5
                        continue
                    }
                }
                current.append(ch)
                i += 1
            } else {
                current.append(ch)
                i += 1
            }
        }
        let tail = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !tail.isEmpty { parts.append(tail) }

        guard parts.count > 1 else { return [trimmed] }

        // Strip trailing " mix" on the final component when splitting a combo (e.g. "Sitaw & Labanos Mix")
        if var last = parts.last {
            if last.lowercased().hasSuffix(" mix") {
                last = String(last.dropLast(4)).trimmingCharacters(in: .whitespacesAndNewlines)
                parts[parts.count - 1] = last
            }
        }

        // Propagate shared prefix or suffix modifiers for 2-part compounds like:
        // "Chicken Thigh & Breast" -> ["Chicken Thigh", "Chicken Breast"]
        // "Glutinous & White Rice" -> ["Glutinous Rice", "White Rice"]
        if parts.count == 2 {
            let firstWords = parts[0].split(separator: " ").map(String.init)
            let secondWords = parts[1].split(separator: " ").map(String.init)

            let sharedPrefixes: Set<String> = ["chicken", "pork", "beef", "lean"]
            if firstWords.count >= 2, secondWords.count == 1,
               sharedPrefixes.contains(firstWords[0].lowercased()) {
                parts[1] = "\(firstWords[0]) \(parts[1])"
            }

            let sharedSuffixes: Set<String> = ["rice", "oil", "sauce", "vinegar", "beans", "leaves", "onion", "onions", "pepper", "peppers"]
            if firstWords.count == 1, secondWords.count >= 2,
               let suffix = secondWords.last,
               sharedSuffixes.contains(suffix.lowercased()) {
                parts[0] = "\(parts[0]) \(suffix)"
            }
        }

        let cleaned = parts.filter { !$0.isEmpty }
        return cleaned.isEmpty ? [trimmed] : cleaned
    }

    private static func canonicalizeIngredient(
        _ rawName: String,
        fallbackCategory: GroceryCategory
    ) -> CanonicalIngredient {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = normalizeKey(trimmed)
        let aliases = extractAliases(from: normalized)

        // 1. Direct lookup across extracted aliases (base name + non-qualifier parentheticals)
        for alias in aliases {
            if let hit = canonicalCatalog[alias] {
                return hit
            }
            let singular = singularizeSimple(alias)
            if let hit = canonicalCatalog[singular] {
                return hit
            }
        }

        // 2. Fallback: strip preparation-only parentheticals from display name & normalize key
        let cleanDisplay = stripPreparationParentheticals(from: trimmed)
        let fallbackKey = singularizeSimple(normalizeKey(cleanDisplay))
        return CanonicalIngredient(
            key: fallbackKey.isEmpty ? normalized : fallbackKey,
            displayName: cleanDisplay.isEmpty ? trimmed : cleanDisplay,
            category: fallbackCategory
        )
    }

    private static let preparationQualifiers: Set<String> = [
        "uncooked", "cooked", "boiled", "skinless", "boneless", "shredded",
        "sliced", "thinly sliced", "sliced into rings", "diced", "minced",
        "chopped", "crushed", "peeled", "fresh", "for sinangag", "fillet"
    ]

    private static func stripPreparationParentheticals(from text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"\s*\(([^)]+)\)"#) else {
            return text
        }
        var result = text
        let matches = regex.matches(in: result, range: NSRange(result.startIndex..<result.endIndex, in: result))
        for match in matches.reversed() where match.numberOfRanges > 1 {
            guard let innerRange = Range(match.range(at: 1), in: result),
                  let fullRange = Range(match.range(at: 0), in: result) else { continue }
            let inner = normalizeKey(String(result[innerRange]))
            if preparationQualifiers.contains(inner) {
                result.removeSubrange(fullRange)
            }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func singularizeSimple(_ phrase: String) -> String {
        let words = phrase.split(separator: " ").map(String.init)
        guard let last = words.last, last.count > 3 else { return phrase }
        let singularLast: String
        if last.hasSuffix("oes") && last.count > 4 {
            singularLast = String(last.dropLast(2))
        } else if last.hasSuffix("ies") && last.count > 4 {
            singularLast = String(last.dropLast(3)) + "y"
        } else if last.hasSuffix("s") && !last.hasSuffix("ss") && !last.hasSuffix("us") && !last.hasSuffix("is") {
            singularLast = String(last.dropLast())
        } else {
            return phrase
        }
        var updated = words
        updated[updated.count - 1] = singularLast
        return updated.joined(separator: " ")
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

    /// Extracts base name + parenthetical aliases (e.g. "Soy Sauce (Toyo)" -> ["soy sauce", "toyo"]).
    internal static func extractAliases(from normalized: String) -> [String] {
        var aliases: [String] = []
        let trimmed = normalizeKey(normalized)
        if !trimmed.isEmpty {
            aliases.append(trimmed)
        }

        // Extract text inside parentheses as separate alias
        if let regex = try? NSRegularExpression(pattern: #"\(([^)]+)\)"#) {
            let range = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
            let matches = regex.matches(in: trimmed, range: range)
            for match in matches where match.numberOfRanges > 1 {
                if let innerRange = Range(match.range(at: 1), in: trimmed) {
                    let inner = normalizeKey(String(trimmed[innerRange]))
                    // Skip preparation-only qualifiers like "uncooked", "skinless", "sliced"
                    if !inner.isEmpty && !preparationQualifiers.contains(inner) && !aliases.contains(inner) {
                        aliases.append(inner)
                    }
                }
            }
            let stripped = normalizeKey(regex.stringByReplacingMatches(in: trimmed, range: range, withTemplate: ""))
            if !stripped.isEmpty && !aliases.contains(stripped) {
                aliases.append(stripped)
            }
        }
        return aliases
    }

    private static func aliasesMatch(itemAliases: [String], pantryAliases: [String]) -> Bool {
        for itemAlias in itemAliases {
            for pantryAlias in pantryAliases {
                if itemAlias == pantryAlias {
                    return true
                }
                // Match clean whole-word containment (e.g. pantry "eggs" matches "chicken eggs",
                // pantry "rice" matches "white rice", pantry "garlic" matches "garlic")
                guard pantryAlias.count >= 3 else { continue }
                let escaped = NSRegularExpression.escapedPattern(for: pantryAlias)
                let pattern = #"\b"# + escaped + #"\b"#
                if itemAlias.range(of: pattern, options: .regularExpression) != nil {
                    return true
                }
                // Reverse containment for singular/shorter grocery item names (e.g. pantry "white rice (uncooked)" vs grocery "white rice")
                if itemAlias.count >= 4 {
                    let itemEscaped = NSRegularExpression.escapedPattern(for: itemAlias)
                    let reversePattern = #"\b"# + itemEscaped + #"\b"#
                    if pantryAlias.range(of: reversePattern, options: .regularExpression) != nil {
                        return true
                    }
                }
            }
        }
        return false
    }
}
