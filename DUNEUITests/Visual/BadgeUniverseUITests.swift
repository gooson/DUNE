@preconcurrency import XCTest

/// Production routes with an isolated, completed-record badge fixture.
@MainActor
final class BadgeUniverseUITests: ActivityExerciseSeededUITestBaseCase {
    override var initialTabSelectionArgument: String? { "life" }
    override var additionalLaunchArguments: [String] {
        ["--ui-test-badge-universe", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
         "-morningBriefingDisabled", "YES"]
    }

    private func item(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func tap(_ id: String, maxSwipes: Int = 22) {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(id, maxSwipes: maxSwipes), id)
        let target = item(id)
        XCTAssertTrue(target.isHittable, id)
        target.tap()
    }

    private func back() {
        let native = app.navigationBars.buttons.firstMatch
        let button = native.exists && native.isHittable ? native : app.buttons["BackButton"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
    }

    private func openCollection(from entry: String) {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(entry, maxSwipes: 25), entry)
        tap(entry, maxSwipes: 25)
        XCTAssertTrue(item("seasonal-mission-hub").waitForExistence(timeout: 10))
        tap("badge-collection-scope-universe")
        XCTAssertTrue(item("badge-universe-collection").waitForExistence(timeout: 10))
    }

    private func search(_ series: String) {
        let field = app.textFields["badge-universe-search"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(series)
        XCTAssertTrue(item("badge-universe-series-\(series)").waitForExistence(timeout: 10), series)
        // Dismiss the keyboard before opening a card on compact devices.
        field.typeText("\n")
        tap("badge-universe-series-\(series)")
        XCTAssertTrue(item("badge-universe-series").waitForExistence(timeout: 8))
    }

    private func openTier(_ id: String) {
        tap("badge-universe-tier-\(id)")
        XCTAssertTrue(item("badge-universe-detail-\(id)").waitForExistence(timeout: 8), id)
    }

    private func assertRecord(first: String, best: String) {
        XCTAssertTrue(item("badge-universe-first-date").waitForExistence(timeout: 8))
        XCTAssertTrue(item("badge-universe-first-value").exists)
        XCTAssertTrue(item("badge-universe-first-value").label.contains(first),
                      "First earned value: \(first)")
        XCTAssertTrue(item("badge-universe-best-value").exists)
        XCTAssertTrue(item("badge-universe-best-value").label.contains(best),
                      "Current best: \(best)")
        XCTAssertTrue(item("badge-universe-best-date").exists)
        XCTAssertNotEqual(item("badge-universe-first-date").label, item("badge-universe-best-date").label)
    }

    func testLifeRunningFirstAndCurrentRecordAndLockedTier() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        search("sport.running.distance")
        openTier("sport.running.distance.15")
        assertRecord(first: "15.24", best: "17.32")
        addScreenshotAttachment(named: "badge-universe-running-15-detail")
        back()
        openTier("sport.running.distance.20")
        XCTAssertTrue(app.staticTexts["Not earned yet"].waitForExistence(timeout: 5))
        XCTAssertFalse(item("badge-universe-share").exists)
        addScreenshotAttachment(named: "badge-universe-running-20-locked")
    }

    func testStairAndBenchEvidence() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        search("sport.stairClimbing.floors")
        openTier("sport.stairClimbing.floors.100")
        assertRecord(first: "108", best: "118")
        addScreenshotAttachment(named: "badge-universe-stair-100-detail")
        launchApp()
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        search("exercise.barbell-bench-press.load-reps.5")
        openTier("exercise.barbell-bench-press.load-reps.5.80")
        XCTAssertTrue(item("badge-universe-first-date").waitForExistence(timeout: 8))
        XCTAssertTrue(item("badge-universe-first-value").label.contains("80"))
        addScreenshotAttachment(named: "badge-universe-bench-same-set")
    }

    func testSleepAndDailyScoresWithPrivateShare() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        search("sleep.score")
        openTier("sleep.score.80")
        XCTAssertTrue(item("badge-universe-first-date").waitForExistence(timeout: 8))
        XCTAssertTrue(item("badge-universe-share").exists)
        let values = app.switches["badge-universe-share-values"].firstMatch
        XCTAssertTrue(values.exists)
        XCTAssertEqual(values.value as? String, "0", "Values default to private")
        tap("badge-universe-share")
        XCTAssertTrue(item("share-image-preview").waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["share-image-close"].exists)
        app.buttons["share-image-close"].tap()
        XCTAssertTrue(item("share-image-sheet").waitForNonExistence(timeout: 5))
    }

    func testConditionReadinessAndWellnessRecords() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        for (series, tier, value) in [
            ("condition.score", "condition.score.80", "84"),
            ("readiness.score", "readiness.score.80", "91"),
            ("wellness.score", "wellness.score.80", "90")
        ] {
            search(series)
            openTier(tier)
            XCTAssertTrue(item("badge-universe-first-date").waitForExistence(timeout: 8), tier)
            XCTAssertTrue(item("badge-universe-first-value").label.contains(value), tier)
            XCTAssertTrue(item("badge-universe-share").exists, tier)
            addScreenshotAttachment(named: "badge-universe-\(series)-detail")
            if series != "wellness.score" {
                launchApp()
                navigateToLife()
                openCollection(from: "life-seasonal-missions")
            }
        }
    }

    func testShareFeedStoryThemeDateAndValues() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        search("sport.running.distance")
        openTier("sport.running.distance.15")
        let values = app.switches["badge-universe-share-values"].firstMatch
        XCTAssertEqual(values.value as? String, "0")
        values.tap()
        XCTAssertEqual(values.value as? String, "1")
        tap("badge-universe-share")
        XCTAssertTrue(item("share-image-preview").waitForExistence(timeout: 15))
        XCTAssertTrue(item("share-image-format").exists)
        XCTAssertTrue(item("share-image-theme").exists)
        XCTAssertTrue(item("share-image-date").exists)
        XCTAssertTrue(item("share-image-send").exists)
        addScreenshotAttachment(named: "badge-universe-share-feed")
        tapSegment(in: "share-image-format", index: 1)
        XCTAssertTrue(item("share-image-preview").waitForExistence(timeout: 15))
        addScreenshotAttachment(named: "badge-universe-share-story")
        app.switches["share-image-date"].tap()
        XCTAssertTrue(item("share-image-preview").waitForExistence(timeout: 15))
        tap("share-image-theme")
        XCTAssertTrue(app.staticTexts.firstMatch.waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "badge-universe-share-theme-options")
    }

    func testAnnualEditionAndReadBackAfterRevisit() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        let year = item("badge-universe-year")
        XCTAssertTrue(year.waitForExistence(timeout: 8))
        year.tap()
        XCTAssertTrue(app.buttons["2025"].waitForExistence(timeout: 5))
        app.buttons["2025"].tap()
        search("annual.workouts")
        openTier("annual.workouts.25")
        XCTAssertTrue(item("badge-universe-first-date").waitForExistence(timeout: 8))
        addScreenshotAttachment(named: "badge-universe-annual-2025")
        back()
        back()
        back()
        openCollection(from: "life-seasonal-missions")
        search("sport.running.distance")
        openTier("sport.running.distance.15")
        assertRecord(first: "15.24", best: "17.32")
    }

    func testWellnessProductionEntrance() {
        navigateToWellness()
        openCollection(from: "wellness-badge-universe-entry")
        XCTAssertTrue(item("badge-universe-search").exists)
        addScreenshotAttachment(named: "badge-universe-wellness-entry")
    }

    func testTodayAndActivityProductionEntrances() {
        navigateToDashboard()
        openCollection(from: "today-seasonal-missions")
        XCTAssertTrue(item("badge-universe-search").exists)
        back()
        navigateToActivity()
        openCollection(from: "activity-seasonal-missions")
        XCTAssertTrue(item("badge-universe-search").exists)
        addScreenshotAttachment(named: "badge-universe-activity-entry")
    }
}
