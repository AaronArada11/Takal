import XCTest
@testable import Takal

final class MealReminderSchedulerTests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        return cal
    }

    private func makeDate(year: Int, month: Int, day: Int, hour: Int, minute: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    func testDisabledSettingsProduceNoDrafts() {
        let settings = MealReminderSettings(isEnabled: false)
        let now = makeDate(year: 2027, month: 1, day: 4, hour: 6, minute: 0) // Monday
        let drafts = MealReminderScheduler.buildUpcomingDrafts(
            settings: settings,
            plannedMeals: [],
            plannedDayIndices: Set(0...6),
            alreadyLoggedSlotsToday: [],
            remainingProteinTodayG: 50,
            now: now,
            calendar: calendar
        )
        XCTAssertTrue(drafts.isEmpty)
    }

    func testSkipsLoggedSlotsPastTimesAndQuietDays() {
        var settings = MealReminderSettings(isEnabled: true, eveningProteinCheckEnabled: true)
        settings.setConfig(MealReminderSlotConfig(enabled: true, hour: 7, minute: 30), for: .breakfast)
        settings.setConfig(MealReminderSlotConfig(enabled: true, hour: 12, minute: 0), for: .lunch)
        settings.setConfig(MealReminderSlotConfig(enabled: true, hour: 15, minute: 30), for: .merienda)
        settings.setConfig(MealReminderSlotConfig(enabled: true, hour: 19, minute: 0), for: .dinner)

        // Monday 2027-01-04 at 10:00 (breakfast time already passed)
        let now = makeDate(year: 2027, month: 1, day: 4, hour: 10, minute: 0)
        let mondayLunch = PlannedMealNotificationInfo(
            dayIndex: 0,
            slot: .lunch,
            plannedMealID: "pm-1",
            recipeID: "fil-chicken-adobo",
            title: "Chicken Adobo",
            calories: 480,
            proteinG: 38,
            isLoggedToday: false
        )

        // Plan only Mon (0) and Wed (2); lunch already logged today
        let drafts = MealReminderScheduler.buildUpcomingDrafts(
            settings: settings,
            plannedMeals: [mondayLunch],
            plannedDayIndices: [0, 2],
            alreadyLoggedSlotsToday: [.lunch],
            remainingProteinTodayG: 42,
            now: now,
            calendar: calendar
        )

        // Monday should only have merienda, dinner, and evening protein check-in
        let mondayDrafts = drafts.filter { $0.dateComponents.day == 4 }
        XCTAssertEqual(mondayDrafts.map(\.title), [
            "Time for Merienda",
            "Time for Dinner",
            "Protein check-in"
        ])
        XCTAssertTrue(drafts.filter { $0.dateComponents.day == 5 }.isEmpty, "Tuesday should be skipped (quiet day)")

        // Wednesday should have all 4 meal reminders
        let wedDrafts = drafts.filter { $0.dateComponents.day == 6 }
        XCTAssertEqual(wedDrafts.count, 4)
    }

    func testPersonalizesNotificationBodyWithPlannedMeal() {
        let settings = MealReminderSettings(isEnabled: true, eveningProteinCheckEnabled: false)
        let now = makeDate(year: 2027, month: 1, day: 4, hour: 9, minute: 0) // Monday
        let lunch = PlannedMealNotificationInfo(
            dayIndex: 0,
            slot: .lunch,
            plannedMealID: "pm-lunch",
            recipeID: "fil-tinolang-manok",
            title: "Tinolang Manok",
            calories: 390,
            proteinG: 34,
            isLoggedToday: false
        )

        let drafts = MealReminderScheduler.buildUpcomingDrafts(
            settings: settings,
            plannedMeals: [lunch],
            plannedDayIndices: [0],
            alreadyLoggedSlotsToday: [],
            remainingProteinTodayG: 5,
            now: now,
            calendar: calendar
        )

        let lunchDraft = drafts.first { $0.userInfo["slot"] == MealSlot.lunch.rawValue }
        XCTAssertEqual(lunchDraft?.title, "Time for Lunch")
        XCTAssertEqual(lunchDraft?.body, "Tinolang Manok · 390 kcal · 34g protein")
        XCTAssertEqual(lunchDraft?.userInfo["plannedMealID"], "pm-lunch")
    }

    func testProteinCheckInSkippedWhenTargetAlmostMet() {
        let settings = MealReminderSettings(isEnabled: true, eveningProteinCheckEnabled: true)
        let now = makeDate(year: 2027, month: 1, day: 4, hour: 19, minute: 30)
        let drafts = MealReminderScheduler.buildUpcomingDrafts(
            settings: settings,
            plannedMeals: [],
            plannedDayIndices: [0],
            alreadyLoggedSlotsToday: [],
            remainingProteinTodayG: 12,
            now: now,
            calendar: calendar
        )
        XCTAssertFalse(drafts.contains { $0.categoryIdentifier == MealReminderIdentifiers.proteinCheckCategory })
    }

    func testSettingsPersistenceAndRescheduleUsesInjectedCenter() async {
        let suiteName = "com.takal.tests.reminders.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let center = NoOpNotificationCenterManager(status: .authorized)
        let scheduler = MealReminderScheduler(center: center, defaults: defaults, calendar: calendar)

        var settings = MealReminderSettings(isEnabled: true, eveningProteinCheckEnabled: true)
        settings.setConfig(MealReminderSlotConfig(enabled: false, hour: 15, minute: 30), for: .merienda)
        scheduler.saveSettings(settings)

        let loaded = scheduler.loadSettings()
        XCTAssertEqual(loaded, settings)
        XCTAssertEqual(loaded.enabledSlotCount, 3)

        let now = makeDate(year: 2027, month: 1, day: 4, hour: 6, minute: 0)
        await scheduler.reschedule(
            plannedMeals: [],
            plannedDayIndices: [0],
            alreadyLoggedSlotsToday: [],
            remainingProteinTodayG: 40,
            now: now
        )
        // Breakfast, Lunch, Dinner, and Evening protein check-in
        XCTAssertEqual(center.scheduledRequests.count, 4)

        await scheduler.cancelAll()
        XCTAssertTrue(center.scheduledRequests.isEmpty)
    }
}
