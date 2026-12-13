import Foundation

/// Which reminders are still useful. Planned one by one instead of repeating forever, so a
/// reminder disappears once the thing it asks for is done, and stops when the app goes unused.
public struct ReminderPlan: Hashable, Sendable {
    public enum Kind: String, Codable, Hashable, Sendable { case meals, weight }

    public struct Reminder: Hashable, Sendable {
        public let kind: Kind
        public let day: DayKey
        /// Minutes after midnight.
        public let minutes: Int
        public var id: String { "\(kind.rawValue)-\(day.rawValue)" }
    }

    public static let horizon = 14

    /// Minutes after midnight, nil when switched off.
    public var meals: Int?
    public var weight: Int?
    /// 1 = Sunday … 7 = Saturday.
    public var weightWeekday: Int

    public init(meals: Int?, weight: Int?, weightWeekday: Int) {
        self.meals = meals
        self.weight = weight
        self.weightWeekday = weightWeekday
    }

    /// `mealsDone`: something was logged today. `weightDone`: a weight was recorded today.
    public func reminders(today: DayKey, minutesNow: Int, mealsDone: Bool, weightDone: Bool) -> [Reminder] {
        (0..<Self.horizon).flatMap { offset -> [Reminder] in
            let day = today.adding(days: offset)
            var result: [Reminder] = []
            if let meals, offset > 0 || (meals > minutesNow && !mealsDone) {
                result.append(Reminder(kind: .meals, day: day, minutes: meals))
            }
            if let weight, day.weekday == weightWeekday, offset > 0 || (weight > minutesNow && !weightDone) {
                result.append(Reminder(kind: .weight, day: day, minutes: weight))
            }
            return result
        }
    }
}

extension DayKey {
    /// 1 = Sunday … 7 = Saturday, like `Calendar`.
    public var weekday: Int {
        (DayKey(rawValue: 20_230_101).days(until: self) % 7 + 7) % 7 + 1
    }
}
