import XCTest

@MainActor
final class WatchCompetitionUITests: WatchUITestBaseCase {
    override var additionalLaunchArguments: [String] { ["--ui-watch-competition"] }

    func testWeeklyRankCardInWorkoutHome() {
        let home = app.scrollViews["watch-home-root"].firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 8))
        let card = app.descendants(matching: .any)["watch-competition-summary"].firstMatch
        let score = app.staticTexts["watch-competition-score"].firstMatch
        for _ in 0..<5 where !score.isHittable {
            home.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(score.isHittable)
        XCTAssertTrue(score.label.contains("420"))
        let rank = app.staticTexts["watch-competition-rank"].firstMatch
        XCTAssertTrue(rank.waitForExistence(timeout: 5))
        XCTAssertTrue(rank.label.contains("128"))
        addScreenshotAttachment(named: "watch-competition-weekly-rank")
    }
}
