import Foundation
import ImageIO
import NuviaCore
import SwiftData
import Testing
@testable import Nuvia

/// Runs the real SigLIP 2 model on Nuvia's own food photos and compares it with Google's original.
@Suite struct SigLIPTests {
    private final class Anchor {}

    private struct Photos: Decodable {
        let ids: [String]
    }

    @Test func matchesTheOriginalModel() async throws {
        #expect(SigLIPRecognizer.unavailable == nil)
        let folder = Bundle(for: Anchor.self).bundleURL.appending(path: "Reference")
        let photos = try JSONDecoder().decode(
            Photos.self, from: Data(contentsOf: folder.appending(path: "photos.json")))
        let reference = try Data(contentsOf: folder.appending(path: "pictures.bin"))
            .withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        let length = reference.count / photos.ids.count
        #expect(photos.ids.count > 100)

        var similarities: [Float] = []
        var first = 0
        var firstFive = 0
        var originalFirstFive = 0
        // Every third photo: enough to notice a difference, and the simulator is slow.
        for (index, id) in photos.ids.enumerated() where index.isMultiple(of: 3) {
            let image = try #require(Self.photo(id), "\(id)")
            let vector = try await SigLIPRecognizer.shared.vector(of: image)
            try #require(vector.count == length)
            let original = Array(reference[(index * length)..<((index + 1) * length)])
            similarities.append(zip(vector, original).reduce(0) { $0 + $1.0 * $1.1 })
            let closest = try await SigLIPRecognizer.shared.closest(to: vector, count: 5).map(\.foodID)
            if closest.first == "builtin:" + id { first += 1 }
            if closest.contains("builtin:" + id) { firstFive += 1 }
            let expected = try await SigLIPRecognizer.shared.closest(to: original, count: 5).map(\.foodID)
            if expected.contains("builtin:" + id) { originalFirstFive += 1 }
        }
        await SigLIPRecognizer.shared.release()

        let count = Double(similarities.count)
        let average = Double(similarities.reduce(0, +)) / count
        print("RESULT photos \(similarities.count), first \(Double(first) / count), first five \(Double(firstFive) / count)")
        print("RESULT original first five \(Double(originalFirstFive) / count), similarity average \(average), lowest \(similarities.min()!)")
        #expect(average > 0.97, "The photos reach the model differently than intended")
        #expect(Double(firstFive) / count > Double(originalFirstFive) / count - 0.03)
    }

    /// From a photo to foods of the library, without anything prepared by hand.
    @MainActor
    @Test func aPhotoBecomesAMealToReview() async throws {
        let image = try #require(Self.photo("lahmacun"))
        let scan = try await FoodScanner.scan(image, with: .siglip) { _ in }
        #expect(scan.suggestions.count == 5)
        #expect(scan.suggestions.allSatisfy { FoodLibrary.food(id: $0.foodID) != nil })
        #expect(scan.suggestions.contains { $0.foodID == "builtin:lahmacun" })
        let draft = ScanDraft(scan: scan, language: .english)
        #expect(draft.openCount == 1, "One model alone never decides")
        #expect(await FoodScanner.portions(of: ["Lahmacun"], in: image, with: .siglip) { _ in }.isEmpty)
    }

    private static func photo(_ id: String) -> CGImage? {
        FoodPhotoLibrary.file(id)
            .flatMap { CGImageSourceCreateWithURL($0 as CFURL, nil) }
            .flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    }
}

@MainActor
@Suite struct ScanLoggingTests {
    private let day = DayKey(rawValue: 20_261_213)

    private func lahmacun() throws -> ScanDraft {
        let food = try #require(FoodLibrary.food(id: "builtin:lahmacun")).item(in: .english)
        let scan = MealScan(
            suggestions: [DishSuggestion(foodID: food.id, name: food.name, score: 0.2)],
            reading: ScanReading(
                content: .oneDish, suggestion: 1, ingredients: [ScannedFood("Minced meat")],
                separateFoods: [ScannedFood("Lemon")]))
        var draft = ScanDraft(scan: scan, language: .english)
        let dish = try #require(draft.dish).item.id
        draft.apply([dish: PortionHint(count: 2)]) { FoodLibrary.food(id: $0)?.item(in: .english) }
        return draft
    }

    @Test func aScannedMealIsStoredWithStableFoodsAndSnapshots() throws {
        let context = ModelContext(try Store.inMemory())
        let entries = try lahmacun().entries(meal: .lunch, day: day, time: .now, unnamedDish: "Dish")
        #expect(try context.fetchCount(FetchDescriptor<DiaryEntry>()) == 0, "A review stores nothing")
        try context.log(entries, today: day)
        let stored = try context.fetch(FetchDescriptor<DiaryEntry>())
        #expect(Set(stored.map(\.foodKey)) == ["builtin:lahmacun", "builtin:lemon"], "No entry for the ingredients")
        let dish = try #require(stored.first { $0.foodKey == "builtin:lahmacun" })
        #expect(abs(dish.facts.calories - 598) < 1, "Two pieces of 130 g with 230 kcal per 100 g")
        #expect(stored.allSatisfy { $0.day == day && $0.meal == .lunch })
    }

    @Test func ingredientsAreStoredAsOneEntry() throws {
        let context = ModelContext(try Store.inMemory())
        var draft = try lahmacun()
        draft.countIngredients(true)
        let total = draft.total
        try context.log(draft.entries(meal: .dinner, day: day, time: .now, unnamedDish: "Dish"), today: day)
        let stored = try context.fetch(FetchDescriptor<DiaryEntry>())
        #expect(stored.count == 2)
        #expect(stored.contains { $0.name == "Lahmacun" && $0.foodKey == nil })
        #expect(abs(stored.map(\.facts.calories).reduce(0, +) - total.calories) < 0.01)
    }

    @Test func nothingIsStoredForADayThatHasNotBegun() throws {
        let context = ModelContext(try Store.inMemory())
        let entries = try lahmacun().entries(meal: .lunch, day: day.adding(days: 1), time: .now, unnamedDish: "Dish")
        #expect(throws: FutureDayError.self) { try context.log(entries, today: day) }
        #expect(try context.fetchCount(FetchDescriptor<DiaryEntry>()) == 0)
    }
}
