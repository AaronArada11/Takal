import Foundation
import SwiftData

@Model
public final class MealPlanRecord {
    @Attribute(.unique) public var id: String
    public var weekStartDate: Date
    public var estimatedWeeklyCostPHP: Double
    public var averageDailyCalories: Double
    public var averageDailyProteinG: Double
    public var planNote: String?
    public var seedOffset: Int
    public var updatedAt: Date

    public init(
        id: String = "active-week",
        weekStartDate: Date = .now,
        estimatedWeeklyCostPHP: Double = 0,
        averageDailyCalories: Double = 0,
        averageDailyProteinG: Double = 0,
        planNote: String? = nil,
        seedOffset: Int = 0,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.weekStartDate = weekStartDate
        self.estimatedWeeklyCostPHP = estimatedWeeklyCostPHP
        self.averageDailyCalories = averageDailyCalories
        self.averageDailyProteinG = averageDailyProteinG
        self.planNote = planNote
        self.seedOffset = seedOffset
        self.updatedAt = updatedAt
    }
}
