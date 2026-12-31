import SwiftData
import SwiftUI

public struct PantryView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \PantryItemRecord.name) private var pantryItems: [PantryItemRecord]

    @State private var newItemName: String = ""
    @State private var newItemGrams: Double = 250
    @State private var newItemCategory: GroceryCategory = .pantryEssentials
    @State private var showAddSheet = false

    public init() {}

    public var body: some View {
        List {
            Section {
                Text("Staples marked in stock automatically deduct from your weekly Grocery list so you never double-buy rice, garlic, soy sauce, vinegar, or oil.")
                    .font(.caption)
                    .foregroundStyle(TakalColors.inkSecondary)
            }

            Section("Filipino Kitchen Staples") {
                ForEach(pantryItems, id: \.id) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(item.isInStock ? TakalColors.inkPrimary : TakalColors.inkSecondary)
                            Text("Approx. \(item.quantityLabel) (\(Int(item.availableGrams)) g)")
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(TakalColors.inkSecondary)
                        }
                        Spacer()
                        Stepper(
                            "Quantity",
                            value: Binding(
                                get: { item.availableGrams },
                                set: { newVal in
                                    item.availableGrams = newVal
                                    item.quantityLabel = GroceryAggregatorService.formatGramsOrKg(newVal)
                                    item.updatedAt = .now
                                    try? modelContext.save()
                                    container.rebuildGroceryList()
                                }
                            ),
                            in: 50...5000,
                            step: 100
                        )
                        .labelsHidden()
                        .fixedSize()
                        Toggle("In Stock", isOn: Binding(
                            get: { item.isInStock },
                            set: { newValue in
                                item.isInStock = newValue
                                item.updatedAt = .now
                                try? modelContext.save()
                                container.rebuildGroceryList()
                            }
                        ))
                        .labelsHidden()
                        .tint(TakalColors.accentPrimary)
                    }
                }
                .onDelete { offsets in
                    for idx in offsets {
                        modelContext.delete(pantryItems[idx])
                    }
                    try? modelContext.save()
                    container.rebuildGroceryList()
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(TakalColors.canvas.ignoresSafeArea())
        .navigationTitle("Pantry")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Add Staple", systemImage: "plus") {
                    showAddSheet = true
                }
                .tint(TakalColors.accentPrimary)
            }
        }
        .sheet(isPresented: $showAddSheet) {
            NavigationStack {
                Form {
                    Section("Add Pantry Staple") {
                        TextField("e.g. Patis, Red Onion, Chicken Eggs", text: $newItemName)
                        Picker("Category", selection: $newItemCategory) {
                            ForEach(GroceryCategory.allCases) { cat in
                                Text(cat.displayName).tag(cat)
                            }
                        }
                        Stepper("Approx. \(Int(newItemGrams)) g", value: $newItemGrams, in: 50...5000, step: 50)
                            .monospacedDigit()
                    }
                }
                .navigationTitle("New Pantry Item")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showAddSheet = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            let clean = newItemName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !clean.isEmpty else { return }
                            let item = PantryItemRecord(
                                name: clean,
                                category: newItemCategory,
                                availableGrams: newItemGrams,
                                quantityLabel: GroceryAggregatorService.formatGramsOrKg(newItemGrams),
                                isInStock: true
                            )
                            modelContext.insert(item)
                            try? modelContext.save()
                            container.rebuildGroceryList()
                            newItemName = ""
                            showAddSheet = false
                        }
                        .disabled(newItemName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
        }
    }
}
