import Foundation

/// The last seven finished days, with the few observations worth acting on.
public struct WeeklySummary: Hashable, Sendable {
    public enum Insight: Hashable, Sendable {
        case lowProtein(average: Double, target: Double)
        case lowFiber(average: Double, target: Double)
        /// Weekends are this many kcal a day above weekdays, over four weeks.
        case weekendHigher(Double)
        /// Change of the daily average against the week before.
        case change(Double)
    }

    public static let days = 7

    public let loggedDays: Int
    /// Average per logged day; nil when nothing was logged.
    public let average: NutritionFacts?
    /// Days in a row with at least one entry, up to today.
    public let streak: Int
    /// At most three, most useful first.
    public let insights: [Insight]

    /// `totals` should cover at least four weeks before `today`.
    public init(totals: [DayKey: NutritionFacts], goals: DailyGoals?, today: DayKey) {
        func period(_ from: Int, _ to: Int) -> [DayKey: NutritionFacts] {
            let first = today.adding(days: -from), last = today.adding(days: -to)
            return totals.filter { $0.key >= first && $0.key <= last }
        }
        let week = period(7, 1), before = period(14, 8), month = period(28, 1)
        loggedDays = week.count
        streak = Set(totals.keys).streak(endingOn: today)
        let average = week.isEmpty ? nil : Statistics.average(week, today: today).facts
        self.average = average

        var found: [Insight] = []
        if let average, week.count >= 4 {
            if let goals, goals.protein > 0, average.protein < goals.protein * 0.8 {
                found.append(.lowProtein(average: average.protein, target: goals.protein))
            }
            let fiberGoal = goals?.fiber ?? DailyGoals.adequateFiber
            // Judged only when most days have fibre values, or missing data would look like a lack.
            if let fiber = average.fiber, week.values.count(where: { $0.fiber != nil }) >= 4, fiber < fiberGoal * 0.7 {
                found.append(.lowFiber(average: fiber, target: fiberGoal))
            }
            let weekend = month.filter { $0.key.isWeekend }, weekdays = month.filter { !$0.key.isWeekend }
            if weekend.count >= 4, weekdays.count >= 8 {
                let difference = Statistics.average(weekend, today: today).facts.calories
                    - Statistics.average(weekdays, today: today).facts.calories
                if difference >= 250 { found.append(.weekendHigher(difference)) }
            }
            if before.count >= 4 {
                let change = average.calories - Statistics.average(before, today: today).facts.calories
                if abs(change) >= 150 { found.append(.change(change)) }
            }
        }
        insights = Array(found.prefix(3))
    }
}

extension Set where Element == DayKey {
    /// Days in a row up to `today`. A missing today does not break it: the day is not over.
    public func streak(endingOn today: DayKey) -> Int {
        var day = contains(today) ? today : today.adding(days: -1)
        var count = 0
        while contains(day) {
            count += 1
            day = day.adding(days: -1)
        }
        return count
    }
}

extension DayKey {
    public var isWeekend: Bool { weekday == 1 || weekday == 7 }
}
