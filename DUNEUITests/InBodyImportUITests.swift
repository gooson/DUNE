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

    /// Scroll until an element clears the translucent navigation and tab bars.
    /// XCUI may report a clipped row as hittable even when tapping its center hits the bar.
    private func revealFully(_ identifier: String, maxSwipes: Int = 16) -> XCUIElement {
        let target = element(identifier)
        let screen = app.windows.firstMatch.frame
        if screen.width > screen.height {
            let scroll = app.scrollViews.firstMatch
            for _ in 0..<maxSwipes {
                let viewport = scroll.frame.intersection(screen).insetBy(dx: 10, dy: 24)
                if target.exists, target.isHittable, viewport.contains(target.frame) { return target }
                // Expanded Duo uses a side rail and a native content scroll view.
                // Gesture directly within that scroll view to avoid the system rail.
                if target.exists, target.frame.midY < viewport.midY {
                    scroll.swipeDown(velocity: .slow)
                } else {
                    scroll.swipeUp(velocity: .slow)
                }
            }
            XCTFail("Could not reveal \(identifier) in expanded viewport: \(scroll.frame); target: \(target.frame)")
            return target
        }
        for _ in 0..<maxSwipes {
            let window = app.frame
            let navigation = app.navigationBars.firstMatch
            let tabBar = app.tabBars.firstMatch
            let top = navigation.exists ? navigation.frame.maxY + 12 : window.minY + 110
            let bottom = tabBar.exists ? tabBar.frame.minY - 12 : window.maxY - 85
            if target.exists, target.isHittable, target.frame.minY >= top, target.frame.maxY <= bottom {
                return target
            }
            let down = target.exists && target.frame.minY < top
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: down ? 0.38 : 0.64))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: down ? 0.65 : 0.37))
            from.press(forDuration: 0.12, thenDragTo: to)
        }
        XCTFail("Could not reveal \(identifier) clear of navigation and tab bars")
        return target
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
        let historyLink = revealFully("wellness-link-bodyhistory")
        XCTAssertTrue(element("wellness-inbody-latest").exists)
        addScreenshotAttachment(named: "inbody-saved-wellness")
        historyLink.tap()
        XCTAssertTrue(waitForElement("body-history-detail-screen").exists)
        XCTAssertTrue(waitForElement("body-history-inbody-row").exists)
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "body-history-inbody-row").count, 2)
        addScreenshotAttachment(named: "inbody-unified-body-history")
        waitForElement("body-history-inbody-row").tap()
        XCTAssertTrue(waitForElement("inbody-detail-screen").exists)
        XCTAssertTrue(revealFully("inbody-region-muscle", maxSwipes: 6).exists)
        XCTAssertTrue(app.staticTexts["Below"].exists)
        XCTAssertTrue(app.staticTexts["Above"].exists)
        addScreenshotAttachment(named: "inbody-detail-muscle")

        let regionPicker = app.segmentedControls["inbody-region-muscle"].firstMatch
        XCTAssertTrue(regionPicker.waitForExistence(timeout: 5))
        regionPicker.buttons["Body Fat"].tap()
        XCTAssertTrue(waitForElement("inbody-region-fat").exists)
        addScreenshotAttachment(named: "inbody-detail-fat")

        revealFully("inbody-view-trends", maxSwipes: 6).tap()
        XCTAssertTrue(waitForElement("inbody-trend-screen").exists)
        XCTAssertFalse(app.staticTexts["Two measurements are needed to show a trend."].exists)
        XCTAssertTrue(app.staticTexts["70.2 kg"].exists)
        addScreenshotAttachment(named: "inbody-two-record-trend")
    }
}
