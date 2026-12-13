import Foundation
import NuviaCore
import SwiftData

/// The schema of Nuvia 1.1. Once an IPA containing it is in daily use, do not edit these models:
/// add `SchemaV3` and a stage to `NuviaMigrationPlan` instead.
enum SchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            Food.self, DiaryEntry.self, Recipe.self, RecipeIngredient.self,
            WeightEntry.self, GoalRecord.self, FoodUsage.self, Profile.self, FoodPhoto.self, WaterDay.self,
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
        /// Front picture at Open Food Facts.
        var imageURL: String?

        var basisRaw: String
        var calories: Double
        var protein: Double
        var carbs: Double
        var fat: Double
        /// Nil when unknown.
        var fiber: Double?
        /// JSON-encoded `[PortionUnit]`.
        var servingsData: Data

        var createdAt: Date

        init(
            id: UUID = UUID(), name: String, brand: String = "", barcode: String? = nil,
            isFromOpenFoodFacts: Bool = false, imageURL: String? = nil, basis: NutritionBasis, facts: NutritionFacts,
            servings: [PortionUnit] = [], createdAt: Date = .now
        ) {
            self.id = id
            self.name = name
            self.brand = brand
            self.barcode = barcode
            self.isFromOpenFoodFacts = isFromOpenFoodFacts
            self.imageURL = imageURL
            self.basisRaw = basis.rawValue
            self.calories = facts.calories
            self.protein = facts.protein
            self.carbs = facts.carbs
            self.fat = facts.fat
            self.fiber = facts.fiber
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
        var fiber: Double?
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
            self.fiber = facts.fiber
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
        var fiber: Double?
        /// True when worked out from the profile, false or nil when typed in.
        var isRecommended: Bool?

        init(day: DayKey, goals: DailyGoals, isRecommended: Bool = false) {
            self.dayKey = day.rawValue
            self.calories = goals.calories
            self.protein = goals.protein
            self.carbs = goals.carbs
            self.fat = goals.fat
            self.fiber = goals.fiber
            self.isRecommended = isRecommended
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

    /// What the user told Nuvia about themselves. There is one row at most.
    @Model
    final class Profile {
        @Attribute(.unique) var id: Int
        var birthDayKey: Int
        var sexRaw: String
        var heightCm: Double
        var activityRaw: String
        var objectiveRaw: String
        var weeklyRate: Double
        var targetKilograms: Double?
        var startKilograms: Double?
        var startDayKey: Int?
        var maintenanceOffset: Double

        init(_ body: BodyProfile) {
            id = 0
            birthDayKey = body.birthDay.rawValue
            sexRaw = body.sex.rawValue
            heightCm = body.heightCm
            activityRaw = body.activity.rawValue
            objectiveRaw = body.objective.rawValue
            weeklyRate = body.weeklyRate
            targetKilograms = body.targetKilograms
            startKilograms = body.startKilograms
            startDayKey = body.startDay?.rawValue
            maintenanceOffset = body.maintenanceOffset
        }
    }

    /// The user's own picture of a food or recipe, kept apart so lists never load it.
    @Model
    final class FoodPhoto {
        /// `FoodItem.id`.
        @Attribute(.unique) var foodKey: String
        @Attribute(.externalStorage) var data: Data
        var changedAt: Date

        init(foodKey: String, data: Data, changedAt: Date = .now) {
            self.foodKey = foodKey
            self.data = data
            self.changedAt = changedAt
        }
    }

    @Model
    final class WaterDay {
        @Attribute(.unique) var dayKey: Int
        var milliliters: Double

        init(day: DayKey, milliliters: Double) {
            self.dayKey = day.rawValue
            self.milliliters = milliliters
        }
    }
}

enum NuviaMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self] }

    /// Version 2 only adds optional columns and new tables.
    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self)]
    }
}

typealias Food = SchemaV2.Food
typealias DiaryEntry = SchemaV2.DiaryEntry
typealias Recipe = SchemaV2.Recipe
typealias RecipeIngredient = SchemaV2.RecipeIngredient
typealias WeightEntry = SchemaV2.WeightEntry
typealias GoalRecord = SchemaV2.GoalRecord
typealias FoodUsage = SchemaV2.FoodUsage
typealias Profile = SchemaV2.Profile
typealias FoodPhoto = SchemaV2.FoodPhoto
typealias WaterDay = SchemaV2.WaterDay
