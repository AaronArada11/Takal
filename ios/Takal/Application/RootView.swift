import SwiftData
import SwiftUI

public struct RootView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.scenePhase) private var scenePhase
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
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            switch url.host {
            case "import":
                let sharedText = components?.queryItems?.first(where: { $0.name == "text" || $0.name == "url" })?.value?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if let sharedText, !sharedText.isEmpty {
                    container.pendingSharePayload = SharedImportPayload(
                        rawText: sharedText,
                        sourceURL: RecipeImportParser.extractFirstURL(from: sharedText)
                    )
                } else {
                    container.checkPendingShareImport()
                }
                container.showImportSheet = true
            case "today":
                container.selectedTab = .today
            case "log":
                container.selectedTab = .log
            case "swap":
                container.selectedTab = .planner
                if let slotRaw = components?.queryItems?.first(where: { $0.name == "slot" })?.value,
                   let slot = MealSlot(rawValue: slotRaw) {
                    container.pendingSwapSlot = slot
                }
            default:
                break
            }
        }
        .onAppear {
            container.checkPendingShareImport()
            if container.pendingSharePayload != nil {
                container.showImportSheet = true
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active else { return }
            container.checkPendingShareImport()
            if container.pendingSharePayload != nil {
                container.showImportSheet = true
            }
        }
        .sheet(isPresented: $bindableContainer.showImportSheet) {
            ImportRecipeSheet(initialInput: container.consumePendingShareImport() ?? "")
        }
    }
}
