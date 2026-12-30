import SwiftData
import SwiftUI

public struct MealPlanSettingsView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss

    @Bindable public var profile: UserProfileRecord

    @State private var selectedDays: Set<Int>
    @State private var weeklyBudgetPHP: Double
    @State private var sliderBudgetPHP: Double
    @State private var budgetText: String
    @FocusState private var isBudgetFocused: Bool

    public init(profile: UserProfileRecord) {
        self.profile = profile
        _selectedDays = State(initialValue: profile.activePlannedDays)
        _weeklyBudgetPHP = State(initialValue: profile.weeklyBudgetPHP)
        _sliderBudgetPHP = State(initialValue: min(profile.weeklyBudgetPHP, 6000))
        _budgetText = State(initialValue: "\(Int(profile.weeklyBudgetPHP.rounded()))")
    }

    public var body: some View {
        ZStack {
            TakalColors.canvas.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: TakalSpacing.large) {
                VStack(alignment: .leading, spacing: TakalSpacing.medium) {
                    Label("Days to Plan Meals", systemImage: "calendar")
                        .font(.headline)
                        .foregroundStyle(TakalColors.inkPrimary)

                    Text("Choose which days of the week Takal generates meals and grocery items for.")
                        .font(.subheadline)
                        .foregroundStyle(TakalColors.inkSecondary)

                    PlanningDaysPickerView(selectedDays: $selectedDays)
                }
                .takalCard()

                VStack(alignment: .leading, spacing: TakalSpacing.medium) {
                    HStack {
                        Label("Weekly Grocery Budget", systemImage: "pesosign.circle.fill")
                            .font(.headline)
                            .foregroundStyle(TakalColors.inkPrimary)
                        Spacer()
                        Text(TakalFormatters.php(weeklyBudgetPHP))
                            .font(.title3.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(TakalColors.accentWarmText)
                    }

                    Slider(value: $sliderBudgetPHP, in: 0...6000, step: 100)
                        .tint(TakalColors.accentPrimary)
                        .onChange(of: sliderBudgetPHP) { _, newValue in
                            if Int(weeklyBudgetPHP) != Int(newValue) && (weeklyBudgetPHP <= 6000 || newValue < 6000) {
                                weeklyBudgetPHP = newValue
                                budgetText = "\(Int(newValue))"
                            }
                        }

                    HStack {
                        Text("₱0")
                        Spacer()
                        Text("~\(TakalFormatters.php(weeklyBudgetPHP / Double(max(selectedDays.count, 1))))/day")
                            .fontWeight(.semibold)
                        Spacer()
                        Text("₱6,000+")
                    }
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(TakalColors.inkSecondary)

                    HStack(spacing: 8) {
                        Text("₱")
                            .font(.headline)
                            .foregroundStyle(TakalColors.accentWarmText)

                        TextField("Enter exact weekly budget", text: $budgetText)
                            .keyboardType(.numberPad)
                            .monospacedDigit()
                            .focused($isBudgetFocused)
                            .accessibilityLabel("Weekly grocery budget in Philippine pesos")
                            .accessibilityIdentifier("settings.budgetTextField")
                            .onChange(of: budgetText) { _, newValue in
                                let digitsOnly = newValue.filter(\.isNumber)
                                if digitsOnly != newValue {
                                    budgetText = digitsOnly
                                    return
                                }
                                let parsed = Double(digitsOnly) ?? 0
                                if weeklyBudgetPHP != parsed {
                                    weeklyBudgetPHP = parsed
                                }
                                let clamped = min(parsed, 6000)
                                if sliderBudgetPHP != clamped {
                                    sliderBudgetPHP = clamped
                                }
                            }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(TakalColors.surfaceSecondary)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                isBudgetFocused ? TakalColors.accentPrimary : TakalColors.borderSubtle,
                                lineWidth: isBudgetFocused ? 1.5 : 1
                            )
                    )
                }
                .takalCard()

                Button("Save & Update Plan") {
                    isBudgetFocused = false
                    container.updatePlanningPreferences(
                        plannedDays: selectedDays,
                        weeklyBudgetPHP: weeklyBudgetPHP
                    )
                    dismiss()
                }
                .buttonStyle(TakalPrimaryButtonStyle())
                .accessibilityIdentifier("settings.savePlanSettingsButton")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, TakalSpacing.standard)
                .padding(.top, TakalSpacing.small)
                .padding(.bottom, TakalSpacing.xLarge)
            }
        }
        .navigationTitle("Meal Plan Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    isBudgetFocused = false
                }
                .fontWeight(.semibold)
                .foregroundStyle(TakalColors.accentPrimary)
            }
        }
    }
}
