import Foundation

/// How demanding a weekly weight loss is for most adults. Says nothing about one person's
/// health: that is what `EnergyPlan.Concern` is for.
public enum PaceZone: String, CaseIterable, Sendable {
    /// Below 0.6 kg a week.
    case moderate
    /// 0.6 to 1 kg a week.
    case demanding
    /// More than 1 kg a week.
    case aggressive

    public init(rate: Double) {
        // In whole grams, so that 0.6 and 1 land on the same side however they were calculated.
        switch Int((rate * 1_000).rounded()) {
        case ..<600: self = .moderate
        case ...1_000: self = .demanding
        default: self = .aggressive
        }
    }
}

/// A pace chosen freely, in steps of 0.05 kg a week. Counted in whole steps, so the values are exact.
public enum CustomPace {
    public static let steps = 2...50
    public static let rates = rate(step: steps.lowerBound)...rate(step: steps.upperBound)

    public static func rate(step: Int) -> Double { Double(step * 5) / 100 }

    /// The nearest step inside the range.
    public static func step(for rate: Double) -> Int {
        guard rate.isFinite else { return steps.lowerBound }
        return min(max(Int((min(rate, 100) * 20).rounded()), steps.lowerBound), steps.upperBound)
    }
}

/// How long a weight change takes at a steady pace. An estimate, never a deadline.
public struct GoalDuration: Hashable, Sendable {
    public let weeks: Double

    public var months: Double { weeks * 7 / (365.25 / 12) }

    /// Nil when there is nothing left to change or no pace.
    public init?(from kilograms: Double, to target: Double, weeklyRate: Double) {
        let distance = abs(target - kilograms)
        guard distance.isFinite, distance >= 0.05, weeklyRate.isFinite, weeklyRate > 0 else { return nil }
        weeks = distance / weeklyRate
    }
}
