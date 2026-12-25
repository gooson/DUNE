@preconcurrency import XCTest

/// Period sharing uses the same metric-detail destination and seeded history as T06.
@MainActor
final class PeriodHistoryShareUITests: SeededUITestBaseCase {
    override var additionalLaunchArguments: [String] { fixtureArguments(metric: "steps") }

    override func waitForInitialScreenReady() throws {
        guard element("metric-detail-screen-steps").waitForExistence(timeout: 15) else {
            throw VisualAudit.unavailable("Steps metric detail fixture did not open")
        }
    }

    private func fixtureArguments(metric: String) -> [String] {
        ["--ui-t06-metric", metric, "--ui-disable-animations",
         "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-morningBriefingDisabled", "YES"]
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func capture(_ name: String) {
        if VisualAudit.isEnabled {
            VisualAudit.capture(name)
        } else {
            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "AX-" + name
            hierarchy.lifetime = .keepAlways
            add(hierarchy)
            addScreenshotAttachment(named: name)
        }
    }

    private func waitForValue(_ id: String, containing text: String) {
        let target = element(id)
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value CONTAINS %@", text), object: target
        )
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 15), .completed,
                       "\(id) must expose the rendered \(text)")
    }

    private func selectPeriod(_ title: String, basis: String) {
        let picker = app.segmentedControls.firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        let option = picker.buttons[title]
        XCTAssertTrue(option.exists && option.isHittable)
        option.auditTap()
        XCTAssertTrue(option.isSelected)
        let basisLabel = app.staticTexts["detail-chart-summary-basis"].firstMatch
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", basis), object: basisLabel)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 15), .completed)
    }

    private func pageBackAndOpenShare(metric: String) -> String {
        let range = app.staticTexts["detail-chart-visible-range"].firstMatch
        XCTAssertTrue(range.waitForExistence(timeout: 10))
        let current = range.label
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("detail-chart-previous-period", maxSwipes: 6))
        app.buttons["detail-chart-previous-period"].firstMatch.auditTap()
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", current), object: range)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 10), .completed)
        let historical = range.label
        XCTAssertTrue(app.buttons["detail-chart-next-period"].firstMatch.isEnabled)
        capture("period-share-\(metric)-history")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("period-share-button", maxSwipes: 8))
        let share = app.buttons["period-share-button"].firstMatch
        XCTAssertTrue(share.isEnabled)
        share.auditTap()
        XCTAssertTrue(element("hero-share-preview").waitForExistence(timeout: 10))
        XCTAssertTrue(element("hero-share-image").waitForExistence(timeout: 15))
        waitForValue("hero-share-image", containing: historical)
        return historical
    }

    private func assertLayouts(metric: String) {
        let layout = element("period-share-layout")
        XCTAssertTrue(layout.waitForExistence(timeout: 10))
        let complete = layout.buttons["Complete history"].firstMatch
        let chart = layout.buttons["Chart focus"].firstMatch
        XCTAssertTrue(complete.exists && chart.exists)
        XCTAssertTrue(complete.isSelected, "Complete history is the default")
        waitForValue("hero-share-image", containing: "Complete history")
        capture("period-share-\(metric)-complete")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("period-share-layout", maxSwipes: 6))
        chart.auditTap()
        XCTAssertTrue(chart.isSelected)
        waitForValue("hero-share-image", containing: "Chart focus")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("hero-share-image", maxSwipes: 6, direction: .down))
        capture("period-share-\(metric)-chart")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("period-share-layout", maxSwipes: 6))
        complete.auditTap()
        XCTAssertTrue(complete.isSelected)
        waitForValue("hero-share-image", containing: "Complete history")
    }

    private func closePreview() {
        let close = app.buttons["hero-share-close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        close.auditTap()
        XCTAssertTrue(element("hero-share-preview").waitForNonExistence(timeout: 5))
    }

    private func launchSurface(tab: String, arguments: [String] = [],
                               scenario: LaunchScenario = .defaultSeeded) {
        var configuration = launchConfiguration
        configuration.initialTabSelectionArgument = tab
        configuration.scenario = scenario
        configuration.additionalArguments = [
            "--ui-disable-animations", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-morningBriefingDisabled", "YES"
        ] + arguments
        launchApp(with: configuration)
    }

    private func checkSurfaceShare(title: String, range: String? = nil, summary: String,
                                   shareButton: XCUIElement? = nil, expectedDetails: [String] = []) {
        let button = shareButton ?? app.buttons["period-share-button"].firstMatch
        if shareButton == nil {
            XCTAssertTrue(app.scrollToHittableElementIfNeeded("period-share-button", maxSwipes: 12))
        } else {
            for _ in 0..<12 where !button.isHittable { app.swipeUp() }
        }
        XCTAssertTrue(button.exists && button.isHittable && button.isEnabled)
        button.auditTap()
        XCTAssertTrue(element("hero-share-preview").waitForExistence(timeout: 10))
        XCTAssertTrue(element("hero-share-image").waitForExistence(timeout: 15))
        waitForValue("hero-share-image", containing: title)
        waitForValue("hero-share-image", containing: summary)
        for detail in expectedDetails { waitForValue("hero-share-image", containing: detail) }
        if let range { waitForValue("hero-share-image", containing: range) }
        else { waitForValue("hero-share-image", containing: " – ") }
        assertLayouts(metric: title.lowercased().replacingOccurrences(of: " ", with: "-"))
        closePreview()
    }

    private func checkWorkoutPeriodHistory(
        detailID: String, captureName: String, initialMetric: String, unit: String
    ) {
        let detail = app.scrollViews[detailID].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 15))
        let card = element("workout-period-history")
        let picker = card.segmentedControls["workout-period-picker"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 15))
        for _ in 0..<8 where !picker.isHittable { detail.swipeUp() }
        XCTAssertTrue(picker.isHittable)
        let range = card.staticTexts["workout-period-range"].firstMatch
        let weekRange = range.label
        let metric = card.buttons["workout-period-metric"].firstMatch
        let total = card.staticTexts["workout-period-total"].firstMatch
        XCTAssertTrue(metric.waitForExistence(timeout: 10))
        XCTAssertTrue(metric.label.contains(initialMetric))
        XCTAssertTrue(total.waitForExistence(timeout: 15))
        XCTAssertTrue(total.label.hasSuffix(" " + unit))
        capture("workout-period-\(captureName)-initial")
        let periods = captureName == "all-workouts" ? ["D", "W", "6M", "Y", "M"] : ["D", "W", "M"]
        for period in periods {
            let option = picker.buttons[period].firstMatch
            XCTAssertTrue(option.exists && option.isHittable)
            option.auditTap()
            XCTAssertTrue(option.isSelected)
            XCTAssertTrue(card.staticTexts["workout-period-total"].firstMatch.waitForExistence(timeout: 15))
            if period == "D" || period == "W" {
                capture("workout-period-\(captureName)-history-\(period.lowercased())")
            }
        }
        XCTAssertNotEqual(range.label, weekRange)
        if captureName == "all-workouts" {
            let selected = range.label
            card.buttons["workout-period-previous"].firstMatch.auditTap()
            XCTAssertNotEqual(range.label, selected)
            card.buttons["workout-period-next"].firstMatch.auditTap()
            XCTAssertEqual(range.label, selected)
            XCTAssertTrue(card.staticTexts["workout-period-total"].firstMatch.waitForExistence(timeout: 15))
            metric.auditTap()
            app.buttons["Sessions"].firstMatch.auditTap()
            XCTAssertTrue(card.staticTexts["workout-period-total"].firstMatch.waitForExistence(timeout: 5))
            XCTAssertTrue(metric.label.contains("Sessions"))
            XCTAssertEqual(total.label, "1")
            metric.auditTap()
            app.buttons["Duration"].firstMatch.auditTap()
            XCTAssertTrue(total.label.hasSuffix(" min"))
            metric.auditTap()
            app.buttons[initialMetric].firstMatch.auditTap()
            XCTAssertTrue(metric.label.contains(initialMetric))
            XCTAssertTrue(total.label.hasSuffix(" " + unit))
        }
        capture("workout-period-\(captureName)-history")
        let share = card.buttons["period-share-button"].firstMatch
        for _ in 0..<6 where !share.isHittable { detail.swipeUp() }
        XCTAssertTrue(share.exists && share.isHittable)
        let selectedRange = range.label
        share.auditTap()
        XCTAssertTrue(element("hero-share-image").waitForExistence(timeout: 15))
        waitForValue("hero-share-image", containing: selectedRange)
        waitForValue("hero-share-image", containing: initialMetric)
        assertLayouts(metric: captureName)
        closePreview()
        XCTAssertTrue(card.segmentedControls["workout-period-picker"].firstMatch.buttons["M"].isSelected)
    }

    func testActivityManualWorkoutShowsPeriodHistory() {
        launchSurface(tab: "train", arguments: ["-com.raftel.dailve.weightUnit", "kg"], scenario: .activityExerciseSeeded)
        navigateToActivity()
        let row = app.buttons.matching(NSPredicate(format: "identifier MATCHES %@",
            "activity-recent-workout-[0-9A-Fa-f-]{36}")).firstMatch
        let root = app.scrollViews[AXID.activityRootScroll].firstMatch
        for _ in 0..<24 where !row.isHittable { root.swipeUp(velocity: .slow) }
        XCTAssertTrue(row.exists && row.isHittable)
        row.auditTap()
        checkWorkoutPeriodHistory(
            detailID: "exercise-session-detail-scroll", captureName: "manual-workout", initialMetric: "Volume", unit: "kg"
        )
    }

    func testActivityAllWorkoutsShowsPeriodHistory() {
        launchSurface(tab: "train", arguments: ["-com.raftel.dailve.weightUnit", "kg"], scenario: .activityExerciseSeeded)
        navigateToActivity()
        let seeAll = app.buttons[AXID.activityRecentSeeAll].firstMatch
        let root = app.scrollViews[AXID.activityRootScroll].firstMatch
        for _ in 0..<24 where !seeAll.isHittable { root.swipeUp(velocity: .slow) }
        XCTAssertTrue(seeAll.isHittable)
        seeAll.auditTap()
        XCTAssertTrue(element(AXID.exerciseViewScreen).waitForExistence(timeout: 10))
        let row = AXID.exerciseRow("barbell-bench-press")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(row, maxSwipes: 12))
        element(row).auditTap()
        checkWorkoutPeriodHistory(
            detailID: "exercise-session-detail-scroll", captureName: "all-workouts", initialMetric: "Volume", unit: "kg"
        )
    }

    func testWorkoutStatistics() {
        launchSurface(tab: "train", arguments: ["--ui-workout-name-audit", "--ui-test-theme", "redBreath",
                                                "--ui-test-style", "dark"], scenario: .activityExerciseSeeded)
        navigateToActivity()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.activityRecentSeeAll, maxSwipes: 20))
        app.buttons[AXID.activityRecentSeeAll].firstMatch.auditTap()
        XCTAssertTrue(element(AXID.exerciseViewScreen).waitForExistence(timeout: 10))
        let row = "exercise-row-ui-name-audit-custom"
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(row, maxSwipes: 12))
        element(row).auditTap()

        let scroll = app.scrollViews[AXID.healthkitWorkoutDetailScreen].firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 10))
        let statistics = element("workout-statistics")
        XCTAssertTrue(statistics.waitForExistence(timeout: 10))
        XCTAssertTrue(app.revealFullyVisible("workout-statistics", in: scroll))
        let average = statistics.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@ AND label CONTAINS %@ AND label CONTAINS %@",
            "Avg Heart Rate", "130", "bpm"
        )).firstMatch
        XCTAssertTrue(average.waitForExistence(timeout: 5))
        XCTAssertTrue(scroll.frame.contains(average.frame))
        capture("W28-workout-statistics")
    }

    func testExercisePeriodTotals() {
        launchSurface(tab: "today", arguments: ["--ui-workout-name-audit", "--ui-today-workout-row-fixture",
                                                "--ui-test-theme", "redBreath", "--ui-test-style", "dark"])
        navigateToDashboard()
        let row = "dashboard-workout-exercise-compact-run"
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(row, maxSwipes: 20))
        let dashboard = app.scrollViews["dashboard-root-scroll"].firstMatch
        XCTAssertTrue(app.revealFullyVisible(row, in: dashboard))
        let running = app.buttons[row].firstMatch
        XCTAssertTrue(running.label.contains("Running"))
        XCTAssertTrue(running.label.contains("5.0") && running.label.contains("km"), running.label)
        capture("T03-running-row")
        // The center of a compact workout row falls between its title and value.
        running.auditTap()

        let scroll = element("metric-detail-screen-exercise")
        XCTAssertTrue(scroll.waitForExistence(timeout: 10))
        XCTAssertTrue(app.navigationBars["Running"].waitForExistence(timeout: 5))
        let totals = element("exercise-period-totals")
        XCTAssertTrue(totals.waitForExistence(timeout: 15))
        XCTAssertTrue(app.revealFullyVisible("exercise-period-totals", in: scroll))
        for (title, value) in [("Duration", "30 min"), ("Workouts", "1"), ("Calories", "200 kcal"), ("Distance", "5.0 km")] {
            let item = totals.descendants(matching: .any).matching(NSPredicate(
                format: "label CONTAINS %@ AND label CONTAINS %@", title, value
            )).firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5), "\(title) \(value)")
            XCTAssertTrue(scroll.frame.contains(item.frame))
        }
        capture("T06-exercise-period-totals")
    }

    func testBodyHistoryMetricRows() {
        launchSurface(tab: "wellness", arguments: ["--uitest-inbody-history-fixture",
                                                   "--ui-test-theme", "redBreath", "--ui-test-style", "dark"])
        navigateToWellness()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("wellness-link-bodyhistory", maxSwipes: 12))
        element("wellness-link-bodyhistory").auditTap()
        XCTAssertTrue(element("body-history-detail-screen").waitForExistence(timeout: 15))
        element("body-history-mode-metrics").auditTap()
        let weight = element("body-history-metric-weight")
        let bmi = element("body-history-metric-bodyMassIndex")
        XCTAssertTrue(weight.waitForExistence(timeout: 10))
        XCTAssertTrue(bmi.waitForExistence(timeout: 10))
        XCTAssertTrue(weight.label.contains("kg"), weight.label)
        XCTAssertTrue(bmi.label.contains("BMI"), bmi.label)
        XCTAssertLessThanOrEqual(weight.frame.maxY, bmi.frame.minY)
        capture("H06-body-history-metric-rows")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("body-history-metric-bodyMassIndex", maxSwipes: 8))
        bmi.auditTap()
        XCTAssertTrue(element("body-history-metric-detail").waitForExistence(timeout: 10))
        element("body-history-metric-period-all").auditTap()
        XCTAssertTrue(element("body-history-metric-count").waitForExistence(timeout: 10))
    }

    func testPersonalRecordRows() {
        launchSurface(tab: "train", arguments: ["--ui-test-theme", "redBreath", "--ui-test-style", "dark"],
                      scenario: .activityExerciseSeeded)
        navigateToActivity()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("activity-section-pr-content", maxSwipes: 16))
        let records = app.buttons["activity-section-pr-content"].firstMatch
        XCTAssertTrue(records.waitForExistence(timeout: 10))
        let numeric = NSPredicate(format: "label MATCHES %@", "^[0-9][0-9.,:'\"msh]*$")
        let value = records.staticTexts.matching(numeric).firstMatch
        XCTAssertTrue(value.waitForExistence(timeout: 10))
        let scroll = app.scrollViews[AXID.activityRootScroll].firstMatch
        for _ in 0..<8 where !value.isHittable { scroll.swipeUp(velocity: .slow) }
        XCTAssertTrue(value.isHittable)
        capture("A01-personal-record-rows")
        value.auditTap()
        XCTAssertTrue(element("activity-personal-records-detail-screen").waitForExistence(timeout: 15))
    }

    func testActivityHealthKitWorkoutShowsPeriodHistory() {
        // This fixture is used by both the Activity list and WorkoutQueryService.
        launchSurface(tab: "train", arguments: ["--ui-workout-name-audit"], scenario: .activityExerciseSeeded)
        navigateToActivity()
        let row = "activity-recent-workout-ui-name-audit-running"
        let target = element(row)
        let root = app.scrollViews[AXID.activityRootScroll].firstMatch
        if !target.exists {
            XCTAssertTrue(app.scrollToHittableElementIfNeeded("activity-recent-earlier", maxSwipes: 24))
            element("activity-recent-earlier").auditTap()
        }
        for _ in 0..<10 where !target.isHittable {
            if target.exists && target.frame.midY < root.frame.midY { root.swipeDown(velocity: .slow) }
            else { root.swipeUp(velocity: .slow) }
        }
        XCTAssertTrue(target.exists && target.isHittable)
        target.auditTap()
        checkWorkoutPeriodHistory(
            detailID: "healthkit-workout-detail-screen", captureName: "healthkit-workout", initialMetric: "Distance", unit: "km"
        )
    }

    func testTodayStepsCardSharesSelectedWeek() {
        launchSurface(tab: "today")
        navigateToDashboard()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("dashboard-pinned-edit", maxSwipes: 20))
        app.buttons["dashboard-pinned-edit"].firstMatch.auditTap()
        let steps = app.buttons["pinned-metrics-editor-row-steps"].firstMatch
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("pinned-metrics-editor-row-steps", maxSwipes: 12))
        if !steps.isSelected {
            if !steps.isEnabled {
                let selected = app.buttons.matching(NSPredicate(
                    format: "identifier BEGINSWITH %@ AND selected == YES", "pinned-metrics-editor-row-"
                )).firstMatch
                XCTAssertTrue(selected.exists)
                selected.auditTap()
            }
            steps.auditTap()
        }
        XCTAssertTrue(steps.isSelected)
        app.buttons["pinned-metrics-editor-done"].firstMatch.auditTap()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("dashboard-metric-steps", maxSwipes: 20))
        app.buttons["dashboard-metric-steps"].firstMatch.auditTap()
        XCTAssertTrue(element("metric-detail-screen-steps").waitForExistence(timeout: 15))
        selectPeriod("W", basis: "Daily totals")
        let range = app.staticTexts["detail-chart-visible-range"].firstMatch
        XCTAssertTrue(range.waitForExistence(timeout: 10))
        checkSurfaceShare(title: "Steps", range: range.label, summary: "Total")
    }

    func testConditionDetailSharesVisiblePeriod() {
        launchSurface(tab: "today", arguments: ["--ui-visual-condition-components-fixture",
                                                "--ui-test-condition-hourly-history"])
        navigateToDashboard()
        let hero = app.buttons["dashboard-hero-condition"].firstMatch
        XCTAssertTrue(hero.waitForExistence(timeout: 15))
        hero.auditTap()
        XCTAssertTrue(element("condition-score-detail-screen").waitForExistence(timeout: 10))
        let range = app.staticTexts["score-detail-chart-visible-range"].firstMatch
        XCTAssertTrue(range.waitForExistence(timeout: 15))
        checkSurfaceShare(title: "Condition", range: range.label, summary: "Avg")
    }

    func testWeeklyStatsSharesSelectedMetric() {
        launchSurface(tab: "train")
        navigateToActivity()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.activitySectionWeeklyStats, maxSwipes: 12))
        element(AXID.activitySectionWeeklyStats).auditTap()
        XCTAssertTrue(element(AXID.activityWeeklyStatsDetailScreen).waitForExistence(timeout: 15))
        let range = element(AXID.weeklyStatsChartVisibleRange)
        XCTAssertTrue(range.waitForExistence(timeout: 15))
        let endpoints = range.label.components(separatedBy: " – ")
        XCTAssertEqual(endpoints.count, 2, "Chart exposes both selected range endpoints")
        // Export includes the year for each endpoint. Verify both dates against the live card.
        checkSurfaceShare(title: "Daily Breakdown", summary: "Total", expectedDetails: endpoints)
    }

    private func openTrainingVolume(usesRPEFixture: Bool = false) {
        launchSurface(tab: "train", arguments: usesRPEFixture ? ["--ui-period-share-rpe-fixture"] : [],
                      scenario: .activityExerciseSeeded)
        navigateToActivity()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.activitySectionVolume, maxSwipes: 12))
        element(AXID.activitySectionVolume).auditTap()
        XCTAssertTrue(element(AXID.activityTrainingVolumeDetailScreen).waitForExistence(timeout: 15))
    }

    func testTrainingVolumeSharesStackedDuration() {
        openTrainingVolume()
        checkSurfaceShare(title: "Training Volume", summary: "Daily Duration",
                          expectedDetails: ["Average", "Min", "Max", "Manual entry"])
    }

    func testTrainingLoadSharesSelectedPeriod() {
        openTrainingVolume()
        let buttons = app.buttons.matching(identifier: "period-share-button")
        XCTAssertTrue(buttons.element(boundBy: 1).waitForExistence(timeout: 15))
        checkSurfaceShare(title: "Training Load", summary: "Daily totals", shareButton: buttons.element(boundBy: 1))
    }

    func testRPETrendSharesRecordedValues() {
        openTrainingVolume(usesRPEFixture: true)
        let buttons = app.buttons.matching(identifier: "period-share-button")
        XCTAssertTrue(buttons.element(boundBy: 2).waitForExistence(timeout: 15))
        checkSurfaceShare(title: "RPE Trend", summary: "Average on recorded days", shareButton: buttons.element(boundBy: 2))
    }

    func testExerciseTypeSharesSelectedDuration() {
        openTrainingVolume()
        let row = AXID.activityTrainingVolumeRow("manual-strength")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(row, maxSwipes: 12))
        element(row).auditTap()
        XCTAssertTrue(element(AXID.activityExerciseTypeDetailScreen).waitForExistence(timeout: 15))
        XCTAssertTrue(element(AXID.activityExerciseTypeTrendChart).waitForExistence(timeout: 15))
        XCTAssertTrue(element("activity-exercise-type-primary-value").waitForExistence(timeout: 15))
        let detailScroll = app.scrollViews[AXID.activityExerciseTypeDetailScreen].firstMatch
        let button = detailScroll.buttons["period-share-button"].firstMatch
        for _ in 0..<12 where !button.isHittable {
            if button.exists && button.frame.midY < detailScroll.frame.midY { detailScroll.swipeDown() }
            else { detailScroll.swipeUp() }
        }
        checkSurfaceShare(title: "strength", summary: "Sessions", shareButton: button)
    }

    func testMuscleVolumeSharesSelectedMuscle() {
        launchSurface(tab: "train", arguments: ["--ui-a03-volume-evidence"], scenario: .fatigueRegression)
        navigateToActivity()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.activityMuscleMapDetailLink, maxSwipes: 12))
        element(AXID.activityMuscleMapDetailLink).auditTap()
        XCTAssertTrue(element(AXID.activityMuscleMapDetailScreen).waitForExistence(timeout: 15))
        XCTAssertTrue(element("a03-recorded-volume").waitForExistence(timeout: 10))
        let month = Date().formatted(.dateTime.month(.abbreviated).locale(Locale(identifier: "en_US")))
        checkSurfaceShare(title: "Recorded Training Volume", range: month, summary: "Sets",
                          expectedDetails: ["2,320", "Quads"])
    }

    func testHabitCompletionSharesMonthlyHistory() {
        launchSurface(tab: "life", arguments: ["--ui-habit-comparison-fixture"])
        navigateToLife()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("habit-heatmap", maxSwipes: 12))
        element("habit-heatmap").auditTap()
        XCTAssertTrue(app.navigationBars["Activity Detail"].waitForExistence(timeout: 10))
        let month = app.buttons["Monthly"].firstMatch
        for _ in 0..<12 where !month.isHittable { app.swipeUp() }
        XCTAssertTrue(month.exists && month.isHittable)
        month.auditTap()
        XCTAssertTrue(month.isSelected)
        checkSurfaceShare(title: "Completion Rate", summary: "Monthly", expectedDetails: ["Latest", "Avg"])
    }

    func testWellnessScoreSharesVisiblePeriod() {
        launchSurface(tab: "wellness")
        navigateToWellness()
        let hero = element(AXID.wellnessHeroScore)
        XCTAssertTrue(hero.waitForExistence(timeout: 15))
        hero.auditTap()
        XCTAssertTrue(element(AXID.wellnessScoreDetailScreen).waitForExistence(timeout: 10))
        let range = element("score-detail-chart-visible-range")
        XCTAssertTrue(range.waitForExistence(timeout: 15))
        checkSurfaceShare(title: "Wellness", range: range.label, summary: "Avg")
    }

    func testTrainingReadinessSharesVisiblePeriod() {
        launchSurface(tab: "train", scenario: .activityExerciseSeeded)
        navigateToActivity()
        let hero = element(AXID.activityHeroReadiness)
        XCTAssertTrue(hero.waitForExistence(timeout: 15))
        hero.auditTap()
        XCTAssertTrue(element(AXID.activityTrainingReadinessDetailScreen).waitForExistence(timeout: 10))
        let range = element("score-detail-chart-visible-range")
        XCTAssertTrue(range.waitForExistence(timeout: 15))
        checkSurfaceShare(title: "Training Readiness", range: range.label, summary: "Avg")
    }

    func testCumulativeStressSharesVisiblePeriod() {
        launchSurface(tab: "today", arguments: ["--ui-visual-stress-fixture", "--ui-stress-day-fixture"])
        navigateToDashboard()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("dashboard-stress-details", maxSwipes: 12))
        element("dashboard-stress-details").auditTap()
        XCTAssertTrue(element("cumulative-stress-detail-screen").waitForExistence(timeout: 10))
        let range = element("score-detail-chart-visible-range")
        XCTAssertTrue(range.waitForExistence(timeout: 15))
        checkSurfaceShare(title: "Cumulative Stress", range: range.label, summary: "Avg")
    }

    private func checkIntakeShare(kind: String, title: String) {
        launchSurface(tab: "life", arguments: ["--ui-test-intake", "--ui-test-intake-recent"])
        navigateToLife()
        let id = "life-intake-\(kind)"
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(id, maxSwipes: 12))
        element(id).auditTap()
        XCTAssertTrue(element("life-intake-trend").waitForExistence(timeout: 10))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("life-intake-period-30", maxSwipes: 6))
        element("life-intake-period-30").auditTap()
        XCTAssertTrue(element("life-intake-period-30").isSelected)
        XCTAssertTrue(element("life-intake-trend-statistics").waitForExistence(timeout: 5))
        checkSurfaceShare(title: title, summary: "Average on recorded days")
    }

    func testWaterTrendSharesRecordedDays() {
        checkIntakeShare(kind: "water", title: "Water intake")
    }

    func testCaffeineTrendSharesRecordedDays() {
        checkIntakeShare(kind: "caffeine", title: "Caffeine")
    }

    func testPersonalRecordTimelineSharesSelectedPeriod() {
        launchSurface(tab: "train", scenario: .activityExerciseSeeded)
        navigateToActivity()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("activity-section-pr", maxSwipes: 12))
        app.buttons["activity-section-pr"].firstMatch.auditTap()
        XCTAssertTrue(element("activity-personal-records-detail-screen").waitForExistence(timeout: 15))
        let pace = app.buttons["activity-personal-records-kind-fastestPace"].firstMatch
        let chipBar = app.scrollViews["activity-personal-records-chip-bar"].firstMatch
        XCTAssertTrue(pace.waitForExistence(timeout: 10))
        for _ in 0..<6 where !pace.isHittable { chipBar.swipeLeft() }
        XCTAssertTrue(pace.isHittable)
        pace.auditTap()
        XCTAssertTrue(pace.isSelected)
        let range = app.staticTexts["activity-personal-records-chart-range"].firstMatch
        let unit = app.staticTexts["activity-personal-records-chart-unit"].firstMatch
        XCTAssertTrue(range.waitForExistence(timeout: 15))
        XCTAssertTrue(unit.waitForExistence(timeout: 15))
        checkSurfaceShare(title: "Pace History", range: range.label, summary: "Latest Record",
                          expectedDetails: ["Fastest Pace", unit.label])
    }

    func testBodyHistorySharesSelectedMetricAndSource() {
        launchSurface(tab: "wellness", arguments: ["--uitest-inbody-history-fixture"])
        navigateToWellness()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("wellness-link-bodyhistory", maxSwipes: 12))
        element("wellness-link-bodyhistory").auditTap()
        XCTAssertTrue(element("body-history-detail-screen").waitForExistence(timeout: 15))
        element("body-history-mode-metrics").auditTap()
        XCTAssertTrue(element("body-history-metric-bodyMassIndex").waitForExistence(timeout: 10))
        element("body-history-metric-bodyMassIndex").auditTap()
        XCTAssertTrue(element("body-history-metric-detail").waitForExistence(timeout: 10))
        element("body-history-metric-period-all").auditTap()
        element("body-history-metric-source-inbody").auditTap()
        checkSurfaceShare(title: "BMI", summary: "Latest Measurement")
    }

    func testMealGlucoseHistorySharesMeasurements() {
        launchSurface(tab: "wellness", arguments: ["--ui-test-meal-glucose", "--ui-test-meal-health"])
        navigateToWellness()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("wellness-meal-summary", maxSwipes: 12))
        element("wellness-meal-summary").auditTap()
        XCTAssertTrue(element("meal-nutrition-period").waitForExistence(timeout: 10))
        app.buttons["7 days"].firstMatch.auditTap()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("meal-glucose-load", maxSwipes: 12))
        element("meal-glucose-load").auditTap()
        XCTAssertTrue(element("meal-glucose-chart").waitForExistence(timeout: 15))
        checkSurfaceShare(title: "Meals and blood glucose", summary: "Latest")
    }

    func testStepsWeekHistoricalLayouts() {
        selectPeriod("W", basis: "Daily totals")
        let historical = pageBackAndOpenShare(metric: "steps-week")
        XCTAssertFalse(historical.isEmpty)
        assertLayouts(metric: "steps-week")
        closePreview()
        XCTAssertTrue(app.buttons["detail-chart-next-period"].firstMatch.isEnabled)
        app.buttons["detail-chart-next-period"].firstMatch.auditTap()
        XCTAssertNotEqual(app.staticTexts["detail-chart-visible-range"].firstMatch.label, historical)
    }

    func testHRVMonthHistoricalLayouts() {
        var configuration = launchConfiguration
        configuration.additionalArguments = fixtureArguments(metric: "hrv") + ["--ui-health-trend-fixture"]
        launchApp(with: configuration)
        XCTAssertTrue(element("metric-detail-screen-hrv").waitForExistence(timeout: 15))
        selectPeriod("M", basis: "Daily averages")
        let historical = pageBackAndOpenShare(metric: "hrv-month")
        XCTAssertFalse(historical.isEmpty)
        assertLayouts(metric: "hrv-month")
        closePreview()
    }

    func testPreviewOptionsEnlargementAndSystemShare() {
        selectPeriod("W", basis: "Daily totals")
        _ = pageBackAndOpenShare(metric: "steps-options")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("hero-share-format", maxSwipes: 6))
        let story = app.buttons["Story 9:16"].firstMatch
        XCTAssertTrue(story.exists && story.isHittable)
        story.auditTap()
        waitForValue("hero-share-image", containing: "Story 9:16")
        let feed = app.buttons["Feed 4:5"].firstMatch
        XCTAssertTrue(feed.exists && feed.isHittable)
        feed.auditTap()
        waitForValue("hero-share-image", containing: "Feed 4:5")

        XCTAssertTrue(app.scrollToHittableElementIfNeeded("hero-share-appearance", maxSwipes: 6))
        let dark = app.buttons["Dark appearance"].firstMatch
        XCTAssertTrue(dark.exists && dark.isHittable)
        dark.auditTap()
        waitForValue("hero-share-image", containing: "Dark appearance")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("hero-share-theme", maxSwipes: 6, direction: .down))
        element("hero-share-theme").auditTap()
        let ocean = app.buttons["Ocean Cool"].firstMatch
        XCTAssertTrue(ocean.waitForExistence(timeout: 5))
        ocean.auditTap()
        waitForValue("hero-share-image", containing: "Ocean Cool")

        let qr = app.switches["hero-share-qr"].firstMatch
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("hero-share-qr", maxSwipes: 6))
        XCTAssertEqual(qr.value as? String, "1")
        qr.auditTap()
        XCTAssertEqual(qr.value as? String, "0")
        let source = app.switches["hero-share-sources"].firstMatch
        if source.exists {
            XCTAssertTrue(app.scrollToHittableElementIfNeeded("hero-share-sources", maxSwipes: 6))
            let oldValue = source.value as? String
            source.auditTap()
            XCTAssertNotEqual(source.value as? String, oldValue)
        }
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("hero-share-image", maxSwipes: 8, direction: .down))
        element("hero-share-image").auditTap()
        XCTAssertTrue(element("share-poster-enlarged-image").waitForExistence(timeout: 10))
        capture("period-share-steps-enlarged")
        app.buttons["share-poster-enlarged-close"].firstMatch.auditTap()
        XCTAssertTrue(element("share-poster-enlarged-image").waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("hero-share-send", maxSwipes: 8))
        app.buttons["hero-share-send"].firstMatch.auditTap()
        let sheet = element("ActivityListView")
        XCTAssertTrue(sheet.waitForExistence(timeout: 20))
        capture("period-share-system-sheet")
        let dismiss = app.buttons["header.closeButton"].firstMatch
        if dismiss.exists && dismiss.isHittable {
            dismiss.auditTap()
        } else {
            let window = app.windows.firstMatch.frame
            let popover = sheet.frame
            let candidates = [
                CGPoint(x: window.midX, y: popover.minY - 24),
                CGPoint(x: popover.minX - 24, y: popover.midY),
                CGPoint(x: popover.maxX + 24, y: popover.midY)
            ]
            let point = candidates.first {
                window.insetBy(dx: 12, dy: 12).contains($0) && !popover.contains($0)
            }
            XCTAssertNotNil(point, "Share popover must have a safe dismissal point")
            if let point {
                app.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: point.x - window.minX, dy: point.y - window.minY)).auditTap()
            }
        }
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
        XCTAssertTrue(element("hero-share-preview").waitForExistence(timeout: 5))
        closePreview()
    }
}
