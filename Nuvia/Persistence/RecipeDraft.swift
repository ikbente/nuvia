import Foundation
import NuviaCore
import SwiftData

/// A recipe being edited. Nothing reaches the database until it is saved.
struct RecipeDraft: Equatable, Identifiable {
    struct Ingredient: Identifiable, Equatable {
        let id = UUID()
        /// Meal, day and time are not used for ingredients.
        var food: EntryDraft
    }

    let id = UUID()
    var name = ""
    var notes = ""
    var servings = 4.0
    /// Zero when unknown.
    var totalWeight = 0.0
    var ingredients: [Ingredient] = []
    /// Cooked ahead and eaten over several days.
    var isMealPrep = false

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var nutrition: RecipeNutrition {
        RecipeNutrition(
            ingredients: ingredients.map(\.food.total), servings: servings,
            totalWeight: totalWeight > 0 ? totalWeight : nil)
    }

    var isValid: Bool {
        !trimmedName.isEmpty && !ingredients.isEmpty && servings > 0 && servings <= 1_000
            && totalWeight <= 100_000 && ingredients.allSatisfy(\.food.isValid)
    }
}

extension RecipeDraft {
    init(isMealPrep: Bool) { self.isMealPrep = isMealPrep }

    init(recipe: Recipe) {
        name = recipe.name
        notes = recipe.notes
        servings = recipe.servings
        totalWeight = recipe.totalWeight ?? 0
        ingredients = recipe.sortedIngredients.map { Ingredient(food: .ingredient($0)) }
        isMealPrep = recipe.isMealPrep ?? false
    }

    /// Starts from the typical recipe behind a built-in dish.
    init(dish: BuiltInFood) {
        name = dish.item.name
        guard let composition = dish.composition else { return }
        totalWeight = composition.cookedWeight
        if let serving = dish.item.servings.first {
            servings = max((composition.cookedWeight / serving.amount).rounded(), 1)
        }
        ingredients = composition.parts.compactMap { part in
            FoodLibrary.food(id: part.foodID).map { .init(food: .ingredient($0.item, grams: part.grams)) }
        }
    }
}

extension EntryDraft {
    static func ingredient(
        name: String, foodKey: String?, basis: NutritionBasis, facts: NutritionFacts,
        servings: [PortionUnit], portion: Portion
    ) -> EntryDraft {
        EntryDraft(
            name: name, foodKey: foodKey, basis: basis, facts: facts, servings: servings, portion: portion,
            meal: .snacks, day: DayKey(rawValue: 0), time: .distantPast)
    }

    /// Ingredients start at 100 g or 100 ml, which suits cooking better than a serving.
    static func ingredient(_ item: FoodItem, grams: Double = 100) -> EntryDraft {
        let portion = item.basis == .perServing
            ? item.defaultPortion : Portion(quantity: grams, unit: item.basis.standardUnits[0])
        return ingredient(
            name: item.name, foodKey: item.source == .logged ? nil : item.id, basis: item.basis,
            facts: item.facts, servings: item.servings, portion: portion)
    }
}

extension Recipe {
    var nutrition: RecipeNutrition {
        RecipeNutrition(ingredients: ingredients.map(\.facts), servings: servings, totalWeight: totalWeight)
    }

    /// `FoodItem.id` of this recipe.
    var key: String { "recipe:\(id.uuidString)" }

    var sortedIngredients: [RecipeIngredient] { ingredients.sorted { $0.sortIndex < $1.sortIndex } }

    var item: FoodItem {
        nutrition.item(id: key, name: name, detail: String.app("Recipe for \(servings.upToTwoDecimals)"))
    }
}

extension ModelContext {
    /// Creates a recipe, or replaces the contents of an existing one.
    @discardableResult
    func save(_ draft: RecipeDraft, to existing: Recipe?) throws -> Recipe {
        let recipe = existing ?? Recipe(name: "", servings: 1)
        if existing == nil { insert(recipe) }
        recipe.name = draft.trimmedName
        recipe.notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        recipe.servings = draft.servings
        recipe.totalWeight = draft.totalWeight > 0 ? draft.totalWeight : nil
        recipe.isMealPrep = draft.isMealPrep
        if !draft.isMealPrep {
            recipe.preparedDay = nil
            recipe.portionsLeft = nil
        }
        for old in recipe.ingredients { delete(old) }
        recipe.ingredients = draft.ingredients.enumerated().map { index, ingredient in
            let food = ingredient.food
            return RecipeIngredient(
                sortIndex: index, name: food.trimmedName, foodKey: food.foodKey, basis: food.basis,
                facts: food.facts, servings: food.servings, portion: food.portion)
        }
        try saveOrRollback()
        return recipe
    }
}
