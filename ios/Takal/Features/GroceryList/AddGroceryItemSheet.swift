import SwiftData
import SwiftUI

public struct AddGroceryItemSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var quantityLabel: String = "1 pack"
    @State private var category: GroceryCategory = .pantryEssentials
    @State private var estimatedPriceText: String = "60"

    public init() {}

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section("Custom Grocery Item") {
                    TextField("e.g. Calamansi, Banana Ketchup, Coffee", text: $name)
                    TextField("Quantity (e.g. 1/2 kilo, 1 bottle)", text: $quantityLabel)
                    Picker("Category", selection: $category) {
                        ForEach(GroceryCategory.allCases) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
                    HStack {
                        Text("Estimated Price (₱)")
                        Spacer()
                        TextField("60", text: $estimatedPriceText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                    }
                }
            }
            .navigationTitle("Add Grocery Item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let record = GroceryItemRecord(
                            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                            category: category,
                            requiredGrams: 100,
                            netNeededGrams: 100,
                            suggestedPurchaseLabel: quantityLabel.isEmpty ? "1 item" : quantityLabel,
                            estimatedPricePHP: Double(estimatedPriceText) ?? 50,
                            isCustom: true
                        )
                        modelContext.insert(record)
                        try? modelContext.save()
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
        }
    }
}
