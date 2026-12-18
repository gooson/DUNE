@preconcurrency import XCTest

/// Focused, deterministic checks for the completed-day health trend fixture.
@MainActor
final class HealthTrendUITests: SeededUITestBaseCase {
    override var additionalLaunchArguments: [String] {
        ["--ui-health-trend-fixture", "--ui-design-map-sleep-insights", "--ui-t06-metric", "hrv",
         "--ui-disable-animations", "-AppleLanguages", "(en)",
         "-AppleLocale", "en_US", "-morningBriefingDisabled", "YES"]
    }

    override func waitForInitialScreenReady() throws {
        guard app.descendants(matching: .any)["metric-detail-screen-hrv"].firstMatch
            .waitForExistence(timeout: 15) else {
            throw VisualAudit.unavailable("Health trend HRV fixture did not open")
        }
    }

    func testHRVCompletedDaysShowsComparedAveragesAndRestoresTrendLine() {
        let summary = openComparison(category: "hrv")
        XCTAssertTrue(summary.staticTexts["23 recorded days"].exists)
        XCTAssertTrue(summary.staticTexts["5 recorded days"].exists)
        XCTAssertTrue(summary.staticTexts["Below previous average for 5 days"].exists)
        XCTAssertTrue(summary.staticTexts["Average difference · 13 ms"].exists)
        capture("health-trend-HRV-decrease")

        XCTAssertTrue(app.revealFullyVisible("trend-mode-compare", in: app.scrollViews["metric-detail-screen-hrv"].firstMatch))
        app.buttons["trend-mode-compare"].firstMatch.tap()
        XCTAssertTrue(summary.waitForNonExistence(timeout: 5),
                      "Tapping period averages again must restore the original chart")
        capture("health-trend-HRV-chart-restored")
    }

    func testMissingRecentDayShowsCollectionState() {
        relaunch(metric: "hrv", gap: true)
        let summary = openComparison(category: "hrv")
        XCTAssertTrue(summary.staticTexts["4 recorded days"].exists)
        XCTAssertTrue(summary.staticTexts["Collecting records"].exists)
        XCTAssertFalse(summary.staticTexts["Below previous average for 5 days"].exists)
        capture("health-trend-HRV-recent-gap")
    }

    func testSleepAndRestingHeartRateUseTheirOwnComparison() {
        for (metric, category, expectedChange) in [
            ("sleep", "sleep", "Average difference · 1h 40min"),
            ("rhr", "rhr", "Average difference · 7 bpm")
        ] {
            relaunch(metric: metric)
            let summary = openComparison(category: category)
            XCTAssertTrue(summary.staticTexts["23 recorded days"].exists, metric)
            XCTAssertTrue(summary.staticTexts["5 recorded days"].exists, metric)
            XCTAssertTrue(summary.staticTexts[expectedChange].exists, metric)
            capture("health-trend-\(metric)-comparison")
        }
    }

    func testAlertResponseOpensHistoricalMetricComparison() {
        var configuration = launchConfiguration
        configuration.additionalArguments = [
            "--ui-health-trend-fixture", "--ui-health-trend-alert-fixture",
            "--ui-open-notification-title", "Health Trend Route Fixture",
            "--ui-disable-animations", "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US", "-morningBriefingDisabled", "YES"
        ]
        launchApp(with: configuration)
        let summary = openComparison(category: "sleep", alreadyOpen: true)
        XCTAssertTrue(summary.staticTexts["23 recorded days"].exists)
        XCTAssertTrue(summary.staticTexts["5 recorded days"].exists)
        capture("health-trend-alert-to-sleep-detail")
    }

    func testInboxTrendRowOpensMetricDetail() {
        var configuration = launchConfiguration
        configuration.additionalArguments = [
            "--ui-health-trend-fixture", "--ui-health-trend-alert-fixture",
            "--ui-disable-animations", "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US", "-morningBriefingDisabled", "YES"
        ]
        launchApp(with: configuration)
        navigateToDashboard()
        app.buttons[AXID.dashboardToolbarNotifications].firstMatch.tap()
        let hub = app.descendants(matching: .any)[AXID.notificationHubScreen].firstMatch
        XCTAssertTrue(hub.waitForExistence(timeout: 8))
        let title = app.staticTexts["Health Trend Route Fixture"].firstMatch
        for _ in 0..<12 where !title.exists || !title.isHittable { hub.swipeUp() }
        XCTAssertTrue(title.exists && title.isHittable)
        capture("health-trend-inbox-row")
        title.tap()
        let summary = openComparison(category: "sleep", alreadyOpen: true)
        XCTAssertTrue(summary.staticTexts["5 recorded days"].exists)
        capture("health-trend-inbox-to-sleep-detail")
    }

    func testSettingsMasterAndMetricToggles() {
        var configuration = launchConfiguration
        configuration.additionalArguments = [
            "--ui-health-trend-fixture", "--ui-disable-animations",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-morningBriefingDisabled", "YES"
        ]
        launchApp(with: configuration)
        navigateToSettings()
        openSettingsCategory("settings-hub-alerts")
        openSettingsCategory("settings-link-healthAlerts")
        XCTAssertTrue(app.switches["HRV Anomaly"].firstMatch.waitForExistence(timeout: 5))
        guard let form = app.collectionViews.allElementsBoundByIndex.first(where: {
            $0.switches["HRV Anomaly"].exists
        }) else {
            return XCTFail("Health Alerts form did not open")
        }
        let master = app.switches["settings-health-trend-enabled"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("settings-health-trend-enabled", in: form))
        if master.value as? String == "1" { tapSettingsSwitch(master) }
        XCTAssertEqual(master.value as? String, "0")
        XCTAssertFalse(app.switches["settings-health-trend-hrv"].exists)
        capture("health-trend-settings-off")

        tapSettingsSwitch(master)
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "1"), object: master)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 5), .completed)
        XCTAssertTrue(app.revealFullyVisible("settings-health-trend-lock-values", in: form))
        XCTAssertEqual(app.switches["settings-health-trend-lock-values"].firstMatch.value as? String, "0")
        XCTAssertTrue(app.revealFullyVisible("settings-health-trend-hrv", in: form))
        let hrv = app.switches["settings-health-trend-hrv"].firstMatch
        XCTAssertTrue(hrv.waitForExistence(timeout: 5))
        let initialHRV = hrv.value as? String
        tapSettingsSwitch(hrv)
        XCTAssertNotEqual(hrv.value as? String, initialHRV)
        capture("health-trend-settings-metric-changed")
    }

    func testWellnessSleepSummaryLinksToMetricDetail() {
        var configuration = launchConfiguration
        configuration.additionalArguments = [
            "--ui-health-trend-fixture", "--ui-disable-animations",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-morningBriefingDisabled", "YES"
        ]
        launchApp(with: configuration)
        navigateToWellness()
        let sleep = app.descendants(matching: .any)["wellness-sleep-summary-card"].firstMatch
        XCTAssertTrue(sleep.waitForExistence(timeout: 15))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("wellness-sleep-summary-card", maxSwipes: 6))
        let badge = app.descendants(matching: .any)["health-trend-summary-sleep"].firstMatch
        XCTAssertTrue(badge.waitForExistence(timeout: 15))
        XCTAssertTrue(badge.label.contains("Below average for 5 days"))
        capture("health-trend-wellness-sleep-summary")
        app.buttons["wellness-hero-sleep"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["metric-detail-screen-sleep"].firstMatch
            .waitForExistence(timeout: 10))
    }

    func testTodayPinnedHRVShowsChangeAndOpensDetail() {
        var configuration = launchConfiguration
        configuration.additionalArguments = [
            "--ui-health-trend-fixture", "--ui-disable-animations",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-morningBriefingDisabled", "YES"
        ]
        launchApp(with: configuration)
        navigateToDashboard()
        let card = app.buttons["dashboard-metric-hrv"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("dashboard-metric-hrv", maxSwipes: 6))
        let badge = app.descendants(matching: .any)["health-trend-summary-hrv"].firstMatch
        XCTAssertTrue(badge.waitForExistence(timeout: 15))
        XCTAssertTrue(badge.label.contains("Below average for 5 days"))
        capture("health-trend-today-HRV-summary")
        card.tap()
        XCTAssertTrue(app.descendants(matching: .any)["metric-detail-screen-hrv"].firstMatch
            .waitForExistence(timeout: 10))
    }

    private func relaunch(metric: String, gap: Bool = false) {
        var configuration = launchConfiguration
        configuration.additionalArguments = [
            "--ui-health-trend-fixture", "--ui-design-map-sleep-insights", "--ui-t06-metric", metric,
            "--ui-disable-animations", "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US", "-morningBriefingDisabled", "YES"
        ] + (gap ? ["--ui-health-trend-gap"] : [])
        launchApp(with: configuration)
    }

    private func openComparison(category: String, alreadyOpen: Bool = false) -> XCUIElement {
        let screen = app.scrollViews["metric-detail-screen-\(category)"].firstMatch
        XCTAssertTrue(screen.waitForExistence(timeout: 15))
        let loading = app.progressIndicators["metric-detail-loading"].firstMatch
        _ = loading.waitForExistence(timeout: 1)
        XCTAssertTrue(loading.waitForNonExistence(timeout: 15))
        let summary = app.descendants(matching: .any)["trend-comparison-summary"].firstMatch
        if !alreadyOpen && !summary.waitForExistence(timeout: 1) {
            let compare = app.buttons["trend-mode-compare"].firstMatch
            XCTAssertTrue(compare.waitForExistence(timeout: 10))
            XCTAssertTrue(app.scrollToHittableElementIfNeeded("trend-mode-compare", maxSwipes: 5))
            compare.tap()
        }
        XCTAssertTrue(summary.waitForExistence(timeout: 10))
        XCTAssertTrue(app.revealFullyVisible("trend-comparison-summary", in: screen))
        return summary
    }

    private func capture(_ name: String) {
        addScreenshotAttachment(named: name)
        VisualAudit.capture(name)
    }

    private func tapSettingsSwitch(_ control: XCUIElement) {
        let viewport = app.windows.firstMatch.frame
        // The folded Duo's right system controls reserve a trailing 68pt rail.
        // Its AX switch still reports the full row rather than the inset control.
        let isDuoViewport = (viewport.width == 466 && viewport.height == 678)
            || (viewport.width > 900 && viewport.height < 700)
        let trailingInset: CGFloat = isDuoViewport ? 118 : control.frame.width * 0.1
        let x = 1 - trailingInset / control.frame.width
        control.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5)).tap()
    }
}
