#if DEBUG
import Foundation
import NuviaCore
import SwiftData

/// Launch arguments used by `tools/screenshots.sh`: `-demo YES -screen <name>`.
/// Debug builds only, and always in memory, so demo data can never reach the real diary.
@MainActor
enum DebugLaunch {
    static var usesDemoData: Bool { UserDefaults.standard.bool(forKey: "demo") }
    static var screen: String? { UserDefaults.standard.string(forKey: "screen") }
    static var tab: AppTab? { screen.flatMap(AppTab.init(rawValue:)) }

    static func demoContainer() throws -> ModelContainer {
        let container = try Store.inMemory()
        let context = container.mainContext
        let today = DayKey.today()

        let samples: [(Meal, Int, String, NutritionFacts, Double)] = [
            (.breakfast, 8, "Menemen", .init(calories: 95, protein: 5, carbs: 4, fat: 6.8), 250),
            (.breakfast, 8, "Whole wheat bread", .init(calories: 252, protein: 12.5, carbs: 42.7, fat: 3.5), 60),
            (.lunch, 13, "Mercimek çorbası", .init(calories: 62, protein: 3.2, carbs: 9, fat: 1.6), 300),
            (.lunch, 13, "Bulgur pilavı", .init(calories: 130, protein: 3.4, carbs: 21, fat: 3.8), 180),
            (.snacks, 16, "Apple", .init(calories: 52, protein: 0.3, carbs: 13.8, fat: 0.2), 180),
        ]
        for (meal, hour, name, facts, grams) in samples {
            let noon = today.noon()
            context.insert(
                DiaryEntry(
                    day: today, date: noon.addingTimeInterval(Double(hour - 12) * 3600), meal: meal,
                    name: name, foodKey: nil, basis: .per100g, facts: facts, servings: [],
                    portion: Portion(quantity: grams, unit: .gram)))
        }
        try context.save()
        return container
    }
}
#endif
