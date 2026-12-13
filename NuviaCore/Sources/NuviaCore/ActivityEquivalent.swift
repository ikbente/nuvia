import Foundation

/// How long an activity takes to use about as much energy as a food contains. Background
/// information only; nothing in Nuvia suggests making up for food.
public struct ActivityEquivalent: Hashable, Sendable {
    /// MET values from the 2024 Adult Compendium of Physical Activities.
    public enum Activity: String, CaseIterable, Sendable {
        /// 4.5 to 5.5 km/h on level ground (code 17190).
        case walking
        /// 16 to 19 km/h, light effort (code 01020).
        case cycling
        /// 8 km/h (code 12030).
        case running

        public var met: Double {
            switch self {
            case .walking: 3.8
            case .cycling: 6.8
            case .running: 8.5
            }
        }
    }

    public let activity: Activity
    /// Rounded, because the estimate is not exact to the minute.
    public let minutes: Int

    static let smallestCalories = 50.0
    static let longestMinutes = 120.0

    /// Empty when the estimate would be unreliable or of no use: for children and teenagers, an
    /// implausible weight or very little energy. Activities that would take longer than two hours
    /// are left out.
    public static func equivalents(calories: Double, kilograms: Double, age: Int) -> [ActivityEquivalent] {
        guard age >= BodyMass.adultAge, WeightUnit.validKilograms.contains(kilograms),
            calories.isFinite, calories >= smallestCalories
        else { return [] }
        return Activity.allCases.compactMap { activity in
            // One MET is about 1 kcal per kilogram and hour.
            let minutes = calories / (activity.met * kilograms) * 60
            guard minutes <= longestMinutes else { return nil }
            let step = minutes < 10 ? 1.0 : 5
            return ActivityEquivalent(activity: activity, minutes: Int(max((minutes / step).rounded() * step, 1)))
        }
    }
}
