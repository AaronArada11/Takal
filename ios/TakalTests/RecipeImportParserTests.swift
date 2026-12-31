import XCTest
@testable import Takal

private final class MockImportURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

final class RecipeImportParserTests: XCTestCase {
    private func makeMockSession(
        handler: @escaping (URLRequest) throws -> (HTTPURLResponse, Data)
    ) -> URLSession {
        MockImportURLProtocol.handler = handler
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockImportURLProtocol.self]
        return URLSession(configuration: config)
    }

    override func tearDown() {
        MockImportURLProtocol.handler = nil
        super.tearDown()
    }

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
        XCTAssertNil(draft.warningMessage)
    }

    func testShortTikTokURLDoesNotProduceOpaqueSlugOrFabricatedIngredients() async {
        let session = makeMockSession { request in
            let url = request.url!
            let response = HTTPURLResponse(url: url, statusCode: 403, httpVersion: nil, headerFields: nil)!
            return (response, Data())
        }

        let draft = await RecipeImportParser.parseAsync(
            input: "https://vt.tiktok.com/ysjhvgfmhj/",
            session: session
        )

        XCTAssertNotEqual(draft.title.lowercased(), "ysjhvgfmhj")
        XCTAssertEqual(draft.title, "Imported TikTok Recipe")
        XCTAssertTrue(draft.ingredients.isEmpty, "Must not fabricate placeholder ingredients")
        XCTAssertNotNil(draft.warningMessage)
    }

    func testParseAsyncFetchesTikTokOEmbedAndExtractsCaptionIngredients() async {
        let session = makeMockSession { request in
            let url = request.url!
            if url.host == "vt.tiktok.com" {
                let canonical = URL(string: "https://www.tiktok.com/@pinoychef/video/7456789012")!
                let response = HTTPURLResponse(url: canonical, statusCode: 200, httpVersion: nil, headerFields: nil)!
                return (response, Data())
            }
            if url.host == "www.tiktok.com" && url.path == "/oembed" {
                let json = """
                {
                  "title": "High Protein Tofu Sisig (3 servings) Ingredients: 300g tokwa, 1 onion, 2 tbsp soy sauce, 3 calamansi #filipinofood #fyp",
                  "author_name": "pinoychef"
                }
                """
                let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
                return (response, Data(json.utf8))
            }
            let response = HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: nil)!
            return (response, Data())
        }

        let draft = await RecipeImportParser.parseAsync(
            input: "https://vt.tiktok.com/ZSyjhvgfmhj/",
            session: session
        )

        XCTAssertTrue(draft.title.contains("High Protein Tofu Sisig"))
        XCTAssertFalse(draft.title.contains("#fyp"))
        XCTAssertEqual(draft.servings, 3)
        XCTAssertEqual(draft.sourceAttribution, "Imported from TikTok · @pinoychef")
        XCTAssertGreaterThanOrEqual(draft.ingredients.count, 3)
        let tofu = draft.ingredients.first { $0.name.contains("Tofu") }
        XCTAssertEqual(tofu?.grams, 300)
        XCTAssertNil(draft.warningMessage)
    }

    func testParseAsyncExtractsSchemaOrgJSONLDRecipeFromWebsite() async {
        let html = """
        <html><head>
        <script type="application/ld+json">
        {
          "@context": "https://schema.org",
          "@graph": [
            {
              "@type": "Recipe",
              "name": "Classic Chicken Tinola",
              "recipeYield": "4 servings",
              "recipeIngredient": [
                "500 g chicken breast",
                "20 g ginger",
                "2 tbsp fish sauce",
                "50 g malunggay"
              ],
              "recipeInstructions": [
                {"@type": "HowToStep", "text": "Saute ginger and garlic until fragrant."},
                {"@type": "HowToStep", "text": "Simmer chicken with fish sauce and add malunggay."}
              ]
            }
          ]
        }
        </script>
        </head><body></body></html>
        """

        let session = makeMockSession { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(html.utf8))
        }

        let draft = await RecipeImportParser.parseAsync(
            input: "https://panlasangpinoy.com/classic-chicken-tinola/",
            session: session
        )

        XCTAssertEqual(draft.title, "Classic Chicken Tinola")
        XCTAssertEqual(draft.servings, 4)
        XCTAssertEqual(draft.ingredients.count, 4)
        XCTAssertEqual(draft.steps.count, 2)
        XCTAssertGreaterThanOrEqual(draft.titleConfidence, 0.9)
        XCTAssertNil(draft.warningMessage)
    }

    func testParseAsyncFallsBackToOpenGraphMetadata() async {
        let html = """
        <html><head>
        <meta property="og:title" content="Garlic Bangus Silog | Pinoy Kitchen" />
        <meta property="og:description" content="Serves 2. Ingredients: 400g bangus, 2 eggs, 2 tasa rice, 4 cloves garlic." />
        </head><body></body></html>
        """

        let session = makeMockSession { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(html.utf8))
        }

        let draft = await RecipeImportParser.parseAsync(
            input: "https://example.com/recipes/bangus-silog",
            session: session
        )

        XCTAssertEqual(draft.title, "Garlic Bangus Silog")
        XCTAssertEqual(draft.servings, 2)
        XCTAssertGreaterThanOrEqual(draft.ingredients.count, 3)
        XCTAssertNil(draft.warningMessage)
    }

    func testBlocksLocalhostAndPrivateIPURLs() async {
        let session = makeMockSession { request in
            XCTFail("Should never send network request to private URL: \(request.url!)")
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data())
        }

        for blocked in ["http://127.0.0.1:8000/secret", "http://localhost/admin", "http://192.168.1.1/router"] {
            let draft = await RecipeImportParser.parseAsync(input: blocked, session: session)
            XCTAssertTrue(draft.ingredients.isEmpty)
            XCTAssertNotNil(draft.warningMessage)
        }
    }

    func testParsesFilipinoQuantitiesAndUnits() {
        let text = """
        Budget Chicken Rice Bowl
        500g chicken breast
        2 tasa rice
        3 tbsp soy sauce
        4 cloves garlic
        """
        let draft = RecipeImportParser.parse(input: text)
        XCTAssertEqual(draft.ingredients.first(where: { $0.name == "Chicken Breast" })?.grams, 500)
        XCTAssertEqual(draft.ingredients.first(where: { $0.name == "White Rice (Cooked)" })?.grams, 320)
        XCTAssertEqual(draft.ingredients.first(where: { $0.name == "Soy Sauce (Toyo)" })?.grams, 45)
        XCTAssertEqual(draft.ingredients.first(where: { $0.name == "Garlic (Bawang)" })?.grams, 20)
    }

    func testParseAsyncExtractsTikTokUniversalDataCaptionFromShortLink() async {
        let universalHTML = """
        <html><head></head><body>
        <script id="__UNIVERSAL_DATA_FOR_REHYDRATION__" type="application/json">
        {
          "__DEFAULT_SCOPE__": {
            "webapp.reflow.video.detail": {
              "itemInfo": {
                "itemStruct": {
                  "desc": "Creamy Lemon Chicken — simple chicken recipes! INGREDIENTS - 400gr chicken thigh fillet - 25-30gr butter - 1 tbsp flour - 300ml milk - 1 lemon juice - 1 tbsp honey #creamylemonchicken",
                  "author": { "uniqueId": "madebythewa" }
                }
              }
            }
          }
        }
        </script>
        </body></html>
        """

        let session = makeMockSession { request in
            let finalURL = URL(string: "https://www.tiktok.com/@madebythewa/video/7647909556240076033")!
            let response = HTTPURLResponse(url: finalURL, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(universalHTML.utf8))
        }

        let draft = await RecipeImportParser.parseAsync(
            input: "https://vt.tiktok.com/YSJkTMwA7p/",
            session: session
        )

        XCTAssertTrue(draft.title.contains("Creamy Lemon Chicken"))
        XCTAssertEqual(draft.sourceAttribution, "Imported from TikTok · @madebythewa")
        XCTAssertNil(draft.warningMessage)
        XCTAssertEqual(draft.ingredients.first(where: { $0.name == "Chicken Thigh" })?.grams, 400)
        XCTAssertEqual(draft.ingredients.first(where: { $0.name == "Butter" })?.grams, 28)
        XCTAssertEqual(draft.ingredients.first(where: { $0.name == "All-Purpose Flour" })?.grams, 15)
        XCTAssertEqual(draft.ingredients.first(where: { $0.name == "Milk / Yogurt" })?.grams, 300)
        XCTAssertGreaterThanOrEqual(draft.ingredients.count, 5)
    }
}
