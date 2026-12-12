@preconcurrency import XCTest

/// Synthetic HealthKit provenance coverage. The fixture is enabled only by --uitesting.
@MainActor
final class WellnessVitalSourceUITests: SeededUITestBaseCase {
    override var initialTabSelectionArgument: String? { "wellness" }

    override var additionalLaunchArguments: [String] {
        ["-morningBriefingDisabled", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + VisualAudit.crimsonWakeArguments
    }

    override var additionalLaunchEnvironment: [String: String] {
        ["DUNE_UI_VITAL_SOURCE": "current"]
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func openRange(_ metric: String) {
        navigateToWellness()
        let rowID = "wellness-vital-source-row-\(metric)"
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(rowID, maxSwipes: 16), "\(metric) entry must remain reachable")
        element(rowID).tap()
        XCTAssertTrue(element("vital-source-range-\(metric)").waitForExistence(timeout: 8), "\(metric) personal range must open")
    }

    private func openSources() {
        let buttonID = "vital-source-open-sources"
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(buttonID, maxSwipes: 12), "Source disclosure must be reachable")
        element(buttonID).tap()
        XCTAssertTrue(element("vital-source-sources").waitForExistence(timeout: 8), "Measurement source page must open")
    }

    private func tapNativeBack() {
        let native = app.buttons["BackButton"].firstMatch
        if native.exists && native.isHittable {
            native.tap()
            return
        }
        let bar = app.navigationBars.firstMatch
        let back = bar.buttons.element(boundBy: 0)
        XCTAssertTrue(back.waitForExistence(timeout: 5) && back.isHittable, "Native Back must be available")
        back.tap()
    }

    private func launchFixture(_ state: String) {
        var configuration = launchConfiguration
        configuration.additionalEnvironment["DUNE_UI_VITAL_SOURCE"] = state
        if state == "empty" {
            configuration.shouldSeedMockData = false
            configuration.scenario = .empty
        }
        launchApp(with: configuration)
    }

    private func assertSourceAndTime(_ sourceFragment: String, rowID: String) {
        let row = element(rowID)
        XCTAssertTrue(row.waitForExistence(timeout: 5), "\(rowID) must be disclosed")
        let source = row.staticTexts["vital-source-record-source"].firstMatch
        let time = row.staticTexts["vital-source-record-time"].firstMatch
        XCTAssertTrue(source.exists && source.label.contains(sourceFragment),
                      "Source name must be visible in \(rowID)")
        XCTAssertTrue(time.exists && time.label.contains(":"),
                      "Measurement time must be visible in \(rowID)")
    }

    private func captureState(_ name: String) {
        if VisualAudit.isEnabled {
            VisualAudit.capture(name)
        } else {
            addScreenshotAttachment(named: name)
        }
    }

    private func alignSummaryRowsForCapture() {
        let heading = element("wellness-vital-source-summary")
        let lastRow = element("wellness-vital-source-row-sleep")
        XCTAssertTrue(heading.waitForExistence(timeout: 8))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("wellness-vital-source-row-sleep", maxSwipes: 16))

        let scroll = app.scrollViews.firstMatch
        let window = app.windows.firstMatch.frame
        let visibleScroll = scroll.frame.intersection(window)
        let navigation = app.navigationBars.firstMatch
        let tabBar = app.tabBars.firstMatch
        let top = max(visibleScroll.minY, navigation.exists ? navigation.frame.maxY : visibleScroll.minY) + 8
        let bottomBar = tabBar.exists && tabBar.frame.midY > window.midY && tabBar.frame.width > window.width / 2
            ? tabBar.frame.minY : visibleScroll.maxY
        let bottom = min(visibleScroll.maxY, bottomBar) - 12

        for _ in 0..<6 {
            let displacement: CGFloat
            if lastRow.frame.maxY > bottom {
                displacement = -max(64, min(190, lastRow.frame.maxY - bottom + 16))
            } else if heading.frame.minY < top {
                displacement = max(64, min(190, top - heading.frame.minY + 12))
            } else {
                break
            }
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: displacement)),
                        withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTAssertGreaterThanOrEqual(heading.frame.minY, top, "The heading must clear the navigation bar")
        XCTAssertLessThanOrEqual(lastRow.frame.maxY, bottom, "All three rows must clear the floating tab bar")
    }

    func testCurrentHRVRangeSourceAndBack() {
        navigateToWellness()
        alignSummaryRowsForCapture()
        captureState("H01-vital-source-current-Wellness-rows")
        openRange("hrv")
        XCTAssertTrue(element("vital-source-state-ready").waitForExistence(timeout: 8))
        XCTAssertEqual(element("vital-source-state-ready").label, "Middle 80% of measured days in the last 28 days")
        XCTAssertTrue(element("vital-source-latest-value").label.contains("44"), "Latest HRV fixture is 44 ms")
        XCTAssertTrue(element("vital-source-latest-time").exists, "Latest measurement time must be shown")
        XCTAssertTrue(element("vital-source-week-chart").exists, "Seven-day history must be visible")
        XCTAssertTrue(element("vital-source-coverage").label.contains("23 of 28"), "Measured-day count must exclude five missing days")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("vital-source-day-3", maxSwipes: 8))
        let missingDay = element("vital-source-day-3")
        XCTAssertGreaterThanOrEqual(missingDay.frame.height, 44)
        missingDay.tap()
        XCTAssertTrue(element("vital-source-selected-empty").waitForExistence(timeout: 5),
                      "The fixture's missing day must not invent an HRV reading")
        captureState("H01-vital-source-HRV-missing-day")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("vital-source-day-6", maxSwipes: 8))
        element("vital-source-day-6").tap()
        XCTAssertTrue(element("vital-source-selected-reading").waitForExistence(timeout: 5))
        captureState("H01-vital-source-HRV-current-range")

        openSources()
        assertSourceAndTime("Apple Watch", rowID: "vital-source-adopted")
        assertSourceAndTime("Sleep App", rowID: "vital-source-overlapping")
        XCTAssertTrue(element("vital-source-record-received").exists)
        XCTAssertTrue(app.staticTexts["Received time unavailable"].exists)
        captureState("H01-vital-source-HRV-current-sources")

        tapNativeBack()
        XCTAssertTrue(element("vital-source-range-hrv").waitForExistence(timeout: 5))
        tapNativeBack()
        XCTAssertTrue(element("wellness-vital-source-row-hrv").waitForExistence(timeout: 5))
    }

    func testCurrentRHRAndSleepRoutes() {
        for (metric, expectedValue) in [("rhr", "55"), ("sleep", "7h")] {
            openRange(metric)
            XCTAssertTrue(element("vital-source-state-ready").waitForExistence(timeout: 8))
            XCTAssertTrue(element("vital-source-latest-value").label.contains(expectedValue), "\(metric) latest value must match synthetic fixture")
            XCTAssertTrue(element("vital-source-week-chart").exists)
            if metric == "sleep" {
                XCTAssertTrue(app.scrollToHittableElementIfNeeded("vital-source-day-3", maxSwipes: 8))
                element("vital-source-day-3").tap()
                XCTAssertTrue(element("vital-source-selected-empty").waitForExistence(timeout: 5),
                              "A missing sleep day remains blank")
                captureState("H01-vital-source-sleep-missing-day")
                XCTAssertTrue(app.scrollToHittableElementIfNeeded("vital-source-day-6", maxSwipes: 8))
                element("vital-source-day-6").tap()
                XCTAssertTrue(element("vital-source-selected-reading").waitForExistence(timeout: 5))
            }
            captureState("H01-vital-source-\(metric)-current-range")
            openSources()
            assertSourceAndTime("Apple Watch", rowID: "vital-source-adopted")
            captureState("H01-vital-source-\(metric)-current-sources")
            tapNativeBack()
            tapNativeBack()
            XCTAssertTrue(element("wellness-vital-source-row-\(metric)").waitForExistence(timeout: 5))
        }
    }

    func testFormingBaselineStillExposesHistoryAndSource() {
        launchFixture("forming")
        openRange("hrv")
        XCTAssertTrue(element("vital-source-state-forming").waitForExistence(timeout: 8))
        XCTAssertTrue(element("vital-source-week-chart").exists)
        XCTAssertTrue(element("vital-source-coverage").exists)
        captureState("H01-vital-source-HRV-forming-range")
        openSources()
        captureState("H01-vital-source-HRV-forming-sources")
    }

    func testOldReadingShowsStaleStateAndRetainsSource() {
        launchFixture("stale")
        openRange("hrv")
        XCTAssertTrue(element("vital-source-state-stale").waitForExistence(timeout: 8))
        XCTAssertTrue(element("vital-source-latest").exists, "Old measurement must keep its actual reading")
        captureState("H01-vital-source-HRV-stale-range")
        openSources()
        captureState("H01-vital-source-HRV-stale-sources")
    }

    func testMissingReadingStillOpensRangeAndSources() {
        launchFixture("empty")
        for metric in ["hrv", "rhr", "sleep"] {
            openRange(metric)
            XCTAssertTrue(element("vital-source-state-empty").waitForExistence(timeout: 8))
            captureState("H01-vital-source-\(metric)-empty-range")
            openSources()
            captureState("H01-vital-source-\(metric)-empty-sources")
            tapNativeBack()
            tapNativeBack()
        }
    }
}
