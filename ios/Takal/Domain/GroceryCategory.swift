import Foundation

public enum GroceryCategory: String, CaseIterable, Codable, Identifiable, Sendable {
    case meatPoultry = "meat_poultry"
    case fishSeafood = "fish_seafood"
    case eggsDairy = "eggs_dairy"
    case vegetables = "vegetables"
    case fruits = "fruits"
    case riceGrains = "rice_grains"
    case cannedGoods = "canned_goods"
    case pantryEssentials = "pantry_essentials"
    case seasoningsCondiments = "seasonings_condiments"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .meatPoultry: "Meat & Poultry"
        case .fishSeafood: "Fish & Seafood"
        case .eggsDairy: "Eggs & Dairy"
        case .vegetables: "Vegetables"
        case .fruits: "Fruits"
        case .riceGrains: "Rice & Grains"
        case .cannedGoods: "Canned Goods"
        case .pantryEssentials: "Pantry Essentials"
        case .seasoningsCondiments: "Seasonings & Condiments"
        }
    }

    public var symbolName: String {
        switch self {
        case .meatPoultry: "fork.knife"
        case .fishSeafood: "fish.fill"
        case .eggsDairy: "oval.fill"
        case .vegetables: "leaf.fill"
        case .fruits: "apple.logo"
        case .riceGrains: "takeoutbag.and.cup.and.straw.fill"
        case .cannedGoods: "cylinder.fill"
        case .pantryEssentials: "cabinet.fill"
        case .seasoningsCondiments: "drop.fill"
        }
    }

    public var sortOrder: Int {
        switch self {
        case .meatPoultry: 0
        case .fishSeafood: 1
        case .eggsDairy: 2
        case .vegetables: 3
        case .fruits: 4
        case .riceGrains: 5
        case .cannedGoods: 6
        case .pantryEssentials: 7
        case .seasoningsCondiments: 8
        }
    }
}
