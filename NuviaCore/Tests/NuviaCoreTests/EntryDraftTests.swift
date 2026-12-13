import Foundation
import Testing
@testable import NuviaCore

@Suite struct EntryDraftTests {
    let soup = FoodItem(
        id: "builtin:soup", source: .builtIn, name: "Soup", basis: .per100g,
        facts: NutritionFacts(calories: 60, protein: 3, carbs: 9, fat: 1.5),
        servings: [PortionUnit(label: "bowl", amount: 250)])
    let day = DayKey(rawValue: 20_261_213)

    @Test func startsWithOneServing() {
        let draft = EntryDraft(item: soup, meal: .lunch, day: day)
        #expect(draft.portion.unit.label == "bowl")
        #expect(draft.total.calories == 150)
        #expect(draft.units.map(\.label) == ["bowl", "g", "oz"])
    }

    @Test func reusesLastPortionOnlyIfTheUnitStillExists() {
        let grams = EntryDraft(item: soup, lastQuantity: 320, lastUnit: "g", meal: .lunch, day: day)
        #expect(grams.portion == Portion(quantity: 320, unit: .gram))
        let gone = EntryDraft(item: soup, lastQuantity: 3, lastUnit: "cup", meal: .lunch, day: day)
        #expect(gone.portion == soup.defaultPortion)
    }

    @Test func switchingUnits() {
        var draft = EntryDraft(item: soup, meal: .lunch, day: day)
        draft.setUnit(.gram)
        #expect(draft.portion == Portion(quantity: 250, unit: .gram))
        draft.portion.quantity = 120
        draft.setUnit(soup.servings[0])
        #expect(draft.portion.quantity == 1)
    }

    @Test func switchingBasisResetsTheAmount() {
        var draft = EntryDraft(meal: .lunch, day: day)
        draft.setBasis(.per100g)
        #expect(draft.portion == Portion(quantity: 100, unit: .gram))
    }

    @Test func stepsSnapAndStayPositive() {
        var draft = EntryDraft(item: soup, lastQuantity: 125, lastUnit: "g", meal: .lunch, day: day)
        draft.step(up: true)
        #expect(draft.portion.quantity == 130)
        draft.step(up: true)
        #expect(draft.portion.quantity == 140)
        draft.portion.quantity = 125
        draft.step(up: false)
        #expect(draft.portion.quantity == 120)
        draft.portion.quantity = 5
        draft.step(up: false)
        #expect(draft.portion.quantity == 5)
    }

    @Test func validation() {
        var draft = EntryDraft(item: soup, meal: .lunch, day: day)
        #expect(draft.isValid)
        draft.portion.quantity = 0
        #expect(!draft.isValid)
        draft.portion.quantity = 1
        draft.name = "  "
        #expect(!draft.isValid)
    }

    @Test func keepsAnUnknownStoredUnit() {
        var draft = EntryDraft(item: soup, meal: .lunch, day: day)
        draft.portion.unit = PortionUnit(label: "old cup", amount: 200)
        #expect(draft.units.first?.label == "old cup")
    }
}
