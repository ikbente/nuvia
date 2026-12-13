import Foundation
import NuviaCore
import SwiftData

/// The schema of Nuvia 1.2. Once an IPA containing it is in daily use, do not edit these models:
/// add `SchemaV4` and a stage to `NuviaMigrationPlan` instead.
///
/// Models that did not change are those of version 2.
enum SchemaV3: VersionedSchema {
    static let versionIdentifier = Schema.Version(3, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            SchemaV2.Food.self, SchemaV2.DiaryEntry.self, Recipe.self, RecipeIngredient.self,
            SchemaV2.WeightEntry.self, SchemaV2.GoalRecord.self, SchemaV2.FoodUsage.self, SchemaV2.Profile.self,
            SchemaV2.FoodPhoto.self, SchemaV2.WaterDay.self, SavedMeal.self, SavedMealItem.self, Habit.self,
            HabitDay.self,
        ]
    }

    @Model
    final class Recipe {
        @Attribute(.unique) var id: UUID
        var name: String
        var notes: String
        var servings: Double
        /// Weight of the finished dish in grams, when known.
        var totalWeight: Double?
        var createdAt: Date

        /// Cooked ahead and eaten over several days. Nil counts as false.
        var isMealPrep: Bool?
        /// Day it was last cooked.
        var preparedDayKey: Int?
        /// Servings of that batch not eaten yet.
        var portionsLeft: Double?

        @Relationship(deleteRule: .cascade, inverse: \RecipeIngredient.recipe)
        var ingredients: [RecipeIngredient] = []

        init(
            id: UUID = UUID(), name: String, notes: String = "", servings: Double,
            totalWeight: Double? = nil, createdAt: Date = .now
        ) {
            self.id = id
            self.name = name
            self.notes = notes
            self.servings = servings
            self.totalWeight = totalWeight
            self.createdAt = createdAt
        }
    }

    /// An ingredient with its own nutrition snapshot, for the same reason as `DiaryEntry`.
    @Model
    final class RecipeIngredient {
        @Attribute(.unique) var id: UUID
        var recipe: Recipe?
        var sortIndex: Int

        var name: String
        var foodKey: String?

        var basisRaw: String
        var calories: Double
        var protein: Double
        var carbs: Double
        var fat: Double
        var fiber: Double?
        var servingsData: Data

        var quantity: Double
        var unitLabel: String
        var unitAmount: Double

        init(
            id: UUID = UUID(), sortIndex: Int, name: String, foodKey: String?,
            basis: NutritionBasis, facts: NutritionFacts, servings: [PortionUnit], portion: Portion
        ) {
            self.id = id
            self.sortIndex = sortIndex
            self.name = name
            self.foodKey = foodKey
            self.basisRaw = basis.rawValue
            self.calories = facts.calories
            self.protein = facts.protein
            self.carbs = facts.carbs
            self.fat = facts.fat
            self.fiber = facts.fiber
            self.servingsData = PortionUnit.encode(servings)
            self.quantity = portion.quantity
            self.unitLabel = portion.unit.label
            self.unitAmount = portion.unit.amount
        }
    }

    /// Foods that are eaten together and logged in one go.
    @Model
    final class SavedMeal {
        @Attribute(.unique) var id: UUID
        var name: String
        /// `Meal.rawValue`; nil when it fits any meal.
        var mealRaw: String?
        var createdAt: Date

        @Relationship(deleteRule: .cascade, inverse: \SavedMealItem.savedMeal)
        var items: [SavedMealItem] = []

        init(id: UUID = UUID(), name: String, meal: Meal?, createdAt: Date = .now) {
            self.id = id
            self.name = name
            self.mealRaw = meal?.rawValue
            self.createdAt = createdAt
        }
    }

    /// A food of a saved meal, with its own nutrition snapshot.
    @Model
    final class SavedMealItem {
        @Attribute(.unique) var id: UUID
        var savedMeal: SavedMeal?
        var sortIndex: Int

        var name: String
        var foodKey: String?

        var basisRaw: String
        var calories: Double
        var protein: Double
        var carbs: Double
        var fat: Double
        var fiber: Double?
        var servingsData: Data

        var quantity: Double
        var unitLabel: String
        var unitAmount: Double

        init(
            id: UUID = UUID(), sortIndex: Int, name: String, foodKey: String?,
            basis: NutritionBasis, facts: NutritionFacts, servings: [PortionUnit], portion: Portion
        ) {
            self.id = id
            self.sortIndex = sortIndex
            self.name = name
            self.foodKey = foodKey
            self.basisRaw = basis.rawValue
            self.calories = facts.calories
            self.protein = facts.protein
            self.carbs = facts.carbs
            self.fat = facts.fat
            self.fiber = facts.fiber
            self.servingsData = PortionUnit.encode(servings)
            self.quantity = portion.quantity
            self.unitLabel = portion.unit.label
            self.unitAmount = portion.unit.amount
        }
    }

    @Model
    final class Habit {
        @Attribute(.unique) var id: UUID
        var name: String
        /// SF Symbol.
        var symbol: String
        /// Amount to reach each day; 1 without a unit is a simple check.
        var target: Double
        var unit: String
        /// Added by one tap.
        var step: Double
        /// `HabitSource.rawValue`.
        var sourceRaw: String
        /// Minutes after midnight; nil without a reminder.
        var reminder: Int?
        var sortIndex: Int
        var createdAt: Date

        init(
            id: UUID = UUID(), name: String, symbol: String, target: Double = 1, unit: String = "", step: Double = 1,
            source: HabitSource = .manual, reminder: Int? = nil, sortIndex: Int, createdAt: Date = .now
        ) {
            self.id = id
            self.name = name
            self.symbol = symbol
            self.target = target
            self.unit = unit
            self.step = step
            self.sourceRaw = source.rawValue
            self.reminder = reminder
            self.sortIndex = sortIndex
            self.createdAt = createdAt
        }
    }

    /// What was done for a habit on one day. Only for habits counted by hand.
    @Model
    final class HabitDay {
        /// Habit and day, so there is one row at most.
        @Attribute(.unique) var key: String
        var habitID: UUID
        var dayKey: Int
        var value: Double
        /// The target on that day, so a new target does not change the past.
        var target: Double

        init(habitID: UUID, day: DayKey, value: Double, target: Double) {
            self.key = "\(habitID.uuidString)-\(day.rawValue)"
            self.habitID = habitID
            self.dayKey = day.rawValue
            self.value = value
            self.target = target
        }
    }
}

enum NuviaMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self, SchemaV3.self] }

    /// Every version so far only adds optional columns and new tables.
    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self),
            .lightweight(fromVersion: SchemaV2.self, toVersion: SchemaV3.self),
        ]
    }
}

typealias Food = SchemaV2.Food
typealias DiaryEntry = SchemaV2.DiaryEntry
typealias WeightEntry = SchemaV2.WeightEntry
typealias GoalRecord = SchemaV2.GoalRecord
typealias FoodUsage = SchemaV2.FoodUsage
typealias Profile = SchemaV2.Profile
typealias FoodPhoto = SchemaV2.FoodPhoto
typealias WaterDay = SchemaV2.WaterDay
typealias Recipe = SchemaV3.Recipe
typealias RecipeIngredient = SchemaV3.RecipeIngredient
typealias SavedMeal = SchemaV3.SavedMeal
typealias SavedMealItem = SchemaV3.SavedMealItem
typealias Habit = SchemaV3.Habit
typealias HabitDay = SchemaV3.HabitDay
