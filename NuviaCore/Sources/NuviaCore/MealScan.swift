import Foundation

/// A food that a recognizer named. Only a name: what it contains comes from Nuvia's own records.
public struct ScannedFood: Hashable, Sendable {
    public var name: String
    public var isCertain: Bool

    public init(_ name: String, isCertain: Bool = true) {
        self.name = name
        self.isCertain = isCertain
    }
}

/// One of the foods SigLIP 2 finds closest to a photo.
public struct DishSuggestion: Hashable, Sendable {
    /// `FoodItem.id` of the built-in food.
    public let foodID: String
    public let name: String
    /// Similarity between photo and name. It only orders the suggestions and is not a confidence.
    public let score: Float

    public init(foodID: String, name: String, score: Float) {
        self.foodID = foodID
        self.name = name
        self.score = score
    }
}

/// What Apple's model read in a photo.
public struct ScanReading: Hashable, Sendable {
    public enum Content: String, Sendable { case noFood, oneDish, separateFoods }

    public var content: Content
    /// Position of the fitting suggestion, counted from 1. Zero when none fits.
    public var suggestion: Int
    /// The model's own name for the dish when no suggestion fits.
    public var otherDish: String?
    public var ingredients: [ScannedFood]
    public var separateFoods: [ScannedFood]

    public init(
        content: Content, suggestion: Int = 0, otherDish: String? = nil, ingredients: [ScannedFood] = [],
        separateFoods: [ScannedFood] = []
    ) {
        self.content = content
        self.suggestion = suggestion
        self.otherDish = otherDish
        self.ingredients = ingredients
        self.separateFoods = separateFoods
    }
}

/// The combined answer of the recognizers, before it is matched with foods.
public struct MealScan: Hashable, Sendable {
    /// Why the name of the dish has to be checked.
    public enum Doubt: Hashable, Sendable {
        /// SigLIP 2 found another name just as close; Apple's model chose this one.
        case nearTie(String)
        /// SigLIP 2 ranks this first, Apple's model finds another suggestion more fitting.
        case otherSuggestion(String)
        /// SigLIP 2 ranks this first, Apple's model sees something else.
        case otherDish(String)
        case noneFits
        /// Only one of the two recognizers took part.
        case oneOpinion
    }

    public struct Dish: Hashable, Sendable {
        /// Empty when no recognizer could name it.
        public var name: String
        public var foodID: String?
        public var doubt: Doubt?
        public var ingredients: [ScannedFood]
    }

    public var dish: Dish?
    public var foods: [ScannedFood]
    public var suggestions: [DishSuggestion]

    public var isEmpty: Bool { dish == nil && foods.isEmpty }

    /// Names this close to the best score are a near tie. On Nuvia's 390 photos of known foods,
    /// SigLIP 2's first name was right in 98% of the cases with a larger lead, and in 57% without.
    static let nearTie: Float = 0.01

    /// SigLIP 2 alone. It always finds five names, also in a photo without food, so the first one
    /// is never more than a proposal.
    public init(suggestions: [DishSuggestion]) {
        dish = suggestions.first.map { Dish(name: $0.name, foodID: $0.foodID, doubt: .oneOpinion, ingredients: []) }
        foods = []
        self.suggestions = suggestions
    }

    /// Apple's model decides what kind of photo this is. SigLIP 2 names the dish, because it knows
    /// Nuvia's dishes. In a near tie, Apple's choice among the tied names counts. Without
    /// suggestions, Apple's own name is used.
    public init(suggestions: [DishSuggestion], reading: ScanReading) {
        self.suggestions = suggestions
        switch reading.content {
        case .noFood:
            dish = nil
            foods = []
        case .separateFoods:
            dish = nil
            foods = Self.distinct(reading.ingredients + reading.separateFoods, except: [])
        case .oneDish:
            var dish = Self.dish(suggestions: suggestions, reading: reading)
            dish.ingredients = Self.distinct(reading.ingredients, except: [dish.name])
            self.dish = dish
            foods = Self.distinct(reading.separateFoods, except: [dish.name] + dish.ingredients.map(\.name))
        }
    }

    private static func dish(suggestions: [DishSuggestion], reading: ScanReading) -> Dish {
        func dish(_ suggestion: DishSuggestion, _ doubt: Doubt?) -> Dish {
            Dish(name: suggestion.name, foodID: suggestion.foodID, doubt: doubt, ingredients: [])
        }
        let other = reading.otherDish?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let first = suggestions.first else {
            return Dish(name: other, foodID: nil, doubt: .oneOpinion, ingredients: [])
        }
        let chosen = suggestions.indices.contains(reading.suggestion - 1) ? suggestions[reading.suggestion - 1] : nil
        guard let pick = chosen ?? suggestions.first(where: { key($0.name) == key(other) }) else {
            return dish(first, other.isEmpty ? .noneFits : .otherDish(other))
        }
        if pick.foodID == first.foodID { return dish(first, nil) }
        if first.score - pick.score <= nearTie { return dish(pick, .nearTie(first.name)) }
        return dish(first, .otherSuggestion(pick.name))
    }

    /// Without empty names, repetitions and the names that are already in the meal.
    private static func distinct(_ foods: [ScannedFood], except names: [String]) -> [ScannedFood] {
        var known = Set(names.map(key))
        return foods.compactMap { food in
            let name = food.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, known.insert(key(name)).inserted else { return nil }
            return ScannedFood(name, isCertain: food.isCertain)
        }
    }

    private static func key(_ name: String) -> String { SearchText.tokens(name).map(\.plain).joined(separator: " ") }
}
