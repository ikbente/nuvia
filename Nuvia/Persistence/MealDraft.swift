import Foundation
import NuviaCore
import SwiftData

/// A saved meal being edited. Nothing reaches the database until it is saved.
struct MealDraft: Equatable, Identifiable {
    let id = UUID()
    var name = ""
    var meal: Meal?
    var items: [RecipeDraft.Ingredient] = []

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    var facts: NutritionFacts { items.map(\.food.total).total() }
    var isValid: Bool { !trimmedName.isEmpty && !items.isEmpty && items.allSatisfy(\.food.isValid) }
}

extension MealDraft {
    init(_ saved: SavedMeal) {
        name = saved.name
        meal = saved.meal
        items = saved.sortedItems.map { .init(food: .ingredient($0)) }
    }

    /// Starts from what was logged for a meal.
    init(entries: [DiaryEntry], meal: Meal) {
        self.meal = meal
        items = entries.map { .init(food: .ingredient($0)) }
    }
}

extension EntryDraft {
    /// A stored food with its amount, without meal and day.
    static func ingredient(_ stored: some PortionStoring & NamedFood) -> EntryDraft {
        .ingredient(
            name: stored.name, foodKey: stored.foodKey, basis: stored.basis, facts: stored.basisFacts,
            servings: stored.servings, portion: stored.portion)
    }
}

/// A stored food that remembers where it came from.
protocol NamedFood {
    var name: String { get }
    var foodKey: String? { get }
}

extension DiaryEntry: NamedFood {}
extension RecipeIngredient: NamedFood {}
extension SavedMealItem: NamedFood {}

extension Sequence where Element == EntryDraft {
    /// These foods as diary entries, with every amount multiplied by `factor`.
    func entries(meal: Meal, day: DayKey, factor: Double, time: Date = .now) -> [EntryDraft] {
        map { food in
            var draft = food
            draft.portion = draft.portion.scaled(by: factor)
            draft.meal = meal
            draft.day = day
            draft.time = time
            return draft
        }
    }
}

extension ModelContext {
    /// Creates a saved meal, or replaces the contents of an existing one.
    @discardableResult
    func save(_ draft: MealDraft, to existing: SavedMeal?) throws -> SavedMeal {
        let saved = existing ?? SavedMeal(name: "", meal: nil)
        if existing == nil { insert(saved) }
        saved.name = draft.trimmedName
        saved.meal = draft.meal
        for old in saved.items { delete(old) }
        saved.items = draft.items.enumerated().map { index, item in
            let food = item.food
            return SavedMealItem(
                sortIndex: index, name: food.trimmedName, foodKey: food.foodKey, basis: food.basis,
                facts: food.facts, servings: food.servings, portion: food.portion)
        }
        try saveOrRollback()
        return saved
    }

    /// A new batch of a recipe: all its servings are there again.
    func markPrepared(_ recipe: Recipe, on day: DayKey = .today(), today: DayKey = .today()) throws {
        try day.requireStarted(today: today)
        recipe.isMealPrep = true
        recipe.preparedDay = day
        recipe.portionsLeft = recipe.servings
        try saveOrRollback()
    }

    /// Logs servings of a prepared recipe and takes them from what is left.
    func logPrepared(
        _ recipe: Recipe, servings: Double = 1, meal: Meal, day: DayKey, today: DayKey = .today()
    ) throws {
        var draft = EntryDraft(item: recipe.item, meal: meal, day: day)
        draft.portion.quantity = servings
        try day.requireStarted(today: today)
        if let left = recipe.portionsLeft { recipe.portionsLeft = max(left - servings, 0) }
        try log(draft, today: today)
    }
}
