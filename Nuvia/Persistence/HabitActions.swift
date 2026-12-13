import Foundation
import NuviaCore
import SwiftData

extension ModelContext {
    /// Records the amount of a day where the habit keeps it, in the unit of the habit.
    func record(_ value: Double, for habit: Habit, on day: DayKey, today: DayKey = .today()) throws {
        switch habit.source {
        case .manual: try setHabit(habit, to: value, on: day, today: today)
        case .water: try setWater(habit.waterUnit.toMilliliters(value), on: day, today: today)
        // Comes from the diary.
        case .protein: break
        }
    }

    /// Records how much was done for a habit on a day. Zero removes the record.
    func setHabit(_ habit: Habit, to value: Double, on day: DayKey, today: DayKey = .today()) throws {
        try day.requireStarted(today: today)
        let key = HabitDay(habitID: habit.id, day: day, value: 0, target: 1).key
        let existing = try fetch(FetchDescriptor<HabitDay>(predicate: #Predicate { $0.key == key })).first
        if value <= 0 {
            if let existing { delete(existing) }
        } else if let existing {
            existing.value = value
            // Today counts towards the current target; earlier days keep the one they had.
            if day == today { existing.target = habit.target }
        } else {
            insert(HabitDay(habitID: habit.id, day: day, value: value, target: habit.target))
        }
        try saveOrRollback()
    }

    /// Deletes a habit with everything recorded for it. Water stays: a new water habit shows it again.
    func deleteHabit(_ habit: Habit) throws {
        let id = habit.id
        for day in try fetch(FetchDescriptor<HabitDay>(predicate: #Predicate { $0.habitID == id })) { delete(day) }
        delete(habit)
        try saveOrRollback()
    }
}

/// What a day offers for its habits. Water and protein are read where they are recorded.
struct HabitValues {
    var days: [HabitDay]
    /// Millilitres.
    var water: Double
    var protein: Double
    /// Nil without a daily target.
    var proteinGoal: Double?

    func progress(of habit: Habit, on day: DayKey) -> HabitProgress {
        switch habit.source {
        case .water: return HabitProgress(value: habit.waterUnit.fromMilliliters(water), target: habit.target)
        case .protein: return HabitProgress(value: protein, target: proteinGoal ?? habit.target)
        case .manual:
            let saved = days.first { $0.habitID == habit.id && $0.dayKey == day.rawValue }
            return saved?.progress ?? HabitProgress(value: 0, target: habit.target)
        }
    }
}

extension HabitValues {
    /// For work without a screen, such as planning reminders.
    init(context: ModelContext, day: DayKey) throws {
        let key = day.rawValue
        days = try context.fetch(FetchDescriptor<HabitDay>(predicate: #Predicate { $0.dayKey == key }))
        water = try context.fetch(FetchDescriptor<WaterDay>(predicate: #Predicate { $0.dayKey == key })).first?.milliliters ?? 0
        protein = try context.fetch(FetchDescriptor<DiaryEntry>(predicate: #Predicate { $0.dayKey == key }))
            .map(\.facts).total().protein
        proteinGoal = try context.fetch(FetchDescriptor<GoalRecord>()).goals(on: day)?.protein
    }
}

extension Habit {
    /// Only for habits that read the recorded water.
    var waterUnit: WaterUnit { WaterUnit(rawValue: unit) ?? .milliliters }

    /// The unit as shown. Typed units are the user's own words.
    var unitText: String { source == .water ? waterUnit.title : unit }
}

extension WaterUnit {
    var title: String { self == .glasses ? String.app("glasses") : rawValue }
}

/// Until 1.2 water had settings of its own: a switch for the diary, a goal and a serving. It is an
/// ordinary habit now, with its own target, unit and step. The recorded water does not change.
enum WaterSettings {
    static let isShown = "showsWater", goal = "waterGoal", serving = "waterServing"

    /// Moves the old settings into habits. Safe to run again: converted habits have a unit.
    /// `adoptsRecords`: also creates a habit when water was recorded but no habit exists.
    /// `standard`: target and step in millilitres where no setting says otherwise.
    static func convert(
        in context: ModelContext, defaults: UserDefaults = .standard, adoptsRecords: Bool = false,
        standard: (target: Double, step: Double) = (2_000, 250)
    ) throws {
        let habits = try context.fetch(FetchDescriptor<Habit>(sortBy: [SortDescriptor(\.sortIndex)]))
        func amount(_ key: String, _ standard: Double) -> Double {
            let saved = defaults.object(forKey: key) as? Double ?? standard
            return saved.isFinite && saved > 0 ? saved : standard
        }
        let target = amount(goal, standard.target), step = min(amount(serving, standard.step), target)
        let water = habits.filter { $0.source == .water }
        for habit in water where WaterUnit(rawValue: habit.unit) == nil {
            habit.target = target
            habit.unit = WaterUnit.milliliters.rawValue
            habit.step = step
        }
        if water.isEmpty {
            let first = try context.fetch(FetchDescriptor<WaterDay>(sortBy: [SortDescriptor(\.dayKey)])).first
            if defaults.bool(forKey: isShown) || (adoptsRecords && first != nil) {
                context.insert(
                    Habit(
                        name: .app("Drink water"), symbol: "drop", target: target, unit: WaterUnit.milliliters.rawValue,
                        step: step, source: .water, sortIndex: (habits.last?.sortIndex ?? -1) + 1,
                        createdAt: first.map { DayKey(rawValue: $0.dayKey).noon() } ?? .now))
            }
        }
        if context.hasChanges { try context.saveOrRollback() }
        // Water had its own row, which stayed visible while habits were hidden.
        if defaults.bool(forKey: isShown) { defaults.set(true, forKey: SettingsKey.showsHabits) }
        for key in [isShown, goal, serving] { defaults.removeObject(forKey: key) }
    }
}
