import Foundation
import NuviaCore

/// Stored nutrition columns shared by foods, diary entries and recipe ingredients.
protocol NutritionStoring: AnyObject {
    var basisRaw: String { get set }
    var calories: Double { get set }
    var protein: Double { get set }
    var carbs: Double { get set }
    var fat: Double { get set }
    var servingsData: Data { get set }
}

extension NutritionStoring {
    var basis: NutritionBasis {
        get { NutritionBasis(rawValue: basisRaw) ?? .per100g }
        set { basisRaw = newValue.rawValue }
    }

    /// Nutrition for `basis`, not for the amount eaten.
    var basisFacts: NutritionFacts {
        get { NutritionFacts(calories: calories, protein: protein, carbs: carbs, fat: fat) }
        set {
            calories = newValue.calories
            protein = newValue.protein
            carbs = newValue.carbs
            fat = newValue.fat
        }
    }

    var servings: [PortionUnit] {
        get { PortionUnit.decode(servingsData) }
        set { servingsData = PortionUnit.encode(newValue) }
    }
}

/// A stored food together with how much of it was used.
protocol PortionStoring: NutritionStoring {
    var quantity: Double { get set }
    var unitLabel: String { get set }
    var unitAmount: Double { get set }
}

extension PortionStoring {
    var portion: Portion {
        get { Portion(quantity: quantity, unit: PortionUnit(label: unitLabel, amount: unitAmount)) }
        set {
            quantity = newValue.quantity
            unitLabel = newValue.unit.label
            unitAmount = newValue.unit.amount
        }
    }

    /// Nutrition for the stored amount. Always derived, so it cannot go stale.
    var facts: NutritionFacts { portion.facts(for: basisFacts, basis: basis) }
}

extension Food: NutritionStoring {}
extension DiaryEntry: PortionStoring {}
extension RecipeIngredient: PortionStoring {}

extension DiaryEntry {
    var day: DayKey {
        get { DayKey(rawValue: dayKey) }
        set { dayKey = newValue.rawValue }
    }

    var meal: Meal {
        get { Meal(rawValue: mealRaw) ?? .snacks }
        set { mealRaw = newValue.rawValue }
    }
}

extension WeightEntry {
    var day: DayKey { DayKey(rawValue: dayKey) }
}

extension GoalRecord {
    var goals: DailyGoals {
        get { DailyGoals(calories: calories, protein: protein, carbs: carbs, fat: fat) }
        set {
            calories = newValue.calories
            protein = newValue.protein
            carbs = newValue.carbs
            fat = newValue.fat
        }
    }
}

extension Sequence where Element == GoalRecord {
    /// Targets in force on `day`; the defaults applied until the first change.
    func goals(on day: DayKey) -> DailyGoals {
        filter { $0.dayKey <= day.rawValue }.max { $0.dayKey < $1.dayKey }?.goals ?? .reference
    }
}

extension PortionUnit {
    static func encode(_ units: [PortionUnit]) -> Data {
        (try? JSONEncoder().encode(units)) ?? Data("[]".utf8)
    }

    static func decode(_ data: Data) -> [PortionUnit] {
        (try? JSONDecoder().decode([PortionUnit].self, from: data)) ?? []
    }
}
