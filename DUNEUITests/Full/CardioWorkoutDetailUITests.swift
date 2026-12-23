@preconcurrency import XCTest
import UIKit

@MainActor
final class CardioWorkoutDetailUITests: ActivityExerciseSeededUITestBaseCase {
    private let tempoRun = "mock-workout-running-tempo"
    private let trackSession = "mock-workout-running-pr"
    private let cycling = "mock-workout-cycling-long"
    private let stairs = "stair-climber"

    override var additionalLaunchArguments: [String] {
        ["-AppleLanguages", "(en)", "-AppleLocale", "en_US",
         "--ui-cardio-detail-fixture", "--ui-cardio-detail-reset"]
    }

    func testAllRunningSessionsIncludeOlderAndLocalRecordsWithoutDuplicates() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments.append("--ui-running-history-fixture")
        launchApp(with: configuration)
        try waitForInitialScreenReady()
        try openWorkout(tempoRun)
        let historyLink = app.buttons["healthkit-workout-view-history"].firstMatch
        try reveal(historyLink, in: detailScroll, maxSwipes: 16)
        addScreenshotAttachment(named: "W28-running-history-link")
        historyLink.auditTap()

        let history = app.scrollViews["running-history-screen"].firstMatch
        XCTAssertTrue(history.waitForExistence(timeout: 10))
        XCTAssertTrue(item("running-history-session-count").waitForExistence(timeout: 10))
        XCTAssertTrue(item("running-history-session-count").label.contains("4"))
        XCTAssertTrue(item("running-history-total-distance").label.contains("31.20"))
        let tempo = app.buttons["running-history-row-\(tempoRun)"].firstMatch
        try reveal(tempo, in: history, maxSwipes: 8)
        XCTAssertTrue(tempo.label.contains("10.20"), tempo.label)
        addScreenshotAttachment(named: "W26-running-history")
        let older = app.buttons["running-history-row-mock-workout-running-older"].firstMatch
        try reveal(older, in: history, maxSwipes: 16)
        XCTAssertTrue(older.label.contains("8.00"), older.label)
        let local = app.buttons["running-history-row-A2700000-0000-4000-8000-000000000001"].firstMatch
        try reveal(local, in: history, maxSwipes: 16)
        XCTAssertTrue(local.label.contains("5.00"), local.label)
        XCTAssertLessThan(older.frame.minY, local.frame.minY)
        XCTAssertFalse(item("running-history-row-A2700000-0000-4000-8000-000000000002").exists)
        XCTAssertFalse(item("running-history-row-\(cycling)").exists)
        addScreenshotAttachment(named: "W26-running-older-sessions")
        local.auditTap()
        XCTAssertTrue(item("exercise-session-detail-scroll").waitForExistence(timeout: 10))
        XCTAssertFalse(item("exercise-session-view-history").exists)
        addScreenshotAttachment(named: "W27-running-from-history")
        // Duo uses a system back control in the side rail rather than a navigation bar.
        let back = app.buttons.matching(identifier: "BackButton").allElementsBoundByIndex.last(where: \.isHittable)
            ?? app.navigationBars.buttons.firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5) && back.isHittable)
        back.auditTap()
        XCTAssertTrue(history.waitForExistence(timeout: 10))
        XCTAssertTrue(tempo.waitForExistence(timeout: 5))
        tempo.auditTap()
        XCTAssertTrue(item("healthkit-workout-detail-screen").waitForExistence(timeout: 10))
        XCTAssertFalse(item("healthkit-workout-view-history").exists)
    }

    func testRunningHistoryRetryUsesAuthoritativeResultsAndLocalMetrics() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments += ["--ui-running-history-fixture", "--ui-running-history-edge-fixture"]
        launchApp(with: configuration)
        try waitForInitialScreenReady()
        try openWorkout(tempoRun)
        let link = app.buttons["healthkit-workout-view-history"].firstMatch
        try reveal(link, in: detailScroll, maxSwipes: 16)
        link.auditTap()

        let history = app.scrollViews["running-history-screen"].firstMatch
        XCTAssertTrue(history.waitForExistence(timeout: 10))
        let retry = app.buttons["running-history-retry"].firstMatch
        XCTAssertTrue(retry.waitForExistence(timeout: 10))
        XCTAssertFalse(item("running-history-total-distance").exists)
        addScreenshotAttachment(named: "W26-running-history-retry")
        retry.auditTap()
        let total = item("running-history-total-distance")
        XCTAssertTrue(total.waitForExistence(timeout: 10))
        XCTAssertTrue(total.label.contains("26.00"), total.label)
        XCTAssertTrue(item("running-history-session-count").label.contains("4"))
        XCTAssertFalse(item("running-history-row-\(tempoRun)").exists)
        let interval = app.buttons["running-history-row-A2700000-0000-4000-8000-000000000003"].firstMatch
        try reveal(interval, in: history, maxSwipes: 8)
        XCTAssertTrue(interval.label.contains("5.00"), interval.label)
        XCTAssertTrue(interval.label.contains("5:00"), interval.label)
        let older = app.buttons["running-history-row-mock-workout-running-older"].firstMatch
        try reveal(older, in: history, maxSwipes: 8)
        XCTAssertTrue(older.label.contains("8.00"), older.label)
        XCTAssertTrue(older.label.contains("5:00"), older.label)
        addScreenshotAttachment(named: "W26-running-history-retry-recovered")
    }

    func testLocalRunningHistoryLinkWithoutDefinitionID() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments.append("--ui-running-history-fixture")
        launchApp(with: configuration)
        try waitForInitialScreenReady()
        try openWorkout("A2700000-0000-4000-8000-000000000001", detail: "exercise-session-detail-scroll")
        let link = app.buttons[AXID.exerciseSessionViewHistory].firstMatch
        try reveal(link, in: detailScroll, maxSwipes: 16)
        detailScroll.swipeUp(velocity: .slow)
        XCTAssertTrue(link.isHittable)
        XCTAssertGreaterThanOrEqual(detailScroll.frame.maxY - link.frame.maxY, 20)
        addScreenshotAttachment(named: "W27-local-running-history-link")
        link.auditTap()
        XCTAssertTrue(item("running-history-screen").waitForExistence(timeout: 10))
        XCTAssertTrue(item("running-history-total-distance").waitForExistence(timeout: 10))
        XCTAssertTrue(item("running-history-total-distance").label.contains("31.20"))
    }

    func testStrengthSessionHistoryLinkSpacingFromRecentActivity() throws {
        navigateToActivity()
        let row = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND (label CONTAINS[c] %@ OR label CONTAINS %@)",
            "activity-recent-workout-", "Bench Press", "벤치프레스"
        )).firstMatch
        try reveal(row, in: app.scrollViews[AXID.activityRootScroll].firstMatch, maxSwipes: 24)
        row.auditTap()
        XCTAssertTrue(item("exercise-session-detail-scroll").waitForExistence(timeout: 10))
        let link = app.buttons[AXID.exerciseSessionViewHistory].firstMatch
        try reveal(link, in: detailScroll, maxSwipes: 12)
        detailScroll.swipeUp(velocity: .slow)
        XCTAssertTrue(link.isHittable)
        XCTAssertGreaterThanOrEqual(detailScroll.frame.maxY - link.frame.maxY, 20)
        if app.tabBars.firstMatch.exists && app.tabBars.firstMatch.isHittable {
            XCTAssertGreaterThanOrEqual(app.tabBars.firstMatch.frame.minY - link.frame.maxY, 16)
        }
        addScreenshotAttachment(named: "W27-strength-history-tab-spacing")
        link.auditTap()
        XCTAssertTrue(item(AXID.exerciseHistoryScreen).waitForExistence(timeout: 10))
    }

    func testStrengthSessionHistoryLinkHasBottomSpacing() throws {
        try openWorkout("barbell-bench-press", detail: "exercise-session-detail-scroll")
        let link = app.buttons[AXID.exerciseSessionViewHistory].firstMatch
        try reveal(link, in: detailScroll, maxSwipes: 12)
        detailScroll.swipeUp(velocity: .slow)
        XCTAssertTrue(link.isHittable)
        XCTAssertGreaterThanOrEqual(detailScroll.frame.maxY - link.frame.maxY, 20)
        addScreenshotAttachment(named: "W27-strength-history-bottom-spacing")
        link.auditTap()
        XCTAssertTrue(item(AXID.exerciseHistoryScreen).waitForExistence(timeout: 10))
    }

    func testRecordedSplitsAndIntervalsAdaptToDetailWidth() throws {
        try openWorkout(tempoRun)
        let pace = item("cardio-detail-metric-pace")
        XCTAssertTrue(pace.waitForExistence(timeout: 8))
        XCTAssertTrue(pace.label.contains("/km"))
        addScreenshotAttachment(named: "W28-running-summary")
        VisualAudit.capture("W28 running summary")

        try tapVisible("cardio-detail-button-segments")
        let splitID = "cardio-detail-segment-split-0"
        let split = item(splitID)
        try reveal(split, in: detailScroll, maxSwipes: 6)
        XCTAssertTrue(split.label.contains("1 km"))
        XCTAssertTrue(split.label.contains("/km"))
        let detail = item("healthkit-workout-detail-screen")
        let disclosure = app.buttons["cardio-detail-button-segments"].firstMatch
        let wide = item("cardio-detail-segments-wide")
        let compact = item("cardio-detail-segments-compact")
        // The disclosure shares the table's content width, including in Duo sheets with side controls.
        let contentWidth = disclosure.frame.width
        XCTAssertGreaterThan(contentWidth, 0)
        let expectsColumns = contentWidth >= 350
        XCTAssertEqual(wide.exists, expectsColumns, "Card content width: \(contentWidth) pt")
        XCTAssertEqual(compact.exists, !expectsColumns, "Card content width: \(contentWidth) pt")
        let layoutName = wide.exists ? "wide" : "compact"
        let table = wide.exists ? wide : compact
        XCTAssertGreaterThanOrEqual(split.frame.minX, detail.frame.minX + 16)
        XCTAssertLessThanOrEqual(split.frame.maxX, detail.frame.maxX - 16)
        XCTAssertLessThanOrEqual(table.frame.maxX, detail.frame.maxX)
        addScreenshotAttachment(named: "W28-running-splits-\(layoutName)")
        VisualAudit.capture("W28 running splits \(layoutName)")

        let interval = item("cardio-detail-segment-interval-0")
        try reveal(interval, in: detailScroll, maxSwipes: 8, step: 0.20)
        XCTAssertTrue(interval.label.contains("Interval 1"))
        addScreenshotAttachment(named: "W28-running-intervals-\(layoutName)")
        VisualAudit.capture("W28 running intervals \(layoutName)")

        for _ in 0..<8 where !(disclosure.exists && disclosure.isHittable) {
            detailScroll.swipeDown(velocity: .slow)
        }
        try tapVisible("cardio-detail-button-segments")
        XCTAssertTrue(split.waitForNonExistence(timeout: 5))
    }

    func testFirstChartPersistsPerSportAndDefaultCanBeRestored() throws {
        try openWorkout(tempoRun)
        XCTAssertEqual(item("cardio-detail-button-edit").value as? String, "Pace")
        try tapVisible("cardio-detail-button-edit")
        try tapVisible("cardio-detail-option-elevation")
        addScreenshotAttachment(named: "W28-running-order-editor")
        try tapVisible("cardio-detail-button-cancel")
        XCTAssertEqual(item("cardio-detail-button-edit").value as? String, "Pace")

        try changeFirstChart(to: "elevation")
        XCTAssertEqual(item("cardio-detail-button-edit").value as? String, "Elevation")
        let elevation = item("cardio-detail-metric-elevation")
        let pace = item("cardio-detail-metric-pace")
        XCTAssertLessThan(elevation.frame.minY, pace.frame.minY)
        XCTAssertTrue(item("cardio-detail-chart-elevation").waitForExistence(timeout: 8))
        let paceChart = item("cardio-detail-chart-pace")
        XCTAssertTrue(paceChart.waitForExistence(timeout: 8))
        XCTAssertLessThan(item("cardio-detail-chart-elevation").frame.minY, paceChart.frame.minY)
        addScreenshotAttachment(named: "W28-running-elevation-first")

        var configuration = launchConfiguration
        configuration.additionalArguments.removeAll { $0 == "--ui-cardio-detail-reset" }
        launchApp(with: configuration)
        try waitForInitialScreenReady()
        try openWorkout(trackSession)
        XCTAssertEqual(item("cardio-detail-button-edit").value as? String, "Elevation")
        try changeFirstChart(to: "default")
        XCTAssertEqual(item("cardio-detail-button-edit").value as? String, "Pace")

        try closeWorkout()
        try openRow(cycling)
        XCTAssertEqual(item("cardio-detail-button-edit").value as? String, "Speed")
        XCTAssertTrue(item("cardio-detail-metric-speed").label.contains("km/h"))
        addScreenshotAttachment(named: "W28-cycling-summary")
        try tapVisible("cardio-detail-button-segments")
        let unavailable = item("cardio-detail-segments-empty")
        XCTAssertTrue(unavailable.waitForExistence(timeout: 8))
        XCTAssertEqual(unavailable.label, "Could not load splits or intervals")
        addScreenshotAttachment(named: "W28-cycling-unavailable")

        // Reopen at the latest records, above the cycling and track fixtures.
        launchApp(with: configuration)
        try waitForInitialScreenReady()
        try openWorkout(stairs, detail: "exercise-session-detail-scroll")
        XCTAssertEqual(item("cardio-detail-button-edit").value as? String, "Level History")
        XCTAssertTrue(item("cardio-detail-metric-levels").label.contains("6.5"))
        XCTAssertTrue(item("cardio-level-history-chart").exists)
        addScreenshotAttachment(named: "W27-stairs-summary")
        try tapVisible("cardio-detail-button-segments")
        XCTAssertTrue(item("cardio-detail-segments-empty").waitForExistence(timeout: 8))
        addScreenshotAttachment(named: "W27-stairs-no-intervals")
    }

    func testAccessibilityTextUsesLabeledCompactRows() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        launchApp(with: configuration)
        try waitForInitialScreenReady()
        try openWorkout(tempoRun)
        try tapVisible("cardio-detail-button-segments")
        let row = item("cardio-detail-segment-split-0")
        try reveal(row, in: detailScroll, maxSwipes: 6)
        XCTAssertTrue(item("cardio-detail-segments-compact").exists)
        XCTAssertTrue(row.label.contains("Duration"))
        XCTAssertTrue(row.label.contains("Pace"))
        let viewport = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(detailScroll.frame.minX, viewport.minX)
        XCTAssertLessThanOrEqual(detailScroll.frame.maxX, viewport.maxX)
        XCTAssertGreaterThanOrEqual(row.frame.minX, viewport.minX + 16)
        XCTAssertLessThanOrEqual(row.frame.maxX, viewport.maxX - 16)
        addScreenshotAttachment(named: "W28-running-splits-accessibility")
        VisualAudit.capture("W28 running splits accessibility text")
    }

    func testStairFloorEstimateCanBeCorrectedFromLinkedDetail() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments.append("--ui-cardio-stair-floor-fixture")
        launchApp(with: configuration)
        try waitForInitialScreenReady()
        try openWorkout(stairs, detail: "exercise-session-detail-scroll")

        let floorCount = item("cardio-detail-stair-floor-count")
        try reveal(floorCount, in: detailScroll, maxSwipes: 8)
        XCTAssertTrue(floorCount.label.contains("25"), "Expected 25 level-estimated floors: \(floorCount.label)")
        XCTAssertTrue(app.staticTexts["Levels · PowerMill reference"].firstMatch.exists)
        addScreenshotAttachment(named: "W27-stairs-floor-estimate")
        VisualAudit.capture("W27 stairs floor estimate")

        try tapVisible("cardio-detail-stair-floor-edit")
        let input = app.textFields["cardio-stair-floor-input"].firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "W27-stairs-floor-editor")
        VisualAudit.capture("W27 stairs floor editor")
        let existing = input.value as? String ?? ""
        input.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: existing.count) + "82")
        XCTAssertEqual(input.value as? String, "82")
        let save = app.buttons["cardio-stair-floor-save"].firstMatch
        XCTAssertTrue(save.isEnabled)
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCTAssertTrue(app.keyboards.keys["2"].waitForExistence(timeout: 5))
            XCTAssertTrue(save.isHittable)
            addScreenshotAttachment(named: "W27-stairs-floor-ipad-save-visible")
        }
        try tapVisible("cardio-stair-floor-save")

        XCTAssertTrue(save.waitForNonExistence(timeout: 5))
        XCTAssertTrue(floorCount.waitForExistence(timeout: 5))
        XCTAssertTrue(floorCount.label.contains("82"), "Expected corrected 82 floors: \(floorCount.label)")
        addScreenshotAttachment(named: "W27-stairs-floor-corrected")
        VisualAudit.capture("W27 stairs floor corrected")
        if UIDevice.current.userInterfaceIdiom == .pad {
            try closeWorkout()
            try openRow(stairs, detail: "exercise-session-detail-scroll")
            try reveal(floorCount, in: detailScroll, maxSwipes: 8)
            XCTAssertTrue(floorCount.label.contains("82"), "Reopening the workout must show the saved console value")
            addScreenshotAttachment(named: "W27-stairs-floor-reopened")
        }
    }

    private func openWorkout(_ workout: String, detail: String = "healthkit-workout-detail-screen") throws {
        navigateToActivity()
        try tapVisible(AXID.activityRecentSeeAll, maxSwipes: 24)
        XCTAssertTrue(item(AXID.exerciseViewScreen).waitForExistence(timeout: 10))
        try openRow(workout, detail: detail)
    }

    private func openRow(_ workout: String, detail: String = "healthkit-workout-detail-screen") throws {
        try tapVisible(AXID.exerciseRow(workout), maxSwipes: 24)
        XCTAssertTrue(item(detail).waitForExistence(timeout: 10))
    }

    private func closeWorkout() throws {
        if item("exercise-inspector-close").exists {
            try tapVisible("exercise-inspector-close")
        } else {
            try tapVisible(AXID.exerciseDetailClose)
        }
        XCTAssertTrue(item(AXID.exerciseViewScreen).waitForExistence(timeout: 8))
    }

    private func changeFirstChart(to key: String) throws {
        try tapVisible("cardio-detail-button-edit")
        try tapVisible("cardio-detail-option-\(key)")
        try tapVisible("cardio-detail-button-save")
    }

    private func tapVisible(_ id: String, maxSwipes: Int = 8) throws {
        let button = app.buttons[id].firstMatch
        let element = button.exists ? button : item(id)
        if !(element.exists && element.isHittable) {
            if id.hasPrefix("cardio-detail-button"), detailScroll.exists {
                try reveal(element, in: detailScroll, maxSwipes: maxSwipes)
            } else {
                XCTAssertTrue(app.scrollToHittableElementIfNeeded(id, maxSwipes: maxSwipes), "Missing \(id)")
            }
        }
        XCTAssertTrue(element.exists && element.isHittable, "Cannot tap \(id)")
        element.auditTap()
    }

    private var detailScroll: XCUIElement {
        let imported = app.scrollViews["healthkit-workout-detail-screen"].firstMatch
        return imported.exists ? imported : app.scrollViews["exercise-session-detail-scroll"].firstMatch
    }

    private func reveal(
        _ element: XCUIElement, in scroll: XCUIElement, maxSwipes: Int, step: CGFloat? = nil
    ) throws {
        for _ in 0..<maxSwipes where !(element.exists && element.isHittable) {
            let aboveViewport = element.exists && element.frame.midY < scroll.frame.midY
            if let step {
                let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: aboveViewport ? 0.5 + step : 0.5 - step))
                start.press(forDuration: 0.05, thenDragTo: end)
            } else if aboveViewport {
                scroll.swipeDown(velocity: .slow)
            } else {
                scroll.swipeUp(velocity: .slow)
            }
        }
        XCTAssertTrue(element.exists && element.isHittable, "Could not reveal the requested row within the detail")
    }

    private func item(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }
}
