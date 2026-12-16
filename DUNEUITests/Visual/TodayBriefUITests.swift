@preconcurrency import XCTest

@MainActor
final class TodayBriefUITests: SeededUITestBaseCase {
    override var initialTabSelectionArgument: String? { "today" }

    override var additionalLaunchArguments: [String] {
        ["--ui-today-brief-fixture", "--ui-reset-weekly-workout-plan", "--ui-dashboard-hour", "8",
         "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-morningBriefingDisabled", "YES"] + VisualAudit.crimsonWakeArguments
    }

    override var additionalLaunchEnvironment: [String: String] {
        ["DUNE_UI_VITAL_SOURCE": "today-brief"]
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func tapRow(_ id: String) {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(id, maxSwipes: 8), "\(id) must be reachable")
        let button = app.buttons[id].firstMatch
        (button.exists && button.isHittable ? button : element(id)).tap()
    }

    private func nativeBack() {
        let button = app.buttons["BackButton"].firstMatch
        if button.exists && button.isHittable {
            button.tap()
        } else {
            let fallback = app.navigationBars.firstMatch.buttons.firstMatch
            XCTAssertTrue(fallback.waitForExistence(timeout: 5))
            fallback.tap()
        }
    }

    private func assertDate(_ date: Date, on identifier: String, line: UInt = #line) {
        let field = element(identifier)
        XCTAssertTrue(field.waitForExistence(timeout: 8), line: line)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateStyle = .full
        XCTAssertEqual(field.label, formatter.string(from: date), line: line)
        let todayTab = app.tabBars.buttons["Today"].firstMatch
        if todayTab.exists {
            XCTAssertTrue(todayTab.isSelected, line: line)
        }
    }

    private func assertReadiness(_ score: String, line: UInt = #line) {
        let label = element("today-brief-plan-readiness").label
        // LabeledContent can expose the title and score on the same accessibility element.
        XCTAssertEqual(label.components(separatedBy: ", ").last, score, line: line)
    }

    private func capture(_ name: String) {
        if VisualAudit.isEnabled {
            VisualAudit.capture(name)
        } else {
            addScreenshotAttachment(named: name)
        }
    }

    func testMeasuredBriefOpensSourcesAndActualPlanInToday() {
        let today = Date.now
        let evidence = "today-brief-evidence-link"
        XCTAssertTrue(element(evidence).waitForExistence(timeout: 12))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(evidence, maxSwipes: 8))
        let expected = "Sleep was 38 min shorter than your recent average."
        XCTAssertEqual(element("today-brief-sleep-interpretation").label, expected)
        capture("T03-today-brief-measured")
        tapRow(evidence)

        assertDate(today, on: "today-brief-evidence-date")
        XCTAssertTrue(element("today-brief-sleep-average").label.contains("7h 20min"))
        capture("T22-today-brief-evidence")
        tapRow("today-brief-source-hrv")
        XCTAssertTrue(element("vital-source-sources").waitForExistence(timeout: 8))
        let adopted = element("vital-source-adopted")
        XCTAssertTrue(adopted.staticTexts["vital-source-record-source"].label.contains("Apple Watch"))
        XCTAssertTrue(adopted.staticTexts["vital-source-record-time"].exists)
        capture("T22-today-brief-hrv-source")
        nativeBack()

        assertDate(today, on: "today-brief-evidence-date")
        tapRow("today-brief-planned-link")
        assertDate(today, on: "today-brief-plan-date")
        assertReadiness("76")
        XCTAssertTrue(app.staticTexts["Lower-body strength"].firstMatch.exists)
        capture("T23-today-brief-plan")
        nativeBack()
        assertDate(today, on: "today-brief-evidence-date")
        nativeBack()
        XCTAssertTrue(app.buttons["dashboard-date-picker"].firstMatch.waitForExistence(timeout: 8))
    }

    func testScheduledTemplateUsesSavedNameAndPrescription() {
        var configuration = launchConfiguration
        configuration.additionalArguments.append("--ui-today-brief-template")
        launchApp(with: configuration)

        let planned = "today-brief-planned-link"
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(planned, maxSwipes: 8))
        XCTAssertTrue(element(planned).label.contains("Brief Test Strength"))
        tapRow(planned)
        assertDate(.now, on: "today-brief-plan-date")
        XCTAssertTrue(app.staticTexts["Brief Test Strength"].firstMatch.exists)
        XCTAssertTrue(app.staticTexts["Template Bench Press"].firstMatch.exists)
        XCTAssertTrue(app.staticTexts["2 sets · 8 reps"].firstMatch.exists)
        assertReadiness("76")
    }

    func testPartialTodayAndPastUseTheirOwnMeasurementsAndPlan() {
        var configuration = launchConfiguration
        configuration.additionalArguments.append("--ui-today-brief-no-plan")
        configuration.additionalEnvironment["DUNE_UI_VITAL_SOURCE"] = "today-brief-partial"
        launchApp(with: configuration)

        let missing = "today-brief-hrv-missing"
        XCTAssertTrue(element(missing).waitForExistence(timeout: 12))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(missing, maxSwipes: 8))
        XCTAssertTrue(element("today-brief-sleep").exists)
        XCTAssertTrue(element("today-brief-no-plan").exists)
        XCTAssertFalse(element("today-brief-planned-link").exists)
        capture("T03-today-brief-partial-empty-plan")
        tapRow("today-brief-evidence-link")
        XCTAssertTrue(element("today-brief-source-missing-hrv").waitForExistence(timeout: 8))
        capture("T22-today-brief-partial")
        nativeBack()

        let now = Date()
        let calendar = Calendar.current
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now)!
        let picker = app.buttons["dashboard-date-picker"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 8))
        picker.tap()
        if !calendar.isDate(yesterday, equalTo: now, toGranularity: .month) {
            app.buttons["today-date-previous-month"].firstMatch.tap()
        }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let dayButton = app.buttons["today-date-day-\(formatter.string(from: yesterday))"].firstMatch
        XCTAssertTrue(dayButton.waitForExistence(timeout: 8))
        dayButton.tap()
        app.buttons["today-date-apply"].firstMatch.tap()
        formatter.setLocalizedDateFormatFromTemplate("yMMMd")
        let dateTitle = formatter.string(from: yesterday)
        XCTAssertTrue(picker.waitForExistence(timeout: 8))
        XCTAssertEqual(picker.value as? String, dateTitle)

        let evidence = "today-brief-evidence-link"
        XCTAssertTrue(element(evidence).waitForExistence(timeout: 12))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(evidence, maxSwipes: 8))
        XCTAssertFalse(element(missing).exists)
        let sleep = element("today-date-sleep")
        XCTAssertFalse(element("today-brief-sleep").exists)
        let sleepLabels = [sleep.label] + sleep.staticTexts.allElementsBoundByIndex.map(\.label)
        XCTAssertTrue(sleepLabels.contains { $0.contains("7h 20min") })
        capture("T21-today-brief-history")
        tapRow(evidence)
        assertDate(yesterday, on: "today-brief-evidence-date")
        let sleepSource = element("today-brief-source-sleep")
        XCTAssertEqual(sleepSource.value as? String, "7h 20min")
        capture("T22-today-brief-history")
        tapRow("today-brief-source-sleep")
        XCTAssertTrue(element("vital-source-adopted").waitForExistence(timeout: 8))
        nativeBack()
        assertDate(yesterday, on: "today-brief-evidence-date")
        tapRow("today-brief-planned-link")
        assertDate(yesterday, on: "today-brief-plan-date")
        assertReadiness("41")
        XCTAssertTrue(app.staticTexts["Upper-body strength"].firstMatch.exists)
        XCTAssertFalse(app.staticTexts["Lower-body strength"].firstMatch.exists)
        capture("T23-today-brief-historical-plan")
        nativeBack()
        assertDate(yesterday, on: "today-brief-evidence-date")
        nativeBack()
        XCTAssertTrue(picker.waitForExistence(timeout: 8))
        XCTAssertEqual(picker.value as? String, dateTitle)
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("today-date-return", maxSwipes: 8, direction: .down))
        app.buttons["today-date-return"].firstMatch.tap()
        let restored = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Today"), object: picker)
        XCTAssertEqual(XCTWaiter.wait(for: [restored], timeout: 8), .completed)
    }
}
