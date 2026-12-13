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

    func testProfileGivesATarget() {
        app.launchArguments = [
            "-empty", "YES", "-profileOffered", "NO", "-weightUnit", "kg", "-heightUnit", "cm", "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US",
        ]
        app.launch()
        let start = app.buttons["primaryAction"].firstMatch
        assertExists(app.staticTexts["A target made for you"], "The introduction is offered once")
        start.tap()

        let male = app.buttons["Male"]
        assertExists(male)
        male.tap()
        app.datePickers.firstMatch.buttons.firstMatch.tap()
        // Any other day of the month that is shown, 30 years ago.
        let calendar = Calendar(identifier: .gregorian)
        let shown = calendar.date(byAdding: .year, value: -30, to: .now)!
        let day = calendar.component(.day, from: shown) == 10 ? 11 : 10
        let month = shown.formatted(Date.FormatStyle(locale: Locale(identifier: "en_US")).month(.wide))
        let date = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "\(month) \(day)")).firstMatch
        assertExists(date, "A date of birth can be picked")
        date.tap()
        // A tap above the calendar closes it.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.26)).tap()

        let height = app.textFields["Height"]
        assertExists(height)
        height.tap()
        height.typeText("180")
        let weight = app.textFields["Current weight"]
        weight.tap()
        weight.typeText("80")
        app.buttons["primaryAction"].firstMatch.tap()

        let moderate = button(containing: "Moderately active")
        assertExists(moderate)
        moderate.tap()
        app.buttons["primaryAction"].firstMatch.tap()
        let maintain = button(containing: "Maintain weight")
        assertExists(maintain)
        maintain.tap()
        app.buttons["primaryAction"].firstMatch.tap()

        // Mifflin-St Jeor by hand: 10 × 80 + 6.25 × 180 − 5 × age + 5, then × 1.55, rounded by the app.
        assertExists(app.navigationBars["Your Target"])
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '2,7'")).firstMatch.exists)
        app.buttons["primaryAction"].firstMatch.tap()
        let target = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'of 2,7'")).firstMatch
        tab("Diary")
        assertExists(target, "The accepted target is in use")
    }

    func testLanguageSwitch() {
        tab("Settings")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Language'")).firstMatch.tap()
        let french = app.buttons["Français"]
        assertExists(french)
        french.tap()
        assertExists(app.tabBars.buttons["Réglages"], "Everything is rebuilt in French")
        tab("Aujourd’hui")
        app.buttons["Ajouter un aliment"].firstMatch.tap()
        let search = app.searchFields.firstMatch
        assertExists(search)
        search.tap()
        search.typeText("poulet roti")
        assertExists(button(containing: "Poulet rôti"), "Foods are found by their French names")
        // The search has the system's own close button, which follows the language at the next launch.
        app.buttons["Close"].firstMatch.tap()
        let close = app.buttons["Fermer"].firstMatch
        assertExists(close)
        close.tap()

        // Back, so that the choice does not reach other tests.
        tab("Réglages")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Langue'")).firstMatch.tap()
        app.buttons["Système"].firstMatch.tap()
        assertExists(app.tabBars.buttons["Settings"], "Back in the language of the system")
    }
}
