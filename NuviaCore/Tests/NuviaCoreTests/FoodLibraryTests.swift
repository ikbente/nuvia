import Foundation
import Testing
@testable import NuviaCore

@Suite struct FoodLibraryTests {
    let foods = FoodLibrary.foods
    var dishes: [BuiltInFood] { foods.filter { $0.kind == .dish } }

    @Test func loadsTheBundledFile() throws {
        #expect(try FoodLibrary.load().count > 150)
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
            #expect(composition.parts.allSatisfy { FoodLibrary.food(id: $0.foodID)?.kind == .ingredient }, "\(dish.id)")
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

    @Test func requiresEveryWord() {
        #expect(ids("mercimek baklava").isEmpty)
        #expect(ids("   ").isEmpty)
        #expect(ids("xyzxyz").isEmpty)
    }

    @Test func boostLiftsFavourites() {
        let favourite = "builtin:lahana-sarma-etli"
        let ranked = index.search("sarma") { $0 == favourite ? 20 : 0 }
        #expect(ranked.first?.id == favourite)
    }

    @Test func isFastEnoughForTyping() {
        let start = ContinuousClock.now
        for _ in 0..<20 { _ = index.search("zeytinyagli yaprak srma") }
        #expect(ContinuousClock.now - start < .seconds(2))
    }
}
