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
        let values = HabitValues(days: [], water: 1_500, waterGoal: 2_000, protein: 130, proteinGoal: 120)
        let water = Habit(name: "Water", symbol: "drop", source: .water, sortIndex: 0)
        let protein = Habit(name: "Protein", symbol: "fish", source: .protein, sortIndex: 1)
        #expect(values.progress(of: water, on: day).fraction == 0.75)
        #expect(values.progress(of: protein, on: day).isDone)
        #expect(!water.isCheck && Habit(name: "Gym", symbol: "star", sortIndex: 2).isCheck)
    }
}
