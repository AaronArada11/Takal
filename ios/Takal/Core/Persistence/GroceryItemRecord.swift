import Foundation
import SwiftData

@Model
public final class GroceryItemRecord {
    @Attribute(.unique) public var id: String
    public var mealPlanID: String
    public var name: String
    public var categoryRaw: String
    public var requiredGrams: Double
    public var pantryDeductedGrams: Double
    public var netNeededGrams: Double
    public var suggestedPurchaseLabel: String
    public var estimatedPricePHP: Double
    public var actualPricePHP: Double?
    public var isChecked: Bool
    public var isCustom: Bool
    public var usageNote: String?

    public init(
        id: String = UUID().uuidString,
        mealPlanID: String = "active-week",
        name: String,
        category: GroceryCategory,
        requiredGrams: Double,
        pantryDeductedGrams: Double = 0,
        netNeededGrams: Double,
        suggestedPurchaseLabel: String,
        estimatedPricePHP: Double,
        actualPricePHP: Double? = nil,
        isChecked: Bool = false,
        isCustom: Bool = false,
        usageNote: String? = nil
    ) {
        self.id = id
        self.mealPlanID = mealPlanID
        self.name = name
        self.categoryRaw = category.rawValue
        self.requiredGrams = requiredGrams
        self.pantryDeductedGrams = pantryDeductedGrams
        self.netNeededGrams = netNeededGrams
        self.suggestedPurchaseLabel = suggestedPurchaseLabel
        self.estimatedPricePHP = estimatedPricePHP
        self.actualPricePHP = actualPricePHP
        self.isChecked = isChecked
        self.isCustom = isCustom
        self.usageNote = usageNote
    }

    public var category: GroceryCategory {
        get { GroceryCategory(rawValue: categoryRaw) ?? .pantryEssentials }
        set { categoryRaw = newValue.rawValue }
    }

    public var neededDisplayLabel: String {
        if isCustom {
            return suggestedPurchaseLabel
        }
        let needed = GroceryAggregatorService.formatGramsOrKg(netNeededGrams)
        return "\(needed) needed · Buy \(suggestedPurchaseLabel)"
    }
}
