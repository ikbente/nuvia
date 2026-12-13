import Foundation

/// How far back Progress looks, and how finely it groups days.
public enum TrendRange: String, CaseIterable, Identifiable, Sendable {
    case week, month, quarter, year

    public enum Grouping: Sendable { case day, week, month }

    public var id: String { rawValue }

    public var days: Int {
        switch self {
        case .week: 7
        case .month: 30
        case .quarter: 91
        case .year: 365
        }
    }

    public var grouping: Grouping {
        switch self {
        case .week, .month: .day
        case .quarter: .week
        case .year: .month
        }
    }

    public func start(endingOn today: DayKey) -> DayKey { today.adding(days: 1 - days) }
}

/// Average intake over one bar of a chart: a day, a week or a month.
public struct TrendPoint: Identifiable, Hashable, Sendable {
    /// First day of the period.
    public let day: DayKey
    /// Average per logged day.
    public let average: NutritionFacts
    public let loggedDays: Int

    public var id: DayKey { day }
}

public enum Statistics {
    /// Sums entries per day. Days without entries are absent, not zero.
    public static func dailyTotals(_ entries: some Sequence<(day: DayKey, facts: NutritionFacts)>) -> [DayKey: NutritionFacts] {
        var totals: [DayKey: NutritionFacts] = [:]
        for entry in entries { totals[entry.day, default: .zero] += entry.facts }
        return totals
    }

    /// Average per logged day. An unlogged day says nothing about what was eaten, so it is
    /// skipped instead of dragging the average down. Today is skipped too while it is still
    /// in progress, unless it is all there is.
    public static func average(_ totals: [DayKey: NutritionFacts], today: DayKey) -> (facts: NutritionFacts, days: Int) {
        let finished = totals.filter { $0.key != today }
        let used = finished.isEmpty ? totals : finished
        guard !used.isEmpty else { return (.zero, 0) }
        var facts = used.values.total().scaled(by: 1 / Double(used.count))
        // Days without any fibre value would pull the average towards zero.
        let fiber = used.values.compactMap(\.fiber)
        facts.fiber = fiber.isEmpty ? nil : fiber.reduce(0, +) / Double(fiber.count)
        return (facts, used.count)
    }

    public static func points(
        _ totals: [DayKey: NutritionFacts], grouping: TrendRange.Grouping, today: DayKey, firstWeekday: Int
    ) -> [TrendPoint] {
        Dictionary(grouping: totals.keys) { $0.periodStart(grouping, firstWeekday: firstWeekday) }
            .map { start, days in
                let part = totals.filter { days.contains($0.key) }
                let (facts, count) = average(part, today: today)
                return TrendPoint(day: start, average: facts, loggedDays: count)
            }
            .sorted { $0.day < $1.day }
    }
}

extension DayKey {
    /// First day of the week containing this day. `firstWeekday`: 1 = Sunday, 2 = Monday.
    public func startOfWeek(firstWeekday: Int = Calendar.current.firstWeekday) -> DayKey {
        // 1 January 2023 was a Sunday.
        let sinceSunday = DayKey(rawValue: 20_230_101).days(until: self)
        let offset = ((sinceSunday - (firstWeekday - 1)) % 7 + 7) % 7
        return adding(days: -offset)
    }

    public var startOfMonth: DayKey { DayKey(rawValue: rawValue / 100 * 100 + 1) }

    public func periodStart(
        _ grouping: TrendRange.Grouping, firstWeekday: Int = Calendar.current.firstWeekday
    ) -> DayKey {
        switch grouping {
        case .day: self
        case .week: startOfWeek(firstWeekday: firstWeekday)
        case .month: startOfMonth
        }
    }

    /// First day after the period that starts on this day.
    public func periodEnd(_ grouping: TrendRange.Grouping) -> DayKey {
        switch grouping {
        case .day: adding(days: 1)
        case .week: adding(days: 7)
        case .month: startOfMonth.adding(days: 31).startOfMonth
        }
    }
}
