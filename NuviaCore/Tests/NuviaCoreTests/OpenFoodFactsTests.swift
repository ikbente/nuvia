import Foundation
import Testing
@testable import NuviaCore

@Suite struct OpenFoodFactsTests {
    /// Shortened copies of real responses from December 2026.
    let nutella = Data("""
        {"code":"3017620422003","status":1,"product":{"brands":"Ferrero, Nutella","code":"3017620422003",
        "image_front_small_url":"https://images.openfoodfacts.org/x.jpg","product_name":"Nutella",
        "nutriments":{"energy-kcal_100g":539,"energy-kcal_unit":"kcal","fat_100g":"30.9","carbohydrates_100g":57.5,
        "proteins_100g":6.3},"nutrition_data_per":"100g","serving_quantity":"15","serving_quantity_unit":"g"}}
        """.utf8)
    let search = Data("""
        {"hits":[
        {"code":"4056489018353","brands":["xx:milbona"],"serving_quantity":250.0,"serving_quantity_unit":"ml",
        "nutrition_data_per":"100ml","nutriments":{"energy-kcal_100g":38.4,"fat_100g":1.92,"carbohydrates_100g":2.4,
        "proteins_100g":2.4},"product_name":"Ayran"},
        {"code":"1","product_name":"No energy","nutriments":{}},
        {"code":"2","nutriments":{"energy-kcal_100g":10}},
        {"code":7,"product_name":"Unreadable code"},
        {"code":"3","product_name":"Only kJ","nutriments":{"energy-kj_100g":418.4,"fat_100g":250}}
        ],"count":5}
        """.utf8)

    @Test func readsAProduct() throws {
        let product = try #require(try OpenFoodFacts.product(from: nutella))
        #expect(product.name == "Nutella")
        #expect(product.brand == "Ferrero")
        #expect(product.facts == NutritionFacts(calories: 539, protein: 6.3, carbs: 57.5, fat: 30.9))
        #expect(product.serving?.amount == 15)
        #expect(product.basis == .per100g)
        #expect(product.isComplete)
    }

    @Test func unknownProductIsNil() throws {
        let data = Data("{\"code\":\"00000017\",\"status\":0,\"status_verbose\":\"no code or invalid code\"}".utf8)
        #expect(try OpenFoodFacts.product(from: data) == nil)
    }

    @Test func keepsOnlyUsableSearchResults() throws {
        let results = try OpenFoodFacts.searchResults(from: search)
        #expect(results.map(\.name) == ["Ayran", "Only kJ"])
        #expect(results[0].basis == .per100ml)
        #expect(results[0].brand == "Milbona")
        #expect(results[1].calories == 100)
        #expect(results[1].fat == nil, "more than 100 g fat per 100 g is an entry error")
        #expect(!results[1].isComplete)
    }

    @Test func throwsOnGarbage() {
        #expect(throws: (any Error).self) { try OpenFoodFacts.searchResults(from: Data("<html>".utf8)) }
    }

    @Test func requestsCarryOnlyTheQuery() throws {
        let request = OpenFoodFacts.searchRequest("süt: (tam) yağlı*")
        let url = try #require(request.url)
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(items.first { $0.name == "q" }?.value == "süt tam yağlı")
        #expect(Set(items.map(\.name)) == ["q", "page_size", "fields"])
        #expect(request.value(forHTTPHeaderField: "User-Agent") == "Nuvia/1.0")
        #expect(OpenFoodFacts.productRequest(barcode: "3017620422003").url?.path.hasSuffix("/3017620422003.json") == true)
    }

    @Test func checksBarcodes() {
        for valid in ["3017620422003", "4056489018353", "96385074", "036000291452"] {
            #expect(OpenFoodFacts.isValidBarcode(valid), "\(valid)")
        }
        for invalid in ["3017620422004", "123", "", "30176204220a3", "../../etc/passwd"] {
            #expect(!OpenFoodFacts.isValidBarcode(invalid), "\(invalid)")
        }
    }

    @Test func limitsRequests() {
        var limiter = RateLimiter(limit: 2)
        let start = Date(timeIntervalSince1970: 0)
        #expect(limiter.allow(at: start))
        #expect(limiter.allow(at: start + 10))
        #expect(!limiter.allow(at: start + 59))
        #expect(limiter.allow(at: start + 60))
        #expect(!limiter.allow(at: start + 61))
    }
}
