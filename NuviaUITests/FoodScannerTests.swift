import XCTest

/// The way from a scanned photo to the diary. Fixed results replace Apple's model, which does not
/// answer in the simulator; SigLIP 2 runs for real.
@MainActor
final class FoodScannerTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func openScanner(_ arguments: String...) {
        app.launchArguments = ["-demo", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + arguments
        app.launch()
        openScanner()
    }

    private func openScanner() {
        app.buttons["add"].tap()
        let scanner = app.buttons["add-photo"]
        assertExists(scanner)
        scanner.tap()
        assertExists(app.navigationBars["AI Food Scanner"])
    }

    private func button(containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    private func scroll(to element: XCUIElement) {
        // A row behind the bar or button at the bottom counts as hittable, but a tap there hits the bar.
        let limit = app.frame.maxY - 150
        var last = CGRect.null
        for _ in 0..<8 {
            let frame = element.exists ? element.frame : .null
            // The last row of a list may stay below the limit: then it no longer moves.
            if !frame.isNull, element.isHittable, frame.maxY < limit || frame == last { return }
            last = frame
            app.swipeUp(velocity: .slow)
        }
    }

    private func assertExists(_ element: XCUIElement, _ message: String = "", timeout: TimeInterval = 8, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), message, line: line)
    }

    private var total: String {
        app.descendants(matching: .any).matching(identifier: "scanTotal").firstMatch.label
    }

    func testDishIsCorrectedAndReachesTheDiaryOnlyAfterConfirmation() {
        openScanner("-scanResult", "dish")
        assertExists(app.buttons["primaryAction"])
        app.navigationBars["AI Food Scanner"].buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["primaryAction"].waitForNonExistence(timeout: 8))
        XCTAssertFalse(button(containing: "Lahmacun").exists, "Cancel stores nothing")

        openScanner()
        let dish = button(containing: "Lahmacun")
        assertExists(dish)
        let before = total
        dish.tap()
        let more = app.buttons["More"]
        assertExists(more)
        more.tap()
        app.navigationBars["Food"].buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["Food"].waitForNonExistence(timeout: 8))
        XCTAssertNotEqual(total, before, "The total follows the amount at once")

        app.buttons["primaryAction"].tap()
        XCTAssertTrue(app.navigationBars["AI Food Scanner"].waitForNonExistence(timeout: 8))
        for food in ["Lahmacun", "Lemon"] {
            let entry = button(containing: food)
            scroll(to: entry)
            assertExists(entry, food)
        }
        XCTAssertFalse(button(containing: "Parsley").exists, "Ingredients are not entries of their own")
    }

    func testUncertainFoodsHaveToBeDecidedFirst() {
        openScanner("-scanResult", "plate")
        let save = app.buttons["primaryAction"]
        assertExists(save)
        XCTAssertFalse(save.isEnabled)

        let confirm = app.buttons["confirm"].firstMatch
        for _ in 0..<4 where confirm.waitForExistence(timeout: 2) { confirm.tap() }
        XCTAssertFalse(save.isEnabled, "One food has no match")
        let unknown = button(containing: "Mystery sauce")
        scroll(to: unknown)
        unknown.tap()
        let remove = app.buttons["Remove"]
        scroll(to: remove)
        remove.tap()
        XCTAssertTrue(unknown.waitForNonExistence(timeout: 8))
        XCTAssertTrue(save.isEnabled)
    }

    func testSigLIPReadsAPhoto() {
        openScanner("-scanPhoto", "lahmacun", "-recognitionMethod", "siglip")
        let confirm = app.buttons["confirm"].firstMatch
        assertExists(confirm, timeout: 60)
        XCTAssertFalse(app.buttons["primaryAction"].isEnabled)
        confirm.tap()
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 8))
        XCTAssertTrue(app.buttons["primaryAction"].isEnabled)
    }

    /// Apple's model never answers in the simulator, so Hybrid has to fail visibly.
    func testFailureIsShownAndNeverReplacedByAnotherMethod() {
        openScanner("-scanPhoto", "lahmacun", "-recognitionMethod", "hybrid")
        let other = app.buttons["use-siglip"]
        assertExists(other, timeout: 90)
        XCTAssertFalse(app.buttons["primaryAction"].exists)
        scroll(to: other)
        other.tap()
        assertExists(app.buttons["confirm"].firstMatch, timeout: 60)
    }
}
