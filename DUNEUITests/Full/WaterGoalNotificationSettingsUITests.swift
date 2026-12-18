@preconcurrency import XCTest

@MainActor
final class WaterGoalNotificationSettingsUITests: SeededUITestBaseCase {
    override var additionalLaunchArguments: [String] {
        ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "--ui-disable-animations"]
    }

    func testWaterAndStepGoalAlertsCanBeChangedIndependently() {
        navigateToSettings()
        openSettingsCategory("settings-hub-alerts")
        openSettingsCategory("settings-link-healthAlerts")

        let step = app.switches["settings-row-step-goal"].firstMatch
        let water = app.switches["settings-row-water-goal"].firstMatch
        XCTAssertTrue(step.waitForExistence(timeout: 8))
        XCTAssertTrue(water.waitForExistence(timeout: 8))
        let initialStep = step.value as? String
        let initialWater = water.value as? String
        XCTAssertNotNil(initialStep)
        XCTAssertNotNil(initialWater)
        addScreenshotAttachment(named: "settings-health-alerts-step-water-goals-ko")

        XCTAssertTrue(app.scrollToHittableElementIfNeeded("settings-row-water-goal", maxSwipes: 8))
        water.tap()
        XCTAssertNotEqual(water.value as? String, initialWater)
        XCTAssertEqual(step.value as? String, initialStep,
                       "Changing the water goal alert must not change the step goal alert")
        addScreenshotAttachment(named: "settings-health-alerts-water-goal-changed-ko")

        XCTAssertTrue(app.scrollToHittableElementIfNeeded("settings-row-step-goal", maxSwipes: 8))
        step.tap()
        XCTAssertNotEqual(step.value as? String, initialStep)
        XCTAssertNotEqual(water.value as? String, initialWater,
                          "Changing the step goal alert must retain the water goal selection")
        addScreenshotAttachment(named: "settings-health-alerts-both-goals-changed-ko")
    }
}
