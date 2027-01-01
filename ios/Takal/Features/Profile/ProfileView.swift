import AuthenticationServices
import SwiftData
import SwiftUI

public struct ProfileView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.modelContext) private var modelContext
    @Query private var profiles: [UserProfileRecord]

    @State private var showResetConfirmation = false
    @State private var appleSignInStatus: String = "Local offline profile active"

    public init() {}

    private var profile: UserProfileRecord {
        profiles.first ?? UserProfileRecord()
    }

    public var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(profile.displayName)
                                    .font(.title3.weight(.bold))
                                    .foregroundStyle(TakalColors.inkPrimary)
                                Text("\(profile.goal.displayName) · \(profile.activityLevel.displayName)")
                                    .font(.subheadline)
                                    .foregroundStyle(TakalColors.inkSecondary)
                            }
                            Spacer()
                            TagPill(TakalFormatters.php(profile.weeklyBudgetPHP) + "/wk", systemImage: "pesosign.circle", tone: .warm)
                        }

                        HStack(spacing: 16) {
                            targetBadge(title: "Calories", value: "\(profile.dailyCalorieTarget) kcal")
                            targetBadge(title: "Protein", value: "\(Int(profile.dailyProteinTargetG)) g")
                            targetBadge(title: "Weight", value: "\(profile.weightKg.formatted(.number.precision(.fractionLength(1)))) kg")
                        }
                        .padding(.top, 4)
                    }
                    .padding(.vertical, 4)
                }

                Section("Planning & Preferences") {
                    NavigationLink {
                        MealPlanSettingsView(profile: profile)
                    } label: {
                        HStack {
                            Label("Meal Plan Days & Budget", systemImage: "calendar.badge.clock")
                            Spacer()
                            Text(profile.plannedDaysSummary)
                                .font(.subheadline)
                                .foregroundStyle(TakalColors.inkSecondary)
                        }
                    }
                    .accessibilityIdentifier("you.mealPlanSettingsLink")

                    NavigationLink {
                        FoodPreferencesView()
                    } label: {
                        HStack {
                            Label("Foods to Avoid / Less Often", systemImage: "hand.thumbsdown")
                            Spacer()
                            Text(profile.foodPreferencesSummary)
                                .font(.subheadline)
                                .foregroundStyle(TakalColors.inkSecondary)
                        }
                    }
                    .accessibilityIdentifier("you.foodPreferencesLink")

                    NavigationLink {
                        MealRemindersView()
                    } label: {
                        HStack {
                            Label("Meal Reminders", systemImage: "bell.badge")
                            Spacer()
                            Text(container.reminderSummary)
                                .font(.subheadline)
                                .foregroundStyle(container.reminderSummary == "Off" ? TakalColors.inkSecondary : TakalColors.accentPrimary)
                        }
                    }
                    .accessibilityIdentifier("you.mealRemindersLink")

                    NavigationLink {
                        AISettingsView()
                    } label: {
                        HStack {
                            Label("Gemini AI (On-Device)", systemImage: "sparkles")
                            Spacer()
                            Text(container.geminiClient.isConfigured ? "Active" : "Off")
                                .font(.subheadline)
                                .foregroundStyle(container.geminiClient.isConfigured ? TakalColors.accentPrimary : TakalColors.inkSecondary)
                        }
                    }
                    .accessibilityIdentifier("you.aiSettingsLink")
                }

                Section("Kitchen & Progress") {
                    NavigationLink {
                        ProgressChartsView()
                    } label: {
                        Label("Progress & Charts", systemImage: "chart.xyaxis.line")
                    }
                    .accessibilityIdentifier("you.progressLink")

                    NavigationLink {
                        CookbookView()
                    } label: {
                        Label("Personal Cookbook", systemImage: "book.closed.fill")
                    }
                    .accessibilityIdentifier("you.cookbookLink")

                    NavigationLink {
                        PantryView()
                    } label: {
                        Label("Pantry Staples", systemImage: "cabinet.fill")
                    }
                    .accessibilityIdentifier("you.pantryLink")
                }

                Section("Sync & Account") {
                    HStack {
                        Label("Sync Status", systemImage: "icloud")
                        Spacer()
                        Text(container.syncQueue.pendingCount == 0 ? "Up to date" : "\(container.syncQueue.pendingCount) pending")
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(TakalColors.inkSecondary)
                    }

                    Button("Sync Now", systemImage: "arrow.triangle.2.circlepath") {
                        Task {
                            await container.syncQueue.flush(in: modelContext)
                        }
                    }
                    .foregroundStyle(TakalColors.accentPrimary)

                    VStack(alignment: .leading, spacing: 8) {
                        SignInWithAppleButton(.signIn) { request in
                            request.requestedScopes = [.fullName, .email]
                        } onCompletion: { result in
                            switch result {
                            case .success:
                                appleSignInStatus = "Apple ID verified for cloud sync"
                            case .failure:
                                appleSignInStatus = "Continuing with local offline profile"
                            }
                        }
                        .frame(height: 44)

                        Text(appleSignInStatus)
                            .font(.caption)
                            .foregroundStyle(TakalColors.inkSecondary)
                    }
                    .padding(.vertical, 4)
                }

                Section("Data & Privacy") {
                    ShareLink(item: container.exportUserDataSummary()) {
                        Label("Export My Data", systemImage: "square.and.arrow.up")
                    }

                    Button("Reset Local Data", systemImage: "trash", role: .destructive) {
                        showResetConfirmation = true
                    }
                }

                Section("Health & Nutrition Notice") {
                    Text("Takal is designed for general adult (18+) meal planning and nutrition awareness. Calorie, macro, and Philippine peso cost estimates are informational and not medical or clinical dietary advice.")
                        .font(.caption)
                        .foregroundStyle(TakalColors.inkSecondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(TakalColors.canvas.ignoresSafeArea())
            .navigationTitle("You")
            .confirmationDialog(
                "Reset all local Takal data?",
                isPresented: $showResetConfirmation,
                titleVisibility: .visible
            ) {
                Button("Reset Everything", role: .destructive) {
                    container.resetAllLocalData()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This clears your local meal plans, logs, and custom recipes and restores the starter Filipino catalog.")
            }
        }
    }

    private func targetBadge(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(TakalColors.inkSecondary)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(TakalColors.accentPrimary)
        }
    }
}
