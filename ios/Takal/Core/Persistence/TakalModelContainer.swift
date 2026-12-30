import Foundation
import SwiftData

public enum TakalModelContainer {
    public static func make(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema([
            UserProfileRecord.self,
            RecipeRecord.self,
            MealPlanRecord.self,
            PlannedMealRecord.self,
            FoodLogRecord.self,
            GroceryItemRecord.self,
            PantryItemRecord.self,
            WeightLogRecord.self,
            PendingSyncMutation.self,
            RecipeImportDraftRecord.self
        ])

        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: inMemory
        )

        return try ModelContainer(for: schema, configurations: [configuration])
    }
}
