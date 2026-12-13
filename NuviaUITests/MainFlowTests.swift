import XCTest

/// Taps through the flows used every day, with demo data kept in memory.
@MainActor
final class MainFlowTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-demo", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
    }

    private func tab(_ name: String) { app.tabBars.buttons[name].tap() }

    private func button(containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    private func scroll(to element: XCUIElement) {
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
    }

    private func assertExists(_ element: XCUIElement, _ message: String = "", line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 8), message, line: line)
    }

    func testAddFoodThenDeleteAndUndo() {
        app.buttons["Add Food"].firstMatch.tap()
        let search = app.searchFields.firstMatch
        assertExists(search)
        search.tap()
        search.typeText("karniyarik")
        let row = button(containing: "Karnıyarık")
        assertExists(row, "Search without Turkish letters finds the dish")
        row.tap()
        app.buttons["More"].tap()
        let confirm = app.buttons["primaryAction"]
        assertExists(confirm)
        confirm.tap()

        tab("Diary")
        let entry = button(containing: "Karnıyarık")
        scroll(to: entry)
        assertExists(entry, "The entry is in the diary")
        XCTAssertTrue(entry.label.contains("1.5"), "The changed portion was saved: \(entry.label)")

        entry.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        let undo = app.buttons["Undo"]
        assertExists(undo)
        XCTAssertFalse(button(containing: "Karnıyarık").exists)
        undo.tap()
        assertExists(button(containing: "Karnıyarık"), "Undo brings the entry back")
    }

    func testManualEntry() {
        app.buttons["Add Food"].firstMatch.tap()
        let manual = app.buttons["Enter Manually"]
        assertExists(manual)
        manual.tap()
        let name = app.textFields["Food name"]
        assertExists(name)
        name.tap()
        name.typeText("Test snack\n")
        let calories = app.textFields["Calories"]
        scroll(to: calories)
        calories.tap()
        calories.typeText("123")
        app.buttons["primaryAction"].tap()
        tab("Diary")
        let entry = button(containing: "Test snack")
        scroll(to: entry)
        assertExists(entry)
        XCTAssertTrue(entry.label.contains("123"), entry.label)
    }

    func testRecipeFromDish() {
        tab("Foods")
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("ezogelin")
        let row = button(containing: "Ezogelin")
        assertExists(row)
        row.tap()
        let make = app.buttons["Make My Own Recipe"]
        scroll(to: make)
        make.tap()
        let name = app.textFields["Recipe name"]
        assertExists(name)
        scroll(to: app.buttons["Add Ingredients"])
        app.buttons["Add Ingredients"].tap()
        let ingredients = app.searchFields["Search foods"].firstMatch
        assertExists(ingredients)
        ingredients.tap()
        ingredients.typeText("havuc")
        let carrot = button(containing: "Carrot")
        assertExists(carrot)
        carrot.tap()
        app.navigationBars["Ingredient"].buttons["Save"].tap()
        let done = app.navigationBars["Add Ingredients"].buttons["Done"]
        assertExists(done)
        done.tap()
        scroll(to: button(containing: "Carrot"))
        assertExists(button(containing: "Carrot"), "The ingredient was added")
        app.navigationBars["New Recipe"].buttons["Save"].tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 8))
    }

    func testWeightAndGoals() {
        tab("Progress")
        let add = app.buttons["Add Weight"]
        scroll(to: add)
        add.tap()
        let field = app.textFields["Weight"]
        assertExists(field)
        // Tapping selects the old value, so typing replaces it.
        field.tap()
        field.typeText("77.7")
        app.navigationBars["Add Weight"].buttons["Save"].tap()
        assertExists(app.staticTexts["77.7"], "The new weight is shown")

        tab("Settings")
        button(containing: "Daily goals").tap()
        let calories = app.textFields["Calories"]
        assertExists(calories)
        calories.tap()
        calories.typeText("2300")
        app.navigationBars["Daily Goals"].buttons["Save"].tap()
        assertExists(button(containing: "2,300"), "The new goal is shown")
    }
}
