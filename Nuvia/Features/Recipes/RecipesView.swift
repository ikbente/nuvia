import NuviaCore
import SwiftData
import SwiftUI

/// The user's own collection: meals, recipes, prepared food and own foods. The library of all
/// foods is in the Add screen.
struct RecipesView: View {
    private enum Shelf: String, CaseIterable, Identifiable {
        case meals, recipes, prep, foods
        var id: String { rawValue }

        var title: LocalizedStringKey {
            switch self {
            case .meals: "Meals"
            case .recipes: "Recipes"
            case .prep: "Prepped"
            case .foods: "Foods"
            }
        }
    }

    @Environment(\.modelContext) private var context
    @Environment(FoodCatalog.self) private var catalog
    @Query(sort: \SavedMeal.name) private var meals: [SavedMeal]
    @Query(sort: \Recipe.name) private var recipes: [Recipe]
    @Query private var usages: [FoodUsage]
    @State private var shelf = Shelf.meals
    @State private var mealFilter: Meal?
    @State private var query = ""
    @State private var logging: SavedMeal?
    @State private var editing: SavedMeal?
    @State private var newMeal: MealDraft?
    @State private var newRecipe: RecipeDraft?
    @State private var newFood: FoodForm.Mode?
    @State private var logged = 0
    @State private var errorMessage: String?

    private let columns = [GridItem(.adaptive(minimum: 158), spacing: 14, alignment: .top)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if query.isEmpty {
                        Picker("Collection", selection: $shelf.animation(.snappy)) {
                            ForEach(Shelf.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        switch shelf {
                        case .meals: mealShelf
                        case .recipes: recipeShelf
                        case .prep: prepShelf
                        case .foods: foodShelf
                        }
                    } else {
                        results
                    }
                }
                .padding(.horizontal, Metrics.pagePadding)
                .padding(.vertical, 8)
            }
            .background(Color.page)
            .scrollDismissesKeyboard(.immediately)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search your collection")
            .autocorrectionDisabled()
            .navigationTitle("Recipes")
            .reservesBottomBar()
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu("New", systemImage: "plus") {
                        Button("New Meal", systemImage: "takeoutbag.and.cup.and.straw") { newMeal = MealDraft() }
                        Button("New Recipe", systemImage: "frying.pan") { newRecipe = RecipeDraft() }
                        Button("New Food", systemImage: "carrot") { newFood = .create }
                    }
                }
            }
            .navigationDestination(for: FoodItem.self) { FoodDetailView(item: $0) }
            .navigationDestination(for: UUID.self) { id in
                if let recipe = recipes.first(where: { $0.id == id }) { RecipeDetailView(recipe: recipe) }
            }
        }
        .sheet(item: $logging) { LogMealView(meal: $0, request: AddFoodRequest(day: .today())) { logged += 1 } }
        .sheet(item: $editing) { MealEditorView(draft: MealDraft($0), saved: $0) }
        .sheet(item: $newMeal) { MealEditorView(draft: $0, saved: nil) }
        .sheet(item: $newRecipe) { RecipeEditorView(draft: $0, recipe: nil) }
        .sheet(item: $newFood) { FoodForm(mode: $0) }
        .sensoryFeedback(.success, trigger: logged)
        .errorAlert($errorMessage)
        #if DEBUG
        .onAppear { if let name = DebugLaunch.shelf, let start = Shelf(rawValue: name) { shelf = start } }
        #endif
    }

    // MARK: Meals

    @ViewBuilder
    private var mealShelf: some View {
        if meals.isEmpty {
            empty(
                "No meals yet", "takeoutbag.and.cup.and.straw",
                "Save foods you eat together, like your usual breakfast, and log them with one tap.", "New Meal"
            ) { newMeal = MealDraft() }
        } else {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    chip("All", nil)
                    ForEach(Meal.allCases) { chip($0.title, $0) }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            let shown = meals.filter { mealFilter == nil || $0.meal == nil || $0.meal == mealFilter }
            if shown.isEmpty {
                Text("No meals for this time of day.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
            }
            mealGrid(shown)
        }
    }

    private func chip(_ title: LocalizedStringKey, _ meal: Meal?) -> some View {
        let isSelected = mealFilter == meal
        return Button { withAnimation(.snappy) { mealFilter = meal } } label: {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(isSelected ? AnyShapeStyle(Color.onBrand) : AnyShapeStyle(.primary))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(isSelected ? AnyShapeStyle(Color.brand) : AnyShapeStyle(Color.surface), in: .capsule)
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func mealGrid(_ meals: [SavedMeal]) -> some View {
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(meals) { meal in
                Button { logging = meal } label: {
                    CollectionCard(
                        title: meal.name, detail: "\(meal.facts.calories.wholeNumber) kcal",
                        note: String.app("\(meal.items.count) foods")
                    ) {
                        FoodCollage(foodKeys: meal.sortedItems.compactMap(\.foodKey), symbol: "takeoutbag.and.cup.and.straw")
                    }
                }
                .buttonStyle(PressedScale())
                .contextMenu {
                    Button("Add to Diary", systemImage: "plus") { logging = meal }
                    Button("Edit Meal", systemImage: "pencil") { editing = meal }
                }
                .accessibilityHint("Adds this meal to your diary")
                .accessibilityAction(named: "Edit Meal") { editing = meal }
            }
        }
    }

    // MARK: Recipes

    @ViewBuilder
    private var recipeShelf: some View {
        if recipes.isEmpty {
            empty(
                "No recipes yet", "frying.pan",
                "Add ingredients and servings, and Nuvia works out the nutrition of each portion.", "New Recipe"
            ) { newRecipe = RecipeDraft() }
        } else {
            recipeGrid(recipes)
        }
    }

    private func recipeGrid(_ recipes: [Recipe]) -> some View {
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(recipes) { recipe in
                let nutrition = recipe.nutrition
                NavigationLink(value: recipe.id) {
                    CollectionCard(
                        title: recipe.name, detail: "\(nutrition.perServing.calories.wholeNumber) kcal",
                        note: String.app("per serving")
                    ) {
                        FoodCollage(
                            ownKey: recipe.key, foodKeys: recipe.sortedIngredients.compactMap(\.foodKey), symbol: "frying.pan")
                    }
                }
                .buttonStyle(PressedScale())
            }
        }
    }

    // MARK: Meal prep

    @ViewBuilder
    private var prepShelf: some View {
        let prepared = recipes.filter { $0.isMealPrep == true }
        if prepared.isEmpty {
            empty(
                "Nothing prepared", "refrigerator",
                "Mark a recipe as meal prep to keep track of the portions you cooked ahead.",
                recipes.isEmpty ? "New Recipe" : "Show Recipes"
            ) {
                if recipes.isEmpty {
                    newRecipe = RecipeDraft(isMealPrep: true)
                } else {
                    withAnimation { shelf = .recipes }
                }
            }
        } else {
            ForEach(prepared) { recipe in
                NavigationLink(value: recipe.id) { PrepCard(recipe: recipe) { logged += 1 } }
                    .buttonStyle(.plain)
            }
        }
    }

    // MARK: Foods

    @ViewBuilder
    private var foodShelf: some View {
        let usage = usages.byKey
        let favorites = usages.filter(\.isFavorite).compactMap { catalog.item($0.foodKey) }
            .filter { $0.source != .recipe }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        let own = catalog.userItems.filter { $0.source == .custom }
        if favorites.isEmpty && own.isEmpty {
            empty(
                "No foods of your own", "carrot",
                "Foods you create, scan or mark with a star appear here.", "New Food"
            ) { newFood = .create }
        }
        if !favorites.isEmpty { foodList("Favorites", favorites, usage) }
        if !own.isEmpty { foodList("My foods", own, usage) }
    }

    private func foodList(_ title: LocalizedStringKey, _ items: [FoodItem], _ usage: [String: FoodUsage]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            LazyVStack(spacing: 0) {
                ForEach(items) { item in
                    NavigationLink(value: item) { FoodRow(item: item, usage: usage[item.id]) }
                        .buttonStyle(.plain)
                        .padding(.vertical, 9)
                    if item.id != items.last?.id { Divider().padding(.leading, 58) }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 5)
            .background(Color.surface, in: .rect(cornerRadius: Metrics.cornerRadius, style: .continuous))
        }
    }

    // MARK: Search

    @ViewBuilder
    private var results: some View {
        let words = query.trimmingCharacters(in: .whitespaces)
        let foundMeals = meals.filter { $0.name.localizedStandardContains(words) }
        let foundRecipes = recipes.filter { $0.name.localizedStandardContains(words) }
        let foundFoods = catalog.userItems.filter {
            $0.source == .custom && ($0.name.localizedStandardContains(words) || $0.detail.localizedStandardContains(words))
        }
        if foundMeals.isEmpty && foundRecipes.isEmpty && foundFoods.isEmpty {
            ContentUnavailableView(
                "Not in your collection", systemImage: "magnifyingglass",
                description: Text("This searches only your own meals, recipes and foods. Use the Add button to search all foods."))
                .padding(.top, 40)
        }
        if !foundMeals.isEmpty {
            Text("Meals").font(.headline)
            mealGrid(foundMeals)
        }
        if !foundRecipes.isEmpty {
            Text("Recipes").font(.headline)
            recipeGrid(foundRecipes)
        }
        if !foundFoods.isEmpty { foodList("My foods", foundFoods, usages.byKey) }
    }

    private func empty(
        _ title: LocalizedStringKey, _ symbol: String, _ text: LocalizedStringKey, _ button: LocalizedStringKey,
        action: @escaping () -> Void
    ) -> some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            Text(text)
        } actions: {
            Button(action: action) { Text(button).foregroundStyle(Color.onBrand) }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
        }
        .padding(.top, 40)
    }
}

/// A picture with a name and calories.
struct CollectionCard<Picture: View>: View {
    let title: String
    let detail: LocalizedStringKey
    let note: String
    @ViewBuilder let picture: Picture

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .aspectRatio(4 / 3, contentMode: .fit)
                .overlay { picture }
                .clipped()
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
                Text("\(Text(detail).fontWeight(.medium).foregroundStyle(.primary)) · \(note)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surface)
        .clipShape(.rect(cornerRadius: Metrics.cornerRadius, style: .continuous))
        .contentShape(.rect(cornerRadius: Metrics.cornerRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// A recipe cooked ahead, with what is left of it.
private struct PrepCard: View {
    let recipe: Recipe
    let onLog: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                FoodCollage(
                    ownKey: recipe.key, foodKeys: recipe.sortedIngredients.compactMap(\.foodKey), symbol: "frying.pan")
                    .frame(width: 72, height: 72)
                    .clipShape(.rect(cornerRadius: 14, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(recipe.name).font(.headline)
                    Text("\(recipe.nutrition.perServing.calories.wholeNumber) kcal per serving")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            PrepControls(recipe: recipe, onLog: onLog)
        }
        .surface(padding: 14)
    }
}

/// Portions left of a batch, with logging one and cooking again.
struct PrepControls: View {
    let recipe: Recipe
    var onLog: () -> Void = {}

    @Environment(\.modelContext) private var context
    @State private var errorMessage: String?

    var body: some View {
        let left = recipe.portionsLeft ?? 0
        VStack(alignment: .leading, spacing: 10) {
            if let day = recipe.preparedDay {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(left.upToOneDecimal) of \(recipe.servings.upToOneDecimal) portions left")
                        .font(.subheadline.weight(.medium))
                        .contentTransition(.numericText(value: left))
                    Spacer(minLength: 8)
                    Text("Cooked \(Text(day.noon(), format: .dateTime.weekday().day().month()))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .monospacedDigit()
                ProgressBar(fraction: recipe.servings > 0 ? left / recipe.servings : 0, color: .brand)
            } else {
                Text("Not cooked yet").font(.subheadline).foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                if left > 0 {
                    Button { perform(log) } label: {
                        Label("Log a Portion", systemImage: "plus")
                            .foregroundStyle(Color.onBrand)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
                Button { perform { try context.markPrepared(recipe) } } label: {
                    Label(recipe.preparedDay == nil ? "Cooked Today" : "Cooked Again", systemImage: "arrow.clockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .buttonBorderShape(.capsule)
        }
        .errorAlert($errorMessage)
    }

    private func log() throws {
        let left = recipe.portionsLeft ?? 0
        let request = AddFoodRequest(day: .today())
        try context.logPrepared(recipe, servings: min(left, 1), meal: request.meal, day: request.day)
        onLog()
    }

    private func perform(_ change: () throws -> Void) {
        withAnimation {
            do { try change() } catch { errorMessage = error.localizedDescription }
        }
    }
}
