import SwiftData
import SwiftUI

public struct CookbookView: View {
    public enum Filter: String, CaseIterable, Identifiable {
        case all = "All"
        case favorites = "Favorites"
        case imported = "Imported"
        case myRecipes = "My Recipes"
        case highProtein = "High-Protein"
        case budget = "Budget Meals"
        case tiktok = "TikTok Recipes"

        public var id: String { rawValue }
    }

    @Environment(AppContainer.self) private var container
    @Query(sort: \RecipeRecord.title) private var recipes: [RecipeRecord]

    @State private var selectedFilter: Filter = .all
    @State private var searchText: String = ""
    @State private var showImportSheet: Bool = false
    @State private var showCreateSheet: Bool = false

    public init() {}

    private var filteredRecipes: [RecipeRecord] {
        recipes.filter { recipe in
            let matchesSearch = searchText.isEmpty
                || recipe.title.localizedCaseInsensitiveContains(searchText)
                || recipe.tags.contains(where: { $0.localizedCaseInsensitiveContains(searchText) })

            guard matchesSearch else { return false }

            switch selectedFilter {
            case .all: return true
            case .favorites: return recipe.isFavorite
            case .imported: return recipe.sourceType == .imported
            case .myRecipes: return recipe.sourceType == .userCreated
            case .highProtein: return recipe.collections.contains("High-Protein") || recipe.proteinPerServingG >= 30
            case .budget: return recipe.collections.contains("Budget Meals") || recipe.estimatedCostPerServingPHP <= 75
            case .tiktok: return recipe.collections.contains("TikTok Recipes")
            }
        }
    }

    public var body: some View {
        List {
            if let pending = container.pendingSharePayload {
                Section {
                    HStack(spacing: 12) {
                        Image(systemName: "square.and.arrow.down.fill")
                            .foregroundStyle(TakalColors.accentPrimary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Pending Shared Recipe")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(TakalColors.inkPrimary)
                            Text(pending.sourceURL ?? pending.rawText)
                                .font(.caption)
                                .foregroundStyle(TakalColors.inkSecondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Button("Review") {
                            showImportSheet = true
                        }
                        .buttonStyle(TakalSecondaryButtonStyle())
                    }
                }
            }

            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Filter.allCases) { filter in
                            let isSelected = selectedFilter == filter
                            Button(filter.rawValue) {
                                selectedFilter = filter
                            }
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .foregroundStyle(isSelected ? TakalColors.accentOnPrimary : TakalColors.inkPrimary)
                            .background(
                                Capsule()
                                    .fill(isSelected ? TakalColors.accentPrimary : TakalColors.surfaceSecondary)
                            )
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                .listRowBackground(Color.clear)
            }

            Section("Recipes (\(filteredRecipes.count))") {
                if filteredRecipes.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("No matching recipes")
                            .font(.subheadline.weight(.semibold))
                        Text("Import a TikTok, Instagram, or web recipe, or create your own family dish.")
                            .font(.caption)
                            .foregroundStyle(TakalColors.inkSecondary)
                    }
                    .padding(.vertical, 8)
                } else {
                    ForEach(filteredRecipes, id: \.id) { recipe in
                        NavigationLink {
                            RecipeDetailView(recipe: recipe)
                        } label: {
                            HStack(spacing: 14) {
                                RecipeImageView(recipeID: recipe.id, title: recipe.title, cornerRadius: 10)
                                    .frame(width: 56, height: 56)

                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Text(recipe.title)
                                            .font(.headline)
                                            .foregroundStyle(TakalColors.inkPrimary)
                                            .lineLimit(1)
                                        if recipe.isFavorite {
                                            Image(systemName: "heart.fill")
                                                .font(.caption)
                                                .foregroundStyle(TakalColors.accentPrimary)
                                        }
                                    }
                                    Text("\(Int(recipe.caloriesPerServing.rounded())) kcal · \(Int(recipe.proteinPerServingG.rounded())) g P · \(TakalFormatters.php(recipe.estimatedCostPerServingPHP))")
                                        .font(.caption)
                                        .monospacedDigit()
                                        .foregroundStyle(TakalColors.inkSecondary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 4)
                                TagPill(recipe.sourceType.displayName, tone: .neutral)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(TakalColors.canvas.ignoresSafeArea())
        .searchable(text: $searchText, prompt: "Search your cookbook")
        .navigationTitle("Cookbook")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("Import Recipe", systemImage: "link.badge.plus") {
                    showImportSheet = true
                }
                .accessibilityIdentifier("cookbook.importButton")

                Button("New Recipe", systemImage: "plus") {
                    showCreateSheet = true
                }
                .accessibilityIdentifier("cookbook.newRecipeButton")
            }
        }
        .sheet(isPresented: $showImportSheet) {
            ImportRecipeSheet(initialInput: container.consumePendingShareImport() ?? "")
        }
        .sheet(isPresented: $showCreateSheet) {
            CreateRecipeSheet()
        }
    }
}
