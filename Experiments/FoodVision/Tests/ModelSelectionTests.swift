import XCTest

/// Runs in the simulator, which has no AI model on GitHub's machines. So this covers selecting
/// and the unavailable states; only an iPhone can show that recognition works.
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

        for name in ["siglip", "hybrid"] {
            select(name)
            XCTAssertTrue(notice.waitForExistence(timeout: 5))
            XCTAssertTrue(notice.label.contains("Not available yet"), notice.label)
            XCTAssertFalse(analyze.isEnabled, "\(name) must not analyze anything yet")
            capture("3-\(name)")
        }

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
        capture("4-dark")
    }

    private func select(_ name: String) {
        if !model(name).isHittable { app.swipeUp() }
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
