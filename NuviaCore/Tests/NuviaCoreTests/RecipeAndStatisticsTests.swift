import Foundation
import Testing
@testable import NuviaCore

@Suite struct RecipeNutritionTests {
    let parts = [
        NutritionFacts(calories: 700, protein: 40, carbs: 100, fat: 10),
        NutritionFacts(calories: 300, protein: 0, carbs: 0, fat: 34),
    ]

    @Test func dividesByServingsAndWeight() {
        let recipe = RecipeNutrition(ingredients: parts, servings: 4, totalWeight: 2000)
        #expect(recipe.total.calories == 1000)
        #expect(recipe.perServing.calories == 250)
        #expect(recipe.per100g?.calories == 50)
    }

    @Test func servingAndGramsAgree() throws {
        let item = RecipeNutrition(ingredients: parts, servings: 4, totalWeight: 2000)
            .item(id: "recipe:1", name: "Soup", detail: "")
        #expect(item.basis == .per100g)
        #expect(item.servings.first?.amount == 500)
        let draft = EntryDraft(item: item, meal: .lunch, day: DayKey(rawValue: 20_261_213))
        #expect(abs(draft.total.calories - 250) < 1e-9)
    }

    @Test func worksWithoutWeight() {
        let recipe = RecipeNutrition(ingredients: parts, servings: 4, totalWeight: nil)
        #expect(recipe.per100g == nil)
        let item = recipe.item(id: "recipe:1", name: "Soup", detail: "")
        #expect(item.basis == .perServing)
        #expect(item.facts.calories == 250)
        #expect(RecipeNutrition(ingredients: parts, servings: 0, totalWeight: 0).perServing.calories == 1000)
    }

    @Test func sumsIngredientWeight() {
        let day = DayKey(rawValue: 20_261_213)
        var gram = EntryDraft(name: "a", meal: .lunch, day: day)
        gram.setBasis(.per100g)
        gram.portion.quantity = 250
        #expect([gram, gram].ingredientWeight() == 500)
        #expect([gram, EntryDraft(name: "b", meal: .lunch, day: day)].ingredientWeight() == nil)
        #expect([EntryDraft]().ingredientWeight() == nil)
    }

    /// A dish rebuilt from its listed ingredients must match its bundled values.
    @Test func libraryDishesMatchTheirRecipes() throws {
        for dish in FoodLibrary.foods where dish.kind == .dish {
            let composition = try #require(dish.composition)
            let parts = composition.parts.compactMap { part in
                FoodLibrary.food(id: part.foodID)?.item.facts.scaled(by: part.grams / 100)
            }
            let rebuilt = try #require(
                RecipeNutrition(ingredients: parts, servings: 1, totalWeight: composition.cookedWeight).per100g)
            // Grilled meat loses fat, so those dishes are lower than the sum of their parts.
            #expect(dish.item.facts.calories <= rebuilt.calories + 1, "\(dish.id)")
            #expect(abs(dish.item.facts.protein - rebuilt.protein) < 0.2, "\(dish.id)")
        }
    }
}

@Suite struct StatisticsTests {
    let today = DayKey(rawValue: 20_261_213)

    func facts(_ calories: Double) -> NutritionFacts {
        NutritionFacts(calories: calories, protein: calories / 20, carbs: 0, fat: 0)
    }

    @Test func sumsPerDay() {
        let totals = Statistics.dailyTotals([
            (day: today, facts: facts(500)), (day: today, facts: facts(300)),
            (day: today.adding(days: -1), facts: facts(2000)),
        ])
        #expect(totals[today]?.calories == 800)
        #expect(totals.count == 2)
    }

    @Test func averageSkipsEmptyDaysAndToday() {
        let totals = [
            today: facts(400), today.adding(days: -1): facts(2000), today.adding(days: -5): facts(1800),
        ]
        let result = Statistics.average(totals, today: today)
        #expect(result.facts.calories == 1900)
        #expect(result.days == 2)
    }

    @Test func averageFibreUsesKnownDays() {
        var known = facts(2000)
        known.fiber = 30
        let totals = [today.adding(days: -1): known, today.adding(days: -2): facts(2000)]
        #expect(Statistics.average(totals, today: today).facts.fiber == 30)
    }

    @Test func averageUsesTodayWhenAlone() {
        let result = Statistics.average([today: facts(400)], today: today)
        #expect(result.facts.calories == 400)
        #expect(Statistics.average([:], today: today).days == 0)
    }

    @Test func groupsIntoWeeksAndMonths() {
        // Monday 30 November to Sunday 13 December 2026.
        let days = DayKey.range(from: DayKey(rawValue: 20_261_130), through: today)
        let totals = Dictionary(uniqueKeysWithValues: days.map { ($0, facts(2000)) })
        let weeks = Statistics.points(totals, grouping: .week, today: today, firstWeekday: 2)
        #expect(weeks.map(\.day.rawValue) == [20_261_130, 20_261_207])
        #expect(weeks.map(\.loggedDays) == [7, 6])
        let months = Statistics.points(totals, grouping: .month, today: today, firstWeekday: 2)
        #expect(months.map(\.day.rawValue) == [20_261_101, 20_261_201])
        #expect(months.allSatisfy { $0.average.calories == 2000 })
    }

    @Test func weekStart() {
        #expect(today.startOfWeek(firstWeekday: 1) == today)
        #expect(today.startOfWeek(firstWeekday: 2).rawValue == 20_261_207)
        #expect(DayKey(rawValue: 20_221_230).startOfWeek(firstWeekday: 2).rawValue == 20_221_226)
    }

    @Test func rangeIncludesToday() {
        let start = TrendRange.week.start(endingOn: today)
        #expect(DayKey.range(from: start, through: today).count == 7)
    }
}
