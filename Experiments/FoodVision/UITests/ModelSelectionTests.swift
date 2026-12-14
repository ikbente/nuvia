import XCTest

/// SigLIP 2 always runs in the simulator. Apple's model only runs when the simulator offers it, so the
/// steps that need it depend on what the app reports.
@MainActor
final class ModelSelectionTests: XCTestCase {
    private let app = XCUIApplication()

    private var analyze: XCUIElement { app.buttons["analyze"] }
    private var notice: XCUIElement { app.descendants(matching: .any)["unavailable"] }
    private func model(_ name: String) -> XCUIElement { app.buttons["model-\(name)"] }

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.appearance = .light
    }

    func testSwitchingModels() {
        app.launch()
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
        XCTAssertEqual(foods.count, 5, "Earlier answers stay for comparison")
        // The photo in the simulator's library shows no food.
        analyzeWithHybrid(as: "4-hybrid-no-food")

        // The selection and the photo survive leaving the app.
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(model("hybrid").waitForExistence(timeout: 10))
        XCTAssertTrue(model("hybrid").isSelected)
        XCTAssertTrue(app.images["selectedPhoto"].exists)

        select("apple")
        XCTAssertEqual(analyze.isEnabled, !notice.exists, "Apple's model can be used exactly when it reports no problem")
        XCUIDevice.shared.appearance = .dark
        // The colours change with an animation.
        Thread.sleep(forTimeInterval: 2)
        capture("5-dark")
    }

    func testHybridOnADish() throws {
        let photo = try XCTUnwrap(Bundle(for: Self.self).path(forResource: "lahmacun", ofType: "webp"))
        app.launchArguments = ["-photo", photo]
        app.launch()
        XCTAssertTrue(app.images["selectedPhoto"].waitForExistence(timeout: 20))
        select("hybrid")
        guard analyzeWithHybrid(as: "6-hybrid-dish") else { return }

        // Whatever the models answered, the result can be corrected.
        let foods = app.textFields.matching(identifier: "separateFood")
        if app.textFields["dishName"].exists {
            let ingredients = app.textFields.matching(identifier: "ingredient").count
            let before = foods.count
            app.buttons["changeDish"].tap()
            app.buttons["Not a dish"].tap()
            XCTAssertTrue(app.textFields["dishName"].waitForNonExistence(timeout: 5))
            XCTAssertEqual(foods.count, before + max(ingredients, 1), "The ingredients become separate foods")
            capture("7-hybrid-split")
        }
        let count = foods.count
        reveal(app.buttons["Add food"])
        app.buttons["Add food"].tap()
        app.typeText("Ayran\n")
        XCTAssertEqual(foods.count, count + 1)
        XCTAssertEqual(foods.element(boundBy: count).value as? String, "Ayran")
        capture("8-hybrid-edited")
    }

    /// True when Hybrid could combine a result.
    @discardableResult
    private func analyzeWithHybrid(as name: String) -> Bool {
        guard !notice.exists else {
            XCTAssertTrue(notice.label.contains("Apple's model"), "The reason names the model: \(notice.label)")
            XCTAssertFalse(analyze.isEnabled)
            capture(name)
            return false
        }
        analyze.tap()
        XCTAssertTrue(app.staticTexts["1. SigLIP 2"].waitForExistence(timeout: 10))
        capture(name + "-running")
        XCTAssertTrue(analyze.wait(for: \.isEnabled, toEqual: true, timeout: 240))
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "suggestion").count, 5)
        capture(name)
        app.swipeUp()
        capture(name + "-stages")
        app.swipeDown()
        return app.buttons["Add food"].exists
    }

    private func reveal(_ element: XCUIElement) {
        for _ in 0..<6 where !element.isHittable { app.swipeDown() }
        for _ in 0..<6 where !element.isHittable { app.swipeUp(velocity: .slow) }
    }

    private func select(_ name: String) {
        reveal(model(name))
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
