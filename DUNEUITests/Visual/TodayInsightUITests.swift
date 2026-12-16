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
        if name.hasPrefix("T03") {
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
        capture("T22-today-insight-largest-text")
    }
}
