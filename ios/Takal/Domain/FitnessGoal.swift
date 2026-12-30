import Foundation

public enum FitnessGoal: String, CaseIterable, Codable, Identifiable, Sendable {
    case loseWeight = "lose_weight"
    case maintainWeight = "maintain_weight"
    case buildMuscle = "build_muscle"
    case eatHealthier = "eat_healthier"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .loseWeight: "Lose Weight"
        case .maintainWeight: "Maintain Weight"
        case .buildMuscle: "Build Muscle"
        case .eatHealthier: "Eat Healthier"
        }
    }

    public var subtitle: String {
        switch self {
        case .loseWeight: "Gentle, sustainable calorie deficit"
        case .maintainWeight: "Steady energy around maintenance"
        case .buildMuscle: "Modest surplus with higher protein"
        case .eatHealthier: "Balanced everyday Filipino meals"
        }
    }

    public var calorieAdjustment: Double {
        switch self {
        case .loseWeight: -400
        case .maintainWeight: 0
        case .buildMuscle: 250
        case .eatHealthier: 0
        }
    }

    public var recommendedProteinPerKg: Double {
        switch self {
        case .loseWeight: 1.8
        case .maintainWeight: 1.5
        case .buildMuscle: 2.0
        case .eatHealthier: 1.4
        }
    }
}
