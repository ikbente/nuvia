import Foundation
import NuviaCore
import SwiftData

extension ModelContext {
    func makeBackup() throws -> Backup {
        var backup = Backup(exportedAt: .now)
        backup.foods = try fetch(FetchDescriptor<Food>()).map {
            .init(
                id: $0.id, name: $0.name, brand: $0.brand, barcode: $0.barcode,
                isFromOpenFoodFacts: $0.isFromOpenFoodFacts, imageURL: $0.imageURL, basis: $0.basis,
                facts: $0.basisFacts, servings: $0.servings, createdAt: $0.createdAt)
        }
        backup.entries = try fetch(FetchDescriptor<DiaryEntry>(sortBy: [SortDescriptor(\.date)])).map {
            .init(
                id: $0.id, day: $0.day, date: $0.date, meal: $0.meal, food: .init($0))
        }
        backup.recipes = try fetch(FetchDescriptor<Recipe>()).map { recipe in
            .init(
                id: recipe.id, name: recipe.name, notes: recipe.notes, servings: recipe.servings,
                totalWeight: recipe.totalWeight, createdAt: recipe.createdAt,
                ingredients: recipe.sortedIngredients.map(Backup.Portioned.init), isMealPrep: recipe.isMealPrep,
                preparedDay: recipe.preparedDay, portionsLeft: recipe.portionsLeft)
        }
        backup.weights = try fetch(FetchDescriptor<WeightEntry>(sortBy: [SortDescriptor(\.dayKey)])).map {
            .init(id: $0.id, day: $0.day, date: $0.date, kilograms: $0.kilograms)
        }
        backup.goals = try fetch(FetchDescriptor<GoalRecord>(sortBy: [SortDescriptor(\.dayKey)])).map {
            .init(from: DayKey(rawValue: $0.dayKey), goals: $0.goals, isRecommended: $0.isRecommended)
        }
        backup.usages = try fetch(FetchDescriptor<FoodUsage>()).map {
            .init(
                foodKey: $0.foodKey, isFavorite: $0.isFavorite, useCount: $0.useCount, lastUsedAt: $0.lastUsedAt,
                lastQuantity: $0.lastQuantity, lastUnitLabel: $0.lastUnitLabel)
        }
        backup.profile = try profile()?.body
        backup.photos = try fetch(FetchDescriptor<FoodPhoto>(sortBy: [SortDescriptor(\.foodKey)])).map {
            .init(foodKey: $0.foodKey, data: $0.data)
        }
        backup.water = try fetch(FetchDescriptor<WaterDay>(sortBy: [SortDescriptor(\.dayKey)])).map {
            .init(day: DayKey(rawValue: $0.dayKey), milliliters: $0.milliliters)
        }
        backup.meals = try fetch(FetchDescriptor<SavedMeal>(sortBy: [SortDescriptor(\.createdAt)])).map {
            .init(
                id: $0.id, name: $0.name, meal: $0.meal, createdAt: $0.createdAt,
                items: $0.sortedItems.map(Backup.Portioned.init))
        }
        backup.habits = try fetch(FetchDescriptor<Habit>(sortBy: [SortDescriptor(\.sortIndex)])).map {
            .init(
                id: $0.id, name: $0.name, symbol: $0.symbol, target: $0.target, unit: $0.unit, step: $0.step,
                source: $0.source, reminder: $0.reminder, createdAt: $0.createdAt)
        }
        let known = Set(backup.habits.map(\.id))
        backup.habitDays = try fetch(FetchDescriptor<HabitDay>(sortBy: [SortDescriptor(\.key)]))
            .filter { known.contains($0.habitID) }
            .map { .init(habit: $0.habitID, day: $0.day, value: $0.value, target: $0.target) }
        return backup
    }

    /// Replaces all data with the backup. The current data is written to `Store.safetyCopy`
    /// first, so a failure part-way can always be undone.
    func restore(_ backup: Backup, safetyCopy: URL = Store.safetyCopy) throws {
        try FileManager.default.createDirectory(
            at: safetyCopy.deletingLastPathComponent(), withIntermediateDirectories: true)
        let current = try makeBackup()
        // Nothing to keep, so an earlier copy stays.
        if !current.isEmpty { try current.encoded().write(to: safetyCopy, options: .atomic) }
        let water = current.habits.first { $0.source == .water }
        do {
            try replaceEverything(with: backup)
        } catch {
            rollback()
            try? replaceEverything(with: current)
            throw error
        }
        // Backups from before 1.3 do not contain the target of a water habit, so the one in use
        // stays. The data itself is complete at this point: a failure here must not undo it.
        let unit = water.flatMap { WaterUnit(rawValue: $0.unit) }
        try? WaterSettings.convert(
            in: self, adoptsRecords: backup.habits.isEmpty,
            standard: unit.map { ($0.toMilliliters(water?.target ?? 1), $0.toMilliliters(water?.step ?? 1)) } ?? (2_000, 250))
    }

    func deleteAllData() throws {
        try deleteEverything()
        try saveOrRollback()
    }

    /// Two saves, because deleting and inserting the same unique id in one is ambiguous.
    private func replaceEverything(with backup: Backup) throws {
        try deleteEverything()
        try save()
        insertContents(of: backup)
        try save()
    }

    private func deleteEverything() throws {
        for model in try fetch(FetchDescriptor<Recipe>()) { delete(model) }
        for model in try fetch(FetchDescriptor<DiaryEntry>()) { delete(model) }
        for model in try fetch(FetchDescriptor<Food>()) { delete(model) }
        for model in try fetch(FetchDescriptor<WeightEntry>()) { delete(model) }
        for model in try fetch(FetchDescriptor<GoalRecord>()) { delete(model) }
        for model in try fetch(FetchDescriptor<FoodUsage>()) { delete(model) }
        for model in try fetch(FetchDescriptor<Profile>()) { delete(model) }
        for model in try fetch(FetchDescriptor<FoodPhoto>()) { delete(model) }
        for model in try fetch(FetchDescriptor<WaterDay>()) { delete(model) }
        for model in try fetch(FetchDescriptor<SavedMeal>()) { delete(model) }
        for model in try fetch(FetchDescriptor<Habit>()) { delete(model) }
        for model in try fetch(FetchDescriptor<HabitDay>()) { delete(model) }
    }

    private func insertContents(of backup: Backup) {
        for food in backup.foods {
            insert(
                Food(
                    id: food.id, name: food.name, brand: food.brand, barcode: food.barcode,
                    isFromOpenFoodFacts: food.isFromOpenFoodFacts, imageURL: food.imageURL, basis: food.basis,
                    facts: food.facts, servings: food.servings, createdAt: food.createdAt))
        }
        for entry in backup.entries {
            insert(
                DiaryEntry(
                    id: entry.id, day: entry.day, date: entry.date, meal: entry.meal, name: entry.food.name,
                    foodKey: entry.food.foodKey, basis: entry.food.basis, facts: entry.food.facts,
                    servings: entry.food.servings, portion: entry.food.portion))
        }
        for saved in backup.recipes {
            let recipe = Recipe(
                id: saved.id, name: saved.name, notes: saved.notes, servings: saved.servings,
                totalWeight: saved.totalWeight, createdAt: saved.createdAt)
            recipe.isMealPrep = saved.isMealPrep
            recipe.preparedDay = saved.preparedDay
            recipe.portionsLeft = saved.portionsLeft
            insert(recipe)
            recipe.ingredients = saved.ingredients.enumerated().map { index, food in
                RecipeIngredient(
                    sortIndex: index, name: food.name, foodKey: food.foodKey, basis: food.basis,
                    facts: food.facts, servings: food.servings, portion: food.portion)
            }
        }
        for saved in backup.meals {
            let meal = SavedMeal(id: saved.id, name: saved.name, meal: saved.meal, createdAt: saved.createdAt)
            insert(meal)
            meal.items = saved.items.enumerated().map { index, food in
                SavedMealItem(
                    sortIndex: index, name: food.name, foodKey: food.foodKey, basis: food.basis,
                    facts: food.facts, servings: food.servings, portion: food.portion)
            }
        }
        for (index, habit) in backup.habits.enumerated() {
            insert(
                Habit(
                    id: habit.id, name: habit.name, symbol: habit.symbol, target: habit.target, unit: habit.unit,
                    step: habit.step, source: habit.source, reminder: habit.reminder, sortIndex: index,
                    createdAt: habit.createdAt))
        }
        for done in backup.habitDays {
            insert(HabitDay(habitID: done.habit, day: done.day, value: done.value, target: done.target))
        }
        for weight in backup.weights {
            insert(WeightEntry(id: weight.id, day: weight.day, date: weight.date, kilograms: weight.kilograms))
        }
        for goal in backup.goals {
            insert(GoalRecord(day: goal.from, goals: goal.goals, isRecommended: goal.isRecommended ?? false))
        }
        if let profile = backup.profile { insert(Profile(profile)) }
        for photo in backup.photos { insert(FoodPhoto(foodKey: photo.foodKey, data: photo.data)) }
        for water in backup.water { insert(WaterDay(day: water.day, milliliters: water.milliliters)) }
        for saved in backup.usages {
            let usage = FoodUsage(foodKey: saved.foodKey)
            usage.isFavorite = saved.isFavorite
            usage.useCount = saved.useCount
            usage.lastUsedAt = saved.lastUsedAt
            usage.lastQuantity = saved.lastQuantity
            usage.lastUnitLabel = saved.lastUnitLabel
            insert(usage)
        }
    }
}

extension Backup.Portioned {
    init(_ stored: some PortionStoring & NamedFood) {
        self.init(
            name: stored.name, foodKey: stored.foodKey, basis: stored.basis, facts: stored.basisFacts,
            servings: stored.servings, portion: stored.portion)
    }
}

extension Store {
    /// Data as it was before the last restore.
    static let safetyCopy = directory.appending(path: "before-restore.json")
}
