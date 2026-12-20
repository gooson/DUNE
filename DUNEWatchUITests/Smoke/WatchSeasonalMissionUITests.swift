import XCTest

@MainActor
final class WatchSeasonalMissionUITests: WatchUITestBaseCase {
    override var additionalLaunchArguments: [String] { ["--ui-watch-seasonal-mission"] }

    func testSeasonalMissionCardShowsProgressAndWorkoutAction() {
        let title = app.staticTexts["watch-seasonal-title"].firstMatch
        let home = app.scrollViews["watch-home-root"].firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 5))
        // A full swipe can cross several Watch carousel pages even at slow velocity.
        let lower = home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.82))
        let upper = home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.28))
        for _ in 0..<5 where !title.isHittable {
            lower.press(forDuration: 0.1, thenDragTo: upper, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        for _ in 0..<5 where !title.isHittable {
            upper.press(forDuration: 0.1, thenDragTo: lower, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertTrue(title.isHittable)
        XCTAssertTrue(app.descendants(matching: .any)["watch-seasonal-progress"].firstMatch.exists)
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
