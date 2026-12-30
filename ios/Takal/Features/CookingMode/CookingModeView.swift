import Combine
import SwiftUI
import UIKit

public struct CookingModeView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss

    public let recipe: RecipeRecord
    public let servings: Double

    @State private var currentStepIndex: Int = 0
    @State private var checkedIngredients: Set<String> = []
    @State private var remainingTimerSeconds: Int = 0
    @State private var timerRunning: Bool = false
    @State private var hapticTrigger: Int = 0
    @State private var showLogAfterCookingAlert: Bool = false

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    public init(recipe: RecipeRecord, servings: Double) {
        self.recipe = recipe
        self.servings = servings
    }

    private var steps: [RecipeStepItem] {
        recipe.steps
    }

    private var currentStep: RecipeStepItem? {
        guard steps.indices.contains(currentStepIndex) else { return nil }
        return steps[currentStepIndex]
    }

    private var scaleFactor: Double {
        servings / Double(max(recipe.defaultServings, 1))
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: TakalSpacing.large) {
                    if let step = currentStep {
                        stepSpotlightCard(step)
                    }

                    timerCard
                    ingredientsChecklistCard
                    completionActions
                }
                .padding(TakalSpacing.standard)
            }
            .background(TakalColors.canvas.ignoresSafeArea())
            .navigationTitle("Cooking Mode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .onAppear {
                UIApplication.shared.isIdleTimerDisabled = true
                loadTimerForCurrentStep()
            }
            .onDisappear {
                UIApplication.shared.isIdleTimerDisabled = false
            }
            .onReceive(ticker) { _ in
                guard timerRunning, remainingTimerSeconds > 0 else { return }
                remainingTimerSeconds -= 1
                if remainingTimerSeconds == 0 {
                    timerRunning = false
                    hapticTrigger += 1
                }
            }
            .sensoryFeedback(.success, trigger: hapticTrigger)
            .alert("Meal Prepared", isPresented: $showLogAfterCookingAlert) {
                Button("Log 1 Serving Now") {
                    container.logQuickFood(
                        title: recipe.title,
                        slot: .lunch,
                        servings: 1.0,
                        calories: recipe.caloriesPerServing,
                        proteinG: recipe.proteinPerServingG,
                        carbsG: recipe.carbsPerServingG,
                        fatG: recipe.fatPerServingG,
                        isEstimate: false,
                        recipeID: recipe.id
                    )
                    dismiss()
                }
                Button("Not Yet", role: .cancel) {
                    dismiss()
                }
            } message: {
                Text("Would you like to log 1 consumed serving of \(recipe.title) (\(Int(recipe.caloriesPerServing.rounded())) kcal) to today's Food Log?")
            }
        }
    }

    private func stepSpotlightCard(_ step: RecipeStepItem) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                TagPill("Step \(step.stepNumber) of \(steps.count)", systemImage: "flame.fill", tone: .primary)
                Spacer()
                TagPill("Screen Awake", systemImage: "sun.max.fill", tone: .neutral)
            }

            Text(step.instruction)
                .font(.title3.weight(.semibold))
                .foregroundStyle(TakalColors.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 12) {
                Button("Previous") {
                    if currentStepIndex > 0 {
                        currentStepIndex -= 1
                        loadTimerForCurrentStep()
                        hapticTrigger += 1
                    }
                }
                .buttonStyle(TakalSecondaryButtonStyle())
                .disabled(currentStepIndex == 0)

                Spacer()

                Button("Next Step") {
                    if currentStepIndex < steps.count - 1 {
                        currentStepIndex += 1
                        loadTimerForCurrentStep()
                        hapticTrigger += 1
                    }
                }
                .buttonStyle(TakalSecondaryButtonStyle())
                .disabled(currentStepIndex >= steps.count - 1)
            }
        }
        .takalCard()
    }

    private var timerCard: some View {
        let minutes = remainingTimerSeconds / 60
        let seconds = remainingTimerSeconds % 60
        let formatted = String(format: "%02d:%02d", minutes, seconds)

        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Step Timer")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(TakalColors.inkSecondary)
                Text(formatted)
                    .font(.title2.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(TakalColors.inkPrimary)
            }

            Spacer()

            Button(timerRunning ? "Pause" : "Start", systemImage: timerRunning ? "pause.fill" : "play.fill") {
                if remainingTimerSeconds == 0 {
                    remainingTimerSeconds = 300
                }
                timerRunning.toggle()
            }
            .buttonStyle(TakalSecondaryButtonStyle())

            Button("Reset", systemImage: "arrow.counterclockwise") {
                timerRunning = false
                loadTimerForCurrentStep()
            }
            .labelStyle(.iconOnly)
            .frame(minWidth: 44, minHeight: 44)
            .foregroundStyle(TakalColors.inkSecondary)
        }
        .takalCard()
    }

    private var ingredientsChecklistCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Scaled Ingredients (\(Int(servings)) servings)")
                .font(.headline)
                .foregroundStyle(TakalColors.inkPrimary)

            ForEach(recipe.ingredients) { item in
                let isChecked = checkedIngredients.contains(item.id)
                Button {
                    if isChecked {
                        checkedIngredients.remove(item.id)
                    } else {
                        checkedIngredients.insert(item.id)
                    }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isChecked ? TakalColors.accentPrimary : TakalColors.inkSecondary)
                        Text(item.name)
                            .strikethrough(isChecked)
                            .foregroundStyle(isChecked ? TakalColors.inkSecondary : TakalColors.inkPrimary)
                        Spacer()
                        Text(TakalFormatters.quantity(item.amount * scaleFactor, unit: item.unit))
                            .font(.subheadline.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(TakalColors.inkSecondary)
                    }
                    .frame(minHeight: 36)
                }
                .buttonStyle(.plain)
            }
        }
        .takalCard()
    }

    private var completionActions: some View {
        Button("Mark Prepared", systemImage: "checkmark.seal.fill") {
            hapticTrigger += 1
            showLogAfterCookingAlert = true
        }
        .buttonStyle(TakalPrimaryButtonStyle())
    }

    private func loadTimerForCurrentStep() {
        timerRunning = false
        remainingTimerSeconds = currentStep?.timerSeconds ?? 0
    }
}
