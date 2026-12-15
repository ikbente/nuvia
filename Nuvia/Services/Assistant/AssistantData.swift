import Foundation
import NuviaCore
import SwiftData

/// Reads what the assistant needs from the database. It only reads.
@MainActor
struct AssistantData {
    let context: ModelContext
    let catalog: FoodCatalog
    /// Language of the answer, which may differ from that of the app.
    let language: LibraryLanguage
    var now = Date.now

    private var today: DayKey { DayKey(now) }

    func snapshot() throws -> DiarySnapshot {
        let first = today.adding(days: -DiarySnapshot.reach).rawValue, last = today.rawValue
        let entries = try context.fetch(
            FetchDescriptor<DiaryEntry>(
                predicate: #Predicate { $0.dayKey >= first && $0.dayKey <= last },
                sortBy: [SortDescriptor(\.dayKey), SortDescriptor(\.date)]))
        let profile = try context.profile()?.body
        var latest = FetchDescriptor<WeightEntry>(sortBy: [SortDescriptor(\.dayKey, order: .reverse)])
        latest.fetchLimit = 1
        // Enough for a maintenance measured over four weeks, see `AdaptiveEnergy`.
        let firstWeighIn = today.adding(days: -35).rawValue
        let weights = try context.fetch(
            FetchDescriptor<WeightEntry>(predicate: #Predicate { $0.dayKey >= firstWeighIn }, sortBy: [SortDescriptor(\.dayKey)]))
        return DiarySnapshot(
            today: today, hour: Calendar.current.component(.hour, from: now),
            entries: entries.map {
                .init(
                    day: $0.day, meal: $0.meal, name: $0.name, foodKey: $0.foodKey, amount: $0.portion.text(in: language),
                    facts: $0.facts)
            },
            targets: try context.fetch(FetchDescriptor<GoalRecord>()).map { .init(from: DayKey(rawValue: $0.dayKey), goals: $0.goals) },
            profile: profile, kilograms: try context.fetch(latest).first?.kilograms ?? profile?.startKilograms,
            weights: weights.map(\.point))
    }

    func suggester(_ snapshot: DiarySnapshot, preferences: FoodPreferences) throws -> MealSuggester {
        let usages = try context.fetch(FetchDescriptor<FoodUsage>())
        return MealSuggester(
            snapshot: snapshot, language: language, preferences: preferences,
            favorites: Set(usages.filter(\.isFavorite).map(\.foodKey)),
            uses: Dictionary(usages.map { ($0.foodKey, $0.useCount) }, uniquingKeysWith: max), ownMeals: try ownMeals())
    }

    private func ownMeals() throws -> [MealSuggester.OwnMeal] {
        let meals = try context.fetch(FetchDescriptor<SavedMeal>()).filter { !$0.items.isEmpty }.map { meal in
            let items = meal.sortedItems
            let foods = items.map {
                PlannedFood(
                    key: $0.foodKey, name: $0.name, basis: $0.basis, values: $0.basisFacts, servings: $0.servings, portion: $0.portion)
            }
            return MealSuggester.OwnMeal(
                idea: MealIdea(id: "meal:\(meal.id.uuidString)", title: meal.name, foods: foods), meal: meal.meal,
                ingredientKeys: items.compactMap(\.foodKey), ingredientNames: items.map(\.name))
        }
        let recipes = try context.fetch(FetchDescriptor<Recipe>()).filter { !$0.ingredients.isEmpty }.map { recipe in
            MealSuggester.OwnMeal(
                idea: MealIdea(foods: [PlannedFood(recipe.item)]), meal: nil,
                ingredientKeys: recipe.ingredients.compactMap(\.foodKey), ingredientNames: recipe.ingredients.map(\.name))
        }
        return meals + recipes
    }

    /// Stored foods for the names in a question.
    func find(_ names: [String]) throws -> [FactBuilder.Found] {
        guard !names.isEmpty else { return [] }
        let usage = try context.fetch(FetchDescriptor<FoodUsage>()).byKey
        return names.prefix(3).map { name in
            FactBuilder.Found(
                asked: name, items: FoodLookup.candidates(name, found: catalog.search(name, usage: usage), language: language))
        }
    }

    func facts(for question: AssistantQuestion, snapshot: DiarySnapshot, preferences: FoodPreferences) throws -> FactSheet {
        let language = language
        var builder = FactBuilder(
            question: question, suggester: try suggester(snapshot, preferences: preferences),
            found: try find(question.reading.foods), portionText: { $0.text(in: language) })
        builder.weightUnit = UserDefaults.standard.string(forKey: SettingsKey.weightUnit).flatMap(WeightUnit.init(rawValue:)) ?? .regional
        return builder.sheet()
    }
}

extension Portion {
    /// "250 g" or "1.5 × bowl", in a language that may differ from that of the app.
    func text(in language: LibraryLanguage) -> String {
        let amount = quantity.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: language.rawValue)))
        var label = unit.label
        // Labels are stored in English.
        if language != .english, let path = Bundle.main.path(forResource: language.rawValue, ofType: "lproj") {
            label = Bundle(path: path)?.localizedString(forKey: label, value: label, table: "Servings") ?? label
        }
        return unit.isMeasure ? "\(amount) \(label)" : "\(amount) × \(label)"
    }
}

extension FoodPreferences {
    /// As set by the user; empty at first.
    static var stored: FoodPreferences {
        get {
            UserDefaults.standard.data(forKey: SettingsKey.foodPreferences)
                .flatMap { try? JSONDecoder().decode(FoodPreferences.self, from: $0) } ?? FoodPreferences()
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: SettingsKey.foodPreferences) }
    }
}
