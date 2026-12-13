import Foundation
import Testing
@testable import NuviaCore

@Suite struct NutritionTests {
    let rice = NutritionFacts(calories: 130, protein: 2.7, carbs: 28, fat: 0.3)

    @Test func scalesPer100gByGrams() {
        let result = Portion(quantity: 250, unit: .gram).facts(for: rice, basis: .per100g)
        #expect(abs(result.calories - 325) < 1e-9)
        #expect(abs(result.protein - 6.75) < 1e-9)
        #expect(abs(result.carbs - 70) < 1e-9)
        #expect(abs(result.fat - 0.75) < 1e-9)
    }

    @Test func scalesNamedServing() {
        let bowl = PortionUnit(label: "bowl", amount: 180)
        let result = Portion(quantity: 1.5, unit: bowl).facts(for: rice, basis: .per100g)
        #expect(abs(result.calories - 351) < 1e-9)
    }

    @Test func perServingBasisIgnoresWeight() {
        let result = Portion(quantity: 2, unit: .serving).facts(for: rice, basis: .perServing)
        #expect(result.calories == 260)
    }

    @Test func ouncesMatchGrams() {
        let ounces = Portion(quantity: 1, unit: .ounce).facts(for: rice, basis: .per100g)
        let grams = Portion(quantity: 28.349523125, unit: .gram).facts(for: rice, basis: .per100g)
        #expect(ounces == grams)
    }

    @Test func convertingUnitsKeepsTheAmount() {
        let bowl = PortionUnit(label: "bowl", amount: 250)
        let converted = Portion(quantity: 2, unit: bowl).converted(to: .gram)
        #expect(converted.quantity == 500)
        #expect(converted.converted(to: bowl).quantity == 2)
    }

    @Test func totalsAdd() {
        #expect([rice, rice, rice].total().carbs == 84)
        #expect([NutritionFacts]().total() == .zero)
    }

    @Test func unknownFibreIsNotZero() {
        let oats = NutritionFacts(calories: 370, protein: 13, carbs: 58, fat: 7, fiber: 10)
        #expect((rice + rice).fiber == nil)
        #expect((rice + oats).fiber == 10)
        #expect(oats.scaled(by: 0.5).fiber == 5)
        #expect(oats.caloriesFromMacros == 13 * 4 + 58 * 4 + 7 * 9 + 20)
        #expect(!NutritionFacts(calories: 1, protein: 0, carbs: 0, fat: 0, fiber: -1).isValid)
    }

    @Test func flagsOnlyClearInconsistency() {
        #expect(!rice.looksInconsistent)
        #expect(NutritionFacts(calories: 50, protein: 20, carbs: 50, fat: 10).looksInconsistent)
        #expect(!NutritionFacts(calories: 90, protein: 0, carbs: 0, fat: 0).looksInconsistent)
    }

    @Test func rejectsInvalidNumbers() {
        #expect(!NutritionFacts(calories: -1, protein: 0, carbs: 0, fat: 0).isValid)
        #expect(!NutritionFacts(calories: .nan, protein: 0, carbs: 0, fat: 0).isValid)
    }

    @Test func goalProgressHandlesZeroAndOverflow() {
        #expect(GoalProgress(consumed: 10, target: 0).fraction == 0)
        #expect(!GoalProgress(consumed: 10, target: 0).isOver)
        #expect(GoalProgress(consumed: 2100, target: 2000).isOver)
        #expect(!GoalProgress(consumed: 2000.4, target: 2000).isOver)
    }

    @Test func weightRoundTrips() {
        #expect(abs(WeightUnit.pounds.fromKilograms(80) - 176.3698) < 0.001)
        let back = WeightUnit.pounds.toKilograms(WeightUnit.pounds.fromKilograms(80))
        #expect(abs(back - 80) < 1e-9)
    }

    @Test func suggestsMealByHour() {
        #expect(Meal.suggested(forHour: 8) == .breakfast)
        #expect(Meal.suggested(forHour: 12) == .lunch)
        #expect(Meal.suggested(forHour: 16) == .snacks)
        #expect(Meal.suggested(forHour: 19) == .dinner)
        #expect(Meal.suggested(forHour: 1) == .snacks)
    }
}
