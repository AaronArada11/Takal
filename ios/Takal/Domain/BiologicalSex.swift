import Foundation

public enum BiologicalSex: String, CaseIterable, Codable, Identifiable, Sendable {
    case male
    case female
    case unspecified

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .male: "Male"
        case .female: "Female"
        case .unspecified: "Prefer not to say"
        }
    }

    public var safeMinimumCalories: Double {
        switch self {
        case .male: 1500
        case .female: 1200
        case .unspecified: 1350
        }
    }
}
