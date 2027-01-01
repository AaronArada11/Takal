import SwiftData
import SwiftUI
import UserNotifications

private final class NotificationActionDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    var container: AppContainer?

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let actionIdentifier = response.actionIdentifier
        let content = response.notification.request.content
        let title = content.title
        let body = content.body
        let slotRaw = content.userInfo["slot"] as? String
        let plannedMealID = content.userInfo["plannedMealID"] as? String
        let isTest = content.userInfo["isTest"] as? String

        var safeUserInfo: [String: String] = [:]
        if let slotRaw { safeUserInfo["slot"] = slotRaw }
        if let plannedMealID { safeUserInfo["plannedMealID"] = plannedMealID }
        if let isTest { safeUserInfo["isTest"] = isTest }

        let targetContainer = container
        await MainActor.run {
            targetContainer?.handleNotificationAction(
                actionIdentifier: actionIdentifier,
                title: title,
                body: body,
                userInfo: safeUserInfo
            )
        }
    }
}

@main
public struct TakalApp: App {
    @State private var container = AppContainer()
    @State private var notificationDelegate = NotificationActionDelegate()

    public init() {}

    public var body: some Scene {
        WindowGroup {
            RootView()
                .environment(container)
                .modelContainer(container.modelContainer)
                .task {
                    guard !container.isUITesting else { return }
                    notificationDelegate.container = container
                    UNUserNotificationCenter.current().delegate = notificationDelegate
                    container.reminderScheduler.registerCategories()
                    container.rescheduleMealReminders()
                }
        }
    }
}
