import XCTest

@MainActor
final class WatchWorkoutMenuUITests: WatchUITestBaseCase {
    func testCustomMinutesReachExistingPreview() throws {
        ensureHomeVisible()
        let menu = app.buttons["watch-workout-menu-open"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()
        XCTAssertTrue(elementExists("watch-workout-menu"))
        addScreenshotAttachment(named: "watch-workout-menu-home")

        try scrollToButton("watch-menu-minutes-plus").tap()
        let minutes = app.textFields["watch-menu-minutes-input"].firstMatch
        XCTAssertTrue(minutes.waitForExistence(timeout: 5))
        XCTAssertEqual(minutes.value as? String, "28")
        addScreenshotAttachment(named: "watch-workout-menu-custom-28-minutes")

        let result = try scrollToButton("watch-menu-result-stair25")
        XCTAssertEqual(result.value as? String, "3 min left")
        addScreenshotAttachment(named: "watch-workout-menu-28-minute-results")

        let add = try scrollToButton("watch-menu-add-stair25")
        add.tap()
        let confirmation = app.staticTexts["watch-menu-add-confirmation"]
        if !confirmation.exists { app.swipeUp() }
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        XCTAssertFalse((confirmation.value as? String ?? "").isEmpty)
        XCTAssertFalse(add.isEnabled)
        addScreenshotAttachment(named: "watch-workout-menu-plan-saved")

        try scrollToButton("watch-menu-prepare-added").tap()
        XCTAssertTrue(elementExists("watch-routine-preparation"))
        addScreenshotAttachment(named: "watch-workout-menu-preparation")

        try scrollToButton("watch-preworkout-open-preview").tap()
        XCTAssertTrue(elementExists(WatchAXID.workoutPreviewScreen))
        addScreenshotAttachment(named: "watch-workout-menu-native-preview")
        app.terminate()
    }

    private func scrollToButton(_ identifier: String) throws -> XCUIElement {
        let button = app.buttons[identifier]
        for _ in 0..<8 {
            if button.exists && button.isHittable { return button }
            app.swipeUp()
        }
        XCTFail("Could not reach \(identifier) by scrolling")
        return button
    }
}
