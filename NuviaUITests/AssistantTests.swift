import XCTest

/// The assistant's screens. Prepared answers replace Apple's model, which does not answer in the
/// simulator.
@MainActor
final class AssistantTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func openAssistant(_ arguments: String...) {
        app.launchArguments = ["-demo", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + arguments
        app.launch()
        app.buttons["assistant"].firstMatch.tap()
        assertExists(app.navigationBars["AI Assistant"])
    }

    private func assertExists(_ element: XCUIElement, _ message: String = "", line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), message, line: line)
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func element(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    private func ask(_ question: String) {
        let field = element("question")
        assertExists(field)
        field.tap()
        field.typeText(question)
        app.buttons["send"].tap()
    }

    func testStarterQuestionShowsAnAnswerAndItsData() {
        openAssistant()
        app.buttons["starter-today"].tap()
        assertExists(element(containing: "Your day is going well"))
        let data = app.buttons["dataUsed"]
        assertExists(data, "The answer is complete")
        data.tap()
        assertExists(element(containing: "kcal eaten of"), "Shows what the model was told")
    }

    func testTypedQuestionKeepsTheFieldAboveTheKeyboard() {
        openAssistant()
        let field = element("question")
        assertExists(field)
        field.tap()
        let keyboard = app.keyboards.firstMatch
        assertExists(keyboard)
        XCTAssertLessThanOrEqual(field.frame.maxY, keyboard.frame.minY, "The field stays visible")
        field.typeText("What did I eat yesterday?")
        app.buttons["send"].tap()
        assertExists(element(containing: "You: What did I eat yesterday?"))
        assertExists(app.buttons["dataUsed"])
    }

    func testSuggestionReachesTheDiaryOnlyAfterConfirmation() {
        openAssistant()
        ask("What could I eat for dinner?")
        let add = app.buttons["addIdea"].firstMatch
        assertExists(add)
        add.tap()
        assertExists(app.navigationBars["Add Meal"])
        app.navigationBars["Add Meal"].buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Add Meal"].waitForNonExistence(timeout: 8))
        add.tap()
        let confirm = app.buttons["primaryAction"]
        assertExists(confirm)
        XCTAssertTrue(confirm.label.contains("Dinner"), confirm.label)
        confirm.tap()
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 8))
        assertExists(app.navigationBars["AI Assistant"], "The conversation is still there")
    }

    func testInventedFigureIsMarked() {
        openAssistant()
        ask("Please invent something")
        assertExists(element("unsupported"))
        XCTAssertTrue(element(containing: "999 g").exists)
    }

    func testUnavailableModelIsExplained() {
        openAssistant("-assistant", "off")
        assertExists(element("assistantUnavailable"))
        XCTAssertFalse(app.buttons["starter-today"].isEnabled)
    }

    func testFailedAnswerCanBeRepeated() {
        openAssistant("-assistant", "fail")
        app.buttons["starter-protein"].tap()
        assertExists(element(containing: "Test failure"))
        app.buttons["Try Again"].tap()
        assertExists(element(containing: "Test failure"))
    }

    /// One conversation of six messages, each building on the one before.
    func testConversationFollowsOnFromEachMessage() {
        openAssistant()
        ask("Hello")
        assertExists(element(containing: "How can I help"))
        XCTAssertFalse(app.buttons["dataUsed"].exists, "A greeting reads no data")

        ask("How is my day going?")
        assertExists(element(containing: "Would you like a meal idea"))

        ask("Yes")
        assertExists(app.buttons["addIdea"].firstMatch, "Yes accepts the offer")

        ask("Can you make it higher in protein?")
        assertExists(element(containing: "protein portion bigger"))

        ask("How many calories does that have?")
        assertExists(element(containing: "Total"))

        ask("Thanks")
        assertExists(element(containing: "How can I help"), "Thanks gets a short reply")
        XCTAssertFalse(element(containing: "Test failure").exists)
    }

    func testDeclinedWeightQuestionGetsNuviasEstimate() {
        openAssistant("-assistant", "decline")
        ask("In 30 days, how much weight would I lose if I eat 1560 kcal every day?")
        assertExists(element("forecastCard"))
        XCTAssertTrue(element("nuviaAnswer").exists, "Says that Apple's model declined")
        XCTAssertTrue(element(containing: "rough estimate").exists)
        XCTAssertFalse(element(containing: "Blocked by Apple").exists, "No error instead of the estimate")
    }

    func testConversationsSurviveARestartAndCanBeDeleted() {
        openAssistant()
        app.buttons["starter-week"].tap()
        assertExists(app.buttons["dataUsed"])
        app.terminate()

        openAssistant("-conversations", "keep")
        assertExists(element(containing: "You: What stands out in my last week?"), "Today's conversation goes on")
        XCTAssertFalse(app.buttons["dataUsed"].exists, "What the model was told is not stored")
        app.buttons["Conversations"].tap()
        let old = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Why is fiber good for me?")).firstMatch
        assertExists(old)
        old.tap()
        assertExists(element(containing: "Fiber feeds the bacteria"))

        app.buttons["Conversations"].tap()
        assertExists(old)
        old.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        assertExists(app.buttons["starter-today"], "A deleted conversation is closed")
    }
}
