@preconcurrency import XCTest
import UIKit

@MainActor
final class NotificationBadgeRevealUITests: SeededUITestBaseCase {
    override var uiScenario: LaunchScenario? { .notificationRoutingSeeded }

    override var additionalLaunchArguments: [String] {
        [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "--ui-notification-badge-reveal-fixture",
            "--ui-test-theme", "crimsonWake", "--ui-test-style", "dark"
        ]
    }

    func testSeededRunningBadgeRevealReplayAndRecordsAction() throws {
        if UIAccessibility.isReduceMotionEnabled {
            try configureSystemReduceMotion(false)
        }
        let checksFold = ProcessInfo.processInfo.environment["DUNE_VISUAL_AUDIT_FOLD"] == "1"
        if checksFold { VisualAudit.capture("FOLD:closed before badge reveal") }
        openNotifications()
        openBadgeRow()

        let title = element("notification-badge-reveal-title")
        XCTAssertTrue(title.waitForExistence(timeout: 10), "Badge notification should open the reveal")
        XCTAssertTrue(title.label.contains("Badge"))
        let badgeName = element("notification-badge-reveal-name")
        let badgeValue = element("notification-badge-reveal-value")
        XCTAssertTrue(badgeName.waitForExistence(timeout: 5))
        XCTAssertTrue(badgeValue.waitForExistence(timeout: 5))

        // The evaluator can unlock a milestone and several PRs together. Find
        // the exact pace award instead of relying on the award sort order.
        var foundPace = badgeName.label.contains("Fastest Pace")
        for _ in 0..<6 where !foundPace {
            let next = app.buttons["notification-badge-reveal-next"].firstMatch
            XCTAssertTrue(next.waitForExistence(timeout: 3) && next.isEnabled)
            let previousName = badgeName.label
            next.tap()
            waitForNameChange(badgeName, from: previousName)
            foundPace = badgeName.label.contains("Fastest Pace")
        }
        XCTAssertTrue(foundPace, "The reveal should include the running fastest-pace award")
        XCTAssertTrue(badgeValue.label.contains("4'42"), "282 seconds per km should display as 4'42\" /km")
        addScreenshotAttachment(named: "T26-badge-reveal")
        VisualAudit.capture("T26 badge reveal")
        if checksFold {
            VisualAudit.capture("FOLD:openFlat T26 badge reveal")
            XCTAssertTrue(badgeName.waitForExistence(timeout: 5))
            XCTAssertTrue(badgeValue.label.contains("4'42"))
        }

        let replay = app.buttons["notification-badge-reveal-replay"].firstMatch
        XCTAssertTrue(replay.waitForExistence(timeout: 3))
        replay.tap()
        XCTAssertTrue(badgeName.waitForExistence(timeout: 5), "Replay should keep the reveal open")

        let close = app.buttons["notification-badge-reveal-close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 3))
        close.tap()
        XCTAssertTrue(element(AXID.notificationHubScreen).waitForExistence(timeout: 5),
                      "Close should return to the notification inbox")
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))

        openBadgeRow()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let records = app.buttons["notification-badge-reveal-records"].firstMatch
        XCTAssertTrue(records.waitForExistence(timeout: 3))
        records.tap()
        XCTAssertTrue(element("activity-personal-records-detail-screen").waitForExistence(timeout: 10),
                      "Records action should open the existing Personal Records screen")
        addScreenshotAttachment(named: "T16-badge-record")
        VisualAudit.capture("T16 badge record")
    }

    func testMultipleAwardsNavigateBothDirections() {
        openNotifications()
        openBadgeRow()

        let name = element("notification-badge-reveal-name")
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        let first = name.label
        let next = app.buttons["notification-badge-reveal-next"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 3) && next.isEnabled)
        next.tap()
        waitForNameChange(name, from: first)

        let previous = app.buttons["notification-badge-reveal-previous"].firstMatch
        XCTAssertTrue(previous.waitForExistence(timeout: 3) && previous.isEnabled)
        let nextName = name.label
        previous.tap()
        waitForNameChange(name, from: nextName)
        XCTAssertEqual(name.label, first, "Previous should return to the first earned badge")
    }

    func testLegacyPersonalRecordsRouteSkipsReveal() {
        openNotifications()
        openRow("Legacy Personal Records Fixture")

        XCTAssertTrue(element("activity-personal-records-detail-screen").waitForExistence(timeout: 10))
        XCTAssertFalse(element("notification-badge-reveal-title").exists,
                       "An older notification without award snapshots should use its existing route")
    }

    func testSystemResponseOpensRevealAndClosesToInbox() {
        openNotifications()
        let row = visibleBadgeTitle()
        var configuration = launchConfiguration
        configuration.additionalArguments += ["--ui-open-notification-title", row.label]
        launchApp(with: configuration)

        let title = element("notification-badge-reveal-title")
        XCTAssertTrue(title.waitForExistence(timeout: 15))
        app.buttons["notification-badge-reveal-close"].firstMatch.tap()
        XCTAssertTrue(element(AXID.notificationHubScreen).waitForExistence(timeout: 5))
    }

    func testLargestTextKeepsRecordsActionReachable() {
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        launchApp(with: configuration)
        openNotifications()
        openBadgeRow()

        let name = element("notification-badge-reveal-name")
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        let records = app.buttons["notification-badge-reveal-records"].firstMatch
        let reveal = app.scrollViews.firstMatch
        for _ in 0..<4 where !records.isHittable { reveal.swipeUp() }
        XCTAssertTrue(records.isHittable, "Largest Dynamic Type must keep the records action reachable")
        records.tap()
        XCTAssertTrue(element("activity-personal-records-detail-screen").waitForExistence(timeout: 10))
    }

    func testSystemReduceMotionKeepsBadgeStatic() throws {
        try configureSystemReduceMotion(true)
        openNotifications()
        openBadgeRow()
        XCTAssertTrue(element("notification-badge-reveal-name").waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["notification-badge-reveal-replay"].exists)
        XCTAssertTrue(app.buttons["notification-badge-reveal-records"].isHittable)
        addScreenshotAttachment(named: "T26-badge-reduce-motion")
    }

    private func configureSystemReduceMotion(_ enabled: Bool) throws {
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        let toggle = openReduceMotionSwitch(in: settings)
        let originalValue = String(describing: try XCTUnwrap(toggle.value))
        XCTAssertTrue(["0", "1"].contains(originalValue))
        let original = originalValue == "1"
        if original != enabled {
            addTeardownBlock { @MainActor [self] () async throws in
                // A fresh Settings session delivers the tap after the app's foreground transition.
                let restoredToggle = openReduceMotionSwitch(in: settings)
                setReduceMotionSwitch(restoredToggle, enabled: original)
            }
        }
        setReduceMotionSwitch(toggle, enabled: enabled)
        let matchesSetting = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            MainActor.assumeIsolated { UIAccessibility.isReduceMotionEnabled == enabled }
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [matchesSetting], timeout: 5), .completed,
                       "UIKit should report Reduce Motion as \(enabled)")
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
    }

    private func openReduceMotionSwitch(in settings: XCUIApplication) -> XCUIElement {
        settings.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        settings.launch()
        for name in ["Accessibility", "Motion"] {
            XCTAssertTrue(settings.scrollToHittableElementIfNeeded(name, maxSwipes: 6, timeoutPerCheck: 0.3))
            settings.staticTexts[name].firstMatch.tap()
        }
        let toggle = settings.switches["REDUCE_MOTION"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        return toggle
    }

    private func setReduceMotionSwitch(_ toggle: XCUIElement, enabled: Bool) {
        let expectedValue = enabled ? "1" : "0"
        if toggle.value.map({ String(describing: $0) }) != expectedValue {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        }
        let matches = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            MainActor.assumeIsolated { toggle.value.map { String(describing: $0) } == expectedValue }
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [matches], timeout: 5), .completed,
                       "Settings should report Reduce Motion as \(enabled)")
    }

    private func waitForNameChange(_ element: XCUIElement, from label: String) {
        let changed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND label != %@", label), object: element
        )
        XCTAssertEqual(XCTWaiter().wait(for: [changed], timeout: 5), .completed)
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func openNotifications() {
        navigateToDashboard()
        let briefingDismiss = app.buttons[AXID.dashboardMorningBriefingDismiss].firstMatch
        if briefingDismiss.waitForExistence(timeout: 2) { briefingDismiss.tap() }
        let bell = app.buttons[AXID.dashboardToolbarNotifications].firstMatch
        XCTAssertTrue(bell.waitForExistence(timeout: 10))
        bell.tap()
        XCTAssertTrue(element(AXID.notificationHubScreen).waitForExistence(timeout: 8))
    }

    private func visibleBadgeTitle() -> XCUIElement {
        // The production badge title varies with the day and number of earned badges.
        let row = app.staticTexts.matching(NSPredicate(
            format: "label MATCHES %@", "(🏅 [0-9]+ new badges|[0-9]+ badges added to your collection|New Badge Unlocked|🏅 A new badge in your collection)"
        )).firstMatch
        let inbox = element(AXID.notificationHubScreen)
        for _ in 0..<12 where !row.exists || !row.isHittable { inbox.swipeUp() }
        XCTAssertTrue(row.waitForExistence(timeout: 5) && row.isHittable,
                      "The actual adaptive badge title should be visible")
        return row
    }

    private func openBadgeRow() {
        visibleBadgeTitle().tap()
    }

    private func openRow(_ title: String) {
        let row = app.staticTexts[title].firstMatch
        let inbox = element(AXID.notificationHubScreen)
        for _ in 0..<12 where !row.exists || !row.isHittable { inbox.swipeUp() }
        XCTAssertTrue(row.waitForExistence(timeout: 5) && row.isHittable,
                      "Seeded notification row should be visible: \(title)")
        row.tap()
    }
}
