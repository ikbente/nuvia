import Foundation
import NuviaCore
import SwiftData
import Testing
@testable import Nuvia

/// Saved meals, meal prep and habits.
@MainActor
@Suite struct CollectionTests {
    let day = DayKey(rawValue: 20_261_213)

    private func food(_ id: String) throws -> FoodItem { try #require(FoodLibrary.food(id: "builtin:\(id)")).item }

    private func breakfast() throws -> MealDraft {
        let items = [EntryDraft.ingredient(try food("porridge"), grams: 280), .ingredient(try food("banana"), grams: 118)]
        return MealDraft(name: " Breakfast ", meal: .breakfast, items: items.map { .init(food: $0) })
    }

    @Test func aMealKeepsItsNutrition() throws {
        let context = ModelContext(try Store.inMemory())
        let draft = try breakfast()
        #expect(draft.isValid && !MealDraft(name: "Empty").isValid)
        let meal = try context.save(draft, to: nil)
        #expect(meal.name == "Breakfast" && meal.meal == .breakfast)
        #expect(meal.sortedItems.map(\.name) == draft.items.map(\.food.name))
        #expect(meal.facts == draft.facts)

        var edited = MealDraft(meal)
        edited.items.removeFirst()
        edited.meal = nil
        try context.save(edited, to: meal)
        #expect(meal.items.count == 1 && meal.meal == nil)
        #expect(try context.fetchCount(FetchDescriptor<SavedMealItem>()) == 1, "Replaced items are deleted")
        context.delete(meal)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<SavedMealItem>()) == 0)
    }

    @Test func loggingAMealAddsEveryFoodScaled() throws {
        let context = ModelContext(try Store.inMemory())
        let draft = try breakfast()
        let entries = draft.items.map(\.food).entries(meal: .lunch, day: day, factor: 1.5)
        try context.log(entries, today: day)
        let logged = try context.fetch(FetchDescriptor<DiaryEntry>())
        #expect(logged.count == 2)
        #expect(logged.allSatisfy { $0.meal == .lunch && $0.day == day })
        #expect(abs(logged.map(\.facts).total().calories - draft.facts.calories * 1.5) < 0.001)
        #expect(try context.fetchCount(FetchDescriptor<FoodUsage>()) == 2)
    }

    @Test func aMealFromTheDiaryCopiesItsEntries() throws {
        let context = ModelContext(try Store.inMemory())
        try context.log(EntryDraft(item: food("menemen"), meal: .breakfast, day: day), today: day)
        let entries = try context.fetch(FetchDescriptor<DiaryEntry>())
        let draft = MealDraft(entries: entries, meal: .breakfast)
        #expect(draft.facts == entries.map(\.facts).total())
        #expect(draft.items.first?.food.foodKey == "builtin:menemen")
        #expect(!draft.isValid, "It still needs a name")
    }

    @Test func prepKeepsCountOfPortions() throws {
        let context = ModelContext(try Store.inMemory())
        let dish = try #require(FoodLibrary.food(id: "builtin:kuru-fasulye"))
        let recipe = try context.save(RecipeDraft(dish: dish), to: nil)
        #expect(recipe.portionsLeft == nil && recipe.isMealPrep == false)
        try context.markPrepared(recipe, on: day, today: day)
        #expect(recipe.isMealPrep == true && recipe.preparedDay == day && recipe.portionsLeft == recipe.servings)

        try context.logPrepared(recipe, meal: .dinner, day: day, today: day)
        #expect(recipe.portionsLeft == recipe.servings - 1)
        let entry = try #require(try context.fetch(FetchDescriptor<DiaryEntry>()).first)
        #expect(abs(entry.facts.calories - recipe.nutrition.perServing.calories) < 0.001)
        try context.logPrepared(recipe, servings: 100, meal: .dinner, day: day, today: day)
        #expect(recipe.portionsLeft == 0, "Never below zero")

        // Editing keeps the count, leaving meal prep clears it.
        var draft = RecipeDraft(recipe: recipe)
        #expect(draft.isMealPrep)
        draft.name = "Beans"
        try context.save(draft, to: recipe)
        #expect(recipe.portionsLeft == 0 && recipe.preparedDay == day)
        draft.isMealPrep = false
        try context.save(draft, to: recipe)
        #expect(recipe.portionsLeft == nil && recipe.preparedDay == nil)
    }

    @Test func habitsStartFreshEveryDay() throws {
        let context = ModelContext(try Store.inMemory())
        let walk = Habit(name: "Walk", symbol: "figure.walk", target: 30, unit: "min", step: 10, sortIndex: 0)
        context.insert(walk)
        let yesterday = day.adding(days: -1)
        try context.setHabit(walk, to: 10, on: yesterday, today: yesterday)
        try context.setHabit(walk, to: 30, on: yesterday, today: yesterday)
        func progress(_ day: DayKey) throws -> HabitProgress {
            try HabitValues(context: context, day: day).progress(of: walk, on: day)
        }
        #expect(try progress(yesterday).isDone)
        #expect(try progress(day) == HabitProgress(value: 0, target: 30))

        // A new target counts from today and leaves finished days alone.
        walk.target = 60
        #expect(try progress(yesterday).isDone)
        try context.setHabit(walk, to: 30, on: day, today: day)
        #expect(try progress(day).fraction == 0.5)
        try context.setHabit(walk, to: 35, on: yesterday, today: day)
        #expect(try progress(yesterday) == HabitProgress(value: 35, target: 30))

        try context.setHabit(walk, to: 0, on: day, today: day)
        #expect(try context.fetchCount(FetchDescriptor<HabitDay>()) == 1)
        try context.deleteHabit(walk)
        #expect(try context.fetchCount(FetchDescriptor<HabitDay>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<Habit>()) == 0)
    }

    @Test func waterAndProteinAreReadFromTheDiary() throws {
        let values = HabitValues(days: [], water: 1_500, protein: 130, proteinGoal: 120)
        let water = Habit(name: "Water", symbol: "drop", target: 2_000, unit: "ml", step: 250, source: .water, sortIndex: 0)
        let glasses = Habit(name: "Glasses", symbol: "drop", target: 8, unit: "glasses", source: .water, sortIndex: 3)
        #expect(values.progress(of: glasses, on: day) == HabitProgress(value: 6, target: 8))
        let protein = Habit(name: "Protein", symbol: "fish", source: .protein, sortIndex: 1)
        #expect(values.progress(of: water, on: day).fraction == 0.75)
        #expect(values.progress(of: protein, on: day).isDone)
        #expect(!water.isCheck && Habit(name: "Gym", symbol: "star", sortIndex: 2).isCheck)
    }
}

/// Water had its own settings until 1.2. Nothing recorded may get lost on the way to a habit.
@MainActor
@Suite struct WaterConversionTests {
    let day = DayKey(rawValue: 20_261_213)

    func make(_ settings: [String: Any] = [:]) throws -> (ModelContext, UserDefaults) {
        let url = URL.temporaryDirectory.appending(path: "\(UUID()).store")
        let context = ModelContext(
            try Store.container(ModelConfiguration(schema: Store.schema, url: url, cloudKitDatabase: .none)))
        let defaults = try #require(UserDefaults(suiteName: "water-\(UUID())"))
        for (key, value) in settings { defaults.set(value, forKey: key) }
        return (context, defaults)
    }

    func habits(_ context: ModelContext) throws -> [Habit] {
        try context.fetch(FetchDescriptor<Habit>(sortBy: [SortDescriptor(\.sortIndex)]))
    }

    @Test func existingHabitTakesTheSettings() throws {
        let (context, defaults) = try make([WaterSettings.goal: 2_500.0, WaterSettings.serving: 300.0])
        let old = Habit(name: "My water", symbol: "drop", source: .water, reminder: 600, sortIndex: 0)
        context.insert(old)
        try context.setWater(1_250, on: day, today: day)
        try WaterSettings.convert(in: context, defaults: defaults)
        #expect(try habits(context).count == 1)
        #expect(old.name == "My water" && old.reminder == 600)
        #expect(old.target == 2_500 && old.unit == "ml" && old.step == 300)
        #expect(try HabitValues(context: context, day: day).progress(of: old, on: day).fraction == 0.5)
        #expect(defaults.object(forKey: WaterSettings.goal) == nil)

        // Again, with the settings gone.
        try WaterSettings.convert(in: context, defaults: defaults)
        #expect(old.target == 2_500 && old.step == 300)
    }

    @Test func trackedWaterBecomesAHabit() throws {
        let (context, defaults) = try make([WaterSettings.isShown: true, SettingsKey.showsHabits: false])
        context.insert(Habit(name: "Walk", symbol: "figure.walk", target: 30, unit: "min", step: 10, sortIndex: 4))
        try context.setWater(750, on: day.adding(days: -9), today: day)
        try context.setWater(2_000, on: day, today: day)
        try WaterSettings.convert(in: context, defaults: defaults)
        try WaterSettings.convert(in: context, defaults: defaults)
        let water = try #require(try habits(context).last)
        #expect(try habits(context).count == 2 && water.source == .water && water.sortIndex == 5)
        #expect(water.target == 2_000 && water.step == 250)
        #expect(DayKey(water.createdAt) == day.adding(days: -9), "Earlier days show it too")
        #expect(try context.fetch(FetchDescriptor<WaterDay>()).map(\.milliliters).sorted() == [750, 2_000])
        #expect(defaults.bool(forKey: SettingsKey.showsHabits), "Water was visible before, so it still is")
    }

    @Test func unusedWaterCreatesNothing() throws {
        let (context, defaults) = try make()
        try WaterSettings.convert(in: context, defaults: defaults)
        #expect(try habits(context).isEmpty)
        // Recorded once, then switched off: kept, but no habit appears unasked.
        try context.setWater(500, on: day, today: day)
        try WaterSettings.convert(in: context, defaults: defaults)
        #expect(try habits(context).isEmpty)
        #expect(try context.fetchCount(FetchDescriptor<WaterDay>()) == 1)
    }

    @Test func recordsInTheUnitOfTheHabit() throws {
        let (context, _) = try make()
        let water = Habit(name: "Water", symbol: "drop", target: 8, unit: "glasses", step: 1, source: .water, sortIndex: 0)
        context.insert(water)
        try context.record(3, for: water, on: day, today: day)
        #expect(try context.fetch(FetchDescriptor<WaterDay>()).first?.milliliters == 750)
        #expect(try context.fetchCount(FetchDescriptor<HabitDay>()) == 0, "Never stored twice")
        #expect(throws: FutureDayError.self) { try context.record(1, for: water, on: day.adding(days: 1), today: day) }
        try context.deleteHabit(water)
        #expect(try context.fetchCount(FetchDescriptor<WaterDay>()) == 1, "The history outlives the habit")
    }

    /// 1.1 had water but no habits.
    @Test func restoringAnOldBackupKeepsWaterVisible() throws {
        let (context, _) = try make()
        var backup = Backup(exportedAt: .now)
        backup.water = [.init(day: day, milliliters: 1_000)]
        try context.restore(backup, safetyCopy: .temporaryDirectory.appending(path: "\(UUID()).json"))
        let water = try #require(try habits(context).first)
        #expect(water.source == .water && DayKey(water.createdAt) == day)
        #expect(try HabitValues(context: context, day: day).progress(of: water, on: day).fraction == 0.5)

        // A backup from 1.2 does not know the target, so the one in use stays.
        water.target = 3
        water.unit = "L"
        water.step = 0.5
        try context.save()
        backup.habits = [
            .init(id: UUID(), name: "Water", symbol: "drop", target: 1, unit: "", step: 1, source: .water, reminder: nil, createdAt: .now)
        ]
        try context.restore(backup, safetyCopy: .temporaryDirectory.appending(path: "\(UUID()).json"))
        let restored = try #require(try habits(context).first)
        #expect(restored.target == 3_000 && restored.unit == "ml" && restored.step == 500)
    }
}
