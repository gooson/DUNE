import XCTest

@MainActor
final class WatchSeasonalMissionUITests: WatchUITestBaseCase {
    override var additionalLaunchArguments: [String] { ["--ui-watch-seasonal-mission"] }

    func testSeasonalMissionCardShowsProgressAndWorkoutAction() {
        let card = app.descendants(matching: .any)["watch-seasonal-mission"].firstMatch
        for _ in 0..<6 where !card.isHittable { app.swipeUp() }
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(card.isHittable)
        XCTAssertTrue(app.staticTexts["watch-seasonal-title"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.progressIndicators["watch-seasonal-progress"].firstMatch.exists)
        let start = app.buttons["watch-seasonal-start"].firstMatch
        let choose = app.buttons["watch-seasonal-choose"].firstMatch
        XCTAssertTrue(start.exists || choose.exists)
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
