@preconcurrency import XCTest

@MainActor
final class WaterGoalNotificationSettingsUITests: SeededUITestBaseCase {
    override var additionalLaunchArguments: [String] {
        ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "--ui-disable-animations", "-morningBriefingDisabled", "YES"]
    }

    func testWaterAndStepGoalAlertsCanBeChangedIndependently() {
        navigateToSettings()
        openSettingsCategory("settings-hub-alerts")
        openSettingsCategory("settings-link-healthAlerts")

        let step = app.switches["settings-row-step-goal"].firstMatch
        let water = app.switches["settings-row-water-goal"].firstMatch
        XCTAssertTrue(step.waitForExistence(timeout: 8))
        guard let form = app.collectionViews.allElementsBoundByIndex.first(where: { $0.switches["settings-row-step-goal"].exists }) else {
            return XCTFail("The Health Alerts form must contain the step alert")
        }
        XCTAssertTrue(app.revealFullyVisible("settings-row-water-goal", in: form))
        XCTAssertTrue(water.waitForExistence(timeout: 8))
        let initialStep = step.value as? String
        let initialWater = water.value as? String
        XCTAssertNotNil(initialStep)
        XCTAssertNotNil(initialWater)
        addScreenshotAttachment(named: "settings-health-alerts-step-water-goals-ko")

        tapSwitch(water)
        XCTAssertNotEqual(water.value as? String, initialWater)
        XCTAssertEqual(step.value as? String, initialStep,
                       "Changing the water goal alert must not change the step goal alert")
        addScreenshotAttachment(named: "settings-health-alerts-water-goal-changed-ko")

        XCTAssertTrue(app.revealFullyVisible("settings-row-step-goal", in: form))
        tapSwitch(step)
        XCTAssertNotEqual(step.value as? String, initialStep)
        XCTAssertNotEqual(water.value as? String, initialWater,
                          "Changing the step goal alert must retain the water goal selection")
        addScreenshotAttachment(named: "settings-health-alerts-both-goals-changed-ko")
    }

    private func tapSwitch(_ control: XCUIElement) {
        let viewport = app.windows.firstMatch.frame
        // Use the visible toggle rather than the full AX row on Duo's inset settings form.
        let isDuo = (viewport.width == 466 && viewport.height == 678) || (viewport.width > 900 && viewport.height < 700)
        let inset: CGFloat = isDuo ? 118 : control.frame.width * 0.1
        control.coordinate(withNormalizedOffset: CGVector(dx: 1 - inset / control.frame.width, dy: 0.5)).tap()
    }
}
