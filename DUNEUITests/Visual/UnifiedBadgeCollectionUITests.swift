@preconcurrency import XCTest

@MainActor
final class UnifiedBadgeCollectionUITests: ActivityExerciseSeededUITestBaseCase {
    override var additionalLaunchArguments: [String] {
        ["--ui-unified-badges", "--ui-seasonal-missions", "-AppleLanguages", "(en)",
         "-AppleLocale", "en_US", "-morningBriefingDisabled", "YES"]
    }

    private func item(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func tap(_ id: String, maxSwipes: Int = 16) {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(id, maxSwipes: maxSwipes), id)
        let target = item(id)
        XCTAssertTrue(target.isHittable, id)
        target.tap()
    }

    private func openCollection(from entry: String) {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(entry, maxSwipes: 25), entry)
        let scroll = switch entry {
        case "today-seasonal-missions": app.scrollViews["dashboard-root-scroll"].firstMatch
        case "activity-seasonal-missions": app.scrollViews["activity-root-scroll"].firstMatch
        default: app.scrollViews.firstMatch
        }
        XCTAssertTrue(app.revealFullyVisible(entry, in: scroll), entry)
        addScreenshotAttachment(named: "badge-collection-entry-\(entry)")
        tap(entry, maxSwipes: 25)
        XCTAssertTrue(item("seasonal-mission-hub").waitForExistence(timeout: 10))
        XCTAssertTrue(item("badge-collection-scope-all").isSelected)
    }

    func testLifeCollectionDefaultWorkoutFiltersAndDetail() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        XCTAssertTrue(item("badge-collection-undated").waitForExistence(timeout: 8))
        addScreenshotAttachment(named: "badge-collection-life-all")

        tap("badge-collection-scope-workout")
        XCTAssertTrue(item("badge-collection-workout-filter-all").waitForExistence(timeout: 8))
        addScreenshotAttachment(named: "badge-collection-workout-all")
        tap("badge-collection-workout-filter-earned")
        XCTAssertTrue(item("badge-collection-workout-item-badge-first-pr").waitForExistence(timeout: 8))
        addScreenshotAttachment(named: "badge-collection-workout-earned")
        tap("badge-collection-workout-item-milestone-running-distanceMeters-tier-1")
        XCTAssertTrue(item("badge-collection-workout-detail").waitForExistence(timeout: 8))
        addScreenshotAttachment(named: "badge-collection-workout-dated-detail")
        let back = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.tap()
        tap("badge-collection-workout-item-badge-first-pr")
        XCTAssertTrue(item("badge-collection-workout-detail").waitForExistence(timeout: 8))
        addScreenshotAttachment(named: "badge-collection-workout-undated-detail")
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.tap()
        tap("badge-collection-workout-filter-locked")
        XCTAssertTrue(item("badge-collection-workout-item-badge-50-prs").waitForExistence(timeout: 8))
        addScreenshotAttachment(named: "badge-collection-workout-locked")
    }

    func testTodayAndActivityCollectionRoutes() {
        navigateToDashboard()
        openCollection(from: "today-seasonal-missions")
        addScreenshotAttachment(named: "badge-collection-today-all")

        var configuration = launchConfiguration
        configuration.initialTabSelectionArgument = "train"
        launchApp(with: configuration)
        navigateToActivity()
        openCollection(from: "activity-seasonal-missions")
        addScreenshotAttachment(named: "badge-collection-activity-all")
    }

    func testLifeActiveMissionRouteOpensMissionDetail() {
        navigateToLife()
        tap("seasonal-mission-active-entry", maxSwipes: 25)
        XCTAssertTrue(item("seasonal-mission-detail").waitForExistence(timeout: 10))
        addScreenshotAttachment(named: "badge-collection-life-active-mission-detail")
    }

    func testPersonalRecordsTrophyCaseAndSeasonalYearCountry() {
        navigateToActivity()
        tap("activity-section-pr")
        XCTAssertTrue(item("activity-personal-records-detail-screen").waitForExistence(timeout: 10))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("badge-collection-personal-records-entry", maxSwipes: 25))
        addScreenshotAttachment(named: "badge-collection-personal-records-entry")
        tap("badge-collection-personal-records-entry")
        XCTAssertTrue(item("seasonal-mission-hub").waitForExistence(timeout: 10))
        XCTAssertTrue(item("badge-collection-scope-workout").isSelected)
        addScreenshotAttachment(named: "badge-collection-personal-records-workout")

        tap("badge-collection-scope-seasonal")
        XCTAssertTrue(item("seasonal-year-picker").waitForExistence(timeout: 8))
        XCTAssertTrue(item("seasonal-scope-world").isSelected)
        addScreenshotAttachment(named: "badge-collection-seasonal-world-2027")
        tap("seasonal-year-picker")
        let year = app.buttons["2028"].firstMatch
        XCTAssertTrue(year.waitForExistence(timeout: 5))
        year.tap()
        addScreenshotAttachment(named: "badge-collection-seasonal-world-2028")
        tap("seasonal-scope-countries")
        XCTAssertTrue(item("seasonal-region-search").waitForExistence(timeout: 8))
        addScreenshotAttachment(named: "badge-collection-seasonal-countries")
    }
}
