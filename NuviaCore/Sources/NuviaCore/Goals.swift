import Foundation

/// Daily targets.
public struct DailyGoals: Codable, Hashable, Sendable {
    public var calories: Double
    public var protein: Double
    public var carbs: Double
    public var fat: Double
    /// Nil for targets set before fibre was tracked.
    public var fiber: Double?

    public init(calories: Double, protein: Double, carbs: Double, fat: Double, fiber: Double? = nil) {
        self.calories = calories
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.fiber = fiber
    }

    public var facts: NutritionFacts {
        NutritionFacts(calories: calories, protein: protein, carbs: carbs, fat: fat, fiber: fiber)
    }

    /// Adequate intake for adults (EFSA, 2010), used when a target has no fibre value.
    public static let adequateFiber = 25.0

    public static let calorieRange: ClosedRange<Double> = 500...10_000
    public static let macroRange: ClosedRange<Double> = 0...1_000
}

/// Progress towards a target that may be zero or exceeded.
public struct GoalProgress: Hashable, Sendable {
    public let consumed: Double
    public let target: Double

    public init(consumed: Double, target: Double) {
        self.consumed = consumed
        self.target = target
    }

    /// Unclamped ratio; 0 when there is no target.
    public var fraction: Double { target > 0 ? consumed / target : 0 }
    public var remaining: Double { target - consumed }
    public var isOver: Bool { target > 0 && consumed.rounded() > target.rounded() }
}
