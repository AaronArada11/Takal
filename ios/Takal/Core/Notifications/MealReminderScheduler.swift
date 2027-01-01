import Foundation
import UserNotifications

public struct MealReminderSlotConfig: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var hour: Int
    public var minute: Int

    public init(enabled: Bool = true, hour: Int, minute: Int) {
        self.enabled = enabled
        self.hour = min(max(hour, 0), 23)
        self.minute = min(max(minute, 0), 59)
    }

    public static func defaultConfig(for slot: MealSlot) -> MealReminderSlotConfig {
        switch slot {
        case .breakfast: MealReminderSlotConfig(enabled: true, hour: 7, minute: 30)
        case .lunch: MealReminderSlotConfig(enabled: true, hour: 12, minute: 0)
        case .merienda: MealReminderSlotConfig(enabled: true, hour: 15, minute: 30)
        case .dinner: MealReminderSlotConfig(enabled: true, hour: 19, minute: 0)
        }
    }

    public func dateForPicker(calendar: Calendar = .current) -> Date {
        let components = DateComponents(hour: hour, minute: minute)
        return calendar.date(from: components) ?? .now
    }

    public mutating func update(from date: Date, calendar: Calendar = .current) {
        let comps = calendar.dateComponents([.hour, .minute], from: date)
        hour = min(max(comps.hour ?? hour, 0), 23)
        minute = min(max(comps.minute ?? minute, 0), 59)
    }

    public var formattedTime: String {
        let date = dateForPicker()
        return date.formatted(date: .omitted, time: .shortened)
    }
}

public struct MealReminderSettings: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var eveningProteinCheckEnabled: Bool
    public var eveningCheckHour: Int
    public var eveningCheckMinute: Int
    public var slots: [String: MealReminderSlotConfig]

    public init(
        isEnabled: Bool = false,
        eveningProteinCheckEnabled: Bool = true,
        eveningCheckHour: Int = 20,
        eveningCheckMinute: Int = 30,
        slots: [String: MealReminderSlotConfig]? = nil
    ) {
        self.isEnabled = isEnabled
        self.eveningProteinCheckEnabled = eveningProteinCheckEnabled
        self.eveningCheckHour = min(max(eveningCheckHour, 0), 23)
        self.eveningCheckMinute = min(max(eveningCheckMinute, 0), 59)
        if let slots {
            self.slots = slots
        } else {
            var defaults: [String: MealReminderSlotConfig] = [:]
            for slot in MealSlot.allCases {
                defaults[slot.rawValue] = MealReminderSlotConfig.defaultConfig(for: slot)
            }
            self.slots = defaults
        }
    }

    public func config(for slot: MealSlot) -> MealReminderSlotConfig {
        slots[slot.rawValue] ?? MealReminderSlotConfig.defaultConfig(for: slot)
    }

    public mutating func setConfig(_ config: MealReminderSlotConfig, for slot: MealSlot) {
        slots[slot.rawValue] = config
    }

    public var enabledSlotCount: Int {
        guard isEnabled else { return 0 }
        return MealSlot.allCases.filter { config(for: $0).enabled }.count
    }

    public var eveningCheckDateForPicker: Date {
        Calendar.current.date(from: DateComponents(hour: eveningCheckHour, minute: eveningCheckMinute)) ?? .now
    }

    public mutating func updateEveningCheckTime(from date: Date, calendar: Calendar = .current) {
        let comps = calendar.dateComponents([.hour, .minute], from: date)
        eveningCheckHour = min(max(comps.hour ?? eveningCheckHour, 0), 23)
        eveningCheckMinute = min(max(comps.minute ?? eveningCheckMinute, 0), 59)
    }

    public var summaryLabel: String {
        guard isEnabled else { return "Off" }
        let count = enabledSlotCount
        if count == 0 && !eveningProteinCheckEnabled {
            return "Off"
        }
        return count == 4 ? "All meals" : "\(count) meals"
    }
}

public struct PlannedMealNotificationInfo: Equatable, Sendable {
    public let dayIndex: Int
    public let slot: MealSlot
    public let plannedMealID: String
    public let recipeID: String
    public let title: String
    public let calories: Int
    public let proteinG: Int
    public let isLoggedToday: Bool

    public init(
        dayIndex: Int,
        slot: MealSlot,
        plannedMealID: String,
        recipeID: String,
        title: String,
        calories: Int,
        proteinG: Int,
        isLoggedToday: Bool
    ) {
        self.dayIndex = dayIndex
        self.slot = slot
        self.plannedMealID = plannedMealID
        self.recipeID = recipeID
        self.title = title
        self.calories = calories
        self.proteinG = proteinG
        self.isLoggedToday = isLoggedToday
    }
}

public struct MealReminderDraft: Equatable, Sendable {
    public let identifier: String
    public let categoryIdentifier: String
    public let title: String
    public let body: String
    public let dateComponents: DateComponents
    public let userInfo: [String: String]

    public init(
        identifier: String,
        categoryIdentifier: String,
        title: String,
        body: String,
        dateComponents: DateComponents,
        userInfo: [String: String] = [:]
    ) {
        self.identifier = identifier
        self.categoryIdentifier = categoryIdentifier
        self.title = title
        self.body = body
        self.dateComponents = dateComponents
        self.userInfo = userInfo
    }
}

public enum MealReminderIdentifiers {
    public static let requestPrefix = "takal.reminder."
    public static let mealCategory = "TAKAL_MEAL_REMINDER"
    public static let proteinCheckCategory = "TAKAL_PROTEIN_CHECKIN"
    public static let logAction = "TAKAL_ACTION_LOG"
    public static let snooze15Action = "TAKAL_ACTION_SNOOZE_15"
    public static let swapAction = "TAKAL_ACTION_SWAP"
    public static let settingsDefaultsKey = "takal.meal_reminders.settings"
    public static let eveningProteinThresholdG: Double = 15.0
}

public protocol NotificationCenterManaging: Sendable {
    func authorizationStatus() async -> UNAuthorizationStatus
    func requestAuthorization() async -> Bool
    func setNotificationCategories(_ categories: Set<UNNotificationCategory>)
    func pendingIdentifiers() async -> [String]
    func removePendingRequests(withIdentifiers identifiers: [String])
    func add(_ request: UNNotificationRequest) async throws
}

public struct SystemNotificationCenterManager: NotificationCenterManaging {
    public init() {}

    public func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    public func requestAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    public func setNotificationCategories(_ categories: Set<UNNotificationCategory>) {
        UNUserNotificationCenter.current().setNotificationCategories(categories)
    }

    public func pendingIdentifiers() async -> [String] {
        await UNUserNotificationCenter.current().pendingNotificationRequests().map(\.identifier)
    }

    public func removePendingRequests(withIdentifiers identifiers: [String]) {
        guard !identifiers.isEmpty else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    public func add(_ request: UNNotificationRequest) async throws {
        try await UNUserNotificationCenter.current().add(request)
    }
}

public final class NoOpNotificationCenterManager: NotificationCenterManaging, @unchecked Sendable {
    public private(set) var scheduledRequests: [UNNotificationRequest] = []
    public private(set) var removedIdentifiers: [String] = []
    public var stubbedStatus: UNAuthorizationStatus
    public var stubbedGrant: Bool

    public init(status: UNAuthorizationStatus = .authorized, grant: Bool = true) {
        self.stubbedStatus = status
        self.stubbedGrant = grant
    }

    public func authorizationStatus() async -> UNAuthorizationStatus { stubbedStatus }
    public func requestAuthorization() async -> Bool { stubbedGrant }
    public func setNotificationCategories(_ categories: Set<UNNotificationCategory>) {}

    public func pendingIdentifiers() async -> [String] {
        scheduledRequests.map(\.identifier)
    }

    public func removePendingRequests(withIdentifiers identifiers: [String]) {
        let removeSet = Set(identifiers)
        removedIdentifiers.append(contentsOf: identifiers)
        scheduledRequests.removeAll { removeSet.contains($0.identifier) }
    }

    public func add(_ request: UNNotificationRequest) async throws {
        scheduledRequests.removeAll { $0.identifier == request.identifier }
        scheduledRequests.append(request)
    }
}

public final class MealReminderScheduler: @unchecked Sendable {
    private let center: NotificationCenterManaging
    private let defaults: UserDefaults
    private let calendar: Calendar

    public init(
        center: NotificationCenterManaging = SystemNotificationCenterManager(),
        defaults: UserDefaults = .standard,
        calendar: Calendar = .current
    ) {
        self.center = center
        self.defaults = defaults
        self.calendar = calendar
    }

    // MARK: - Settings Persistence

    public func loadSettings() -> MealReminderSettings {
        guard let data = defaults.data(forKey: MealReminderIdentifiers.settingsDefaultsKey),
              let decoded = try? JSONDecoder().decode(MealReminderSettings.self, from: data) else {
            return MealReminderSettings()
        }
        return decoded
    }

    public func saveSettings(_ settings: MealReminderSettings) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: MealReminderIdentifiers.settingsDefaultsKey)
    }

    // MARK: - Categories & Authorization

    public func registerCategories() {
        let logAction = UNNotificationAction(
            identifier: MealReminderIdentifiers.logAction,
            title: "Log It",
            options: []
        )
        let snoozeAction = UNNotificationAction(
            identifier: MealReminderIdentifiers.snooze15Action,
            title: "Snooze 15 min",
            options: []
        )
        let swapAction = UNNotificationAction(
            identifier: MealReminderIdentifiers.swapAction,
            title: "Swap Meal",
            options: [.foreground]
        )

        let mealCategory = UNNotificationCategory(
            identifier: MealReminderIdentifiers.mealCategory,
            actions: [logAction, snoozeAction, swapAction],
            intentIdentifiers: [],
            options: []
        )

        let proteinCategory = UNNotificationCategory(
            identifier: MealReminderIdentifiers.proteinCheckCategory,
            actions: [snoozeAction],
            intentIdentifiers: [],
            options: []
        )

        center.setNotificationCategories([mealCategory, proteinCategory])
    }

    public func authorizationStatus() async -> UNAuthorizationStatus {
        await center.authorizationStatus()
    }

    public func requestAuthorization() async -> Bool {
        await center.requestAuthorization()
    }

    // MARK: - Pure Draft Builder (Unit-Testable)

    public static func buildUpcomingDrafts(
        settings: MealReminderSettings,
        plannedMeals: [PlannedMealNotificationInfo],
        plannedDayIndices: Set<Int>,
        alreadyLoggedSlotsToday: Set<MealSlot>,
        remainingProteinTodayG: Double,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [MealReminderDraft] {
        guard settings.isEnabled else { return [] }

        var drafts: [MealReminderDraft] = []
        let activeDays = plannedDayIndices.isEmpty ? Set(0...6) : plannedDayIndices

        for dayOffset in 0..<7 {
            guard let targetDate = calendar.date(byAdding: .day, value: dayOffset, to: now) else { continue }
            let weekdayIndex = weekdayIndex(for: targetDate, calendar: calendar)
            guard activeDays.contains(weekdayIndex) else { continue }

            let ymd = calendar.dateComponents([.year, .month, .day], from: targetDate)
            let dayMeals = plannedMeals.filter { $0.dayIndex == weekdayIndex }

            for slot in MealSlot.allCases {
                let config = settings.config(for: slot)
                guard config.enabled else { continue }

                if dayOffset == 0 && alreadyLoggedSlotsToday.contains(slot) {
                    continue
                }

                var triggerComponents = ymd
                triggerComponents.hour = config.hour
                triggerComponents.minute = config.minute
                triggerComponents.second = 0

                guard let fireDate = calendar.date(from: triggerComponents), fireDate > now else {
                    continue
                }

                let matchingMeal = dayMeals.first { $0.slot == slot }
                if dayOffset == 0, matchingMeal?.isLoggedToday == true {
                    continue
                }

                let title = "Time for \(slot.displayName)"
                let body: String
                var userInfo: [String: String] = [
                    "slot": slot.rawValue,
                    "dayIndex": String(weekdayIndex)
                ]

                if let meal = matchingMeal {
                    body = "\(meal.title) · \(meal.calories) kcal · \(meal.proteinG)g protein"
                    userInfo["plannedMealID"] = meal.plannedMealID
                    userInfo["recipeID"] = meal.recipeID
                } else {
                    body = "Log your \(slot.displayName.lowercased()) to stay on track with your goals."
                }

                let id = "\(MealReminderIdentifiers.requestPrefix)\(ymd.year ?? 0)\(ymd.month ?? 0)\(ymd.day ?? 0).\(slot.rawValue)"
                drafts.append(
                    MealReminderDraft(
                        identifier: id,
                        categoryIdentifier: MealReminderIdentifiers.mealCategory,
                        title: title,
                        body: body,
                        dateComponents: triggerComponents,
                        userInfo: userInfo
                    )
                )
            }

            if dayOffset == 0,
               settings.eveningProteinCheckEnabled,
               remainingProteinTodayG > MealReminderIdentifiers.eveningProteinThresholdG {
                var checkComponents = ymd
                checkComponents.hour = settings.eveningCheckHour
                checkComponents.minute = settings.eveningCheckMinute
                checkComponents.second = 0

                if let fireDate = calendar.date(from: checkComponents), fireDate > now {
                    let remaining = Int(remainingProteinTodayG.rounded())
                    let id = "\(MealReminderIdentifiers.requestPrefix)protein.\(ymd.year ?? 0)\(ymd.month ?? 0)\(ymd.day ?? 0)"
                    drafts.append(
                        MealReminderDraft(
                            identifier: id,
                            categoryIdentifier: MealReminderIdentifiers.proteinCheckCategory,
                            title: "Protein check-in",
                            body: "You have \(remaining)g of protein left today. A quick high-protein snack can help you hit your target.",
                            dateComponents: checkComponents,
                            userInfo: ["type": "protein_checkin"]
                        )
                    )
                }
            }
        }

        return drafts.sorted { lhs, rhs in
            let lDate = calendar.date(from: lhs.dateComponents) ?? .distantFuture
            let rDate = calendar.date(from: rhs.dateComponents) ?? .distantFuture
            return lDate < rDate
        }
    }

    public static func weekdayIndex(for date: Date, calendar: Calendar = .current) -> Int {
        // Calendar weekday: 1 = Sun, 2 = Mon ... 7 = Sat -> 0 = Mon ... 6 = Sun
        let weekday = calendar.component(.weekday, from: date)
        return (weekday + 5) % 7
    }

    // MARK: - Scheduling Operations

    public func cancelAll() async {
        let existing = await center.pendingIdentifiers()
        let ours = existing.filter { $0.hasPrefix(MealReminderIdentifiers.requestPrefix) }
        center.removePendingRequests(withIdentifiers: ours)
    }

    public func reschedule(
        settings: MealReminderSettings? = nil,
        plannedMeals: [PlannedMealNotificationInfo],
        plannedDayIndices: Set<Int>,
        alreadyLoggedSlotsToday: Set<MealSlot>,
        remainingProteinTodayG: Double,
        now: Date = .now
    ) async {
        let activeSettings = settings ?? loadSettings()
        await cancelAll()

        guard activeSettings.isEnabled else { return }

        let status = await center.authorizationStatus()
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }

        let drafts = Self.buildUpcomingDrafts(
            settings: activeSettings,
            plannedMeals: plannedMeals,
            plannedDayIndices: plannedDayIndices,
            alreadyLoggedSlotsToday: alreadyLoggedSlotsToday,
            remainingProteinTodayG: remainingProteinTodayG,
            now: now,
            calendar: calendar
        )

        for draft in drafts {
            let content = UNMutableNotificationContent()
            content.title = draft.title
            content.body = draft.body
            content.sound = .default
            content.categoryIdentifier = draft.categoryIdentifier
            content.userInfo = draft.userInfo

            let trigger = UNCalendarNotificationTrigger(dateMatching: draft.dateComponents, repeats: false)
            let request = UNNotificationRequest(identifier: draft.identifier, content: content, trigger: trigger)
            try? await center.add(request)
        }
    }

    public func scheduleSnooze(
        title: String,
        body: String,
        userInfo: [String: String],
        minutes: Int = 15
    ) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = MealReminderIdentifiers.mealCategory
        content.userInfo = userInfo

        let seconds = TimeInterval(max(60, minutes * 60))
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
        let id = "\(MealReminderIdentifiers.requestPrefix)snooze.\(UUID().uuidString.prefix(8))"
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        try? await center.add(request)
    }

    public func sendTestReminder(delaySeconds: TimeInterval = 3) async throws {
        let content = UNMutableNotificationContent()
        content.title = "Time for Lunch (Test)"
        content.body = "Chicken Adobo · 480 kcal · 38g protein"
        content.sound = .default
        content.categoryIdentifier = MealReminderIdentifiers.mealCategory
        content.userInfo = ["slot": MealSlot.lunch.rawValue, "isTest": "true"]

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, delaySeconds), repeats: false)
        let id = "\(MealReminderIdentifiers.requestPrefix)test.\(UUID().uuidString.prefix(8))"
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        try await center.add(request)
    }
}
