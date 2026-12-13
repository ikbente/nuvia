import Foundation
import NuviaCore
import SwiftData
import Testing
@testable import Nuvia

/// Opens databases written with the schemas of 1.0 and 1.1, the way an update on a phone does.
@MainActor
@Suite struct MigrationTests {
    let day = DayKey(rawValue: 20_261_212)
    let bowl = PortionUnit(label: "bowl", amount: 250)
    let soup = NutritionFacts(calories: 62.9, protein: 2.9, carbs: 7.3, fat: 2)

    private func writeVersionOne(to url: URL) throws {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let container = try ModelContainer(
            for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
        let context = ModelContext(container)
        context.insert(
            SchemaV1.Food(
                name: "Ayran", brand: "Milbona", barcode: "4056489018353", isFromOpenFoodFacts: true,
                basis: .per100ml, facts: soup, servings: [PortionUnit(label: "serving", amount: 250)]))
        for index in 0..<40 {
            context.insert(
                SchemaV1.DiaryEntry(
                    day: day.adding(days: -index), date: day.noon(), meal: .lunch, name: "Mercimek çorbası",
                    foodKey: "builtin:mercimek-corbasi", basis: .per100g, facts: soup, servings: [bowl],
                    portion: Portion(quantity: 1.5, unit: bowl)))
            context.insert(
                SchemaV1.WeightEntry(
                    day: day.adding(days: -index), date: day.noon(), kilograms: 80 + Double(index) / 10))
        }
        let recipe = SchemaV1.Recipe(name: "Ekmek", notes: "Annem", servings: 8, totalWeight: 750)
        context.insert(recipe)
        for index in 0..<3 {
            recipe.ingredients.append(
                SchemaV1.RecipeIngredient(
                    sortIndex: index, name: "Ingredient \(index)", foodKey: nil, basis: .per100g, facts: soup,
                    servings: [], portion: Portion(quantity: 100, unit: .gram)))
        }
        context.insert(
            SchemaV1.GoalRecord(day: day, goals: DailyGoals(calories: 2200, protein: 120, carbs: 260, fat: 70)))
        let usage = SchemaV1.FoodUsage(foodKey: "builtin:cacik")
        usage.isFavorite = true
        usage.lastQuantity = 2
        context.insert(usage)
        try context.save()
    }

    @Test func versionOneDataSurvives() throws {
        let url = URL.temporaryDirectory.appending(path: "\(UUID()).store")
        try writeVersionOne(to: url)
        let context = ModelContext(
            try Store.container(ModelConfiguration(schema: Store.schema, url: url, cloudKitDatabase: .none)))

        let entries = try context.fetch(FetchDescriptor<DiaryEntry>(sortBy: [SortDescriptor(\.dayKey)]))
        #expect(entries.count == 40)
        #expect(entries.last?.day == day)
        #expect(entries.allSatisfy { $0.portion == Portion(quantity: 1.5, unit: bowl) && $0.basisFacts == soup })
        #expect(entries.allSatisfy { $0.fiber == nil }, "Unknown, not zero")
        let weights = try context.fetch(FetchDescriptor<WeightEntry>(sortBy: [SortDescriptor(\.dayKey)]))
        #expect(weights.count == 40 && weights.last?.kilograms == 80)
        let food = try #require(try context.food(barcode: "4056489018353"))
        #expect(food.name == "Ayran" && food.brand == "Milbona" && food.isFromOpenFoodFacts && food.imageURL == nil)
        let recipe = try #require(try context.fetch(FetchDescriptor<Recipe>()).first)
        #expect(recipe.sortedIngredients.map(\.name) == ["Ingredient 0", "Ingredient 1", "Ingredient 2"])
        #expect(recipe.totalWeight == 750 && recipe.notes == "Annem")
        let goal = try #require(try context.fetch(FetchDescriptor<GoalRecord>()).first)
        #expect(goal.goals.calories == 2200 && goal.isRecommended != true)
        let usage = try #require(try context.fetch(FetchDescriptor<FoodUsage>()).first)
        #expect(usage.isFavorite && usage.lastQuantity == 2)
        #expect(try context.profile() == nil)

        // The upgraded database accepts the new data.
        try context.setProfile(
            BodyProfile(
                birthDay: DayKey(rawValue: 19_960_504), sex: .female, heightCm: 168, activity: .light,
                objective: .maintain, weeklyRate: 0), kilograms: 60, today: day)
        #expect(try context.profile()?.body.startKilograms == 60)
        #expect(try context.makeBackup().entries.count == 40)
    }

    private func writeVersionTwo(to url: URL) throws {
        let schema = Schema(versionedSchema: SchemaV2.self)
        let container = try ModelContainer(
            for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
        let context = ModelContext(container)
        var withFiber = soup
        withFiber.fiber = 2.1
        context.insert(
            SchemaV2.Food(name: "Nutella", barcode: "3017620422003", imageURL: "https://x/y.jpg", basis: .per100g, facts: withFiber))
        for index in 0..<30 {
            context.insert(
                SchemaV2.DiaryEntry(
                    day: day.adding(days: -index), date: day.noon(), meal: .dinner, name: "Soupe", foodKey: nil,
                    basis: .per100g, facts: index == 0 ? withFiber : soup, servings: [bowl],
                    portion: Portion(quantity: 2, unit: bowl)))
        }
        let recipe = SchemaV2.Recipe(name: "Ekmek", notes: "Annem", servings: 8, totalWeight: 750)
        context.insert(recipe)
        for index in 0..<3 {
            recipe.ingredients.append(
                SchemaV2.RecipeIngredient(
                    sortIndex: index, name: "Ingredient \(index)", foodKey: "builtin:egg", basis: .per100g, facts: withFiber,
                    servings: [bowl], portion: Portion(quantity: 100, unit: .gram)))
        }
        context.insert(SchemaV2.WeightEntry(day: day, date: day.noon(), kilograms: 132))
        context.insert(
            SchemaV2.GoalRecord(
                day: day, goals: DailyGoals(calories: 1_990, protein: 150, carbs: 200, fat: 66, fiber: 28), isRecommended: true))
        let usage = SchemaV2.FoodUsage(foodKey: "recipe:\(recipe.id.uuidString)")
        usage.isFavorite = true
        context.insert(usage)
        context.insert(
            SchemaV2.Profile(
                BodyProfile(
                    birthDay: DayKey(rawValue: 19_790_504), sex: .male, heightCm: 180, activity: .sedentary,
                    objective: .lose, weeklyRate: 1, targetKilograms: 90, startKilograms: 132, startDay: day,
                    maintenanceOffset: -50)))
        context.insert(SchemaV2.FoodPhoto(foodKey: "recipe:\(recipe.id.uuidString)", data: Data(repeating: 7, count: 300_000)))
        context.insert(SchemaV2.WaterDay(day: day, milliliters: 750))
        try context.save()
    }

    @Test func versionTwoDataSurvives() throws {
        let url = URL.temporaryDirectory.appending(path: "\(UUID()).store")
        try writeVersionTwo(to: url)
        let context = ModelContext(
            try Store.container(ModelConfiguration(schema: Store.schema, url: url, cloudKitDatabase: .none)))

        let entries = try context.fetch(FetchDescriptor<DiaryEntry>(sortBy: [SortDescriptor(\.dayKey)]))
        #expect(entries.count == 30 && entries.last?.fiber == 2.1 && entries.first?.fiber == nil)
        #expect(entries.allSatisfy { $0.portion == Portion(quantity: 2, unit: bowl) })
        let food = try #require(try context.food(barcode: "3017620422003"))
        #expect(food.name == "Nutella" && food.imageURL == "https://x/y.jpg" && food.fiber == 2.1)
        let recipe = try #require(try context.fetch(FetchDescriptor<Recipe>()).first)
        #expect(recipe.name == "Ekmek" && recipe.notes == "Annem" && recipe.servings == 8 && recipe.totalWeight == 750)
        #expect(recipe.sortedIngredients.map(\.name) == ["Ingredient 0", "Ingredient 1", "Ingredient 2"])
        #expect(recipe.sortedIngredients.allSatisfy { $0.servings == [bowl] && $0.foodKey == "builtin:egg" && $0.fiber == 2.1 })
        #expect(recipe.isMealPrep == nil && recipe.portionsLeft == nil)
        #expect(try context.photo(for: recipe.key)?.data.count == 300_000, "The photo still belongs to the recipe")
        #expect(try context.fetch(FetchDescriptor<FoodUsage>()).first?.foodKey == recipe.key)
        let profile = try #require(try context.profile()).body
        #expect(profile.weeklyRate == 1 && profile.targetKilograms == 90 && profile.maintenanceOffset == -50)
        let goal = try #require(try context.fetch(FetchDescriptor<GoalRecord>()).first)
        #expect(goal.goals.calories == 1_990 && goal.goals.fiber == 28 && goal.isRecommended == true)
        #expect(try context.fetch(FetchDescriptor<WaterDay>()).first?.milliliters == 750)
        #expect(try context.fetch(FetchDescriptor<WeightEntry>()).first?.kilograms == 132)

        // The upgraded database accepts the new data, also on old records.
        try context.markPrepared(recipe, on: day, today: day)
        let habit = Habit(name: "Walk", symbol: "figure.walk", sortIndex: 0)
        context.insert(habit)
        try context.setHabit(habit, to: 1, on: day, today: day)
        try context.save(MealDraft(entries: [entries[0]], meal: .dinner), to: nil)
        let backup = try context.makeBackup()
        #expect(backup.entries.count == 30 && backup.habitDays.count == 1 && backup.meals.count == 1)
        #expect(backup.recipes.first?.portionsLeft == 8)
    }

    @Test func keepsACopyOfTheOldFiles() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "nuvia.store")
        try Data("old".utf8).write(to: file)
        let copy = folder.appending(path: "before-v2", directoryHint: .isDirectory)
        Store.copyFiles([file], to: copy)
        #expect(try Data(contentsOf: copy.appending(path: "nuvia.store")) == Data("old".utf8))
        // A later call never replaces the first copy.
        try Data("new".utf8).write(to: file)
        Store.copyFiles([file], to: copy)
        #expect(try Data(contentsOf: copy.appending(path: "nuvia.store")) == Data("old".utf8))
    }

    @Test func profileKeepsItsStartUntilTheGoalChanges() throws {
        let context = ModelContext(try Store.inMemory())
        var body = BodyProfile(
            birthDay: DayKey(rawValue: 19_960_504), sex: .male, heightCm: 180, activity: .light, objective: .lose,
            weeklyRate: 0.5, targetKilograms: 75)
        try context.setProfile(body, kilograms: 85, today: day)
        body = try #require(try context.profile()).body
        body.heightCm = 181
        body.maintenanceOffset = -150
        try context.setProfile(body, kilograms: 82, today: day)
        #expect(try context.profile()?.body.startKilograms == 85)
        #expect(try context.profile()?.maintenanceOffset == -150)
        body.targetKilograms = 72
        body.activity = .moderate
        try context.setProfile(body, kilograms: 82, today: day)
        #expect(try context.profile()?.body.startKilograms == 82)
        #expect(try context.profile()?.maintenanceOffset == 0)
        #expect(try context.fetchCount(FetchDescriptor<Profile>()) == 1)
    }
}
