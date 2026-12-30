import SwiftData
import SwiftUI

public struct GroceryListView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.modelContext) private var modelContext
    @Query private var items: [GroceryItemRecord]
    @Query private var profiles: [UserProfileRecord]

    @State private var showAddItem = false
    @State private var showPantry = false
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
                lines.append("\(mark) \(item.name) — \(item.neededDisplayLabel) (\(TakalFormatters.php(item.actualPricePHP ?? item.estimatedPricePHP)))")
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    public var body: some View {
        NavigationStack {
            List {
                Section {
                    budgetHeaderCard
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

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
            .scrollContentBackground(.hidden)
            .background(TakalColors.canvas.ignoresSafeArea())
            .navigationTitle("Grocery")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Pantry", systemImage: "cabinet.fill") {
                        showPantry = true
                    }
                    .tint(TakalColors.accentPrimary)
                    .accessibilityIdentifier("grocery.pantryButton")
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    ShareLink(item: shareText) {
                        Label("Share List", systemImage: "square.and.arrow.up")
                    }
                    .tint(TakalColors.accentPrimary)

                    Button("Add Item", systemImage: "plus") {
                        showAddItem = true
                    }
                    .tint(TakalColors.accentPrimary)
                    .accessibilityIdentifier("grocery.addItemButton")
                }
            }
            .sheet(isPresented: $showAddItem) {
                AddGroceryItemSheet()
            }
            .navigationDestination(isPresented: $showPantry) {
                PantryView()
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

            Text("Tap a price pill to enter your actual palengke or grocery receipt price.")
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
    }
}
