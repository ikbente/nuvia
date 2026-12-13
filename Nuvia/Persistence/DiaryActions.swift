import Foundation
import NuviaCore
import SwiftData

extension EntryDraft {
    init(entry: DiaryEntry) {
        self.init(
            name: entry.name, foodKey: entry.foodKey, basis: entry.basis, facts: entry.basisFacts,
            servings: entry.servings, portion: entry.portion, meal: entry.meal, day: entry.day,
            time: entry.date)
    }

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
}

extension DiaryEntry {
    convenience init(draft: EntryDraft) {
        self.init(
            day: draft.day, date: draft.day.date(withTimeOf: draft.time), meal: draft.meal,
            name: draft.trimmedName, foodKey: draft.foodKey, basis: draft.basis, facts: draft.facts,
            servings: draft.servings, portion: draft.portion)
    }

    func apply(_ draft: EntryDraft) {
        day = draft.day
        date = draft.day.date(withTimeOf: draft.time)
        meal = draft.meal
        name = draft.trimmedName
        foodKey = draft.foodKey
        basis = draft.basis
        basisFacts = draft.facts
        servings = draft.servings
        portion = draft.portion
    }
}

/// Nothing can be recorded for a day that has not started.
struct FutureDayError: LocalizedError {
    var errorDescription: String? { String.app("This day has not started yet. Choose today or an earlier day.") }
}

extension DayKey {
    /// Every function that records something for a day calls this first, with the date of that
    /// moment, so no screen can get around it.
    func requireStarted(today: DayKey) throws {
        guard isLoggable(today: today) else { throw FutureDayError() }
    }
}

extension ModelContext {
    /// Saves pending changes, or rolls them back so the screen never shows unsaved data.
    func saveOrRollback() throws {
        do { try save() } catch {
            rollback()
            throw error
        }
    }

    /// Adds a confirmed draft to the diary and remembers the portion for next time.
    func log(_ draft: EntryDraft, today: DayKey = .today()) throws { try log([draft], today: today) }

    /// Adds several entries at once: all of them or, after an error, none.
    func log(_ drafts: [EntryDraft], today: DayKey = .today()) throws {
        for draft in drafts { try draft.day.requireStarted(today: today) }
        for draft in drafts {
            insert(DiaryEntry(draft: draft))
            guard let key = draft.foodKey else { continue }
            let usage = try usage(for: key)
            usage.useCount += 1
            usage.lastUsedAt = .now
            usage.lastQuantity = draft.portion.quantity
            usage.lastUnitLabel = draft.portion.unit.label
        }
        try saveOrRollback()
    }

    /// Applies an edit. An entry that is already on a later day may stay there, but not move to one.
    func update(_ entry: DiaryEntry, with draft: EntryDraft, today: DayKey = .today()) throws {
        if draft.day != entry.day { try draft.day.requireStarted(today: today) }
        entry.apply(draft)
        try saveOrRollback()
    }

    /// Repeats entries on another day, at the same time of day. Does not save.
    func copy(_ entries: [DiaryEntry], to day: DayKey, today: DayKey = .today()) throws {
        try day.requireStarted(today: today)
        for entry in entries {
            var draft = EntryDraft(entry: entry)
            draft.day = day
            insert(DiaryEntry(draft: draft))
        }
    }

    /// Adds or removes water. A day never goes below zero.
    func addWater(_ milliliters: Double, on day: DayKey, today: DayKey = .today()) throws {
        try day.requireStarted(today: today)
        let key = day.rawValue
        let existing = try fetch(FetchDescriptor<WaterDay>(predicate: #Predicate { $0.dayKey == key })).first
        let total = max(0, (existing?.milliliters ?? 0) + milliliters)
        if let existing {
            if total == 0 { delete(existing) } else { existing.milliliters = total }
        } else if total > 0 {
            insert(WaterDay(day: day, milliliters: total))
        }
        try saveOrRollback()
    }

    /// Existing usage record for a food, or a new one.
    func usage(for key: String) throws -> FoodUsage {
        let existing = try fetch(FetchDescriptor<FoodUsage>(predicate: #Predicate { $0.foodKey == key }))
        if let usage = existing.first { return usage }
        let usage = FoodUsage(foodKey: key)
        insert(usage)
        return usage
    }
}
