import NuviaCore
import SwiftData
import SwiftUI

/// The food library: the user's own foods, favourites, and everything built in.
struct FoodsView: View {
    @Environment(FoodCatalog.self) private var catalog
    @Query private var usages: [FoodUsage]
    @State private var query = ""
    @State private var newFood: FoodForm.Mode?
    @State private var newRecipe: RecipeDraft?

    var body: some View {
        let usage = usages.byKey
        NavigationStack {
            List {
                if query.isEmpty {
                    library(usage)
                } else {
                    let found = catalog.search(query, usage: usage).filter { $0.source != .logged }
                    if found.isEmpty {
                        ContentUnavailableView.search(text: query)
                            .listRowBackground(Color.clear)
                    }
                    FoodLinks(items: found, usage: usage)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.page)
            .scrollDismissesKeyboard(.immediately)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search foods")
            .autocorrectionDisabled()
            .navigationTitle("Foods")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu("New", systemImage: "plus") {
                        Button("New Recipe", systemImage: "frying.pan") { newRecipe = RecipeDraft() }
                        Button("New Food", systemImage: "carrot") { newFood = .create }
                    }
                }
            }
            .navigationDestination(for: FoodItem.self) { FoodDetailView(item: $0) }
            .navigationDestination(for: BuiltInFood.Category.self) { CategoryView(category: $0) }
        }
        .sheet(item: $newFood) { FoodForm(mode: $0) }
        .sheet(item: $newRecipe) { RecipeEditorView(draft: $0, recipe: nil) }
    }

    @ViewBuilder
    private func library(_ usage: [String: FoodUsage]) -> some View {
        let favorites = usages.filter(\.isFavorite).compactMap { catalog.item($0.foodKey) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        if !favorites.isEmpty {
            Section("Favorites") { FoodLinks(items: favorites, usage: usage) }
        }
        Section("My recipes") {
            let recipes = catalog.userItems.filter { $0.source == .recipe }
            FoodLinks(items: recipes, usage: usage)
            if recipes.isEmpty {
                Button("Create Your First Recipe", systemImage: "plus") { newRecipe = RecipeDraft() }
            }
        }
        Section("My foods") {
            let own = catalog.userItems.filter { $0.source == .custom }
            FoodLinks(items: own, usage: usage)
            if own.isEmpty {
                Button("Create Your First Food", systemImage: "plus") { newFood = .create }
            }
        }
        Section("Dishes") { categories(BuiltInFood.Category.dishes) }
        Section("Basic foods") { categories(BuiltInFood.Category.ingredients) }
    }

    private func categories(_ categories: [BuiltInFood.Category]) -> some View {
        ForEach(categories) { category in
            NavigationLink(value: category) {
                LabeledContent {
                    Text(FoodLibrary.foods.count { $0.category == category }, format: .number)
                } label: {
                    Text(category.title)
                }
            }
        }
    }
}

private struct FoodLinks: View {
    let items: [FoodItem]
    let usage: [String: FoodUsage]

    var body: some View {
        ForEach(items) { item in
            NavigationLink(value: item) { FoodRow(item: item, usage: usage[item.id]) }
        }
    }
}

private struct CategoryView: View {
    let category: BuiltInFood.Category
    @Query private var usages: [FoodUsage]

    var body: some View {
        List {
            FoodLinks(
                items: FoodLibrary.foods.filter { $0.category == category }.map(\.item)
                    .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending },
                usage: usages.byKey)
        }
        .scrollContentBackground(.hidden)
        .background(Color.page)
        .navigationTitle(category.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
