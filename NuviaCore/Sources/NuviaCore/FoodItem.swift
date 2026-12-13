import Foundation

/// Any food that can be logged, whatever its origin: built-in, custom, recipe or product.
public struct FoodItem: Identifiable, Hashable, Sendable {
    public enum Source: String, Hashable, Sendable {
        case builtIn, custom, recipe, product
        /// A one-off diary entry offered again; it has no record of its own.
        case logged
    }

    /// Stable key such as `builtin:mercimek-corbasi` or `custom:<uuid>`.
    public let id: String
    public var source: Source
    public var name: String
    /// Description, brand, or recipe summary.
    public var detail: String
    public var aliases: [String]
    /// More text that can be searched but is not shown.
    public var keywords: String
    /// 0...1 among packaged products, to rank similar ones.
    public var popularity: Double
    public var basis: NutritionBasis
    public var facts: NutritionFacts
    public var servings: [PortionUnit]

    public init(
        id: String, source: Source, name: String, detail: String = "", aliases: [String] = [],
        keywords: String = "", popularity: Double = 0,
        basis: NutritionBasis, facts: NutritionFacts, servings: [PortionUnit] = []
    ) {
        self.id = id
        self.source = source
        self.name = name
        self.detail = detail
        self.aliases = aliases
        self.keywords = keywords
        self.popularity = popularity
        self.basis = basis
        self.facts = facts
        self.servings = servings
    }

    /// Household servings first, then plain measures.
    public var units: [PortionUnit] { PortionUnit.options(servings: servings, basis: basis) }

    /// One usual serving, or 100 g / 100 ml when none is known.
    public var defaultPortion: Portion {
        if let first = servings.first { return Portion(quantity: 1, unit: first) }
        return Portion(quantity: basis.referenceAmount, unit: basis.standardUnits[0])
    }
}

extension PortionUnit {
    static func options(servings: [PortionUnit], basis: NutritionBasis) -> [PortionUnit] {
        var seen = Set<String>()
        return (servings + basis.standardUnits).filter { seen.insert($0.label).inserted }
    }
}

/// An entry that has been filled in but not saved. Every way of adding food ends in one of
/// these, reviewed on the same screen, so nothing is saved without confirmation.
public struct EntryDraft: Hashable, Sendable {
    public var name: String
    public var foodKey: String?
    public var basis: NutritionBasis
    public var facts: NutritionFacts
    public var servings: [PortionUnit]
    public var portion: Portion
    public var meal: Meal
    public var day: DayKey
    public var time: Date

    public init(
        name: String = "", foodKey: String? = nil, basis: NutritionBasis = .perServing,
        facts: NutritionFacts = .zero, servings: [PortionUnit] = [],
        portion: Portion = Portion(quantity: 1, unit: .serving),
        meal: Meal, day: DayKey, time: Date = Date()
    ) {
        self.name = name
        self.foodKey = foodKey
        self.basis = basis
        self.facts = facts
        self.servings = servings
        self.portion = portion
        self.meal = meal
        self.day = day
        self.time = time
    }

    /// Starts from a library food, reusing the last amount logged when it is still valid.
    public init(
        item: FoodItem, lastQuantity: Double? = nil, lastUnit: String? = nil,
        meal: Meal, day: DayKey, time: Date = Date()
    ) {
        var portion = item.defaultPortion
        if let lastQuantity, lastQuantity > 0, let unit = item.units.first(where: { $0.label == lastUnit }) {
            portion = Portion(quantity: lastQuantity, unit: unit)
        }
        self.init(
            name: item.name, foodKey: item.source == .logged ? nil : item.id, basis: item.basis, facts: item.facts,
            servings: item.servings, portion: portion, meal: meal, day: day, time: time)
    }

    public var units: [PortionUnit] {
        let options = PortionUnit.options(servings: servings, basis: basis)
        // Keep a stored unit selectable even if its food no longer defines it.
        return options.contains(portion.unit) ? options : [portion.unit] + options
    }

    public var total: NutritionFacts { portion.facts(for: facts, basis: basis) }

    public var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && facts.isValid && portion.quantity.isFinite
            && portion.quantity > 0 && portion.quantity <= 100_000
            && portion.unit.amount > 0 && total.calories <= 50_000
    }

    /// Changes what the values refer to and resets the amount, which no longer applies.
    public mutating func setBasis(_ newBasis: NutritionBasis) {
        guard newBasis != basis else { return }
        basis = newBasis
        servings = []
        portion = Portion(quantity: newBasis.referenceAmount, unit: newBasis.standardUnits[0])
    }

    /// Switches unit. Between plain measures the amount is converted; picking a household
    /// serving starts at 1, because "0.48 bowls" is never what someone wants to log.
    public mutating func setUnit(_ unit: PortionUnit) {
        guard unit != portion.unit else { return }
        if unit.isMeasure {
            var converted = portion.converted(to: unit)
            let precision = unit == .gram || unit == .milliliter ? 1.0 : 10.0
            converted.quantity = (converted.quantity * precision).rounded() / precision
            portion = converted
        } else {
            portion = Portion(quantity: 1, unit: unit)
        }
    }

    /// Moves the amount one step, snapping to multiples of the step without reaching zero.
    public mutating func step(up: Bool) {
        let step = portion.unit.step
        let position = portion.quantity / step
        let next = up ? (position + 1e-9).rounded(.down) + 1 : (position - 1e-9).rounded(.up) - 1
        portion.quantity = max(next * step, min(portion.quantity, step))
    }
}
