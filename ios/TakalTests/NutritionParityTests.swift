import Foundation
import XCTest
@testable import Takal

final class NutritionParityTests: XCTestCase {
    private struct ParityFixtures: Decodable {
        struct BMRCase: Decodable {
            let name: String
            let sex: String
            let weight_kg: Double
            let height_cm: Double
            let age: Int
            let expected_bmr: Double
        }

        struct TDEECase: Decodable {
            let name: String
            let sex: String
            let weight_kg: Double
            let height_cm: Double
            let age: Int
            let activity_level: String
            let goal: String
            let expected_bmr: Double
            let expected_tdee: Double
            let expected_calorie_target: Int
        }

        struct DailyBalanceCase: Decodable {
            let name: String
            let target_calories: Double
            let target_protein_g: Double
            let consumed_calories: Double
            let consumed_protein_g: Double
            let expected_remaining_calories: Double
            let expected_remaining_protein_g: Double
        }

        let bmr_cases: [BMRCase]
        let tdee_cases: [TDEECase]
        let daily_balance_cases: [DailyBalanceCase]
    }

    private func loadFixtures() throws -> ParityFixtures {
        // Resolve shared/nutrition_parity_fixtures.json relative to this source file
        let thisFileURL = URL(fileURLWithPath: #filePath)
        let repoRoot = thisFileURL
            .deletingLastPathComponent() // TakalTests
            .deletingLastPathComponent() // ios
            .deletingLastPathComponent() // Takal
        let fixtureURL = repoRoot.appendingPathComponent("shared/nutrition_parity_fixtures.json")
        let data = try Data(contentsOf: fixtureURL)
        return try JSONDecoder().decode(ParityFixtures.self, from: data)
    }

    func testSharedBMRParityFixtures() throws {
        let fixtures = try loadFixtures()
        XCTAssertFalse(fixtures.bmr_cases.isEmpty)

        for item in fixtures.bmr_cases {
            let sex = try XCTUnwrap(BiologicalSex(rawValue: item.sex), "Unknown sex \(item.sex)")
            let actual = NutritionCalculator.calculateBMR(
                sex: sex,
                weightKg: item.weight_kg,
                heightCm: item.height_cm,
                age: item.age
            )
            XCTAssertEqual(actual, item.expected_bmr, accuracy: 0.001, "Failed BMR fixture \(item.name)")
        }
    }

    func testSharedTDEEAndCalorieTargetParityFixtures() throws {
        let fixtures = try loadFixtures()
        XCTAssertFalse(fixtures.tdee_cases.isEmpty)

        for item in fixtures.tdee_cases {
            let sex = try XCTUnwrap(BiologicalSex(rawValue: item.sex))
            let activity = try XCTUnwrap(ActivityLevel(rawValue: item.activity_level))
            let goal = try XCTUnwrap(FitnessGoal(rawValue: item.goal))

            let computed = NutritionCalculator.calculateTargets(
                sex: sex,
                weightKg: item.weight_kg,
                heightCm: item.height_cm,
                age: item.age,
                activityLevel: activity,
                goal: goal
            )

            XCTAssertEqual(computed.bmr, item.expected_bmr, accuracy: 0.001, "BMR mismatch on \(item.name)")
            XCTAssertEqual(computed.tdee, item.expected_tdee, accuracy: 0.001, "TDEE mismatch on \(item.name)")
            XCTAssertEqual(computed.dailyCalories, item.expected_calorie_target, "Target mismatch on \(item.name)")
        }
    }

    func testSharedDailyBalanceParityFixtures() throws {
        let fixtures = try loadFixtures()
        XCTAssertFalse(fixtures.daily_balance_cases.isEmpty)

        for item in fixtures.daily_balance_cases {
            let balance = NutritionCalculator.calculateDailyBalance(
                targetCalories: item.target_calories,
                targetProteinG: item.target_protein_g,
                consumedCalories: item.consumed_calories,
                consumedProteinG: item.consumed_protein_g
            )
            XCTAssertEqual(balance.remainingCalories, item.expected_remaining_calories, accuracy: 0.001, "Calories mismatch on \(item.name)")
            XCTAssertEqual(balance.remainingProteinG, item.expected_remaining_protein_g, accuracy: 0.001, "Protein mismatch on \(item.name)")
        }
    }

    func testSafeCalorieFloorAppliedForAggressiveDeficit() {
        let targets = NutritionCalculator.calculateTargets(
            sex: .female,
            weightKg: 48,
            heightCm: 152,
            age: 30,
            activityLevel: .sedentary,
            goal: .loseWeight
        )
        XCTAssertTrue(targets.floorApplied)
        XCTAssertGreaterThanOrEqual(targets.dailyCalories, 1200)
    }

    func testRecipeScalingProportional() {
        let perServing = NutritionSummary(calories: 485, proteinG: 39, carbsG: 44, fatG: 16, fiberG: 2)
        let scaled = NutritionCalculator.scaleRecipeNutrition(perServing: perServing, servings: 1.5)
        XCTAssertEqual(scaled.calories, 727.5, accuracy: 0.01)
        XCTAssertEqual(scaled.proteinG, 58.5, accuracy: 0.01)
        XCTAssertEqual(scaled.carbsG, 66.0, accuracy: 0.01)
        XCTAssertEqual(scaled.fatG, 24.0, accuracy: 0.01)
    }
}
