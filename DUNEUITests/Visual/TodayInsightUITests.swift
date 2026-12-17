@preconcurrency import XCTest

@MainActor
final class TodayInsightUITests: SeededUITestBaseCase {
    override var initialTabSelectionArgument: String? { "today" }

    override var additionalLaunchArguments: [String] {
        ["--ui-today-brief-fixture", "--ui-today-insight-fixture",
         "--ui-reset-weekly-workout-plan", "--ui-dashboard-hour", "13",
         "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR",
         "-morningBriefingDisabled", "YES", "--ui-test-theme", "desertWarm", "--ui-test-style", "light"]
    }

    override var additionalLaunchEnvironment: [String: String] {
        ["DUNE_UI_VITAL_SOURCE": "today-brief"]
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func capture(_ name: String) {
        if name.hasPrefix("T03"), !name.hasSuffix("timeline-preview") {
            XCTAssertTrue(app.scrollToHittableElementIfNeeded("today-brief-evidence-link", maxSwipes: 8))
        }
        if VisualAudit.isEnabled {
            VisualAudit.capture(name)
        } else {
            addScreenshotAttachment(named: name)
        }
    }

    private func openEvidence() {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("today-brief-evidence-link", maxSwipes: 8))
        let button = app.buttons["today-brief-evidence-link"].firstMatch
        (button.exists && button.isHittable ? button : element("today-brief-evidence-link")).tap()
        XCTAssertTrue(element("today-insight-evidence-cutoff").waitForExistence(timeout: 8))
    }

    func testMidnightEmptyInsightAndTimelineInDarkAppearance() {
        var configuration = launchConfiguration
        let replacements = ["--ui-dashboard-hour": "2", "--ui-test-style": "dark"]
        for (option, value) in replacements {
            if let index = configuration.additionalArguments.firstIndex(of: option) {
                configuration.additionalArguments[index + 1] = value
            }
        }
        configuration.additionalArguments += ["--ui-dashboard-minute", "20", "--ui-today-brief-no-plan"]
        configuration.additionalEnvironment["DUNE_UI_VITAL_SOURCE"] = "today-brief-empty-today"
        launchApp(with: configuration)

        let scroll = app.scrollViews["dashboard-root-scroll"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("today-insight-card", in: scroll))
        XCTAssertTrue(element("today-date-sleep").waitForExistence(timeout: 10))
        XCTAssertFalse(element("today-brief-sleep").exists,
                       "Missing sleep must remain a status, not a zero measurement")
        capture("T03-today-visual-empty-0220-dark-insight")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("today-timeline-open", maxSwipes: 8))
        XCTAssertTrue(element("today-timeline-dial-preview").exists)
        XCTAssertTrue(element("today-timeline-now").exists)
        capture("T03-today-visual-empty-0220-dark-timeline-preview")
        openEvidence()
        XCTAssertTrue(element("today-insight-evidence-cutoff").exists)
        capture("T22-today-visual-empty-0220-dark-evidence")

        let navigationBack = app.navigationBars.buttons.firstMatch
        let back = navigationBack.exists ? navigationBack : app.buttons["BackButton"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.tap()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("today-timeline-open", maxSwipes: 8))
        app.buttons["today-timeline-open"].firstMatch.tap()
        XCTAssertTrue(element("today-timeline-empty").waitForExistence(timeout: 10),
                      "02:20 fixture must have no timed or untimed records")
        XCTAssertTrue(element("today-timeline-dial-detail").exists)
        XCTAssertTrue(element("today-timeline-now").exists)
        XCTAssertFalse(element("today-timeline-timed").exists)
        capture("T24-today-visual-empty-0220-dark-timeline")
    }

    func testWorkoutPendingThenConfirmedEvidence() {
        var configuration = launchConfiguration
        configuration.additionalArguments.append("--ui-today-insight-pending")
        launchApp(with: configuration)

        let pending = element("today-insight-pending")
        XCTAssertTrue(pending.waitForExistence(timeout: 12))
        XCTAssertFalse(element("today-insight-workout").exists,
                       "A terminal workout signal must not appear as a confirmed record")
        capture("T03-today-insight-workout-pending")
        openEvidence()
        capture("T22-today-insight-workout-pending")

        launchApp()
        let workout = element("today-insight-workout")
        XCTAssertTrue(workout.waitForExistence(timeout: 12))
        XCTAssertFalse(element("today-insight-pending").exists)
        capture("T03-today-insight-workout-confirmed")
        openEvidence()
        capture("T22-today-insight-workout-confirmed")
    }

    func testEveningActivityAndEvidence() {
        var configuration = launchConfiguration
        if let hourIndex = configuration.additionalArguments.firstIndex(of: "--ui-dashboard-hour") {
            configuration.additionalArguments[hourIndex + 1] = "20"
        }
        launchApp(with: configuration)

        let activity = element("today-insight-activity")
        XCTAssertTrue(activity.waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "8,426"))
            .firstMatch.waitForExistence(timeout: 12))
        XCTAssertFalse(element("today-insight-pending").exists)
        capture("T03-today-insight-evening-activity")
        openEvidence()
        XCTAssertTrue(element("today-brief-sleep-average").exists)
        capture("T22-today-insight-evening-activity")
    }

    func testFailedInsightCanRetry() {
        var configuration = launchConfiguration
        configuration.additionalArguments.append("--ui-today-insight-error")
        launchApp(with: configuration)

        XCTAssertTrue(element("today-insight-error").waitForExistence(timeout: 12))
        let retry = app.buttons["today-insight-retry"].firstMatch
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        capture("T03-today-insight-query-failed")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("today-insight-retry", maxSwipes: 8))
        retry.tap()
        XCTAssertTrue(element("today-insight-workout").waitForExistence(timeout: 12),
                      "A successful retry should replace the error with confirmed evidence")
        XCTAssertFalse(element("today-insight-error").exists)
        capture("T03-today-insight-retried")
        openEvidence()
        capture("T22-today-insight-retried")
    }

    func testWorkoutInsightRemainsAvailableWithoutDashboardMetrics() {
        var configuration = launchConfiguration
        configuration.additionalArguments.append("--ui-today-insight-empty-dashboard")
        launchApp(with: configuration)

        XCTAssertTrue(element("today-insight-workout").waitForExistence(timeout: 12))
        XCTAssertTrue(element("dashboard-empty-state").exists)
        capture("T03-today-insight-workout-without-metrics")
        openEvidence()
        capture("T22-today-insight-workout-without-metrics")
    }

    func testLargestTextKeepsEvidenceReachable() {
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        launchApp(with: configuration)

        XCTAssertTrue(element("today-insight-workout").waitForExistence(timeout: 12))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("today-brief-evidence-link", maxSwipes: 12))
        capture("T03-today-insight-largest-text")
        openEvidence()
        let title = element("today-insight-evidence-title")
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertTrue(title.isHittable)
        XCTAssertEqual(title.label, "Measurement Evidence")
        if app.windows.firstMatch.frame.width < 500 {
            XCTAssertGreaterThan(title.frame.height, 70, "The complete title should wrap at the largest size")
        }
        capture("T22-today-insight-largest-text")
    }

    func testNaturalThemesLight() throws { try captureThemeMatrix(["desertWarm", "oceanCool", "forestGreen"], style: "light") }
    func testNaturalThemesDark() throws { try captureThemeMatrix(["desertWarm", "oceanCool", "forestGreen"], style: "dark") }
    func testSeasonalThemesLight() throws { try captureThemeMatrix(["sakuraCalm", "arcticDawn", "solarPop"], style: "light") }
    func testSeasonalThemesDark() throws { try captureThemeMatrix(["sakuraCalm", "arcticDawn", "solarPop"], style: "dark") }
    func testArtistThemesLight() throws { try captureThemeMatrix(["contourAtlas", "waterLilies", "patisserie"], style: "light") }
    func testArtistThemesDark() throws { try captureThemeMatrix(["contourAtlas", "waterLilies", "patisserie"], style: "dark") }
    func testMaritimeAndRedThemesLight() throws { try captureThemeMatrix(["crimsonWake", "quietHand", "redBreath"], style: "light") }
    func testMaritimeAndRedThemesDark() throws { try captureThemeMatrix(["crimsonWake", "quietHand", "redBreath"], style: "dark") }

    private func captureThemeMatrix(_ themes: [String], style: String) throws {
        try XCTSkipUnless(VisualAudit.isEnabled, "Run with the DesignCapture test plan")

        for theme in themes {
            captureTheme(theme, style: style, empty: false)
            captureTheme(theme, style: style, empty: true)
        }
    }

    private func captureTheme(_ theme: String, style: String, empty: Bool) {
        var configuration = launchConfiguration
        let settings = ["--ui-test-theme": theme, "--ui-test-style": style, "--ui-dashboard-hour": empty ? "0" : "8"]
        for (option, value) in settings {
            if let index = configuration.additionalArguments.firstIndex(of: option) {
                configuration.additionalArguments[index + 1] = value
            }
        }
        if empty {
            configuration.additionalArguments += ["--ui-dashboard-minute", "20", "--ui-today-brief-no-plan"]
            configuration.additionalEnvironment["DUNE_UI_VITAL_SOURCE"] = "today-brief-empty-today"
        }
        launchApp(with: configuration)

        let state = empty ? "midnight" : "measured"
        let name = "today-insight-theme-\(theme)-\(style)-\(state)"
        let scroll = app.scrollViews["dashboard-root-scroll"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("today-insight-card", in: scroll), name)
        XCTAssertTrue(element("today-brief-heading").isHittable, name)
        XCTAssertTrue(element("today-brief-evidence-link").isHittable, name)
        if empty {
            let status = element("today-date-sleep")
            XCTAssertTrue(status.waitForExistence(timeout: 8), name)
            XCTAssertTrue(status.label.contains("오늘 수면과 HRV 기록이 아직 없어요."), status.label)
            XCTAssertFalse(element("today-brief-hrv-missing").exists, name)
            XCTAssertFalse(element("today-brief-no-plan").exists, name)
        } else {
            XCTAssertTrue(element("today-brief-sleep").exists, name)
            XCTAssertTrue(element("today-brief-sleep-interpretation").exists, name)
        }
        VisualAudit.capture("T03-\(name)")
        if empty == (style == "dark") {
            openEvidence()
            VisualAudit.capture("T22-\(name)")
        }
    }
}
