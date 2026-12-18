import XCTest

@MainActor
final class WatchCelebrationUITests: WatchUITestBaseCase {
    override var shouldSeedMockData: Bool { false }

    override var additionalLaunchArguments: [String] {
        ["--ui-watch-celebration=goals", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
    }

    func testAllCelebrationKindsShowTheirMetric() {
        for kind in ["goals", "steps", "water", "personalRecord", "milestone", "badge", "level"] {
            launchFixture(kind)
            let reveal = app.scrollViews["watch.celebration.reveal"].firstMatch
            XCTAssertTrue(reveal.waitForExistence(timeout: 10), kind)
            XCTAssertTrue(app.descendants(matching: .any)["watch.celebration.metric.0"].firstMatch
                .waitForExistence(timeout: 5), kind)
            addScreenshotAttachment(named: "watch-celebration-\(kind)-ko")
        }
    }

    func testGoalsSecondMetricAndReplayAndDismiss() {
        let reveal = app.scrollViews["watch.celebration.reveal"].firstMatch
        XCTAssertTrue(reveal.waitForExistence(timeout: 10))
        let secondMetric = app.descendants(matching: .any)["watch.celebration.metric.1"].firstMatch
        XCTAssertTrue(secondMetric.waitForExistence(timeout: 5))
        for _ in 0..<5 where !secondMetric.isHittable { reveal.swipeUp() }
        XCTAssertTrue(secondMetric.isHittable, "The second metric must be reachable by scrolling")
        addScreenshotAttachment(named: "watch-celebration-goals-second-metric-ko")

        let replay = app.buttons["watch.celebration.replay"].firstMatch
        for _ in 0..<5 where !replay.isHittable { reveal.swipeDown() }
        XCTAssertTrue(replay.isHittable)
        replay.tap()
        XCTAssertTrue(secondMetric.exists, "Replay must retain the metric content")
        addScreenshotAttachment(named: "watch-celebration-goals-replayed-ko")

        let dismiss = app.buttons["watch.celebration.dismiss"].firstMatch
        for _ in 0..<5 where !dismiss.isHittable { reveal.swipeUp() }
        XCTAssertTrue(dismiss.isHittable)
        dismiss.tap()
        XCTAssertTrue(reveal.waitForNonExistence(timeout: 5))
    }

    func testNotificationContentAndInvalidPayloadFallback() {
        launchFixture("water", alert: true)
        let alert = app.descendants(matching: .any)["watch.celebration.alert"].firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["watch.celebration.metric.0"].firstMatch.exists)
        XCTAssertFalse(app.descendants(matching: .any)["watch.celebration.alert.fallback"].firstMatch.exists)
        addScreenshotAttachment(named: "watch-celebration-alert-water-ko")

        var configuration = launchConfiguration
        configuration.additionalArguments = ["--ui-watch-celebration-alert-fallback",
                                             "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        launchApp(with: configuration)
        XCTAssertTrue(app.descendants(matching: .any)["watch.celebration.alert.fallback"].firstMatch
            .waitForExistence(timeout: 10))
        XCTAssertFalse(app.descendants(matching: .any)["watch.celebration.metric.0"].firstMatch.exists)
        addScreenshotAttachment(named: "watch-celebration-alert-fallback-ko")
    }

    private func launchFixture(_ kind: String, alert: Bool = false) {
        var configuration = launchConfiguration
        let argument = alert ? "--ui-watch-celebration-alert=" : "--ui-watch-celebration="
        configuration.additionalArguments = ["\(argument)\(kind)",
                                             "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        launchApp(with: configuration)
    }
}
