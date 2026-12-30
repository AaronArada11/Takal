import SwiftUI

public struct QuickLogSheet: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var slot: MealSlot = .lunch
    @State private var servings: Double = 1.0
    @State private var caloriesText: String = "450"
    @State private var proteinText: String = "28"
    @State private var carbsText: String = "48"
    @State private var fatText: String = "14"
    @State private var isCarinderiaEstimate: Bool = true

    public init(initialTitle: String = "") {
        _title = State(initialValue: initialTitle)
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (Double(caloriesText) ?? 0) > 0
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section("Meal Details") {
                    TextField("e.g. Carinderia Pork Menudo + 1 tasa rice", text: $title)
                        .accessibilityIdentifier("quickLog.titleField")

                    Picker("Meal Slot", selection: $slot) {
                        ForEach(MealSlot.allCases) { item in
                            Text(item.displayName).tag(item)
                        }
                    }

                    Stepper("Servings: \(servings.formatted(.number.precision(.fractionLength(0...1))))x", value: $servings, in: 0.5...4.0, step: 0.5)
                        .monospacedDigit()

                    Toggle("Mark as Carinderia / Restaurant Estimate", isOn: $isCarinderiaEstimate)
                        .tint(TakalColors.accentPrimary)
                }

                Section("Nutrition Snapshot (Per Serving)") {
                    HStack {
                        Text("Calories (kcal)")
                        Spacer()
                        TextField("450", text: $caloriesText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                    }
                    HStack {
                        Text("Protein (g)")
                        Spacer()
                        TextField("28", text: $proteinText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                    }
                    HStack {
                        Text("Carbs (g)")
                        Spacer()
                        TextField("48", text: $carbsText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                    }
                    HStack {
                        Text("Fat (g)")
                        Spacer()
                        TextField("14", text: $fatText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                    }
                }

                Section {
                    Label(
                        "Saved logs store an immutable nutrition snapshot so future recipe edits never alter past history.",
                        systemImage: "lock.doc"
                    )
                    .font(.caption)
                    .foregroundStyle(TakalColors.inkSecondary)
                }
            }
            .navigationTitle("Quick Log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save Log") {
                        let kcal = (Double(caloriesText) ?? 0) * servings
                        let pro = (Double(proteinText) ?? 0) * servings
                        let carb = (Double(carbsText) ?? 0) * servings
                        let fat = (Double(fatText) ?? 0) * servings
                        container.logQuickFood(
                            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                            slot: slot,
                            servings: servings,
                            calories: kcal,
                            proteinG: pro,
                            carbsG: carb,
                            fatG: fat,
                            isEstimate: isCarinderiaEstimate
                        )
                        dismiss()
                    }
                    .disabled(!canSave)
                    .accessibilityIdentifier("quickLog.saveButton")
                }
            }
        }
    }
}
