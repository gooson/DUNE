@preconcurrency import XCTest

@MainActor
final class HabitComparisonUITests: SeededUITestBaseCase {
    override var initialTabSelectionArgument: String? { "life" }

    override var additionalLaunchArguments: [String] {
        ["--ui-habit-comparison-fixture", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
            + (VisualAudit.isEnabled
                ? VisualAudit.crimsonWakeArguments
                : ["--ui-test-theme", "desertWarm", "--ui-test-style", "light"])
    }

    func testComparisonShowsPairedDatesAndInsufficientSamples() throws {
        navigateToLife()
        try tap("life-weekly-report-button", maxSwipes: 14)
        try reveal("life-weekly-report-habit-comparison")
        capture("L08-Habit-comparison-entry")
        try tap("life-weekly-report-habit-comparison")

        XCTAssertTrue(element("life-comparison-settings").waitForExistence(timeout: 8))
        XCTAssertTrue(element("life-comparison-habit").waitForExistence(timeout: 8))
        capture("L10-Habit-comparison-settings")
        try tap("life-comparison-view-result")
        XCTAssertTrue(element("life-comparison-difference").waitForExistence(timeout: 12))
        XCTAssertTrue(element("life-comparison-total-count").exists)
        XCTAssertTrue(element("life-comparison-threshold-done").exists)
        XCTAssertTrue(element("life-comparison-threshold-not-done").exists)
        assertCount("done", 5)
        assertCount("not-done", 5)
        try reveal("life-comparison-view-dates")
        capture("L11-Habit-comparison-sleep")
        try tap("life-comparison-view-dates")
        let firstPair = element("life-comparison-pair")
        XCTAssertTrue(firstPair.waitForExistence(timeout: 8))
        capture("L12-Habit-comparison-dates")
        firstPair.auditTap()
        let habitDate = element("life-comparison-habit-date")
        let outcomeDate = element("life-comparison-outcome-date")
        XCTAssertTrue(habitDate.waitForExistence(timeout: 8))
        XCTAssertTrue(outcomeDate.waitForExistence(timeout: 8))
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.calendar = Calendar.current
        formatter.dateStyle = .long
        let habitDay = try XCTUnwrap(formatter.date(from: habitDate.label))
        let outcomeDay = try XCTUnwrap(formatter.date(from: outcomeDate.label))
        let followingDay = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: habitDay))
        XCTAssertTrue(Calendar.current.isDate(outcomeDay, inSameDayAs: followingDay))
        XCTAssertTrue(element("life-comparison-outcome-value").exists)
        capture("L13-Habit-comparison-records")

        try back(from: "Compared Records", to: "Compared Dates")
        try back(from: "Compared Dates", to: "Comparison")
        try back(from: "Comparison", to: "Habit Comparison")
        try tap("life-comparison-metric-condition")
        try tap("life-comparison-view-result")
        let difference = element("life-comparison-difference")
        XCTAssertTrue(difference.waitForExistence(timeout: 8))
        XCTAssertEqual(difference.label, "20 pts")
        assertCount("done", 5)
        assertCount("not-done", 5)
        capture("L11-Habit-comparison-condition")

        try back(from: "Comparison", to: "Habit Comparison")
        try tap("life-comparison-habit")
        let option = NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@",
                                 "life-comparison-habit-option-", "Evening walk")
        let otherHabit = app.descendants(matching: .any).matching(option).firstMatch
        XCTAssertTrue(otherHabit.waitForExistence(timeout: 8))
        otherHabit.auditTap()
        XCTAssertTrue(element("life-comparison-settings").waitForExistence(timeout: 8))
        XCTAssertEqual(element("life-comparison-habit").value as? String, "Evening walk")
        try tap("life-comparison-view-result")
        let selectedHabit = element("life-comparison-result-habit")
        XCTAssertTrue(selectedHabit.waitForExistence(timeout: 8))
        XCTAssertEqual(selectedHabit.label, "Evening walk")
        XCTAssertTrue(element("life-comparison-insufficient").waitForExistence(timeout: 8))
        XCTAssertTrue(element("life-comparison-total-count").exists)
        XCTAssertTrue(element("life-comparison-threshold-done").exists)
        XCTAssertTrue(element("life-comparison-threshold-not-done").exists)
        assertCount("done", 0)
        assertCount("not-done", 1)
        XCTAssertFalse(element("life-comparison-difference").exists)
        XCTAssertFalse(element("life-comparison-average-done").exists)
        XCTAssertFalse(element("life-comparison-average-not-done").exists)
        XCTAssertFalse(element("life-comparison-view-dates").exists)
        capture("L11-Habit-comparison-insufficient")
    }

    func testWeeklyReportAvailableWithOlderRecords() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments.append("--ui-habit-comparison-older-only")
        launchApp(with: configuration)
        try waitForInitialScreenReady()
        navigateToLife()

        XCTAssertTrue(app.staticTexts["First record"].firstMatch.waitForExistence(timeout: 8))
        try reveal("habit-heatmap", maxSwipes: 14)
        XCTAssertTrue(app.staticTexts["First record"].firstMatch.isHittable)
        capture("L01-Habit-comparison-older-only")

        try tap("life-weekly-report-button", maxSwipes: 14)
        XCTAssertTrue(app.navigationBars["Weekly Report"].firstMatch.waitForExistence(timeout: 8))
        try reveal("life-weekly-report-habit-comparison")
        capture("L08-Habit-comparison-older-only-entry")
        try tap("life-weekly-report-habit-comparison")
        XCTAssertTrue(element("life-comparison-settings").waitForExistence(timeout: 8))
        XCTAssertTrue(element("life-comparison-habit").waitForExistence(timeout: 8))
        XCTAssertEqual(element("life-comparison-habit").value as? String, "Bedtime screen use")
        try tap("life-comparison-view-result")
        let selectedHabit = element("life-comparison-result-habit")
        XCTAssertTrue(selectedHabit.waitForExistence(timeout: 8))
        XCTAssertEqual(selectedHabit.label, "Bedtime screen use")
    }

    private func assertCount(_ group: String, _ count: Int, file: StaticString = #filePath, line: UInt = #line) {
        let value = element("life-comparison-count-\(group)")
        XCTAssertEqual(value.label, "\(count) paired \(count == 1 ? "day" : "days")", file: file, line: line)
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func reveal(_ id: String, maxSwipes: Int = 7) throws {
        guard app.scrollToHittableElementIfNeeded(id, maxSwipes: maxSwipes) else {
            XCTFail("\(id) should be reachable")
            throw FlowError.missingElement
        }
    }

    private func tap(_ id: String, maxSwipes: Int = 7) throws {
        try reveal(id, maxSwipes: maxSwipes)
        element(id).auditTap()
    }

    private func back(from currentTitle: String, to destinationTitle: String) throws {
        let navigationBar = app.navigationBars[currentTitle].firstMatch
        XCTAssertTrue(navigationBar.waitForExistence(timeout: 5))
        let barBack = navigationBar.buttons.allElementsBoundByIndex.first {
            $0.isHittable && ($0.identifier == "BackButton" || $0.label == destinationTitle || $0.label == "Back")
        }
        let railBack = app.buttons.matching(identifier: "BackButton").allElementsBoundByIndex
            .first { $0.isHittable }
        let button = barBack ?? railBack
        guard let button else {
            XCTFail("Expected a navigation back button")
            throw FlowError.missingElement
        }
        button.auditTap()
        XCTAssertTrue(app.navigationBars[destinationTitle].firstMatch.waitForExistence(timeout: 8),
                      "Expected to return to \(destinationTitle)")
    }

    private func capture(_ name: String) {
        if ProcessInfo.processInfo.environment["DUNE_VISUAL_AUDIT_HOST_ONLY"] == "1" {
            VisualAudit.capture(name)
            return
        }
        addScreenshotAttachment(named: name)
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "AX-" + name
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
    }

    private enum FlowError: Error {
        case missingElement
    }
}
