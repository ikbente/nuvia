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

    /// "diary", "progress", "recipes" or "profile", whatever the language.
    private func tab(_ name: String) { app.buttons["tab-\(name)"].tap() }

    /// Opens the Add menu and one of its actions.
    private func add(_ action: String) {
        app.buttons["add"].tap()
        let button = app.buttons["add-\(action)"]
        assertExists(button)
        button.tap()
    }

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
        add("search")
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

        tab("diary")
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

    /// Buttons at the bottom of a tab's screens must not end up behind the bottom bar.
    func testBottomButtonsStayAboveTheBar() {
        tab("recipes")
        app.segmentedControls.buttons["Recipes"].tap()
        let recipe = button(containing: "Mercimek")
        assertExists(recipe)
        recipe.tap()
        let log = app.buttons["primaryAction"]
        assertExists(log)
        XCTAssertLessThanOrEqual(log.frame.maxY, app.buttons["tab-recipes"].frame.minY, "Add to Diary is above the bar")
    }

    func testManualEntry() {
        add("search")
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
        tab("diary")
        let entry = button(containing: "Test snack")
        scroll(to: entry)
        assertExists(entry)
        XCTAssertTrue(entry.label.contains("123"), entry.label)
    }

    func testRecipeFromDish() {
        add("search")
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("ezogelin")
        let row = button(containing: "Ezogelin")
        assertExists(row)
        row.tap()
        let about = app.buttons["About This Food"]
        scroll(to: about)
        about.tap()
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
        tab("progress")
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

        tab("profile")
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
        let target = app.descendants(matching: .any).matching(NSPredicate(format: "value CONTAINS 'of 2,7'")).firstMatch
        tab("diary")
        assertExists(target, "The accepted target is in use")
    }

    func testLanguageSwitch() {
        tab("profile")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Language'")).firstMatch.tap()
        let french = app.buttons["Français"]
        assertExists(french)
        french.tap()
        let recipes = app.buttons["tab-recipes"]
        let inFrench = NSPredicate(format: "label == 'Recettes'")
        wait(for: [expectation(for: inFrench, evaluatedWith: recipes)], timeout: 8)
        XCTAssertEqual(app.buttons["tab-profile"].label, "Profil")
        add("search")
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
        tab("profile")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Langue'")).firstMatch.tap()
        app.buttons["Système"].firstMatch.tap()
        let inEnglish = NSPredicate(format: "label == 'Recipes'")
        wait(for: [expectation(for: inEnglish, evaluatedWith: recipes)], timeout: 8)
    }

    func testBottomBarOpensEverything() {
        for (name, title) in [("progress", "Progress"), ("recipes", "Recipes"), ("profile", "Profile"), ("diary", "Today")] {
            tab(name)
            assertExists(app.navigationBars[title], "\(name) opens")
            XCTAssertTrue(app.buttons["tab-\(name)"].isSelected)
        }
        app.buttons["add"].tap()
        for action in ["search", "scan", "quickCalories", "meal", "recipe", "water"] {
            assertExists(app.buttons["add-\(action)"], action)
        }
        app.buttons["add-water"].tap()
        app.buttons["add-meal"].tap()
        assertExists(app.navigationBars["New Meal"])
        app.navigationBars["New Meal"].buttons["Cancel"].tap()
        add("recipe")
        assertExists(app.navigationBars["New Recipe"])
    }

    func testQuickCalories() {
        add("quickCalories")
        let calories = app.textFields["Calories"]
        assertExists(calories)
        calories.typeText("432")
        app.buttons["primaryAction"].tap()
        let entry = button(containing: "Quick calories")
        scroll(to: entry)
        assertExists(entry)
        XCTAssertTrue(entry.label.contains("432"), entry.label)
    }

    func testFutureDaysCannotBeOpened() {
        let calendar = Calendar(identifier: .gregorian)
        let style = Date.FormatStyle(locale: Locale(identifier: "en_US")).month(.wide).day()
        func day(_ offset: Int) -> XCUIElement {
            let date = calendar.date(byAdding: .day, value: offset, to: .now)!.formatted(style)
            return app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", date)).firstMatch
        }
        assertExists(day(0))
        XCTAssertTrue(day(0).isEnabled && day(0).isSelected)
        // Tomorrow is in the strip unless today ends the week.
        if day(1).exists { XCTAssertFalse(day(1).isEnabled) }
        app.buttons["Choose Date"].tap()
        assertExists(app.datePickers.firstMatch)
        let tomorrow = app.datePickers.firstMatch.buttons.matching(
            NSPredicate(format: "label ENDSWITH %@", calendar.date(byAdding: .day, value: 1, to: .now)!.formatted(style))).firstMatch
        if tomorrow.exists { XCTAssertFalse(tomorrow.isEnabled) }
    }

    func testHabitIsCheckedOff() {
        let open = app.buttons["Mark Exercise as Done"]
        scroll(to: open)
        assertExists(open)
        open.tap()
        assertExists(app.buttons["Mark Exercise as Not Done"])
    }

    func testSavedMealIsLoggedAtOnce() {
        tab("recipes")
        let meal = button(containing: "Weekday breakfast")
        assertExists(meal)
        meal.tap()
        let confirm = app.buttons["primaryAction"]
        assertExists(confirm)
        confirm.tap()
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 8))
        tab("diary")
        for food in ["Banana", "Porridge"] {
            let entry = button(containing: food)
            scroll(to: entry)
            assertExists(entry, "Every food is an entry of its own")
        }
    }
}
