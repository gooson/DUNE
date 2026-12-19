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
        addScreenshotAttachment(named: "inbody-import-choices")

        waitForElement("inbody-import-fixture").tap()
        XCTAssertTrue(waitForElement("inbody-review-screen").exists)
        addScreenshotAttachment(named: "inbody-review-measurements")
        let next = waitForElement("inbody-review-continue")
        XCTAssertTrue(next.isEnabled)
        next.tap()
        XCTAssertTrue(app.staticTexts["Past records include only the measurement date, weight, skeletal muscle mass, and body fat percentage."].waitForExistence(timeout: 5))
        let history = waitForElement("inbody-history-toggle-1")
        history.tap()
        addScreenshotAttachment(named: "inbody-past-selection")
        waitForElement("inbody-review-continue").tap()
        XCTAssertTrue(waitForElement("inbody-review-save").exists)
        let count = waitForElement("inbody-save-count")
        XCTAssertTrue(count.label.contains("2") || count.value as? String == "2" || app.staticTexts["2"].exists)
        addScreenshotAttachment(named: "inbody-save-destination")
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
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("inbody-region-muscle", maxSwipes: 6))
        XCTAssertTrue(waitForElement("inbody-region-muscle").exists)
        addScreenshotAttachment(named: "inbody-detail-muscle")

        let regionPicker = app.segmentedControls["inbody-region-muscle"].firstMatch
        XCTAssertTrue(regionPicker.waitForExistence(timeout: 5))
        regionPicker.buttons["Body Fat"].tap()
        XCTAssertTrue(waitForElement("inbody-region-fat").exists)
        addScreenshotAttachment(named: "inbody-detail-fat")

        XCTAssertTrue(app.scrollToHittableElementIfNeeded("inbody-view-trends", maxSwipes: 4, direction: .down))
        waitForElement("inbody-view-trends").tap()
        XCTAssertTrue(waitForElement("inbody-trend-screen").exists)
        XCTAssertFalse(app.staticTexts["Two measurements are needed to show a trend."].exists)
        addScreenshotAttachment(named: "inbody-two-record-trend")
    }
}
