@preconcurrency import XCTest

@MainActor
final class SeasonalMissionUITests: SeededUITestBaseCase {
    override var initialTabSelectionArgument: String? { "life" }
    override var additionalLaunchArguments: [String] {
        ["--ui-seasonal-missions", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
         "-morningBriefingDisabled", "YES"]
    }

    private func item(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func tapVisible(_ id: String, maxSwipes: Int = 14) {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(id, maxSwipes: maxSwipes), id)
        let target = item(id)
        XCTAssertTrue(target.isHittable, id)
        target.tap()
    }

    private func tapBack() {
        let native = app.navigationBars.buttons.firstMatch
        // Folded Duo exposes the same system Back button in its side toolbar.
        let back = native.exists && native.isHittable ? native : app.buttons["BackButton"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertTrue(back.isHittable)
        back.tap()
    }

    private func openHub(from entry: String) {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(entry, maxSwipes: 25), entry)
        let scroll = switch entry {
        case "today-seasonal-missions": app.scrollViews["dashboard-root-scroll"].firstMatch
        case "activity-seasonal-missions": app.scrollViews["activity-root-scroll"].firstMatch
        default: app.scrollViews.firstMatch
        }
        XCTAssertTrue(app.revealFullyVisible(entry, in: scroll), "Expose entire entry card before tapping")
        addScreenshotAttachment(named: "seasonal-entry-\(entry)")
        tapVisible(entry, maxSwipes: 25)
        XCTAssertTrue(item("badge-collection-scope-seasonal").waitForExistence(timeout: 10))
        tapVisible("badge-collection-scope-seasonal")
        XCTAssertTrue(item("seasonal-mission-hub").waitForExistence(timeout: 10))
        XCTAssertTrue(item("seasonal-year-picker").exists)
    }

    func testWorldEarnedBadgeDetailAndReveal() {
        navigateToLife()
        XCTAssertTrue(item("seasonal-mission-entry").waitForExistence(timeout: 10))
        openHub(from: "life-seasonal-missions")
        XCTAssertTrue(item("seasonal-scope-world").isSelected)
        addScreenshotAttachment(named: "seasonal-world-collection-2027")

        tapVisible("seasonal-filter-earned")
        let badge = item("seasonal-badge-running-day")
        XCTAssertTrue(badge.waitForExistence(timeout: 8))
        addScreenshotAttachment(named: "seasonal-world-earned-2027")
        tapVisible("seasonal-badge-running-day")
        XCTAssertTrue(item("seasonal-mission-detail").waitForExistence(timeout: 8))
        XCTAssertTrue(item("seasonal-detail-status").label.contains("Earned"))
        XCTAssertTrue(item("seasonal-mission-period").exists)
        XCTAssertTrue(item("seasonal-mission-progress").exists)
        XCTAssertTrue(item("seasonal-award-snapshot").exists)
        addScreenshotAttachment(named: "seasonal-running-day-earned-detail")

        tapVisible("seasonal-reveal-badge")
        XCTAssertTrue(item("seasonal-award-reveal").waitForExistence(timeout: 8))
        addScreenshotAttachment(named: "seasonal-running-day-award-reveal")
        tapVisible("seasonal-award-done")
        XCTAssertTrue(item("seasonal-mission-detail").waitForExistence(timeout: 5))
    }

    func testCountrySearchInterestAndBadgeStatus() {
        navigateToLife()
        openHub(from: "life-seasonal-missions")
        tapVisible("seasonal-scope-countries")
        let search = app.textFields["seasonal-region-search"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Korea")
        XCTAssertTrue(item("seasonal-region-KR").waitForExistence(timeout: 8))
        addScreenshotAttachment(named: "seasonal-country-search-korea")
        search.typeText("\n")
        tapVisible("seasonal-region-KR")
        XCTAssertTrue(item("seasonal-country-collection").waitForExistence(timeout: 8))
        XCTAssertTrue(item("seasonal-country-year").exists)
        XCTAssertTrue(item("seasonal-filter-all").exists)
        XCTAssertTrue(item("seasonal-badge-kr-newyear").waitForExistence(timeout: 8))
        addScreenshotAttachment(named: "seasonal-country-kr-collection")
        tapVisible("seasonal-country-interest")
        XCTAssertTrue(item("seasonal-country-interest").label.contains("Interested"))
        addScreenshotAttachment(named: "seasonal-country-kr-interested")
        tapVisible("seasonal-badge-kr-newyear")
        XCTAssertTrue(item("seasonal-mission-detail").waitForExistence(timeout: 8))
        XCTAssertTrue(item("seasonal-detail-status").exists)
        XCTAssertTrue(item("seasonal-mission-period").exists)
        addScreenshotAttachment(named: "seasonal-country-kr-badge-detail")
        tapBack()
        XCTAssertTrue(item("seasonal-country-collection").waitForExistence(timeout: 5))
        tapBack()
        XCTAssertTrue(item("seasonal-region-KR").waitForExistence(timeout: 5))
        tapVisible("seasonal-interest-filter")
        XCTAssertTrue(item("seasonal-region-KR").waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "seasonal-country-interests-filtered")
    }

    func testYearSelectionKeepsEarned2027Collection() {
        navigateToLife()
        openHub(from: "life-seasonal-missions")
        tapVisible("seasonal-year-picker")
        let nextYear = app.buttons["2028"].firstMatch
        XCTAssertTrue(nextYear.waitForExistence(timeout: 5))
        nextYear.tap()
        XCTAssertTrue(item("seasonal-badge-running-day").waitForExistence(timeout: 8))
        addScreenshotAttachment(named: "seasonal-world-collection-2028")
        tapVisible("seasonal-badge-running-day")
        XCTAssertTrue(item("seasonal-mission-detail").waitForExistence(timeout: 8))
        XCTAssertTrue(item("seasonal-detail-status").label.contains("Upcoming"))
        addScreenshotAttachment(named: "seasonal-running-day-2028-detail")
        tapBack()
        XCTAssertTrue(item("seasonal-mission-hub").waitForExistence(timeout: 8))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("seasonal-filter-earned", direction: .down))
        tapVisible("seasonal-filter-earned")
        XCTAssertFalse(item("seasonal-badge-running-day").exists)
        tapVisible("seasonal-year-picker")
        let awardYear = app.buttons["2027"].firstMatch
        XCTAssertTrue(awardYear.waitForExistence(timeout: 5))
        awardYear.tap()
        XCTAssertTrue(item("seasonal-badge-running-day").waitForExistence(timeout: 8))
        addScreenshotAttachment(named: "seasonal-world-earned-2027-restored")
    }

    func testTodayAndActivityEntryRoutes() {
        navigateToDashboard()
        openHub(from: "today-seasonal-missions")
        addScreenshotAttachment(named: "seasonal-today-hub")
        var configuration = launchConfiguration
        configuration.initialTabSelectionArgument = "train"
        launchApp(with: configuration)
        navigateToActivity()
        openHub(from: "activity-seasonal-missions")
        addScreenshotAttachment(named: "seasonal-activity-hub")
    }
}
