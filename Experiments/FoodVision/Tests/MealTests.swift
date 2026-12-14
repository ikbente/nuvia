import XCTest
@testable import FoodVision

/// The rules that turn the answers of both models into one meal.
final class MealTests: XCTestCase {
    private let turkish = ["Lahmacun", "Pide", "Pizza", "Gözleme", "Quesadilla"]

    private func reading(
        _ content: PhotoContent, _ suggestion: Int = 0, other: String? = nil,
        ingredients: [String] = [], foods: [String] = [], unsure: Set<String> = []
    ) -> PhotoReading {
        func seen(_ names: [String]) -> [SeenFood] {
            names.map { SeenFood(name: $0, isCertain: !unsure.contains($0)) }
        }
        return PhotoReading(
            content: content, suggestion: suggestion, otherDish: other,
            ingredients: seen(ingredients), separateFoods: seen(foods))
    }

    func testADishKeepsItsIngredients() {
        let meal = Meal(suggestions: turkish, reading: reading(
            .oneDish, 1, ingredients: ["Minced meat", "Parsley"], foods: ["Lemon"], unsure: ["Parsley"]))
        XCTAssertEqual(meal.dish?.name, "Lahmacun")
        XCTAssertNil(meal.dish?.doubt)
        XCTAssertEqual(meal.dish?.ingredients.map(\.name), ["Minced meat", "Parsley"])
        XCTAssertEqual(meal.dish?.ingredients.map(\.isCertain), [true, false])
        XCTAssertEqual(meal.foods.map(\.name), ["Lemon"])
    }

    func testSeparateFoodsNeverGetADish() {
        let meal = Meal(suggestions: ["Chicken and rice"], reading: reading(
            .separateFoods, 1, ingredients: ["Chicken"], foods: ["Rice", "Salad", "chicken"]))
        XCTAssertNil(meal.dish)
        XCTAssertEqual(meal.foods.map(\.name), ["Chicken", "Rice", "Salad"])
    }

    func testNoFoodInventsNothing() {
        let meal = Meal(suggestions: turkish, reading: reading(.noFood, 1, ingredients: ["Flower"]))
        XCTAssertTrue(meal.isEmpty)
    }

    func testNothingCountsTwice() {
        let meal = Meal(suggestions: turkish, reading: reading(
            .oneDish, 1, ingredients: ["LAHMACUN", "Onion", "onion", " "], foods: ["Onion", "lahmacun", "Ayran"]))
        XCTAssertEqual(meal.dish?.ingredients.map(\.name), ["Onion"])
        XCTAssertEqual(meal.foods.map(\.name), ["Ayran"])
    }

    func testDisagreementIsShown() throws {
        let another = Meal(suggestions: turkish, reading: reading(.oneDish, 3))
        XCTAssertEqual(another.dish?.name, "Lahmacun")
        XCTAssertTrue(try XCTUnwrap(another.dish?.doubt).contains("Pizza"))

        let own = Meal(suggestions: turkish, reading: reading(.oneDish, other: "Flammkuchen"))
        XCTAssertEqual(own.dish?.name, "Lahmacun")
        XCTAssertTrue(try XCTUnwrap(own.dish?.doubt).contains("Flammkuchen"))

        XCTAssertNotNil(Meal(suggestions: turkish, reading: reading(.oneDish)).dish?.doubt)
        XCTAssertNil(Meal(suggestions: turkish, reading: reading(.oneDish, other: "lahmacun")).dish?.doubt)
    }

    func testWithoutSuggestionsTheDishStaysAGroup() {
        let meal = Meal(suggestions: [], reading: reading(.oneDish, 2, ingredients: ["Egg", "Tomato"]))
        XCTAssertEqual(meal.dish?.name, "")
        XCTAssertNotNil(meal.dish?.doubt)
        XCTAssertEqual(meal.dish?.ingredients.count, 2)
        XCTAssertTrue(meal.foods.isEmpty)
    }

    func testEditing() throws {
        var meal = Meal(suggestions: turkish, reading: reading(
            .oneDish, 2, ingredients: ["Meat"], foods: ["Ayran"], unsure: ["Meat"]))
        let meat = try XCTUnwrap(meal.dish?.ingredients.first)
        meal.edit(meat.id, in: .ingredients) { $0.name = "Beef" }
        meal.name(dish: "Pide")
        XCTAssertNil(meal.dish?.doubt)

        meal.split()
        XCTAssertNil(meal.dish)
        XCTAssertEqual(meal.foods.map(\.name), ["Beef", "Ayran"], "The dish itself is gone, its parts count alone")

        meal.group(as: "Lahmacun")
        XCTAssertEqual(meal.dish?.ingredients.map(\.name), ["Beef", "Ayran"])
        XCTAssertTrue(meal.foods.isEmpty)

        meal[.ingredients].removeAll()
        meal.edit(meat.id, in: .ingredients) { $0.name = "Gone" }
        XCTAssertTrue(meal[.ingredients].isEmpty)
        meal.split()
        XCTAssertEqual(meal.foods.map(\.name), ["Lahmacun"], "A dish without ingredients stays as a food")
    }
}
