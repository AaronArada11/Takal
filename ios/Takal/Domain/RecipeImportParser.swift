import Foundation

public struct ParsedImportIngredient: Identifiable, Equatable, Sendable {
    public let id: String
    public var name: String
    public var grams: Double
    public var measureLabel: String
    public var caloriesPer100g: Double
    public var proteinPer100g: Double
    public var carbsPer100g: Double
    public var fatPer100g: Double
    public var confidence: Double

    public init(
        id: String = UUID().uuidString,
        name: String,
        grams: Double,
        measureLabel: String,
        caloriesPer100g: Double,
        proteinPer100g: Double,
        carbsPer100g: Double,
        fatPer100g: Double,
        confidence: Double
    ) {
        self.id = id
        self.name = name
        self.grams = grams
        self.measureLabel = measureLabel
        self.caloriesPer100g = caloriesPer100g
        self.proteinPer100g = proteinPer100g
        self.carbsPer100g = carbsPer100g
        self.fatPer100g = fatPer100g
        self.confidence = confidence
    }
}

public struct ParsedRecipeDraft: Equatable, Sendable {
    public var title: String
    public var titleConfidence: Double
    public var sourceURL: String?
    public var sourceAttribution: String
    public var servings: Int
    public var servingsConfidence: Double
    public var ingredients: [ParsedImportIngredient]
    public var steps: [String]
    public var estimatedCostPerServingPHP: Double

    public var perServingNutrition: NutritionSummary {
        let divisor = Double(max(servings, 1))
        let totals = ingredients.reduce(NutritionSummary.zero) { acc, item in
            let factor = item.grams / 100.0
            return acc + NutritionSummary(
                calories: item.caloriesPer100g * factor,
                proteinG: item.proteinPer100g * factor,
                carbsG: item.carbsPer100g * factor,
                fatG: item.fatPer100g * factor,
                fiberG: 1.0 * factor
            )
        }
        return totals.scaled(by: 1.0 / divisor)
    }
}

public enum RecipeImportParser {
    private struct NutrientTemplate {
        let keywords: [String]
        let name: String
        let defaultGrams: Double
        let kcal: Double
        let protein: Double
        let carbs: Double
        let fat: Double
    }

    private static let templates: [NutrientTemplate] = [
        NutrientTemplate(keywords: ["chicken", "manok"], name: "Chicken Breast/Thigh", defaultGrams: 500, kcal: 165, protein: 26, carbs: 0, fat: 6),
        NutrientTemplate(keywords: ["pork", "baboy", "liempo"], name: "Pork Shoulder", defaultGrams: 400, kcal: 242, protein: 21, carbs: 0, fat: 17),
        NutrientTemplate(keywords: ["beef", "baka", "tapa"], name: "Lean Beef Sirloin", defaultGrams: 400, kcal: 195, protein: 26, carbs: 0, fat: 10),
        NutrientTemplate(keywords: ["bangus", "milkfish", "fish", "isda", "tilapia"], name: "Bangus / Fish", defaultGrams: 400, kcal: 148, protein: 21, carbs: 0, fat: 6.7),
        NutrientTemplate(keywords: ["tuna", "sardines", "sardinas"], name: "Canned Tuna / Sardines", defaultGrams: 155, kcal: 132, protein: 24, carbs: 1, fat: 3),
        NutrientTemplate(keywords: ["tofu", "tokwa"], name: "Firm Tofu (Tokwa)", defaultGrams: 300, kcal: 144, protein: 15.8, carbs: 3.5, fat: 8.7),
        NutrientTemplate(keywords: ["egg", "itlog"], name: "Chicken Eggs", defaultGrams: 120, kcal: 143, protein: 12.6, carbs: 0.7, fat: 9.5),
        NutrientTemplate(keywords: ["rice", "kanin", "bigas"], name: "White Rice (Cooked)", defaultGrams: 300, kcal: 130, protein: 2.7, carbs: 28, fat: 0.3),
        NutrientTemplate(keywords: ["munggo", "mung"], name: "Mung Beans (Munggo)", defaultGrams: 200, kcal: 347, protein: 24, carbs: 63, fat: 1.2),
        NutrientTemplate(keywords: ["eggplant", "talong"], name: "Eggplant (Talong)", defaultGrams: 250, kcal: 25, protein: 1, carbs: 5.9, fat: 0.2),
        NutrientTemplate(keywords: ["oats", "oatmeal"], name: "Rolled Oats", defaultGrams: 80, kcal: 389, protein: 16.9, carbs: 66.3, fat: 6.9),
        NutrientTemplate(keywords: ["soy sauce", "toyo"], name: "Soy Sauce (Toyo)", defaultGrams: 45, kcal: 53, protein: 8, carbs: 5, fat: 0.1),
        NutrientTemplate(keywords: ["vinegar", "suka"], name: "Cane Vinegar (Suka)", defaultGrams: 45, kcal: 18, protein: 0, carbs: 0.1, fat: 0),
        NutrientTemplate(keywords: ["garlic", "bawang"], name: "Garlic (Bawang)", defaultGrams: 20, kcal: 149, protein: 6.4, carbs: 33, fat: 0.5),
        NutrientTemplate(keywords: ["oil", "mantika"], name: "Cooking Oil", defaultGrams: 15, kcal: 884, protein: 0, carbs: 0, fat: 100),
    ]

    public static func parse(input: String) -> ParsedRecipeDraft {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let lines = trimmed
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let detectedURL = lines.first { $0.lowercased().hasPrefix("http://") || $0.lowercased().hasPrefix("https://") }
        let titleCandidate: String
        let titleConfidence: Double

        if let firstNonURL = lines.first(where: { !$0.lowercased().hasPrefix("http") }) {
            titleCandidate = String(firstNonURL.prefix(64))
            titleConfidence = 0.88
        } else if let urlString = detectedURL, let url = URL(string: urlString) {
            let slug = url.lastPathComponent
                .replacingOccurrences(of: "-", with: " ")
                .replacingOccurrences(of: "_", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            titleCandidate = slug.isEmpty || slug == "/" ? "Imported Filipino Recipe" : slug.capitalized
            titleConfidence = 0.62
        } else {
            titleCandidate = "Imported Recipe"
            titleConfidence = 0.45
        }

        let lowerInput = trimmed.lowercased()
        var matchedIngredients: [ParsedImportIngredient] = []

        for template in templates {
            if template.keywords.contains(where: { lowerInput.contains($0) }) {
                matchedIngredients.append(
                    ParsedImportIngredient(
                        name: template.name,
                        grams: template.defaultGrams,
                        measureLabel: "\(Int(template.defaultGrams)) g",
                        caloriesPer100g: template.kcal,
                        proteinPer100g: template.protein,
                        carbsPer100g: template.carbs,
                        fatPer100g: template.fat,
                        confidence: 0.84
                    )
                )
            }
        }

        if matchedIngredients.isEmpty {
            matchedIngredients = [
                ParsedImportIngredient(
                    name: "Chicken Breast (review quantity)",
                    grams: 350,
                    measureLabel: "350 g",
                    caloriesPer100g: 165,
                    proteinPer100g: 26,
                    carbsPer100g: 0,
                    fatPer100g: 6,
                    confidence: 0.52
                ),
                ParsedImportIngredient(
                    name: "Cooked White Rice (2 tasa)",
                    grams: 320,
                    measureLabel: "2 tasa",
                    caloriesPer100g: 130,
                    proteinPer100g: 2.7,
                    carbsPer100g: 28,
                    fatPer100g: 0.3,
                    confidence: 0.55
                )
            ]
        }

        let sourceAttribution: String
        if let detectedURL, let host = URL(string: detectedURL)?.host {
            sourceAttribution = "Imported from \(host)"
        } else {
            sourceAttribution = "Imported from caption / text"
        }

        let extractedSteps = lines.dropFirst().filter { !$0.lowercased().hasPrefix("http") }
        let finalSteps = extractedSteps.isEmpty
            ? [
                "Prep and measure all ingredients.",
                "Cook protein thoroughly over medium heat with aromatics.",
                "Adjust seasoning to taste and portion evenly."
            ]
            : Array(extractedSteps.prefix(6))

        let servings = lowerInput.contains("4 serving") || lowerInput.contains("4 pax") ? 4 : 2
        let servingsConfidence = (lowerInput.contains("serving") || lowerInput.contains("pax")) ? 0.85 : 0.60

        return ParsedRecipeDraft(
            title: titleCandidate,
            titleConfidence: titleConfidence,
            sourceURL: detectedURL,
            sourceAttribution: sourceAttribution,
            servings: servings,
            servingsConfidence: servingsConfidence,
            ingredients: matchedIngredients,
            steps: finalSteps,
            estimatedCostPerServingPHP: 95
        )
    }
}
