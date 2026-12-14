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
        analyzeWithHybrid(as: "6-hybrid-dish")
    }

    /// Both stages must report something, whether or not Apple's model answers here.
    private func analyzeWithHybrid(as name: String) {
        guard !notice.exists else {
            XCTAssertTrue(notice.label.contains("Apple's model"), "The reason names the model: \(notice.label)")
            XCTAssertFalse(analyze.isEnabled)
            capture(name)
            return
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
    }

    /// Scrolls until the row is completely between the title and the pinned button. `isHittable` is
    /// not enough: it is also true when only an edge of the row is visible.
    private func reveal(_ element: XCUIElement) {
        let top = app.navigationBars.firstMatch.frame.maxY
        for _ in 0..<6 where element.frame.minY < top { app.swipeDown() }
        for _ in 0..<6 where element.frame.maxY > analyze.frame.minY { app.swipeUp(velocity: .slow) }
        // A tap during the last of the scrolling would only stop it.
        Thread.sleep(forTimeInterval: 1)
    }

    private func select(_ name: String) {
        reveal(model(name))
        model(name).tap()
        XCTAssertTrue(model(name).wait(for: \.isSelected, toEqual: true, timeout: 5))
        for other in ["apple", "siglip", "hybrid"] {
            XCTAssertEqual(model(other).isSelected, other == name, other)
        }
        XCTAssertTrue(analyze.label.hasSuffix(["apple": "Apple", "siglip": "SigLIP 2", "hybrid": "Hybrid"][name]!))
    }

    private func choosePhoto() {
        app.buttons["library"].tap()
        let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo,'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 120))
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
