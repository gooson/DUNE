import XCTest

@MainActor
final class WatchSeasonalMissionUITests: WatchUITestBaseCase {
    override var additionalLaunchArguments: [String] { ["--ui-watch-seasonal-mission"] }

    func testActiveSeasonalMissionIsFirstAndStartsWorkout() {
        let title = app.staticTexts["watch-seasonal-title"].firstMatch
        let home = app.scrollViews["watch-home-root"].firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 5))
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertTrue(title.isHittable)
        XCTAssertTrue(app.descendants(matching: .any)["watch-seasonal-progress"].firstMatch.exists)
        let start = app.buttons["watch-seasonal-start"].firstMatch
        let choose = app.buttons["watch-seasonal-choose"].firstMatch
        XCTAssertTrue(start.isHittable || choose.isHittable)
        addScreenshotAttachment(named: "watch-seasonal-mission-card")
        if choose.exists {
            choose.tap()
            XCTAssertTrue(app.descendants(matching: .any)[WatchAXID.quickStartScreen].firstMatch.waitForExistence(timeout: 8))
        } else {
            start.tap()
            XCTAssertNotNil(waitForAny([WatchAXID.sessionPagingRoot, WatchAXID.sessionMetricsScreen], timeout: 8))
        }
        addScreenshotAttachment(named: "watch-seasonal-mission-workout-route")
    }
}
