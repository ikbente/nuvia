import Foundation

/// Energy and macronutrients for some amount of food. Energy in kcal, macros in grams.
public struct NutritionFacts: Codable, Hashable, Sendable {
    public var calories: Double
    public var protein: Double
    public var carbs: Double
    public var fat: Double
    /// Nil when unknown, which is common on labels and in product databases. Never treated as zero.
    public var fiber: Double?

    public init(calories: Double, protein: Double, carbs: Double, fat: Double, fiber: Double? = nil) {
        self.calories = calories
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.fiber = fiber
    }

    public static let zero = NutritionFacts(calories: 0, protein: 0, carbs: 0, fat: 0)

    public static func + (lhs: Self, rhs: Self) -> Self {
        Self(
            calories: lhs.calories + rhs.calories,
            protein: lhs.protein + rhs.protein,
            carbs: lhs.carbs + rhs.carbs,
            fat: lhs.fat + rhs.fat,
            // The sum of what is known; nil only when neither side is known.
            fiber: lhs.fiber == nil && rhs.fiber == nil ? nil : (lhs.fiber ?? 0) + (rhs.fiber ?? 0)
        )
    }

    public static func += (lhs: inout Self, rhs: Self) { lhs = lhs + rhs }

    public func scaled(by factor: Double) -> Self {
        Self(
            calories: calories * factor,
            protein: protein * factor,
            carbs: carbs * factor,
            fat: fat * factor,
            fiber: fiber.map { $0 * factor }
        )
    }

    /// Energy implied by the macros: 4/4/9 kcal per gram, and 2 for fibre, which is not part of
    /// carbs on European labels.
    public var caloriesFromMacros: Double { protein * 4 + carbs * 4 + fat * 9 + (fiber ?? 0) * 2 }

    /// True when stated calories and macros disagree by more than rounding, fibre or
    /// polyols would normally explain. Used for a gentle hint, never to block saving.
    public var looksInconsistent: Bool {
        guard protein + carbs + fat > 0 else { return false }
        return abs(calories - caloriesFromMacros) > max(25, caloriesFromMacros * 0.25)
    }

    public var isValid: Bool {
        [calories, protein, carbs, fat, fiber ?? 0].allSatisfy { $0.isFinite && $0 >= 0 }
    }
}

extension Sequence where Element == NutritionFacts {
    public func total() -> NutritionFacts { reduce(.zero, +) }
}

public enum Macro: String, CaseIterable, Identifiable, Sendable {
    case protein, carbs, fat

    public var id: String { rawValue }

    public func grams(in facts: NutritionFacts) -> Double {
        switch self {
        case .protein: facts.protein
        case .carbs: facts.carbs
        case .fat: facts.fat
        }
    }
}

/// What a set of nutrition facts refers to.
public enum NutritionBasis: String, Codable, CaseIterable, Sendable {
    case per100g
    case per100ml
    case perServing

    /// Amount, in base units (g, ml or servings), the facts describe.
    public var referenceAmount: Double { self == .perServing ? 1 : 100 }

    /// Units that can always be used with this basis.
    public var standardUnits: [PortionUnit] {
        switch self {
        case .per100g: [.gram, .ounce]
        case .per100ml: [.milliliter, .fluidOunce]
        case .perServing: [.serving]
        }
    }
}

/// A way to measure a food: "g", "ml", or a named household portion such as "bowl".
public struct PortionUnit: Codable, Hashable, Identifiable, Sendable {
    public var label: String
    /// Base units (g, ml or servings) in one of this unit.
    public var amount: Double

    public init(label: String, amount: Double) {
        self.label = label
        self.amount = amount
    }

    public var id: String { label }

    public static let gram = PortionUnit(label: "g", amount: 1)
    public static let ounce = PortionUnit(label: "oz", amount: 28.349523125)
    public static let milliliter = PortionUnit(label: "ml", amount: 1)
    public static let fluidOunce = PortionUnit(label: "fl oz", amount: 29.5735295625)
    public static let serving = PortionUnit(label: "serving", amount: 1)

    /// True for g, ml, oz and fl oz, where "100 g" reads better than "100 × g".
    public var isMeasure: Bool {
        [Self.gram, .ounce, .milliliter, .fluidOunce].contains(self)
    }

    /// Stepper increment that feels natural for the unit.
    public var step: Double {
        switch self {
        case .gram, .milliliter: 10
        default: 0.5
        }
    }
}

/// A quantity of a unit, e.g. 1.5 × bowl.
public struct Portion: Codable, Hashable, Sendable {
    public var quantity: Double
    public var unit: PortionUnit

    public init(quantity: Double, unit: PortionUnit) {
        self.quantity = quantity
        self.unit = unit
    }

    public var baseAmount: Double { quantity * unit.amount }

    public func facts(for facts: NutritionFacts, basis: NutritionBasis) -> NutritionFacts {
        facts.scaled(by: baseAmount / basis.referenceAmount)
    }

    public func scaled(by factor: Double) -> Portion { Portion(quantity: quantity * factor, unit: unit) }

    /// The same physical amount in another unit of the same basis.
    public func converted(to newUnit: PortionUnit) -> Portion {
        guard newUnit.amount > 0 else { return Portion(quantity: quantity, unit: newUnit) }
        return Portion(quantity: baseAmount / newUnit.amount, unit: newUnit)
    }
}
