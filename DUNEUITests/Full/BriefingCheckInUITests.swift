@preconcurrency import XCTest

@MainActor
final class BriefingCheckInUITests: SeededUITestBaseCase {
    override var initialTabSelectionArgument: String? { "today" }

    override func setUp() async throws {
#if !targetEnvironment(simulator)
        guard ProcessInfo.processInfo.environment["DUNE_BRIEFING_PHYSICAL_QA"] == "1" else {
            throw XCTSkip("Physical tests require the isolated briefing QA application.")
        }
#endif
        try await super.setUp()
    }

    override func launchApp(with configuration: LaunchConfiguration? = nil) {
#if targetEnvironment(simulator)
        super.launchApp(with: configuration)
#else
        // The real device must never launch/reset the production bundle.
        app = XCUIApplication(bundleIdentifier: "com.raftel.dailve.briefingcheckinqa")
        let resolved = configuration ?? launchConfiguration
        app.launchArguments = resolved.launchArguments
        app.launchEnvironment.merge(resolved.additionalEnvironment) { _, new in new }
        addSystemPermissionMonitor()
        if app.state != .notRunning { app.terminate() }
        app.launch()
#endif
    }

    override var additionalLaunchArguments: [String] {
        [
            "--ui-briefing-checkin", "--ui-briefing-reset", "--ui-briefing-checkin-reset",
            "--ui-today-brief-fixture", "--ui-dashboard-hour", "8", "--ui-disable-animations",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-morningBriefingDisabled", "YES",
            "-nearbyWorkoutTransferEnabled", "NO",
        ]
    }

    override var additionalLaunchEnvironment: [String: String] {
        ["DUNE_UI_VITAL_SOURCE": "today-brief"]
    }

    // MARK: - Briefing archive

    func testArchivePreservesOriginalAndShowsCurrentEvidence() {
        openArchive()
        capture("briefing-archive-list")
        tap(entryID(daysAgo: 1))
        waitForScreen("briefing-archive-detail")
        let heading = visibleText("dashboard-morning-briefing-recovery-title")
        let guide = visibleText("dashboard-morning-briefing-guide-message")
        let created = visibleText("briefing-archive-created")
        capture("briefing-archive-detail")

        tap("briefing-archive-evidence")
        waitForScreen("briefing-archive-compare")
        assertComparison()
        capture("briefing-archive-comparison")
        tap("briefing-archive-current-link")
        waitForScreen("briefing-archive-current")
        XCTAssertTrue(visibleText("briefing-archive-current-sleep").contains("7h 24min"))
        capture("briefing-archive-current")
        nativeBack()
        waitForScreen("briefing-archive-compare")
        nativeBack()
        waitForScreen("briefing-archive-detail")
        XCTAssertEqual(visibleText("dashboard-morning-briefing-recovery-title"), heading)
        nativeBack()
        waitForScreen("briefing-archive-screen")

        relaunchPreservingFixture()
        openArchive()
        tap(entryID(daysAgo: 1))
        waitForScreen("briefing-archive-detail")
        XCTAssertEqual(visibleText("dashboard-morning-briefing-recovery-title"), heading)
        XCTAssertEqual(visibleText("dashboard-morning-briefing-guide-message"), guide)
        XCTAssertEqual(visibleText("briefing-archive-created"), created)
        tap("briefing-archive-evidence")
        waitForScreen("briefing-archive-compare")
        assertComparison()
    }

    func testHistoryKeepsSelectedDateAndDoesNotInventMissingBriefing() {
        selectHistoryDate(daysAgo: 2)
        tap("today-history-briefing-archive")
        waitForScreen("briefing-archive-current")
        XCTAssertTrue(element("briefing-archive-missing").waitForExistence(timeout: 8))
        capture("briefing-archive-missing-history")
        tap("briefing-archive-list-link")
        waitForScreen("briefing-archive-screen")
        nativeBack()
        waitForScreen("briefing-archive-current")
        nativeBack()
        waitForScreen("today-date-history")

        let datePicker = element("dashboard-date-picker")
        let selectedDate = date(daysAgo: 2)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.setLocalizedDateFormatFromTemplate("yMMMd")
        XCTAssertEqual(datePicker.value as? String, formatter.string(from: selectedDate))
        tap("today-date-return")
        XCTAssertTrue(element("today-briefing-archive").waitForExistence(timeout: 8))
        openArchive()
        tap(entryID(daysAgo: 2))
        waitForScreen("briefing-archive-current")
        XCTAssertTrue(element("briefing-archive-missing").waitForExistence(timeout: 8))
    }

    func testHistorySavedBriefingOpensSelectedOriginalAndReturnsToDate() {
        selectHistoryDate(daysAgo: 1)
        tap("today-history-briefing-archive")
        waitForScreen("briefing-archive-detail")
        XCTAssertFalse(element("briefing-archive-missing").exists)
        XCTAssertFalse(visibleText("briefing-archive-created").isEmpty)
        capture("briefing-archive-saved-history")
        tap("briefing-archive-evidence")
        waitForScreen("briefing-archive-compare")
        assertComparison()
        nativeBack()
        waitForScreen("briefing-archive-detail")
        nativeBack()
        waitForScreen("today-date-history")
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.setLocalizedDateFormatFromTemplate("yMMMd")
        XCTAssertEqual(element("dashboard-date-picker").value as? String,
                       formatter.string(from: date(daysAgo: 1)))
    }

    func testEmptyArchiveLinksToCurrentMeasurements() {
        launchFixture(extraArguments: ["--ui-briefing-empty"])
        openArchive()
        XCTAssertTrue(element("briefing-archive-empty").waitForExistence(timeout: 8))
        capture("briefing-archive-empty")
        tap("briefing-archive-current-link")
        waitForScreen("briefing-archive-current")
        XCTAssertTrue(element("briefing-archive-missing").waitForExistence(timeout: 8))
        nativeBack()
        XCTAssertTrue(element("briefing-archive-empty").waitForExistence(timeout: 8))
    }

    func testArchiveDistinguishesCurrentReadFailureFromMissingRecord() {
        launchFixture(extraArguments: ["--ui-briefing-read-failure"])
        openArchive()
        tap(entryID(daysAgo: 1))
        waitForScreen("briefing-archive-detail")
        tap("briefing-archive-evidence")
        waitForScreen("briefing-archive-compare")
        XCTAssertTrue(visibleText("briefing-archive-original-sleep").contains("7h 5min"))
        XCTAssertTrue(element("briefing-archive-status-sleep-unavailable").waitForExistence(timeout: 8))
        XCTAssertFalse(element("briefing-archive-status-sleep-changed").exists)
        XCTAssertFalse(element("briefing-archive-missing").exists)
        capture("briefing-archive-read-failure")
    }

    func testFirstOpenedMorningBriefingIsArchivedAndReopened() {
        tap("briefing-entry-card")
        waitForScreen("dashboard-morning-briefing-screen")
        let heading = visibleText("dashboard-morning-briefing-recovery-title")
        let guide = visibleText("dashboard-morning-briefing-guide-message")
        capture("briefing-morning-opened")
        tap("briefing-archive-toolbar")
        waitForScreen("briefing-archive-screen")
        tap(entryID(daysAgo: 0))
        waitForScreen("briefing-archive-detail")
        XCTAssertEqual(visibleText("dashboard-morning-briefing-recovery-title"), heading)
        let created = visibleText("briefing-archive-created")
        capture("briefing-archive-first-saved")

        relaunchPreservingFixture()
        openArchive()
        tap(entryID(daysAgo: 0))
        waitForScreen("briefing-archive-detail")
        XCTAssertEqual(visibleText("dashboard-morning-briefing-recovery-title"), heading)
        XCTAssertEqual(visibleText("dashboard-morning-briefing-guide-message"), guide)
        XCTAssertEqual(visibleText("briefing-archive-created"), created)

        nativeBack()
        nativeBack()
        tap("briefing-entry-card")
        waitForScreen("dashboard-morning-briefing-screen")
        tap("dashboard-morning-briefing-dismiss")
        XCTAssertTrue(element("briefing-entry-card").waitForExistence(timeout: 8))
        openArchive()
        tap(entryID(daysAgo: 0))
        waitForScreen("briefing-archive-detail")
        XCTAssertEqual(visibleText("briefing-archive-created"), created)
    }

    func testArchiveCheckInLinkOpensSchedule() {
        openArchive()
        tap("briefing-archive-checkin")
        waitForScreen("checkin-schedule-screen")
        capture("briefing-archive-checkin-schedule")
        nativeBack()
        waitForScreen("briefing-archive-screen")
    }

    func testArchiveDetailCheckInLinkReturnsToSavedBriefing() {
        openArchive()
        tap(entryID(daysAgo: 1))
        waitForScreen("briefing-archive-detail")
        tap("briefing-archive-checkin")
        waitForScreen("checkin-schedule-screen")
        nativeBack()
        waitForScreen("briefing-archive-detail")
        XCTAssertFalse(visibleText("briefing-archive-created").isEmpty)
    }

    func testArchiveComparisonCheckInLinkReturnsToComparedRecord() {
        openArchive()
        tap(entryID(daysAgo: 1))
        waitForScreen("briefing-archive-detail")
        tap("briefing-archive-evidence")
        waitForScreen("briefing-archive-compare")
        tap("briefing-archive-checkin")
        waitForScreen("checkin-schedule-screen")
        nativeBack()
        waitForScreen("briefing-archive-compare")
        XCTAssertTrue(visibleText("briefing-archive-original-sleep").contains("7h 5min"))
    }

    func testCheckInScheduleReturnsToArchive() {
        openSchedule()
        capture("checkin-schedule")
        tap("checkin-archive-link")
        waitForScreen("briefing-archive-screen")
        tap(entryID(daysAgo: 1))
        waitForScreen("briefing-archive-detail")
    }

    // MARK: - Schedule settings

    func testDailyReminderSaveAndTurnOffPersists() {
        openCheckInSettings()
        XCTAssertTrue(app.setSwitch("checkin-enabled", to: true))
        XCTAssertTrue(element("checkin-daily").isSelected)
        tap("checkin-daily")
        let time = element("checkin-time")
        XCTAssertTrue(time.waitForExistence(timeout: 8))
        capture("checkin-settings-daily")
        tap("checkin-settings-save")
        waitForScreen("checkin-schedule-screen")
        assertStatus("Notification scheduled")
        let scheduled = visibleText("checkin-next-notification")
        XCTAssertNotEqual(scheduled, "No notification scheduled")
        capture("checkin-scheduled-daily")

        relaunchPreservingFixture()
        openSchedule()
        assertStatus("Notification scheduled")
        XCTAssertEqual(visibleText("checkin-next-notification"), scheduled)
        tap("checkin-settings-link")
        waitForScreen("checkin-settings-screen")
        XCTAssertTrue(element("checkin-daily").isSelected)
        XCTAssertEqual(element("checkin-enabled").value as? String, "1")
        XCTAssertTrue(app.setSwitch("checkin-enabled", to: false))
        tap("checkin-settings-save")
        assertStatus("Reminders off")
        capture("checkin-reminders-off")
        relaunchPreservingFixture()
        openSchedule()
        assertStatus("Reminders off")
    }

    func testWeeklyReminderChangesWeekdayTimeAndCancelKeepsSavedSchedule() {
        openCheckInSettings()
        XCTAssertTrue(app.setSwitch("checkin-enabled", to: true))
        tap("checkin-weekly")
        XCTAssertTrue(element("checkin-weekly").isSelected)
        tap("checkin-weekday")
        tap("checkin-weekday-4")
        XCTAssertTrue(visibleText("checkin-weekday").contains("Wednesday"))
        let savedHour = changeReminderHour()
        XCTAssertTrue(element("checkin-reminder-preview").waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Every Wednesday")).firstMatch.waitForExistence(timeout: 8))
        capture("checkin-settings-weekly")
        tap("checkin-settings-save")
        assertStatus("Notification scheduled")
        let savedNext = visibleText("checkin-next-notification")
        XCTAssertNotEqual(savedNext, "No notification scheduled")
        capture("checkin-scheduled-weekly")

        relaunchPreservingFixture()
        openSchedule()
        XCTAssertEqual(visibleText("checkin-next-notification"), savedNext)
        tap("checkin-settings-link")
        waitForScreen("checkin-settings-screen")
        XCTAssertTrue(element("checkin-weekly").isSelected)
        XCTAssertTrue(visibleText("checkin-weekday").contains("Wednesday"))
        XCTAssertEqual(reminderHour().value as? String, savedHour)
        tap("checkin-daily")
        XCTAssertTrue(element("checkin-daily").isSelected)
        XCTAssertFalse(element("checkin-settings-cancel").exists)
        nativeBack()
        XCTAssertEqual(visibleText("checkin-next-notification"), savedNext)

        relaunchPreservingFixture()
        openSchedule()
        XCTAssertEqual(visibleText("checkin-next-notification"), savedNext)
        tap("checkin-settings-link")
        waitForScreen("checkin-settings-screen")
        XCTAssertTrue(element("checkin-weekly").isSelected)
        XCTAssertTrue(visibleText("checkin-weekday").contains("Wednesday"))
        XCTAssertEqual(reminderHour().value as? String, savedHour)
    }

    func testDeniedNotificationsShowScheduleUnavailableAfterRelaunch() {
        let args = ["--ui-briefing-checkin-notification-denied"]
        launchFixture(extraArguments: args)
        openCheckInSettings()
        XCTAssertTrue(app.setSwitch("checkin-enabled", to: true))
        tap("checkin-settings-save")
        assertStatus("Notifications are disabled in Settings")
        XCTAssertEqual(visibleText("checkin-next-notification"), "No notification scheduled")
        capture("checkin-notification-denied")
        tap("checkin-settings-link")
        waitForScreen("checkin-settings-screen")
        XCTAssertTrue(element("checkin-open-system-settings").waitForExistence(timeout: 8))
        XCTAssertFalse(element("checkin-open-system-settings").isEnabled)
        capture("checkin-settings-notification-denied")
        relaunchPreservingFixture(extraArguments: args)
        openSchedule()
        assertStatus("Notifications are disabled in Settings")
        XCTAssertEqual(visibleText("checkin-next-notification"), "No notification scheduled")
    }

    func testPhysicalNotificationScheduleReadback() throws {
#if targetEnvironment(simulator)
        throw XCTSkip("Real notification verification requires an isolated physical QA app.")
#else
        guard ProcessInfo.processInfo.environment["DUNE_BRIEFING_REAL_NOTIFICATIONS"] == "1" else {
            throw XCTSkip("Physical notification verification requires the explicit QA runner opt-in.")
        }
        let qa = XCUIApplication(bundleIdentifier: "com.raftel.dailve.briefingcheckinqa")
        var configuration = launchConfiguration
        configuration.additionalArguments.append("--ui-checkin-real-notifications")
        app.terminate()
        app = qa
        app.launchArguments = configuration.launchArguments
        app.launchEnvironment.merge(configuration.additionalEnvironment) { _, new in new }
        app.launch()
        try waitForInitialScreenReady()

        // Run this even when an earlier assertion fails, using the same isolated QA app.
        let cleanupConfiguration = configuration
        addTeardownBlock { @MainActor [self] () async throws in
            var preserved = cleanupConfiguration
            preserved.additionalArguments.removeAll {
                $0 == "--ui-briefing-reset" || $0 == "--ui-briefing-checkin-reset"
            }
            app.terminate()
            app.launchArguments = preserved.launchArguments
            app.launch()
            try waitForInitialScreenReady()
            openCheckInSettings()
            XCTAssertTrue(app.setSwitch("checkin-enabled", to: false))
            tap("checkin-settings-save")
            assertStatus("Reminders off")
            XCTAssertEqual(visibleText("checkin-next-notification"), "No notification scheduled")
            capture("checkin-physical-notification-cleared")
        }

        openCheckInSettings()
        XCTAssertTrue(app.setSwitch("checkin-enabled", to: true))
        tap("checkin-daily")
        tap("checkin-settings-save")
        acceptQANotificationPermissionIfPresented()
        assertStatus("Notification scheduled")
        let daily = visibleText("checkin-next-notification")
        XCTAssertNotEqual(daily, "No notification scheduled")
        capture("checkin-physical-notification-daily")

        tap("checkin-settings-link")
        waitForScreen("checkin-settings-screen")
        tap("checkin-weekly")
        tap("checkin-weekday")
        tap("checkin-weekday-4")
        XCTAssertTrue(visibleText("checkin-weekday").contains("Wednesday"))
        let savedHour = changeReminderHour()
        tap("checkin-settings-save")
        assertStatus("Notification scheduled")
        XCTAssertNotEqual(visibleText("checkin-next-notification"), daily)
        capture("checkin-physical-notification-weekly")

        tap("checkin-settings-link")
        waitForScreen("checkin-settings-screen")
        XCTAssertTrue(element("checkin-weekly").isSelected)
        XCTAssertEqual(reminderHour().value as? String, savedHour)
        XCTAssertTrue(app.setSwitch("checkin-enabled", to: false))
        tap("checkin-settings-save")
        assertStatus("Reminders off")
        XCTAssertEqual(visibleText("checkin-next-notification"), "No notification scheduled")
        capture("checkin-physical-notification-off")
#endif
    }

    private func acceptQANotificationPermissionIfPresented() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = springboard.alerts.firstMatch
        guard alert.waitForExistence(timeout: 3) else { return }
        // Only the explicitly launched QA app's notification prompt may be accepted.
        XCTAssertTrue(alert.label.localizedCaseInsensitiveContains("DUNE")
                      || alert.staticTexts.allElementsBoundByIndex.contains {
                          $0.label.localizedCaseInsensitiveContains("DUNE")
                      })
        let allow = alert.buttons["Allow"].firstMatch
        let koreanAllow = alert.buttons["허용"].firstMatch
        if allow.exists { allow.tap() }
        else if koreanAllow.exists { koreanAllow.tap() }
        else { XCTFail("QA notification permission button unavailable") }
    }

    // MARK: - Daily check-in

    func testCompleteCheckInAndEditReflectionPersists() {
        openCheckIn()
        assertEvidence(workout: "Walking", habit: "Reading")
        capture("checkin-read-only-evidence")
        chooseAnswer(0)
        tap("checkin-save")
        assertResult(status: "Check-in completed", answer: "I followed my plan")
        capture("checkin-completed")
        tap("checkin-result-archive-link")
        waitForScreen("briefing-archive-screen")
        nativeBack()
        assertResult(status: "Check-in completed", answer: "I followed my plan")
        tap("checkin-result-settings-link")
        waitForScreen("checkin-settings-screen")
        XCTAssertFalse(element("checkin-settings-cancel").exists)
        nativeBack()
        assertResult(status: "Check-in completed", answer: "I followed my plan")
        XCTAssertFalse(element("checkin-result-close").exists)
        nativeBack()
        waitForScreen("checkin-schedule-screen")

        relaunchPreservingFixture()
        openSchedule()
        tap("checkin-start")
        assertResult(status: "Check-in completed", answer: "I followed my plan")
        tap("checkin-edit")
        waitForScreen("checkin-screen")
        XCTAssertTrue(element("checkin-answer-0").isSelected)
        chooseAnswer(1)
        tap("checkin-save")
        assertResult(status: "Check-in completed", answer: "I did some of it")
        capture("checkin-edited")

        relaunchPreservingFixture()
        openSchedule()
        tap("checkin-start")
        assertResult(status: "Check-in completed", answer: "I did some of it")
    }

    func testCancelCheckInPreservesExistingAnswer() {
        openCheckIn()
        chooseAnswer(0)
        XCTAssertFalse(element("checkin-cancel").exists)
        nativeBack()
        waitForScreen("checkin-schedule-screen")
        tap("checkin-start")
        waitForScreen("checkin-screen")
        XCTAssertFalse(element("checkin-answer-0").isSelected)
        chooseAnswer(2)
        tap("checkin-save")
        assertResult(status: "Check-in completed", answer: "I took a break")
        tap("checkin-edit")
        waitForScreen("checkin-screen")
        chooseAnswer(1)
        XCTAssertFalse(element("checkin-cancel").exists)
        nativeBack()
        assertResult(status: "Check-in completed", answer: "I took a break")
        capture("checkin-edit-cancelled")

        relaunchPreservingFixture()
        openSchedule()
        tap("checkin-start")
        assertResult(status: "Check-in completed", answer: "I took a break")
    }

    func testSkipCheckInPersistsWithoutReflection() {
        openCheckIn()
        chooseAnswer(0)
        tap("checkin-skip")
        assertResult(status: "Skipped today", answer: "No reflection")
        capture("checkin-skipped")

        relaunchPreservingFixture()
        openSchedule()
        tap("checkin-start")
        assertResult(status: "Skipped today", answer: "No reflection")
        tap("checkin-edit")
        waitForScreen("checkin-screen")
        XCTAssertFalse(element("checkin-skip").exists)
        XCTAssertFalse(element("checkin-answer-0").isSelected)
        chooseAnswer(2)
        tap("checkin-save")
        assertResult(status: "Check-in completed", answer: "I took a break")
    }

    func testCompleteCheckInWithoutEvidenceOrOptionalReflection() {
        let args = ["--ui-briefing-checkin-empty"]
        launchFixture(extraArguments: args)
        openCheckIn()
        assertEvidence(workout: "No workout records", habit: "No habit records")
        capture("checkin-empty-evidence")
        tap("checkin-save")
        assertResult(status: "Check-in completed", answer: "No reflection")
        relaunchPreservingFixture(extraArguments: args)
        openSchedule()
        tap("checkin-start")
        assertResult(status: "Check-in completed", answer: "No reflection")
    }

    // Capture the native screen independently of functional regression selectors.
    func testDesignCaptureNativeFlow() throws {
        try launchDesignCaptureFixture()
        navigateToDashboard()
        _ = app.scrollToHittableElementIfNeeded("today-briefing-archive", maxSwipes: 8)
        XCTAssertTrue(element("today-briefing-archive").isHittable)
        capture("today-briefing-checkin-entry")
        tap("today-briefing-archive")
        waitForScreen("briefing-archive-screen")
        capture("briefing-archive-native-list")
        tap(entryID(daysAgo: 1))
        waitForScreen("briefing-archive-detail")
        capture("briefing-archive-native-detail")
        tap("briefing-archive-evidence")
        waitForScreen("briefing-archive-compare")
        XCTAssertTrue(element("briefing-archive-status-sleep-changed").waitForExistence(timeout: 8))
        XCTAssertTrue(element("briefing-archive-status-rhr-added").waitForExistence(timeout: 8))
        capture("briefing-archive-native-compare")
        tap("briefing-archive-checkin")
        waitForScreen("checkin-schedule-screen")
        capture("checkin-native-schedule")
        tap("checkin-settings-link")
        waitForScreen("checkin-settings-screen")
        XCTAssertTrue(app.setSwitch("checkin-enabled", to: true))
        tap("checkin-weekly")
        tap("checkin-weekday")
        tap("checkin-weekday-4")
        capture("checkin-native-settings")
        XCTAssertFalse(element("checkin-settings-cancel").exists)
        nativeBack()
        tap("checkin-start")
        waitForScreen("checkin-screen")
        chooseAnswer(0)
        capture("checkin-native-reflection")
        tap("checkin-save")
        waitForScreen("checkin-result-screen")
        XCTAssertTrue(element("checkin-result-answer").waitForExistence(timeout: 8))
        capture("checkin-native-completed")
    }

    func testCheckInNavigationDesignCapture() throws {
        try launchDesignCaptureFixture()
        openSchedule()
        tap("checkin-settings-link")
        waitForScreen("checkin-settings-screen")
        XCTAssertTrue(app.setSwitch("checkin-enabled", to: true))
        tap("checkin-weekly")
        tap("checkin-weekday")
        tap("checkin-weekday-4")
        XCTAssertFalse(element("checkin-settings-cancel").exists)
        XCTAssertTrue(element("checkin-settings-save").isHittable)
        capture("checkin-native-settings")
        nativeBack()
        waitForScreen("checkin-schedule-screen")
        tap("checkin-start")
        waitForScreen("checkin-screen")
        chooseAnswer(0)
        XCTAssertFalse(element("checkin-cancel").exists)
        XCTAssertTrue(element("checkin-save").isHittable)
        capture("checkin-native-reflection")
        tap("checkin-save")
        waitForScreen("checkin-result-screen")
        XCTAssertTrue(element("checkin-result-answer").waitForExistence(timeout: 8))
        XCTAssertFalse(element("checkin-result-close").exists)
        capture("checkin-native-completed")
        tap("checkin-edit")
        waitForScreen("checkin-screen")
        XCTAssertTrue(element("checkin-answer-0").isSelected)
        XCTAssertFalse(element("checkin-skip").exists)
        capture("checkin-native-edit-reflection")
        nativeBack()
        waitForScreen("checkin-result-screen")
        nativeBack()
        waitForScreen("checkin-schedule-screen")
    }

    private func launchDesignCaptureFixture() throws {
        var configuration = launchConfiguration
        for (flag, value) in [("-AppleLanguages", "(ko)"), ("-AppleLocale", "ko_KR")] {
            if let index = configuration.additionalArguments.firstIndex(of: flag) {
                configuration.additionalArguments[index + 1] = value
            }
        }
        configuration.additionalArguments += ["--ui-test-theme", "desertWarm", "--ui-test-style", "dark"]
        launchApp(with: configuration)
        try waitForInitialScreenReady()
    }

    // MARK: - Shared actions and assertions

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(id)
        if !target.exists || !target.isHittable {
            let scroll = app.scrollViews.allElementsBoundByIndex.first { $0.isHittable }
                ?? app.collectionViews.allElementsBoundByIndex.first { $0.isHittable }
            if let scroll, target.exists {
                _ = app.revealFullyVisible(id, in: scroll)
            }
            if !target.exists || !target.isHittable {
                _ = app.scrollToHittableElementIfNeeded(id, maxSwipes: 8)
            }
        }
        XCTAssertTrue(target.waitForExistence(timeout: 8), id, file: file, line: line)
        XCTAssertTrue(target.isHittable && target.isEnabled, id, file: file, line: line)
        target.tap()
    }

    private func waitForScreen(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element(id).waitForExistence(timeout: 10), id, file: file, line: line)
    }

    private func visibleText(_ id: String, file: StaticString = #filePath, line: UInt = #line) -> String {
        let target = element(id)
        XCTAssertTrue(target.waitForExistence(timeout: 8), id, file: file, line: line)
        let label = target.label
        let value = target.value as? String ?? ""
        return value.isEmpty || label == value ? label : [label, value].filter { !$0.isEmpty }.joined(separator: " ")
    }

    private func nativeBack() {
        let back = app.buttons["BackButton"].firstMatch
        if back.exists && back.isHittable {
            back.tap()
        } else {
            let button = app.navigationBars.firstMatch.buttons.firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 5) && button.isHittable)
            XCTAssertNotEqual(button.identifier, "checkin-settings-save")
            XCTAssertNotEqual(button.identifier, "checkin-save")
            button.tap()
        }
    }

    private func capture(_ label: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = label
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func launchFixture(extraArguments: [String]) {
        var configuration = launchConfiguration
        configuration.additionalArguments += extraArguments
        launchApp(with: configuration)
    }

    private func relaunchPreservingFixture(extraArguments: [String] = []) {
        var configuration = launchConfiguration
        configuration.additionalArguments.removeAll {
            $0 == "--ui-briefing-reset" || $0 == "--ui-briefing-checkin-reset"
        }
        configuration.additionalArguments += extraArguments
        launchApp(with: configuration)
    }

    private func date(daysAgo: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: -daysAgo, to: .now)!
    }

    private func dateKey(daysAgo: Int) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date(daysAgo: daysAgo))
    }

    private func entryID(daysAgo: Int) -> String {
        "briefing-archive-entry-\(dateKey(daysAgo: daysAgo))"
    }

    private func selectHistoryDate(daysAgo: Int) {
        tap("dashboard-date-picker")
        if !Calendar.current.isDate(date(daysAgo: daysAgo), equalTo: .now, toGranularity: .month) {
            tap("today-date-previous-month")
        }
        tap("today-date-day-\(dateKey(daysAgo: daysAgo))")
        tap("today-date-apply")
        waitForScreen("today-date-history")
    }

    private func openArchive() {
        navigateToDashboard()
        tap("today-briefing-archive")
        waitForScreen("briefing-archive-screen")
    }

    private func assertComparison() {
        XCTAssertTrue(visibleText("briefing-archive-original-sleep").contains("7h 5min"))
        XCTAssertTrue(visibleText("briefing-archive-current-sleep").contains("7h 24min"))
        XCTAssertEqual(visibleText("briefing-archive-original-rhr"), "No record")
        XCTAssertTrue(visibleText("briefing-archive-current-rhr").contains("56"))
        XCTAssertTrue(visibleText("briefing-archive-original-hrv").contains("48"))
        XCTAssertTrue(visibleText("briefing-archive-current-hrv").contains("48"))
        XCTAssertTrue(element("briefing-archive-status-sleep-changed").waitForExistence(timeout: 8))
        XCTAssertTrue(element("briefing-archive-status-rhr-added").waitForExistence(timeout: 8))
        XCTAssertTrue(element("briefing-archive-status-hrv-unchanged").waitForExistence(timeout: 8))
    }

    private func openSchedule() {
        navigateToDashboard()
        tap("today-checkin")
        waitForScreen("checkin-schedule-screen")
    }

    private func openCheckInSettings() {
        openSchedule()
        tap("checkin-settings-link")
        waitForScreen("checkin-settings-screen")
    }

    private func openCheckIn() {
        openSchedule()
        tap("checkin-start")
        waitForScreen("checkin-screen")
    }

    private func assertEvidence(workout: String, habit: String) {
        let workouts = element("checkin-workout-records")
        let habits = element("checkin-habit-records")
        XCTAssertTrue(workouts.waitForExistence(timeout: 8))
        XCTAssertTrue(habits.waitForExistence(timeout: 8))
        XCTAssertTrue(workouts.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", workout)).firstMatch.exists)
        XCTAssertTrue(habits.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", habit)).firstMatch.exists)
    }

    private func chooseAnswer(_ index: Int) {
        let id = "checkin-answer-\(index)"
        tap(id)
        XCTAssertTrue(element(id).isSelected)
    }

    private func assertStatus(_ status: String) {
        let field = element("checkin-notification-status")
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        let expected = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            field.label == status || field.value as? String == status
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expected], timeout: 8), .completed)
    }

    private func assertResult(status: String, answer: String) {
        waitForScreen("checkin-result-screen")
        XCTAssertEqual(visibleText("checkin-result-status"), status)
        XCTAssertEqual(visibleText("checkin-result-answer"), answer)
    }

    private func reminderHour() -> XCUIElement {
        let time = element("checkin-time")
        XCTAssertTrue(time.waitForExistence(timeout: 8))
        if !time.isHittable {
            XCTAssertTrue(app.scrollToHittableElementIfNeeded("checkin-time", maxSwipes: 6))
        }
        let hour = time.pickerWheels.firstMatch.exists ? time.pickerWheels.firstMatch : app.pickerWheels.firstMatch
        XCTAssertTrue(hour.waitForExistence(timeout: 8) && hour.isHittable)
        return hour
    }

    private func changeReminderHour() -> String? {
        let hour = reminderHour()
        let previous = hour.value as? String
        // Both native 12- and 24-hour wheels expose these two-digit hours.
        let requested = previous?.contains("10") == true ? "11" : "10"
        hour.adjust(toPickerWheelValue: requested)
        XCTAssertNotEqual(hour.value as? String, previous)
        return hour.value as? String
    }
}
