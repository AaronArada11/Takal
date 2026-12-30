import Foundation

public struct RecipeIngredientItem: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let amount: Double
    public let unit: String
    public let localMeasure: String?
    public let gramsEquivalent: Double
    public let category: GroceryCategory
    public let estimatedPricePHP: Double

    public init(
        id: String = UUID().uuidString,
        name: String,
        amount: Double,
        unit: String,
        localMeasure: String? = nil,
        gramsEquivalent: Double,
        category: GroceryCategory,
        estimatedPricePHP: Double
    ) {
        self.id = id
        self.name = name
        self.amount = amount
        self.unit = unit
        self.localMeasure = localMeasure
        self.gramsEquivalent = gramsEquivalent
        self.category = category
        self.estimatedPricePHP = estimatedPricePHP
    }
}

public struct RecipeStepItem: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let stepNumber: Int
    public let instruction: String
    public let timerSeconds: Int?

    public init(
        id: String = UUID().uuidString,
        stepNumber: Int,
        instruction: String,
        timerSeconds: Int? = nil
    ) {
        self.id = id
        self.stepNumber = stepNumber
        self.instruction = instruction
        self.timerSeconds = timerSeconds
    }
}

public enum RecipeSourceType: String, Codable, CaseIterable, Sendable {
    case builtIn = "built_in"
    case imported = "imported"
    case userCreated = "user_created"

    public var displayName: String {
        switch self {
        case .builtIn: "Takal Catalog"
        case .imported: "Imported"
        case .userCreated: "My Recipe"
        }
    }
}

public struct CatalogRecipeDTO: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let mealSlots: [MealSlot]
    public let defaultServings: Int
    public let prepMinutes: Int
    public let cookMinutes: Int
    public let perServing: NutritionSummary
    public let estimatedCostPerServingPHP: Double
    public let allergens: [String]
    public let tags: [String]
    public let collections: [String]
    public let ingredients: [RecipeIngredientItem]
    public let steps: [RecipeStepItem]
    public let sourceType: RecipeSourceType
    public let sourceAttribution: String
    public let supportsBatchLeftovers: Bool

    public var totalMinutes: Int { prepMinutes + cookMinutes }
}
