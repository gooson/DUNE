@preconcurrency import XCTest

@MainActor
final class AdaptiveNotificationInboxUITests: SeededUITestBaseCase {
    override var uiScenario: LaunchScenario? { .notificationRoutingSeeded }

    override var additionalLaunchArguments: [String] {
        [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "--ui-notification-badge-reveal-fixture", "--ui-adaptive-notification-preview-fixture",
            "--ui-disable-animations", "-morningBriefingDisabled", "YES"
        ]
    }

    func testMetricPreviewOpensStepDetail() {
        let inbox = openInbox()
        let preview = visiblePreview("notification-preview-metric", in: inbox)
        let accessibleCopy = "\(preview.label) \(preview.value as? String ?? "")"
        XCTAssertTrue(accessibleCopy.contains("12,345"), "The preview should display the recorded step count")
        XCTAssertTrue(accessibleCopy.localizedCaseInsensitiveContains("steps"))
        capture("T11-adaptive-metric-preview")

        // Tap the real thumbnail inside the notification card.
        preview.tap()
        XCTAssertTrue(element(AXID.metricDetailScreen("steps")).waitForExistence(timeout: 10),
                      "The metric preview card should still open Steps detail")
        capture("T06-adaptive-steps-destination")
    }

    func testBadgePreviewOpensExistingReveal() {
        let inbox = openInbox()
        let preview = visiblePreview("notification-preview-badge", in: inbox)
        XCTAssertFalse(preview.label.isEmpty, "The badge artwork should have an accessible description")
        capture("T11-adaptive-badge-preview")

        preview.tap()
        XCTAssertTrue(element("notification-badge-reveal-title").waitForExistence(timeout: 10))
        XCTAssertTrue(element("notification-badge-reveal-name").waitForExistence(timeout: 5))
        XCTAssertTrue(element("notification-badge-reveal-value").waitForExistence(timeout: 5))
        capture("T26-adaptive-badge-destination")

        let close = app.buttons["notification-badge-reveal-close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5) && close.isHittable)
        close.tap()
        XCTAssertTrue(inbox.waitForExistence(timeout: 8), "Close should return to the notification inbox")
        _ = visiblePreview("notification-preview-badge", in: inbox)
        capture("T11-adaptive-badge-after-close")
    }

    private func openInbox() -> XCUIElement {
        navigateToDashboard()
        let bell = element(AXID.dashboardToolbarNotifications)
        XCTAssertTrue(bell.waitForExistence(timeout: 10) && bell.isHittable)
        bell.tap()
        let inbox = element(AXID.notificationHubScreen)
        XCTAssertTrue(inbox.waitForExistence(timeout: 8))
        // Select the existing Health filter so the preview cards share the viewport.
        let filter = app.segmentedControls[AXID.notificationsFilter].firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 5))
        let health = filter.buttons["Health"].firstMatch
        XCTAssertTrue(health.waitForExistence(timeout: 5) && health.isHittable)
        health.tap()
        XCTAssertTrue(health.isSelected)
        return inbox
    }

    private func visiblePreview(_ identifier: String, in inbox: XCUIElement) -> XCUIElement {
        let preview = inbox.descendants(matching: .any)[identifier].firstMatch
        for _ in 0..<6 where !preview.exists || !preview.isHittable { inbox.swipeUp() }
        XCTAssertTrue(preview.waitForExistence(timeout: 5) && preview.isHittable,
                      "The thumbnail should be visible: \(identifier)")
        XCTAssertGreaterThan(preview.frame.width, 0)
        XCTAssertGreaterThan(preview.frame.height, 0)
        return preview
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func capture(_ name: String) {
        addScreenshotAttachment(named: name)
        VisualAudit.capture(name)
    }
}
