import Foundation

/// Nutrition of a recipe, always derived from its ingredients.
public struct RecipeNutrition: Hashable, Sendable {
    public let total: NutritionFacts
    public let servings: Double
    /// Weight of the finished dish in grams, when known.
    public let totalWeight: Double?

    public init(ingredients: [NutritionFacts], servings: Double, totalWeight: Double?) {
        total = ingredients.total()
        self.servings = servings > 0 ? servings : 1
        self.totalWeight = totalWeight.flatMap { $0 > 0 ? $0 : nil }
    }

    public var perServing: NutritionFacts { total.scaled(by: 1 / servings) }
    public var per100g: NutritionFacts? { totalWeight.map { total.scaled(by: 100 / $0) } }

    /// The recipe as a loggable food. With a known weight it can be logged in grams too.
    public func item(id: String, name: String, detail: String) -> FoodItem {
        if let per100g, let totalWeight {
            return FoodItem(
                id: id, source: .recipe, name: name, detail: detail, basis: .per100g, facts: per100g,
                servings: [PortionUnit(label: "serving", amount: totalWeight / servings)])
        }
        return FoodItem(id: id, source: .recipe, name: name, detail: detail, basis: .perServing, facts: perServing)
    }
}

extension Sequence where Element == EntryDraft {
    /// Combined weight of raw ingredients (1 ml counted as 1 g), or nil if any has no weight.
    public func ingredientWeight() -> Double? {
        var sum = 0.0
        for draft in self {
            guard draft.basis != .perServing else { return nil }
            sum += draft.portion.baseAmount
        }
        return sum > 0 ? sum : nil
    }
}
