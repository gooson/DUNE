@preconcurrency import XCTest

/// Synthetic local records and the opt-in mock Health source keep the day reproducible.
@MainActor
final class TodayTimelineUITests: SeededUITestBaseCase {
    private enum Fixture {
        static let morning = "today-timeline-row-workout-record-D1600000-0000-4000-8000-000000000011"
        static let afternoon = "today-timeline-row-workout-record-D1600000-0000-4000-8000-000000000012"
        static let past = "today-timeline-row-workout-record-D1600000-0000-4000-8000-000000000013"
        static let completed = "today-timeline-row-plan-D1600000-0000-4000-8000-000000000021"
        static let pending = "today-timeline-row-plan-D1600000-0000-4000-8000-000000000022"
        static let water = "today-timeline-row-habit-D1600000-0000-4000-8000-000000000031"
    }

    override var initialTabSelectionArgument: String? { "today" }

    override var additionalLaunchArguments: [String] {
        ["--ui-today-timeline-fixture", "--ui-reset-weekly-workout-plan",
         "-morningBriefingDisabled", "YES",
         "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + VisualAudit.crimsonWakeArguments
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func capture(_ name: String) {
        if VisualAudit.isEnabled { VisualAudit.capture(name) }
        else { addScreenshotAttachment(named: name) }
    }

    private func openTimeline() -> XCUIElement {
        let open = app.buttons["today-timeline-open"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("today-timeline-open"))
        open.auditTap()
        let scroll = app.scrollViews["today-timeline-scroll"].firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 10))
        XCTAssertTrue(element("today-timeline-date").waitForExistence(timeout: 5))
        return scroll
    }

    private func goBack() {
        // Duo in the folded posture exposes the system Back button in the side toolbar.
        let navigationBack = app.navigationBars.buttons.firstMatch
        let back = navigationBack.exists ? navigationBack : app.buttons["BackButton"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.auditTap()
    }

    private func dayIdentifier(_ date: Date) -> String {
        var format = Date.ISO8601FormatStyle().year().month().day()
        format.timeZone = Calendar.current.timeZone
        return "today-date-day-" + date.formatted(format)
    }

    private func chooseYesterday() {
        let picker = app.buttons["dashboard-date-picker"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        picker.auditTap()
        let yesterday = Calendar.current.date(byAdding: .day, value: -1,
                                              to: Calendar.current.startOfDay(for: Date()))!
        let day = app.buttons[dayIdentifier(yesterday)].firstMatch
        if !Calendar.current.isDate(yesterday, equalTo: Date(), toGranularity: .month) {
            let previous = app.buttons["today-date-previous-month"].firstMatch
            XCTAssertTrue(previous.waitForExistence(timeout: 5))
            previous.auditTap()
        }
        XCTAssertTrue(day.waitForExistence(timeout: 5))
        day.auditTap()
        let apply = app.buttons["today-date-apply"].firstMatch
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        apply.auditTap()
        XCTAssertTrue(element("today-date-history").waitForExistence(timeout: 10))
    }

    private func relaunch(healthFlag: String) {
        var configuration = launchConfiguration
        configuration.additionalArguments.append(healthFlag)
        launchApp(with: configuration)
        XCTAssertTrue(app.hasPrimaryNavigation(timeout: 10))
    }

    func testDaytimeVisualInsightAndTimelineInLightAppearance() {
        var configuration = launchConfiguration
        if let index = configuration.additionalArguments.firstIndex(of: "--ui-test-style") {
            configuration.additionalArguments.removeSubrange(index...index + 1)
        }
        configuration.additionalArguments += [
            "--ui-today-brief-fixture", "--ui-today-insight-fixture",
            "--ui-dashboard-hour", "16", "--ui-dashboard-minute", "20",
            "--ui-test-style", "light"
        ]
        configuration.additionalEnvironment["DUNE_UI_VITAL_SOURCE"] = "today-brief"
        launchApp(with: configuration)

        let dashboardScroll = app.scrollViews["dashboard-root-scroll"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("today-insight-card", in: dashboardScroll))
        XCTAssertTrue(element("today-brief-sleep").waitForExistence(timeout: 12))
        XCTAssertTrue(element("today-brief-sleep-interpretation").exists)
        capture("T03-today-visual-daytime-1620-light-insight")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("today-timeline-open", maxSwipes: 8))
        XCTAssertTrue(element("today-timeline-dial-preview").exists)
        XCTAssertTrue(element("today-timeline-now").exists)
        capture("T03-today-visual-daytime-1620-light-timeline-preview")

        XCTAssertTrue(app.scrollToHittableElementIfNeeded("today-brief-evidence-link", maxSwipes: 8))
        app.buttons["today-brief-evidence-link"].firstMatch.tap()
        XCTAssertTrue(element("today-insight-evidence-cutoff").waitForExistence(timeout: 8))
        capture("T22-today-visual-daytime-1620-light-evidence")
        goBack()

        let scroll = openTimeline()
        XCTAssertTrue(element(Fixture.morning).waitForExistence(timeout: 10))
        XCTAssertTrue(element(Fixture.afternoon).waitForExistence(timeout: 5))
        XCTAssertTrue(element("today-timeline-timed").exists)
        XCTAssertTrue(element("today-timeline-dial-detail").exists)
        XCTAssertTrue(element("today-timeline-now").exists)
        XCTAssertTrue(element("today-timeline-marker-workout-record-D1600000-0000-4000-8000-000000000011").exists)
        capture("T24-today-visual-daytime-1620-light-clock-and-records")
        XCTAssertTrue(app.revealFullyVisible(Fixture.pending, in: scroll))
        capture("T24-today-visual-daytime-1620-light-untimed-plan")
    }

    func testTodayPreviewAndDatedTimeline() {
        navigateToDashboard()
        let open = app.buttons["today-timeline-open"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("today-timeline-open"))
        capture("T03-Today-timeline-preview")

        let scroll = openTimeline()
        let sleep = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "today-timeline-row-sleep-")).firstMatch
        XCTAssertTrue(sleep.waitForExistence(timeout: 10),
                      "The overnight sleep interval belongs to its end day")
        XCTAssertTrue(element("today-timeline-timed").waitForExistence(timeout: 5))
        XCTAssertTrue(element(Fixture.morning).waitForExistence(timeout: 10))
        XCTAssertTrue(element(Fixture.afternoon).waitForExistence(timeout: 5))
        XCTAssertTrue(element(Fixture.pending).waitForExistence(timeout: 5))
        XCTAssertFalse(element(Fixture.completed).exists,
                       "A linked completed plan must share the actual workout row")
        capture("T21-Today-timeline-timed-records")
        XCTAssertTrue(app.revealFullyVisible(Fixture.pending, in: scroll))
        capture("T21-Today-timeline-records-and-plan")
    }

    func testPastDateUsesExistingPickerAndKeepsDate() {
        navigateToDashboard()
        chooseYesterday()
        capture("T22-Today-past-preview")
        let scroll = openTimeline()
        let heading = element("today-timeline-date")
        XCTAssertTrue(element(Fixture.past).waitForExistence(timeout: 10))
        XCTAssertFalse(element(Fixture.morning).exists, "A workout from today belongs to today's timeline")
        let selectedHeading = heading.label
        XCTAssertFalse(selectedHeading.isEmpty)
        XCTAssertTrue(app.revealFullyVisible(Fixture.past, in: scroll))
        capture("T22-Today-timeline-past-day")

        // The sheet's selected day must survive returning from this same-tab route.
        goBack()
        XCTAssertTrue(element("today-date-history").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["today-timeline-open"].firstMatch.waitForExistence(timeout: 5))
        _ = openTimeline()
        XCTAssertEqual(heading.label, selectedHeading)
    }

    func testExpandedBackupWarningKeepsDatePickerReachable() {
        var configuration = launchConfiguration
        configuration.additionalArguments += ["-workoutBackupIncomplete", "YES"]
        launchApp(with: configuration)
        navigateToDashboard()

        let warning = app.buttons["workout-backup-incomplete"].firstMatch
        XCTAssertTrue(warning.waitForExistence(timeout: 5))
        warning.auditTap()
        let explanation = app.staticTexts["workout-backup-warning-detail"].firstMatch
        XCTAssertTrue(explanation.waitForExistence(timeout: 5))

        let datePicker = app.buttons["dashboard-date-picker"].firstMatch
        XCTAssertTrue(datePicker.isHittable)
        XCTAssertFalse(datePicker.frame.intersects(warning.frame))
        XCTAssertFalse(datePicker.frame.intersects(explanation.frame))
        capture("T03-Today-expanded-backup-warning")

        chooseYesterday()
        _ = openTimeline()
        XCTAssertTrue(element(Fixture.past).waitForExistence(timeout: 10))
        capture("T24-Today-timeline-under-backup-warning")
    }

    func testTimedOrderAndUntimedWaterAndPlan() {
        let scroll = openTimeline()
        let morning = element(Fixture.morning)
        let afternoon = element(Fixture.afternoon)
        let untimed = element("today-timeline-untimed")
        XCTAssertTrue(morning.waitForExistence(timeout: 10))
        XCTAssertTrue(afternoon.waitForExistence(timeout: 5))
        XCTAssertTrue(element("today-timeline-timed").exists)
        XCTAssertTrue(untimed.waitForExistence(timeout: 5))
        XCTAssertTrue(element(Fixture.water).waitForExistence(timeout: 5))
        XCTAssertTrue(element(Fixture.pending).waitForExistence(timeout: 5))
        XCTAssertLessThan(morning.frame.midY, afternoon.frame.midY,
                          "Timed workouts must follow their physical start order")
        XCTAssertLessThan(afternoon.frame.midY, untimed.frame.midY,
                          "Date-only records must follow timed records")
        XCTAssertTrue(app.revealFullyVisible(Fixture.water, in: scroll))
        capture("T21-Today-timeline-untimed-water-and-plan")
    }

    func testWorkoutDetailBackKeepsTodayAndScrollPosition() {
        let scroll = openTimeline()
        let workout = element(Fixture.afternoon)
        XCTAssertTrue(workout.waitForExistence(timeout: 10))
        let date = element("today-timeline-date")
        let initialDateY = date.frame.midY
        let isLandscape = scroll.frame.width > scroll.frame.height
        if isLandscape {
            // The workout can fit on the first unfolded screen. Move into the lower
            // records first so the round trip always exercises a real scroll offset.
            XCTAssertTrue(app.revealFullyVisible(Fixture.water, in: scroll))
        }
        XCTAssertTrue(app.revealFullyVisible(Fixture.afternoon, in: scroll))
        if isLandscape {
            XCTAssertGreaterThan(initialDateY - date.frame.midY, 58,
                                 "This round trip must begin in a scrolled timeline")
        }
        let dateBefore = date.label
        capture("T22-Today-timeline-before-workout-open")
        let positionBefore = workout.frame.midY
        workout.auditTap()
        XCTAssertTrue(app.scrollViews["exercise-session-detail-scroll"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["workout-exercise-note-edit"].exists)
        XCTAssertFalse(app.buttons["workout-reflection-edit"].exists)
        XCTAssertFalse(app.buttons["cardio-atlas-place"].exists)
        capture("T21-Today-timeline-workout-detail")

        goBack()
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        XCTAssertEqual(element("today-timeline-date").label, dateBefore)
        XCTAssertTrue(workout.waitForExistence(timeout: 5))
        XCTAssertTrue(workout.isHittable, "The same row must remain in the viewport after Back")
        XCTAssertLessThan(abs(workout.frame.midY - positionBefore), 30,
                          "Opening a detail must preserve the timeline's scroll position")
        capture("T21-Today-timeline-after-workout-back")
    }

    func testReadOnlyHealthAndHabitDetails() {
        let scroll = openTimeline()
        let healthID = "today-timeline-row-workout-health-D1600000-0000-4000-8000-000000000041"
        XCTAssertTrue(app.revealFullyVisible(healthID, in: scroll))
        element(healthID).auditTap()
        XCTAssertTrue(app.navigationBars["Walking"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["healthkit-workout-edit-title"].exists)
        XCTAssertFalse(app.buttons["watch-reflection-edit"].exists)
        XCTAssertFalse(app.buttons["cardio-atlas-place"].exists)
        capture("W27-Today-timeline-apple-health-detail")
        goBack()
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        XCTAssertTrue(app.revealFullyVisible(Fixture.water, in: scroll))
        element(Fixture.water).auditTap()
        XCTAssertTrue(app.navigationBars["Habit Record"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Daily Total"].exists)
        capture("T23-Today-timeline-habit-detail")
    }

    func testPendingHealthStillShowsLocalPlan() {
        relaunch(healthFlag: "--ui-today-timeline-health-pending")
        let scroll = openTimeline()
        XCTAssertTrue(element("today-timeline-health-loading").waitForExistence(timeout: 10))
        XCTAssertTrue(element(Fixture.pending).waitForExistence(timeout: 5))
        capture("T23-Today-timeline-health-pending")
        XCTAssertTrue(app.revealFullyVisible(Fixture.pending, in: scroll))
        capture("T23-Today-timeline-health-pending-with-plan")
    }

    func testPartialHealthKeepsConfirmedRows() {
        relaunch(healthFlag: "--ui-today-timeline-health-partial")
        let scroll = openTimeline()
        XCTAssertTrue(element("today-timeline-health-partial").waitForExistence(timeout: 10))
        XCTAssertTrue(element(Fixture.pending).waitForExistence(timeout: 5))
        XCTAssertTrue(element(Fixture.water).waitForExistence(timeout: 5))
        capture("T23-Today-timeline-health-partial")
        XCTAssertTrue(app.revealFullyVisible(Fixture.pending, in: scroll))
        capture("T23-Today-timeline-health-partial-with-plan")
    }

    func testUnavailableHealthKeepsLocalRecords() {
        relaunch(healthFlag: "--ui-today-timeline-health-unavailable")
        let scroll = openTimeline()
        XCTAssertTrue(element("today-timeline-health-unavailable").waitForExistence(timeout: 10))
        XCTAssertTrue(element(Fixture.morning).waitForExistence(timeout: 5))
        XCTAssertTrue(element(Fixture.pending).waitForExistence(timeout: 5))
        capture("T23-Today-timeline-health-unavailable")
        XCTAssertTrue(app.revealFullyVisible(Fixture.pending, in: scroll))
        capture("T23-Today-timeline-health-unavailable-with-plan")
    }
}
