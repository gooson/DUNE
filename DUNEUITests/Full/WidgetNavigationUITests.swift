@preconcurrency import XCTest

@MainActor
final class WidgetNavigationUITests: UITestBaseCase {
    override var shouldSeedMockData: Bool { true }
    override var uiScenario: LaunchScenario? { .activityExerciseSeeded }
    override var additionalLaunchArguments: [String] {
        ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    func testWidgetLinksOpenTodayScoresAndTodaysPlan() throws {
        open("dune://widget/plan", screen: "weekly-workout-plan", screenshot: "widget-link-plan-today")
        let today = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: Date())
        let day = app.buttons["weekly-plan-day-\(today.year!)-\(today.month!)-\(today.day!)"].firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 5) && day.isSelected, "The plan link must select today")
        XCTAssertFalse(app.descendants(matching: .any)["workout-session-screen"].firstMatch.exists,
                       "Opening a plan must not start a session")

        open("dune://widget/score/condition?period=week", screen: "condition-score-detail-screen",
             screenshot: "widget-link-condition-week")
        assertWeekSelected(in: "condition-period-picker")

        open("dune://widget/score/readiness?period=week", screen: "activity-training-readiness-detail-screen",
             screenshot: "")
        assertWeekSelected(in: "training-readiness-period-picker")
        XCTAssertTrue(app.descendants(matching: .any)["training-readiness-detail-hero"].firstMatch.exists)
        addWidgetCapture(named: "widget-link-readiness-week")

        open("dune://widget/score/wellness?period=week", screen: "wellness-score-detail-screen",
             screenshot: "widget-link-wellness-week")

        open("dune://widget/today", screen: "dashboard-root-scroll", screenshot: "widget-link-today")
    }

    func testRepeatedWidgetLinksReturnToRequestedDestination() {
        open("dune://widget/score/condition?period=week", screen: "condition-score-detail-screen",
             screenshot: "widget-link-condition-first")
        open("dune://widget/today", screen: "dashboard-root-scroll", screenshot: "widget-link-today-between")
        open("dune://widget/score/condition?period=week", screen: "condition-score-detail-screen",
             screenshot: "widget-link-condition-repeated")
    }

    private func open(_ route: String, screen: String, screenshot: String) {
        // XCTest opens the installed app through LaunchServices with the same URL
        // delivered by a WidgetKit tap; it does not interact with Mac foreground UI.
        let url = URL(string: route)!
        app.open(url)
        XCTAssertTrue(app.descendants(matching: .any)[screen].firstMatch.waitForExistence(timeout: 30),
                      "\(route) should open \(screen)")
        if !screenshot.isEmpty { addWidgetCapture(named: screenshot) }
    }

    private func assertWeekSelected(in pickerID: String) {
        let week = app.segmentedControls[pickerID].buttons["W"].firstMatch
        XCTAssertTrue(week.waitForExistence(timeout: 30), "The weekly period control must load")
        let selected = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "selected == true"), object: week
        )
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 10), .completed)
    }
}

@MainActor
final class WidgetPrepareNavigationUITests: UITestBaseCase {
    override var shouldSeedMockData: Bool { true }
    override var uiScenario: LaunchScenario? { .activityExerciseSeeded }
    override var additionalLaunchArguments: [String] {
        ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    func testScheduledTemplatePreparesAndStaleLinksReturnToPlan() {
        let templateID = "22222222-2222-4222-8222-222222222222"
        app.open(URL(string: "dune://widget/plan")!)
        let plan = app.descendants(matching: .any)["weekly-workout-plan"].firstMatch
        XCTAssertTrue(plan.waitForExistence(timeout: 30))

        let templateList = app.scrollViews["weekly-plan-template-list"].firstMatch
        let assign = app.buttons["weekly-plan-template-\(templateID)"].firstMatch
        for _ in 0..<8 where !(assign.exists && assign.isHittable) {
            templateList.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(assign.waitForExistence(timeout: 5) && assign.isHittable)
        assign.tap()
        XCTAssertTrue(app.buttons["weekly-plan-selected-template"].firstMatch.waitForExistence(timeout: 5))

        let parts = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        let today = "\(parts.year!)-\(parts.month!)-\(parts.day!)"
        let prepareURL = URL(string: "dune://widget/prepare/\(templateID)?day=\(today)")!
        app.open(prepareURL)
        XCTAssertTrue(app.descendants(matching: .any)["widget-workout-preparation"].firstMatch.waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts["Codex Strength Starter"].firstMatch.exists)
        XCTAssertTrue(app.staticTexts["Bench Press"].firstMatch.exists)
        XCTAssertTrue(app.buttons["widget-workout-start"].firstMatch.exists)
        XCTAssertFalse(app.descendants(matching: .any)["workout-session-screen"].firstMatch.exists)
        addWidgetCapture(named: "widget-prepare-scheduled-template")

        let tomorrowDate = Calendar.current.date(byAdding: .day, value: 1, to: Date())!
        let tomorrowParts = Calendar.current.dateComponents([.year, .month, .day], from: tomorrowDate)
        let tomorrow = "\(tomorrowParts.year!)-\(tomorrowParts.month!)-\(tomorrowParts.day!)"
        app.open(URL(string: "dune://widget/prepare/\(templateID)?day=\(tomorrow)")!)
        XCTAssertTrue(plan.waitForExistence(timeout: 30), "A different day must return to the weekly plan")
        addWidgetCapture(named: "widget-prepare-date-mismatch-fallback")

        let remove = app.buttons["weekly-plan-remove"].firstMatch
        for _ in 0..<8 where !(remove.exists && remove.isHittable) {
            app.scrollViews["weekly-plan-template-list"].firstMatch.swipeDown(velocity: .slow)
        }
        XCTAssertTrue(remove.waitForExistence(timeout: 5) && remove.isHittable)
        remove.tap()

        app.open(prepareURL)
        XCTAssertTrue(plan.waitForExistence(timeout: 30), "Removed assignment must return to the weekly plan")
        XCTAssertFalse(app.descendants(matching: .any)["widget-workout-preparation"].firstMatch.exists)
        addWidgetCapture(named: "widget-prepare-stale-fallback")
    }
}


private extension UITestBaseCase {
    func addWidgetCapture(named name: String) {
        addScreenshotAttachment(named: name)
        VisualAudit.capture(name)
    }
}
