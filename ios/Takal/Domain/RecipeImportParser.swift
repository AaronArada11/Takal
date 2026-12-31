import Foundation

public struct ParsedImportIngredient: Identifiable, Equatable, Sendable {
    public let id: String
    public var name: String
    public var grams: Double
    public var measureLabel: String
    public var caloriesPer100g: Double
    public var proteinPer100g: Double
    public var carbsPer100g: Double
    public var fatPer100g: Double
    public var confidence: Double

    public init(
        id: String = UUID().uuidString,
        name: String,
        grams: Double,
        measureLabel: String,
        caloriesPer100g: Double,
        proteinPer100g: Double,
        carbsPer100g: Double,
        fatPer100g: Double,
        confidence: Double
    ) {
        self.id = id
        self.name = name
        self.grams = grams
        self.measureLabel = measureLabel
        self.caloriesPer100g = caloriesPer100g
        self.proteinPer100g = proteinPer100g
        self.carbsPer100g = carbsPer100g
        self.fatPer100g = fatPer100g
        self.confidence = confidence
    }
}

public struct ParsedRecipeDraft: Equatable, Sendable {
    public var title: String
    public var titleConfidence: Double
    public var sourceURL: String?
    public var sourceAttribution: String
    public var servings: Int
    public var servingsConfidence: Double
    public var ingredients: [ParsedImportIngredient]
    public var steps: [String]
    public var estimatedCostPerServingPHP: Double
    public var warningMessage: String?

    public init(
        title: String,
        titleConfidence: Double,
        sourceURL: String?,
        sourceAttribution: String,
        servings: Int,
        servingsConfidence: Double,
        ingredients: [ParsedImportIngredient],
        steps: [String],
        estimatedCostPerServingPHP: Double,
        warningMessage: String? = nil
    ) {
        self.title = title
        self.titleConfidence = titleConfidence
        self.sourceURL = sourceURL
        self.sourceAttribution = sourceAttribution
        self.servings = servings
        self.servingsConfidence = servingsConfidence
        self.ingredients = ingredients
        self.steps = steps
        self.estimatedCostPerServingPHP = estimatedCostPerServingPHP
        self.warningMessage = warningMessage
    }

    public var perServingNutrition: NutritionSummary {
        let divisor = Double(max(servings, 1))
        let totals = ingredients.reduce(NutritionSummary.zero) { acc, item in
            let factor = item.grams / 100.0
            return acc + NutritionSummary(
                calories: item.caloriesPer100g * factor,
                proteinG: item.proteinPer100g * factor,
                carbsG: item.carbsPer100g * factor,
                fatG: item.fatPer100g * factor,
                fiberG: 1.0 * factor
            )
        }
        return totals.scaled(by: 1.0 / divisor)
    }
}

public enum RecipeImportPlatform: String, Sendable {
    case tiktok
    case instagram
    case facebook
    case youtube
    case website
    case manualCaption

    public var displayName: String {
        switch self {
        case .tiktok: "TikTok"
        case .instagram: "Instagram"
        case .facebook: "Facebook"
        case .youtube: "YouTube"
        case .website: "Website"
        case .manualCaption: "Caption / Text"
        }
    }
}

public enum RecipeImportParser {
    private struct NutrientTemplate: Sendable {
        let keywords: [String]
        let name: String
        let defaultGrams: Double
        let gramsPerPiece: Double
        let kcal: Double
        let protein: Double
        let carbs: Double
        let fat: Double
    }

    internal struct ExtractedWebRecipe: Sendable {
        var title: String?
        var servings: Int?
        var ingredientLines: [String]
        var steps: [String]
        var description: String?
        var author: String?
        var isStructuredJSONLD: Bool
    }

    private static let maxFetchBytes = 1_500_000

    private static let shortLinkHosts: Set<String> = [
        "vt.tiktok.com",
        "vm.tiktok.com",
        "youtu.be",
        "fb.watch",
        "instagr.am",
        "bit.ly",
        "tinyurl.com",
        "t.co",
        "goo.gl"
    ]

    private static let genericPathSegments: Set<String> = [
        "video", "reel", "reels", "p", "watch", "shorts", "share", "post", "posts", "t", "v", "s"
    ]

    private static let templates: [NutrientTemplate] = [
        NutrientTemplate(keywords: ["chicken breast", "pitso ng manok", "pitso"], name: "Chicken Breast", defaultGrams: 400, gramsPerPiece: 175, kcal: 165, protein: 31, carbs: 0, fat: 3.6),
        NutrientTemplate(keywords: ["chicken thigh", "hita ng manok"], name: "Chicken Thigh", defaultGrams: 400, gramsPerPiece: 130, kcal: 209, protein: 26, carbs: 0, fat: 10.9),
        NutrientTemplate(keywords: ["chicken", "manok"], name: "Chicken Breast/Thigh", defaultGrams: 500, gramsPerPiece: 150, kcal: 165, protein: 26, carbs: 0, fat: 6),
        NutrientTemplate(keywords: ["pork belly", "liempo"], name: "Pork Belly (Liempo)", defaultGrams: 400, gramsPerPiece: 120, kcal: 395, protein: 14, carbs: 0, fat: 37),
        NutrientTemplate(keywords: ["pork", "baboy", "kasim", "giniling"], name: "Pork Shoulder (Kasim)", defaultGrams: 400, gramsPerPiece: 120, kcal: 242, protein: 21, carbs: 0, fat: 17),
        NutrientTemplate(keywords: ["beef", "baka", "tapa", "brisket"], name: "Lean Beef Sirloin", defaultGrams: 400, gramsPerPiece: 120, kcal: 195, protein: 26, carbs: 0, fat: 10),
        NutrientTemplate(keywords: ["shrimp", "hipon", "prawns"], name: "Shrimp (Hipon)", defaultGrams: 250, gramsPerPiece: 15, kcal: 99, protein: 24, carbs: 0.2, fat: 0.3),
        NutrientTemplate(keywords: ["bangus", "milkfish"], name: "Milkfish (Bangus)", defaultGrams: 400, gramsPerPiece: 350, kcal: 148, protein: 21, carbs: 0, fat: 6.7),
        NutrientTemplate(keywords: ["tilapia", "galunggong", "fish", "isda", "salmon"], name: "Fish (Tilapia / Bangus)", defaultGrams: 400, gramsPerPiece: 250, kcal: 128, protein: 26, carbs: 0, fat: 2.7),
        NutrientTemplate(keywords: ["tuna", "sardines", "sardinas"], name: "Canned Tuna / Sardines", defaultGrams: 155, gramsPerPiece: 155, kcal: 132, protein: 24, carbs: 1, fat: 3),
        NutrientTemplate(keywords: ["tofu", "tokwa"], name: "Firm Tofu (Tokwa)", defaultGrams: 300, gramsPerPiece: 100, kcal: 144, protein: 15.8, carbs: 3.5, fat: 8.7),
        NutrientTemplate(keywords: ["egg", "eggs", "itlog"], name: "Chicken Eggs", defaultGrams: 120, gramsPerPiece: 60, kcal: 143, protein: 12.6, carbs: 0.7, fat: 9.5),
        NutrientTemplate(keywords: ["brown rice"], name: "Brown Rice (Cooked)", defaultGrams: 300, gramsPerPiece: 160, kcal: 112, protein: 2.6, carbs: 23.5, fat: 0.9),
        NutrientTemplate(keywords: ["rice", "kanin", "bigas"], name: "White Rice (Cooked)", defaultGrams: 300, gramsPerPiece: 160, kcal: 130, protein: 2.7, carbs: 28, fat: 0.3),
        NutrientTemplate(keywords: ["oats", "oatmeal"], name: "Rolled Oats", defaultGrams: 80, gramsPerPiece: 40, kcal: 389, protein: 16.9, carbs: 66.3, fat: 6.9),
        NutrientTemplate(keywords: ["pasta", "spaghetti", "noodles", "pancit", "bihon", "canton"], name: "Noodles / Pasta", defaultGrams: 200, gramsPerPiece: 100, kcal: 158, protein: 5.8, carbs: 31, fat: 0.9),
        NutrientTemplate(keywords: ["pandesal", "bread", "tinapay"], name: "Pandesal / Bread", defaultGrams: 100, gramsPerPiece: 35, kcal: 274, protein: 9.0, carbs: 51, fat: 3.5),
        NutrientTemplate(keywords: ["munggo", "mung beans", "mung"], name: "Mung Beans (Munggo)", defaultGrams: 200, gramsPerPiece: 100, kcal: 347, protein: 24, carbs: 63, fat: 1.2),
        NutrientTemplate(keywords: ["sweet potato", "kamote"], name: "Sweet Potato (Kamote)", defaultGrams: 250, gramsPerPiece: 150, kcal: 86, protein: 1.6, carbs: 20.1, fat: 0.1),
        NutrientTemplate(keywords: ["potato", "potatoes", "patatas"], name: "Potato (Patatas)", defaultGrams: 200, gramsPerPiece: 150, kcal: 77, protein: 2.0, carbs: 17.5, fat: 0.1),
        NutrientTemplate(keywords: ["eggplant", "talong"], name: "Eggplant (Talong)", defaultGrams: 250, gramsPerPiece: 120, kcal: 25, protein: 1, carbs: 5.9, fat: 0.2),
        NutrientTemplate(keywords: ["kangkong", "water spinach", "spinach"], name: "Water Spinach (Kangkong)", defaultGrams: 150, gramsPerPiece: 150, kcal: 19, protein: 2.6, carbs: 3.1, fat: 0.2),
        NutrientTemplate(keywords: ["malunggay", "moringa"], name: "Moringa Leaves (Malunggay)", defaultGrams: 50, gramsPerPiece: 50, kcal: 64, protein: 9.4, carbs: 8.3, fat: 1.4),
        NutrientTemplate(keywords: ["squash", "kalabasa"], name: "Squash (Kalabasa)", defaultGrams: 250, gramsPerPiece: 250, kcal: 26, protein: 1.0, carbs: 6.5, fat: 0.1),
        NutrientTemplate(keywords: ["cabbage", "repolyo", "pechay", "bok choy"], name: "Cabbage / Pechay", defaultGrams: 150, gramsPerPiece: 150, kcal: 25, protein: 1.3, carbs: 5.8, fat: 0.1),
        NutrientTemplate(keywords: ["carrot", "carrots"], name: "Carrot", defaultGrams: 100, gramsPerPiece: 70, kcal: 41, protein: 0.9, carbs: 9.6, fat: 0.2),
        NutrientTemplate(keywords: ["tomato", "tomatoes", "kamatis"], name: "Tomato (Kamatis)", defaultGrams: 120, gramsPerPiece: 90, kcal: 18, protein: 0.9, carbs: 3.9, fat: 0.2),
        NutrientTemplate(keywords: ["onion", "onions", "sibuyas"], name: "Onion (Sibuyas)", defaultGrams: 80, gramsPerPiece: 80, kcal: 40, protein: 1.1, carbs: 9.3, fat: 0.1),
        NutrientTemplate(keywords: ["garlic", "bawang"], name: "Garlic (Bawang)", defaultGrams: 20, gramsPerPiece: 5, kcal: 149, protein: 6.4, carbs: 33, fat: 0.5),
        NutrientTemplate(keywords: ["ginger", "luya"], name: "Ginger (Luya)", defaultGrams: 20, gramsPerPiece: 20, kcal: 80, protein: 1.8, carbs: 17.8, fat: 0.8),
        NutrientTemplate(keywords: ["calamansi", "kalamansi", "lemon", "lime"], name: "Calamansi", defaultGrams: 30, gramsPerPiece: 15, kcal: 29, protein: 1.1, carbs: 9.3, fat: 0.3),
        NutrientTemplate(keywords: ["coconut milk", "gata"], name: "Coconut Milk (Gata)", defaultGrams: 200, gramsPerPiece: 200, kcal: 230, protein: 2.3, carbs: 5.5, fat: 23.8),
        NutrientTemplate(keywords: ["soy sauce", "toyo"], name: "Soy Sauce (Toyo)", defaultGrams: 45, gramsPerPiece: 15, kcal: 53, protein: 8, carbs: 5, fat: 0.1),
        NutrientTemplate(keywords: ["oyster sauce"], name: "Oyster Sauce", defaultGrams: 30, gramsPerPiece: 15, kcal: 51, protein: 1.4, carbs: 10.9, fat: 0.3),
        NutrientTemplate(keywords: ["fish sauce", "patis"], name: "Fish Sauce (Patis)", defaultGrams: 30, gramsPerPiece: 15, kcal: 35, protein: 5.1, carbs: 3.6, fat: 0),
        NutrientTemplate(keywords: ["vinegar", "suka"], name: "Cane Vinegar (Suka)", defaultGrams: 45, gramsPerPiece: 15, kcal: 18, protein: 0, carbs: 0.1, fat: 0),
        NutrientTemplate(keywords: ["butter", "margarine"], name: "Butter", defaultGrams: 20, gramsPerPiece: 15, kcal: 717, protein: 0.9, carbs: 0.1, fat: 81),
        NutrientTemplate(keywords: ["oil", "mantika"], name: "Cooking Oil", defaultGrams: 15, gramsPerPiece: 15, kcal: 884, protein: 0, carbs: 0, fat: 100),
        NutrientTemplate(keywords: ["cheese", "keso"], name: "Cheese", defaultGrams: 50, gramsPerPiece: 28, kcal: 350, protein: 22, carbs: 3, fat: 28),
        NutrientTemplate(keywords: ["milk", "gatas", "yogurt"], name: "Milk / Yogurt", defaultGrams: 200, gramsPerPiece: 240, kcal: 61, protein: 3.2, carbs: 4.8, fat: 3.3),
        NutrientTemplate(keywords: ["heavy cream", "all-purpose cream", "all purpose cream", "cream"], name: "Cream", defaultGrams: 100, gramsPerPiece: 100, kcal: 292, protein: 2.5, carbs: 3.0, fat: 30.0),
        NutrientTemplate(keywords: ["all-purpose flour", "flour", "harina"], name: "All-Purpose Flour", defaultGrams: 30, gramsPerPiece: 15, kcal: 364, protein: 10.3, carbs: 76.3, fat: 1.0),
        NutrientTemplate(keywords: ["cornstarch", "corn starch"], name: "Cornstarch", defaultGrams: 15, gramsPerPiece: 15, kcal: 381, protein: 0.3, carbs: 91.3, fat: 0.1),
        NutrientTemplate(keywords: ["sugar", "asukal", "honey"], name: "Sugar / Honey", defaultGrams: 15, gramsPerPiece: 12, kcal: 387, protein: 0, carbs: 100, fat: 0),
        NutrientTemplate(keywords: ["banana", "saba"], name: "Saba Banana", defaultGrams: 120, gramsPerPiece: 90, kcal: 89, protein: 1.1, carbs: 22.8, fat: 0.3),
    ]

    // MARK: - Public API

    public static func detectPlatform(urlString: String?) -> RecipeImportPlatform {
        guard let urlString, let host = URL(string: urlString)?.host?.lowercased() else {
            return .manualCaption
        }
        if host.contains("tiktok.com") {
            return .tiktok
        }
        if host.contains("instagram.com") || host.contains("instagr.am") {
            return .instagram
        }
        if host.contains("facebook.com") || host.contains("fb.watch") || host.contains("fb.com") {
            return .facebook
        }
        if host.contains("youtube.com") || host.contains("youtu.be") {
            return .youtube
        }
        return .website
    }

    public static func extractFirstURL(from input: String) -> String? {
        let pattern = #"https?://[^\s<>\"'\)\]]+"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(input.startIndex..<input.endIndex, in: input)
        guard let match = regex.firstMatch(in: input, options: [], range: range),
              let swiftRange = Range(match.range, in: input) else {
            return nil
        }
        var candidate = String(input[swiftRange])
        while let last = candidate.last, ".,;:!?".contains(last) {
            candidate.removeLast()
        }
        return URL(string: candidate) != nil ? candidate : nil
    }

    public static func isSafeExternalURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            return false
        }
        guard url.user == nil && url.password == nil else {
            return false
        }
        guard let host = url.host?.lowercased(), !host.isEmpty else {
            return false
        }
        if host == "localhost" || host.hasSuffix(".local") || host.hasSuffix(".internal") || host == "::1" || host == "0.0.0.0" {
            return false
        }
        // Block private IPv4 literals
        let parts = host.split(separator: ".").compactMap { Int($0) }
        if parts.count == 4 {
            let (a, b) = (parts[0], parts[1])
            if a == 10 || a == 127 || a == 0 {
                return false
            }
            if a == 169 && b == 254 {
                return false
            }
            if a == 192 && b == 168 {
                return false
            }
            if a == 172 && (16...31).contains(b) {
                return false
            }
        }
        return true
    }

    /// Async entry point that fetches remote metadata (TikTok/YouTube oEmbed, Schema.org JSON-LD,
    /// OpenGraph meta tags) whenever a URL is present, optionally uses Gemini for unstructured
    /// caption/transcript extraction while keeping nutrition math deterministic, and falls back
    /// to local caption parsing without fabricating placeholder ingredients.
    public static func parseAsync(
        input: String,
        session: URLSession = .shared,
        llmClient: GeminiLLMClientProtocol? = nil
    ) async -> ParsedRecipeDraft {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let detectedURLString = extractFirstURL(from: trimmed),
              let url = URL(string: detectedURLString) else {
            if let llmClient, llmClient.isConfigured,
               let aiDraft = await extractWithLLM(
                   text: trimmed,
                   sourceURL: nil,
                   platform: .manualCaption,
                   preferredTitle: nil,
                   author: nil,
                   llmClient: llmClient
               ) {
                return aiDraft
            }
            return parse(input: trimmed)
        }

        let platform = detectPlatform(urlString: detectedURLString)
        let userTextWithoutURL = removeURL(detectedURLString, from: trimmed)

        guard isSafeExternalURL(url) else {
            return ParsedRecipeDraft(
                title: "Imported Recipe",
                titleConfidence: 0.40,
                sourceURL: detectedURLString,
                sourceAttribution: "Blocked invalid or private link",
                servings: 2,
                servingsConfidence: 0.50,
                ingredients: [],
                steps: [],
                estimatedCostPerServingPHP: 0,
                warningMessage: "Only public http/https links can be imported."
            )
        }

        var fetched: ExtractedWebRecipe?
        var resolvedURLString = detectedURLString
        var fetchFailedReason: String?

        do {
            switch platform {
            case .tiktok:
                let (canonicalURL, tikTokRecipe) = try await fetchTikTokRecipe(url: url, session: session)
                resolvedURLString = canonicalURL.absoluteString
                fetched = tikTokRecipe
            case .youtube:
                fetched = try await fetchYouTubeRecipe(url: url, session: session)
            case .website, .instagram, .facebook:
                let (finalURL, webRecipe) = try await fetchWebRecipe(url: url, session: session)
                resolvedURLString = finalURL.absoluteString
                fetched = webRecipe
            case .manualCaption:
                break
            }
        } catch {
            fetchFailedReason = error.localizedDescription
        }

        // If structured JSON-LD recipe was extracted, build directly from it
        if let fetched, fetched.isStructuredJSONLD,
           (!fetched.ingredientLines.isEmpty || !(fetched.title ?? "").isEmpty) {
            return buildDraft(
                title: fetched.title,
                titleConfidence: fetched.title != nil ? 0.94 : 0.45,
                servings: fetched.servings,
                servingsConfidence: fetched.servings != nil ? 0.92 : 0.55,
                ingredientLines: fetched.ingredientLines,
                steps: fetched.steps,
                rawFallbackText: userTextWithoutURL,
                sourceURL: resolvedURLString,
                platform: platform,
                author: fetched.author,
                fetchFailedReason: nil
            )
        }

        // Otherwise combine fetched title/description/caption with any user-provided caption text
        var combinedParts: [String] = []
        if let fetchedTitle = fetched?.title, !fetchedTitle.isEmpty {
            combinedParts.append(fetchedTitle)
        }
        if let fetchedDesc = fetched?.description, !fetchedDesc.isEmpty,
           fetchedDesc != fetched?.title {
            combinedParts.append(fetchedDesc)
        }
        if !userTextWithoutURL.isEmpty {
            combinedParts.append(userTextWithoutURL)
        }

        let combinedText = combinedParts.joined(separator: "\n")
        if !combinedText.isEmpty {
            if let llmClient, llmClient.isConfigured,
               let aiDraft = await extractWithLLM(
                   text: combinedText,
                   sourceURL: resolvedURLString,
                   platform: platform,
                   preferredTitle: fetched?.title,
                   author: fetched?.author,
                   llmClient: llmClient
               ) {
                return aiDraft
            }

            var draft = parseText(
                combinedText,
                sourceURL: resolvedURLString,
                platform: platform,
                preferredTitle: fetched?.title,
                preferredTitleConfidence: fetched?.title != nil ? 0.86 : nil,
                author: fetched?.author
            )
            if draft.ingredients.isEmpty {
                draft.warningMessage = missingIngredientsMessage(
                    platform: platform,
                    hadTitle: fetched?.title != nil,
                    fetchFailedReason: fetchFailedReason
                )
            }
            return draft
        }

        // Nothing could be fetched and no caption text was provided
        let slugTitle = humanReadableSlug(from: URL(string: resolvedURLString) ?? url)
        let title = slugTitle ?? "Imported \(platform.displayName) Recipe"
        let titleConfidence = slugTitle != nil ? 0.65 : 0.35
        let host = (URL(string: resolvedURLString) ?? url).host ?? platform.displayName

        return ParsedRecipeDraft(
            title: title,
            titleConfidence: titleConfidence,
            sourceURL: resolvedURLString,
            sourceAttribution: "Imported from \(host)",
            servings: 2,
            servingsConfidence: 0.50,
            ingredients: [],
            steps: [],
            estimatedCostPerServingPHP: 0,
            warningMessage: missingIngredientsMessage(
                platform: platform,
                hadTitle: false,
                fetchFailedReason: fetchFailedReason
            )
        )
    }

    /// Synchronous deterministic parser for pasted captions, transcripts, or offline text.
    public static func parse(input: String) -> ParsedRecipeDraft {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let detectedURL = extractFirstURL(from: trimmed)
        let platform = detectPlatform(urlString: detectedURL)
        let textWithoutURL = detectedURL.map { removeURL($0, from: trimmed) } ?? trimmed

        return parseText(
            textWithoutURL,
            sourceURL: detectedURL,
            platform: platform,
            preferredTitle: nil,
            preferredTitleConfidence: nil,
            author: nil
        )
    }

    // MARK: - Optional Gemini Extraction (Deterministic Nutrition)

    private static func extractWithLLM(
        text: String,
        sourceURL: String?,
        platform: RecipeImportPlatform,
        preferredTitle: String?,
        author: String?,
        llmClient: GeminiLLMClientProtocol
    ) async -> ParsedRecipeDraft? {
        guard let extracted = await llmClient.extractRecipe(
            fromUntrustedText: text,
            platform: platform
        ) else {
            return nil
        }

        let ingredientLines = extracted.ingredients.map(\.formattedLine)
        var matched: [ParsedImportIngredient] = []
        var seenNames: Set<String> = []
        for line in ingredientLines {
            if let parsed = parseIngredientClause(line, confidence: 0.84),
               seenNames.insert(parsed.name).inserted {
                matched.append(parsed)
            }
        }

        // Fall back to deterministic text extraction if Gemini returned unmapped names
        if matched.isEmpty {
            matched = extractIngredients(from: text)
        }

        guard !matched.isEmpty || !(extracted.title ?? "").isEmpty else {
            return nil
        }

        let resolvedTitle = (extracted.title?.isEmpty == false ? extracted.title : preferredTitle)
        let titleConfidence = extracted.title?.isEmpty == false ? 0.85 : (preferredTitle != nil ? 0.86 : 0.45)
        let servingsConfidence = extracted.servings != nil ? 0.85 : 0.55

        var draft = buildDraft(
            title: resolvedTitle,
            titleConfidence: titleConfidence,
            servings: extracted.servings,
            servingsConfidence: servingsConfidence,
            ingredientLines: ingredientLines,
            steps: extracted.steps,
            rawFallbackText: text,
            sourceURL: sourceURL,
            platform: platform,
            author: author,
            fetchFailedReason: nil
        )
        draft.ingredients = matched
        draft.sourceAttribution = "\(draft.sourceAttribution) · AI-assisted"
        if draft.ingredients.isEmpty {
            draft.estimatedCostPerServingPHP = 0
        }
        return draft
    }

    // MARK: - Remote Fetchers

    private static func fetchTikTokRecipe(
        url: URL,
        session: URLSession
    ) async throws -> (URL, ExtractedWebRecipe?) {
        // 1. Fetch directly with Mobile Safari UA first so short links (vt.tiktok.com / vm.tiktok.com)
        // keep redirect tokens intact and return __UNIVERSAL_DATA_FOR_REHYDRATION__ with the full caption.
        let (finalURL, webRecipe) = try await fetchWebRecipe(url: url, session: session)
        if let webRecipe, !(webRecipe.description ?? "").isEmpty || !(webRecipe.title ?? "").isEmpty {
            return (finalURL, webRecipe)
        }

        // 2. Fallback to TikTok public oEmbed (works for videos whose oEmbed still includes title/caption)
        if let oembedRecipe = try? await fetchOEmbed(
            endpoint: "https://www.tiktok.com/oembed",
            targetURL: finalURL,
            session: session
        ) {
            return (finalURL, oembedRecipe)
        }

        if finalURL != url,
           let oembedRecipe = try? await fetchOEmbed(
               endpoint: "https://www.tiktok.com/oembed",
               targetURL: url,
               session: session
           ) {
            return (finalURL, oembedRecipe)
        }

        return (finalURL, nil)
    }

    private static func fetchYouTubeRecipe(
        url: URL,
        session: URLSession
    ) async throws -> ExtractedWebRecipe? {
        var title: String?
        var author: String?
        var description: String?

        if let oembed = try? await fetchOEmbed(
            endpoint: "https://www.youtube.com/oembed?format=json",
            targetURL: url,
            session: session
        ) {
            title = oembed.title
            author = oembed.author
        }

        if let (_, htmlRecipe) = try? await fetchWebRecipe(url: url, session: session) {
            if title == nil { title = htmlRecipe?.title }
            description = htmlRecipe?.description
            if let htmlRecipe, htmlRecipe.isStructuredJSONLD {
                return htmlRecipe
            }
        }

        guard title != nil || description != nil else { return nil }
        return ExtractedWebRecipe(
            title: title,
            servings: nil,
            ingredientLines: [],
            steps: [],
            description: description,
            author: author,
            isStructuredJSONLD: false
        )
    }

    private static func fetchOEmbed(
        endpoint: String,
        targetURL: URL,
        session: URLSession
    ) async throws -> ExtractedWebRecipe? {
        var components = URLComponents(string: endpoint)
        var items = components?.queryItems ?? []
        items.append(URLQueryItem(name: "url", value: targetURL.absoluteString))
        components?.queryItems = items
        guard let oembedURL = components?.url else { return nil }

        var request = URLRequest(url: oembedURL)
        request.timeoutInterval = 8
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              data.count <= maxFetchBytes else {
            return nil
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        let rawTitle = (json["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let author = (json["author_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let rawTitle, !rawTitle.isEmpty else { return nil }

        return ExtractedWebRecipe(
            title: cleanTitleFromCaption(rawTitle),
            servings: nil,
            ingredientLines: [],
            steps: [],
            description: rawTitle,
            author: author,
            isStructuredJSONLD: false
        )
    }

    private static func resolveRedirectURL(url: URL, session: URLSession) async throws -> URL {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 8
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
        let (_, response) = try await session.data(for: request)
        return response.url ?? url
    }

    private static func fetchWebRecipe(
        url: URL,
        session: URLSession
    ) async throws -> (URL, ExtractedWebRecipe?) {
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        let finalURL = response.url ?? url
        guard isSafeExternalURL(finalURL) else {
            return (url, nil)
        }
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            return (finalURL, nil)
        }

        let boundedData = data.count > maxFetchBytes ? data.prefix(maxFetchBytes) : data
        let html = String(data: boundedData, encoding: .utf8)
            ?? String(data: boundedData, encoding: .isoLatin1)
            ?? ""

        if html.isEmpty {
            return (finalURL, nil)
        }

        if let jsonLD = extractJSONLDRecipe(from: html) {
            return (finalURL, jsonLD)
        }

        if let tikTokData = extractTikTokUniversalData(from: html) {
            return (finalURL, tikTokData)
        }

        let meta = extractOpenGraphMetadata(from: html)
        return (finalURL, meta)
    }

    internal static func extractTikTokUniversalData(from html: String) -> ExtractedWebRecipe? {
        let pattern = #"<script[^>]+id\s*=\s*["']__UNIVERSAL_DATA_FOR_REHYDRATION__["'][^>]*>(.*?)</script>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]),
              let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..<html.endIndex, in: html)),
              match.numberOfRanges > 1,
              let scriptRange = Range(match.range(at: 1), in: html) else {
            return nil
        }

        let rawJSON = String(html[scriptRange]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = rawJSON.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let defaultScope = root["__DEFAULT_SCOPE__"] as? [String: Any] else {
            return nil
        }

        let detail = (defaultScope["webapp.reflow.video.detail"] as? [String: Any])
            ?? (defaultScope["webapp.video-detail"] as? [String: Any])
        guard let detail else { return nil }

        let itemInfo = detail["itemInfo"] as? [String: Any]
        let itemStruct = itemInfo?["itemStruct"] as? [String: Any]
        let shareMeta = detail["shareMeta"] as? [String: Any]

        let rawDesc = (itemStruct?["desc"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackDesc = (shareMeta?["desc"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let caption = (rawDesc?.isEmpty == false ? rawDesc : fallbackDesc)
        guard let caption, !caption.isEmpty else { return nil }

        let authorDict = itemStruct?["author"] as? [String: Any]
        let author = (authorDict?["uniqueId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            ?? (authorDict?["nickname"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)

        return ExtractedWebRecipe(
            title: cleanTitleFromCaption(caption),
            servings: nil,
            ingredientLines: [],
            steps: [],
            description: caption,
            author: author?.isEmpty == true ? nil : author,
            isStructuredJSONLD: false
        )
    }

    // MARK: - HTML Extraction (JSON-LD & OpenGraph)

    internal static func extractJSONLDRecipe(from html: String) -> ExtractedWebRecipe? {
        let pattern = #"<script[^>]+type\s*=\s*["']application/ld\+json["'][^>]*>(.*?)</script>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else {
            return nil
        }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        let matches = regex.matches(in: html, options: [], range: range)

        for match in matches {
            guard match.numberOfRanges > 1,
                  let scriptRange = Range(match.range(at: 1), in: html) else {
                continue
            }
            let rawJSON = String(html[scriptRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard let data = rawJSON.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) else {
                continue
            }

            let nodes = flattenJSONLDNodes(object)
            for node in nodes {
                guard isRecipeNode(node) else { continue }
                let title = (node["name"] as? String).map(decodeHTMLEntities)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let description = (node["description"] as? String).map(decodeHTMLEntities)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let servings = parseServingsValue(node["recipeYield"])

                let rawIngredients = (node["recipeIngredient"] as? [Any] ?? [])
                    .compactMap { $0 as? String }
                    .map { decodeHTMLEntities($0).trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }

                let steps = extractJSONLDSteps(node["recipeInstructions"])

                let author: String?
                if let authorDict = node["author"] as? [String: Any] {
                    author = authorDict["name"] as? String
                } else if let authorArray = node["author"] as? [[String: Any]] {
                    author = authorArray.first?["name"] as? String
                } else {
                    author = node["author"] as? String
                }

                if !(title ?? "").isEmpty || !rawIngredients.isEmpty {
                    return ExtractedWebRecipe(
                        title: title?.isEmpty == true ? nil : title,
                        servings: servings,
                        ingredientLines: rawIngredients,
                        steps: steps,
                        description: description,
                        author: author,
                        isStructuredJSONLD: true
                    )
                }
            }
        }
        return nil
    }

    private static func flattenJSONLDNodes(_ object: Any) -> [[String: Any]] {
        var result: [[String: Any]] = []
        if let dict = object as? [String: Any] {
            if let graph = dict["@graph"] as? [Any] {
                for item in graph {
                    result.append(contentsOf: flattenJSONLDNodes(item))
                }
            } else {
                result.append(dict)
            }
        } else if let array = object as? [Any] {
            for item in array {
                result.append(contentsOf: flattenJSONLDNodes(item))
            }
        }
        return result
    }

    private static func isRecipeNode(_ node: [String: Any]) -> Bool {
        if let typeStr = node["@type"] as? String {
            return typeStr.lowercased() == "recipe"
        }
        if let typeArr = node["@type"] as? [String] {
            return typeArr.contains { $0.lowercased() == "recipe" }
        }
        return false
    }

    private static func extractJSONLDSteps(_ value: Any?) -> [String] {
        var steps: [String] = []
        if let str = value as? String {
            steps.append(contentsOf: str
                .components(separatedBy: .newlines)
                .map { decodeHTMLEntities($0).trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty })
        } else if let arr = value as? [Any] {
            for item in arr {
                if let str = item as? String {
                    let clean = decodeHTMLEntities(str).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !clean.isEmpty { steps.append(clean) }
                } else if let dict = item as? [String: Any] {
                    if let subItems = dict["itemListElement"] as? [Any] {
                        steps.append(contentsOf: extractJSONLDSteps(subItems))
                    } else if let text = (dict["text"] as? String) ?? (dict["name"] as? String) {
                        let clean = decodeHTMLEntities(text).trimmingCharacters(in: .whitespacesAndNewlines)
                        if !clean.isEmpty { steps.append(clean) }
                    }
                }
            }
        }
        return steps
    }

    internal static func extractOpenGraphMetadata(from html: String) -> ExtractedWebRecipe? {
        let ogTitle = firstMetaContent(in: html, names: ["og:title", "twitter:title"])
            ?? firstHTMLTitle(in: html)
        let ogDescription = firstMetaContent(in: html, names: ["og:description", "twitter:description", "description"])

        let cleanedTitle = ogTitle
            .map { stripSiteSuffix(decodeHTMLEntities($0)) }
            .flatMap { isUselessPlatformTitle($0) ? nil : $0 }
        let cleanedDesc = ogDescription
            .map { decodeHTMLEntities($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .flatMap { $0.isEmpty ? nil : $0 }

        guard cleanedTitle != nil || cleanedDesc != nil else { return nil }
        return ExtractedWebRecipe(
            title: cleanedTitle,
            servings: nil,
            ingredientLines: [],
            steps: [],
            description: cleanedDesc,
            author: nil,
            isStructuredJSONLD: false
        )
    }

    private static func firstMetaContent(in html: String, names: [String]) -> String? {
        for name in names {
            let escaped = NSRegularExpression.escapedPattern(for: name)
            let patterns = [
                #"<meta[^>]+(?:property|name)\s*=\s*["']"# + escaped + #"["'][^>]+content\s*=\s*["']([^"']+)["']"#,
                #"<meta[^>]+content\s*=\s*["']([^"']+)["'][^>]+(?:property|name)\s*=\s*["']"# + escaped + #"["']"#
            ]
            for pattern in patterns {
                if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
                   let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..<html.endIndex, in: html)),
                   match.numberOfRanges > 1,
                   let range = Range(match.range(at: 1), in: html) {
                    let value = String(html[range]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !value.isEmpty { return value }
                }
            }
        }
        return nil
    }

    private static func firstHTMLTitle(in html: String) -> String? {
        let pattern = #"<title[^>]*>(.*?)</title>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]),
              let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..<html.endIndex, in: html)),
              match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: html) else {
            return nil
        }
        let value = String(html[range]).trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private static func stripSiteSuffix(_ title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        for separator in [" | ", " - TikTok", " - YouTube", " • Instagram"] {
            if let range = trimmed.range(of: separator) {
                let prefix = String(trimmed[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !prefix.isEmpty { return prefix }
            }
        }
        return trimmed
    }

    private static func isUselessPlatformTitle(_ title: String) -> Bool {
        let low = title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let blocked: Set<String> = [
            "tiktok", "tiktok - make your day", "instagram", "facebook",
            "log in or sign up to view", "login • instagram", "youtube", "just a moment..."
        ]
        return low.isEmpty || blocked.contains(low)
    }

    private static func decodeHTMLEntities(_ text: String) -> String {
        var out = text
        let named: [(String, String)] = [
            ("&amp;", "&"),
            ("&quot;", "\""),
            ("&#39;", "'"),
            ("&#x27;", "'"),
            ("&apos;", "'"),
            ("&lt;", "<"),
            ("&gt;", ">"),
            ("&nbsp;", " ")
        ]
        for (entity, replacement) in named {
            out = out.replacingOccurrences(of: entity, with: replacement)
        }
        return out
    }

    // MARK: - Deterministic Text & Ingredient Parsing

    private static func buildDraft(
        title: String?,
        titleConfidence: Double,
        servings: Int?,
        servingsConfidence: Double,
        ingredientLines: [String],
        steps: [String],
        rawFallbackText: String,
        sourceURL: String?,
        platform: RecipeImportPlatform,
        author: String?,
        fetchFailedReason: String?
    ) -> ParsedRecipeDraft {
        var matched: [ParsedImportIngredient] = []
        var seenNames: Set<String> = []

        for line in ingredientLines {
            if let parsed = parseIngredientClause(line, confidence: 0.90) {
                if seenNames.insert(parsed.name).inserted {
                    matched.append(parsed)
                }
            }
        }

        if matched.isEmpty && !rawFallbackText.isEmpty {
            matched = extractIngredients(from: rawFallbackText)
        }

        let attribution = makeAttribution(sourceURL: sourceURL, platform: platform, author: author)
        let warning: String? = matched.isEmpty
            ? missingIngredientsMessage(platform: platform, hadTitle: title != nil, fetchFailedReason: fetchFailedReason)
            : nil

        return ParsedRecipeDraft(
            title: title?.isEmpty == false ? String(title!.prefix(80)) : "Imported Recipe",
            titleConfidence: titleConfidence,
            sourceURL: sourceURL,
            sourceAttribution: attribution,
            servings: max(1, min(servings ?? 2, 12)),
            servingsConfidence: servingsConfidence,
            ingredients: matched,
            steps: steps.isEmpty ? defaultSteps(hasIngredients: !matched.isEmpty) : Array(steps.prefix(8)),
            estimatedCostPerServingPHP: matched.isEmpty ? 0 : 95,
            warningMessage: warning
        )
    }

    private static func parseText(
        _ text: String,
        sourceURL: String?,
        platform: RecipeImportPlatform,
        preferredTitle: String?,
        preferredTitleConfidence: Double?,
        author: String?
    ) -> ParsedRecipeDraft {
        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let titleCandidate: String
        let titleConfidence: Double

        if let preferredTitle, !preferredTitle.isEmpty {
            titleCandidate = String(preferredTitle.prefix(80))
            titleConfidence = preferredTitleConfidence ?? 0.86
        } else if let firstMeaningful = lines.first(where: { !$0.hasPrefix("#") }) {
            titleCandidate = cleanTitleFromCaption(firstMeaningful)
            titleConfidence = 0.88
        } else if let sourceURL, let url = URL(string: sourceURL), let slug = humanReadableSlug(from: url) {
            titleCandidate = slug
            titleConfidence = 0.65
        } else {
            titleCandidate = sourceURL != nil ? "Imported \(platform.displayName) Recipe" : "Imported Recipe"
            titleConfidence = 0.40
        }

        let matchedIngredients = extractIngredients(from: text)
        let (servings, servingsConfidence) = extractServings(from: text)
        let extractedSteps = extractSteps(from: lines)
        let attribution = makeAttribution(sourceURL: sourceURL, platform: platform, author: author)

        let warning: String?
        if matchedIngredients.isEmpty {
            if sourceURL != nil {
                warning = missingIngredientsMessage(platform: platform, hadTitle: preferredTitle != nil, fetchFailedReason: nil)
            } else {
                warning = "No recognizable ingredients found yet. Include ingredients (e.g. 500g chicken, 2 tbsp soy sauce, 2 tasa rice) and tap Parse again."
            }
        } else {
            warning = nil
        }

        return ParsedRecipeDraft(
            title: titleCandidate,
            titleConfidence: titleConfidence,
            sourceURL: sourceURL,
            sourceAttribution: attribution,
            servings: servings,
            servingsConfidence: servingsConfidence,
            ingredients: matchedIngredients,
            steps: extractedSteps.isEmpty ? defaultSteps(hasIngredients: !matchedIngredients.isEmpty) : Array(extractedSteps.prefix(8)),
            estimatedCostPerServingPHP: matchedIngredients.isEmpty ? 0 : 95,
            warningMessage: warning
        )
    }

    private static func extractIngredients(from text: String) -> [ParsedImportIngredient] {
        var results: [ParsedImportIngredient] = []
        var seenTemplateNames: Set<String> = []

        // Split into lines and comma/semicolon-separated clauses
        let rawLines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var clauses: [String] = []
        for line in rawLines {
            var cleanedLine = line
            if let range = cleanedLine.range(of: #"^(?:ingredients?|sangkap)\s*:\s*"#, options: [.regularExpression, .caseInsensitive]) {
                cleanedLine.removeSubrange(range)
            }
            // Split inline bullet-separated TikTok captions (" - 400gr chicken - 25-30gr butter")
            let bulletNormalized = cleanedLine
                .replacingOccurrences(of: #"\s+[-•]\s+"#, with: "\n", options: .regularExpression)
            for segment in bulletNormalized.components(separatedBy: .newlines) {
                let parts = segment
                    .components(separatedBy: CharacterSet(charactersIn: ",;"))
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                clauses.append(contentsOf: parts)
            }
        }

        for clause in clauses {
            if let parsed = parseIngredientClause(clause, confidence: 0.85),
               seenTemplateNames.insert(parsed.name).inserted {
                results.append(parsed)
            }
        }

        return results
    }

    private static func parseIngredientClause(_ clause: String, confidence: Double) -> ParsedImportIngredient? {
        let lower = clause.lowercased()
        guard let template = matchTemplate(in: lower) else { return nil }

        let (grams, measureLabel, hasExplicitQty) = parseQuantityAndUnit(from: lower, template: template)
        return ParsedImportIngredient(
            name: template.name,
            grams: grams,
            measureLabel: measureLabel,
            caloriesPer100g: template.kcal,
            proteinPer100g: template.protein,
            carbsPer100g: template.carbs,
            fatPer100g: template.fat,
            confidence: hasExplicitQty ? min(confidence + 0.05, 0.95) : confidence
        )
    }

    private static func matchTemplate(in lowerText: String) -> NutrientTemplate? {
        for template in templates {
            for keyword in template.keywords {
                let pattern = #"\b"# + NSRegularExpression.escapedPattern(for: keyword) + #"\b"#
                if lowerText.range(of: pattern, options: .regularExpression) != nil {
                    return template
                }
            }
        }
        return nil
    }

    private static func parseQuantityAndUnit(
        from lowerClause: String,
        template: NutrientTemplate
    ) -> (grams: Double, label: String, hasExplicitQty: Bool) {
        let pattern = #"(\d+(?:\.\d+)?|\d+/\d+)(?:\s*[-–]\s*(\d+(?:\.\d+)?))?\s*(kg|kilos?|gr|gms?|grams?|g|ml|l|liters?|cups?|tasa|tbsp|tablespoons?|kutsara|tsp|teaspoons?|kutsarita|sandok|piraso|pcs?|pieces?|cloves?|butil|cans?)?\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: lowerClause, range: NSRange(lowerClause.startIndex..<lowerClause.endIndex, in: lowerClause)),
              let qtyRange = Range(match.range(at: 1), in: lowerClause) else {
            return (template.defaultGrams, "\(Int(template.defaultGrams)) g", false)
        }

        let qtyToken = String(lowerClause[qtyRange])
        var qty = parseFraction(qtyToken)
        var displayQtyToken = qtyToken
        if match.numberOfRanges > 2,
           let upperRange = Range(match.range(at: 2), in: lowerClause),
           let upperVal = Double(lowerClause[upperRange]),
           upperVal > qty {
            qty = (qty + upperVal) / 2.0
            displayQtyToken = "\(qtyToken)-\(lowerClause[upperRange])"
        }
        guard qty > 0 else {
            return (template.defaultGrams, "\(Int(template.defaultGrams)) g", false)
        }

        var unit = ""
        if match.numberOfRanges > 3, let unitRange = Range(match.range(at: 3), in: lowerClause) {
            unit = String(lowerClause[unitRange]).lowercased()
        }

        let grams: Double
        let label: String
        switch unit {
        case "kg", "kilo", "kilos":
            grams = qty * 1000
            label = "\(displayQtyToken) kg"
        case "g", "gr", "gm", "gms", "gram", "grams":
            grams = qty
            label = "\(Int(grams.rounded())) g"
        case "ml":
            grams = qty
            label = "\(Int(grams.rounded())) ml"
        case "l", "liter", "liters":
            grams = qty * 1000
            label = "\(displayQtyToken) L"
        case "cup", "cups", "tasa":
            grams = qty * 160
            label = "\(displayQtyToken) \(unit)"
        case "tbsp", "tablespoon", "tablespoons", "kutsara":
            grams = qty * 15
            label = "\(displayQtyToken) \(unit)"
        case "tsp", "teaspoon", "teaspoons", "kutsarita":
            grams = qty * 5
            label = "\(displayQtyToken) \(unit)"
        case "sandok":
            grams = qty * 75
            label = "\(displayQtyToken) sandok"
        case "clove", "cloves", "butil":
            grams = qty * 5
            label = "\(displayQtyToken) \(unit)"
        case "can", "cans":
            grams = qty * 155
            label = "\(displayQtyToken) \(unit)"
        case "piraso", "pc", "pcs", "piece", "pieces", "":
            // If no unit was given and the number looks like grams (>= 25), treat as grams
            if unit.isEmpty && qty >= 25 {
                grams = qty
                label = "\(Int(grams.rounded())) g"
            } else {
                grams = qty * template.gramsPerPiece
                label = unit.isEmpty ? "\(displayQtyToken) pcs" : "\(displayQtyToken) \(unit)"
            }
        default:
            grams = template.defaultGrams
            label = "\(Int(grams.rounded())) g"
        }

        return (max(5, grams.rounded()), label, true)
    }

    private static func parseFraction(_ token: String) -> Double {
        if token.contains("/") {
            let parts = token.split(separator: "/")
            if parts.count == 2, let num = Double(parts[0]), let den = Double(parts[1]), den > 0 {
                return num / den
            }
        }
        return Double(token) ?? 0
    }

    private static func extractServings(from text: String) -> (Int, Double) {
        let lower = text.lowercased()
        let patterns = [
            #"(?:serves|servings|yield|good for)\s*:?\s*(\d+)"#,
            #"(\d+)\s*(?:servings?|pax|portions?)"#
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
               let match = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..<lower.endIndex, in: lower)),
               match.numberOfRanges > 1,
               let range = Range(match.range(at: 1), in: lower),
               let value = Int(lower[range]),
               (1...24).contains(value) {
                return (min(value, 12), 0.88)
            }
        }
        return (2, 0.55)
    }

    private static func extractSteps(from lines: [String]) -> [String] {
        var steps: [String] = []
        var inStepsSection = false

        for line in lines.dropFirst() {
            let low = line.lowercased()
            if low.hasPrefix("steps") || low.hasPrefix("instructions") || low.hasPrefix("directions") || low.hasPrefix("procedure") || low.hasPrefix("paraan") {
                inStepsSection = true
                continue
            }
            if low.hasPrefix("ingredients") || low.hasPrefix("sangkap") {
                inStepsSection = false
                continue
            }
            if inStepsSection {
                let cleaned = line.replacingOccurrences(of: #"^\d+[.)]\s*"#, with: "", options: .regularExpression)
                if !cleaned.isEmpty { steps.append(cleaned) }
            }
        }
        return steps
    }

    // MARK: - Helpers

    internal static func humanReadableSlug(from url: URL) -> String? {
        let host = url.host?.lowercased() ?? ""
        if shortLinkHosts.contains(host) {
            return nil
        }

        let segments = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        guard let candidate = segments.last else { return nil }
        let cleanSegment = candidate
            .replacingOccurrences(of: ".html", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: ".htm", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if cleanSegment.isEmpty || genericPathSegments.contains(cleanSegment.lowercased()) {
            return nil
        }

        // Require hyphen/underscore separated human words; reject opaque IDs like "ysjhvgfmhj" or "123456789"
        guard cleanSegment.contains("-") || cleanSegment.contains("_") else {
            return nil
        }

        let words = cleanSegment
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
            .split(separator: " ")
            .map(String.init)
            .filter { word in
                word.count >= 2 && word.allSatisfy { $0.isLetter }
            }

        guard words.count >= 2 else { return nil }
        return words.joined(separator: " ").capitalized
    }

    private static func cleanTitleFromCaption(_ text: String) -> String {
        let firstLine = text.components(separatedBy: .newlines).first ?? text
        // Strip trailing hashtags (#fyp #recipe ...)
        let withoutHashtags = firstLine
            .replacingOccurrences(of: #"\s+#\S+"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let candidate = withoutHashtags.isEmpty ? firstLine.trimmingCharacters(in: .whitespacesAndNewlines) : withoutHashtags
        return String(candidate.prefix(80))
    }

    private static func removeURL(_ urlString: String, from text: String) -> String {
        text.replacingOccurrences(of: urlString, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func parseServingsValue(_ value: Any?) -> Int? {
        if let num = value as? Int, num > 0 { return num }
        if let num = value as? Double, num > 0 { return Int(num.rounded()) }
        if let arr = value as? [Any], let first = arr.first { return parseServingsValue(first) }
        if let str = value as? String {
            if let regex = try? NSRegularExpression(pattern: #"(\d+)"#),
               let match = regex.firstMatch(in: str, range: NSRange(str.startIndex..<str.endIndex, in: str)),
               let range = Range(match.range(at: 1), in: str),
               let num = Int(str[range]), num > 0 {
                return num
            }
        }
        return nil
    }

    private static func makeAttribution(
        sourceURL: String?,
        platform: RecipeImportPlatform,
        author: String?
    ) -> String {
        if let author, !author.isEmpty {
            return "Imported from \(platform.displayName) · @\(author)"
        }
        if let sourceURL, let host = URL(string: sourceURL)?.host {
            return "Imported from \(host)"
        }
        return "Imported from caption / text"
    }

    private static func defaultSteps(hasIngredients: Bool) -> [String] {
        guard hasIngredients else { return [] }
        return [
            "Prep and measure all ingredients.",
            "Cook protein thoroughly over medium heat with aromatics.",
            "Adjust seasoning to taste and portion evenly."
        ]
    }

    private static func missingIngredientsMessage(
        platform: RecipeImportPlatform,
        hadTitle: Bool,
        fetchFailedReason: String?
    ) -> String {
        if let fetchFailedReason, !fetchFailedReason.isEmpty {
            return "Could not fetch this \(platform.displayName) link (\(fetchFailedReason)). Paste the recipe caption or ingredient list above and tap Parse again."
        }
        if hadTitle {
            return "We fetched the \(platform.displayName) title, but no ingredient list was found in the post. Paste the caption or ingredients above and tap Parse again."
        }
        return "Could not automatically read ingredients from this \(platform.displayName) link. Paste the video caption or ingredient list above and tap Parse again."
    }
}
