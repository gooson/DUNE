@preconcurrency import XCTest

/// A synthetic report exercises the review and local-save path without camera, files, or HealthKit access.
@MainActor
final class InBodyImportUITests: UITestBaseCase {
    override var initialTabSelectionArgument: String? { "wellness" }
    override var additionalLaunchArguments: [String] {
        ["--uitest-inbody-import", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    func testFixtureImportReviewSaveDetailAndHistory() {
        navigateToWellness()
        let addMenu = waitForElement("wellness-toolbar-add", timeout: 15)
        addMenu.tap()
        waitForElement("wellness-menu-inbody-import").tap()
        XCTAssertTrue(waitForElement("inbody-import-screen").exists)

        waitForElement("inbody-import-fixture").tap()
        XCTAssertTrue(waitForElement("inbody-review-screen").exists)
        let next = waitForElement("inbody-review-continue")
        XCTAssertTrue(next.isEnabled)
        next.tap()
        XCTAssertTrue(app.staticTexts["Past records include only the measurement date, weight, skeletal muscle mass, and body fat percentage."].waitForExistence(timeout: 5))
        let history = waitForElement("inbody-history-toggle-1")
        history.tap()
        waitForElement("inbody-review-continue").tap()
        XCTAssertTrue(waitForElement("inbody-review-save").exists)
        addScreenshotAttachment(named: "inbody-reviewed-fixture")
        waitForElement("inbody-review-save").tap()
        XCTAssertTrue(element("inbody-import-screen").waitForNonExistence(timeout: 10))

        // The saved result is reachable from the Wellness body card.
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("wellness-inbody-latest", maxSwipes: 16))
        XCTAssertTrue(waitForElement("wellness-inbody-latest").exists)
        addScreenshotAttachment(named: "inbody-saved-wellness")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("wellness-link-bodyhistory", maxSwipes: 6, direction: .down))
        waitForElement("wellness-link-bodyhistory").tap()
        XCTAssertTrue(waitForElement("body-history-detail-screen").exists)
        XCTAssertTrue(waitForElement("body-history-inbody-row").exists)
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "body-history-inbody-row").count, 2)
        addScreenshotAttachment(named: "inbody-unified-body-history")
        waitForElement("body-history-inbody-row").tap()
        XCTAssertTrue(waitForElement("inbody-detail-screen").exists)
        XCTAssertTrue(waitForElement("inbody-region-muscle").exists)
        addScreenshotAttachment(named: "inbody-detail-muscle")

        let regionPicker = app.segmentedControls["inbody-region-muscle"].firstMatch
        XCTAssertTrue(regionPicker.waitForExistence(timeout: 5))
        regionPicker.buttons["Body Fat"].tap()
        XCTAssertTrue(waitForElement("inbody-region-fat").exists)
        addScreenshotAttachment(named: "inbody-detail-fat")

        app.buttons["View Trends"].tap()
        XCTAssertTrue(waitForElement("inbody-trend-screen").exists)
        XCTAssertFalse(app.staticTexts["Two measurements are needed to show a trend."].exists)
        addScreenshotAttachment(named: "inbody-two-record-trend")
    }
}
