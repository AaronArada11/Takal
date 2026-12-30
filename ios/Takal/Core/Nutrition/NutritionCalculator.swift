import Foundation

public struct DailyBalance: Equatable, Sendable {
    public let remainingCalories: Double
    public let remainingProteinG: Double
    public let remainingCarbsG: Double
    public let remainingFatG: Double

    public init(
        remainingCalories: Double,
        remainingProteinG: Double,
        remainingCarbsG: Double = 0,
        remainingFatG: Double = 0
    ) {
        self.remainingCalories = remainingCalories
        self.remainingProteinG = remainingProteinG
        self.remainingCarbsG = remainingCarbsG
        self.remainingFatG = remainingFatG
    }
}

public struct ComputedNutritionTargets: Equatable, Sendable {
    public let bmr: Double
    public let tdee: Double
    public let dailyCalories: Int
    public let proteinG: Double
    public let carbsG: Double
    public let fatG: Double
    public let fiberG: Double
    public let floorApplied: Bool

    public init(
        bmr: Double,
        tdee: Double,
        dailyCalories: Int,
        proteinG: Double,
        carbsG: Double,
        fatG: Double,
        fiberG: Double,
        floorApplied: Bool
    ) {
        self.bmr = bmr
        self.tdee = tdee
        self.dailyCalories = dailyCalories
        self.proteinG = proteinG
        self.carbsG = carbsG
        self.fatG = fatG
        self.fiberG = fiberG
        self.floorApplied = floorApplied
    }
}

public enum NutritionCalculator {
    /// Mifflin-St Jeor equation (matches shared/nutrition_parity_fixtures.json).
    public static func calculateBMR(
        sex: BiologicalSex,
        weightKg: Double,
        heightCm: Double,
        age: Int
    ) -> Double {
        let base = (10.0 * weightKg) + (6.25 * heightCm) - (5.0 * Double(age))
        switch sex {
        case .male:
            return base + 5.0
        case .female:
            return base - 161.0
        case .unspecified:
            return base - 78.0
        }
    }

    public static func calculateTDEE(bmr: Double, activityLevel: ActivityLevel) -> Double {
        bmr * activityLevel.multiplier
    }

    public static func calculateTargets(
        sex: BiologicalSex,
        weightKg: Double,
        heightCm: Double,
        age: Int,
        activityLevel: ActivityLevel,
        goal: FitnessGoal,
        customProteinTargetG: Double? = nil
    ) -> ComputedNutritionTargets {
        let bmr = calculateBMR(sex: sex, weightKg: weightKg, heightCm: heightCm, age: age)
        let tdee = calculateTDEE(bmr: bmr, activityLevel: activityLevel)
        let rawTarget = tdee + goal.calorieAdjustment
        let floor = sex.safeMinimumCalories
        let floorApplied = rawTarget < floor
        let clampedTarget = max(rawTarget, floor)
        let dailyCalories = Int(clampedTarget.rounded())

        let proteinG = (customProteinTargetG ?? (weightKg * goal.recommendedProteinPerKg)).rounded()
        let fatCalories = Double(dailyCalories) * 0.27
        let fatG = (fatCalories / 9.0).rounded()
        let remainingCarbCalories = max(0, Double(dailyCalories) - (proteinG * 4.0) - (fatG * 9.0))
        let carbsG = (remainingCarbCalories / 4.0).rounded()
        let fiberG = max(22.0, (Double(dailyCalories) / 1000.0 * 14.0).rounded())

        return ComputedNutritionTargets(
            bmr: bmr,
            tdee: tdee,
            dailyCalories: dailyCalories,
            proteinG: proteinG,
            carbsG: carbsG,
            fatG: fatG,
            fiberG: fiberG,
            floorApplied: floorApplied
        )
    }

    /// Remaining nutrition allows negative values when consumed exceeds target.
    public static func calculateDailyBalance(
        targetCalories: Double,
        targetProteinG: Double,
        consumedCalories: Double,
        consumedProteinG: Double,
        targetCarbsG: Double = 0,
        consumedCarbsG: Double = 0,
        targetFatG: Double = 0,
        consumedFatG: Double = 0
    ) -> DailyBalance {
        DailyBalance(
            remainingCalories: targetCalories - consumedCalories,
            remainingProteinG: targetProteinG - consumedProteinG,
            remainingCarbsG: targetCarbsG - consumedCarbsG,
            remainingFatG: targetFatG - consumedFatG
        )
    }

    public static func scaleRecipeNutrition(
        perServing: NutritionSummary,
        servings: Double
    ) -> NutritionSummary {
        perServing.scaled(by: max(0, servings))
    }
}
