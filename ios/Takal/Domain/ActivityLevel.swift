import Foundation

public enum ActivityLevel: String, CaseIterable, Codable, Identifiable, Sendable {
    case sedentary
    case lightlyActive = "lightly_active"
    case moderatelyActive = "moderately_active"
    case veryActive = "very_active"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .sedentary: "Sedentary"
        case .lightlyActive: "Lightly Active"
        case .moderatelyActive: "Moderately Active"
        case .veryActive: "Very Active"
        }
    }

    public var detail: String {
        switch self {
        case .sedentary: "Desk work, little planned exercise"
        case .lightlyActive: "Light movement or 1–3 workouts/week"
        case .moderatelyActive: "Active routine or 3–5 workouts/week"
        case .veryActive: "Physical job or 6–7 intense workouts/week"
        }
    }

    public var multiplier: Double {
        switch self {
        case .sedentary: 1.2
        case .lightlyActive: 1.375
        case .moderatelyActive: 1.55
        case .veryActive: 1.725
        }
    }
}
