import SwiftData
import SwiftUI

public struct OnboardingView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.modelContext) private var modelContext

    @Bindable var profile: UserProfileRecord

    @State private var step: Int = 0
    @State private var name: String = ""
    @State private var sex: BiologicalSex = .male
    @State private var age: Int = 28
    @State private var heightCm: Double = 170
    @State private var weightKg: Double = 70
    @State private var activityLevel: ActivityLevel = .moderatelyActive
    @State private var goal: FitnessGoal = .loseWeight
    @State private var weeklyBudgetPHP: Double = 0
    @State private var sliderBudgetPHP: Double = 0
    @State private var budgetText: String = "0"
    @State private var selectedPlannedDays: Set<Int> = Set(0...6)
    @FocusState private var isBudgetFieldFocused: Bool
    @State private var customProteinG: Double = 126
    @State private var useCustomProtein: Bool = false
    @State private var selectedAllergens: Set<String> = []

    private let commonAllergens = ["Peanuts", "Shellfish", "Fish", "Soy", "Eggs", "Dairy", "Wheat"]
    private let totalSteps = 5

    public init(profile: UserProfileRecord) {
        self.profile = profile
    }

    private var computedTargets: ComputedNutritionTargets {
        NutritionCalculator.calculateTargets(
            sex: sex,
            weightKg: weightKg,
            heightCm: heightCm,
            age: age,
            activityLevel: activityLevel,
            goal: goal,
            customProteinTargetG: useCustomProtein ? customProteinG : nil
        )
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ProgressView(value: Double(step + 1), total: Double(totalSteps))
                    .tint(TakalColors.accentPrimary)
                    .padding(.horizontal, TakalSpacing.standard)
                    .padding(.top, TakalSpacing.small)

                ScrollView {
                    VStack(alignment: .leading, spacing: TakalSpacing.large) {
                        switch step {
                        case 0: welcomeStep
                        case 1: profileGoalStep
                        case 2: proteinBudgetStep
                        case 3: allergiesStep
                        default: summaryStep
                        }
                    }
                    .padding(TakalSpacing.standard)
                }

                VStack(spacing: TakalSpacing.small) {
                    if step < totalSteps - 1 {
                        Button("Continue") {
                            step += 1
                        }
                        .buttonStyle(TakalPrimaryButtonStyle())
                        .accessibilityIdentifier("onboarding.continueButton")
                    } else {
                        Button("Start My Week") {
                            finishOnboarding()
                        }
                        .buttonStyle(TakalPrimaryButtonStyle())
                        .accessibilityIdentifier("onboarding.finishButton")
                    }

                    if step > 0 {
                        Button("Back") {
                            step -= 1
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(TakalColors.inkSecondary)
                        .frame(minHeight: 40)
                    }
                }
                .padding(TakalSpacing.standard)
                .background(TakalColors.canvas)
            }
            .background(TakalColors.canvas.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Skip") {
                        finishOnboarding()
                    }
                    .foregroundStyle(TakalColors.accentPrimary)
                    .accessibilityIdentifier("onboarding.skipButton")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        isBudgetFieldFocused = false
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(TakalColors.accentPrimary)
                }
            }
        }
    }

    // MARK: - Steps

    private var welcomeStep: some View {
        VStack(alignment: .leading, spacing: TakalSpacing.large) {
            VStack(alignment: .leading, spacing: TakalSpacing.small) {
                TagPill("Filipino-First Meal Planner", systemImage: "leaf.fill", tone: .primary)

                Text("Welcome to Takal")
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(TakalColors.inkPrimary)

                Text("Know what to eat, how much to eat, and what to buy every week — built around real Filipino ulam, local measurements, and your peso budget.")
                    .font(.body)
                    .foregroundStyle(TakalColors.inkSecondary)
            }

            VStack(alignment: .leading, spacing: TakalSpacing.medium) {
                featureRow(
                    symbol: "calendar.badge.checkmark",
                    title: "Smart 7-Day Plans",
                    detail: "Balanced meals with leftover reuse so you cook less and waste nothing."
                )
                featureRow(
                    symbol: "basket.fill",
                    title: "Palengke & Grocery Lists",
                    detail: "Auto-grouped ingredients with pantry deductions and ₱ budget tracking."
                )
                featureRow(
                    symbol: "chart.bar.fill",
                    title: "Calm, Honest Tracking",
                    detail: "Clear planned vs. eaten totals — no guilt, no shaming."
                )
            }
            .takalCard()

            VStack(alignment: .leading, spacing: TakalSpacing.small) {
                Text("What should we call you? (Optional)")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(TakalColors.inkPrimary)

                TextField("e.g. Aaron", text: $name)
                    .textFieldStyle(.plain)
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(TakalColors.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(TakalColors.borderSubtle, lineWidth: 1)
                    )
            }
        }
    }

    private var profileGoalStep: some View {
        VStack(alignment: .leading, spacing: TakalSpacing.large) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Your Profile & Goal")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(TakalColors.inkPrimary)
                Text("Used to estimate your daily energy needs using Mifflin-St Jeor.")
                    .font(.subheadline)
                    .foregroundStyle(TakalColors.inkSecondary)
            }

            VStack(alignment: .leading, spacing: TakalSpacing.medium) {
                Picker("Biological Sex", selection: $sex) {
                    ForEach(BiologicalSex.allCases) { option in
                        Text(option.displayName).tag(option)
                    }
                }
                .pickerStyle(.segmented)

                Stepper("Age: \(age) yrs", value: $age, in: 18...85)
                    .monospacedDigit()

                Stepper("Height: \(Int(heightCm)) cm", value: $heightCm, in: 130...220, step: 1)
                    .monospacedDigit()

                Stepper("Weight: \(weightKg.formatted(.number.precision(.fractionLength(1)))) kg", value: $weightKg, in: 35...180, step: 0.5)
                    .monospacedDigit()
            }
            .takalCard()

            VStack(alignment: .leading, spacing: TakalSpacing.small) {
                Text("Primary Goal")
                    .font(.headline)
                    .foregroundStyle(TakalColors.inkPrimary)

                ForEach(FitnessGoal.allCases) { option in
                    Button {
                        goal = option
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(option.displayName)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(TakalColors.inkPrimary)
                                Text(option.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(TakalColors.inkSecondary)
                            }
                            Spacer()
                            Image(systemName: goal == option ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(goal == option ? TakalColors.accentPrimary : TakalColors.inkSecondary)
                        }
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(TakalColors.surface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(goal == option ? TakalColors.accentPrimary : TakalColors.borderSubtle, lineWidth: goal == option ? 1.5 : 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(alignment: .leading, spacing: TakalSpacing.small) {
                Text("Activity Level")
                    .font(.headline)
                    .foregroundStyle(TakalColors.inkPrimary)

                Picker("Activity Level", selection: $activityLevel) {
                    ForEach(ActivityLevel.allCases) { level in
                        Text(level.displayName).tag(level)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(TakalColors.surface))
            }
        }
    }

    private var proteinBudgetStep: some View {
        VStack(alignment: .leading, spacing: TakalSpacing.large) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Schedule, Budget & Protein")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(TakalColors.inkPrimary)
                Text("Pick which days to plan meals, your weekly peso budget, and protein preference.")
                    .font(.subheadline)
                    .foregroundStyle(TakalColors.inkSecondary)
            }

            VStack(alignment: .leading, spacing: TakalSpacing.medium) {
                Label("Days to Plan Meals", systemImage: "calendar")
                    .font(.headline)
                    .foregroundStyle(TakalColors.inkPrimary)

                PlanningDaysPickerView(selectedDays: $selectedPlannedDays)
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
                    Text("~\(TakalFormatters.php(weeklyBudgetPHP / Double(max(selectedPlannedDays.count, 1))))/day")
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
                        .focused($isBudgetFieldFocused)
                        .accessibilityLabel("Weekly grocery budget in Philippine pesos")
                        .accessibilityIdentifier("onboarding.budgetTextField")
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

                    if !budgetText.isEmpty && budgetText != "0" {
                        Button("Clear", systemImage: "xmark.circle.fill") {
                            budgetText = "0"
                            weeklyBudgetPHP = 0
                            sliderBudgetPHP = 0
                        }
                        .labelStyle(.iconOnly)
                        .foregroundStyle(TakalColors.inkSecondary)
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
                            isBudgetFieldFocused ? TakalColors.accentPrimary : TakalColors.borderSubtle,
                            lineWidth: isBudgetFieldFocused ? 1.5 : 1
                        )
                )
            }
            .takalCard()

            VStack(alignment: .leading, spacing: TakalSpacing.medium) {
                Toggle("Set custom daily protein target", isOn: $useCustomProtein)
                    .tint(TakalColors.accentPrimary)

                if useCustomProtein {
                    HStack {
                        Text("Daily Protein")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Text("\(Int(customProteinG)) g")
                            .font(.headline)
                            .monospacedDigit()
                            .foregroundStyle(TakalColors.accentPrimary)
                    }
                    Slider(value: $customProteinG, in: 60...220, step: 5)
                        .tint(TakalColors.accentPrimary)
                } else {
                    Text("Recommended for your profile: \(Int(computedTargets.proteinG)) g protein per day.")
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(TakalColors.inkSecondary)
                }
            }
            .takalCard()
        }
    }

    private var allergiesStep: some View {
        VStack(alignment: .leading, spacing: TakalSpacing.large) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Allergies & Exclusions")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(TakalColors.inkPrimary)
                Text("Recipes containing selected allergens are automatically filtered out of your meal plan.")
                    .font(.subheadline)
                    .foregroundStyle(TakalColors.inkSecondary)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 10)], spacing: 10) {
                ForEach(commonAllergens, id: \.self) { allergen in
                    let isSelected = selectedAllergens.contains(allergen)
                    Button {
                        if isSelected {
                            selectedAllergens.remove(allergen)
                        } else {
                            selectedAllergens.insert(allergen)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isSelected ? "checkmark.circle.fill" : "plus.circle")
                            Text(allergen)
                                .font(.subheadline.weight(.medium))
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(isSelected ? TakalColors.accentOnPrimary : TakalColors.inkPrimary)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(isSelected ? TakalColors.accentPrimary : TakalColors.surface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(TakalColors.borderSubtle, lineWidth: isSelected ? 0 : 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var summaryStep: some View {
        let targets = computedTargets
        return VStack(alignment: .leading, spacing: TakalSpacing.large) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Your Daily Targets")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(TakalColors.inkPrimary)
                Text("You can adjust these anytime in the You tab.")
                    .font(.subheadline)
                    .foregroundStyle(TakalColors.inkSecondary)
            }

            VStack(spacing: TakalSpacing.standard) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Daily Calories")
                            .font(.subheadline)
                            .foregroundStyle(TakalColors.inkSecondary)
                        Text("\(targets.dailyCalories) kcal")
                            .font(.title.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(TakalColors.accentPrimary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("Weekly Budget")
                            .font(.subheadline)
                            .foregroundStyle(TakalColors.inkSecondary)
                        Text(TakalFormatters.php(weeklyBudgetPHP))
                            .font(.title3.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(TakalColors.accentWarmText)
                    }
                }

                Divider()

                HStack {
                    macroChip(title: "Protein", value: "\(Int(targets.proteinG)) g")
                    Spacer()
                    macroChip(title: "Carbs", value: "\(Int(targets.carbsG)) g")
                    Spacer()
                    macroChip(title: "Fat", value: "\(Int(targets.fatG)) g")
                }

                if targets.floorApplied {
                    Label(
                        "A safe adult calorie floor was applied to protect your baseline energy needs.",
                        systemImage: "shield.checkered"
                    )
                    .font(.caption)
                    .foregroundStyle(TakalColors.accentPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .takalCard()

            VStack(alignment: .leading, spacing: 6) {
                Label("General Wellness Estimate", systemImage: "info.circle")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(TakalColors.inkPrimary)
                Text("Takal provides nutrition estimates for healthy adults (18+) and is not medical advice. Consult a registered nutritionist-dietitian or physician for clinical dietary needs.")
                    .font(.caption)
                    .foregroundStyle(TakalColors.inkSecondary)
            }
            .takalCard()
        }
    }

    private func featureRow(symbol: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(TakalColors.accentPrimary)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(TakalColors.inkPrimary)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(TakalColors.inkSecondary)
            }
        }
    }

    private func macroChip(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(TakalColors.inkSecondary)
            Text(value)
                .font(.headline)
                .monospacedDigit()
                .foregroundStyle(TakalColors.inkPrimary)
        }
    }

    private func finishOnboarding() {
        let targets = computedTargets
        profile.displayName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Ka-Takal" : name.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.sex = sex
        profile.age = age
        profile.heightCm = heightCm
        profile.weightKg = weightKg
        profile.activityLevel = activityLevel
        profile.goal = goal
        profile.dailyCalorieTarget = targets.dailyCalories
        profile.dailyProteinTargetG = targets.proteinG
        profile.dailyCarbsTargetG = targets.carbsG
        profile.dailyFatTargetG = targets.fatG
        profile.weeklyBudgetPHP = weeklyBudgetPHP
        profile.plannedDayIndices = selectedPlannedDays.sorted()
        profile.excludedAllergens = Array(selectedAllergens).sorted()
        profile.onboardingCompleted = true
        profile.updatedAt = .now

        try? modelContext.save()
        container.generateWeeklyPlan(seedOffset: 0)
    }
}
