import Foundation
import SwiftData

@Model
public final class PlannedMealRecord {
    @Attribute(.unique) public var id: String
    public var mealPlanID: String
    public var dayIndex: Int
    public var slotRaw: String
    public var recipeID: String
    public var servings: Double
    public var isLocked: Bool
    public var isLeftover: Bool
    public var batchGroupID: String?
    public var isLoggedToday: Bool

    public init(
        id: String = UUID().uuidString,
        mealPlanID: String = "active-week",
        dayIndex: Int,
        slot: MealSlot,
        recipeID: String,
        servings: Double = 1.0,
        isLocked: Bool = false,
        isLeftover: Bool = false,
        batchGroupID: String? = nil,
        isLoggedToday: Bool = false
    ) {
        self.id = id
        self.mealPlanID = mealPlanID
        self.dayIndex = dayIndex
        self.slotRaw = slot.rawValue
        self.recipeID = recipeID
        self.servings = servings
        self.isLocked = isLocked
        self.isLeftover = isLeftover
        self.batchGroupID = batchGroupID
        self.isLoggedToday = isLoggedToday
    }

    public var slot: MealSlot {
        get { MealSlot(rawValue: slotRaw) ?? .lunch }
        set { slotRaw = newValue.rawValue }
    }
}
