import Foundation

/// Which reminders are still useful. Planned one by one instead of repeating forever, so a
/// reminder disappears once the thing it asks for is done, and stops when the app goes unused.
public struct ReminderPlan: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case meals, weight
        case habit(UUID)

        var name: String {
            switch self {
            case .meals: "meals"
            case .weight: "weight"
            case .habit(let id): "habit-\(id.uuidString)"
            }
        }
    }

    public struct Habit: Hashable, Sendable {
        public let id: UUID
        /// Minutes after midnight.
        public let minutes: Int
        public let isDoneToday: Bool

        public init(id: UUID, minutes: Int, isDoneToday: Bool) {
            self.id = id
            self.minutes = minutes
            self.isDoneToday = isDoneToday
        }
    }

    public struct Reminder: Hashable, Sendable {
        public let kind: Kind
        public let day: DayKey
        /// Minutes after midnight.
        public let minutes: Int
        public var id: String { "\(kind.name)-\(day.rawValue)" }
    }

    public static let horizon = 14
    /// iOS keeps 64 planned notifications per app and silently drops the rest.
    public static let capacity = 60

    /// Minutes after midnight, nil when switched off.
    public var meals: Int?
    public var weight: Int?
    /// 1 = Sunday … 7 = Saturday.
    public var weightWeekday: Int
    public var habits: [Habit]

    public var isEmpty: Bool { meals == nil && weight == nil && habits.isEmpty }

    public init(meals: Int?, weight: Int?, weightWeekday: Int, habits: [Habit] = []) {
        self.meals = meals
        self.weight = weight
        self.weightWeekday = weightWeekday
        self.habits = habits
    }

    /// `mealsDone`: something was logged today. `weightDone`: a weight was recorded today.
    public func reminders(today: DayKey, minutesNow: Int, mealsDone: Bool, weightDone: Bool) -> [Reminder] {
        let regular = (0..<Self.horizon).flatMap { offset -> [Reminder] in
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
        // With many habits the furthest days go first; opening the app plans them again.
        let extra = (0..<Self.horizon).flatMap { offset in
            habits.filter { offset > 0 || ($0.minutes > minutesNow && !$0.isDoneToday) }
                .sorted { $0.minutes < $1.minutes }
                .map { Reminder(kind: .habit($0.id), day: today.adding(days: offset), minutes: $0.minutes) }
        }
        return regular + extra.prefix(Self.capacity - regular.count)
    }
}

extension DayKey {
    /// 1 = Sunday … 7 = Saturday, like `Calendar`.
    public var weekday: Int {
        (DayKey(rawValue: 20_230_101).days(until: self) % 7 + 7) % 7 + 1
    }
}
