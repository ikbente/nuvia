import Foundation

/// Works out real maintenance from what was eaten and how weight moved. Formulas are often off
/// by a few hundred kcal for one person; a month of good records is closer.
public struct AdaptiveEnergy: Hashable, Sendable {
    public enum Status: Hashable, Sendable {
        /// What is still missing.
        case collecting(loggedDays: Int, neededDays: Int, weighIns: Int, neededWeighIns: Int)
        case ready(AdaptiveEnergy)
        /// Enough records, but they contradict each other, usually because food is missing.
        case implausible
    }

    public let averageIntake: Double
    /// Kilograms per week, negative when losing.
    public let weeklyChange: Double
    public let maintenance: Double
    public let loggedDays: Int
    public let weighIns: Int
    public let period: Int

    static let window = 28
    static let neededDays = 21
    static let neededWeighIns = 8
    static let neededShare = 0.8
    /// Fewer calories than this almost always means an unfinished diary day.
    static let incompleteBelow = 800.0

    public static func evaluate(
        totals: [DayKey: NutritionFacts], weights: [WeightPoint], basal: Double, today: DayKey
    ) -> Status {
        let first = today.adding(days: -window), yesterday = today.adding(days: -1)
        let recent = totals.filter { $0.key >= first && $0.key <= yesterday && $0.value.calories >= incompleteBelow }
        let median = recent.values.map(\.calories).sorted().middle ?? 0
        // A half-logged day or a feast says little about the usual intake.
        let used = recent.filter { (median * 0.5...median * 2).contains($0.value.calories) }
        let start = used.keys.min() ?? today
        let period = start.days(until: today)
        let weighed = weights.filter { $0.day >= start && $0.day <= today }
        let weighSpan = (weighed.map(\.day).min() ?? today).days(until: weighed.map(\.day).max() ?? today)

        guard used.count >= neededDays, Double(used.count) >= Double(period) * neededShare,
            weighed.count >= neededWeighIns, weighSpan >= neededDays - 3,
            let slope = WeightTrendline(weighed).slope(since: start)
        else {
            return .collecting(
                loggedDays: used.count, neededDays: neededDays, weighIns: weighed.count,
                neededWeighIns: neededWeighIns)
        }
        let intake = used.values.reduce(0) { $0 + $1.calories } / Double(used.count)
        let maintenance = intake - slope * EnergyPlan.energyPerKilogram
        // Nobody lives on less than the basal rate, and more than 2.5 times it is athlete territory.
        guard (basal * 1.05...basal * 2.5).contains(maintenance) else { return .implausible }
        return .ready(
            AdaptiveEnergy(
                averageIntake: intake, weeklyChange: slope * 7, maintenance: maintenance,
                loggedDays: used.count, weighIns: weighed.count, period: period))
    }

    static let threshold = 100.0
    static let largestStep = 200.0
    static let pause = 14

    /// How much to change the maintenance estimate by, in small steps; nil when it is close
    /// enough or a target was changed recently.
    public func suggestedCorrection(to estimate: Double, lastChange: DayKey?, today: DayKey) -> Double? {
        if let lastChange, lastChange.days(until: today) < Self.pause { return nil }
        let difference = maintenance - estimate
        guard abs(difference) >= Self.threshold else { return nil }
        return (min(max(difference, -Self.largestStep), Self.largestStep) / 10).rounded() * 10
    }
}

extension Array where Element == Double {
    /// Median of a sorted array.
    fileprivate var middle: Double? { isEmpty ? nil : self[count / 2] }
}
