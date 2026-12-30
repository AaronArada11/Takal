import Foundation
import SwiftData

@Model
public final class UserProfileRecord {
    @Attribute(.unique) public var id: String
    public var displayName: String
    public var sexRaw: String
    public var age: Int
    public var heightCm: Double
    public var weightKg: Double
    public var activityLevelRaw: String
    public var goalRaw: String
    public var dailyCalorieTarget: Int
    public var dailyProteinTargetG: Double
    public var dailyCarbsTargetG: Double
    public var dailyFatTargetG: Double
    public var weeklyBudgetPHP: Double
    public var plannedDayIndices: [Int] = [0, 1, 2, 3, 4, 5, 6]
    public var excludedAllergens: [String]
    public var onboardingCompleted: Bool
    public var updatedAt: Date

    public init(
        id: String = "primary-user",
        displayName: String = "Ka-Takal",
        sex: BiologicalSex = .male,
        age: Int = 28,
        heightCm: Double = 170,
        weightKg: Double = 70,
        activityLevel: ActivityLevel = .moderatelyActive,
        goal: FitnessGoal = .loseWeight,
        dailyCalorieTarget: Int = 2123,
        dailyProteinTargetG: Double = 126,
        dailyCarbsTargetG: Double = 247,
        dailyFatTargetG: Double = 64,
        weeklyBudgetPHP: Double = 2200,
        plannedDayIndices: [Int] = [0, 1, 2, 3, 4, 5, 6],
        excludedAllergens: [String] = [],
        onboardingCompleted: Bool = false,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.displayName = displayName
        self.sexRaw = sex.rawValue
        self.age = age
        self.heightCm = heightCm
        self.weightKg = weightKg
        self.activityLevelRaw = activityLevel.rawValue
        self.goalRaw = goal.rawValue
        self.dailyCalorieTarget = dailyCalorieTarget
        self.dailyProteinTargetG = dailyProteinTargetG
        self.dailyCarbsTargetG = dailyCarbsTargetG
        self.dailyFatTargetG = dailyFatTargetG
        self.weeklyBudgetPHP = weeklyBudgetPHP
        self.plannedDayIndices = plannedDayIndices.isEmpty ? [0, 1, 2, 3, 4, 5, 6] : Array(Set(plannedDayIndices)).sorted()
        self.excludedAllergens = excludedAllergens
        self.onboardingCompleted = onboardingCompleted
        self.updatedAt = updatedAt
    }

    public var sex: BiologicalSex {
        get { BiologicalSex(rawValue: sexRaw) ?? .unspecified }
        set { sexRaw = newValue.rawValue }
    }

    public var activityLevel: ActivityLevel {
        get { ActivityLevel(rawValue: activityLevelRaw) ?? .moderatelyActive }
        set { activityLevelRaw = newValue.rawValue }
    }

    public var goal: FitnessGoal {
        get { FitnessGoal(rawValue: goalRaw) ?? .eatHealthier }
        set { goalRaw = newValue.rawValue }
    }

    public var activePlannedDays: Set<Int> {
        let valid = Set(plannedDayIndices.filter { (0...6).contains($0) })
        return valid.isEmpty ? Set(0...6) : valid
    }

    public var plannedDaysSummary: String {
        let sorted = activePlannedDays.sorted()
        if sorted == [0, 1, 2, 3, 4, 5, 6] { return "Every day" }
        if sorted == [0, 1, 2, 3, 4] { return "Mon – Fri" }
        if sorted == [5, 6] { return "Weekends" }
        let labels = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        return sorted.map { labels[$0] }.joined(separator: ", ")
    }
}
