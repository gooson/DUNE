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

@MainActor
class TodayNightSleepFixtureUITestBaseCase: NightSleepFixtureUITestBaseCase {
    override var initialTabSelectionArgument: String? { "today" }

    func captureToday(_ name: String) {
        if ProcessInfo.processInfo.environment["DUNE_VISUAL_AUDIT_HOST_ONLY"] == "1" {
            VisualAudit.capture(name)
            return
        }
        addScreenshotAttachment(named: name)
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "\(name)-hierarchy"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
    }

    @discardableResult
    func revealToday(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let scroll = app.scrollViews["dashboard-root-scroll"].firstMatch
        XCTAssertTrue(app.revealFullyVisible(identifier, in: scroll), identifier, file: file, line: line)
        return nightElement(identifier)
    }

    func openRecoveryCard(duration: String = "6h 42min", date: String = "Dec 13") {
        navigateToDashboard()
        XCTAssertTrue(nightElement("dashboard-root-scroll").waitForExistence(timeout: 10))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("dashboard-recovery-sleep-details", maxSwipes: 16))
        XCTAssertTrue(nightElement("dashboard-recovery-sleep-card").exists)
        assertNightReading(revealToday("dashboard-recovery-last-sleep-value"), contains: duration)
        assertNightReading(revealToday("dashboard-recovery-last-sleep-date"), contains: date)
        XCTAssertTrue(nightElement("night-sleep-vitals-card").waitForExistence(timeout: 8))
        XCTAssertFalse(nightElement("dashboard-recovery-sleep-chart").exists)
    }

    func selectVital(_ kind: String, title: String, value: String, status: String? = nil,
                     file: StaticString = #filePath, line: UInt = #line) {
        let button = revealToday("night-sleep-vital-\(kind)", file: file, line: line)
        button.auditTap()
        XCTAssertTrue(button.isSelected, kind, file: file, line: line)
        let reading = revealToday("night-sleep-vital-reading", file: file, line: line)
        assertNightReading(reading, contains: title, value, file: file, line: line)
        if let status {
            assertNightReading(reading, contains: status, file: file, line: line)
        }
    }

    func selectTodayTrendDay(_ index: Int, date: String, duration: String,
                             file: StaticString = #filePath, line: UInt = #line) {
        let chart = revealToday("night-sleep-trend-chart", file: file, line: line)
        chart.coordinate(withNormalizedOffset: CGVector(dx: (Double(index) + 0.5) / 28, dy: 0.5)).auditTap()
        let reading = revealToday("night-sleep-trend-reading", file: file, line: line)
        assertNightReading(reading, contains: date, duration, file: file, line: line)
    }

    func returnToRecovery(from destination: String) {
        let back = app.buttons["BackButton"].firstMatch
        let button = back.exists && back.isHittable ? back : app.navigationBars.buttons.firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5) && button.isHittable)
        button.auditTap()
        XCTAssertTrue(nightElement(destination).waitForNonExistence(timeout: 5))
        assertNightReading(revealToday("dashboard-recovery-last-sleep-value"), contains: "6h 42min")
        assertNightReading(revealToday("dashboard-recovery-last-sleep-date"), contains: "Dec 13")
    }
}

@MainActor
final class TodayNightSleepHistoricalUITests: TodayNightSleepFixtureUITestBaseCase {
    nonisolated override var nightSleepScenario: String { "historical" }
    nonisolated override var nightSleepLanguage: String { "ko" }
    nonisolated override var nightSleepLocale: String { "ko_KR" }

    override var additionalLaunchArguments: [String] {
        super.additionalLaunchArguments + ["--ui-test-style", "dark", "--ui-dashboard-hour", "5"]
    }

    func testLatestRecordedSleepShowsVitalsAndTrend() {
        openRecoveryCard(duration: "5시간 50분", date: "12월 25일")
        selectVital("heart-rate", title: "심박수", value: "54회/분", status: "평소 범위")
        captureToday("T03-historical-vitals")
        assertNightReading(revealToday("night-sleep-trend-reading"), contains: "12월 25일", "5시간 50분")
        selectTodayTrendDay(26, date: "12월 24일", duration: "7시간 40분")
        selectTodayTrendDay(27, date: "12월 25일", duration: "5시간 50분")
        captureToday("T03-historical-trend")
    }

    func testLatestRecordedSleepOpensSameDayAndReturns() {
        openRecoveryCard(duration: "5시간 50분", date: "12월 25일")
        let link = revealToday("dashboard-recovery-night-link")
        XCTAssertEqual(link.label, "수면 기록")
        let viewport = app.scrollViews["dashboard-root-scroll"].firstMatch.frame
        if viewport.height <= 700 {
            let share = nightElement("hero-share-recovery")
            XCTAssertTrue(viewport.contains(share.frame) && share.isHittable)
            XCTAssertLessThan(link.frame.maxY, nightElement("night-sleep-vitals-card").frame.minY)
            captureToday("T03-historical-actions")
        }
        link.auditTap()
        XCTAssertTrue(nightElement("night-sleep-screen").waitForExistence(timeout: 8))
        assertNightReading(revealNightElement("night-sleep-duration"), contains: "5시간 50분")
        captureToday("H17-historical-duration")
        assertNightReading(revealNightElement("night-sleep-trend-reading"), contains: "12월 25일", "5시간 50분")
        let back = app.buttons["BackButton"].firstMatch
        let button = back.exists && back.isHittable ? back : app.navigationBars.buttons.firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5) && button.isHittable)
        button.auditTap()
        XCTAssertTrue(nightElement("night-sleep-screen").waitForNonExistence(timeout: 5))
        assertNightReading(revealToday("dashboard-recovery-last-sleep-date"), contains: "12월 25일")
        captureToday("T03-historical-return")
    }
}

@MainActor
final class TodayNightSleepFullUITests: TodayNightSleepFixtureUITestBaseCase {
    func testVitalsAndMissingMeasurements() {
        openRecoveryCard()
        assertNightReading(revealToday("night-sleep-vitals-status"), contains: "3 measured", "usual range")
        selectVital("heart-rate", title: "Heart Rate", value: "54 bpm", status: "usual range")
        captureToday("T03-vitals")
        selectVital("respiratory-rate", title: "Respiratory Rate", value: "No measurement for this night")
        captureToday("T03-vitals-partial")
        selectVital("oxygen-saturation", title: "Blood Oxygen", value: "97%", status: "usual range")
        selectVital("wrist-temperature", title: "Wrist Temperature", value: "No measurement for this night")
        selectVital("sleep-duration", title: "Sleep Duration", value: "6h 42min", status: "usual range")
        captureToday("T03-vitals-duration")
    }

    func testTrendGapAndRecordedDays() {
        openRecoveryCard()
        assertNightReading(revealToday("night-sleep-trend-period-previous"),
                           contains: "Previous 23 Days", "6h 35min", "20 nights recorded")
        assertNightReading(revealToday("night-sleep-trend-period-recent"),
                           contains: "Last 5 Days", "7h 5min", "5 nights recorded")
        assertNightReading(revealToday("night-sleep-trend-reading"), contains: "Dec 13", "6h 42min")
        selectTodayTrendDay(10, date: "Nov 26", duration: "No record")
        captureToday("T03-trend-gap")
        selectTodayTrendDay(26, date: "Dec 12", duration: "7h 40min")
        let chart = revealToday("night-sleep-trend-chart")
        chart.coordinate(withNormalizedOffset: CGVector(dx: 26.5 / 28, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: chart.coordinate(withNormalizedOffset: CGVector(dx: 10.5 / 28, dy: 0.5)))
        assertNightReading(revealToday("night-sleep-trend-reading"), contains: "Nov 26", "No record")
        selectTodayTrendDay(27, date: "Dec 13", duration: "6h 42min")
        captureToday("T03-trend")
    }

    func testNightLinkMatchesTodayAndReturns() {
        openRecoveryCard()
        revealToday("dashboard-recovery-night-link").auditTap()
        XCTAssertTrue(nightElement("night-sleep-screen").waitForExistence(timeout: 8))
        assertNightReading(revealNightElement("night-sleep-duration"), contains: "6h 42min")
        captureToday("T03-H17-duration")
        assertNightReading(revealNightElement("night-sleep-trend-reading"), contains: "Dec 13", "6h 42min")
        returnToRecovery(from: "night-sleep-screen")
        captureToday("T03-return")
    }

    func testHeaderOpensSleepMetricAndReturns() {
        openRecoveryCard()
        revealToday("dashboard-recovery-sleep-details").auditTap()
        XCTAssertTrue(nightElement("metric-detail-screen-sleep").waitForExistence(timeout: 8))
        captureToday("T03-T06-header")
        returnToRecovery(from: "metric-detail-screen-sleep")
    }

    func testRecoveryShare() {
        openRecoveryCard()
        revealToday("hero-share-recovery").auditTap()
        let preview = nightElement("hero-share-preview")
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        XCTAssertTrue(nightElement("hero-share-image").waitForExistence(timeout: 15))
        assertNightReading(nightElement("hero-share-image"), contains: "Last Sleep", "6h 42min")
        captureToday("T03-share")
        app.buttons["hero-share-close"].firstMatch.auditTap()
        XCTAssertTrue(preview.waitForNonExistence(timeout: 5))
        assertNightReading(revealToday("dashboard-recovery-last-sleep-value"), contains: "6h 42min")
    }
}

@MainActor
final class TodayNightSleepElevatedUITests: TodayNightSleepFixtureUITestBaseCase {
    nonisolated override var nightSleepScenario: String { "elevated" }

    func testHighHeartRateAndRange() {
        openRecoveryCard()
        assertNightReading(revealToday("night-sleep-vitals-status"), contains: "Heart Rate", "above your usual range")
        selectVital("heart-rate", title: "Heart Rate", value: "67 bpm", status: "usual range")
        assertNightReading(nightElement("night-sleep-vital-reading"), contains: "49 bpm", "61 bpm")
        captureToday("T03-vitals-elevated")
    }
}

@MainActor
final class TodayNightSleepCalibratingUITests: TodayNightSleepFixtureUITestBaseCase {
    nonisolated override var nightSleepScenario: String { "calibrating" }

    func testLearningRangesAndSparseHistory() {
        openRecoveryCard()
        assertNightReading(revealToday("night-sleep-vitals-status"), contains: "Learning your usual ranges")
        assertNightReading(revealToday("dashboard-recovery-range-requirement"), contains: "7 previous nights")
        selectVital("heart-rate", title: "Heart Rate", value: "54 bpm",
                    status: "More nights are needed to calculate your usual range")
        captureToday("T03-vitals-calibrating")
        assertNightReading(revealToday("night-sleep-trend-comparison"), contains: "No comparison yet")
        assertNightReading(revealToday("night-sleep-trend-reading"), contains: "Dec 13", "6h 42min")
        selectTodayTrendDay(26, date: "Dec 12", duration: "7h 40min")
        captureToday("T03-trend-calibrating")
    }
}

@MainActor
final class TodayNightSleepMirroredUITests: TodayNightSleepFixtureUITestBaseCase {
    nonisolated override var nightSleepScenario: String { "mirrored" }

    func testMirroredPlanUsesSharedSleep() {
        openRecoveryCard()
        revealToday("dashboard-recovery-night-link").auditTap()
        XCTAssertTrue(nightElement("night-sleep-total-only").waitForExistence(timeout: 8))
        openTonightPlan()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("nightly-plan-context", maxSwipes: 8))
        let disclosure = app.buttons["Sleep Records and Plan"].firstMatch
        XCTAssertTrue(disclosure.waitForExistence(timeout: 5))
        disclosure.auditTap()
        XCTAssertTrue(app.staticTexts["Recent Sleep Average, 7h 20min"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Sleep Debt, 1h 4min"].firstMatch.exists)
        captureToday("T03-H18-mirrored")
    }

    func testMirroredTotalsAndNightLink() {
        openRecoveryCard()
        selectVital("sleep-duration", title: "Sleep Duration", value: "6h 42min")
        captureToday("T03-vitals-mirrored")
        assertNightReading(revealToday("night-sleep-trend-reading"), contains: "Dec 13", "6h 42min")
        selectTodayTrendDay(26, date: "Dec 12", duration: "7h 40min")
        captureToday("T03-trend-mirrored")
        revealToday("dashboard-recovery-night-link").auditTap()
        XCTAssertTrue(nightElement("night-sleep-total-only").waitForExistence(timeout: 8))
        XCTAssertFalse(nightElement("night-sleep-stage-chart").exists)
        assertNightReading(revealNightElement("night-sleep-duration"), contains: "6h 42min")
        captureToday("T03-H17-mirrored")
        returnToRecovery(from: "night-sleep-screen")
    }
}

@MainActor
final class TodayNightSleepKoreanUITests: TodayNightSleepFixtureUITestBaseCase {
    nonisolated override var nightSleepLanguage: String { "ko" }
    nonisolated override var nightSleepLocale: String { "ko_KR" }

    override var additionalLaunchArguments: [String] {
        super.additionalLaunchArguments + ["--ui-test-style", "dark"]
    }

    func testVitalsInKoreanDarkMode() {
        openRecoveryCard(duration: "6시간 42분", date: "12월 13일")
        assertNightReading(revealToday("night-sleep-vitals-status"), contains: "측정한 3개 모두 평소 범위")
        selectVital("respiratory-rate", title: "호흡수", value: "측정 기록이 없어요")
        captureToday("T03-vitals-ko-dark")
        selectVital("sleep-duration", title: "수면 시간", value: "6시간 42분", status: "평소 범위")
        captureToday("T03-vitals-duration-ko-dark")
    }

    func testTrendInKoreanDarkMode() {
        openRecoveryCard(duration: "6시간 42분", date: "12월 13일")
        assertNightReading(revealToday("night-sleep-trend-period-previous"), contains: "이전 23일 평균", "6시간 35분")
        assertNightReading(revealToday("night-sleep-trend-period-recent"), contains: "최근 5일 평균", "7시간 5분")
        assertNightReading(revealToday("night-sleep-trend-reading"), contains: "12월 13일", "6시간 42분")
        selectTodayTrendDay(26, date: "12월 12일", duration: "7시간 40분")
        captureToday("T03-trend-ko-dark")
    }
}

@MainActor
final class TodayNightSleepAccessibilityUITests: TodayNightSleepFixtureUITestBaseCase {
    override var additionalLaunchArguments: [String] {
        super.additionalLaunchArguments + [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
    }

    func testVitalRowsAtMaximumDynamicType() {
        openRecoveryCard()
        let heartRate = revealToday("night-sleep-vital-heart-rate")
        let card = nightElement("dashboard-recovery-sleep-card")
        XCTAssertGreaterThan(heartRate.frame.width, card.frame.width / 2)
        selectVital("heart-rate", title: "Heart Rate", value: "54 bpm", status: "usual range")
        captureToday("T03-vitals-max-ax")
        selectVital("sleep-duration", title: "Sleep Duration", value: "6h 42min", status: "usual range")
        captureToday("T03-vitals-duration-max-ax")
    }

    func testTrendAtMaximumDynamicType() {
        openRecoveryCard()
        assertNightReading(revealToday("night-sleep-trend-period-previous"),
                           contains: "Previous 23 Days", "6h 35min", "20 nights recorded")
        captureToday("T03-trend-previous-max-ax")
        assertNightReading(revealToday("night-sleep-trend-period-recent"),
                           contains: "Last 5 Days", "7h 5min", "5 nights recorded")
        captureToday("T03-trend-recent-max-ax")
        assertNightReading(revealToday("night-sleep-trend-reading"), contains: "Dec 13", "6h 42min")
        selectTodayTrendDay(26, date: "Dec 12", duration: "7h 40min")
        captureToday("T03-trend-selected-max-ax")
    }
}

@MainActor
final class TodayNightSleepShortUITests: TodayNightSleepFixtureUITestBaseCase {
    nonisolated override var nightSleepScenario: String { "short" }

    override var additionalLaunchArguments: [String] {
        super.additionalLaunchArguments + ["--ui-dashboard-hour", "22"]
    }

    func testDismissal() {
        openRecoveryCard(duration: "5h 5min")
        selectVital("sleep-duration", title: "Sleep Duration", value: "5h 5min")
        assertNightReading(revealToday("night-sleep-trend-reading"), contains: "Dec 13", "5h 5min")
        selectTodayTrendDay(26, date: "Dec 12", duration: "7h 40min")
        let card = nightElement("dashboard-recovery-sleep-card")
        let message = card.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "You only got 5h")).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        let dismiss = revealToday("dashboard-recovery-dismiss-sleep-short")
        captureToday("T03-short-insight")
        dismiss.auditTap()
        XCTAssertTrue(message.waitForNonExistence(timeout: 5))
        XCTAssertTrue(dismiss.waitForNonExistence(timeout: 5))
        XCTAssertTrue(card.exists)
        captureToday("T03-short-insight-dismissed")
        assertNightReading(revealToday("night-sleep-trend-reading"), contains: "Dec 12", "7h 40min")
        assertNightReading(revealToday("night-sleep-vital-reading"), contains: "Sleep Duration", "5h 5min")
        assertNightReading(revealToday("dashboard-recovery-last-sleep-value"), contains: "5h 5min")
        var configuration = launchConfiguration
        configuration.resetState = false
        launchApp(with: configuration)
        openRecoveryCard(duration: "5h 5min")
        XCTAssertFalse(nightElement("dashboard-recovery-dismiss-sleep-short").exists)
        XCTAssertFalse(nightElement("dashboard-recovery-sleep-card").staticTexts
            .matching(NSPredicate(format: "label CONTAINS %@", "You only got 5h")).firstMatch.exists)
    }
}
