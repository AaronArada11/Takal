import Foundation
import SwiftData

@Model
public final class PantryItemRecord {
    @Attribute(.unique) public var id: String
    public var name: String
    public var categoryRaw: String
    public var availableGrams: Double
    public var quantityLabel: String
    public var isInStock: Bool
    public var updatedAt: Date

    public init(
        id: String = UUID().uuidString,
        name: String,
        category: GroceryCategory,
        availableGrams: Double,
        quantityLabel: String,
        isInStock: Bool = true,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.categoryRaw = category.rawValue
        self.availableGrams = availableGrams
        self.quantityLabel = quantityLabel
        self.isInStock = isInStock
        self.updatedAt = updatedAt
    }

    public var category: GroceryCategory {
        get { GroceryCategory(rawValue: categoryRaw) ?? .pantryEssentials }
        set { categoryRaw = newValue.rawValue }
    }
}
