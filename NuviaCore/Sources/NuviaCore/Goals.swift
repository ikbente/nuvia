import Foundation

/// Daily targets.
public struct DailyGoals: Codable, Hashable, Sendable {
    public var calories: Double
    public var protein: Double
    public var carbs: Double
    public var fat: Double

    public init(calories: Double, protein: Double, carbs: Double, fat: Double) {
        self.calories = calories
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
    }

    /// EU reference intakes for an average adult (Regulation 1169/2011, Annex XIII).
    /// A neutral starting point, not a recommendation for a particular person.
    public static let reference = DailyGoals(calories: 2000, protein: 50, carbs: 260, fat: 70)

    public var facts: NutritionFacts {
        NutritionFacts(calories: calories, protein: protein, carbs: carbs, fat: fat)
    }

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
