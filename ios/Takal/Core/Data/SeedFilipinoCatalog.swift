import Foundation

public enum SeedFilipinoCatalog {
    public static let recipes: [CatalogRecipeDTO] = [
        CatalogRecipeDTO(
            id: "fil-chicken-adobo",
            title: "Chicken Adobo",
            subtitle: "Savory soy-vinegar braised chicken with steamed rice",
            mealSlots: [.lunch, .dinner],
            defaultServings: 4,
            prepMinutes: 10,
            cookMinutes: 30,
            perServing: NutritionSummary(calories: 485, proteinG: 39, carbsG: 44, fatG: 16, fiberG: 2),
            estimatedCostPerServingPHP: 92,
            allergens: ["Soy"],
            tags: ["Filipino", "High-Protein", "Batch-Friendly"],
            collections: ["High-Protein", "Filipino Classics"],
            ingredients: [
                RecipeIngredientItem(name: "Chicken Thigh (skinless)", amount: 600, unit: "g", localMeasure: "4 piraso", gramsEquivalent: 600, category: .meatPoultry, estimatedPricePHP: 195),
                RecipeIngredientItem(name: "White Rice (uncooked)", amount: 240, unit: "g", localMeasure: "1.5 tasa", gramsEquivalent: 240, category: .riceGrains, estimatedPricePHP: 18),
                RecipeIngredientItem(name: "Soy Sauce (Toyo)", amount: 60, unit: "ml", localMeasure: "4 kutsara", gramsEquivalent: 60, category: .seasoningsCondiments, estimatedPricePHP: 12),
                RecipeIngredientItem(name: "Cane Vinegar (Suka)", amount: 60, unit: "ml", localMeasure: "4 kutsara", gramsEquivalent: 60, category: .seasoningsCondiments, estimatedPricePHP: 8),
                RecipeIngredientItem(name: "Garlic (Bawang)", amount: 25, unit: "g", localMeasure: "6 cloves", gramsEquivalent: 25, category: .vegetables, estimatedPricePHP: 10)
            ],
            steps: [
                RecipeStepItem(stepNumber: 1, instruction: "Marinate chicken with soy sauce, crushed garlic, and peppercorns for 15 minutes.", timerSeconds: 900),
                RecipeStepItem(stepNumber: 2, instruction: "Sear chicken in a wide pan until lightly browned on both sides.", timerSeconds: 360),
                RecipeStepItem(stepNumber: 3, instruction: "Pour in marinade, bay leaves, and water. Simmer covered until chicken is tender.", timerSeconds: 900),
                RecipeStepItem(stepNumber: 4, instruction: "Add cane vinegar without stirring for 3 minutes, then reduce sauce and serve with rice.", timerSeconds: 180)
            ],
            sourceType: .builtIn,
            sourceAttribution: "Takal Verified Filipino Catalog",
            supportsBatchLeftovers: true
        ),
        CatalogRecipeDTO(
            id: "fil-sinigang-baboy",
            title: "Sinigang na Baboy",
            subtitle: "Tamarind pork soup loaded with kangkong, radish, and sitaw",
            mealSlots: [.lunch, .dinner],
            defaultServings: 4,
            prepMinutes: 15,
            cookMinutes: 40,
            perServing: NutritionSummary(calories: 510, proteinG: 34, carbsG: 48, fatG: 19, fiberG: 5),
            estimatedCostPerServingPHP: 108,
            allergens: [],
            tags: ["Filipino", "Comfort Soup", "Batch-Friendly"],
            collections: ["Filipino Classics"],
            ingredients: [
                RecipeIngredientItem(name: "Pork Shoulder (Kasim)", amount: 550, unit: "g", localMeasure: "1/2 kilo", gramsEquivalent: 550, category: .meatPoultry, estimatedPricePHP: 220),
                RecipeIngredientItem(name: "Kangkong (Water Spinach)", amount: 200, unit: "g", localMeasure: "1 tali", gramsEquivalent: 200, category: .vegetables, estimatedPricePHP: 25),
                RecipeIngredientItem(name: "Sitaw & Labanos Mix", amount: 250, unit: "g", localMeasure: "2 tasa", gramsEquivalent: 250, category: .vegetables, estimatedPricePHP: 45),
                RecipeIngredientItem(name: "Tamarind Soup Base", amount: 40, unit: "g", localMeasure: "1 pack", gramsEquivalent: 40, category: .seasoningsCondiments, estimatedPricePHP: 22),
                RecipeIngredientItem(name: "White Rice (uncooked)", amount: 240, unit: "g", localMeasure: "1.5 tasa", gramsEquivalent: 240, category: .riceGrains, estimatedPricePHP: 18)
            ],
            steps: [
                RecipeStepItem(stepNumber: 1, instruction: "Simmer pork with quartered tomatoes and onions until tender.", timerSeconds: 1800),
                RecipeStepItem(stepNumber: 2, instruction: "Add radish and string beans (sitaw) and cook for 5 minutes.", timerSeconds: 300),
                RecipeStepItem(stepNumber: 3, instruction: "Stir in tamarind base and season with patis to taste.", timerSeconds: 120),
                RecipeStepItem(stepNumber: 4, instruction: "Turn off heat, fold in kangkong leaves, and serve with 1 tasa steamed rice.", timerSeconds: nil)
            ],
            sourceType: .builtIn,
            sourceAttribution: "Takal Verified Filipino Catalog",
            supportsBatchLeftovers: true
        ),
        CatalogRecipeDTO(
            id: "fil-sinigang-bangus",
            title: "Sinigang na Bangus",
            subtitle: "Light sour milkfish broth with leafy greens and ginger",
            mealSlots: [.lunch, .dinner],
            defaultServings: 3,
            prepMinutes: 10,
            cookMinutes: 20,
            perServing: NutritionSummary(calories: 430, proteinG: 35, carbsG: 42, fatG: 13, fiberG: 4),
            estimatedCostPerServingPHP: 98,
            allergens: ["Fish"],
            tags: ["Filipino", "High-Protein", "Heart-Smart"],
            collections: ["High-Protein", "Filipino Classics"],
            ingredients: [
                RecipeIngredientItem(name: "Bangus (Milkfish, sliced)", amount: 450, unit: "g", localMeasure: "3 hiwa", gramsEquivalent: 450, category: .fishSeafood, estimatedPricePHP: 175),
                RecipeIngredientItem(name: "Kangkong (Water Spinach)", amount: 150, unit: "g", localMeasure: "1 tali", gramsEquivalent: 150, category: .vegetables, estimatedPricePHP: 25),
                RecipeIngredientItem(name: "Tomatoes & Onion", amount: 150, unit: "g", localMeasure: "2 piraso", gramsEquivalent: 150, category: .vegetables, estimatedPricePHP: 28),
                RecipeIngredientItem(name: "Tamarind Soup Base", amount: 30, unit: "g", localMeasure: "3 kutsara", gramsEquivalent: 30, category: .seasoningsCondiments, estimatedPricePHP: 18),
                RecipeIngredientItem(name: "White Rice (uncooked)", amount: 180, unit: "g", localMeasure: "1 tasa", gramsEquivalent: 180, category: .riceGrains, estimatedPricePHP: 14)
            ],
            steps: [
                RecipeStepItem(stepNumber: 1, instruction: "Boil water with tomatoes, onion, and ginger for 6 minutes.", timerSeconds: 360),
                RecipeStepItem(stepNumber: 2, instruction: "Gently lower bangus slices into the simmering broth.", timerSeconds: 480),
                RecipeStepItem(stepNumber: 3, instruction: "Add tamarind base and kangkong; cook 2 minutes until bright green.", timerSeconds: 120)
            ],
            sourceType: .builtIn,
            sourceAttribution: "Takal Verified Filipino Catalog",
            supportsBatchLeftovers: false
        ),
        CatalogRecipeDTO(
            id: "fil-tinolang-manok",
            title: "Tinolang Manok",
            subtitle: "Ginger chicken broth with green papaya and malunggay leaves",
            mealSlots: [.lunch, .dinner],
            defaultServings: 4,
            prepMinutes: 10,
            cookMinutes: 30,
            perServing: NutritionSummary(calories: 440, proteinG: 38, carbsG: 43, fatG: 12, fiberG: 4),
            estimatedCostPerServingPHP: 88,
            allergens: [],
            tags: ["Filipino", "High-Protein", "Malunggay"],
            collections: ["High-Protein", "Budget Meals", "Filipino Classics"],
            ingredients: [
                RecipeIngredientItem(name: "Chicken Thigh & Breast", amount: 600, unit: "g", localMeasure: "4 piraso", gramsEquivalent: 600, category: .meatPoultry, estimatedPricePHP: 195),
                RecipeIngredientItem(name: "Green Papaya (or Sayote)", amount: 300, unit: "g", localMeasure: "2 tasa", gramsEquivalent: 300, category: .vegetables, estimatedPricePHP: 35),
                RecipeIngredientItem(name: "Malunggay Leaves", amount: 60, unit: "g", localMeasure: "1 tasa", gramsEquivalent: 60, category: .vegetables, estimatedPricePHP: 15),
                RecipeIngredientItem(name: "Ginger & Garlic", amount: 40, unit: "g", localMeasure: "1 thumb", gramsEquivalent: 40, category: .vegetables, estimatedPricePHP: 15),
                RecipeIngredientItem(name: "White Rice (uncooked)", amount: 240, unit: "g", localMeasure: "1.5 tasa", gramsEquivalent: 240, category: .riceGrains, estimatedPricePHP: 18)
            ],
            steps: [
                RecipeStepItem(stepNumber: 1, instruction: "Sauté sliced ginger, garlic, and onion in 1 kutsarita oil until fragrant.", timerSeconds: 180),
                RecipeStepItem(stepNumber: 2, instruction: "Add chicken and patis; cook 5 minutes until lightly sealed.", timerSeconds: 300),
                RecipeStepItem(stepNumber: 3, instruction: "Add water and green papaya wedges; simmer until tender.", timerSeconds: 900),
                RecipeStepItem(stepNumber: 4, instruction: "Stir in malunggay leaves just before turning off the heat.", timerSeconds: 60)
            ],
            sourceType: .builtIn,
            sourceAttribution: "Takal Verified Filipino Catalog",
            supportsBatchLeftovers: true
        ),
        CatalogRecipeDTO(
            id: "fil-tortang-talong",
            title: "Tortang Talong",
            subtitle: "Charred eggplant omelet paired with steamed rice and banana ketchup",
            mealSlots: [.breakfast, .lunch, .dinner],
            defaultServings: 2,
            prepMinutes: 10,
            cookMinutes: 15,
            perServing: NutritionSummary(calories: 370, proteinG: 18, carbsG: 42, fatG: 14, fiberG: 5),
            estimatedCostPerServingPHP: 58,
            allergens: ["Eggs"],
            tags: ["Filipino", "Budget-Friendly", "Vegetarian"],
            collections: ["Budget Meals", "Filipino Classics"],
            ingredients: [
                RecipeIngredientItem(name: "Eggplant (Talong)", amount: 300, unit: "g", localMeasure: "2 piraso", gramsEquivalent: 300, category: .vegetables, estimatedPricePHP: 38),
                RecipeIngredientItem(name: "Chicken Eggs", amount: 240, unit: "g", localMeasure: "4 piraso", gramsEquivalent: 240, category: .eggsDairy, estimatedPricePHP: 36),
                RecipeIngredientItem(name: "Cooking Oil", amount: 15, unit: "ml", localMeasure: "1 kutsara", gramsEquivalent: 15, category: .pantryEssentials, estimatedPricePHP: 6),
                RecipeIngredientItem(name: "White Rice (uncooked)", amount: 120, unit: "g", localMeasure: "3/4 tasa", gramsEquivalent: 120, category: .riceGrains, estimatedPricePHP: 10)
            ],
            steps: [
                RecipeStepItem(stepNumber: 1, instruction: "Roast or broil eggplants until skin blisters and flesh softens.", timerSeconds: 480),
                RecipeStepItem(stepNumber: 2, instruction: "Peel off charred skin, flatten flesh with a fork, and dip into beaten seasoned eggs.", timerSeconds: nil),
                RecipeStepItem(stepNumber: 3, instruction: "Pan-fry each side over medium heat until golden brown.", timerSeconds: 240)
            ],
            sourceType: .builtIn,
            sourceAttribution: "Takal Verified Filipino Catalog",
            supportsBatchLeftovers: false
        ),
        CatalogRecipeDTO(
            id: "fil-ginisang-munggo",
            title: "Ginisang Munggo",
            subtitle: "Protein-rich sautéed mung bean stew with malunggay and ampalaya",
            mealSlots: [.lunch, .dinner],
            defaultServings: 4,
            prepMinutes: 10,
            cookMinutes: 35,
            perServing: NutritionSummary(calories: 420, proteinG: 24, carbsG: 60, fatG: 9, fiberG: 11),
            estimatedCostPerServingPHP: 64,
            allergens: [],
            tags: ["Filipino", "Budget-Friendly", "High-Fiber", "Batch-Friendly"],
            collections: ["Budget Meals", "Filipino Classics"],
            ingredients: [
                RecipeIngredientItem(name: "Mung Beans (Munggo)", amount: 250, unit: "g", localMeasure: "1.25 tasa", gramsEquivalent: 250, category: .pantryEssentials, estimatedPricePHP: 45),
                RecipeIngredientItem(name: "Lean Pork Strips (or Tofu)", amount: 200, unit: "g", localMeasure: "1 tasa", gramsEquivalent: 200, category: .meatPoultry, estimatedPricePHP: 80),
                RecipeIngredientItem(name: "Malunggay Leaves", amount: 60, unit: "g", localMeasure: "1 tasa", gramsEquivalent: 60, category: .vegetables, estimatedPricePHP: 15),
                RecipeIngredientItem(name: "Tomatoes, Garlic & Onion", amount: 150, unit: "g", localMeasure: "1 tasa", gramsEquivalent: 150, category: .vegetables, estimatedPricePHP: 25),
                RecipeIngredientItem(name: "White Rice (uncooked)", amount: 200, unit: "g", localMeasure: "1.25 tasa", gramsEquivalent: 200, category: .riceGrains, estimatedPricePHP: 16)
            ],
            steps: [
                RecipeStepItem(stepNumber: 1, instruction: "Boil rinsed mung beans in 4 tasa water until soft and split.", timerSeconds: 1500),
                RecipeStepItem(stepNumber: 2, instruction: "Sauté garlic, onion, tomatoes, and lean pork strips in a pot.", timerSeconds: 300),
                RecipeStepItem(stepNumber: 3, instruction: "Pour in boiled munggo with its broth, simmer 5 minutes, and fold in malunggay.", timerSeconds: 300)
            ],
            sourceType: .builtIn,
            sourceAttribution: "Takal Verified Filipino Catalog",
            supportsBatchLeftovers: true
        ),
        CatalogRecipeDTO(
            id: "fil-pinakbet",
            title: "Pinakbet",
            subtitle: "Sautéed squash, okra, eggplant, and sitaw with lean pork",
            mealSlots: [.lunch, .dinner],
            defaultServings: 4,
            prepMinutes: 15,
            cookMinutes: 20,
            perServing: NutritionSummary(calories: 405, proteinG: 24, carbsG: 46, fatG: 14, fiberG: 7),
            estimatedCostPerServingPHP: 76,
            allergens: ["Shellfish"],
            tags: ["Filipino", "Veggie-Packed", "Batch-Friendly"],
            collections: ["Budget Meals", "Filipino Classics"],
            ingredients: [
                RecipeIngredientItem(name: "Kalabasa, Sitaw, Okra & Talong", amount: 600, unit: "g", localMeasure: "4 tasa", gramsEquivalent: 600, category: .vegetables, estimatedPricePHP: 95),
                RecipeIngredientItem(name: "Lean Pork Cubes", amount: 250, unit: "g", localMeasure: "1/4 kilo", gramsEquivalent: 250, category: .meatPoultry, estimatedPricePHP: 95),
                RecipeIngredientItem(name: "Shrimp Paste (Bagoong Alamang)", amount: 30, unit: "g", localMeasure: "2 kutsara", gramsEquivalent: 30, category: .seasoningsCondiments, estimatedPricePHP: 18),
                RecipeIngredientItem(name: "White Rice (uncooked)", amount: 200, unit: "g", localMeasure: "1.25 tasa", gramsEquivalent: 200, category: .riceGrains, estimatedPricePHP: 16)
            ],
            steps: [
                RecipeStepItem(stepNumber: 1, instruction: "Brown lean pork cubes with garlic, onion, and tomatoes.", timerSeconds: 360),
                RecipeStepItem(stepNumber: 2, instruction: "Stir in bagoong alamang and 1/2 tasa water, then add squash first.", timerSeconds: 300),
                RecipeStepItem(stepNumber: 3, instruction: "Add sitaw, okra, and eggplant; steam covered until tender-crisp.", timerSeconds: 360)
            ],
            sourceType: .builtIn,
            sourceAttribution: "Takal Verified Filipino Catalog",
            supportsBatchLeftovers: true
        ),
        CatalogRecipeDTO(
            id: "fil-bistek-tagalog",
            title: "Bistek Tagalog",
            subtitle: "Calamansi-soy seared beef sirloin topped with caramelized onion rings",
            mealSlots: [.lunch, .dinner],
            defaultServings: 3,
            prepMinutes: 15,
            cookMinutes: 20,
            perServing: NutritionSummary(calories: 495, proteinG: 41, carbsG: 44, fatG: 16, fiberG: 2),
            estimatedCostPerServingPHP: 128,
            allergens: ["Soy"],
            tags: ["Filipino", "High-Protein"],
            collections: ["High-Protein", "Filipino Classics"],
            ingredients: [
                RecipeIngredientItem(name: "Lean Beef Sirloin (thinly sliced)", amount: 450, unit: "g", localMeasure: "450 g", gramsEquivalent: 450, category: .meatPoultry, estimatedPricePHP: 270),
                RecipeIngredientItem(name: "White Onions (sliced into rings)", amount: 180, unit: "g", localMeasure: "2 piraso", gramsEquivalent: 180, category: .vegetables, estimatedPricePHP: 32),
                RecipeIngredientItem(name: "Calamansi & Soy Sauce", amount: 75, unit: "ml", localMeasure: "5 kutsara", gramsEquivalent: 75, category: .seasoningsCondiments, estimatedPricePHP: 20),
                RecipeIngredientItem(name: "White Rice (uncooked)", amount: 180, unit: "g", localMeasure: "1 tasa", gramsEquivalent: 180, category: .riceGrains, estimatedPricePHP: 14)
            ],
            steps: [
                RecipeStepItem(stepNumber: 1, instruction: "Marinate beef strips in soy sauce, calamansi juice, and black pepper.", timerSeconds: 900),
                RecipeStepItem(stepNumber: 2, instruction: "Quick-sear beef in hot pan, then simmer briefly with remaining marinade.", timerSeconds: 480),
                RecipeStepItem(stepNumber: 3, instruction: "Top with lightly sautéed onion rings and serve with steamed rice.", timerSeconds: 120)
            ],
            sourceType: .builtIn,
            sourceAttribution: "Takal Verified Filipino Catalog",
            supportsBatchLeftovers: true
        ),
        CatalogRecipeDTO(
            id: "fil-tapsilog",
            title: "Tapsilog (Balanced)",
            subtitle: "Lean beef tapa, garlic fried rice, sunny-side egg, and sliced tomatoes",
            mealSlots: [.breakfast, .lunch],
            defaultServings: 2,
            prepMinutes: 10,
            cookMinutes: 15,
            perServing: NutritionSummary(calories: 525, proteinG: 36, carbsG: 50, fatG: 18, fiberG: 2),
            estimatedCostPerServingPHP: 118,
            allergens: ["Soy", "Eggs"],
            tags: ["Filipino", "High-Protein", "Silog"],
            collections: ["High-Protein", "Filipino Classics"],
            ingredients: [
                RecipeIngredientItem(name: "Lean Beef Tapa", amount: 260, unit: "g", localMeasure: "260 g", gramsEquivalent: 260, category: .meatPoultry, estimatedPricePHP: 160),
                RecipeIngredientItem(name: "Chicken Eggs", amount: 120, unit: "g", localMeasure: "2 piraso", gramsEquivalent: 120, category: .eggsDairy, estimatedPricePHP: 18),
                RecipeIngredientItem(name: "White Rice (for Sinangag)", amount: 150, unit: "g", localMeasure: "1 tasa", gramsEquivalent: 150, category: .riceGrains, estimatedPricePHP: 12),
                RecipeIngredientItem(name: "Tomatoes & Garlic", amount: 120, unit: "g", localMeasure: "2 piraso", gramsEquivalent: 120, category: .vegetables, estimatedPricePHP: 20)
            ],
            steps: [
                RecipeStepItem(stepNumber: 1, instruction: "Pan-fry garlic in 1 kutsarita oil and toss in day-old rice for sinangag.", timerSeconds: 240),
                RecipeStepItem(stepNumber: 2, instruction: "Sear beef tapa until caramelized and cooked through.", timerSeconds: 300),
                RecipeStepItem(stepNumber: 3, instruction: "Fry eggs to preference and plate with fresh tomato slices.", timerSeconds: 180)
            ],
            sourceType: .builtIn,
            sourceAttribution: "Takal Verified Filipino Catalog",
            supportsBatchLeftovers: false
        ),
        CatalogRecipeDTO(
            id: "fil-tuna-pandesal",
            title: "Tuna Pandesal",
            subtitle: "Protein-packed calamansi tuna salad tucked in warm pandesal",
            mealSlots: [.breakfast, .merienda],
            defaultServings: 2,
            prepMinutes: 5,
            cookMinutes: 0,
            perServing: NutritionSummary(calories: 325, proteinG: 26, carbsG: 36, fatG: 8, fiberG: 3),
            estimatedCostPerServingPHP: 52,
            allergens: ["Fish", "Wheat"],
            tags: ["Filipino", "Quick", "Budget-Friendly"],
            collections: ["Budget Meals", "High-Protein"],
            ingredients: [
                RecipeIngredientItem(name: "Canned Tuna in Water", amount: 155, unit: "g", localMeasure: "1 can", gramsEquivalent: 155, category: .cannedGoods, estimatedPricePHP: 45),
                RecipeIngredientItem(name: "Pandesal", amount: 160, unit: "g", localMeasure: "4 piraso", gramsEquivalent: 160, category: .riceGrains, estimatedPricePHP: 24),
                RecipeIngredientItem(name: "Red Onion & Calamansi", amount: 45, unit: "g", localMeasure: "2 kutsara", gramsEquivalent: 45, category: .vegetables, estimatedPricePHP: 12)
            ],
            steps: [
                RecipeStepItem(stepNumber: 1, instruction: "Drain canned tuna and flake into a bowl with minced onion and calamansi.", timerSeconds: nil),
                RecipeStepItem(stepNumber: 2, instruction: "Season with black pepper and a touch of light mayo or yogurt.", timerSeconds: nil),
                RecipeStepItem(stepNumber: 3, instruction: "Spoon into warm pandesal halves and serve immediately.", timerSeconds: nil)
            ],
            sourceType: .builtIn,
            sourceAttribution: "Takal Verified Filipino Catalog",
            supportsBatchLeftovers: false
        ),
        CatalogRecipeDTO(
            id: "fil-ginisang-sardinas",
            title: "Ginisang Sardinas with Pechay",
            subtitle: "Budget-friendly sautéed sardines in tomato sauce with crisp pechay",
            mealSlots: [.breakfast, .lunch, .dinner],
            defaultServings: 2,
            prepMinutes: 5,
            cookMinutes: 10,
            perServing: NutritionSummary(calories: 365, proteinG: 23, carbsG: 45, fatG: 10, fiberG: 4),
            estimatedCostPerServingPHP: 46,
            allergens: ["Fish"],
            tags: ["Filipino", "Budget-Friendly", "15-Min"],
            collections: ["Budget Meals", "Filipino Classics"],
            ingredients: [
                RecipeIngredientItem(name: "Canned Sardines in Tomato Sauce", amount: 310, unit: "g", localMeasure: "2 cans", gramsEquivalent: 310, category: .cannedGoods, estimatedPricePHP: 52),
                RecipeIngredientItem(name: "Pechay (Bok Choy)", amount: 150, unit: "g", localMeasure: "1 tali", gramsEquivalent: 150, category: .vegetables, estimatedPricePHP: 22),
                RecipeIngredientItem(name: "Garlic & Onion", amount: 50, unit: "g", localMeasure: "1/2 tasa", gramsEquivalent: 50, category: .vegetables, estimatedPricePHP: 12),
                RecipeIngredientItem(name: "White Rice (uncooked)", amount: 120, unit: "g", localMeasure: "3/4 tasa", gramsEquivalent: 120, category: .riceGrains, estimatedPricePHP: 10)
            ],
            steps: [
                RecipeStepItem(stepNumber: 1, instruction: "Sauté garlic and onion until fragrant.", timerSeconds: 120),
                RecipeStepItem(stepNumber: 2, instruction: "Add sardines with sauce and 1/4 tasa water; simmer 3 minutes.", timerSeconds: 180),
                RecipeStepItem(stepNumber: 3, instruction: "Toss in pechay stems and leaves for 2 minutes until just tender.", timerSeconds: 120)
            ],
            sourceType: .builtIn,
            sourceAttribution: "Takal Verified Filipino Catalog",
            supportsBatchLeftovers: false
        ),
        CatalogRecipeDTO(
            id: "fil-tokwat-baboy",
            title: "Tokwa't Baboy",
            subtitle: "Crisp air-fried tofu and tender pork in soy-vinegar onion dressing",
            mealSlots: [.lunch, .dinner, .merienda],
            defaultServings: 3,
            prepMinutes: 10,
            cookMinutes: 25,
            perServing: NutritionSummary(calories: 390, proteinG: 31, carbsG: 18, fatG: 21, fiberG: 3),
            estimatedCostPerServingPHP: 78,
            allergens: ["Soy"],
            tags: ["Filipino", "High-Protein", "Low-Carb"],
            collections: ["High-Protein", "Budget Meals"],
            ingredients: [
                RecipeIngredientItem(name: "Firm Tofu (Tokwa)", amount: 350, unit: "g", localMeasure: "2 blocks", gramsEquivalent: 350, category: .pantryEssentials, estimatedPricePHP: 50),
                RecipeIngredientItem(name: "Lean Pork Shoulder", amount: 300, unit: "g", localMeasure: "300 g", gramsEquivalent: 300, category: .meatPoultry, estimatedPricePHP: 120),
                RecipeIngredientItem(name: "Soy Sauce & Vinegar", amount: 75, unit: "ml", localMeasure: "5 kutsara", gramsEquivalent: 75, category: .seasoningsCondiments, estimatedPricePHP: 15),
                RecipeIngredientItem(name: "Red Onion & Scallions", amount: 80, unit: "g", localMeasure: "1/2 tasa", gramsEquivalent: 80, category: .vegetables, estimatedPricePHP: 18)
            ],
            steps: [
                RecipeStepItem(stepNumber: 1, instruction: "Simmer pork until tender, then slice into bite-sized pieces.", timerSeconds: 1200),
                RecipeStepItem(stepNumber: 2, instruction: "Air-fry or pan-sear cubed tokwa until golden and crisp.", timerSeconds: 600),
                RecipeStepItem(stepNumber: 3, instruction: "Toss warm tofu and pork with soy-vinegar dressing and sliced onions.", timerSeconds: nil)
            ],
            sourceType: .builtIn,
            sourceAttribution: "Takal Verified Filipino Catalog",
            supportsBatchLeftovers: true
        ),
        CatalogRecipeDTO(
            id: "fil-arroz-caldo",
            title: "Arroz Caldo",
            subtitle: "Comforting ginger chicken rice porridge with boiled egg and calamansi",
            mealSlots: [.breakfast, .merienda, .dinner],
            defaultServings: 4,
            prepMinutes: 10,
            cookMinutes: 30,
            perServing: NutritionSummary(calories: 380, proteinG: 26, carbsG: 48, fatG: 9, fiberG: 2),
            estimatedCostPerServingPHP: 68,
            allergens: ["Eggs"],
            tags: ["Filipino", "Comfort", "Batch-Friendly"],
            collections: ["Budget Meals", "Filipino Classics"],
            ingredients: [
                RecipeIngredientItem(name: "Chicken Breast (shredded)", amount: 400, unit: "g", localMeasure: "2 tasa", gramsEquivalent: 400, category: .meatPoultry, estimatedPricePHP: 135),
                RecipeIngredientItem(name: "Glutinous & White Rice Mix", amount: 220, unit: "g", localMeasure: "1.25 tasa", gramsEquivalent: 220, category: .riceGrains, estimatedPricePHP: 22),
                RecipeIngredientItem(name: "Chicken Eggs (boiled)", amount: 240, unit: "g", localMeasure: "4 piraso", gramsEquivalent: 240, category: .eggsDairy, estimatedPricePHP: 36),
                RecipeIngredientItem(name: "Ginger, Garlic & Calamansi", amount: 60, unit: "g", localMeasure: "1/2 tasa", gramsEquivalent: 60, category: .vegetables, estimatedPricePHP: 20)
            ],
            steps: [
                RecipeStepItem(stepNumber: 1, instruction: "Sauté ginger strips, garlic, and chicken in a deep pot.", timerSeconds: 300),
                RecipeStepItem(stepNumber: 2, instruction: "Add washed rice and 6 tasa broth; simmer while stirring occasionally.", timerSeconds: 1200),
                RecipeStepItem(stepNumber: 3, instruction: "Serve hot with halved boiled egg, toasted garlic, and calamansi.", timerSeconds: nil)
            ],
            sourceType: .builtIn,
            sourceAttribution: "Takal Verified Filipino Catalog",
            supportsBatchLeftovers: true
        ),
        CatalogRecipeDTO(
            id: "intl-overnight-oats",
            title: "Peanut Banana Overnight Oats",
            subtitle: "No-cook rolled oats with lakatan banana, milk, and peanut butter",
            mealSlots: [.breakfast, .merienda],
            defaultServings: 2,
            prepMinutes: 5,
            cookMinutes: 0,
            perServing: NutritionSummary(calories: 360, proteinG: 16, carbsG: 50, fatG: 11, fiberG: 7),
            estimatedCostPerServingPHP: 54,
            allergens: ["Dairy", "Peanuts"],
            tags: ["No-Cook", "High-Fiber", "Meal Prep"],
            collections: ["Budget Meals", "TikTok Recipes"],
            ingredients: [
                RecipeIngredientItem(name: "Rolled Oats", amount: 100, unit: "g", localMeasure: "1 tasa", gramsEquivalent: 100, category: .riceGrains, estimatedPricePHP: 28),
                RecipeIngredientItem(name: "Low-Fat Milk", amount: 300, unit: "ml", localMeasure: "1.25 tasa", gramsEquivalent: 300, category: .eggsDairy, estimatedPricePHP: 32),
                RecipeIngredientItem(name: "Lakatan Banana", amount: 180, unit: "g", localMeasure: "2 piraso", gramsEquivalent: 180, category: .fruits, estimatedPricePHP: 24),
                RecipeIngredientItem(name: "Peanut Butter", amount: 30, unit: "g", localMeasure: "2 kutsara", gramsEquivalent: 30, category: .pantryEssentials, estimatedPricePHP: 18)
            ],
            steps: [
                RecipeStepItem(stepNumber: 1, instruction: "Combine rolled oats, milk, and peanut butter in two jars.", timerSeconds: nil),
                RecipeStepItem(stepNumber: 2, instruction: "Chill overnight for at least 6 hours.", timerSeconds: nil),
                RecipeStepItem(stepNumber: 3, instruction: "Top with sliced lakatan banana right before eating.", timerSeconds: nil)
            ],
            sourceType: .builtIn,
            sourceAttribution: "Takal Verified Everyday Catalog",
            supportsBatchLeftovers: true
        ),
        CatalogRecipeDTO(
            id: "intl-grilled-chicken-bowl",
            title: "Inasal-Style Grilled Chicken Bowl",
            subtitle: "Calamansi-lemongrass grilled chicken breast over rice and ensaladang pipino",
            mealSlots: [.lunch, .dinner],
            defaultServings: 2,
            prepMinutes: 10,
            cookMinutes: 20,
            perServing: NutritionSummary(calories: 470, proteinG: 44, carbsG: 48, fatG: 11, fiberG: 4),
            estimatedCostPerServingPHP: 96,
            allergens: [],
            tags: ["High-Protein", "Filipino Fusion", "Meal Prep"],
            collections: ["High-Protein", "TikTok Recipes"],
            ingredients: [
                RecipeIngredientItem(name: "Chicken Breast Fillet", amount: 360, unit: "g", localMeasure: "2 fillets", gramsEquivalent: 360, category: .meatPoultry, estimatedPricePHP: 135),
                RecipeIngredientItem(name: "Cucumber & Tomatoes", amount: 200, unit: "g", localMeasure: "1.5 tasa", gramsEquivalent: 200, category: .vegetables, estimatedPricePHP: 30),
                RecipeIngredientItem(name: "White Rice (uncooked)", amount: 140, unit: "g", localMeasure: "1 tasa", gramsEquivalent: 140, category: .riceGrains, estimatedPricePHP: 12),
                RecipeIngredientItem(name: "Calamansi & Vinegar", amount: 45, unit: "ml", localMeasure: "3 kutsara", gramsEquivalent: 45, category: .seasoningsCondiments, estimatedPricePHP: 10)
            ],
            steps: [
                RecipeStepItem(stepNumber: 1, instruction: "Marinate chicken breast in calamansi, vinegar, garlic, and annatto oil.", timerSeconds: 600),
                RecipeStepItem(stepNumber: 2, instruction: "Grill or pan-sear chicken 6 minutes per side until cooked through.", timerSeconds: 720),
                RecipeStepItem(stepNumber: 3, instruction: "Slice over steamed rice and pair with cucumber-tomato salad.", timerSeconds: nil)
            ],
            sourceType: .builtIn,
            sourceAttribution: "Takal Verified Everyday Catalog",
            supportsBatchLeftovers: true
        )
    ]

    public static let defaultPantryStaples: [(name: String, grams: Double, label: String, category: GroceryCategory)] = [
        ("White Rice (uncooked)", 1000, "1 kg", .riceGrains),
        ("Garlic (Bawang)", 100, "1 head", .vegetables),
        ("Soy Sauce (Toyo)", 250, "1/2 bottle", .seasoningsCondiments),
        ("Cane Vinegar (Suka)", 250, "1/2 bottle", .seasoningsCondiments),
        ("Cooking Oil", 250, "1/2 bottle", .pantryEssentials)
    ]
}
