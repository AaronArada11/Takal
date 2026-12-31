import SwiftData
import SwiftUI

public struct GroceryListView: View {
    private enum SectionTab: String, CaseIterable, Identifiable {
        case toBuy = "To Buy"
        case pantry = "My Pantry"
        var id: String { rawValue }
    }

    @Environment(AppContainer.self) private var container
    @Environment(\.modelContext) private var modelContext
    @Query private var items: [GroceryItemRecord]
    @Query(sort: \PantryItemRecord.name) private var pantryItems: [PantryItemRecord]
    @Query private var profiles: [UserProfileRecord]

    @State private var activeSection: SectionTab = .toBuy
    @State private var showAddItem = false
    @State private var showAddPantryItem = false
    @State private var newPantryName = ""
    @State private var newPantryGrams: Double = 500
    @State private var newPantryCategory: GroceryCategory = .pantryEssentials
    @State private var itemForPriceEdit: GroceryItemRecord?
    @State private var actualPriceInput: String = ""

    public init() {}

    private var profile: UserProfileRecord {
        profiles.first ?? UserProfileRecord()
    }

    private var groupedCategories: [(GroceryCategory, [GroceryItemRecord])] {
        let dict = Dictionary(grouping: items, by: \.category)
        return GroceryCategory.allCases.compactMap { category in
            guard let list = dict[category], !list.isEmpty else { return nil }
            let sorted = list.sorted { lhs, rhs in
                if lhs.isChecked != rhs.isChecked { return !lhs.isChecked }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
            return (category, sorted)
        }
    }

    private var estimatedTotalPHP: Double {
        items.reduce(0) { $0 + $1.estimatedPricePHP }
    }

    private var actualOrEstimatedTotalPHP: Double {
        items.reduce(0) { $0 + ($1.actualPricePHP ?? $1.estimatedPricePHP) }
    }

    private var checkedCount: Int {
        items.filter(\.isChecked).count
    }

    private var shareText: String {
        var lines: [String] = ["Takal Weekly Grocery List (Est. \(TakalFormatters.php(estimatedTotalPHP)))", ""]
        for (category, catItems) in groupedCategories {
            lines.append("[\(category.displayName)]")
            for item in catItems {
                let mark = item.isChecked ? "[x]" : "[ ]"
                let noteSuffix = item.usageNote.map { " · \($0)" } ?? ""
                lines.append("\(mark) \(item.name) — \(item.neededDisplayLabel) (\(TakalFormatters.php(item.actualPricePHP ?? item.estimatedPricePHP)))\(noteSuffix)")
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    private var inStockPantryCount: Int {
        pantryItems.filter(\.isInStock).count
    }

    public var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Section", selection: $activeSection) {
                        Text("To Buy (\(items.count))").tag(SectionTab.toBuy)
                        Text("My Pantry (\(inStockPantryCount))").tag(SectionTab.pantry)
                    }
                    .pickerStyle(.segmented)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
                    .accessibilityIdentifier("grocery.sectionPicker")
                }

                if activeSection == .toBuy {
                    Section {
                        budgetHeaderCard
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }

                    if groupedCategories.isEmpty {
                        Section {
                            VStack(alignment: .leading, spacing: 6) {
                                Label("All covered by your Pantry!", systemImage: "checkmark.seal.fill")
                                    .font(.headline)
                                    .foregroundStyle(TakalColors.accentPrimary)
                                Text("Every ingredient for this week's meals is already in your kitchen. Add custom items with + or toggle items off in My Pantry.")
                                    .font(.subheadline)
                                    .foregroundStyle(TakalColors.inkSecondary)
                            }
                            .padding(.vertical, 6)
                        }
                    } else {
                        ForEach(groupedCategories, id: \.0.id) { category, catItems in
                            Section {
                                ForEach(catItems, id: \.id) { item in
                                    groceryRow(item)
                                }
                            } header: {
                                Label(category.displayName, systemImage: category.symbolName)
                                    .foregroundStyle(TakalColors.accentPrimary)
                            }
                        }
                    }
                } else {
                    pantrySections
                }
            }
            .scrollContentBackground(.hidden)
            .background(TakalColors.canvas.ignoresSafeArea())
            .navigationTitle(activeSection == .toBuy ? "Grocery" : "My Pantry")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if activeSection == .toBuy {
                        ShareLink(item: shareText) {
                            Label("Share List", systemImage: "square.and.arrow.up")
                        }
                        .tint(TakalColors.accentPrimary)

                        Button("Add Item", systemImage: "plus") {
                            showAddItem = true
                        }
                        .tint(TakalColors.accentPrimary)
                        .accessibilityIdentifier("grocery.addItemButton")
                    } else {
                        Button("Add to Pantry", systemImage: "plus") {
                            showAddPantryItem = true
                        }
                        .tint(TakalColors.accentPrimary)
                        .accessibilityIdentifier("pantry.addItemButton")
                    }
                }
            }
            .sheet(isPresented: $showAddItem) {
                AddGroceryItemSheet()
            }
            .sheet(isPresented: $showAddPantryItem) {
                addPantrySheet
            }
            .alert("Enter Actual Price (₱)", isPresented: Binding(
                get: { itemForPriceEdit != nil },
                set: { if !$0 { itemForPriceEdit = nil } }
            )) {
                TextField("e.g. 185", text: $actualPriceInput)
                    .keyboardType(.decimalPad)
                Button("Save") {
                    if let target = itemForPriceEdit, let price = Double(actualPriceInput), price >= 0 {
                        target.actualPricePHP = price
                        try? modelContext.save()
                    }
                    itemForPriceEdit = nil
                }
                Button("Cancel", role: .cancel) {
                    itemForPriceEdit = nil
                }
            } message: {
                if let target = itemForPriceEdit {
                    Text("Update the actual Philippine peso cost for \(target.name).")
                }
            }
        }
    }

    @ViewBuilder
    private var pantrySections: some View {
        Section {
            Text("Log what's already in your kitchen. In-stock items are automatically deducted or removed from your To Buy grocery list.")
                .font(.caption)
                .foregroundStyle(TakalColors.inkSecondary)
        }

        if !items.isEmpty {
            Section("Already Have From This Week's List?") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(items.prefix(12), id: \.id) { groceryItem in
                            Button {
                                container.markGroceryItemInPantry(groceryItem)
                            } label: {
                                Label(groceryItem.name, systemImage: "plus.circle.fill")
                                    .font(.caption.weight(.medium))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(
                                        Capsule()
                                            .fill(TakalColors.accentPrimary.opacity(0.12))
                                    )
                                    .foregroundStyle(TakalColors.accentPrimary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
            }
        }

        Section("In Your Kitchen") {
            if pantryItems.isEmpty {
                Text("No kitchen items logged yet. Tap + to add ingredients you already have.")
                    .font(.subheadline)
                    .foregroundStyle(TakalColors.inkSecondary)
            } else {
                ForEach(pantryItems, id: \.id) { item in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(item.isInStock ? TakalColors.inkPrimary : TakalColors.inkSecondary)
                            Text("\(item.quantityLabel) · \(item.category.displayName)")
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
    }

    private var addPantrySheet: some View {
        NavigationStack {
            Form {
                Section("What's already in your kitchen?") {
                    TextField("e.g. Eggs, Garlic, Soy Sauce, Chicken Breast", text: $newPantryName)
                    Picker("Category", selection: $newPantryCategory) {
                        ForEach(GroceryCategory.allCases) { cat in
                            Text(cat.displayName).tag(cat)
                        }
                    }
                    Stepper("Amount: \(GroceryAggregatorService.formatGramsOrKg(newPantryGrams))", value: $newPantryGrams, in: 50...5000, step: 50)
                        .monospacedDigit()
                }
            }
            .navigationTitle("Add to Pantry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showAddPantryItem = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        container.addOrUpdatePantryItem(
                            name: newPantryName,
                            category: newPantryCategory,
                            grams: newPantryGrams
                        )
                        newPantryName = ""
                        newPantryGrams = 500
                        showAddPantryItem = false
                    }
                    .disabled(newPantryName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private var budgetHeaderCard: some View {
        let budget = max(profile.weeklyBudgetPHP, 1)
        let ratio = min(actualOrEstimatedTotalPHP / budget, 1.0)
        let withinBudget = actualOrEstimatedTotalPHP <= budget

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Estimated vs. Budget")
                        .font(.caption)
                        .foregroundStyle(TakalColors.inkSecondary)
                    Text("\(TakalFormatters.php(actualOrEstimatedTotalPHP)) / \(TakalFormatters.php(budget))")
                        .font(.title3.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(withinBudget ? TakalColors.accentPrimary : TakalColors.accentWarmText)
                }
                Spacer()
                TagPill("\(checkedCount)/\(items.count) bought", systemImage: "checkmark.circle", tone: .primary)
            }

            ProgressView(value: ratio)
                .tint(withinBudget ? TakalColors.accentPrimary : TakalColors.accentWarm)

            Text("Tap a price pill to edit cost, or swipe left on any item you already have in your kitchen.")
                .font(.caption)
                .foregroundStyle(TakalColors.inkSecondary)
        }
        .takalCard()
        .padding(.vertical, 4)
    }

    private func groceryRow(_ item: GroceryItemRecord) -> some View {
        HStack(spacing: 12) {
            Button {
                item.isChecked.toggle()
                try? modelContext.save()
                container.syncQueue.enqueue(method: "PATCH", path: "/groceries/active-week/items/\(item.id)", in: modelContext)
            } label: {
                Image(systemName: item.isChecked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(item.isChecked ? TakalColors.accentPrimary : TakalColors.inkSecondary)
                    .frame(minWidth: 32, minHeight: 32)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.isChecked ? "Mark \(item.name) unpurchased" : "Mark \(item.name) purchased")
            .accessibilityIdentifier("grocery.check.\(item.name)")

            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.subheadline.weight(.semibold))
                    .strikethrough(item.isChecked)
                    .foregroundStyle(item.isChecked ? TakalColors.inkSecondary : TakalColors.inkPrimary)

                Text(item.neededDisplayLabel)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(TakalColors.inkSecondary)

                if let usageNote = item.usageNote, !usageNote.isEmpty {
                    Text(usageNote)
                        .font(.caption2)
                        .foregroundStyle(TakalColors.inkSecondary.opacity(0.85))
                        .lineLimit(2)
                }

                if item.pantryDeductedGrams > 0 {
                    Label("Pantry deducted \(GroceryAggregatorService.formatGramsOrKg(item.pantryDeductedGrams))", systemImage: "cabinet")
                        .font(.caption2)
                        .foregroundStyle(TakalColors.accentPrimary)
                }
            }

            Spacer()

            Button {
                actualPriceInput = "\(Int((item.actualPricePHP ?? item.estimatedPricePHP).rounded()))"
                itemForPriceEdit = item
            } label: {
                VStack(alignment: .trailing, spacing: 1) {
                    Text(TakalFormatters.php(item.actualPricePHP ?? item.estimatedPricePHP))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(item.actualPricePHP != nil ? TakalColors.accentPrimary : TakalColors.accentWarmText)
                    Text(item.actualPricePHP != nil ? "Actual" : "Est.")
                        .font(.caption2)
                        .foregroundStyle(TakalColors.inkSecondary)
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 2)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button {
                container.markGroceryItemInPantry(item)
            } label: {
                Label("Have It", systemImage: "cabinet.fill")
            }
            .tint(TakalColors.accentPrimary)
        }
    }
}
