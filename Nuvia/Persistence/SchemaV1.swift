import Foundation
import NuviaCore
import SwiftData

/// First released schema. Once an IPA containing it is in daily use, do not edit these
/// models: add `SchemaV2` and a stage to `NuviaMigrationPlan` instead.
enum SchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            Food.self, DiaryEntry.self, Recipe.self, RecipeIngredient.self,
            WeightEntry.self, GoalRecord.self, FoodUsage.self,
        ]
    }

    /// A food the user owns: typed in, copied from a built-in food, or kept from a product lookup.
    @Model
    final class Food {
        @Attribute(.unique) var id: UUID
        var name: String
        var brand: String
        var barcode: String?
        /// True when the values came from Open Food Facts, which requires attribution.
        var isFromOpenFoodFacts: Bool

        var basisRaw: String
        var calories: Double
        var protein: Double
        var carbs: Double
        var fat: Double
        /// JSON-encoded `[PortionUnit]`.
        var servingsData: Data

        var createdAt: Date

        init(
            id: UUID = UUID(), name: String, brand: String = "", barcode: String? = nil,
            isFromOpenFoodFacts: Bool = false, basis: NutritionBasis, facts: NutritionFacts,
            servings: [PortionUnit] = [], createdAt: Date = .now
        ) {
            self.id = id
            self.name = name
            self.brand = brand
            self.barcode = barcode
            self.isFromOpenFoodFacts = isFromOpenFoodFacts
            self.basisRaw = basis.rawValue
            self.calories = facts.calories
            self.protein = facts.protein
            self.carbs = facts.carbs
            self.fat = facts.fat
            self.servingsData = PortionUnit.encode(servings)
            self.createdAt = createdAt
        }
    }

    /// Something eaten. Nutrition is a snapshot, so later edits to a food never change history.
    @Model
    final class DiaryEntry {
        @Attribute(.unique) var id: UUID
        /// `DayKey.rawValue` of the local day it was logged for.
        var dayKey: Int
        var date: Date
        var mealRaw: String

        var name: String
        /// `FoodItem.id` it was logged from; nil for one-off entries.
        var foodKey: String?

        var basisRaw: String
        var calories: Double
        var protein: Double
        var carbs: Double
        var fat: Double
        /// JSON-encoded `[PortionUnit]`, so the unit can still be changed later.
        var servingsData: Data

        var quantity: Double
        var unitLabel: String
        var unitAmount: Double

        init(
            id: UUID = UUID(), day: DayKey, date: Date, meal: Meal, name: String, foodKey: String?,
            basis: NutritionBasis, facts: NutritionFacts, servings: [PortionUnit], portion: Portion
        ) {
            self.id = id
            self.dayKey = day.rawValue
            self.date = date
            self.mealRaw = meal.rawValue
            self.name = name
            self.foodKey = foodKey
            self.basisRaw = basis.rawValue
            self.calories = facts.calories
            self.protein = facts.protein
            self.carbs = facts.carbs
            self.fat = facts.fat
            self.servingsData = PortionUnit.encode(servings)
            self.quantity = portion.quantity
            self.unitLabel = portion.unit.label
            self.unitAmount = portion.unit.amount
        }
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
            self.servingsData = PortionUnit.encode(servings)
            self.quantity = portion.quantity
            self.unitLabel = portion.unit.label
            self.unitAmount = portion.unit.amount
        }
    }

    @Model
    final class WeightEntry {
        @Attribute(.unique) var id: UUID
        var dayKey: Int
        var date: Date
        var kilograms: Double

        init(id: UUID = UUID(), day: DayKey, date: Date, kilograms: Double) {
            self.id = id
            self.dayKey = day.rawValue
            self.date = date
            self.kilograms = kilograms
        }
    }

    /// Daily targets valid from a day onwards, so past days keep the target they had.
    @Model
    final class GoalRecord {
        @Attribute(.unique) var dayKey: Int
        var calories: Double
        var protein: Double
        var carbs: Double
        var fat: Double

        init(day: DayKey, goals: DailyGoals) {
            self.dayKey = day.rawValue
            self.calories = goals.calories
            self.protein = goals.protein
            self.carbs = goals.carbs
            self.fat = goals.fat
        }
    }

    /// Favourite flag and recent-use data for any food, including read-only built-in ones.
    @Model
    final class FoodUsage {
        /// `FoodItem.id`.
        @Attribute(.unique) var foodKey: String
        var isFavorite: Bool
        var useCount: Int
        var lastUsedAt: Date?
        var lastQuantity: Double?
        var lastUnitLabel: String?

        init(foodKey: String) {
            self.foodKey = foodKey
            self.isFavorite = false
            self.useCount = 0
        }
    }
}

enum NuviaMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

typealias Food = SchemaV1.Food
typealias DiaryEntry = SchemaV1.DiaryEntry
typealias Recipe = SchemaV1.Recipe
typealias RecipeIngredient = SchemaV1.RecipeIngredient
typealias WeightEntry = SchemaV1.WeightEntry
typealias GoalRecord = SchemaV1.GoalRecord
typealias FoodUsage = SchemaV1.FoodUsage
