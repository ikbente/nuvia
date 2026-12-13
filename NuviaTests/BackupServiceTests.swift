import Foundation
import NuviaCore
import SwiftData
import Testing
@testable import Nuvia

@MainActor
@Suite struct BackupServiceTests {
    let day = DayKey(rawValue: 20_261_213)

    /// A real file, because unique constraints behave differently in memory.
    func makeContext() throws -> ModelContext {
        let url = URL.temporaryDirectory.appending(path: "\(UUID()).store")
        return ModelContext(try Store.container(ModelConfiguration(schema: Store.schema, url: url, cloudKitDatabase: .none)))
    }

    func fill(_ context: ModelContext) throws {
        let dish = try #require(FoodLibrary.food(id: "builtin:kuru-fasulye"))
        try context.log(EntryDraft(item: dish.item, meal: .dinner, day: day))
        try context.save(RecipeDraft(dish: dish), to: nil)
        try context.setWeight(kilograms: 80.5, on: day)
        try context.setGoals(DailyGoals(calories: 2000, protein: 50, carbs: 260, fat: 70, fiber: 25), from: day, isRecommended: true)
        try context.setProfile(
            BodyProfile(
                birthDay: DayKey(rawValue: 19_960_504), sex: .male, heightCm: 180, activity: .light,
                objective: .lose, weeklyRate: 0.5, targetKilograms: 76),
            kilograms: 80.5, today: day)
        context.insert(FoodPhoto(foodKey: "builtin:kuru-fasulye", data: Data([1, 2, 3])))
        context.insert(WaterDay(day: day, milliliters: 500))
        context.insert(Food(name: "Ekmek", basis: .per100g, facts: .zero))
        try context.save()
    }

    /// Order of unsorted tables and sub-second dates do not matter.
    func normalized(_ backup: Backup) throws -> Backup {
        var copy = try Backup.decode(backup.encoded())
        copy.exportedAt = .distantPast
        copy.foods.sort { $0.id.uuidString < $1.id.uuidString }
        return copy
    }

    @Test func restoresIntoAnEmptyStore() throws {
        let source = try makeContext(), target = try makeContext()
        try fill(source)
        let backup = try source.makeBackup()
        try target.restore(Backup.decode(backup.encoded()), safetyCopy: .temporaryDirectory.appending(path: "\(UUID()).json"))
        #expect(try normalized(target.makeBackup()) == normalized(backup))
    }

    @Test func restoreReplacesTheSameRecords() throws {
        let context = try makeContext()
        try fill(context)
        let backup = try context.makeBackup()
        let entry = try #require(try context.fetch(FetchDescriptor<DiaryEntry>()).first)
        entry.name = "Changed"
        try context.setWeight(kilograms: 90, on: day.adding(days: -1))

        let safety = URL.temporaryDirectory.appending(path: "\(UUID()).json")
        try context.restore(backup, safetyCopy: safety)
        #expect(try normalized(context.makeBackup()) == normalized(backup))
        #expect(try Backup.decode(Data(contentsOf: safety)).weights.count == 2)
    }

    @Test func deletesEverything() throws {
        let context = try makeContext()
        try fill(context)
        try context.deleteAllData()
        let left = try context.makeBackup()
        #expect(left.entries.isEmpty && left.foods.isEmpty && left.recipes.isEmpty)
        #expect(left.weights.isEmpty && left.goals.isEmpty && left.usages.isEmpty)
        #expect(left.profile == nil && left.photos.isEmpty && left.water.isEmpty)
        #expect(try context.fetchCount(FetchDescriptor<RecipeIngredient>()) == 0)
    }

    @Test func editingARecipeReplacesIngredients() throws {
        let context = try makeContext()
        let dish = try #require(FoodLibrary.food(id: "builtin:kuru-fasulye"))
        try context.save(RecipeDraft(dish: dish), to: nil)
        let recipe = try #require(try context.fetch(FetchDescriptor<Recipe>()).first)
        #expect(abs(recipe.item.facts.calories - dish.item.facts.calories) < 0.2)

        var draft = RecipeDraft(recipe: recipe)
        draft.ingredients.removeFirst()
        draft.ingredients.swapAt(0, 1)
        let names = draft.ingredients.map(\.food.name)
        try context.save(draft, to: recipe)
        #expect(recipe.sortedIngredients.map(\.name) == names)
        #expect(try context.fetchCount(FetchDescriptor<RecipeIngredient>()) == names.count)
    }

    @Test func oneWeightPerDay() throws {
        let context = try makeContext()
        try context.setWeight(kilograms: 80, on: day)
        try context.setWeight(kilograms: 79.4, on: day)
        let weights = try context.fetch(FetchDescriptor<WeightEntry>())
        #expect(weights.map(\.kilograms) == [79.4])
    }
}
