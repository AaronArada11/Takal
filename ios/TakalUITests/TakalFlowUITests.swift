import XCTest

@MainActor
final class TakalFlowUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testCoreEndToEndUserJourney() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitesting"]
        app.launch()

        // 1. Onboarding -> Skip or Continue through to main app
        let skipButton = app.buttons["onboarding.skipButton"]
        XCTAssertTrue(skipButton.waitForExistence(timeout: 5), "Onboarding should appear on fresh launch")
        skipButton.tap()

        // 2. Today Dashboard -> Log Meal and un-log via Logged button
        XCTAssertTrue(app.navigationBars["Today"].waitForExistence(timeout: 5))
        let quickLogButton = app.buttons["today.quickLogButton"]
        XCTAssertTrue(quickLogButton.exists)

        let breakfastLogButton = app.buttons["today.logMeal.breakfast"]
        XCTAssertTrue(breakfastLogButton.waitForExistence(timeout: 5))
        XCTAssertEqual(breakfastLogButton.label, "Log Meal")
        breakfastLogButton.tap()
        XCTAssertEqual(breakfastLogButton.label, "Logged")
        breakfastLogButton.tap()
        XCTAssertEqual(breakfastLogButton.label, "Log Meal")

        // 3. Weekly Planner tab
        app.tabBars.buttons["Planner"].tap()
        XCTAssertTrue(app.navigationBars["Planner"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["planner.generateWeekButton"].exists)

        // 4. Grocery tab
        app.tabBars.buttons["Grocery"].tap()
        XCTAssertTrue(app.navigationBars["Grocery"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["grocery.pantryButton"].exists)

        // 5. Log tab
        app.tabBars.buttons["Log"].tap()
        XCTAssertTrue(app.navigationBars["Log"].waitForExistence(timeout: 5))

        // 6. You tab -> Personal Cookbook
        app.tabBars.buttons["You"].tap()
        XCTAssertTrue(app.navigationBars["You"].waitForExistence(timeout: 5))
        let cookbookLink = app.buttons["you.cookbookLink"]
        XCTAssertTrue(cookbookLink.waitForExistence(timeout: 3))
        cookbookLink.tap()
        XCTAssertTrue(app.navigationBars["Cookbook"].waitForExistence(timeout: 5))
    }
}
