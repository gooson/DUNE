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

    func testPersonalRecordShowsPreviousAndImprovement() {
        launchFixture("personalRecord")
        let reveal = app.scrollViews["watch.celebration.reveal"].firstMatch
        XCTAssertTrue(reveal.waitForExistence(timeout: 10))
        let metric = app.descendants(matching: .any)["watch.celebration.metric.0"].firstMatch
        for _ in 0..<5 where !metric.isHittable { reveal.swipeUp() }
        XCTAssertTrue(metric.waitForExistence(timeout: 5) && metric.isHittable)
        XCTAssertTrue(metric.label.contains("11.8"), metric.label)
        XCTAssertTrue(metric.label.contains("+0.6"), metric.label)
        addScreenshotAttachment(named: "watch-celebration-personalRecord-metric-ko")
    }

    func testNotificationContentAndInvalidPayloadFallback() {
        launchFixture("water", alert: true)
        let alert = app.descendants(matching: .any)["watch.celebration.alert"].firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        XCTAssertFalse(app.descendants(matching: .any)["watch.celebration.alert.fallback"].firstMatch.exists)
        addScreenshotAttachment(named: "watch-celebration-alert-water-ko")
        let scroll = app.scrollViews["watch.celebration.alert-preview-scroll"].firstMatch
        let metric = app.descendants(matching: .any)["watch.celebration.metric.0"].firstMatch
        for _ in 0..<4 where !metric.isHittable { scroll.swipeUp() }
        XCTAssertTrue(metric.waitForExistence(timeout: 5) && metric.isHittable,
                      "The actual goal value and comparison must be reachable in the scrollable long look")
        addScreenshotAttachment(named: "watch-celebration-alert-water-metric-ko")

        var configuration = launchConfiguration
        configuration.additionalArguments = ["--ui-watch-celebration-alert-fallback",
                                             "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        launchApp(with: configuration)
        XCTAssertTrue(app.descendants(matching: .any)["watch.celebration.alert.fallback"].firstMatch
            .waitForExistence(timeout: 10))
        XCTAssertFalse(app.descendants(matching: .any)["watch.celebration.metric.0"].firstMatch.exists)
        addScreenshotAttachment(named: "watch-celebration-alert-fallback-ko")
    }

    func testLargeTextAndReducedMotionRevealKeepsBothMetrics() {
        relaunchApp(withAdditionalArguments: ["--ui-watch-celebration-accessibility"])
        let reveal = app.scrollViews["watch.celebration.reveal"].firstMatch
        XCTAssertTrue(reveal.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["watch.celebration.replay"].firstMatch.exists)
        addScreenshotAttachment(named: "watch-celebration-goals-accessibility-ko")
        let second = app.descendants(matching: .any)["watch.celebration.metric.1"].firstMatch
        for _ in 0..<6 where !second.isHittable { reveal.swipeUp() }
        XCTAssertTrue(second.waitForExistence(timeout: 5) && second.isHittable)
        addScreenshotAttachment(named: "watch-celebration-goals-accessibility-metric-ko")
    }

    func testWorkoutNotificationDoesNotReplaceAnActiveWorkout() {
        var configuration = launchConfiguration
        configuration.additionalArguments = ["--ui-watch-direct-running", "--ui-watch-celebration=goals",
                                             "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        launchApp(with: configuration)
        XCTAssertTrue(elementExists(WatchAXID.sessionPagingRoot, timeout: 15))
        XCTAssertFalse(app.descendants(matching: .any)["watch.celebration.reveal"].firstMatch.exists)
    }

    func testCelebrationOpenedFromIntakeReturnsToIntakeAfterDismiss() {
        var configuration = launchConfiguration
        configuration.additionalArguments = ["--ui-watch-celebration-from-intake=goals",
                                             "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        launchApp(with: configuration)
        let reveal = app.scrollViews["watch.celebration.reveal"].firstMatch
        XCTAssertTrue(reveal.waitForExistence(timeout: 10))
        let dismiss = app.buttons["watch.celebration.dismiss"].firstMatch
        for _ in 0..<5 where !dismiss.isHittable { reveal.swipeUp() }
        XCTAssertTrue(dismiss.isHittable)
        dismiss.tap()
        XCTAssertTrue(app.descendants(matching: .any)["watch-intake-summary"].firstMatch
            .waitForExistence(timeout: 5), "Dismissing the celebration must return to the previous detail")
    }

    /// Uses UNUserNotificationCenter and the actual Watch system notification UI.
    func testSystemCelebrationNotification() {
        var configuration = launchConfiguration
        configuration.additionalArguments = ["--ui-watch-celebration-system-notification",
                                             "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        launchApp(with: configuration)
        let launcher = XCUIApplication(bundleIdentifier: "com.apple.Carousel")
        let allow = launcher.buttons.matching(NSPredicate(format: "label IN %@", ["허용", "Allow", "許可"])).firstMatch
        if allow.waitForExistence(timeout: 6) { allow.tap() }
        let appAllow = app.buttons.matching(NSPredicate(format: "label IN %@", ["허용", "Allow", "許可"])).firstMatch
        if appAllow.exists { appAllow.tap() }
        XCTAssertTrue(app.descendants(matching: .any)["watch.celebration.system.scheduled"].firstMatch
            .waitForExistence(timeout: 12), "Local notification permission and scheduling must succeed")
        XCUIDevice.shared.press(.home)

        let systemContent = launcher.descendants(matching: .any)["watch.celebration.alert"].firstMatch
        let appContent = app.descendants(matching: .any)["watch.celebration.alert"].firstMatch
        let shown = appContent.waitForExistence(timeout: 24) || systemContent.waitForExistence(timeout: 3)
        XCTAssertTrue(shown, "The actual system notification must render the custom long-look body")
        // The accessibility element appears before the system's long-look transition completes.
        Thread.sleep(forTimeInterval: 1.2)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "watch-celebration-system-alert-ko"
        attachment.lifetime = .keepAlways
        add(attachment)

        let secondSystemMetric = launcher.descendants(matching: .any)["watch.celebration.metric.1"].firstMatch
        let secondAppMetric = app.descendants(matching: .any)["watch.celebration.metric.1"].firstMatch
        let content = systemContent.exists ? systemContent : appContent
        let notificationScroll = launcher.alerts.firstMatch.scrollViews.firstMatch
        func scrollNotification() {
            if notificationScroll.exists && notificationScroll.isHittable { notificationScroll.swipeUp() }
            else if content.isHittable { content.swipeUp() }
            else { launcher.swipeUp() }
        }
        scrollNotification()
        let firstDetail = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        firstDetail.name = "watch-celebration-system-metrics-first-ko"
        firstDetail.lifetime = .keepAlways
        add(firstDetail)
        for _ in 0..<4 where !secondSystemMetric.isHittable && !secondAppMetric.isHittable {
            scrollNotification()
        }
        XCTAssertTrue(secondSystemMetric.isHittable || secondAppMetric.isHittable,
                      "Both newly reached goals must be readable in the system notification")

        let predicate = NSPredicate(format: "label IN %@", ["보기", "View", "表示"])
        // watchOS renders notification actions as collection cells in Carousel's AX tree.
        let systemAction = launcher.cells.matching(predicate).firstMatch
        let appAction = app.cells.matching(predicate).firstMatch
        for _ in 0..<2 where !systemAction.isHittable && !appAction.isHittable {
            scrollNotification()
        }
        // On the compact Watch the bottom system toolbar can intercept touch scrolling.
        // The Digital Crown scrolls the same notification without touching that overlay.
        for _ in 0..<3 where !systemAction.isHittable && !appAction.isHittable {
            XCUIDevice.shared.rotateDigitalCrown(delta: 0.8)
        }
        XCTAssertTrue(systemAction.isHittable || appAction.isHittable, "The registered View action must be reachable")
        let detail = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        detail.name = "watch-celebration-system-metrics-ko"
        detail.lifetime = .keepAlways
        add(detail)
        if systemAction.isHittable { systemAction.tap() } else { appAction.tap() }
        XCTAssertTrue(app.scrollViews["watch.celebration.reveal"].firstMatch.waitForExistence(timeout: 10),
                      "Opening a system notification must reveal the originating achievement")
        addScreenshotAttachment(named: "watch-celebration-system-to-reveal-ko")
    }

    private func launchFixture(_ kind: String, alert: Bool = false) {
        var configuration = launchConfiguration
        let argument = alert ? "--ui-watch-celebration-alert=" : "--ui-watch-celebration="
        configuration.additionalArguments = ["\(argument)\(kind)",
                                             "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        launchApp(with: configuration)
    }
}
