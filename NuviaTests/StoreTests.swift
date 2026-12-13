import Foundation
import NuviaCore
import SwiftData
import Testing
@testable import Nuvia

@MainActor
@Suite struct StoreTests {
    let soup = NutritionFacts(calories: 60, protein: 3, carbs: 9, fat: 1.5)

    func makeEntry(day: Int = 20_261_213) -> DiaryEntry {
        DiaryEntry(
            day: DayKey(rawValue: day), date: .now, meal: .lunch, name: "Soup", foodKey: "custom:x",
            basis: .per100g, facts: soup, servings: [PortionUnit(label: "bowl", amount: 250)],
            portion: Portion(quantity: 1, unit: PortionUnit(label: "bowl", amount: 250)))
    }

    @Test func dataSurvivesReopeningTheStore() throws {
        let url = URL.temporaryDirectory.appending(path: "\(UUID()).store")
        func open() throws -> ModelContainer {
            try Store.container(ModelConfiguration(schema: Store.schema, url: url, cloudKitDatabase: .none))
        }
        do {
            let context = ModelContext(try open())
            context.insert(makeEntry())
            try context.save()
        }
        let reopened = try ModelContext(open()).fetch(FetchDescriptor<DiaryEntry>())
        #expect(reopened.count == 1)
        #expect(reopened.first?.facts.calories == 150)
        #expect(reopened.first?.servings.first?.label == "bowl")
    }

    @Test func changingThePortionRecalculates() throws {
        let entry = makeEntry()
        entry.portion = Portion(quantity: 100, unit: .gram)
        #expect(entry.facts.calories == 60)
        entry.portion.quantity = 50
        #expect(entry.facts.calories == 30)
    }

    @Test func editingAFoodLeavesTheDiaryAlone() throws {
        let context = ModelContext(try Store.inMemory())
        let food = Food(name: "Soup", basis: .per100g, facts: soup)
        let entry = makeEntry()
        context.insert(food)
        context.insert(entry)
        food.basisFacts = soup.scaled(by: 2)
        try context.save()
        #expect(entry.facts.calories == 150)
    }

    @Test func goalsApplyFromTheirDay() throws {
        let context = ModelContext(try Store.inMemory())
        #expect([GoalRecord]().goals(on: .today()) == .reference)
        var goals = DailyGoals.reference
        goals.calories = 2200
        try context.setGoals(goals, from: DayKey(rawValue: 20_261_201))
        goals.calories = 1900
        try context.setGoals(goals, from: DayKey(rawValue: 20_261_210))
        goals.calories = 1950
        try context.setGoals(goals, from: DayKey(rawValue: 20_261_210))

        let records = try context.fetch(FetchDescriptor<GoalRecord>())
        #expect(records.count == 2)
        #expect(records.goals(on: DayKey(rawValue: 20_261_101)).calories == 2000)
        #expect(records.goals(on: DayKey(rawValue: 20_261_209)).calories == 2200)
        #expect(records.goals(on: DayKey(rawValue: 20_261_213)).calories == 1950)
    }

    @Test func deletingARecipeDeletesItsIngredients() throws {
        let context = ModelContext(try Store.inMemory())
        let recipe = Recipe(name: "Soup", servings: 4)
        context.insert(recipe)
        recipe.ingredients.append(
            RecipeIngredient(
                sortIndex: 0, name: "Lentils", foodKey: nil, basis: .per100g, facts: soup,
                servings: [], portion: Portion(quantity: 200, unit: .gram)))
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<RecipeIngredient>()) == 1)
        context.delete(recipe)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<RecipeIngredient>()) == 0)
    }
}
