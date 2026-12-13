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

extension ModelContext {
    /// Saves pending changes, or rolls them back so the screen never shows unsaved data.
    func saveOrRollback() throws {
        do { try save() } catch {
            rollback()
            throw error
        }
    }

    /// Adds a confirmed draft to the diary and remembers the portion for next time.
    func log(_ draft: EntryDraft) throws {
        insert(DiaryEntry(draft: draft))
        if let key = draft.foodKey {
            let usage = try usage(for: key)
            usage.useCount += 1
            usage.lastUsedAt = .now
            usage.lastQuantity = draft.portion.quantity
            usage.lastUnitLabel = draft.portion.unit.label
        }
        try saveOrRollback()
    }

    /// Repeats entries on another day, at the same time of day. Does not save.
    func copy(_ entries: [DiaryEntry], to day: DayKey) {
        for entry in entries {
            var draft = EntryDraft(entry: entry)
            draft.day = day
            insert(DiaryEntry(draft: draft))
        }
    }

    /// Adds or removes water. A day never goes below zero.
    func addWater(_ milliliters: Double, on day: DayKey) throws {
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
