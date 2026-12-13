@preconcurrency import XCTest

/// Opt-in fixture keeps the energy estimate independent of the tester's Health data and clock.
@MainActor
final class TodayEnergyUITests: SeededUITestBaseCase {
    override var initialTabSelectionArgument: String? { "today" }

    override var additionalLaunchArguments: [String] {
        ["--ui-today-timeline-fixture", "--ui-today-energy-fixture",
         "--ui-reset-weekly-workout-plan", "-morningBriefingDisabled", "YES",
         "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
            + VisualAudit.crimsonWakeArguments
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func assertUnavailable(_ message: String, timeout: TimeInterval = 8) {
        let unavailable = element("today-energy-unavailable")
        XCTAssertTrue(unavailable.waitForExistence(timeout: timeout))
        let ready = NSPredicate(format: "label CONTAINS[c] %@", message)
        XCTAssertEqual(XCTWaiter.wait(for: [
            XCTNSPredicateExpectation(predicate: ready, object: unavailable)
        ], timeout: timeout), .completed)
        XCTAssertFalse(element("today-energy-estimate").exists)
    }

    private func capture(_ name: String) {
        if VisualAudit.isEnabled { VisualAudit.capture(name) }
        else { addScreenshotAttachment(named: name) }
    }

    private func tap(_ identifier: String, timeout: TimeInterval = 10) {
        let target = element(identifier)
        XCTAssertTrue(target.waitForExistence(timeout: timeout), "Missing \(identifier)")
        let scroll = app.scrollViews["today-energy-scroll"].firstMatch
        XCTAssertTrue(app.revealFullyVisible(identifier, in: scroll, maxMoves: 8),
                      "Cannot reach \(identifier)")
        target.auditTap()
    }

    private func back() {
        let explicit = app.buttons["BackButton"].firstMatch
        let navigation = app.navigationBars.buttons.firstMatch
        let button = explicit.exists && explicit.isHittable ? explicit : navigation
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.auditTap()
    }

    private func openEnergy() {
        navigateToDashboard()
        let open = element("today-energy-open")
        XCTAssertTrue(open.waitForExistence(timeout: 12))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("today-energy-open", maxSwipes: 8))
        capture("T03-Today-energy-preview")
        open.auditTap()
        XCTAssertTrue(element("today-energy-detail").waitForExistence(timeout: 10))
    }

    func testEnergyEstimatePeriodsInputsAndSourceRoundTrip() {
        openEnergy()
        let estimate = element("today-energy-estimate")
        XCTAssertTrue(estimate.waitForExistence(timeout: 10))
        XCTAssertFalse(estimate.label.isEmpty)
        XCTAssertTrue(element("today-energy-chart").waitForExistence(timeout: 5))
        for period in ["night", "morning", "afternoon"] {
            XCTAssertTrue(app.buttons["today-energy-period-\(period)"].firstMatch.exists)
        }
        let selection = element("today-energy-selection")
        XCTAssertTrue(selection.waitForExistence(timeout: 5))
        XCTAssertTrue(selection.label.localizedCaseInsensitiveContains("afternoon"),
                      "The fixture's 14:00 clock should select the afternoon interval")
        capture("T28-Today-energy-afternoon")
        let scroll = app.scrollViews["today-energy-scroll"].firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        scroll.swipeUp()
        let workout = element("today-energy-record-workout-health-D1600000-0000-4000-8000-000000000041")
        XCTAssertTrue(workout.exists && workout.isHittable)
        capture("T28-Today-energy-selected-records")

        tap("today-energy-period-night")
        XCTAssertTrue(selection.label.localizedCaseInsensitiveContains("night"))
        let evening = app.buttons["today-energy-record-workout-health-D1600000-0000-4000-8000-000000000051"].firstMatch
        XCTAssertTrue(evening.waitForExistence(timeout: 8), "The previous-evening workout is available in Night")
        let crossing = app.buttons["today-energy-record-workout-health-D1600000-0000-4000-8000-000000000052"].firstMatch
        XCTAssertTrue(crossing.waitForExistence(timeout: 8), "A workout crossing the opening boundary is available in Night")
        tap("today-energy-period-morning")
        XCTAssertTrue(selection.label.localizedCaseInsensitiveContains("morning"))
        XCTAssertFalse(app.buttons["today-energy-period-evening"].firstMatch.exists,
                       "The fixture has no future intervals")
        tap("today-energy-period-afternoon")
        XCTAssertTrue(selection.label.localizedCaseInsensitiveContains("afternoon"))

        tap("today-energy-inputs")
        XCTAssertTrue(element("today-energy-input-detail").waitForExistence(timeout: 8))
        capture("T29-Today-energy-all-inputs")
        let sleep = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "today-energy-record-sleep-")
        ).firstMatch
        XCTAssertTrue(sleep.waitForExistence(timeout: 8), "Seeded sleep must link to its source")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(sleep.identifier, maxSwipes: 8))
        sleep.auditTap()
        XCTAssertTrue(app.navigationBars["Sleep Record"].waitForExistence(timeout: 8))
        capture("T25-Today-energy-sleep-record")

        back()
        XCTAssertTrue(element("today-energy-input-detail").waitForExistence(timeout: 8))
        back()
        XCTAssertTrue(element("today-energy-detail").waitForExistence(timeout: 8))
        XCTAssertTrue(selection.label.localizedCaseInsensitiveContains("afternoon"),
                      "Opening a source must preserve the chosen interval")
        capture("T28-Today-energy-after-source-back")
        back()
        XCTAssertTrue(element("today-energy-open").waitForExistence(timeout: 8))
    }

    func testCalculatedEstimateMatchesTodayAndDetail() {
        var configuration = launchConfiguration
        configuration.additionalArguments.removeAll { $0 == "--ui-today-energy-fixture" }
        configuration.shouldSeedMockData = false
        configuration.scenario = .empty
        configuration.additionalArguments.append("--ui-today-energy-calculated")
        launchApp(with: configuration)

        navigateToDashboard()
        let open = element("today-energy-open")
        XCTAssertTrue(open.waitForExistence(timeout: 12))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("today-energy-open", maxSwipes: 8))
        let todayEstimate = element("today-energy-estimate")
        XCTAssertTrue(todayEstimate.waitForExistence(timeout: 10))
        XCTAssertTrue(todayEstimate.label.localizedCaseInsensitiveContains("Energy estimate"))
        XCTAssertTrue(todayEstimate.label.contains("63%"),
                       "429 minutes of sleep and 21 minutes of recorded workout should yield 63%")
        capture("T03-Today-energy-calculated-preview")

        open.auditTap()
        XCTAssertTrue(element("today-energy-detail").waitForExistence(timeout: 10))
        let detailEstimate = element("today-energy-estimate")
        XCTAssertTrue(detailEstimate.waitForExistence(timeout: 10))
        XCTAssertTrue(detailEstimate.label.localizedCaseInsensitiveContains("Energy estimate"))
        XCTAssertTrue(detailEstimate.label.contains("63%"))
        capture("T28-Today-energy-calculated-detail")
    }

    func testCalculatedEstimateIncludesAppWorkout() {
        var configuration = launchConfiguration
        configuration.additionalArguments.removeAll { $0 == "--ui-today-energy-fixture" }
        configuration.additionalArguments.append("--ui-today-energy-calculated")
        launchApp(with: configuration)

        navigateToDashboard()
        let open = element("today-energy-open")
        XCTAssertTrue(open.waitForExistence(timeout: 12))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("today-energy-open", maxSwipes: 8))
        let estimate = element("today-energy-estimate")
        XCTAssertTrue(estimate.waitForExistence(timeout: 10))
        XCTAssertTrue(estimate.label.contains("57%"),
                      "The 30-minute app workout should contribute alongside the 21-minute HealthKit fixture")
        let scroll = app.scrollViews["dashboard-root-scroll"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("today-energy-estimate", in: scroll, maxMoves: 5))
        if estimate.frame.maxY > app.windows.firstMatch.frame.maxY - 160 {
            let from = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.68))
            let to = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.53))
            from.press(forDuration: 0.06, thenDragTo: to)
        }
        capture("T03-Today-energy-calculated-with-local-preview")

        let target = element("today-energy-open")
        XCTAssertTrue(target.isHittable)
        target.auditTap()
        XCTAssertTrue(element("today-energy-detail").waitForExistence(timeout: 10))
        XCTAssertTrue(element("today-energy-estimate").label.contains("57%"))
        capture("T28-Today-energy-calculated-with-local-detail")
        let detailScroll = app.scrollViews["today-energy-scroll"].firstMatch
        detailScroll.swipeUp()
        let workout = element("today-energy-record-workout-health-D1600000-0000-4000-8000-000000000041")
        XCTAssertTrue(workout.exists && workout.isHittable)
        capture("T28-Today-energy-calculated-local-records")
    }

    func testUnavailableWorkoutRecordsWithholdEstimate() {
        var configuration = launchConfiguration
        configuration.additionalArguments.removeAll { $0 == "--ui-today-energy-fixture" }
        configuration.shouldSeedMockData = false
        configuration.scenario = .empty
        configuration.additionalArguments.append(contentsOf: [
            "--ui-today-energy-calculated", "--ui-today-energy-local-incomplete"
        ])
        launchApp(with: configuration)

        navigateToDashboard()
        let open = element("today-energy-open")
        XCTAssertTrue(open.waitForExistence(timeout: 12))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("today-energy-open", maxSwipes: 8))
        assertUnavailable("Some Records Are Unavailable")
        capture("T03-Today-energy-unavailable-workouts-preview")

        open.auditTap()
        XCTAssertTrue(element("today-energy-detail").waitForExistence(timeout: 10))
        assertUnavailable("Some Records Are Unavailable")
        capture("T28-Today-energy-unavailable-workouts-detail")
    }

    func testPartialFixtureKeepsLastEstimateAndMarksGap() {
        var configuration = launchConfiguration
        configuration.additionalArguments.append("--ui-today-energy-partial")
        launchApp(with: configuration)
        openEnergy()

        let detail = element("today-energy-detail")
        XCTAssertTrue(detail.waitForExistence(timeout: 8))
        XCTAssertTrue(element("today-energy-chart").waitForExistence(timeout: 8))
        let estimate = element("today-energy-estimate")
        XCTAssertTrue(estimate.waitForExistence(timeout: 8))
        XCTAssertTrue(estimate.label.contains("58"),
                      "A missing 12:00–14:00 interval must retain the last 58% estimate")
        let selection = element("today-energy-selection")
        XCTAssertTrue(selection.waitForExistence(timeout: 8))
        XCTAssertTrue(selection.label.localizedCaseInsensitiveContains("afternoon"))
        let gap = element("today-energy-gap")
        XCTAssertTrue(gap.waitForExistence(timeout: 8),
                      "The missing 12:00–14:00 interval must be identified")
        XCTAssertTrue(gap.label.localizedCaseInsensitiveContains("Estimate Gap"))
        capture("T28-Today-energy-partial-interval")
        tap("today-energy-inputs")
        XCTAssertTrue(element("today-energy-input-detail").waitForExistence(timeout: 8))
        capture("T29-Today-energy-partial-inputs")
    }
    func testNoEstimateStillShowsRecordedTimeline() {
        var configuration = launchConfiguration
        configuration.additionalArguments.removeAll { $0 == "--ui-today-energy-fixture" }
        configuration.shouldSeedMockData = false
        configuration.scenario = .empty
        configuration.additionalArguments.append("--ui-today-energy-missing-sleep")
        launchApp(with: configuration)

        navigateToDashboard()
        let open = element("today-energy-open")
        XCTAssertTrue(open.waitForExistence(timeout: 12))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("today-energy-open", maxSwipes: 8))
        assertUnavailable("More Health Records Needed")
        capture("T03-Today-energy-missing-sleep-preview")

        open.auditTap()
        XCTAssertTrue(element("today-energy-detail").waitForExistence(timeout: 10))
        assertUnavailable("More Health Records Needed")
        XCTAssertTrue(element("today-energy-chart").waitForExistence(timeout: 8))
        capture("T28-Today-energy-records-without-estimate")
    }

}
