@preconcurrency import XCTest

/// T05's saved hourly scores, workout context, and evidence reached from Today.
@MainActor
final class CumulativeStressDayUITests: SeededUITestBaseCase {
    override var initialTabSelectionArgument: String? { "today" }
    override var additionalLaunchArguments: [String] {
        [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_GB",
            "-morningBriefingDisabled", "YES",
            "--ui-visual-stress-fixture", "--ui-stress-day-fixture"
        ]
    }

    func testTimelineSelectionEvidenceAndReturn() {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("dashboard-stress-details", maxSwipes: 12))
        app.descendants(matching: .any)["dashboard-stress-details"].firstMatch.auditTap()

        let detail = app.scrollViews["cumulative-stress-detail-screen"].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 10))
        let chart = app.descendants(matching: .any)["stress-day-chart"].firstMatch
        let period = app.descendants(matching: .any)["stress-day-period"].firstMatch
        let previous = app.buttons["stress-day-previous"].firstMatch
        let next = app.buttons["stress-day-next"].firstMatch
        let selection = app.descendants(matching: .any)["stress-day-selection"].firstMatch
        let score = app.descendants(matching: .any)["stress-day-selected-score"].firstMatch
        let workout = app.descendants(matching: .any)["stress-day-workout"].firstMatch
        let latest = app.descendants(matching: .any)["stress-day-latest"].firstMatch

        XCTAssertTrue(chart.waitForExistence(timeout: 10), "The shared score and workout time axis must load")
        XCTAssertTrue(period.waitForExistence(timeout: 10), "The six-hour window must be identified")
        XCTAssertTrue(previous.waitForExistence(timeout: 5))
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        XCTAssertTrue(latest.waitForExistence(timeout: 10), "The latest saved interval must be identified")
        XCTAssertTrue(selection.waitForExistence(timeout: 10))
        XCTAssertTrue(waitForSelectedHour(selection, startingAt: "13:00"), "The fixture should initially select 13:00")
        XCTAssertTrue(score.waitForExistence(timeout: 10))
        XCTAssertTrue(waitForLabel(score, containing: "49"), "13:00 must show its stored 49-point score")
        XCTAssertTrue(workout.waitForExistence(timeout: 5))
        XCTAssertTrue(waitForLabel(workout, containing: "Outdoor Walk"),
                      "The 12:50–13:21 walk overlaps 13:00")
        XCTAssertTrue(revealPlot(chart, in: detail))
        VisualAudit.capture("T05 hourly score and workout chart")
        captureSelectedArea("T05 selected 13 and overlapping walk", visibleID: "stress-day-workout")

        let evidenceLink = app.buttons["stress-day-evidence-link"].firstMatch
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("stress-day-evidence-link", maxSwipes: 8))
        evidenceLink.auditTap()
        let evidenceTitle = app.descendants(matching: .any)["stress-day-evidence-title"].firstMatch
        let hrv = app.descendants(matching: .any)["stress-day-evidence-hrv"].firstMatch
        let device = app.descendants(matching: .any)["stress-day-evidence-device"].firstMatch
        XCTAssertTrue(evidenceTitle.waitForExistence(timeout: 8), "Evidence must be pushed on the Today stack")
        XCTAssertTrue(hrv.waitForExistence(timeout: 8), "Separate HRV observations must be disclosed")
        XCTAssertTrue(device.waitForExistence(timeout: 8), "The source state must be disclosed")
        XCTAssertTrue(waitForLabel(hrv, containing: "42 ms"))
        XCTAssertTrue(waitForLabel(device, containing: "Apple Watch"))
        XCTAssertTrue(waitForLabel(app.staticTexts["stress-day-evidence-measured"], containing: "13:04"))
        XCTAssertTrue(waitForLabel(app.staticTexts["stress-day-evidence-source"], containing: "Apple Watch"))
        XCTAssertTrue(waitForLabel(app.staticTexts["stress-day-evidence-received"], containing: "Not Available"))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("stress-day-evidence-title", maxSwipes: 8))
        VisualAudit.capture("T05 13 evidence overview")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("stress-day-evidence-device", maxSwipes: 8))
        VisualAudit.capture("T05 13 evidence HRV and source")

        let railBack = app.buttons["BackButton"].firstMatch
        let back = railBack.exists && railBack.isHittable
            ? railBack : app.navigationBars.buttons.firstMatch
        XCTAssertTrue(back.exists && back.isHittable, "Evidence must have a usable Back control")
        back.auditTap()
        XCTAssertTrue(detail.waitForExistence(timeout: 8))
        XCTAssertTrue(waitForSelectedHour(selection, startingAt: "13:00"),
                      "Returning from evidence must preserve the selected hour")
        XCTAssertTrue(waitForLabel(score, containing: "49"))
        captureSelectedArea("T05 restored 13 selection after evidence", visibleID: "stress-day-selected-score")

        selectHour(14)
        XCTAssertTrue(waitForSelectedHour(selection, startingAt: "14:00"))
        XCTAssertTrue(score.waitForExistence(timeout: 5))
        XCTAssertTrue(waitForLabel(score, containing: "48"), "14:00 must show its distinct stored score")

        // The AX surface covers the plot itself. The 15:00 bin center in the
        // fixture's 12:00–18:00 window is 3.5 / 6 across that surface.
        XCTAssertTrue(revealPlot(chart, in: detail), "The complete plot must be visible for the coordinate tap")
        chart.coordinate(withNormalizedOffset: CGVector(dx: 3.5 / 6, dy: 0.5)).auditTap()
        XCTAssertTrue(waitForSelectedHour(selection, startingAt: "15:00"),
                      "Direct chart selection must start at 15:00. Actual: \(selection.label); chart: \(chart.frame)")
        XCTAssertTrue(score.waitForNonExistence(timeout: 5), "An empty saved hour must not invent a score")
        captureSelectedArea("T05 15 saved-score gap", visibleID: "stress-day-selection")

        XCTAssertTrue(app.scrollToHittableElementIfNeeded("stress-day-previous", maxSwipes: 8))
        let latePeriod = period.label
        previous.auditTap()
        XCTAssertTrue(waitForLabelChange(period, from: latePeriod), "Previous must expose the morning window")
        selectHour(9)
        XCTAssertTrue(waitForSelectedHour(selection, startingAt: "09:00"))
        XCTAssertTrue(score.waitForNonExistence(timeout: 5), "Morning HRV alone must not imply a saved score")
        XCTAssertTrue(workout.waitForExistence(timeout: 5))
        XCTAssertTrue(waitForLabel(workout, containing: "Outdoor Run"),
                      "The morning run must share the hour axis")
        captureSelectedArea("T05 09 HRV-only gap and outdoor run", visibleID: "stress-day-workout")
    }

    private func revealPlot(_ plot: XCUIElement, in scroll: XCUIElement) -> Bool {
        for attempt in 0...6 {
            guard plot.exists, scroll.exists else { return false }
            let viewport = scroll.frame
            let navigation = app.navigationBars.firstMatch
            let navigationBottom = navigation.exists ? navigation.frame.maxY : viewport.minY
            let tabBar = app.tabBars.firstMatch
            let bottom = tabBar.exists ? min(tabBar.frame.minY, viewport.maxY) : viewport.maxY
            let top = max(navigationBottom, viewport.minY)
            let frame = plot.frame
            if frame.minY >= top && frame.maxY <= bottom { return true }
            guard attempt < 6 else { return false }
            let movesUp = frame.maxY > bottom
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: movesUp ? 0.71 : 0.40))
            let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: movesUp ? 0.48 : 0.63))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        return false
    }

    private func waitForSelectedHour(_ element: XCUIElement, startingAt time: String) -> Bool {
        let selected = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in element.exists && element.label.hasPrefix(time) }, object: element
        )
        return XCTWaiter.wait(for: [selected], timeout: 5) == .completed
    }

    private func waitForLabelChange(_ element: XCUIElement, from previous: String) -> Bool {
        let changed = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in element.label != previous }, object: element
        )
        return XCTWaiter.wait(for: [changed], timeout: 5) == .completed
    }

    private func waitForLabel(_ element: XCUIElement, containing value: String) -> Bool {
        let updated = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in element.exists && element.label.contains(value) },
            object: element
        )
        return XCTWaiter.wait(for: [updated], timeout: 5) == .completed
    }

    private func captureSelectedArea(_ name: String, visibleID: String) {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(visibleID, maxSwipes: 8),
                      "The selected hour's content must reach the viewport")
        VisualAudit.capture(name)
    }

    /// Menu options use seconds from the fixture's local start of day.
    private func selectHour(_ hour: Int) {
        let entry = app.descendants(matching: .any)["stress-day-entry"].firstMatch
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("stress-day-entry", maxSwipes: 8))
        entry.auditTap()
        let option = app.descendants(matching: .any)["stress-day-hour-\(hour * 3_600)"].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5), "Hour \(hour) must be accessible in the menu")
        option.auditTap()
    }
}
