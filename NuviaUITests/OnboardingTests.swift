import XCTest

/// The way into the app without a profile. Runs on an empty diary kept in memory.
@MainActor
final class OnboardingTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(_ arguments: [String]) {
        app.launchArguments = arguments + [
            "-weightUnit", "kg", "-heightUnit", "cm", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
        ]
        app.launch()
    }

    private func assertExists(_ element: XCUIElement, _ message: String = "", line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 8), message, line: line)
    }

    private func button(containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    private func text(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func scroll(to element: XCUIElement) {
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
    }

    private var proceed: XCUIElement { app.buttons["primaryAction"].firstMatch }

    private func type(_ value: String, into title: String) {
        let field = app.textFields[title]
        assertExists(field)
        field.tap()
        field.typeText(value)
        proceed.tap()
    }

    func testProfileGivesATarget() {
        launch(["-empty", "YES"])
        assertExists(app.buttons["import"], "Both ways in are offered")
        XCTAssertFalse(app.buttons["tab-diary"].exists, "The app cannot be reached without a profile")
        XCTAssertFalse(app.buttons["Not Now"].exists)
        proceed.tap()

        assertExists(app.staticTexts["Step 1 of 9"])
        XCTAssertFalse(proceed.isEnabled, "An answer is needed")
        app.buttons["Male"].tap()
        assertExists(app.staticTexts["Step 2 of 9"], "A choice moves on by itself")
        let year = Calendar(identifier: .gregorian).component(.year, from: .now) - 40
        let wheels = app.pickerWheels
        assertExists(wheels.element(boundBy: 2))
        XCTAssertFalse(proceed.isEnabled, "The date shown first is nobody's answer")
        wheels.element(boundBy: 2).adjust(toPickerWheelValue: "\(year)")
        wheels.element(boundBy: 0).adjust(toPickerWheelValue: "January")
        wheels.element(boundBy: 1).adjust(toPickerWheelValue: "1")
        proceed.tap()
        type("180", into: "Height")
        type("132", into: "Current weight")

        // Back keeps the answers.
        assertExists(app.staticTexts["Step 5 of 9"])
        app.buttons["back"].tap()
        assertExists(app.staticTexts["Step 4 of 9"])
        XCTAssertEqual(app.textFields["Current weight"].value as? String, "132")
        proceed.tap()

        button(containing: "Sedentary").tap()
        assertExists(app.staticTexts["Step 6 of 9"])
        button(containing: "Lose weight").tap()
        type("122", into: "Target weight")

        // 10 × 132 + 6.25 × 180 − 5 × 40 + 5 = 2,250, × 1.2 = 2,700 kcal.
        assertExists(app.staticTexts["Step 8 of 9"])
        for (pace, calories) in [("0.25 kg", "2,425"), ("0.5 kg", "2,150"), ("0.75 kg", "1,875"), ("1 kg", "1,600")] {
            let option = button(containing: "\(pace) a week")
            assertExists(option)
            XCTAssertTrue(option.label.contains(calories), "\(pace): \(option.label)")
        }
        button(containing: "0.5 kg a week").tap()
        scroll(to: text(containing: "Approximately 20 weeks"))
        assertExists(text(containing: "Around 4.6 months"), "10 kg at 0.5 kg a week")

        proceed.tap()
        assertExists(app.staticTexts["Step 9 of 9"])
        XCTAssertTrue(proceed.label.contains("2,150"), proceed.label)
        proceed.tap()
        assertExists(app.buttons["tab-diary"], "The app opens")
        assertExists(
            app.descendants(matching: .any).matching(NSPredicate(format: "value CONTAINS 'of 2,150'")).firstMatch,
            "The accepted target is in use")
    }

    /// The demo profile: 80 kg, so a fast pace falls below the suggested minimum.
    func testCustomPaceIsKeptAndExplained() {
        launch(["-demo", "YES"])
        app.buttons["tab-profile"].tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Lose weight' OR label CONTAINS 'kg'")).firstMatch.tap()
        app.buttons["Edit"].tap()
        app.buttons["Goal and Pace"].tap()
        assertExists(app.staticTexts["Step 1 of 4"])
        proceed.tap()
        assertExists(app.staticTexts["Step 2 of 4"])
        proceed.tap()
        let custom = app.buttons["pace-custom"]
        assertExists(custom)
        scroll(to: custom)
        custom.tap()
        let slider = app.sliders["pace-slider"]
        scroll(to: slider)
        let faster = app.buttons["Faster"], warning = text(containing: "An aggressive pace that may be unsafe")
        XCTAssertEqual(slider.value as? String, "0.5 kg a week")
        for _ in 0..<10 { faster.tap() }
        XCTAssertEqual(slider.value as? String, "1 kg a week")
        XCTAssertFalse(warning.exists, "One kilogram is demanding, not aggressive")
        faster.tap()
        assertExists(warning)
        // The thumb stands near the middle now, at 1.05 of 2.5.
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5))
            .press(forDuration: 0.2, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5)))
        let value = slider.value as? String ?? ""
        XCTAssertNotEqual(value, "1.05 kg a week", "Dragging changes the pace")
        proceed.tap()
        assertExists(app.staticTexts["Step 4 of 4"])
        assertExists(text(containing: "Your choice: \(value)"), "The pace is not replaced: \(value)")
        assertExists(text(containing: "Safer"))
    }

    func testDeletingEverythingStartsAgain() {
        launch(["-demo", "YES"])
        app.buttons["tab-profile"].tap()
        let data = app.buttons["Data and Backup"]
        assertExists(data)
        scroll(to: data)
        data.tap()
        let delete = app.buttons["Delete All Data"]
        assertExists(delete)
        scroll(to: delete)
        delete.tap()
        app.alerts.buttons["Continue"].tap()
        let confirm = app.alerts.buttons["Delete Everything"]
        assertExists(confirm)
        confirm.tap()
        assertExists(app.buttons["import"], "Without a profile the start appears at once")
        XCTAssertFalse(app.buttons["tab-diary"].exists)
    }

    func testImportWithAProfileOpensTheApp() {
        launch(["-empty", "YES", "-backupFile", "valid"])
        let start = app.buttons["import"]
        assertExists(start)
        start.tap()
        assertExists(text(containing: "Your backup"))
        proceed.tap()
        assertExists(app.buttons["tab-diary"], "No questions are left")
        scroll(to: button(containing: "Menemen"))
        assertExists(button(containing: "Menemen"), "The diary was imported")
    }

    func testImportWithoutAProfileAsksTheQuestions() {
        launch(["-empty", "YES", "-backupFile", "noProfile"])
        let start = app.buttons["import"]
        assertExists(start)
        start.tap()
        assertExists(proceed)
        proceed.tap()
        let proceedAlert = app.alerts.buttons["Continue"]
        assertExists(proceedAlert)
        proceedAlert.tap()
        assertExists(app.staticTexts["Step 1 of 9"])
        XCTAssertFalse(app.buttons["tab-diary"].exists)
    }

    func testForeignFileIsRejected() {
        launch(["-empty", "YES", "-backupFile", "other"])
        let start = app.buttons["import"]
        assertExists(start)
        start.tap()
        assertExists(text(containing: "This file is not a Nuvia backup"))
        app.alerts.buttons["OK"].tap()
        XCTAssertTrue(start.isHittable, "Another file or a new profile can still be chosen")
    }
}
