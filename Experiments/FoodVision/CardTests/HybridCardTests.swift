import XCTest

/// Corrects a written answer in every way the card offers.
@MainActor
final class HybridCardTests: XCTestCase {
    private let app = XCUIApplication()

    private var dish: XCUIElement { app.textFields["dishName"] }
    private func names(_ identifier: String) -> [String] {
        app.textFields.matching(identifier: identifier).allElementsBoundByIndex.map { $0.value as? String ?? "" }
    }

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.appearance = .light
    }

    func testCorrectingAMeal() {
        app.launch()
        XCTAssertTrue(dish.waitForExistence(timeout: 30))
        XCTAssertEqual(dish.value as? String, "Lahmacun")
        XCTAssertEqual(names("ingredient"), ["Viande hachée", "Persil"])
        XCTAssertEqual(names("separateFood"), ["Citron"])
        let unsure = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Unsure'"))
        XCTAssertEqual(unsure.count, 2)
        capture("card-1-result")

        unsure.element(boundBy: 1).tap()
        XCTAssertEqual(unsure.count, 1, "An ingredient can be accepted")

        app.buttons["Add ingredient"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "The new row is ready to type")
        app.typeText("Oignon\n")
        XCTAssertEqual(names("ingredient"), ["Viande hachée", "Persil", "Oignon"])

        app.buttons["Remove Persil"].tap()
        XCTAssertEqual(names("ingredient"), ["Viande hachée", "Oignon"])

        app.buttons["changeDish"].tap()
        app.buttons["Kıymalı pide"].tap()
        XCTAssertTrue(unsure.firstMatch.waitForNonExistence(timeout: 5), "The user's choice is certain")
        XCTAssertEqual(dish.value as? String, "Kıymalı pide")
        capture("card-2-corrected")

        app.buttons["changeDish"].tap()
        app.buttons["Not a dish"].tap()
        XCTAssertTrue(dish.waitForNonExistence(timeout: 5))
        XCTAssertEqual(names("separateFood"), ["Viande hachée", "Oignon", "Citron"])
        XCTAssertEqual(names("ingredient"), [])
        capture("card-3-separate")

        app.buttons["It is one dish"].tap()
        app.buttons["Lahmacun"].tap()
        XCTAssertTrue(dish.waitForExistence(timeout: 5))
        XCTAssertEqual(names("ingredient"), ["Viande hachée", "Oignon", "Citron"])
        XCTAssertEqual(names("separateFood"), [])
    }

    func testDarkAndLargeText() {
        XCUIDevice.shared.appearance = .dark
        app.launch()
        XCTAssertTrue(dish.waitForExistence(timeout: 30))
        capture("card-4-dark")
        app.terminate()

        XCUIDevice.shared.appearance = .light
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        app.launch()
        XCTAssertTrue(dish.waitForExistence(timeout: 30))
        capture("card-5-large-text")
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
