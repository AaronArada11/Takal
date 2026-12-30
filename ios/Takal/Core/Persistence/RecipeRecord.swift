import Foundation
import SwiftData

@Model
public final class RecipeRecord {
    @Attribute(.unique) public var id: String
    public var title: String
    public var subtitle: String
    public var mealSlotRaws: [String]
    public var defaultServings: Int
    public var prepMinutes: Int
    public var cookMinutes: Int
    public var caloriesPerServing: Double
    public var proteinPerServingG: Double
    public var carbsPerServingG: Double
    public var fatPerServingG: Double
    public var fiberPerServingG: Double
    public var estimatedCostPerServingPHP: Double
    public var allergens: [String]
    public var tags: [String]
    public var collections: [String]
    public var ingredientsJSON: Data
    public var stepsJSON: Data
    public var sourceTypeRaw: String
    public var sourceAttribution: String
    public var supportsBatchLeftovers: Bool
    public var isFavorite: Bool
    public var createdAt: Date

    public init(from dto: CatalogRecipeDTO, isFavorite: Bool = false) {
        self.id = dto.id
        self.title = dto.title
        self.subtitle = dto.subtitle
        self.mealSlotRaws = dto.mealSlots.map(\.rawValue)
        self.defaultServings = dto.defaultServings
        self.prepMinutes = dto.prepMinutes
        self.cookMinutes = dto.cookMinutes
        self.caloriesPerServing = dto.perServing.calories
        self.proteinPerServingG = dto.perServing.proteinG
        self.carbsPerServingG = dto.perServing.carbsG
        self.fatPerServingG = dto.perServing.fatG
        self.fiberPerServingG = dto.perServing.fiberG
        self.estimatedCostPerServingPHP = dto.estimatedCostPerServingPHP
        self.allergens = dto.allergens
        self.tags = dto.tags
        self.collections = dto.collections
        self.ingredientsJSON = (try? JSONEncoder().encode(dto.ingredients)) ?? Data()
        self.stepsJSON = (try? JSONEncoder().encode(dto.steps)) ?? Data()
        self.sourceTypeRaw = dto.sourceType.rawValue
        self.sourceAttribution = dto.sourceAttribution
        self.supportsBatchLeftovers = dto.supportsBatchLeftovers
        self.isFavorite = isFavorite
        self.createdAt = .now
    }

    public var sourceType: RecipeSourceType {
        RecipeSourceType(rawValue: sourceTypeRaw) ?? .builtIn
    }

    public var ingredients: [RecipeIngredientItem] {
        (try? JSONDecoder().decode([RecipeIngredientItem].self, from: ingredientsJSON)) ?? []
    }

    public var steps: [RecipeStepItem] {
        (try? JSONDecoder().decode([RecipeStepItem].self, from: stepsJSON)) ?? []
    }

    public var perServing: NutritionSummary {
        NutritionSummary(
            calories: caloriesPerServing,
            proteinG: proteinPerServingG,
            carbsG: carbsPerServingG,
            fatG: fatPerServingG,
            fiberG: fiberPerServingG
        )
    }

    public var toDTO: CatalogRecipeDTO {
        CatalogRecipeDTO(
            id: id,
            title: title,
            subtitle: subtitle,
            mealSlots: mealSlotRaws.compactMap(MealSlot.init(rawValue:)),
            defaultServings: defaultServings,
            prepMinutes: prepMinutes,
            cookMinutes: cookMinutes,
            perServing: perServing,
            estimatedCostPerServingPHP: estimatedCostPerServingPHP,
            allergens: allergens,
            tags: tags,
            collections: collections,
            ingredients: ingredients,
            steps: steps,
            sourceType: sourceType,
            sourceAttribution: sourceAttribution,
            supportsBatchLeftovers: supportsBatchLeftovers
        )
    }
}
