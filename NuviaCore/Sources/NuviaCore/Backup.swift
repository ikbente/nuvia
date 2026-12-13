import Foundation

/// Everything the user owns, in a documented format independent of the database.
/// Built-in foods are not included: they ship with the app.
public struct Backup: Codable, Equatable, Sendable {
    /// Version 2 added fibre, product images, photos, the profile and water. Version 3 added habits,
    /// saved meals and meal prep. Older versions still restore.
    public static let currentVersion = 3
    static let formatName = "nuvia-backup"

    public struct Food: Codable, Equatable, Sendable {
        public var id: UUID
        public var name: String
        public var brand: String
        public var barcode: String?
        public var isFromOpenFoodFacts: Bool
        public var imageURL: String?
        public var basis: NutritionBasis
        public var facts: NutritionFacts
        public var servings: [PortionUnit]
        public var createdAt: Date

        public init(
            id: UUID, name: String, brand: String, barcode: String?, isFromOpenFoodFacts: Bool,
            imageURL: String? = nil, basis: NutritionBasis, facts: NutritionFacts, servings: [PortionUnit],
            createdAt: Date
        ) {
            self.id = id
            self.name = name
            self.brand = brand
            self.barcode = barcode
            self.isFromOpenFoodFacts = isFromOpenFoodFacts
            self.imageURL = imageURL
            self.basis = basis
            self.facts = facts
            self.servings = servings
            self.createdAt = createdAt
        }
    }

    /// A food with an amount: the shared part of diary entries and recipe ingredients.
    public struct Portioned: Codable, Equatable, Sendable {
        public var name: String
        public var foodKey: String?
        public var basis: NutritionBasis
        public var facts: NutritionFacts
        public var servings: [PortionUnit]
        public var portion: Portion

        public init(
            name: String, foodKey: String?, basis: NutritionBasis, facts: NutritionFacts,
            servings: [PortionUnit], portion: Portion
        ) {
            self.name = name
            self.foodKey = foodKey
            self.basis = basis
            self.facts = facts
            self.servings = servings
            self.portion = portion
        }

        public var total: NutritionFacts { portion.facts(for: facts, basis: basis) }
    }

    public struct Entry: Codable, Equatable, Sendable {
        public var id: UUID
        public var day: DayKey
        public var date: Date
        public var meal: Meal
        public var food: Portioned

        public init(id: UUID, day: DayKey, date: Date, meal: Meal, food: Portioned) {
            self.id = id
            self.day = day
            self.date = date
            self.meal = meal
            self.food = food
        }
    }

    public struct Recipe: Codable, Equatable, Sendable {
        public var id: UUID
        public var name: String
        public var notes: String
        public var servings: Double
        public var totalWeight: Double?
        public var createdAt: Date
        public var ingredients: [Portioned]
        public var isMealPrep: Bool?
        public var preparedDay: DayKey?
        public var portionsLeft: Double?

        public init(
            id: UUID, name: String, notes: String, servings: Double, totalWeight: Double?, createdAt: Date,
            ingredients: [Portioned], isMealPrep: Bool? = nil, preparedDay: DayKey? = nil, portionsLeft: Double? = nil
        ) {
            self.id = id
            self.name = name
            self.notes = notes
            self.servings = servings
            self.totalWeight = totalWeight
            self.createdAt = createdAt
            self.ingredients = ingredients
            self.isMealPrep = isMealPrep
            self.preparedDay = preparedDay
            self.portionsLeft = portionsLeft
        }
    }

    /// Foods that are logged together.
    public struct SavedMeal: Codable, Equatable, Sendable {
        public var id: UUID
        public var name: String
        /// Nil when it fits any meal.
        public var meal: Meal?
        public var createdAt: Date
        public var items: [Portioned]

        public init(id: UUID, name: String, meal: Meal?, createdAt: Date, items: [Portioned]) {
            self.id = id
            self.name = name
            self.meal = meal
            self.createdAt = createdAt
            self.items = items
        }
    }

    public struct Habit: Codable, Equatable, Sendable {
        public var id: UUID
        public var name: String
        public var symbol: String
        public var target: Double
        public var unit: String
        public var step: Double
        public var source: HabitSource
        /// Minutes after midnight; nil without a reminder.
        public var reminder: Int?
        public var createdAt: Date

        public init(
            id: UUID, name: String, symbol: String, target: Double, unit: String, step: Double, source: HabitSource,
            reminder: Int?, createdAt: Date
        ) {
            self.id = id
            self.name = name
            self.symbol = symbol
            self.target = target
            self.unit = unit
            self.step = step
            self.source = source
            self.reminder = reminder
            self.createdAt = createdAt
        }
    }

    public struct HabitDay: Codable, Equatable, Sendable {
        public var habit: UUID
        public var day: DayKey
        public var value: Double
        /// The target on that day.
        public var target: Double

        public init(habit: UUID, day: DayKey, value: Double, target: Double) {
            self.habit = habit
            self.day = day
            self.value = value
            self.target = target
        }
    }

    public struct Weight: Codable, Equatable, Sendable {
        public var id: UUID
        public var day: DayKey
        public var date: Date
        public var kilograms: Double

        public init(id: UUID, day: DayKey, date: Date, kilograms: Double) {
            self.id = id
            self.day = day
            self.date = date
            self.kilograms = kilograms
        }
    }

    public struct Goal: Codable, Equatable, Sendable {
        public var from: DayKey
        public var goals: DailyGoals
        /// True when the target was worked out from the profile instead of typed in.
        public var isRecommended: Bool?

        public init(from: DayKey, goals: DailyGoals, isRecommended: Bool? = nil) {
            self.from = from
            self.goals = goals
            self.isRecommended = isRecommended
        }
    }

    /// A picture the user took, as JPEG.
    public struct Photo: Codable, Equatable, Sendable {
        public var foodKey: String
        public var data: Data

        public init(foodKey: String, data: Data) {
            self.foodKey = foodKey
            self.data = data
        }
    }

    public struct Water: Codable, Equatable, Sendable {
        public var day: DayKey
        public var milliliters: Double

        public init(day: DayKey, milliliters: Double) {
            self.day = day
            self.milliliters = milliliters
        }
    }

    public struct Usage: Codable, Equatable, Sendable {
        public var foodKey: String
        public var isFavorite: Bool
        public var useCount: Int
        public var lastUsedAt: Date?
        public var lastQuantity: Double?
        public var lastUnitLabel: String?

        public init(
            foodKey: String, isFavorite: Bool, useCount: Int, lastUsedAt: Date?, lastQuantity: Double?,
            lastUnitLabel: String?
        ) {
            self.foodKey = foodKey
            self.isFavorite = isFavorite
            self.useCount = useCount
            self.lastUsedAt = lastUsedAt
            self.lastQuantity = lastQuantity
            self.lastUnitLabel = lastUnitLabel
        }
    }

    public private(set) var format = Backup.formatName
    public private(set) var version = Backup.currentVersion
    public var exportedAt: Date
    public var foods: [Food] = []
    public var entries: [Entry] = []
    public var recipes: [Recipe] = []
    public var weights: [Weight] = []
    public var goals: [Goal] = []
    public var usages: [Usage] = []
    public var profile: BodyProfile?
    public var photos: [Photo] = []
    public var water: [Water] = []
    public var meals: [SavedMeal] = []
    /// In the order shown.
    public var habits: [Habit] = []
    public var habitDays: [HabitDay] = []

    public init(exportedAt: Date) { self.exportedAt = exportedAt }

    private enum CodingKeys: String, CodingKey {
        case format, version, exportedAt, foods, entries, recipes, weights, goals, usages
        case profile, photos, water
        case meals, habits, habitDays
    }

    /// Parts from version 1 are required; later ones are optional so older backups still load.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        exportedAt = try values.decode(Date.self, forKey: .exportedAt)
        foods = try values.decode([Food].self, forKey: .foods)
        entries = try values.decode([Entry].self, forKey: .entries)
        recipes = try values.decode([Recipe].self, forKey: .recipes)
        weights = try values.decode([Weight].self, forKey: .weights)
        goals = try values.decode([Goal].self, forKey: .goals)
        usages = try values.decode([Usage].self, forKey: .usages)
        profile = try values.decodeIfPresent(BodyProfile.self, forKey: .profile)
        photos = try values.decodeIfPresent([Photo].self, forKey: .photos) ?? []
        water = try values.decodeIfPresent([Water].self, forKey: .water) ?? []
        meals = try values.decodeIfPresent([SavedMeal].self, forKey: .meals) ?? []
        habits = try values.decodeIfPresent([Habit].self, forKey: .habits) ?? []
        habitDays = try values.decodeIfPresent([HabitDay].self, forKey: .habitDays) ?? []
    }

    /// The app supplies the wording.
    public enum ReadError: Error, Equatable {
        case notABackup
        case newerVersion
        case damaged
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    /// Reads and fully checks a backup, so a bad file is refused before any data is touched.
    public static func decode(_ data: Data) throws -> Backup {
        struct Header: Decodable {
            let format: String
            let version: Int
        }
        guard let header = try? JSONDecoder().decode(Header.self, from: data), header.format == formatName else {
            throw ReadError.notABackup
        }
        guard header.version <= currentVersion else { throw ReadError.newerVersion }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let backup = try? decoder.decode(Backup.self, from: data), backup.isConsistent else {
            throw ReadError.damaged
        }
        return backup
    }

    /// True when there is nothing worth keeping.
    public var isEmpty: Bool {
        foods.isEmpty && entries.isEmpty && recipes.isEmpty && weights.isEmpty && goals.isEmpty && usages.isEmpty
            && profile == nil && photos.isEmpty && water.isEmpty && meals.isEmpty && habits.isEmpty
    }

    private var isConsistent: Bool {
        func unique(_ ids: [some Hashable]) -> Bool { Set(ids).count == ids.count }
        func valid(_ food: Portioned) -> Bool {
            food.facts.isValid && food.portion.quantity > 0 && food.portion.unit.amount > 0
        }
        return unique(foods.map(\.id)) && unique(entries.map(\.id)) && unique(recipes.map(\.id))
            && unique(weights.map(\.id)) && unique(goals.map(\.from)) && unique(usages.map(\.foodKey))
            && foods.allSatisfy(\.facts.isValid) && entries.allSatisfy { valid($0.food) }
            && recipes.allSatisfy { $0.servings > 0 && $0.ingredients.allSatisfy(valid) }
            && weights.allSatisfy { $0.kilograms > 0 }
            && unique(photos.map(\.foodKey)) && unique(water.map(\.day))
            && water.allSatisfy { $0.milliliters.isFinite && $0.milliliters >= 0 }
            && profile?.heightCm != 0
            && recipes.allSatisfy { ($0.portionsLeft ?? 0) >= 0 }
            && unique(meals.map(\.id)) && meals.allSatisfy { $0.items.allSatisfy(valid) }
            && hasConsistentHabits
    }
}

extension Backup {
    private var hasConsistentHabits: Bool {
        let known = Set(habits.map(\.id))
        let days = Set(habitDays.map { "\($0.habit)-\($0.day.rawValue)" })
        return known.count == habits.count && days.count == habitDays.count
            && habits.allSatisfy { $0.target > 0 && $0.target.isFinite && $0.step > 0 && $0.step.isFinite }
            && habitDays.allSatisfy { known.contains($0.habit) && $0.value.isFinite && $0.value >= 0 && $0.target > 0 }
    }
}

/// Spreadsheet-friendly exports.
public enum CSV {
    public static func diary(_ entries: [Backup.Entry]) -> String {
        let rows = entries.sorted { ($0.day, $0.date) < ($1.day, $1.date) }.map { entry in
            let total = entry.food.total
            return [
                entry.day.isoText, entry.meal.rawValue, entry.food.name,
                number(entry.food.portion.quantity), entry.food.portion.unit.label,
                number(total.calories), number(total.protein), number(total.carbs), number(total.fat),
                total.fiber.map(number) ?? "",
            ]
        }
        return table(["date", "meal", "food", "quantity", "unit", "kcal", "protein_g", "carbs_g", "fat_g", "fiber_g"], rows)
    }

    public static func weight(_ weights: [Backup.Weight]) -> String {
        table(["date", "weight_kg"], weights.sorted { $0.day < $1.day }.map { [$0.day.isoText, number($0.kilograms)] })
    }

    private static func table(_ header: [String], _ rows: [[String]]) -> String {
        ([header] + rows).map { $0.map(escape).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    private static func escape(_ field: String) -> String {
        guard field.contains(where: { ",\"\n\r".contains($0) || $0 == "\r\n" }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// Always a point as decimal separator, at most two decimals.
    private static func number(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        return rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded)
    }
}

extension DayKey {
    /// "2026-12-13"
    public var isoText: String {
        func pad(_ value: Int) -> String { value < 10 ? "0\(value)" : "\(value)" }
        return "\(rawValue / 10_000)-\(pad(rawValue / 100 % 100))-\(pad(rawValue % 100))"
    }
}
