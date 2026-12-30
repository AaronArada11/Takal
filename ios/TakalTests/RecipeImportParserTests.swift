import XCTest
@testable import Takal

final class RecipeImportParserTests: XCTestCase {
    func testParsesTikTokCaptionAndCalculatesDeterministicNutrition() {
        let caption = """
        High-Protein Chicken Adobo Meal Prep (4 servings)
        https://www.tiktok.com/@filipinofit/video/123456
        Ingredients: 500g chicken, soy sauce, vinegar, garlic, and cooked rice.
        """

        let draft = RecipeImportParser.parse(input: caption)
        XCTAssertEqual(draft.servings, 4)
        XCTAssertEqual(draft.sourceURL, "https://www.tiktok.com/@filipinofit/video/123456")
        XCTAssertGreaterThanOrEqual(draft.ingredients.count, 4)
        XCTAssertGreaterThan(draft.perServingNutrition.calories, 150)
        XCTAssertGreaterThan(draft.perServingNutrition.proteinG, 20)
    }
}
