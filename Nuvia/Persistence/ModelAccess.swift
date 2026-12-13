import Foundation
import NuviaCore

/// Stored nutrition columns shared by foods, diary entries, recipe ingredients and saved meals.
protocol NutritionStoring: AnyObject {
    var basisRaw: String { get set }
    var calories: Double { get set }
    var protein: Double { get set }
    var carbs: Double { get set }
    var fat: Double { get set }
    var fiber: Double? { get set }
    var servingsData: Data { get set }
}

extension NutritionStoring {
    var basis: NutritionBasis {
        get { NutritionBasis(rawValue: basisRaw) ?? .per100g }
        set { basisRaw = newValue.rawValue }
    }

    /// Nutrition for `basis`, not for the amount eaten.
    var basisFacts: NutritionFacts {
        get { NutritionFacts(calories: calories, protein: protein, carbs: carbs, fat: fat, fiber: fiber) }
        set {
            calories = newValue.calories
            protein = newValue.protein
            carbs = newValue.carbs
            fat = newValue.fat
            fiber = newValue.fiber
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
extension SavedMealItem: PortionStoring {}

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

extension SavedMeal {
    var meal: Meal? {
        get { mealRaw.flatMap(Meal.init(rawValue:)) }
        set { mealRaw = newValue?.rawValue }
    }

    var sortedItems: [SavedMealItem] { items.sorted { $0.sortIndex < $1.sortIndex } }
    var facts: NutritionFacts { items.map(\.facts).total() }
}

extension Recipe {
    var preparedDay: DayKey? {
        get { preparedDayKey.map(DayKey.init(rawValue:)) }
        set { preparedDayKey = newValue?.rawValue }
    }
}

extension Habit {
    var source: HabitSource {
        get { HabitSource(rawValue: sourceRaw) ?? .manual }
        set { sourceRaw = newValue.rawValue }
    }

    /// Done or not done, without an amount.
    var isCheck: Bool { source == .manual && target == 1 && unit.isEmpty }
}

extension HabitDay {
    var day: DayKey { DayKey(rawValue: dayKey) }
    var progress: HabitProgress { HabitProgress(value: value, target: target) }
}

extension WeightEntry {
    var day: DayKey { DayKey(rawValue: dayKey) }
    var point: WeightPoint { WeightPoint(day: day, kilograms: kilograms) }
}

extension Profile {
    var body: BodyProfile {
        get {
            BodyProfile(
                birthDay: DayKey(rawValue: birthDayKey), sex: Sex(rawValue: sexRaw) ?? .female, heightCm: heightCm,
                activity: ActivityLevel(rawValue: activityRaw) ?? .sedentary,
                objective: WeightObjective(rawValue: objectiveRaw) ?? .maintain, weeklyRate: weeklyRate,
                targetKilograms: targetKilograms, startKilograms: startKilograms,
                startDay: startDayKey.map(DayKey.init(rawValue:)), maintenanceOffset: maintenanceOffset)
        }
        set {
            birthDayKey = newValue.birthDay.rawValue
            sexRaw = newValue.sex.rawValue
            heightCm = newValue.heightCm
            activityRaw = newValue.activity.rawValue
            objectiveRaw = newValue.objective.rawValue
            weeklyRate = newValue.weeklyRate
            targetKilograms = newValue.targetKilograms
            startKilograms = newValue.startKilograms
            startDayKey = newValue.startDay?.rawValue
            maintenanceOffset = newValue.maintenanceOffset
        }
    }
}

extension GoalRecord {
    var goals: DailyGoals {
        get { DailyGoals(calories: calories, protein: protein, carbs: carbs, fat: fat, fiber: fiber) }
        set {
            calories = newValue.calories
            protein = newValue.protein
            carbs = newValue.carbs
            fat = newValue.fat
            fiber = newValue.fiber
        }
    }
}

extension Sequence where Element == GoalRecord {
    /// The record in force on `day`; nil before the first target was set.
    func record(on day: DayKey) -> GoalRecord? {
        filter { $0.dayKey <= day.rawValue }.max { $0.dayKey < $1.dayKey }
    }

    func goals(on day: DayKey) -> DailyGoals? { record(on: day)?.goals }
}

extension PortionUnit {
    static func encode(_ units: [PortionUnit]) -> Data {
        (try? JSONEncoder().encode(units)) ?? Data("[]".utf8)
    }

    static func decode(_ data: Data) -> [PortionUnit] {
        (try? JSONDecoder().decode([PortionUnit].self, from: data)) ?? []
    }
}
