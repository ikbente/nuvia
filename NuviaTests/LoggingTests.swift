import Foundation
import NuviaCore
import SwiftData
import Testing
@testable import Nuvia

@MainActor
@Suite struct LoggingTests {
    let day = DayKey(rawValue: 20_261_213)

    @Test func loggingRemembersThePortion() throws {
        let context = ModelContext(try Store.inMemory())
        let item = try #require(FoodLibrary.food(id: "builtin:cacik")).item
        var draft = EntryDraft(item: item, meal: .dinner, day: day)
        draft.setUnit(.gram)
        draft.portion.quantity = 320
        try context.log(draft)
        try context.log(draft)

        #expect(try context.fetchCount(FetchDescriptor<DiaryEntry>()) == 2)
        let usages = try context.fetch(FetchDescriptor<FoodUsage>())
        #expect(usages.count == 1)
        #expect(usages.first?.useCount == 2)
        let next = EntryDraft(item: item, usage: usages.first, meal: .lunch, day: day)
        #expect(next.portion == Portion(quantity: 320, unit: .gram))
    }

    @Test func editingAnEntryRoundTrips() throws {
        let context = ModelContext(try Store.inMemory())
        let item = try #require(FoodLibrary.food(id: "builtin:lahmacun")).item
        try context.log(EntryDraft(item: item, meal: .lunch, day: day))
        let entry = try #require(try context.fetch(FetchDescriptor<DiaryEntry>()).first)
        var draft = EntryDraft(entry: entry)
        draft.portion.quantity = 2
        draft.meal = .dinner
        draft.day = day.adding(days: -1)
        entry.apply(draft)
        try context.save()
        #expect(entry.facts.calories == item.facts.calories * 2.6)
        #expect(entry.meal == .dinner)
        #expect(DayKey(entry.date) == entry.day)
        #expect(entry.dayKey == 20_261_212)
    }

    @Test func catalogFindsUserFoodsAndLibrary() throws {
        let catalog = FoodCatalog()
        let food = Food(name: "Annemin böreği", basis: .per100g, facts: .zero)
        catalog.update([food.item])
        #expect(catalog.search("annemin boregi", usage: [:]).first?.id == food.key)
        #expect(catalog.item("builtin:cacik") != nil)
        #expect(catalog.item("custom:missing") == nil)
    }
}
