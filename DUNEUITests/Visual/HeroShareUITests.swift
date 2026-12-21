@preconcurrency import XCTest

/// Native share entry points and preview, using the app's isolated seeded records.
@MainActor
final class HeroShareUITests: SeededUITestBaseCase {
    override var initialTabSelectionArgument: String? { "today" }

    override var additionalLaunchArguments: [String] {
        ["--ui-today-timeline-fixture", "--ui-today-energy-fixture",
         "--ui-hero-rhythm-fixtures", "-morningBriefingDisabled", "YES",
         "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func capture(_ name: String) {
        if VisualAudit.isEnabled {
            VisualAudit.capture(name)
            return
        }
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "AX-" + name
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        addScreenshotAttachment(named: name)
    }

    private func openPreview(_ metric: String, root: String, direction: ScrollDirection = .up) {
        let entry = app.buttons["hero-share-\(metric)"].firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 15), "\(root) must offer a share action for \(metric)")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(entry.identifier, maxSwipes: 10, direction: direction),
                      "\(metric) share action must be reachable")
        capture("hero-share-\(root)-root")
        entry.auditTap()
        XCTAssertTrue(element("hero-share-preview").waitForExistence(timeout: 10))
        XCTAssertTrue(element("hero-share-image").waitForExistence(timeout: 10))
        for id in ["hero-share-format", "hero-share-date", "hero-share-theme",
                   "hero-share-appearance", "hero-share-send", "hero-share-close"] {
            XCTAssertTrue(element(id).waitForExistence(timeout: 5), "Preview is missing \(id)")
        }
        XCTAssertEqual(app.switches["hero-share-date"].firstMatch.value as? String, "1")
        XCTAssertEqual(app.switches["hero-share-qr"].firstMatch.value as? String, "1")
        capture("hero-share-\(metric)-preview")
    }

    private func closePreview() {
        let close = app.buttons["hero-share-close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        close.auditTap()
        XCTAssertTrue(element("hero-share-preview").waitForNonExistence(timeout: 5))
    }

    private func goBackFromDetail() {
        let railBack = app.buttons["BackButton"].firstMatch
        let navigationBack = app.navigationBars.buttons.firstMatch
        let back = railBack.exists && railBack.isHittable ? railBack : navigationBack
        XCTAssertTrue(back.waitForExistence(timeout: 5) && back.isHittable)
        back.auditTap()
    }

    private func waitForImageValue(_ fragment: String) {
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", fragment),
                                               object: element("hero-share-image"))
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
    }

    private func waitForImageValueToHide(_ fragment: String) {
        let hidden = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value != nil AND NOT (value CONTAINS %@)", fragment),
            object: element("hero-share-image")
        )
        XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 10), .completed)
    }

    private func assertPoster(_ metric: String, root: String, direction: ScrollDirection = .up) {
        openPreview(metric, root: root, direction: direction)
        XCTAssertFalse((element("hero-share-image").value as? String ?? "").isEmpty,
                       "Rendered poster must expose its content summary")
        closePreview()
    }

    private func launchTimelineFixture() {
        var configuration = launchConfiguration
        configuration.shouldSeedMockData = true
        configuration.scenario = .defaultSeeded
        configuration.additionalArguments += ["--ui-today-insight-fixture", "--ui-dashboard-hour", "20", "--ui-dashboard-minute", "37"]
        launchApp(with: configuration)
    }

    private func launchSleepAndBodyFixture() {
        var configuration = launchConfiguration
        configuration.shouldSeedMockData = true
        configuration.scenario = .defaultSeeded
        configuration.additionalArguments.append("--ui-design-map-sleep-prediction")
        configuration.additionalEnvironment["DUNE_UI_SLEEP_PREDICTION_SCORE"] = "78"
        configuration.additionalEnvironment["DUNE_UI_SLEEP_PREDICTION_CONFIDENCE"] = "low"
        configuration.additionalEnvironment["DUNE_UI_BODY_AGE"] = "partial"
        launchApp(with: configuration)
    }

    private func assertTimelineDisclosure(_ id: String, summary: String) {
        launchTimelineFixture()
        navigateToDashboard()
        openPreview("timeline", root: "today-timeline")
        let option = app.switches[id].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5), "Timeline must offer \(id)")
        XCTAssertEqual(option.value as? String, "1", "Available details start enabled")
        waitForImageValue(summary)
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(id, maxSwipes: 6))
        option.auditTap()
        XCTAssertEqual(option.value as? String, "0")
        waitForImageValueToHide(summary)
        capture("hero-share-timeline-\(id)-off")
        closePreview()
    }

    func testTimelineActivityNamesDisclosure() {
        assertTimelineDisclosure("hero-share-names", summary: "Show activity names")
    }

    func testTimelineSourcesDisclosure() {
        assertTimelineDisclosure("hero-share-sources", summary: "Show sources")
    }

    func testEnergyQRCodeDisclosure() {
        navigateToDashboard()
        openPreview("energy", root: "today-energy")
        let qr = app.switches["hero-share-qr"].firstMatch
        XCTAssertTrue(qr.waitForExistence(timeout: 5))
        XCTAssertEqual(qr.value as? String, "1")
        waitForImageValue("Show app QR code")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("hero-share-qr", maxSwipes: 6))
        qr.auditTap()
        XCTAssertEqual(qr.value as? String, "0")
        waitForImageValueToHide("Show app QR code")
        capture("hero-share-energy-qr-off")
        closePreview()
    }

    func testEnergyDateDisclosure() {
        navigateToDashboard()
        openPreview("energy", root: "today-energy")
        let date = app.switches["hero-share-date"].firstMatch
        XCTAssertTrue(date.waitForExistence(timeout: 5))
        XCTAssertEqual(date.value as? String, "1")
        let dated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value MATCHES %@", ".*20[0-9]{2}.*"),
                                               object: element("hero-share-image"))
        XCTAssertEqual(XCTWaiter.wait(for: [dated], timeout: 10), .completed)
        capture("hero-share-energy-date-on")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("hero-share-date", maxSwipes: 6))
        date.auditTap()
        XCTAssertEqual(date.value as? String, "0")
        closePreview()
    }

    func testTodayConditionPoster() { navigateToDashboard(); assertPoster("condition", root: "today-condition") }
    func testActivityReadinessPoster() { navigateToActivity(); assertPoster("readiness", root: "activity") }
    func testWellnessPoster() { navigateToWellness(); assertPoster("wellness", root: "wellness") }
    func testLifeHabitsPoster() { navigateToLife(); assertPoster("habits", root: "life") }
    func testTodayInsightPoster() {
        launchTimelineFixture()
        navigateToDashboard()
        openPreview("insight", root: "today-insight")
        waitForImageValue("8,426")
        for (id, marker) in [("hero-share-names", "Show activity names"),
                             ("hero-share-times", "Show event times"),
                             ("hero-share-sources", "Show sources")] {
            let option = app.switches[id].firstMatch
            XCTAssertTrue(option.waitForExistence(timeout: 5), id)
            XCTAssertEqual(option.value as? String, "1")
            waitForImageValue(marker)
        }
        capture("hero-share-insight-details-on")
        closePreview()
    }
    func testTodayRecoveryPoster() { launchTimelineFixture(); navigateToDashboard(); assertPoster("recovery", root: "today-recovery") }
    func testTonightSleepPoster() { launchSleepAndBodyFixture(); navigateToWellness(); assertPoster("tonightSleep", root: "wellness-tonight-sleep") }
    func testBodyAgePoster() { launchSleepAndBodyFixture(); navigateToWellness(); assertPoster("bodyAge", root: "wellness-body-age") }

    func testTodayEnergyAndConditionSharePreviews() {
        navigateToDashboard()
        openPreview("energy", root: "today-energy")
        let story = app.buttons["Story 9:16"].firstMatch
        XCTAssertTrue(story.waitForExistence(timeout: 5))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("hero-share-format", maxSwipes: 6))
        story.auditTap()
        waitForImageValue("Story 9:16")
        let feed = app.buttons["Feed 4:5"].firstMatch
        XCTAssertTrue(feed.waitForExistence(timeout: 5))
        feed.auditTap()
        waitForImageValue("Feed 4:5")
        story.auditTap()
        waitForImageValue("Story 9:16")

        let dark = app.buttons["Dark appearance"].firstMatch
        XCTAssertTrue(dark.waitForExistence(timeout: 5))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("hero-share-appearance", maxSwipes: 6))
        dark.auditTap()
        waitForImageValue("Dark appearance")

        let theme = element("hero-share-theme")
        XCTAssertTrue(theme.waitForExistence(timeout: 5))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("hero-share-theme", maxSwipes: 6))
        theme.auditTap()
        let ocean = app.buttons["Ocean Cool"].firstMatch
        XCTAssertTrue(ocean.waitForExistence(timeout: 5))
        ocean.auditTap()
        waitForImageValue("Ocean Cool")
        capture("hero-share-energy-story-ocean-dark")
        closePreview()
    }

    func testTodayInsightTimelineAndRecoverySharePreviews() {
        launchTimelineFixture()
        navigateToDashboard()
        openPreview("timeline", root: "today-timeline")
        let times = app.switches["hero-share-times"].firstMatch
        XCTAssertTrue(times.waitForExistence(timeout: 5), "Timed fixture must offer explicit time consent")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("hero-share-times", maxSwipes: 6))
        let defaultValue = times.value as? String
        XCTAssertEqual(defaultValue, "1", "Event times start enabled")
        waitForImageValue("Show event times")
        capture("hero-share-timeline-times-on")
        times.auditTap()
        XCTAssertEqual(times.value as? String, "0")
        waitForImageValueToHide("Show event times")
        capture("hero-share-timeline-times-off")
        closePreview()
    }

    func testTodayTimelineDetailRemainsIndependent() {
        launchTimelineFixture()
        navigateToDashboard()
        let detail = app.buttons["today-timeline-open"].firstMatch
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("today-timeline-open", maxSwipes: 8))
        detail.auditTap()
        XCTAssertTrue(element("today-timeline-scroll").waitForExistence(timeout: 8),
                      "The detail link must remain independent from sharing")
        goBackFromDetail()
    }

    func testWorkoutLoadSharePreviewAndIndependentDetail() {
        var configuration = launchConfiguration
        configuration.additionalArguments += ["--uitest-daily-workout-load", "ready"]
        launchApp(with: configuration)

        navigateToActivity()
        openPreview("workoutLoad", root: "activity-workout-load")
        let posterSummary = element("hero-share-image").value as? String ?? ""
        XCTAssertTrue(posterSummary.contains("Load points"))
        XCTAssertTrue(posterSummary.contains("Suggested range 40.6–42.8"), posterSummary)
        closePreview()
        let detail = app.buttons["activity-workout-load-card"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("activity-workout-load-card", in: app.scrollViews[AXID.activityRootScroll].firstMatch))
        detail.auditTap()
        XCTAssertTrue(element("activity-workout-load-detail-scroll").waitForExistence(timeout: 8))
    }

    func testTonightSleepAndBodyAgeSharePreviews() {
        launchSleepAndBodyFixture()

        navigateToWellness()
        let sleepDetail = app.buttons["wellness-sleep-prediction-detail-link"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("wellness-sleep-prediction-detail-link", in: app.scrollViews.firstMatch))
        sleepDetail.auditTap()
        XCTAssertTrue(element("wellness-sleep-prediction-detail-screen").waitForExistence(timeout: 8))
        goBackFromDetail()

        let bodyDetail = app.buttons["wellness-record-coverage-link"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("wellness-record-coverage-link", in: app.scrollViews.firstMatch))
        bodyDetail.auditTap()
        XCTAssertTrue(element("wellness-record-coverage-scroll").waitForExistence(timeout: 8))
    }

    func testPersonalRecordImageSharePreview() {
        var configuration = launchConfiguration
        configuration.scenario = .activityExerciseSeeded
        launchApp(with: configuration)

        navigateToActivity()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("activity-section-pr", maxSwipes: 12))
        app.buttons["activity-section-pr"].firstMatch.auditTap()
        XCTAssertTrue(element("activity-personal-records-detail-screen").waitForExistence(timeout: 10))
        let pr = app.buttons["activity-personal-records-share-button"].firstMatch
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("activity-personal-records-share-button", maxSwipes: 12))
        capture("share-personal-record-root")
        pr.auditTap()
        XCTAssertTrue(element("share-image-sheet").waitForExistence(timeout: 10))
        XCTAssertTrue(element("share-image-preview").waitForExistence(timeout: 10))
        XCTAssertEqual(app.switches["share-image-date"].firstMatch.value as? String, "1")
        XCTAssertEqual(app.switches["share-image-qr"].firstMatch.value as? String, "1")
        capture("share-personal-record-preview")
        closeSpecializedPreview()

    }

    func testWorkoutImageSharePreview() {
        var configuration = launchConfiguration
        configuration.scenario = .activityExerciseSeeded
        launchApp(with: configuration)
        navigateToActivity()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.activityRecentSeeAll, maxSwipes: 16))
        app.buttons[AXID.activityRecentSeeAll].firstMatch.auditTap()
        XCTAssertTrue(element(AXID.exerciseViewScreen).waitForExistence(timeout: 10))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("exercise-row-barbell-bench-press", maxSwipes: 10))
        element("exercise-row-barbell-bench-press").auditTap()
        let detail = app.scrollViews["exercise-session-detail-scroll"].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 10))
        let historyLink = app.buttons[AXID.exerciseSessionViewHistory].firstMatch
        for _ in 0..<12 where !historyLink.isHittable { detail.swipeUp(velocity: .slow) }
        XCTAssertTrue(historyLink.isHittable)
        historyLink.auditTap()
        let history = app.scrollViews[AXID.exerciseHistoryScreen].firstMatch
        XCTAssertTrue(history.waitForExistence(timeout: 10))
        let workoutShare = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "exercise-history-share-")
        ).firstMatch
        for _ in 0..<12 where !workoutShare.isHittable { history.swipeUp(velocity: .slow) }
        XCTAssertTrue(workoutShare.isHittable)
        capture("share-workout-history-root")
        workoutShare.auditTap()
        XCTAssertTrue(element("share-image-sheet").waitForExistence(timeout: 10))
        XCTAssertTrue(element("share-image-preview").waitForExistence(timeout: 10))
        XCTAssertEqual(app.switches["share-image-date"].firstMatch.value as? String, "1")
        XCTAssertEqual(app.switches["share-image-qr"].firstMatch.value as? String, "1")
        capture("share-workout-history-preview")
        closeSpecializedPreview()
    }

    private func closeSpecializedPreview() {
        let close = app.buttons["share-image-close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5) && close.isHittable)
        close.auditTap()
        XCTAssertTrue(element("share-image-sheet").waitForNonExistence(timeout: 5))
    }

    func testCardioAtlasSharePreview() {
        var configuration = launchConfiguration
        configuration.scenario = .activityExerciseSeeded
        configuration.additionalArguments.append("--ui-cardio-atlas-fixture")
        launchApp(with: configuration)

        navigateToActivity()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.activityRecentSeeAll, maxSwipes: 16))
        app.buttons[AXID.activityRecentSeeAll].firstMatch.auditTap()
        XCTAssertTrue(element(AXID.exerciseViewScreen).waitForExistence(timeout: 10))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("exercise-row-running", maxSwipes: 10))
        element("exercise-row-running").auditTap()
        XCTAssertTrue(element("exercise-session-detail-scroll").waitForExistence(timeout: 10))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("cardio-atlas-share", maxSwipes: 12))
        capture("share-cardio-atlas-root")
        app.buttons["cardio-atlas-share"].firstMatch.auditTap()
        XCTAssertTrue(element("cardio-atlas-share-screen").waitForExistence(timeout: 10))
        XCTAssertTrue(element("cardio-atlas-share-preview").waitForExistence(timeout: 10))
        XCTAssertTrue(element("cardio-atlas-share-action").waitForExistence(timeout: 15))
        capture("share-cardio-atlas-preview")
        let qr = app.switches["cardio-atlas-share-qr"].firstMatch
        XCTAssertTrue(qr.waitForExistence(timeout: 5))
        XCTAssertEqual(qr.value as? String, "1")
        XCTAssertEqual(app.switches["cardio-atlas-share-date"].firstMatch.value as? String, "1")
        XCTAssertEqual(app.switches["cardio-atlas-share-location"].firstMatch.value as? String, "1")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("cardio-atlas-share-qr", maxSwipes: 6))
        qr.auditTap()
        XCTAssertEqual(qr.value as? String, "0")
        XCTAssertTrue(element("cardio-atlas-share-preview").waitForExistence(timeout: 15))
        capture("share-cardio-atlas-qr-off")
    }

    func testPastEnergySharesSelectedDate() throws {
        navigateToDashboard()
        let today = Date()
        let calendar = Calendar.current
        let yesterday = try XCTUnwrap(calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: today)))
        let picker = app.buttons["dashboard-date-picker"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        picker.auditTap()
        if !calendar.isDate(yesterday, equalTo: today, toGranularity: .month) {
            app.buttons["today-date-previous-month"].firstMatch.auditTap()
        }
        var keyFormat = Date.ISO8601FormatStyle().year().month().day()
        keyFormat.timeZone = calendar.timeZone
        let day = app.buttons["today-date-day-" + yesterday.formatted(keyFormat)].firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 5))
        day.auditTap()
        app.buttons["today-date-apply"].firstMatch.auditTap()
        XCTAssertTrue(element("today-date-history").waitForExistence(timeout: 10))

        openPreview("energy", root: "today-history")
        let date = app.switches["hero-share-date"].firstMatch
        XCTAssertEqual(date.value as? String, "1")
        let label = yesterday.formatted(.dateTime.year().month(.abbreviated).day().locale(Locale(identifier: "en_US")))
        waitForImageValue(label)
        capture("hero-share-energy-past-date")
        closePreview()
        XCTAssertTrue(element("today-date-history").exists)
    }

    func testCalculatedEnergyPosterMatchesToday() {
        var configuration = launchConfiguration
        configuration.additionalArguments.removeAll { $0 == "--ui-today-energy-fixture" }
        configuration.additionalArguments.append("--ui-today-energy-calculated")
        configuration.shouldSeedMockData = false
        configuration.scenario = .empty
        launchApp(with: configuration)

        navigateToDashboard()
        let estimate = element("today-energy-estimate")
        XCTAssertTrue(estimate.waitForExistence(timeout: 12))
        XCTAssertTrue(estimate.label.contains("63%"))
        openPreview("energy", root: "today-calculated")
        waitForImageValue("63%")
        XCTAssertFalse((element("hero-share-image").value as? String ?? "").contains("Example Estimate"))
        capture("hero-share-energy-calculated-preview")
        closePreview()
    }

    func testEnergyShareOpensSystemSheetAndCancels() {
        navigateToDashboard()
        openPreview("energy", root: "today-energy")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("hero-share-send", maxSwipes: 6))
        app.buttons["hero-share-send"].firstMatch.auditTap()

        let shareSheet = element("ActivityListView")
        XCTAssertTrue(shareSheet.waitForExistence(timeout: 20), "Rendered image should open the system share sheet")
        capture("hero-share-system-sheet")

        let dismiss = app.buttons["header.closeButton"].firstMatch
        if dismiss.exists && dismiss.isHittable {
            dismiss.auditTap()
        } else {
            let window = app.windows.firstMatch.frame
            let popover = shareSheet.frame
            let candidates = [
                CGPoint(x: window.midX, y: popover.minY - 24),
                CGPoint(x: popover.minX - 24, y: popover.midY),
                CGPoint(x: popover.maxX + 24, y: popover.midY)
            ]
            let safePoint = candidates.first {
                window.insetBy(dx: 12, dy: 12).contains($0) && !popover.contains($0)
            }
            XCTAssertNotNil(safePoint, "Share popover should leave a safe cancellation point")
            if let safePoint {
                app.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: safePoint.x - window.minX, dy: safePoint.y - window.minY))
                    .tap()
            }
        }
        XCTAssertTrue(shareSheet.waitForNonExistence(timeout: 5))
        XCTAssertTrue(element("hero-share-preview").waitForExistence(timeout: 5))
        closePreview()
    }

    func testMissingEnergyHasNoShareEntry() {
        var configuration = launchConfiguration
        configuration.shouldSeedMockData = false
        configuration.scenario = .empty
        configuration.additionalArguments.removeAll { $0 == "--ui-today-energy-fixture" }
        configuration.additionalArguments.append("--ui-today-energy-missing-sleep")
        launchApp(with: configuration)

        navigateToDashboard()
        XCTAssertTrue(element("today-energy-unavailable").waitForExistence(timeout: 12))
        XCTAssertFalse(element("hero-share-energy").exists,
                       "Missing estimate must not produce a shareable energy image")
        capture("hero-share-today-energy-unavailable")
    }
}
