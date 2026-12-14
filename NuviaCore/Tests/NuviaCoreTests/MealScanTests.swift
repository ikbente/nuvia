import Foundation
import Testing
@testable import NuviaCore

private func suggestions(_ scores: KeyValuePairs<String, Float>) -> [DishSuggestion] {
    scores.map { id, score in
        let food = FoodLibrary.food(id: "builtin:" + id)!
        return DishSuggestion(foodID: food.id, name: food.item(in: .english).name, score: score)
    }
}

private func seen(_ names: String...) -> [ScannedFood] { names.map { ScannedFood($0) } }

/// The first two are nearly tied, the others clearly behind.
private let lahmacun = suggestions(["lahmacun": 0.173, "pide-kiymali": 0.171, "pizza-margherita": 0.158])

@Suite struct MealScanTests {
    @Test func aDishKeepsItsIngredients() {
        let scan = MealScan(
            suggestions: lahmacun,
            reading: ScanReading(
                content: .oneDish, suggestion: 1, ingredients: [ScannedFood("Minced meat"), ScannedFood("Parsley", isCertain: false)],
                separateFoods: seen("Lemon")))
        #expect(scan.dish?.foodID == "builtin:lahmacun")
        #expect(scan.dish?.doubt == nil)
        #expect(scan.dish?.ingredients.map(\.isCertain) == [true, false])
        #expect(scan.foods == seen("Lemon"))
    }

    @Test func separateFoodsNeverGetADish() {
        let scan = MealScan(
            suggestions: lahmacun,
            reading: ScanReading(
                content: .separateFoods, suggestion: 1, ingredients: seen("Chicken"), separateFoods: seen("Rice", "Salad", "chicken")))
        #expect(scan.dish == nil)
        #expect(scan.foods == seen("Chicken", "Rice", "Salad"))
    }

    @Test func noFoodInventsNothing() {
        #expect(MealScan(suggestions: lahmacun, reading: ScanReading(content: .noFood, suggestion: 1, ingredients: seen("Flower"))).isEmpty)
        #expect(MealScan(suggestions: []).isEmpty)
    }

    @Test func nothingIsListedTwice() {
        let scan = MealScan(
            suggestions: lahmacun,
            reading: ScanReading(
                content: .oneDish, suggestion: 1, ingredients: seen("LAHMACUN", "Onion", "onion", " "),
                separateFoods: seen("Onion", "lahmacun", "Ayran")))
        #expect(scan.dish?.ingredients == seen("Onion"))
        #expect(scan.foods == seen("Ayran"))
    }

    @Test func appleDecidesOnlyInANearTie() {
        let close = MealScan(suggestions: lahmacun, reading: ScanReading(content: .oneDish, suggestion: 2))
        #expect(close.dish?.foodID == "builtin:pide-kiymali")
        #expect(close.dish?.doubt == .nearTie("Lahmacun"))

        let clear = MealScan(suggestions: lahmacun, reading: ScanReading(content: .oneDish, suggestion: 3))
        #expect(clear.dish?.foodID == "builtin:lahmacun")
        #expect(clear.dish?.doubt == .otherSuggestion(lahmacun[2].name))
    }

    @Test func otherDoubts() {
        func doubt(_ reading: ScanReading) -> MealScan.Doubt? { MealScan(suggestions: lahmacun, reading: reading).dish?.doubt }
        #expect(doubt(ScanReading(content: .oneDish)) == .noneFits)
        #expect(doubt(ScanReading(content: .oneDish, otherDish: "Flammkuchen")) == .otherDish("Flammkuchen"))
        #expect(doubt(ScanReading(content: .oneDish, otherDish: "lahmacun")) == nil)
        #expect(doubt(ScanReading(content: .oneDish, suggestion: 9)) == .noneFits)
        #expect(MealScan(suggestions: lahmacun).dish?.doubt == .oneOpinion, "SigLIP 2 alone never decides")
        let apple = MealScan(suggestions: [], reading: ScanReading(content: .oneDish, suggestion: 2, otherDish: "Ratatouille"))
        #expect(apple.dish?.name == "Ratatouille")
        #expect(apple.dish?.doubt == .oneOpinion)
    }
}

@Suite struct FoodMatcherTests {
    @Test func reviewedFoodsExist() {
        for (names, ids) in FoodMatcher.reviewedNames {
            #expect(!names.isEmpty && !ids.isEmpty)
            for id in ids { #expect(FoodLibrary.food(id: "builtin:" + id) != nil, "\(id)") }
            if ids.count == 1 { #expect(!FoodMatcher.isRaw("builtin:" + ids[0]), "\(ids[0])") }
        }
    }

    @Test(arguments: [
        ("Riz", "rice-cooked"), ("rice", "rice-cooked"), ("Pâtes", "pasta-cooked"), ("Saumon", "salmon-cooked"),
        ("saumon grillé", "salmon-cooked"), ("Tomates", "tomato"), ("Tomate", "tomato"), ("Oignon rouge", "onion"),
        ("Persil", "parsley"), ("Citron", "lemon"), ("Brocoli", "broccoli"), ("Concombre", "cucumber"),
        ("Salade verte", "lettuce"), ("Champignons", "mushroom"), ("Lahmacun", "lahmacun"), ("Ratatouille", "ratatouille"),
        ("Blanc de poulet", "chicken-breast-cooked"), ("Haricots verts", "green-beans-cooked"), ("Banana", "banana"),
    ])
    func clearNames(name: String, id: String) {
        #expect(FoodMatcher.match(name) == .matched("builtin:" + id), "\(name)")
    }

    /// General names, and names that only lead to a similar food, are never decided silently.
    @Test(arguments: [
        ("Poulet", "chicken-breast-cooked"), ("Fromage", "emmental"), ("Pain", "bread-crusty"), ("Œuf", "egg-boiled"),
        ("Viande", "steak-grilled"), ("Menthe", "dried-mint"), ("Salade", "lettuce"), ("Sarma", "yaprak-sarma-zeytinyagli"),
    ])
    func generalNames(name: String, expected: String) {
        guard case .check(let ids) = FoodMatcher.match(name) else {
            Issue.record("\(name): \(FoodMatcher.match(name))")
            return
        }
        #expect(ids.contains("builtin:" + expected), "\(name): \(ids)")
        #expect(ids.count <= 5)
    }

    @Test func rawFoodIsNeverChosenSilently() {
        for food in FoodLibrary.foods where FoodMatcher.isRaw(food.id) {
            for language in LibraryLanguage.allCases {
                #expect(FoodMatcher.match(food.item(in: language).name) != .matched(food.id), "\(food.id)")
            }
        }
        #expect(FoodMatcher.isRaw("builtin:chicken-breast"))
        #expect(FoodMatcher.isRaw("builtin:rice"))
        #expect(!FoodMatcher.isRaw("builtin:chicken-breast-cooked"))
    }

    @Test func unknownNames() {
        #expect(FoodMatcher.match("Xyzzyplugh") == .none)
        #expect(FoodMatcher.match("  ") == .none)
        // Not the dough, and not rillettes, which are also called pâté.
        if case .matched(let id) = FoodMatcher.match("Pâte") { Issue.record("\(id)") }
        if case .matched(let id) = FoodMatcher.match("Pâté") { Issue.record("\(id)") }
    }
}

@Suite struct PortionHintTests {
    private func portion(_ id: String, _ hint: PortionHint) -> String? {
        hint.portion(of: FoodLibrary.food(id: "builtin:" + id)!.item(in: .english)).map { "\($0.quantity) \($0.unit.label)" }
    }

    @Test func countsPieces() {
        #expect(portion("lahmacun", PortionHint(count: 2, size: .large)) == "2.0 piece")
        #expect(portion("yaprak-sarma-zeytinyagli", PortionHint(count: 5)) == "5.0 piece")
        #expect(portion("banana", PortionHint(count: 2)) == "2.0 medium")
    }

    @Test func onlyCountsWholeThings() {
        #expect(portion("tomato", PortionHint(count: 6)) == nil, "Six cherry tomatoes are not six medium ones")
        #expect(portion("mercimek-corbasi", PortionHint(count: 1, size: .large)) == "1.5 bowl")
        #expect(portion("rice-cooked", PortionHint(count: 300, size: .small)) == "0.5 cup")
        #expect(portion("lahmacun", PortionHint(count: 0)) == nil)
        #expect(portion("lahmacun", PortionHint()) == nil)
    }
}

@Suite struct ScanDraftTests {
    private let day = DayKey(rawValue: 20_261_214)

    private func item(_ id: String) -> FoodItem { FoodLibrary.food(id: "builtin:" + id)!.item(in: .english) }

    private func draft(_ content: ScanReading.Content, _ ingredients: [ScannedFood] = [], _ foods: [ScannedFood] = [], own: [FoodItem] = []) -> ScanDraft {
        ScanDraft(
            scan: MealScan(
                suggestions: lahmacun,
                reading: ScanReading(content: content, suggestion: 1, ingredients: ingredients, separateFoods: foods)),
            language: .english, own: own)
    }

    private func entries(_ draft: ScanDraft) -> [EntryDraft] {
        draft.entries(meal: .lunch, day: day, time: .now, unnamedDish: "Meal")
    }

    @Test func aDishIsOneEntryWithNuviasValues() throws {
        var draft = draft(.oneDish, seen("Minced meat", "Tomato"), seen("Lemon"))
        #expect(draft.isReady, "The proposals for the visible ingredients do not count")
        let food = item("lahmacun")
        #expect(draft.dish?.item.food?.total == food.defaultPortion.facts(for: food.facts, basis: food.basis))
        #expect(entries(draft).map(\.foodKey) == ["builtin:lahmacun", "builtin:lemon"])
        #expect(entries(draft).allSatisfy { $0.meal == .lunch && $0.day == day })

        var two = try #require(draft.dish?.item.food)
        let one = two.total.calories
        two.portion.quantity = 2
        draft.setFood(two, for: draft.dish!.item.id)
        #expect(draft.dish?.item.food?.total.calories == one * 2)
        #expect(draft.dish?.item.amountSource == .user)
    }

    @Test func countingIngredientsReplacesTheDish() throws {
        var draft = draft(.oneDish, seen("Minced meat"))
        let whole = draft.total
        draft.countIngredients(true)
        #expect(draft.counted.count == 9)
        #expect(abs(draft.total.calories - whole.calories) < whole.calories * 0.05)
        #expect(draft.isReady)

        let oil = try #require(draft.dish?.parts?.first { $0.food?.foodKey == "builtin:sunflower-oil" })
        draft.remove(oil.id)
        #expect(draft.total.fat < whole.fat)
        let entry = try #require(entries(draft).first)
        #expect(entries(draft).count == 1)
        #expect(entry.name == "Lahmacun")
        #expect(entry.foodKey == nil, "These are no longer the values of Nuvia's lahmacun")
        #expect(entry.basis == .perServing)
        #expect(abs(entry.total.calories - draft.total.calories) < 0.001)

        draft.countIngredients(false)
        #expect(draft.total == whole)
    }

    /// All typical recipes add up to the values of their dish.
    @Test func typicalRecipesMatchTheirDish() {
        for food in FoodLibrary.foods where food.composition != nil {
            let scan = MealScan(suggestions: [DishSuggestion(foodID: food.id, name: "x", score: 1)])
            var draft = ScanDraft(scan: scan, language: .french)
            let whole = draft.total.calories
            draft.countIngredients(true)
            #expect(abs(draft.total.calories - whole) < max(whole * 0.06, 6), "\(food.id): \(draft.total.calories), \(whole)")
        }
    }

    @Test func withoutARecipeAmountsAreAsked() {
        let quiche = suggestions(["quiche-lorraine": 0.2])
        let reading = ScanReading(content: .oneDish, suggestion: 1, ingredients: seen("Bacon", "Onion"))
        var draft = ScanDraft(scan: MealScan(suggestions: quiche, reading: reading), language: .english)
        draft.countIngredients(true)
        #expect(draft.counted.map(\.status) == [.noAmount, .noAmount])
        #expect(entries(draft).isEmpty)
        for part in draft.counted {
            var food = part.food!
            food.portion.quantity = 50
            draft.setFood(food, for: part.id)
        }
        #expect(draft.isReady)
        #expect(entries(draft).count == 1)
    }

    @Test func doubtfulFoodsHaveToBeConfirmed() {
        var draft = ScanDraft(
            scan: MealScan(
                suggestions: lahmacun,
                reading: ScanReading(content: .oneDish, suggestion: 2, separateFoods: seen("Chicken", "Xyzzyplugh"))),
            language: .english)
        #expect(draft.counted.map(\.status) == [.check, .check, .noFood])
        #expect(draft.openCount == 3)
        #expect(entries(draft).isEmpty, "Nothing can be logged before that")
        #expect(draft.dish?.item.candidates.map(\.id).prefix(2) == ["builtin:pide-kiymali", "builtin:lahmacun"])

        draft.choose(item("lahmacun"), for: draft.dish!.item.id)
        #expect(draft.dish?.doubt == nil)
        draft.confirm(draft.foods[0].id)
        draft.confirm(draft.foods[1].id)
        #expect(draft.foods[1].status == .noFood, "There is no food to confirm")
        draft.remove(draft.foods[1].id)
        #expect(entries(draft).map(\.foodKey) == ["builtin:lahmacun", "builtin:chicken-breast-cooked"])
    }

    @Test func uncertainSightsHaveToBeConfirmed() {
        let draft = draft(.separateFoods, [], [ScannedFood("Tomato", isCertain: false), ScannedFood("Rice")])
        #expect(draft.foods.map(\.status) == [.check, .ready])
    }

    @Test func splittingAndGrouping() {
        var draft = draft(.oneDish, seen("Tomato", "Onion"), seen("Lemon"))
        draft.splitDish()
        #expect(draft.dish == nil)
        #expect(draft.counted.map(\.seenName) == ["Tomato", "Onion", "Lemon"])
        draft.groupAsDish(item("menemen"))
        #expect(draft.counted.map(\.name) == ["Menemen"])
        #expect(draft.dish?.visible.count == 3)
        #expect(entries(draft).count == 1)

        var plain = self.draft(.oneDish)
        plain.splitDish()
        #expect(plain.counted.map(\.name) == ["Lahmacun"])
    }

    @Test func portionsFromThePhoto() {
        var draft = draft(.oneDish, [], seen("Rice", "Lemon"))
        let ids = draft.portionQuestions.map(\.id)
        #expect(draft.portionQuestions.map(\.name) == ["Lahmacun", "White rice, cooked plain", "Lemon"])
        var lemon = draft.foods[1].food!
        lemon.portion.quantity = 3
        draft.setFood(lemon, for: ids[2])
        draft.apply(
            [ids[0]: PortionHint(count: 2), ids[1]: PortionHint(size: .large), ids[2]: PortionHint(count: 1)],
            items: { FoodLibrary.food(id: $0)?.item(in: .english) })
        #expect(draft.dish?.item.food?.portion.quantity == 2)
        #expect(draft.dish?.item.amountSource == .photo)
        #expect(draft.foods[0].food?.portion.quantity == 1.5)
        #expect(draft.foods[1].food?.portion.quantity == 3, "An amount set by the user stays")
        draft.choose(item("pide-kiymali"), for: ids[0])
        #expect(draft.dish?.item.amountSource == .usualServing || draft.dish?.item.food?.portion.quantity == 2)
    }

    @Test func ownFoodsAreOfferedFirst() {
        let own = FoodItem(
            id: "custom:1", source: .custom, name: "tomato", basis: .per100g,
            facts: NutritionFacts(calories: 20, protein: 1, carbs: 3, fat: 0))
        let draft = draft(.separateFoods, [], seen("Tomato"), own: [own])
        #expect(draft.foods[0].food?.foodKey == "custom:1")
        #expect(draft.foods[0].status == .check)
        #expect(draft.foods[0].candidates.map(\.id) == ["custom:1", "builtin:tomato"])
    }

    @Test func sigLIPAloneAlwaysAsks() {
        let draft = ScanDraft(scan: MealScan(suggestions: lahmacun), language: .french)
        #expect(draft.counted.map(\.status) == [.check])
        #expect(draft.dish?.item.candidates.count == 3)
    }

    @Test func addingFoods() {
        var draft = draft(.oneDish, seen("Minced meat"))
        let kefir = EntryDraft(item: item("kefir"), meal: .snacks, day: day)
        draft.add(kefir)
        #expect(entries(draft).map(\.name) == ["Lahmacun", "Kefir, low fat"])
        draft.countIngredients(true)
        draft.add(EntryDraft(item: item("olive-oil"), meal: .snacks, day: day), toDish: true)
        #expect(entries(draft).count == 2)
        draft.remove(draft.foods[0].id)
        #expect(entries(draft).count == 1)
    }

    /// "Mystery sauce" may offer soy sauce, but must not propose it or count its calories.
    @Test func aLooseMatchIsOnlyOffered() {
        var draft = draft(.separateFoods, [], seen("Mystery sauce", "Chicken"))
        let sauce = draft.foods[0]
        #expect(sauce.status == .noFood && !sauce.candidates.isEmpty)
        #expect(draft.foods[1].status == .check, "A reviewed name is proposed")
        draft.confirm(sauce.id)
        #expect(draft.foods[0].status == .noFood, "There is nothing to confirm yet")
        draft.choose(sauce.candidates[0], for: sauce.id)
        #expect(draft.foods[0].status == .ready)
    }

    @Test func itemsAreFoundByID() {
        var draft = draft(.oneDish, seen("Minced meat"), seen("Lemon"))
        let dish = draft.dish!.item.id
        #expect(draft[dish]?.name == "Lahmacun")
        #expect(draft[draft.foods[0].id]?.seenName == "Lemon")
        draft.remove(dish)
        #expect(draft[dish] == nil)
    }

    @Test func totalsAreShownWithoutFalsePrecision() {
        let facts = NutritionFacts(calories: 327.4, protein: 12.6, carbs: 40.2, fat: 9.5, fiber: nil)
        #expect(facts.roundedAsEstimate == NutritionFacts(calories: 330, protein: 13, carbs: 40, fat: 10))
    }
}
