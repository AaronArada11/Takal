import Foundation

public struct NutritionSummary: Codable, Hashable, Sendable {
    public let calories: Double
    public let proteinG: Double
    public let carbsG: Double
    public let fatG: Double
    public let fiberG: Double

    public init(
        calories: Double = 0,
        proteinG: Double = 0,
        carbsG: Double = 0,
        fatG: Double = 0,
        fiberG: Double = 0
    ) {
        self.calories = calories
        self.proteinG = proteinG
        self.carbsG = carbsG
        self.fatG = fatG
        self.fiberG = fiberG
    }

    public static let zero = NutritionSummary()

    public func scaled(by factor: Double) -> NutritionSummary {
        NutritionSummary(
            calories: calories * factor,
            proteinG: proteinG * factor,
            carbsG: carbsG * factor,
            fatG: fatG * factor,
            fiberG: fiberG * factor
        )
    }

    public static func + (lhs: NutritionSummary, rhs: NutritionSummary) -> NutritionSummary {
        NutritionSummary(
            calories: lhs.calories + rhs.calories,
            proteinG: lhs.proteinG + rhs.proteinG,
            carbsG: lhs.carbsG + rhs.carbsG,
            fatG: lhs.fatG + rhs.fatG,
            fiberG: lhs.fiberG + rhs.fiberG
        )
    }
}
