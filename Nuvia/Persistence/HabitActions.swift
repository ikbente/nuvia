import Foundation
import NuviaCore
import SwiftData

extension ModelContext {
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

    /// Deletes a habit with everything recorded for it.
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
    var water: Double
    var waterGoal: Double
    var protein: Double
    /// Nil without a daily target.
    var proteinGoal: Double?

    func progress(of habit: Habit, on day: DayKey) -> HabitProgress {
        switch habit.source {
        case .water: return HabitProgress(value: water, target: waterGoal)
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
        waterGoal = UserDefaults.standard.object(forKey: SettingsKey.waterGoal) as? Double ?? SettingsDefault.waterGoal
        protein = try context.fetch(FetchDescriptor<DiaryEntry>(predicate: #Predicate { $0.dayKey == key }))
            .map(\.facts).total().protein
        proteinGoal = try context.fetch(FetchDescriptor<GoalRecord>()).goals(on: day)?.protein
    }
}
