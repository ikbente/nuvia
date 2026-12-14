import XCTest

/// Runs in the simulator, which has no Apple model on GitHub's machines. SigLIP 2 does run there.
@MainActor
final class ModelSelectionTests: XCTestCase {
    private let app = XCUIApplication()

    private var analyze: XCUIElement { app.buttons["analyze"] }
    private var notice: XCUIElement { app.descendants(matching: .any)["unavailable"] }
    private func model(_ name: String) -> XCUIElement { app.buttons["model-\(name)"] }

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.appearance = .light
        app.launch()
    }

    func testSwitchingModels() {
        XCTAssertTrue(model("apple").waitForExistence(timeout: 20))
        XCTAssertTrue(model("apple").isSelected)
        XCTAssertFalse(analyze.isEnabled, "Nothing to analyze without a photo")
        capture("1-start")

        choosePhoto()
        capture("2-photo")

        select("siglip")
        XCTAssertFalse(notice.exists)
        analyze.tap()
        let foods = app.staticTexts.matching(identifier: "food")
        XCTAssertTrue(foods.firstMatch.waitForExistence(timeout: 90))
        XCTAssertEqual(foods.count, 5)
        capture("3-siglip")

        select("hybrid")
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        XCTAssertTrue(notice.label.contains("Not available yet"), notice.label)
        XCTAssertFalse(analyze.isEnabled, "Hybrid must not analyze anything yet")
        XCTAssertEqual(foods.count, 5, "Earlier answers stay for comparison")
        capture("4-hybrid")

        // The selection and the photo survive leaving the app.
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(model("hybrid").waitForExistence(timeout: 10))
        XCTAssertTrue(model("hybrid").isSelected)
        XCTAssertTrue(app.images["selectedPhoto"].exists)

        select("apple")
        XCTAssertEqual(analyze.isEnabled, !notice.exists, "Apple's model can be used exactly when it reports no problem")
        XCTAssertFalse(notice.exists && notice.label.contains("Not available yet"), "Apple's model is implemented")
        XCUIDevice.shared.appearance = .dark
        // The colours change with an animation.
        Thread.sleep(forTimeInterval: 2)
        capture("5-dark")
    }

    private func select(_ name: String) {
        if !model(name).isHittable { app.swipeUp() }
        if !model(name).isHittable { app.swipeDown() }
        model(name).tap()
        for other in ["apple", "siglip", "hybrid"] {
            XCTAssertEqual(model(other).isSelected, other == name, other)
        }
        XCTAssertTrue(analyze.label.hasSuffix(["apple": "Apple", "siglip": "SigLIP 2", "hybrid": "Hybrid"][name]!))
    }

    private func choosePhoto() {
        app.buttons["library"].tap()
        let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo,'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 30))
        photo.tap()
        XCTAssertTrue(app.images["selectedPhoto"].waitForExistence(timeout: 20))
        XCTAssertTrue(analyze.waitForExistence(timeout: 5))
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
