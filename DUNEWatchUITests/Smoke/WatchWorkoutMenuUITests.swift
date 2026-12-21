import XCTest

@MainActor
final class WatchWorkoutMenuUITests: WatchUITestBaseCase {
    override var additionalLaunchArguments: [String] {
        ["--ui-reset-weekly-workout-plan", "-workoutBackupIncomplete", name.contains("BackupWarning") ? "YES" : "NO",
         "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
    }

    func testBackupWarningLeavesWorkoutMenuAccessible() throws {
        ensureHomeVisible()
        let menu = app.navigationBars.buttons["watch-workout-menu-open"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        let backup = app.buttons["workout-backup-incomplete"].firstMatch
        XCTAssertTrue(backup.waitForExistence(timeout: 5))
        XCTAssertFalse(backup.frame.intersects(menu.frame))
        addScreenshotAttachment(named: "watch-workout-menu-entry-with-warning")
        backup.tap()
        try scrollToButton("workout-backup-close").tap()
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()
        XCTAssertTrue(elementExists("watch-workout-menu"))
    }

    private func openWorkoutMenu() {
        ensureHomeVisible()
        app.navigationBars.buttons["watch-workout-menu-open"].firstMatch.tap()
        XCTAssertTrue(elementExists("watch-workout-menu"))
    }

    func testAllMatchingWorkoutsCanBeSelected() throws {
        openWorkoutMenu()
        try scrollToButton("watch-menu-minutes-plus").tap()
        try scrollToButton("watch-menu-see-all").tap()
        let run = try scrollToButton("watch-menu-result-run15")
        XCTAssertEqual(run.value as? String, "13분 남음")
        let walk = try scrollToButton("watch-menu-result-walk5")
        XCTAssertEqual(walk.value as? String, "23분 남음")
        addScreenshotAttachment(named: "watch-workout-menu-all-matches")
        walk.tap()
        XCTAssertTrue(elementExists("watch-routine-preparation"))
    }

    func testCustomMinutesReachExistingPreview() throws {
        openWorkoutMenu()
        addScreenshotAttachment(named: "watch-workout-menu-home")

        try scrollToButton("watch-menu-minutes-plus").tap()
        let minutes = app.textFields["watch-menu-minutes-input"].firstMatch
        XCTAssertTrue(minutes.waitForExistence(timeout: 5))
        XCTAssertEqual(minutes.value as? String, "28")
        addScreenshotAttachment(named: "watch-workout-menu-custom-28-minutes")

        let result = try scrollToButton("watch-menu-result-stair25")
        XCTAssertEqual(result.value as? String, "3분 남음")
        addScreenshotAttachment(named: "watch-workout-menu-28-minute-results")

        let add = try scrollToButton("watch-menu-add-stair25")
        add.tap()
        XCTAssertTrue(elementExists("watch-menu-saved-stair25"))
        XCTAssertFalse(add.exists)
        let prepare = try scrollToButton("watch-menu-prepare-stair25")
        addScreenshotAttachment(named: "watch-workout-menu-plan-saved")

        prepare.tap()
        XCTAssertTrue(elementExists("watch-routine-preparation"))
        addScreenshotAttachment(named: "watch-workout-menu-preparation")

        try scrollToButton("watch-preworkout-open-preview").tap()
        XCTAssertTrue(elementExists(WatchAXID.workoutPreviewScreen))
        addScreenshotAttachment(named: "watch-workout-menu-native-preview")
        app.terminate()
    }

    func testGymKitMenuOpensSystemConnectionSteps() throws {
        openWorkoutMenu()
        let gymKit = try scrollToButton("watch-menu-gymkit")
        addScreenshotAttachment(named: "watch-gymkit-workout-menu-entry")
        gymKit.tap()
        let steps = app.descendants(matching: .any)["watch-gymkit-steps"].firstMatch
        XCTAssertTrue(steps.waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "watch-gymkit-system-connection-steps")
        app.scrollViews.firstMatch.swipeUp()
        XCTAssertTrue(app.descendants(matching: .any)["watch-gymkit-finish"].firstMatch.waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "watch-gymkit-system-workout-finish")
    }

    func testFormCoachRequestShowsActualConnectionState() throws {
        openWorkoutMenu()
        let request = try scrollToButton("watch-request-form-coach")
        XCTAssertTrue(request.exists)
        let disconnected = app.staticTexts["watch-form-coach-disconnected"].firstMatch
        if disconnected.exists {
            XCTAssertFalse(request.isEnabled)
            addScreenshotAttachment(named: "watch-form-coach-disconnected")
        } else {
            XCTAssertTrue(request.isEnabled)
            addScreenshotAttachment(named: "watch-form-coach-connected")
            request.tap()
            let received = app.staticTexts["watch-form-coach-received"].firstMatch
            let failed = app.staticTexts["watch-form-coach-failed"].firstMatch
            let outcome = received.waitForExistence(timeout: 8) || failed.waitForExistence(timeout: 2)
            XCTAssertTrue(outcome)
            addScreenshotAttachment(named: "watch-form-coach-request-outcome")
        }
    }

    private func scrollToButton(_ identifier: String) throws -> XCUIElement {
        let button = app.buttons[identifier].firstMatch
        // SwiftUI exposes watchOS List as a collection or table. Preparation
        // uses a ScrollView. Keep each gesture inside the current content.
        let scrollView: XCUIElement = [app.collectionViews.firstMatch, app.tables.firstMatch, app.scrollViews.firstMatch]
            .first(where: { $0.exists }) ?? app
        for _ in 0..<12 {
            let viewport = app.frame.insetBy(dx: 0, dy: 10)
            let visibleTop = max(viewport.minY, app.navigationBars.firstMatch.exists ? app.navigationBars.firstMatch.frame.maxY : 0)
            let frame = button.exists ? button.frame : .zero
            if !frame.isEmpty && button.isHittable && frame.minY >= visibleTop - 1 && frame.maxY <= viewport.maxY {
                return button
            }
            // Scroll within the list. A whole-app swipe can land on the fixed
            // backup warning below it instead of moving the Watch list.
            let scrollBack = !frame.isEmpty && frame.midY < visibleTop
            let start = scrollView.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: scrollBack ? 0.38 : 0.65))
            let end = scrollView.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: scrollBack ? 0.65 : 0.38))
            start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        XCTFail("Could not reach \(identifier) by scrolling. \(app.debugDescription)")
        return button
    }
}
