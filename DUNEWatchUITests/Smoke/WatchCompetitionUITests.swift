import XCTest

@MainActor
final class WatchCompetitionUITests: WatchUITestBaseCase {
    override var additionalLaunchArguments: [String] { ["--ui-watch-competition", "--ui-watch-recent-card"] }

    func testWeeklyRankCardReachableWithSwipe() {
        let home = app.scrollViews["watch-home-root"].firstMatch
        let start = app.buttons["watch-home-start-recent-ui-test-squat"].firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 8))
        XCTAssertTrue(start.wait(for: \.isHittable, toEqual: true, timeout: 5))

        home.swipeUp()
        assertLeagueVisible(in: home)
        addScreenshotAttachment(named: "watch-competition-weekly-rank-swipe")
        swipeDownInsideLeague(in: home, velocity: .default)
        XCTAssertTrue(start.wait(for: \.isHittable, toEqual: true, timeout: 5))

        home.swipeUp(velocity: .fast)
        assertLeagueVisible(in: home)
        swipeDownInsideLeague(in: home, velocity: .fast)
        XCTAssertTrue(start.wait(for: \.isHittable, toEqual: true, timeout: 5))
        addScreenshotAttachment(named: "watch-competition-weekly-rank-swipe-return")
        start.tap()
        XCTAssertNotNil(waitForAny([
            WatchAXID.sessionPagingRoot,
            WatchAXID.setInputScreen,
            WatchAXID.sessionMetricsScreen,
            WatchAXID.sessionMetricsCompleteSetButton
        ], timeout: 8))
    }

    private func swipeDownInsideLeague(in home: XCUIElement, velocity: XCUIGestureVelocity) {
        // The automatic swipe starts at y=24 on this simulator, inside the
        // system navigation bar. Start on the visible scroll content instead.
        let start = home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.36))
        let end = home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9))
        start.press(forDuration: 0.01, thenDragTo: end, withVelocity: velocity, thenHoldForDuration: 0)
    }

    func testWeeklyRankCardReachableWithDigitalCrown() {
        let home = app.scrollViews["watch-home-root"].firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 8))
        let score = app.staticTexts["watch-competition-score"].firstMatch
        let rank = app.staticTexts["watch-competition-rank"].firstMatch
        let start = app.buttons["watch-home-start-recent-ui-test-squat"].firstMatch
        XCTAssertTrue(start.wait(for: \.isHittable, toEqual: true, timeout: 5), "The first workout should retain its direct Start control")
        // Rotate the actual Watch crown to bring the read-only page into view.
        for _ in 0..<8 where !score.isHittable || !rank.isHittable {
            let above = score.exists && score.frame.midY < home.frame.minY
            XCUIDevice.shared.rotateDigitalCrown(delta: above ? -0.35 : 0.35)
        }
        assertLeagueVisible(in: home)
        addScreenshotAttachment(named: "watch-competition-weekly-rank")
        for _ in 0..<8 where !start.isHittable {
            XCUIDevice.shared.rotateDigitalCrown(delta: -0.35)
        }
        XCTAssertTrue(start.wait(for: \.isHittable, toEqual: true, timeout: 5), "Returning from the league should restore the direct workout Start control")
    }

    private func assertLeagueVisible(in home: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let card = app.descendants(matching: .any)["watch-competition-summary"].firstMatch
        let score = app.staticTexts["watch-competition-score"].firstMatch
        let rank = app.staticTexts["watch-competition-rank"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(home.frame.contains(card.frame), "The complete league content should be visible", file: file, line: line)
        XCTAssertTrue(score.wait(for: \.isHittable, toEqual: true, timeout: 5), file: file, line: line)
        XCTAssertTrue(home.frame.contains(CGPoint(x: score.frame.midX, y: score.frame.midY)), file: file, line: line)
        XCTAssertTrue(score.label.contains("420"), file: file, line: line)
        XCTAssertTrue(rank.wait(for: \.isHittable, toEqual: true, timeout: 5), file: file, line: line)
        XCTAssertTrue(home.frame.contains(CGPoint(x: rank.frame.midX, y: rank.frame.midY)), file: file, line: line)
        XCTAssertTrue(rank.label.contains("128"), file: file, line: line)
    }
}
