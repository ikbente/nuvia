#if DEBUG
import Foundation
import NuviaCore
import SwiftData
import SwiftUI
import UIKit

/// Launch arguments used by `tools/screenshots.sh`: `-demo YES -screen <name>`.
/// Debug builds only, and always in memory, so demo data can never reach the real diary.
@MainActor
enum DebugLaunch {
    static var usesDemoData: Bool { UserDefaults.standard.bool(forKey: "demo") }
    /// `-empty YES`: an empty in-memory diary, as on a new phone.
    static var startsEmpty: Bool { UserDefaults.standard.bool(forKey: "empty") }
    /// Runs with demo data start in the language of the launch arguments, whatever an earlier test chose.
    static func forgetLanguageChoice() {
        if usesDemoData || startsEmpty { UserDefaults.standard.removeObject(forKey: "AppleLanguages") }
    }
    /// `-end YES`: scrolls every visible list to its end, to capture what is below the first screen.
    static func scrollToEnd() async {
        guard UserDefaults.standard.bool(forKey: "end") else { return }
        // Rows get their real height only when shown, so the end moves after the first time.
        for _ in 0..<3 {
            try? await Task.sleep(for: .milliseconds(700))
            let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
            for window in windows { scrollToEnd(window) }
        }
    }

    private static func scrollToEnd(_ view: UIView) {
        if let list = view as? UIScrollView {
            let end = list.contentSize.height + list.adjustedContentInset.bottom - list.bounds.height
            if end > 0 { list.setContentOffset(CGPoint(x: list.contentOffset.x, y: end), animated: false) }
        }
        view.subviews.forEach(scrollToEnd)
    }
    /// `-backupFile valid`, `noProfile` or `other`: what Import opens instead of the file picker,
    /// which belongs to the system and cannot be driven reliably by a test.
    static var backupFile: Data? {
        guard let kind = UserDefaults.standard.string(forKey: "backupFile") else { return nil }
        guard kind != "other", let container = try? demoContainer() else { return Data("{}".utf8) }
        // A context does not keep its container alive, and reading without one crashes.
        guard var backup = withExtendedLifetime(container, { try? container.mainContext.makeBackup() }) else { return nil }
        if kind == "noProfile" { backup.profile = nil }
        return try? backup.encoded()
    }

    static var screen: String? { UserDefaults.standard.string(forKey: "screen") }
    static var tab: AppTab? { screen.flatMap(AppTab.init(rawValue:)) ?? (shelf == nil ? nil : .recipes) }
    /// `-screen prep` and others open a section of the Recipes tab.
    static var shelf: String? {
        screen == "recipeShelf" ? "recipes" : screen.flatMap { ["meals", "prep", "foods"].contains($0) ? $0 : nil }
    }

    /// Runs a real online search, to check the live service from the simulator.
    static var onlineQuery: String? { screen == "online" ? "ayran" : nil }
    /// Fills the search field without asking the live service.
    static var query: String? { screen == "search" ? "choc" : nil }

    /// `-scanPhoto lahmacun`: the scanner reads this bundled picture for real, without the photo
    /// picker, which belongs to the system.
    static var scanPhoto: UIImage? {
        let id = UserDefaults.standard.string(forKey: "scanPhoto") ?? (scanResult == nil ? nil : "lahmacun")
        return id.flatMap(FoodPhotoLibrary.file).flatMap { try? Data(contentsOf: $0) }
            .flatMap { ImageStore.shrink($0, to: 2_048) }
    }

    /// `-scanResult dish`: opens the review with a fixed result. Apple's model does not answer in
    /// the simulator, so its answers are written by hand here.
    private static var scanResult: String? {
        UserDefaults.standard.string(forKey: "scanResult")
            ?? screen.flatMap { $0.hasPrefix("photo") ? String($0.dropFirst(5)).lowercased() : nil }
            .flatMap { ["dish", "plate", "parts", "item"].contains($0) ? $0 : nil }
    }

    static var scanDraft: ScanDraft? {
        guard let scanResult else { return nil }
        let language = L10n.language
        let isFrench = language == .french
        let closest = [("lahmacun", 0.173), ("pide-kiymali", 0.171), ("pizza-margherita", 0.158)].map { id, score in
            let item = FoodLibrary.food(id: "builtin:\(id)")!.item
            return DishSuggestion(foodID: item.id, name: item.name, score: Float(score))
        }
        func foods(_ names: [(String, String)]) -> [ScannedFood] { names.map { ScannedFood(isFrench ? $0.1 : $0.0) } }
        let reading = scanResult == "plate"
            ? ScanReading(
                content: .separateFoods,
                separateFoods: foods([
                    ("Grilled chicken", "Poulet grillé"), ("Rice", "Riz"), ("Cucumber", "Concombre"),
                    ("Mystery sauce", "Sauce mystère"),
                ]))
            : ScanReading(
                content: .oneDish, suggestion: 1,
                ingredients: foods([("Minced meat", "Viande hachée"), ("Tomato", "Tomate"), ("Parsley", "Persil")]),
                separateFoods: foods([("Lemon", "Citron")]))
        var draft = ScanDraft(scan: MealScan(suggestions: closest, reading: reading), language: language)
        let hints = [PortionHint(count: 1), PortionHint(size: .small)]
        draft.apply(Dictionary(uniqueKeysWithValues: zip(draft.portionQuestions.map(\.id), hints))) {
            FoodLibrary.food(id: $0)?.item
        }
        if scanResult == "parts" { draft.countIngredients(true) }
        return draft
    }

    static var sheet: AnyView? {
        switch screen {
        case "photoScan", "photoDish", "photoPlate", "photoParts":
            AnyView(FoodScannerView(request: AddFoodRequest(day: .today(), meal: .lunch)))
        case "photoItem":
            AnyView(DemoScanItem())
        case "scannerSettings": AnyView(NavigationStack { ScannerSettingsView() })
        case "assistant", "assistantToday", "assistantMeal", "assistantWeek", "assistantLighter", "assistantOff", "assistantWeight": AnyView(AssistantView())
        case "assistantHistory":
            AnyView(
                NavigationStack { ConversationsView(store: AssistantChat.store, current: UUID()) { _ in } })
        case "assistantSettings": AnyView(NavigationStack { AssistantSettingsView() })
        case "online": AnyView(AddFoodView(request: AddFoodRequest(day: .today(), meal: .snacks)))
        case "addFood", "search": AnyView(AddFoodView(request: AddFoodRequest(day: .today())))
        case "addMenu": AnyView(AddMenu(day: .today(), today: .today()) { _ in })
        case "quickCalories": AnyView(QuickCaloriesView(request: AddFoodRequest(day: .today())))
        case "habits": AnyView(HabitsView())
        case "habitForm": AnyView(HabitForm(template: HabitTemplate.suggestions[0], sortIndex: 0))
        case "mealEditor", "logMeal": AnyView(DemoMeal(edits: screen == "mealEditor"))
        case "recipeDetail": AnyView(DemoRecipe())
        case "pace", "fastPace":
            AnyView(
                NavigationStack {
                    Form {
                        PlanSections(
                            profile: BodyProfile(
                                birthDay: DayKey(rawValue: 19_790_504), sex: .male, heightCm: 180, activity: .sedentary,
                                objective: .lose, weeklyRate: screen == "pace" ? 1 : 1.5, targetKilograms: 90), kilograms: 132)
                    }
                    .editorForm()
                })
        case "choosePace", "customPace": AnyView(ProfileFlow(first: .pace))
        case "question": AnyView(ProfileFlow(first: .activity))
        case "editor":
            AnyView(
                NavigationStack {
                    EntryEditorView(
                        draft: EntryDraft(
                            item: FoodLibrary.food(id: "builtin:mercimek-corbasi")!.item,
                            meal: .lunch, day: .today()),
                        mode: .add) {}
                })
        case "detail":
            AnyView(NavigationStack { FoodDetailView(item: FoodLibrary.food(id: "builtin:yaprak-sarma-etli")!.item) })
        case "recipe":
            AnyView(RecipeEditorView(draft: RecipeDraft(dish: FoodLibrary.food(id: "builtin:kuru-fasulye")!), recipe: nil))
        case "weight":
            AnyView(
                NavigationStack {
                    ScrollView {
                        WeightTrend(range: .quarter, today: .today())
                        NutritionTrend(range: .month, today: .today())
                    }
                    .padding().background(Color.page)
                })
        case "welcome": AnyView(OnboardingView())
        case "body": AnyView(NavigationStack { EnergyDetailView() })
        case "weightDetail": AnyView(NavigationStack { WeightDetailView(today: .today()) })
        case "scan":
            AnyView(BarcodeScannerView { _ in })
        case "product":
            AnyView(
                NavigationStack {
                    EntryEditorView(
                        draft: EntryDraft(product: demoProduct, meal: .snacks, day: .today()), mode: .add,
                        product: demoProduct) {}
                })
        case "data":
            AnyView(NavigationStack { DataView() })
        case "reminders": AnyView(NavigationStack { RemindersView() })
        case "credits": AnyView(NavigationStack { CreditsView() })
        case "foodForm":
            AnyView(FoodForm(mode: .copy(FoodLibrary.food(id: "builtin:menemen")!.item)))
        default: nil
        }
    }

    /// Incomplete on purpose, to show the missing-value note.
    private static var demoProduct: Product {
        var product = Product(unknownBarcode: "4056489018353")
        product.isFromOpenFoodFacts = true
        product.name = "Ayran"
        product.brand = "Milbona"
        product.basis = .per100ml
        product.calories = 38
        product.serving = PortionUnit(label: "serving", amount: 250)
        return product
    }

    static func demoContainer() throws -> ModelContainer {
        let container = try Store.inMemory()
        let context = container.mainContext
        let today = DayKey.today()

        for (meal, id, quantity, unit) in [
            (Meal.breakfast, "menemen", 1.0, "plate"), (.breakfast, "bread-whole-wheat", 2, "slice"),
            (.lunch, "mercimek-corbasi", 1, "bowl"), (.lunch, "bulgur-pilavi", 1, "portion"),
            (.snacks, "apple", 1, "medium"),
        ] {
            let item = FoodLibrary.food(id: "builtin:\(id)")!.item
            try context.log(
                EntryDraft(
                    item: item, lastQuantity: quantity, lastUnit: unit, meal: meal, day: today, time: today.noon()))
        }
        for id in ["yaprak-sarma-zeytinyagli", "lahmacun"] {
            try context.usage(for: "builtin:\(id)").isFavorite = true
        }
        context.insert(
            Food(
                name: "Anne's börek", brand: "Homemade", basis: .per100g,
                facts: .init(calories: 290, protein: 9, carbs: 28, fat: 15.5),
                servings: [PortionUnit(label: "slice", amount: 140)]))

        try context.save(RecipeDraft(dish: FoodLibrary.food(id: "builtin:mercimek-corbasi")!), to: nil)
        let recipe = try context.save(RecipeDraft(dish: FoodLibrary.food(id: "builtin:kuru-fasulye")!), to: nil)
        try context.markPrepared(recipe)
        recipe.portionsLeft = 2
        try demoHabits(context, today: today)

        for offset in stride(from: 80, through: 0, by: -4) {
            let wobble = Double((offset * 7) % 5) * 0.15
            try context.setWeight(kilograms: 80 + Double(offset) * 0.03 + wobble, on: today.adding(days: -offset))
        }

        let profile = BodyProfile(
            birthDay: DayKey(rawValue: 19_960_504), sex: .male, heightCm: 180, activity: .light, objective: .lose,
            weeklyRate: screen == "customPace" ? 1.25 : 0.5, targetKilograms: 77, startKilograms: 83, startDay: today.adding(days: -80))
        context.insert(Profile(profile))
        try context.setGoals(
            EnergyPlan(profile: profile, kilograms: 80, today: today).goals, from: today.adding(days: -80),
            isRecommended: true)

        // Earlier days, so the diary and charts have something to show.
        for offset in 1...45 where offset % 9 != 0 {
            let day = today.adding(days: -offset)
            let grams = 330 + Double((offset * 37) % 110)
            for (meal, hour) in [(Meal.breakfast, -4.0), (.lunch, 1), (.dinner, 7)] {
                context.insert(
                    DiaryEntry(
                        day: day, date: day.noon().addingTimeInterval(hour * 3600), meal: meal,
                        name: "Meal", foodKey: nil, basis: .per100g,
                        facts: .init(calories: 165, protein: 8, carbs: 19, fat: 6), servings: [],
                        portion: Portion(quantity: grams, unit: .gram)))
            }
        }
        try context.save()
        return container
    }

    private static func demoHabits(_ context: ModelContext, today: DayKey) throws {
        func food(_ id: String, _ quantity: Double, _ unit: String? = nil) -> RecipeDraft.Ingredient {
            let item = FoodLibrary.food(id: "builtin:\(id)")!.item
            var draft = EntryDraft.ingredient(item)
            draft.portion = Portion(
                quantity: quantity, unit: item.units.first { $0.label == unit } ?? item.defaultPortion.unit)
            return .init(food: draft)
        }
        try context.save(
            MealDraft(
                name: "Weekday breakfast", meal: .breakfast,
                items: [food("porridge", 1), food("banana", 1), food("coffee", 1)]), to: nil)
        try context.save(
            MealDraft(name: "Chicken and rice", meal: .dinner, items: [food("roast-chicken", 1), food("rice-cooked", 1), food("broccoli", 1)]),
            to: nil)
        let month = today.adding(days: -30).noon()
        for (index, idea) in HabitTemplate.suggestions.prefix(4).enumerated() {
            let habit = Habit(
                name: idea.name, symbol: idea.symbol, target: idea.target, unit: idea.unit, step: idea.step,
                source: idea.source, sortIndex: index, createdAt: month)
            context.insert(habit)
            guard idea.source == .manual else { continue }
            for offset in 1...(index * 3) {
                try context.setHabit(habit, to: idea.target, on: today.adding(days: -offset))
            }
            if index != 3 { try context.setHabit(habit, to: idea.target * Double(index) / 2, on: today) }
        }
        try context.setWater(1_250, on: today)
    }
}

private struct DemoMeal: View {
    let edits: Bool
    @Query(sort: \SavedMeal.name) private var meals: [SavedMeal]

    var body: some View {
        if let meal = meals.last {
            if edits { MealEditorView(draft: MealDraft(meal), saved: meal) } else { LogMealView(meal: meal, request: AddFoodRequest(day: .today())) }
        }
    }
}

private struct DemoScanItem: View {
    @State private var draft = DebugLaunch.scanDraft!

    var body: some View { ScanItemSheet(draft: $draft, id: draft.counted[0].id) }
}

private struct DemoRecipe: View {
    @Query(sort: \Recipe.createdAt) private var recipes: [Recipe]

    var body: some View {
        if let recipe = recipes.last { NavigationStack { RecipeDetailView(recipe: recipe) } }
    }
}
#endif
