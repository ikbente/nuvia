import Foundation

/// Observations about several finished days. Everything here was logged; nothing is guessed.
public struct HabitReport: Hashable, Sendable {
    public struct Day: Hashable, Sendable {
        public let day: DayKey
        public let facts: NutritionFacts
    }

    public struct FrequentFood: Hashable, Sendable {
        public let name: String
        public let count: Int
    }

    /// What stands out against the targets, the largest deviation first.
    public enum Finding: Hashable, Sendable {
        case lowProtein, lowFiber, highFat, highCalories, lowCalories
    }

    public let first: DayKey
    public let last: DayKey
    public let length: Int
    /// Days with at least one entry, oldest first.
    public let logged: [Day]
    /// Per logged day; nil when nothing was logged.
    public let average: NutritionFacts?
    /// The average of the targets of the logged days.
    public let goals: DailyGoals?
    /// Days more than 10% above the calorie target of that day.
    public let daysAbove: [Day]
    public let daysBelow: [Day]
    public let proteinDays: Int
    /// Days that had a target.
    public let judgedDays: Int
    /// Days with so little logged that something is probably missing.
    public let incomplete: [Day]
    /// Average calories on Saturdays and Sundays and on the other days.
    public let weekend: (weekend: Double, weekdays: Double)?
    /// Share of the calories per meal.
    public let shares: [(meal: Meal, share: Double)]
    public let frequentFoods: [FrequentFood]
    /// Averages of the same number of days before this period.
    public let before: (facts: NutritionFacts, days: Int)?
    public let findings: [Finding]

    /// Too few days to speak of a habit.
    public var isThin: Bool { logged.count < max(3, length / 2) }

    /// The highest days, only when there are enough to compare.
    public var highest: [Day] {
        logged.count < 4 ? [] : Array(logged.sorted { $0.facts.calories > $1.facts.calories }.prefix(3))
    }

    public var lowest: Day? { logged.count < 4 ? nil : logged.min { $0.facts.calories < $1.facts.calories } }

    public init(_ snapshot: DiarySnapshot, days length: Int) {
        let today = snapshot.today
        let first = today.adding(days: -length), last = today.adding(days: -1)
        let entries = snapshot.entries.filter { $0.day >= first && $0.day <= last }
        let totals = Statistics.dailyTotals(entries.map { (day: $0.day, facts: $0.facts) })
        let logged = totals.map { Day(day: $0.key, facts: $0.value) }.sorted { $0.day < $1.day }
        let judged = logged.compactMap { day in snapshot.goals(on: day.day).map { (day: day, goals: $0) } }

        self.first = first
        self.last = last
        self.length = length
        self.logged = logged
        average = logged.isEmpty ? nil : Statistics.average(totals, today: today).facts
        incomplete = logged.filter { $0.facts.calories < AdaptiveEnergy.incompleteBelow }
        judgedDays = judged.count
        daysAbove = judged.filter { $0.day.facts.calories > $0.goals.calories * 1.1 }.map(\.day)
        daysBelow = judged.filter { $0.day.facts.calories < $0.goals.calories * 0.9 }.map(\.day)
        proteinDays = judged.count { $0.day.facts.protein >= $0.goals.protein * 0.95 }
        if judged.isEmpty {
            goals = nil
        } else {
            let mean = judged.map(\.goals.facts).total().scaled(by: 1 / Double(judged.count))
            let fiber = judged.compactMap(\.goals.fiber)
            goals = DailyGoals(
                calories: mean.calories, protein: mean.protein, carbs: mean.carbs, fat: mean.fat,
                fiber: fiber.isEmpty ? nil : fiber.reduce(0, +) / Double(fiber.count))
        }

        let weekend = logged.filter(\.day.isWeekend), weekdays = logged.filter { !$0.day.isWeekend }
        self.weekend = weekend.count >= 2 && weekdays.count >= 3 ? (Self.mean(weekend), Self.mean(weekdays)) : nil

        let all = entries.map(\.facts.calories).reduce(0, +)
        shares = all <= 0 ? [] : Meal.allCases.map { meal in
            (meal, entries.filter { $0.meal == meal }.map(\.facts.calories).reduce(0, +) / all)
        }
        // By name, because a food keeps its name in the diary in either language.
        let foods = Dictionary(grouping: entries) { $0.foodKey ?? $0.name.lowercased() }
        frequentFoods = foods.values.filter { $0.count >= 2 }
            .map { FrequentFood(name: $0[0].name, count: $0.count) }
            .sorted { ($1.count, $0.name) < ($0.count, $1.name) }
            .prefix(6).map(\.self)

        let earlier = Statistics.dailyTotals(
            snapshot.entries.filter { $0.day >= first.adding(days: -length) && $0.day < first }.map { (day: $0.day, facts: $0.facts) })
        before = earlier.count >= max(3, length / 4) ? Statistics.average(earlier, today: today) : nil

        // Judged only with enough days, and fibre only when most days state it.
        guard logged.count >= max(3, length / 4), let average, let goals else { findings = []; return }
        var found: [(Finding, Double)] = []
        func check(_ finding: Finding, _ deviation: Double, from limit: Double) {
            if deviation >= limit { found.append((finding, deviation)) }
        }
        func ratio(_ value: Double, _ target: Double) -> Double { target > 0 ? value / target : 1 }
        check(.lowProtein, 1 - ratio(average.protein, goals.protein), from: 0.15)
        check(.highFat, ratio(average.fat, goals.fat) - 1, from: 0.2)
        check(.highCalories, ratio(average.calories, goals.calories) - 1, from: 0.08)
        check(.lowCalories, 1 - ratio(average.calories, goals.calories), from: 0.15)
        if let fiber = average.fiber, logged.count(where: { $0.facts.fiber != nil }) * 2 >= logged.count {
            check(.lowFiber, 1 - ratio(fiber, goals.fiber ?? DailyGoals.adequateFiber), from: 0.2)
        }
        findings = found.sorted { $0.1 > $1.1 }.map(\.0)
    }

    private static func mean(_ days: [Day]) -> Double {
        days.map(\.facts.calories).reduce(0, +) / Double(days.count)
    }

    // The tuples keep the compiler from writing these.
    public static func == (a: Self, b: Self) -> Bool {
        a.first == b.first && a.last == b.last && a.logged == b.logged && a.goals == b.goals && a.findings == b.findings
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(first)
        hasher.combine(logged)
    }
}
