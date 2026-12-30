import Foundation
import SwiftData

@Model
public final class FoodLogRecord {
    @Attribute(.unique) public var id: String
    public var dateKey: String
    public var loggedAt: Date
    public var title: String
    public var slotRaw: String
    public var recipeID: String?
    public var plannedMealID: String?
    public var servings: Double
    public var calories: Double
    public var proteinG: Double
    public var carbsG: Double
    public var fatG: Double
    public var isEstimate: Bool

    public init(
        id: String = UUID().uuidString,
        dateKey: String,
        loggedAt: Date = .now,
        title: String,
        slot: MealSlot,
        recipeID: String? = nil,
        plannedMealID: String? = nil,
        servings: Double = 1.0,
        calories: Double,
        proteinG: Double,
        carbsG: Double,
        fatG: Double,
        isEstimate: Bool = false
    ) {
        self.id = id
        self.dateKey = dateKey
        self.loggedAt = loggedAt
        self.title = title
        self.slotRaw = slot.rawValue
        self.recipeID = recipeID
        self.plannedMealID = plannedMealID
        self.servings = servings
        self.calories = calories
        self.proteinG = proteinG
        self.carbsG = carbsG
        self.fatG = fatG
        self.isEstimate = isEstimate
    }

    public var slot: MealSlot {
        get { MealSlot(rawValue: slotRaw) ?? .lunch }
        set { slotRaw = newValue.rawValue }
    }

    public static func dateKey(for date: Date = .now) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
