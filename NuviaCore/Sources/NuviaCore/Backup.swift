import Foundation

/// Everything the user owns, in a documented format independent of the database.
/// Built-in foods are not included: they ship with the app.
public struct Backup: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    static let formatName = "nuvia-backup"

    public struct Food: Codable, Equatable, Sendable {
        public var id: UUID
        public var name: String
        public var brand: String
        public var barcode: String?
        public var isFromOpenFoodFacts: Bool
        public var basis: NutritionBasis
        public var facts: NutritionFacts
        public var servings: [PortionUnit]
        public var createdAt: Date

        public init(
            id: UUID, name: String, brand: String, barcode: String?, isFromOpenFoodFacts: Bool,
            basis: NutritionBasis, facts: NutritionFacts, servings: [PortionUnit], createdAt: Date
        ) {
            self.id = id
            self.name = name
            self.brand = brand
            self.barcode = barcode
            self.isFromOpenFoodFacts = isFromOpenFoodFacts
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

        public init(
            id: UUID, name: String, notes: String, servings: Double, totalWeight: Double?, createdAt: Date,
            ingredients: [Portioned]
        ) {
            self.id = id
            self.name = name
            self.notes = notes
            self.servings = servings
            self.totalWeight = totalWeight
            self.createdAt = createdAt
            self.ingredients = ingredients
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

        public init(from: DayKey, goals: DailyGoals) {
            self.from = from
            self.goals = goals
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

    public init(exportedAt: Date) { self.exportedAt = exportedAt }

    public enum ReadError: LocalizedError, Equatable {
        case notABackup
        case newerVersion
        case damaged

        public var errorDescription: String? {
            switch self {
            case .notABackup: "This file is not a Nuvia backup."
            case .newerVersion: "This backup was made by a newer version of Nuvia. Update the app first."
            case .damaged: "This backup is damaged and cannot be restored. Nothing was changed."
            }
        }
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
            ]
        }
        return table(["date", "meal", "food", "quantity", "unit", "kcal", "protein_g", "carbs_g", "fat_g"], rows)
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
