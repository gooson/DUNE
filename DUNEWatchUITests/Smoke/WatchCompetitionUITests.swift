import XCTest

@MainActor
final class WatchCompetitionUITests: WatchUITestBaseCase {
    override var additionalLaunchArguments: [String] { ["--ui-watch-competition", "--ui-watch-recent-card"] }

    func testWeeklyRankCardReachableWithDigitalCrown() {
        let home = app.scrollViews["watch-home-root"].firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 8))
        let card = app.descendants(matching: .any)["watch-competition-summary"].firstMatch
        let score = app.staticTexts["watch-competition-score"].firstMatch
        let rank = app.staticTexts["watch-competition-rank"].firstMatch
        let start = app.buttons["watch-home-start-recent-ui-test-squat"].firstMatch
        XCTAssertTrue(start.wait(for: \.isHittable, toEqual: true, timeout: 5), "The first workout should retain its direct Start control")
        // Rotate the actual Watch crown to bring the read-only page into view.
        // A touch swipe on this carousel can travel several pages.
        for _ in 0..<8 where !score.isHittable || !rank.isHittable {
            let above = score.exists && score.frame.midY < home.frame.minY
            XCUIDevice.shared.rotateDigitalCrown(delta: above ? -0.35 : 0.35)
        }
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(score.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertTrue(home.frame.contains(CGPoint(x: score.frame.midX, y: score.frame.midY)))
        XCTAssertTrue(score.label.contains("420"))
        XCTAssertTrue(rank.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertTrue(home.frame.contains(CGPoint(x: rank.frame.midX, y: rank.frame.midY)))
        XCTAssertTrue(rank.label.contains("128"))
        addScreenshotAttachment(named: "watch-competition-weekly-rank")
        for _ in 0..<8 where !start.isHittable {
            XCUIDevice.shared.rotateDigitalCrown(delta: -0.35)
        }
        XCTAssertTrue(start.wait(for: \.isHittable, toEqual: true, timeout: 5), "Returning from the league should restore the direct workout Start control")
    }
}
