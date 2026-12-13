import Foundation

public struct WeightPoint: Hashable, Sendable {
    public let day: DayKey
    public let kilograms: Double

    public init(day: DayKey, kilograms: Double) {
        self.day = day
        self.kilograms = kilograms
    }
}

/// A smoothed line through weigh-ins. Water and meals move daily weight by a kilogram or more,
/// so changes are judged on this line instead of on single days.
public struct WeightTrendline: Hashable, Sendable {
    /// One point per weigh-in, oldest first.
    public let points: [WeightPoint]
    private let raw: [WeightPoint]

    /// Share of the difference absorbed each day.
    private static let dailyWeight = 0.1

    public init(_ weights: [WeightPoint]) {
        raw = weights.sorted { $0.day < $1.day }
        var smoothed: [WeightPoint] = []
        for weight in raw {
            guard let last = smoothed.last else {
                smoothed.append(weight)
                continue
            }
            // A longer gap trusts the new value more.
            let share = 1 - pow(1 - Self.dailyWeight, Double(last.day.days(until: weight.day)))
            smoothed.append(
                WeightPoint(
                    day: weight.day,
                    kilograms: last.kilograms + share * (weight.kilograms - last.kilograms)))
        }
        points = smoothed
    }

    public var current: Double? { points.last?.kilograms }

    /// Trend on a day, between its neighbours; nil outside the recorded period.
    public func value(on day: DayKey) -> Double? {
        guard let after = points.firstIndex(where: { $0.day >= day }) else { return nil }
        let next = points[after]
        if next.day == day { return next.kilograms }
        guard after > 0 else { return nil }
        let previous = points[after - 1]
        let share = Double(previous.day.days(until: day)) / Double(previous.day.days(until: next.day))
        return previous.kilograms + share * (next.kilograms - previous.kilograms)
    }

    /// Change of the trend over the last `days` days; nil when the history is shorter or the
    /// latest weigh-in is older than that.
    public func change(days: Int, today: DayKey) -> Double? {
        guard let last = points.last, let start = value(on: today.adding(days: -days)),
            last.day > today.adding(days: -days)
        else { return nil }
        return last.kilograms - start
    }

    /// Kilograms per day by least squares over weigh-ins from `start` on.
    public func slope(since start: DayKey) -> Double? {
        let used = raw.filter { $0.day >= start }
        guard let first = used.first, used.count >= 2 else { return nil }
        let x = used.map { Double(first.day.days(until: $0.day)) }
        let y = used.map(\.kilograms)
        let count = Double(used.count)
        let meanX = x.reduce(0, +) / count, meanY = y.reduce(0, +) / count
        let spread = x.reduce(0) { $0 + ($1 - meanX) * ($1 - meanX) }
        guard spread > 0 else { return nil }
        return zip(x, y).reduce(0) { $0 + ($1.0 - meanX) * ($1.1 - meanY) } / spread
    }

    public struct Projection: Hashable, Sendable {
        /// When the target would be reached at the recent pace.
        public let day: DayKey
        /// Kilograms per week, negative when losing.
        public let weeklyRate: Double
    }

    /// Extends the last four weeks to the target. Nil without at least five weigh-ins over two
    /// weeks, when the trend stands still or moves away, or when it would take over two years.
    public func projection(to target: Double, today: DayKey) -> Projection? {
        let start = today.adding(days: -28)
        let used = raw.filter { $0.day >= start }
        guard let first = used.first, let last = used.last, used.count >= 5, first.day.days(until: last.day) >= 14,
            let current, let slope = slope(since: start), abs(slope) * 7 >= 0.05
        else { return nil }
        let days = (target - current) / slope
        guard days > 0, days <= 730 else { return nil }
        return Projection(day: today.adding(days: Int(days.rounded(.up))), weeklyRate: slope * 7)
    }
}

/// How far someone has come from a starting weight to a target.
public struct WeightGoalProgress: Hashable, Sendable {
    public let start: Double
    public let current: Double
    public let target: Double

    public init(start: Double, current: Double, target: Double) {
        self.start = start
        self.current = current
        self.target = target
    }

    /// Kilograms still to go, negative when losing.
    public var remaining: Double { target - current }

    /// 0 at the start, 1 at the target. Moving the other way counts as 0.
    public var fraction: Double {
        let total = target - start
        guard abs(total) > 0.01 else { return isReached ? 1 : 0 }
        return min(max((current - start) / total, 0), 1)
    }

    public var isReached: Bool { start >= target ? current <= target + 0.05 : current >= target - 0.05 }
}
