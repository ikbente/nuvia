import Foundation
import Testing
@testable import NuviaCore

extension BuiltInFood {
    /// Most checks do not depend on the language.
    var item: FoodItem { item(in: .english) }
}

@Suite struct FoodLibraryTests {
    let foods = FoodLibrary.foods
    var dishes: [BuiltInFood] { foods.filter { $0.kind == .dish } }

    @Test func loadsTheBundledFile() throws {
        #expect(try FoodLibrary.load().count > 400)
        #expect(Set(foods.map(\.id)).count == foods.count)
    }

    @Test(arguments: [
        "Sarma", "Yaprak sarma", "Etli sarma", "Zeytinyağlı sarma", "Dolma", "Biber dolması", "Lahmacun",
        "Pide", "Börek", "Su böreği", "Mantı", "Menemen", "Köfte", "İskender kebab", "Döner kebab",
        "Adana kebab", "Şiş kebab", "Kuru fasulye", "İmam bayıldı", "Karnıyarık", "Mercimek çorbası",
        "Ezogelin çorbası", "Yayla çorbası", "Tarhana çorbası", "Bulgur pilavı", "Pirinç pilavı", "Cacık",
        "Haydari", "Baklava", "Sütlaç", "Künefe", "Lokum", "Revani", "Kadayıf",
    ])
    func everyRequestedDishIsFound(name: String) throws {
        let first = try #require(FoodSearchIndex(foods.map(\.item)).search(name).first)
        #expect(FoodLibrary.food(id: first.id)?.kind == .dish)
    }

    /// The 54 Turkish dishes of version 1.0. Diary entries and favourites refer to these IDs.
    static let turkishDishes = [
        "yaprak-sarma-zeytinyagli", "yaprak-sarma-etli", "lahana-sarma-etli", "lahana-sarma-zeytinyagli",
        "biber-dolmasi-etli", "biber-dolmasi-zeytinyagli", "patlican-dolmasi-etli", "kabak-dolmasi-etli",
        "lahmacun", "pide-kiymali", "pide-peynirli", "pide-kusbasili",
        "borek-peynirli", "borek-kiymali", "borek-ispanakli", "borek-patatesli",
        "sigara-boregi", "su-boregi", "manti-yogurtlu", "manti-sade",
        "menemen", "menemen-peynirli", "kofte-izgara", "kofte-izmir",
        "iskender", "doner-et", "doner-tavuk", "doner-et-durum",
        "doner-tavuk-durum", "doner-ekmek-arasi", "adana-kebap", "sis-kebap-kuzu",
        "sis-kebap-tavuk", "kuru-fasulye", "kuru-fasulye-etli", "imam-bayildi",
        "karniyarik", "mercimek-corbasi", "ezogelin-corbasi", "yayla-corbasi",
        "tarhana-corbasi", "bulgur-pilavi", "pirinc-pilavi", "pirinc-pilavi-sehriyeli",
        "cacik", "haydari", "baklava-fistikli", "baklava-cevizli",
        "sutlac", "kunefe", "lokum-sade", "lokum-fistikli",
        "revani", "kadayif",
    ]

    @Test(arguments: LibraryLanguage.allCases)
    func turkishDishesRemain(language: LibraryLanguage) throws {
        let index = FoodSearchIndex(FoodLibrary.items(in: language) + ProductLibrary.items(in: language))
        #expect(Self.turkishDishes.count == 54)
        for id in Self.turkishDishes {
            let dish = try #require(FoodLibrary.food(id: "builtin:\(id)"), "\(id)")
            let item = dish.item(in: language)
            #expect(!item.detail.isEmpty)
            let found = index.search(item.name)
            #expect(found.first?.id == item.id, "\(item.name) → \(found.prefix(3).map(\.name))")
        }
    }

    @Test func everyFoodHasBothLanguages() {
        for food in foods {
            let french = food.item(in: .french)
            #expect(!food.item.name.isEmpty && !french.name.isEmpty, "\(food.id)")
            #expect(french.facts == food.item.facts && french.servings == food.item.servings)
            #expect(french.detail.isEmpty == food.item.detail.isEmpty, "\(food.id)")
            #expect((food.composition == nil) == (food.source != nil), "\(food.id) explains its values")
        }
    }

    @Test func mostFoodsHaveFiber() {
        let unknown = foods.filter { $0.item.facts.fiber == nil }
        #expect(unknown.count < 10, "\(unknown.map(\.id))")
        #expect(FoodLibrary.food(id: "builtin:mercimek-corbasi")?.item.facts.fiber ?? 0 > 1)
    }

    @Test func valuesArePlausible() {
        for food in foods {
            let facts = food.item.facts
            #expect(facts.isValid, "\(food.id)")
            #expect(facts.protein + facts.carbs + facts.fat <= 101, "\(food.id)")
            #expect(facts.calories <= 900, "\(food.id)")
            #expect(!food.item.servings.isEmpty && food.item.servings.allSatisfy { $0.amount > 0 }, "\(food.id)")
        }
    }

    /// Fibre (about 2 kcal/g) is not part of the stored carbs, so some foods sit above 4/4/9.
    @Test func dishEnergyAgreesWithMacros() {
        for dish in dishes {
            let facts = dish.item.facts
            #expect(abs(facts.calories - facts.caloriesFromMacros) <= max(14, facts.calories * 0.1), "\(dish.id)")
        }
    }

    @Test func dishesExplainThemselves() throws {
        for dish in dishes {
            let composition = try #require(dish.composition)
            #expect(composition.cookedWeight > 0)
            #expect(composition.parts.allSatisfy { FoodLibrary.food(id: $0.foodID)?.source != nil }, "\(dish.id)")
        }
    }

    @Test func variantsDiffer() throws {
        let meat = try #require(FoodLibrary.food(id: "builtin:yaprak-sarma-etli"))
        let oil = try #require(FoodLibrary.food(id: "builtin:yaprak-sarma-zeytinyagli"))
        #expect(meat.item.facts.protein > oil.item.facts.protein * 2)
    }
}

@Suite struct FoodSearchTests {
    let index = FoodSearchIndex(FoodLibrary.foods.map(\.item))

    func top(_ query: String) -> String { index.search(query).first?.id ?? "none" }
    func ids(_ query: String) -> [String] { index.search(query).map(\.id) }

    @Test func foldsTurkishLetters() {
        #expect(SearchText.words("Şiş KEBAP, İÇLİ ığüö") == ["sis", "kebap", "icli", "iguo"])
        #expect(SearchText.words("ISPANAK") == ["ispanak"])
        #expect(SearchText.words("Za'atar") == ["zaatar"])
    }

    @Test(arguments: [
        ("mercimek corbasi", "builtin:mercimek-corbasi"), ("lentil soup", "builtin:mercimek-corbasi"),
        ("manti", "builtin:manti"), ("cacik", "builtin:cacik"), ("sutlac", "builtin:sutlac"),
        ("karniyarik", "builtin:karniyarik"), ("imam bayildi", "builtin:imam-bayildi"),
        ("su boregi", "builtin:su-boregi"), ("doener", "builtin:doner"), ("doner kebab", "builtin:doner"),
        ("shish kebab", "builtin:sis-kebap"), ("turkish delight", "builtin:lokum"),
        ("kunafa", "builtin:kunefe"), ("iskender", "builtin:iskender"), ("lahmacun", "builtin:lahmacun"),
    ])
    func findsSpellings(query: String, expected: String) {
        #expect(top(query).hasPrefix(expected), "\(query) → \(ids(query).prefix(4))")
    }

    @Test(arguments: ["choc", "choco", "chocolat"])
    func chocolateComesBeforeCoconut(query: String) throws {
        let found = ids(query)
        let chocolate = try #require(found.firstIndex(of: "builtin:dark-chocolate"))
        if let coconut = found.firstIndex(of: "builtin:coconut") { #expect(chocolate < coconut, "\(found)") }

        let french = FoodSearchIndex(FoodLibrary.foods.map { $0.item(in: .french) }).search(query).map(\.id)
        let water = try #require(french.firstIndex(of: "builtin:coconut-water") ?? french.indices.last)
        #expect(try #require(french.firstIndex(of: "builtin:dark-chocolate")) < water, "\(french)")
    }

    @Test(arguments: [("lahmacn", "builtin:lahmacun"), ("baklvaa", "builtin:baklava"), ("menemn", "builtin:menemen")])
    func toleratesTypos(query: String, expected: String) {
        #expect(top(query).hasPrefix(expected), "\(query) → \(ids(query).prefix(4))")
    }

    @Test func listsVariants() {
        #expect(ids("sarma").filter { $0.contains("sarma") }.count == 4)
        #expect(ids("borek").prefix(6).allSatisfy { $0.contains("borek") || $0.contains("boregi") })
    }

    @Test func worksWhileTyping() {
        for end in 2...8 {
            #expect(ids(String("mercimek".prefix(end))).contains("builtin:mercimek-corbasi"))
        }
    }

    @Test func prefersEveryWord() {
        #expect(ids("mercimek corbasi").allSatisfy { $0.contains("corbasi") })
        // Nothing contains both, so foods with one of them are better than nothing.
        #expect(ids("mercimek baklava").contains("builtin:mercimek-corbasi"))
        #expect(ids("   ").isEmpty)
        #expect(ids("xyzxyz").isEmpty)
    }

    @Test func boostLiftsFavourites() {
        let favourite = "builtin:lahana-sarma-etli"
        let ranked = index.search("sarma") { $0 == favourite ? 20 : 0 }
        #expect(ranked.first?.id == favourite)
    }

    @Test func foldsFrenchSpelling() {
        #expect(SearchText.words("Œuf") == SearchText.words("oeufs"))
        #expect(SearchText.words("Jus d’orange") == ["jus", "d", "orange"])
        #expect(SearchText.words("CRÊPES") == SearchText.words("crepe"))
        #expect(SearchText.words("M&M's") == SearchText.words("m&ms"))
        #expect(SearchText.words("Kellogg's") == SearchText.words("kelloggs"))
    }

    @Test func ranksMergedIndexesTogether() {
        let own = FoodItem(id: "custom:1", source: .custom, name: "Sarma", basis: .per100g, facts: .zero)
        let found = FoodSearchIndex.search("sarma", in: [FoodSearchIndex([own]), index])
        #expect(found.first?.id == "custom:1")
        #expect(found.count >= 5)
    }
}

/// Everything bundled, as the app searches it.
@Suite struct CombinedSearchTests {
    static let indexes = Dictionary(
        uniqueKeysWithValues: LibraryLanguage.allCases.map {
            ($0, FoodSearchIndex(FoodLibrary.items(in: $0) + ProductLibrary.items(in: $0)))
        })

    func search(_ query: String, _ language: LibraryLanguage = .french) -> [FoodItem] {
        Self.indexes[language]!.search(query)
    }

    @Test(arguments: [
        ("nutella", "nutella"), ("nutela", "nutella"), ("NUTELLA", "nutella"), ("ferrero nutella", "nutella"),
        ("kinder", "kinder"), ("kinder bueno", "bueno"), ("kindr bueno", "bueno"), ("coca cola", "coca"),
        ("coca-cola", "coca"), ("cocacola", "coca"), ("oreo", "oreo"), ("kit kat", "kit"),
        ("prince lu", "prince"), ("philadelphia", "philadelphia"), ("heinz ketchup", "ketchup"),
        ("cheerios", "cheerios"), ("skyr", "skyr"), ("alpro", "alpro"), ("barilla", "barilla"),
    ])
    func findsBrandsOffline(query: String, expected: String) {
        for language in LibraryLanguage.allCases {
            let found = search(query, language)
            let text = found.prefix(3).map { "\($0.name) \($0.detail)" }
            #expect(text.first?.lowercased().contains(expected) == true, "\(language) \(query) → \(text)")
        }
    }

    @Test(arguments: [
        ("pomme", "apple"), ("poulet rôti", "roast-chicken"), ("pates", "pasta"), ("oeuf dur", "egg-boiled"),
        ("œuf", "egg"), ("lait", "milk"), ("huile d'olive", "olive-oil"), ("frites", "fries"),
        ("pommes de terre", "potato"), ("jambon beurre", "sandwich-ham-butter"), ("gratin dauphinois", "potato-gratin"),
        ("soupe de lentilles", "mercimek-corbasi"), ("feuilles de vigne", "yaprak-sarma"), ("crepe", "crepe"),
        ("pain au chocolat", "pain-au-chocolat"), ("haricots verts", "green-beans"), ("poutine", "poutine"),
        ("apple", "apple"), ("boiled egg", "egg-boiled"), ("chicken breast", "chicken-breast"), ("oatmeal", "o"),
        ("mercimek", "mercimek"), ("croissant", "croissant"), ("café au lait", "coffee-milk"), ("bolognaise", "pasta"),
    ])
    func findsBasicsInBothLanguages(query: String, expected: String) {
        for language in LibraryLanguage.allCases {
            let found = search(query, language).prefix(6)
            #expect(
                found.contains { $0.id.hasPrefix("builtin:\(expected)") },
                "\(language) \(query) → \(found.map { "\($0.id) \($0.name)" })")
        }
    }

    @Test func correctsOnlyMisspelledWords() {
        let index = Self.indexes[.french]!
        #expect(index.corrected("nutela") == "nutella")
        #expect(index.corrected("nutella") == nil)
        #expect(index.corrected("nutel") == nil, "still being typed")
        #expect(index.corrected("xyzxyzxyz") == nil)
    }

    @Test func isFastEnoughForTyping() {
        let index = Self.indexes[.french]!
        let start = ContinuousClock.now
        for _ in 0..<20 { _ = index.search("zeytinyagli yaprak srma") }
        #expect(ContinuousClock.now - start < .seconds(4), "debug build")
    }
}

@Suite struct ProductLibraryTests {
    @Test func loadsTheBundledFile() throws {
        let file = try ProductLibrary.load()
        #expect(file.products.count > 1_500)
        #expect(!file.exported.isEmpty)
        #expect(Set(file.products.map(\.product.barcode)).count == file.products.count)
    }

    @Test func productsArePlausible() {
        for row in ProductLibrary.rows {
            let product = row.product
            #expect(OpenFoodFacts.isValidBarcode(product.barcode), "\(product.barcode)")
            #expect(product.isComplete && product.facts.isValid && product.facts.calories <= 905, "\(product.name)")
            #expect(!product.name.isEmpty && product.isFromOpenFoodFacts)
            #expect((0...1).contains(row.popularity))
            #expect(product.imageURL?.scheme ?? "https" == "https")
        }
    }

    @Test func barcodesWorkOffline() throws {
        let nutella = try #require(ProductLibrary.product(barcode: "8000500082379", in: .french))
        #expect(nutella.name.contains("Nutella"))
        #expect(abs(nutella.facts.calories - 539) < 10)
        #expect(ProductLibrary.product(id: "product:8000500082379", in: .english) != nil)
        #expect(ProductLibrary.product(id: "builtin:apple", in: .english) == nil)
        #expect(ProductLibrary.product(barcode: "0000000000000", in: .english) == nil)
    }
}
