@preconcurrency import XCTest

/// Deterministic H01 → H17 → H18 routes. The app provides synthetic HealthKit
/// intervals and a fixed clock through --uitest-night-sleep-scenario.
@MainActor
class NightSleepFixtureUITestBaseCase: SeededUITestBaseCase {
    nonisolated var nightSleepScenario: String { "full" }
    nonisolated var nightSleepLanguage: String { "en" }
    nonisolated var nightSleepLocale: String { "en_US" }

    override var initialTabSelectionArgument: String? { "wellness" }

    override var additionalLaunchArguments: [String] {
        [
            "--uitest-night-sleep-scenario", nightSleepScenario,
            "-AppleLanguages", "(\(nightSleepLanguage))", "-AppleLocale", nightSleepLocale,
            "-morningBriefingDisabled", "YES"
        ]
    }

    func openLastNight() {
        navigateToWellness()
        let link = app.buttons["wellness-night-sleep-link"].firstMatch
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("wellness-night-sleep-link", maxSwipes: 10))
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        link.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)["night-sleep-screen"].firstMatch.waitForExistence(timeout: 8))
    }

    func openTonightPlan() {
        let link = app.buttons["night-sleep-plan-link"].firstMatch
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("night-sleep-plan-link", maxSwipes: 8))
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        link.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)["nightly-plan-screen"].firstMatch.waitForExistence(timeout: 8))
    }

    func captureNightScreen(named name: String) {
        if VisualAudit.isEnabled {
            VisualAudit.capture(name)
        } else {
            addScreenshotAttachment(named: name)
        }
    }

    func nightElement(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    @discardableResult
    func revealNightElement(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let scroll = app.scrollViews["night-sleep-screen"].firstMatch
        XCTAssertTrue(app.revealFullyVisible(identifier, in: scroll), identifier, file: file, line: line)
        return nightElement(identifier)
    }

    func assertNightReading(
        _ element: XCUIElement,
        contains fragments: String...,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), element.identifier, file: file, line: line)
        let reading = [element.label, element.value as? String].compactMap { $0 }.joined(separator: " ")
        for fragment in fragments {
            XCTAssertTrue(reading.localizedCaseInsensitiveContains(fragment),
                          "Expected \(fragment) in \(reading)", file: file, line: line)
        }
    }

    func selectTrendDay(_ index: Int) {
        let chart = revealNightElement("night-sleep-trend-chart")
        // The chart allocates one equal-width column to each recorded or missing day.
        chart.coordinate(withNormalizedOffset: CGVector(dx: (Double(index) + 0.5) / 28, dy: 0.5)).auditTap()
    }

    func goBackToLastNight() {
        let floating = app.buttons["BackButton"].firstMatch
        let back = floating.exists && floating.isHittable
            ? floating : app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertTrue(back.isHittable)
        back.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)["night-sleep-screen"].firstMatch.waitForExistence(timeout: 5))
    }
}

@MainActor
final class NightSleepFullFlowUITests: NightSleepFixtureUITestBaseCase {
    func testPartialVitalsShowEachSelectedMeasurementAndMissingState() {
        openLastNight()
        XCTAssertTrue(nightElement("night-sleep-vitals-card").waitForExistence(timeout: 5))
        let status = revealNightElement("night-sleep-vitals-status")
        assertNightReading(status, contains: "3 measured", "usual range")

        let heartRate = revealNightElement("night-sleep-vital-heart-rate")
        heartRate.auditTap()
        assertNightReading(revealNightElement("night-sleep-vital-reading"), contains: "54 bpm", "usual range")
        captureNightScreen(named: "H17-night-sleep-vitals")

        let respiration = revealNightElement("night-sleep-vital-respiratory-rate")
        respiration.auditTap()
        assertNightReading(revealNightElement("night-sleep-vital-reading"),
                           contains: "Respiratory Rate", "No measurement for this night")
        captureNightScreen(named: "H17-night-sleep-vitals-partial")

        revealNightElement("night-sleep-vital-oxygen-saturation").auditTap()
        assertNightReading(revealNightElement("night-sleep-vital-reading"), contains: "97%", "usual range")

        revealNightElement("night-sleep-vital-wrist-temperature").auditTap()
        assertNightReading(revealNightElement("night-sleep-vital-reading"),
                           contains: "Wrist Temperature", "No measurement for this night")

        revealNightElement("night-sleep-vital-sleep-duration").auditTap()
        assertNightReading(revealNightElement("night-sleep-vital-reading"), contains: "6h 42min", "usual range")
    }

    func testSleepTrendSelectsCurrentGapAndRecordedNight() {
        openLastNight()
        XCTAssertTrue(nightElement("night-sleep-trend-card").waitForExistence(timeout: 5))
        let previous = revealNightElement("night-sleep-trend-period-previous")
        assertNightReading(previous, contains: "Previous 23 Days", "20 nights recorded")
        let recent = revealNightElement("night-sleep-trend-period-recent")
        assertNightReading(recent, contains: "Last 5 Days", "5 nights recorded")

        assertNightReading(revealNightElement("night-sleep-trend-reading"), contains: "Dec 13", "6h 42min")
        selectTrendDay(10)
        assertNightReading(revealNightElement("night-sleep-trend-reading"), contains: "Nov 26", "No record")
        captureNightScreen(named: "H17-night-sleep-trend-gap")

        selectTrendDay(26)
        assertNightReading(revealNightElement("night-sleep-trend-reading"), contains: "Dec 12", "7h 40min")
        selectTrendDay(27)
        assertNightReading(revealNightElement("night-sleep-trend-reading"), contains: "Dec 13", "6h 42min")
        captureNightScreen(named: "H17-night-sleep-trend")
    }

    func testStageTotalsExpandSelectLongestAwakeningAndCollapse() {
        openLastNight()
        let chart = revealNightElement("night-sleep-stage-chart")
        // Fixture offsets 131...156 of 429 minutes are REM, the second of six lanes.
        chart.coordinate(withNormalizedOffset: CGVector(dx: 143.5 / 429, dy: 1.5 / 6)).auditTap()
        let interval = revealNightElement("night-sleep-selected-record")
        assertNightReading(interval, contains: "REM", "1:49", "2:14", "25 min", "Apple Watch")

        let toggle = revealNightElement("night-sleep-stage-totals-toggle")
        let totals = nightElement("night-sleep-stage-totals-content")
        XCTAssertFalse(totals.exists)

        toggle.auditTap()
        XCTAssertTrue(totals.waitForExistence(timeout: 5))
        let awakening = revealNightElement("night-sleep-longest-awakening")
        assertNightReading(awakening, contains: "12 min")
        captureNightScreen(named: "H17-night-sleep-stage-totals")
        awakening.auditTap()

        let selected = nightElement("night-sleep-selected-record")
        XCTAssertTrue(selected.wait(for: \.isHittable, toEqual: true, timeout: 5),
                      "Selecting the longest awakening should bring its readout into view")
        assertNightReading(selected, contains: "Awake", "12 min", "Apple Watch")
        revealNightElement("night-sleep-stage-totals-toggle").auditTap()
        XCTAssertFalse(totals.exists)
    }

    func testSelectedGapAndTonightPlanEditSaveRevisit() {
        navigateToWellness()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("wellness-night-sleep-link", maxSwipes: 10))
        let latestSleep = app.staticTexts["wellness-sleep-latest"].firstMatch
        XCTAssertTrue(latestSleep.waitForExistence(timeout: 5))
        XCTAssertTrue(latestSleep.label.contains("6h 42min"))
        captureNightScreen(named: "H01-night-sleep-entry-full")

        openLastNight()
        let chart = app.descendants(matching: .any)["night-sleep-stage-chart"].firstMatch
        XCTAssertTrue(chart.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["night-sleep-segment-picker"].firstMatch.waitForExistence(timeout: 5))
        captureNightScreen(named: "H17-night-sleep-full")

        // Fixture offsets 131...156 of 429 minutes are REM, the second of six lanes.
        let firstREM = CGVector(dx: 143.5 / 429, dy: 1.5 / 6)
        chart.coordinate(withNormalizedOffset: firstREM).auditTap()
        let selected = app.descendants(matching: .any)["night-sleep-selected-record"].firstMatch
        XCTAssertTrue(selected.waitForExistence(timeout: 5))
        XCTAssertTrue(selected.label.contains("REM"))

        app.buttons["night-sleep-segment-picker"].firstMatch.auditTap()
        let gap = app.buttons["night-sleep-gap-option"].firstMatch
        XCTAssertTrue(gap.waitForExistence(timeout: 5))
        gap.auditTap()
        XCTAssertTrue(selected.label.contains("Recording Gap"))
        XCTAssertTrue(selected.label.contains("No samples received"))
        captureNightScreen(named: "H17-night-sleep-selected-gap")

        openTonightPlan()
        let bedtime = app.descendants(matching: .any)["nightly-plan-bedtime"].firstMatch
        let wake = app.descendants(matching: .any)["nightly-plan-wake"].firstMatch
        let status = app.descendants(matching: .any)["nightly-plan-reminder-status"].firstMatch
        XCTAssertTrue(bedtime.waitForExistence(timeout: 5))
        XCTAssertTrue(wake.waitForExistence(timeout: 5))
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        let originalBedtime = bedtime.label
        let originalWake = wake.label
        captureNightScreen(named: "H18-nightly-plan-normal")

        let initialStatus = status.label
        XCTAssertTrue(app.setSwitch("nightly-plan-reminder-toggle", to: true))
        XCTAssertNotEqual(status.label, initialStatus, "Enabling the reminder should show its scheduled status")
        waitForReadyReminderToggle()
        XCTAssertTrue(app.setSwitch("nightly-plan-reminder-toggle", to: false))
        XCTAssertEqual(status.label, initialStatus, "Turning off the reminder should restore the unscheduled state")
        waitForReadyReminderToggle()
        XCTAssertTrue(app.setSwitch("nightly-plan-reminder-toggle", to: true))

        waitForReadyReminderToggle()
        let edit = app.buttons["nightly-plan-edit"].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)["nightly-plan-editor"].firstMatch.waitForExistence(timeout: 5))
        let mode = app.segmentedControls["nightly-plan-wake-mode"].firstMatch
        XCTAssertTrue(mode.waitForExistence(timeout: 5))
        let custom = mode.buttons.element(boundBy: 1)
        XCTAssertTrue(custom.waitForExistence(timeout: 5))
        custom.auditTap()
        XCTAssertTrue(app.datePickers["nightly-plan-wake-time"].firstMatch.waitForExistence(timeout: 5))
        let lead = app.buttons["nightly-plan-lead-time"].firstMatch
        XCTAssertTrue(lead.waitForExistence(timeout: 5))
        lead.auditTap()
        let sixtyMinutes = app.buttons["nightly-plan-lead-60"].firstMatch
        XCTAssertTrue(sixtyMinutes.waitForExistence(timeout: 5))
        sixtyMinutes.auditTap()
        captureNightScreen(named: "H18-nightly-plan-edit-custom")
        let save = app.buttons["nightly-plan-save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)["nightly-plan-screen"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertNotEqual(wake.label, originalWake, "Custom wake time should change the displayed plan")
        XCTAssertNotEqual(bedtime.label, originalBedtime, "Bedtime should follow the saved wake target")
        let savedWake = wake.label
        let savedBedtime = bedtime.label
        waitForReadyReminderToggle()
        let savedReminder = status.label

        goBackToLastNight()
        openTonightPlan()
        XCTAssertEqual(app.descendants(matching: .any)["nightly-plan-wake"].firstMatch.label, savedWake)
        XCTAssertEqual(app.descendants(matching: .any)["nightly-plan-bedtime"].firstMatch.label, savedBedtime)
        XCTAssertEqual(app.descendants(matching: .any)["nightly-plan-reminder-status"].firstMatch.label, savedReminder)
        captureNightScreen(named: "H18-nightly-plan-saved-revisit")
    }

    func testSavedPlanReturnsUsingPlatformBack() {
        openLastNight()
        openTonightPlan()
        let wake = app.descendants(matching: .any)["nightly-plan-wake"].firstMatch
        XCTAssertTrue(wake.waitForExistence(timeout: 5))
        let initialWake = wake.label
        let edit = app.buttons["nightly-plan-edit"].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.auditTap()
        let custom = app.segmentedControls["nightly-plan-wake-mode"].buttons.element(boundBy: 1)
        XCTAssertTrue(custom.waitForExistence(timeout: 5))
        custom.auditTap()
        let save = app.buttons["nightly-plan-save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.auditTap()
        let plan = app.descendants(matching: .any)["nightly-plan-screen"].firstMatch
        XCTAssertTrue(plan.waitForExistence(timeout: 5))
        let updatedWake = wake.label
        XCTAssertNotEqual(updatedWake, initialWake)
        goBackToLastNight()
        XCTAssertFalse(plan.exists && plan.isHittable)
        openTonightPlan()
        XCTAssertEqual(wake.label, updatedWake)
        captureNightScreen(named: "H18-nightly-plan-saved-revisit")
    }

    private func waitForReadyReminderToggle() {
        let toggle = app.switches["nightly-plan-reminder-toggle"].firstMatch
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 5), .completed)
    }
}

@MainActor
final class NightSleepAggregateUITests: NightSleepFixtureUITestBaseCase {
    nonisolated override var nightSleepScenario: String { "aggregate" }

    func testAggregateOnlyHasNoInventedStages() {
        openLastNight()
        XCTAssertTrue(app.descendants(matching: .any)["night-sleep-total-only"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["night-sleep-stage-chart"].firstMatch.exists)
        captureNightScreen(named: "H17-night-sleep-aggregate-only")
    }
}

@MainActor
final class NightSleepMirroredUITests: NightSleepFixtureUITestBaseCase {
    nonisolated override var nightSleepScenario: String { "mirrored" }

    func testMirroredTotalsPopulateBothCardsWithoutStages() {
        openLastNight()
        XCTAssertTrue(nightElement("night-sleep-total-only").waitForExistence(timeout: 5))
        XCTAssertFalse(nightElement("night-sleep-stage-chart").exists)
        XCTAssertFalse(nightElement("night-sleep-empty").exists)

        revealNightElement("night-sleep-vital-sleep-duration").auditTap()
        assertNightReading(revealNightElement("night-sleep-vital-reading"), contains: "Sleep Duration", "6h 42min")
        assertNightReading(revealNightElement("night-sleep-trend-reading"), contains: "Dec 13", "6h 42min")
        selectTrendDay(26)
        assertNightReading(revealNightElement("night-sleep-trend-reading"), contains: "Dec 12", "7h 40min")
        captureNightScreen(named: "H17-night-sleep-mirrored")
    }
}

@MainActor
final class NightSleepScarceUITests: NightSleepFixtureUITestBaseCase {
    nonisolated override var nightSleepScenario: String { "scarce" }

    func testScarceRecordExplainsMissingTimeline() {
        openLastNight()
        XCTAssertTrue(app.descendants(matching: .any)["night-sleep-empty"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["night-sleep-stage-chart"].firstMatch.exists)
        captureNightScreen(named: "H17-night-sleep-scarce")
    }

    func testSparseTrendKeepsTheOneRecordedNightAndOmitsComparison() {
        openLastNight()
        let status = revealNightElement("night-sleep-vitals-status")
        assertNightReading(status, contains: "No measurements for this night")
        captureNightScreen(named: "H17-night-sleep-scarce-vitals")

        let comparison = revealNightElement("night-sleep-trend-comparison")
        assertNightReading(comparison, contains: "No comparison yet")
        let previous = revealNightElement("night-sleep-trend-period-previous")
        assertNightReading(previous, contains: "Previous 23 Days", "Not enough records")
        let recent = revealNightElement("night-sleep-trend-period-recent")
        assertNightReading(recent, contains: "Last 5 Days", "7h 40min")
        assertNightReading(revealNightElement("night-sleep-trend-reading"), contains: "Dec 13", "No record")
        selectTrendDay(26)
        assertNightReading(revealNightElement("night-sleep-trend-reading"), contains: "Dec 12", "7h 40min")
        captureNightScreen(named: "H17-night-sleep-scarce-trend")
    }
}

@MainActor
final class NightSleepElevatedVitalsUITests: NightSleepFixtureUITestBaseCase {
    nonisolated override var nightSleepScenario: String { "elevated" }

    func testElevatedHeartRateShowsItsValueAndUsualRange() {
        openLastNight()
        let status = revealNightElement("night-sleep-vitals-status")
        assertNightReading(status, contains: "Heart Rate", "above your usual range")

        let heartRate = revealNightElement("night-sleep-vital-heart-rate")
        heartRate.auditTap()
        assertNightReading(heartRate, contains: "High")
        let reading = revealNightElement("night-sleep-vital-reading")
        assertNightReading(reading, contains: "67 bpm", "usual range", "49 bpm", "61 bpm")
        captureNightScreen(named: "H17-night-sleep-vitals-elevated")
    }
}

@MainActor
final class NightSleepCalibratingVitalsUITests: NightSleepFixtureUITestBaseCase {
    nonisolated override var nightSleepScenario: String { "calibrating" }

    func testMeasuredVitalsRemainReadableWhileUsualRangesAreLearning() {
        openLastNight()
        let status = revealNightElement("night-sleep-vitals-status")
        assertNightReading(status, contains: "Learning your usual ranges")

        for (identifier, value) in [
            ("night-sleep-vital-heart-rate", "54 bpm"),
            ("night-sleep-vital-oxygen-saturation", "97%"),
            ("night-sleep-vital-sleep-duration", "6h 42min")
        ] {
            revealNightElement(identifier).auditTap()
            let reading = revealNightElement("night-sleep-vital-reading")
            assertNightReading(reading, contains: value, "More nights are needed to calculate your usual range")
            if identifier == "night-sleep-vital-heart-rate" {
                captureNightScreen(named: "H17-night-sleep-vitals-calibrating")
            }
        }

        for (identifier, title) in [
            ("night-sleep-vital-respiratory-rate", "Respiratory Rate"),
            ("night-sleep-vital-wrist-temperature", "Wrist Temperature")
        ] {
            revealNightElement(identifier).auditTap()
            let reading = revealNightElement("night-sleep-vital-reading")
            assertNightReading(reading, contains: title, "No measurement for this night")
        }

        let comparison = revealNightElement("night-sleep-trend-comparison")
        assertNightReading(comparison, contains: "No comparison yet")
        assertNightReading(revealNightElement("night-sleep-trend-reading"), contains: "Dec 13", "6h 42min")
    }
}

@MainActor
final class NightSleepAccessibilityUITests: NightSleepFixtureUITestBaseCase {
    override var additionalLaunchArguments: [String] {
        super.additionalLaunchArguments + [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
    }

    func testMaximumDynamicTypeKeepsVitalReadoutAndTrendPeriodsVisible() throws {
        try XCTSkipIf(app.isIPadLayout, "This test verifies the compact-width layout")
        openLastNight()

        let heartRate = revealNightElement("night-sleep-vital-heart-rate")
        let scrollWidth = app.scrollViews["night-sleep-screen"].firstMatch.frame.width
        XCTAssertGreaterThan(heartRate.frame.width, scrollWidth / 2,
                             "Vital controls should occupy a row at maximum Dynamic Type")
        revealNightElement("night-sleep-vital-sleep-duration").auditTap()
        let reading = revealNightElement("night-sleep-vital-reading")
        assertNightReading(reading, contains: "Sleep Duration", "6h 42min", "usual range")
        captureNightScreen(named: "H17-night-sleep-vitals-max-ax")

        let previous = revealNightElement("night-sleep-trend-period-previous")
        assertNightReading(previous, contains: "Previous 23 Days", "6h 35min", "20 nights recorded")
        captureNightScreen(named: "H17-night-sleep-trend-previous-max-ax")

        let recent = revealNightElement("night-sleep-trend-period-recent")
        assertNightReading(recent, contains: "Last 5 Days", "7h 5min", "5 nights recorded")
        captureNightScreen(named: "H17-night-sleep-trend-recent-max-ax")
    }
}

@MainActor
final class NightSleepRefreshUITests: NightSleepFixtureUITestBaseCase {
    nonisolated override var nightSleepScenario: String { "refresh" }

    func testSelectionsSurviveSameDayRefresh() {
        openLastNight()
        revealNightElement("night-sleep-vital-oxygen-saturation").auditTap()
        assertNightReading(revealNightElement("night-sleep-vital-reading"), contains: "Blood Oxygen", "97%")
        selectTrendDay(26)
        assertNightReading(revealNightElement("night-sleep-trend-reading"), contains: "Dec 12", "7h 40min")

        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5))
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))

        assertNightReading(revealNightElement("night-sleep-trend-reading"), contains: "Dec 12", "7h 40min")
        captureNightScreen(named: "H17-night-sleep-trend-resumed")
        assertNightReading(revealNightElement("night-sleep-vital-reading"), contains: "Blood Oxygen", "97%")
    }
}

@MainActor
final class NightSleepKoreanUITests: NightSleepFixtureUITestBaseCase {
    nonisolated override var nightSleepLanguage: String { "ko" }
    nonisolated override var nightSleepLocale: String { "ko_KR" }

    override var additionalLaunchArguments: [String] {
        super.additionalLaunchArguments + ["--ui-test-style", "dark"]
    }

    func testOvernightInsightsInKoreanDarkMode() {
        openLastNight()
        assertNightReading(revealNightElement("night-sleep-vitals-status"), contains: "측정한 3개 모두 평소 범위")
        XCTAssertTrue(nightElement("night-sleep-vitals-card").staticTexts["수면 중 활력 징후"].exists)
        revealNightElement("night-sleep-vital-respiratory-rate").auditTap()
        assertNightReading(revealNightElement("night-sleep-vital-reading"), contains: "호흡수", "측정 기록이 없어요")
        captureNightScreen(named: "H17-night-sleep-vitals-ko-dark")

        assertNightReading(revealNightElement("night-sleep-trend-period-previous"), contains: "이전 23일 평균")
        assertNightReading(revealNightElement("night-sleep-trend-period-recent"), contains: "최근 5일 평균")
        assertNightReading(revealNightElement("night-sleep-trend-reading"), contains: "6시간 42분")
        captureNightScreen(named: "H17-night-sleep-trend-ko-dark")
    }
}

@MainActor
final class NightSleepBlockedUITests: NightSleepFixtureUITestBaseCase {
    nonisolated override var nightSleepScenario: String { "blocked" }

    func testDeniedNotificationKeepsPlanReadable() {
        openLastNight()
        openTonightPlan()
        XCTAssertTrue(app.descendants(matching: .any)["nightly-plan-bedtime"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["nightly-plan-wake"].firstMatch.waitForExistence(timeout: 5))
        let status = app.descendants(matching: .any)["nightly-plan-reminder-status"].firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["nightly-plan-notification-settings"].firstMatch.waitForExistence(timeout: 5))
        let reminder = app.switches["nightly-plan-reminder-toggle"].firstMatch
        XCTAssertTrue(reminder.waitForExistence(timeout: 5))
        XCTAssertFalse(reminder.isEnabled)
        captureNightScreen(named: "H18-nightly-plan-permission-blocked")
    }
}
