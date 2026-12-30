import Foundation
import SwiftData
import XCTest
@testable import Takal

private final class MockAPIClient: TakalAPIClientProtocol, @unchecked Sendable {
    var shouldFail: Bool = true
    private let lock = NSLock()
    private(set) var receivedIdempotencyKeys: [String] = []

    func checkHealth() async -> Bool { !shouldFail }

    func sendMutation(
        method: String,
        path: String,
        body: Data?,
        idempotencyKey: String
    ) async throws {
        lock.withLock {
            receivedIdempotencyKeys.append(idempotencyKey)
        }
        if shouldFail {
            throw APIError.offline
        }
    }
}

@MainActor
final class SyncQueueManagerTests: XCTestCase {
    func testEnqueueAndFlushWithIdempotencyKey() async throws {
        let container = try TakalModelContainer.make(inMemory: true)
        let context = container.mainContext
        let mockAPI = MockAPIClient()
        mockAPI.shouldFail = true

        let manager = SyncQueueManager(apiClient: mockAPI)
        manager.enqueue(method: "POST", path: "/food-logs", in: context)
        XCTAssertEqual(manager.pendingCount, 1)

        // Flush while offline retains mutation and increments retry count
        await manager.flush(in: context)
        XCTAssertEqual(manager.pendingCount, 1)
        XCTAssertEqual(mockAPI.receivedIdempotencyKeys.count, 1)

        // Go online and flush again -> same idempotency key sent, queue drains to 0
        mockAPI.shouldFail = false
        await manager.flush(in: context)
        XCTAssertEqual(manager.pendingCount, 0)
        XCTAssertEqual(mockAPI.receivedIdempotencyKeys.count, 2)
        XCTAssertEqual(mockAPI.receivedIdempotencyKeys[0], mockAPI.receivedIdempotencyKeys[1])
    }

    func testTogglePlannedMealLogAndUnlog() throws {
        let appContainer = AppContainer(isUITesting: true)
        let context = appContainer.mainContext
        let todayIndex = AppContainer.currentWeekdayIndex()

        let meals = try context.fetch(FetchDescriptor<PlannedMealRecord>())
        let recipes = try context.fetch(FetchDescriptor<RecipeRecord>())
        let meal = try XCTUnwrap(meals.first(where: { $0.dayIndex == todayIndex }))
        let recipe = try XCTUnwrap(recipes.first(where: { $0.id == meal.recipeID }))

        XCTAssertFalse(meal.isLoggedToday)
        XCTAssertEqual(try context.fetch(FetchDescriptor<FoodLogRecord>()).count, 0)

        // First press: logs the meal
        appContainer.togglePlannedMealLog(meal, recipe: recipe)
        XCTAssertTrue(meal.isLoggedToday)
        let loggedEntries = try context.fetch(FetchDescriptor<FoodLogRecord>())
        XCTAssertEqual(loggedEntries.count, 1)
        XCTAssertEqual(loggedEntries.first?.plannedMealID, meal.id)

        // Second press ("Logged"): un-logs the meal instead of adding it again
        appContainer.togglePlannedMealLog(meal, recipe: recipe)
        XCTAssertFalse(meal.isLoggedToday)
        XCTAssertEqual(try context.fetch(FetchDescriptor<FoodLogRecord>()).count, 0)

        // Re-logging and deleting from the Log tab also resets isLoggedToday
        appContainer.togglePlannedMealLog(meal, recipe: recipe)
        XCTAssertTrue(meal.isLoggedToday)
        let relogged = try XCTUnwrap(try context.fetch(FetchDescriptor<FoodLogRecord>()).first)
        appContainer.deleteFoodLog(relogged)
        XCTAssertFalse(meal.isLoggedToday)
        XCTAssertEqual(try context.fetch(FetchDescriptor<FoodLogRecord>()).count, 0)
    }
}
