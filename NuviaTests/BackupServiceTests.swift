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
        try context.log(EntryDraft(item: dish.item, meal: .dinner, day: day), today: day)
        let recipe = try context.save(RecipeDraft(dish: dish), to: nil)
        try context.markPrepared(recipe, on: day, today: day)
        try context.save(
            MealDraft(name: "Breakfast", meal: .breakfast, items: [.init(food: .ingredient(dish.item)), .init(food: .ingredient(dish.item))]),
            to: nil)
        let walk = Habit(
            name: "Walk", symbol: "figure.walk", target: 30, unit: "min", step: 10, reminder: 1_080, sortIndex: 1)
        let gym = Habit(name: "Gym", symbol: "dumbbell", sortIndex: 0)
        context.insert(walk)
        context.insert(gym)
        try context.setHabit(walk, to: 20, on: day, today: day)
        try context.setWeight(kilograms: 80.5, on: day, today: day)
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
        #expect(backup.habits.map(\.name) == ["Gym", "Walk"] && backup.habitDays.count == 1)
        #expect(backup.meals.first?.items.count == 2 && backup.recipes.first?.portionsLeft != nil)
        try target.restore(Backup.decode(backup.encoded()), safetyCopy: .temporaryDirectory.appending(path: "\(UUID()).json"))
        #expect(try normalized(target.makeBackup()) == normalized(backup))
    }

    @Test func restoreReplacesTheSameRecords() throws {
        let context = try makeContext()
        try fill(context)
        let backup = try context.makeBackup()
        let entry = try #require(try context.fetch(FetchDescriptor<DiaryEntry>()).first)
        entry.name = "Changed"
        try context.setWeight(kilograms: 90, on: day.adding(days: -1), today: day)

        let safety = URL.temporaryDirectory.appending(path: "\(UUID()).json")
        try context.restore(backup, safetyCopy: safety)
        #expect(try normalized(context.makeBackup()) == normalized(backup))
        #expect(try Backup.decode(Data(contentsOf: safety)).weights.count == 2)
    }

    @Test func importWithoutAProfileKeepsTheData() throws {
        let source = try makeContext(), target = try makeContext()
        try fill(source)
        var backup = try source.makeBackup()
        backup.profile = nil
        let safety = URL.temporaryDirectory.appending(path: "\(UUID()).json")
        try target.restore(Backup.decode(backup.encoded()), safetyCopy: safety)
        #expect(try target.profile() == nil)
        #expect(try target.fetchCount(FetchDescriptor<DiaryEntry>()) == 1)
        #expect(!FileManager.default.fileExists(atPath: safety.path()), "An empty diary must not replace a safety copy")
    }

    @Test func fastPacesSurviveABackup() throws {
        let source = try makeContext(), target = try makeContext()
        try fill(source)
        var body = try #require(try source.profile()?.body)
        body.weeklyRate = 2.5
        try source.setProfile(body, kilograms: 80.5, today: day)
        let copy = URL.temporaryDirectory.appending(path: "\(UUID()).json")
        try source.makeBackup().encoded().write(to: copy)
        try target.restore(BackupFile.read(copy), safetyCopy: .temporaryDirectory.appending(path: "\(UUID()).json"))
        let restored = try #require(try target.profile()?.body)
        #expect(restored.weeklyRate == 2.5 && restored.isValid(on: day))
    }

    @Test func unreadableFilesAreExplained() throws {
        func message(_ content: String) throws -> String {
            let url = URL.temporaryDirectory.appending(path: "\(UUID()).json")
            try Data(content.utf8).write(to: url)
            do { _ = try BackupFile.read(url) } catch { return BackupFile.text(for: error) }
            Issue.record("Expected an error")
            return ""
        }
        let foreign = try message("{}"), noJSON = try message("hello")
        #expect(foreign == String.app("This file is not a Nuvia backup."))
        #expect(noJSON == foreign)
        let source = try makeContext()
        try fill(source)
        let text = try #require(String(data: source.makeBackup().encoded(), encoding: .utf8))
        let versionField = try Regex("\"version\"\\s*:\\s*[0-9]+")
        #expect(text.contains(versionField))
        #expect(try message(text.replacing(versionField, with: "\"version\": 99"))
            == String.app("This backup was made by a newer version of Nuvia. Update the app first."))
        #expect(try message(text.replacing("\"entries\"", with: "\"entriez\""))
            == String.app("This backup is damaged and cannot be restored. Nothing was changed."))
    }

    @Test func deletesEverything() throws {
        let context = try makeContext()
        try fill(context)
        try context.deleteAllData()
        let left = try context.makeBackup()
        #expect(left.entries.isEmpty && left.foods.isEmpty && left.recipes.isEmpty)
        #expect(left.weights.isEmpty && left.goals.isEmpty && left.usages.isEmpty)
        #expect(left.profile == nil && left.photos.isEmpty && left.water.isEmpty)
        #expect(left.meals.isEmpty && left.habits.isEmpty && left.habitDays.isEmpty)
        #expect(try context.fetchCount(FetchDescriptor<SavedMealItem>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<HabitDay>()) == 0)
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
        try context.setWeight(kilograms: 80, on: day, today: day)
        try context.setWeight(kilograms: 79.4, on: day, today: day)
        let weights = try context.fetch(FetchDescriptor<WeightEntry>())
        #expect(weights.map(\.kilograms) == [79.4])
    }
}
