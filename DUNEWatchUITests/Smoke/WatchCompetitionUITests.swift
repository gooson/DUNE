import XCTest

@MainActor
final class WatchCompetitionUITests: WatchUITestBaseCase {
    override var additionalLaunchArguments: [String] { ["--ui-watch-competition"] }

    func testWeeklyRankCardInWorkoutHome() {
        let home = app.scrollViews["watch-home-root"].firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 8))
        let card = app.descendants(matching: .any)["watch-competition-summary"].firstMatch
        let score = app.staticTexts["watch-competition-score"].firstMatch
        let rank = app.staticTexts["watch-competition-rank"].firstMatch
        let lower = home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.78))
        let upper = home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        func summaryIsVisible() -> Bool {
            score.exists && score.isHittable && rank.exists && rank.isHittable
        }
        // The carousel can skip an entire card on a full swipe. Reveal it with a held drag.
        for (start, end) in [(lower, upper), (upper, lower)] {
            for _ in 0..<6 where !summaryIsVisible() {
                start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
            }
            if summaryIsVisible() { break }
        }
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(score.isHittable)
        XCTAssertTrue(score.label.contains("420"))
        XCTAssertTrue(rank.waitForExistence(timeout: 5))
        XCTAssertTrue(rank.isHittable)
        XCTAssertTrue(rank.label.contains("128"))
        addScreenshotAttachment(named: "watch-competition-weekly-rank")
    }
}
