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

    @Test func catalogFindsUserFoodsAndLibrary() async throws {
        let catalog = FoodCatalog()
        let food = Food(name: "Annemin böreği", basis: .per100g, facts: .zero)
        catalog.update([food.item])
        #expect(catalog.search("annemin boregi", usage: [:]).first?.id == food.key)
        #expect(catalog.item("builtin:cacik") != nil)
        #expect(catalog.item("custom:missing") == nil)

        await catalog.loadLibrary()
        let nutella = try #require(catalog.search("nutela", usage: [:]).first)
        #expect(nutella.source == .product)
        // Once kept, the user's own copy takes its place.
        let product = try #require(ProductLibrary.product(id: nutella.id, in: L10n.language))
        let kept = Food(name: "Nutella", barcode: product.barcode, basis: .per100g, facts: product.facts)
        catalog.updateProducts([kept])
        #expect(catalog.picture(kept.key) == product.imageURL.map(FoodPicture.product))
        #expect(!catalog.search("nutella", usage: [:]).contains { $0.id == nutella.id })
    }

    @Test func keepsAProductOnce() throws {
        let context = ModelContext(try Store.inMemory())
        let product = try #require(ProductLibrary.product(barcode: "8000500082379", in: .english))
        let first = try context.keep(product)
        first.name = "My spread"
        #expect(try context.keep(product).id == first.id)
        #expect(first.name == "My spread", "corrections are not overwritten")
        #expect(first.imageURL != nil)
        #expect(first.isFromOpenFoodFacts)
    }

    @Test func copyingAMealKeepsAmountsAndTime() throws {
        let context = ModelContext(try Store.inMemory())
        let item = try #require(FoodLibrary.food(id: "builtin:menemen")).item
        try context.log(EntryDraft(item: item, meal: .breakfast, day: day.adding(days: -1)))
        let before = try context.fetch(FetchDescriptor<DiaryEntry>())
        context.copy(before, to: day)
        try context.save()
        let key = day.rawValue
        let copies = try context.fetch(FetchDescriptor<DiaryEntry>(predicate: #Predicate { $0.dayKey == key }))
        #expect(copies.count == 1)
        #expect(copies.first?.facts == before.first?.facts)
        #expect(copies.first?.meal == .breakfast)
        #expect(copies.first.map { DayKey($0.date) } == day)
        #expect(copies.first?.id != before.first?.id)
        #expect(before.first?.day == day.adding(days: -1), "the original stays")
    }

    @Test func waterAddsUpAndNeverGoesBelowZero() throws {
        let context = ModelContext(try Store.inMemory())
        try context.addWater(250, on: day)
        try context.addWater(250, on: day)
        try context.addWater(250, on: day.adding(days: 1))
        var days = try context.fetch(FetchDescriptor<WaterDay>(sortBy: [SortDescriptor(\.dayKey)]))
        #expect(days.map(\.milliliters) == [500, 250])
        try context.addWater(-1_000, on: day)
        days = try context.fetch(FetchDescriptor<WaterDay>())
        #expect(days.map(\.dayKey) == [day.adding(days: 1).rawValue])
        try context.addWater(-250, on: day)
        #expect(try context.fetchCount(FetchDescriptor<WaterDay>()) == 1)
    }
}
