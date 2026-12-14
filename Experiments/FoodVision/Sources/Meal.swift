import Foundation

/// The combined answer of Hybrid, as the user edits it. A dish owns its ingredients, so they can
/// never count a second time next to it. Names only: a photo says nothing exact about amounts.
struct Meal {
    struct Item: Identifiable {
        var id = UUID()
        var name: String
        var isCertain = true
    }

    struct Dish {
        /// Empty when no model could name it.
        var name: String
        /// Why the name may be wrong, or nil when both models agree or the user decided.
        var doubt: String?
        var ingredients: [Item] = []
    }

    var dish: Dish?
    /// Foods eaten beside the dish, or all foods when there is no dish.
    var foods: [Item] = []

    var isEmpty: Bool { dish == nil && foods.isEmpty }

    enum Part { case ingredients, foods }

    subscript(part: Part) -> [Item] {
        get { part == .foods ? foods : dish?.ingredients ?? [] }
        set {
            switch part {
            case .ingredients: dish?.ingredients = newValue
            case .foods: foods = newValue
            }
        }
    }

    /// Does nothing when the item was removed in the meantime.
    mutating func edit(_ id: Item.ID, in part: Part, _ change: (inout Item) -> Void) {
        guard let index = self[part].firstIndex(where: { $0.id == id }) else { return }
        change(&self[part][index])
    }

    /// The user chose or typed the name, so the doubt is settled.
    mutating func name(dish name: String) {
        dish?.name = name
        dish?.doubt = nil
    }

    /// Not a dish after all: what was grouped under it becomes separate foods.
    mutating func split() {
        guard let dish else { return }
        let parts = dish.ingredients.isEmpty && !dish.name.isEmpty ? [Item(name: dish.name)] : dish.ingredients
        foods = parts + foods
        self.dish = nil
    }

    /// One dish after all: the separate foods become its ingredients.
    mutating func group(as name: String) {
        guard dish == nil else { return }
        dish = Dish(name: name, ingredients: foods)
        foods = []
    }
}

extension Meal {
    /// Apple's model decides what kind of photo this is. SigLIP 2 names the dish, because it knows
    /// Nuvia's dishes. When the two disagree, the name stays but is marked as doubtful.
    init(suggestions: [String], reading: PhotoReading) {
        switch reading.content {
        case .noFood:
            self.init()
        case .separateFoods:
            self.init(foods: Self.items(reading.ingredients + reading.separateFoods, except: []))
        case .oneDish:
            let dish = Self.dish(suggestions: suggestions, reading: reading)
            let ingredients = Self.items(reading.ingredients, except: [dish.name])
            self.init(
                dish: Dish(name: dish.name, doubt: dish.doubt, ingredients: ingredients),
                foods: Self.items(reading.separateFoods, except: [dish.name] + ingredients.map(\.name)))
        }
    }

    private static func dish(suggestions: [String], reading: PhotoReading) -> (name: String, doubt: String?) {
        let other = reading.otherDish?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let first = suggestions.first else {
            return (other, "SigLIP 2 gave no suggestions, so check the name.")
        }
        if reading.suggestion == 1 || key(other) == key(first) { return (first, nil) }
        if let pick = reading.pick(from: suggestions) {
            return (first, "SigLIP 2 ranks this first, but Apple's model finds \"\(pick)\" more fitting.")
        }
        if !other.isEmpty {
            return (first, "SigLIP 2 ranks this first, but Apple's model sees \"\(other)\".")
        }
        return (first, "SigLIP 2 ranks this first, but Apple's model finds none of the five fitting.")
    }

    /// Without empty names, repetitions and the names that are already in the meal.
    private static func items(_ foods: [SeenFood], except names: [String]) -> [Item] {
        var known = Set(names.map(key))
        return foods.compactMap { food in
            let name = food.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, known.insert(key(name)).inserted else { return nil }
            return Item(name: name, isCertain: food.isCertain)
        }
    }

    private static func key(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
