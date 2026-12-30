import SwiftData
import SwiftUI

public struct RootView: View {
    @Environment(AppContainer.self) private var container
    @Query private var profiles: [UserProfileRecord]

    public init() {}

    private var activeProfile: UserProfileRecord? {
        profiles.first
    }

    public var body: some View {
        @Bindable var bindableContainer = container

        Group {
            if let profile = activeProfile, !profile.onboardingCompleted {
                OnboardingView(profile: profile)
            } else {
                TabView(selection: $bindableContainer.selectedTab) {
                    Tab("Today", systemImage: "sun.max.fill", value: RootTab.today) {
                        TodayDashboardView()
                    }

                    Tab("Planner", systemImage: "calendar", value: RootTab.planner) {
                        MealPlannerView()
                    }

                    Tab("Log", systemImage: "plus.circle.fill", value: RootTab.log) {
                        FoodLogView()
                    }

                    Tab("Grocery", systemImage: "basket.fill", value: RootTab.grocery) {
                        GroceryListView()
                    }

                    Tab("You", systemImage: "person.crop.circle.fill", value: RootTab.you) {
                        ProfileView()
                    }
                }
                .tint(TakalColors.accentPrimary)
            }
        }
        .background(TakalColors.canvas.ignoresSafeArea())
        .onOpenURL { url in
            guard url.scheme == "takal" else { return }
            if url.host == "import" {
                container.checkPendingShareImport()
                container.showImportSheet = true
            }
        }
        .sheet(isPresented: $bindableContainer.showImportSheet) {
            ImportRecipeSheet(initialInput: container.consumePendingShareImport() ?? "")
        }
    }
}
