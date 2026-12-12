@preconcurrency import XCTest

/// Exercises the DEBUG FTMS fixture without requiring Bluetooth hardware.
@MainActor
final class FitnessMachineUITests: ActivityExerciseSeededUITestBaseCase {
    override var additionalLaunchArguments: [String] {
        ["--fitness-machine-fixture", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    func testWorkoutMenuEquipmentConnectsAndShowsLiveFloorsAfterReconnect() {
        openEquipmentPicker()

        let device = app.buttons["fitness-machine-device"].firstMatch
        XCTAssertTrue(device.waitForExistence(timeout: 5))
        XCTAssertTrue(device.label.contains("FTMS Test Climber"))
        XCTAssertFalse(app.buttons["fitness-machine-start-phone"].firstMatch.exists)
        addScreenshotAttachment(named: "Bluetooth equipment discovered")
        VisualAudit.capture("W23 Bluetooth equipment discovered")

        device.auditTap()
        let start = app.buttons["fitness-machine-start-phone"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "Bluetooth equipment connected")
        start.auditTap()

        let session = app.descendants(matching: .any)["cardio-session-screen"].firstMatch
        XCTAssertTrue(session.waitForExistence(timeout: 10))
        let liveCard = app.descendants(matching: .any)["fitness-machine-live-card"].firstMatch
        XCTAssertTrue(liveCard.waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "Bluetooth equipment live workout")

        let emit = app.buttons["fitness-machine-fixture-emit"].firstMatch
        XCTAssertTrue(emit.waitForExistence(timeout: 5))
        emit.auditTap()
        let floors = app.descendants(matching: .any)["fitness-machine-live-floors"].firstMatch
        XCTAssertTrue(floors.waitForExistence(timeout: 5))
        XCTAssertTrue(floors.label.contains("52"), "Fixture should show 52 session floors: \(floors.label)")
        addScreenshotAttachment(named: "Bluetooth equipment 52 live floors")

        let disconnect = app.buttons["fitness-machine-fixture-disconnect"].firstMatch
        XCTAssertTrue(disconnect.waitForExistence(timeout: 5))
        disconnect.auditTap()
        let reconnect = app.buttons["fitness-machine-reconnect"].firstMatch
        XCTAssertTrue(reconnect.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["fitness-machine-live-stale"].firstMatch
            .waitForExistence(timeout: 5), "A disconnected machine must show that its floor reading is stale")
        addScreenshotAttachment(named: "Bluetooth equipment disconnected stale floors")
        VisualAudit.capture("W24 Bluetooth equipment disconnected")

        reconnect.auditTap()
        XCTAssertTrue(reconnect.waitForNonExistence(timeout: 5))
        XCTAssertTrue(floors.waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "Bluetooth equipment reconnected")
    }

    func testWorkoutMenuCanStartWithoutEquipment() {
        openEquipmentPicker()
        let start = app.buttons["fitness-machine-start-without"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "Bluetooth equipment optional start")
        start.auditTap()

        XCTAssertTrue(app.descendants(matching: .any)["cardio-session-screen"].firstMatch
            .waitForExistence(timeout: 10))
        XCTAssertFalse(app.descendants(matching: .any)["fitness-machine-live-card"].firstMatch.exists)
        addScreenshotAttachment(named: "Workout without Bluetooth equipment")
    }

    private func openEquipmentPicker() {
        launchApp()
        navigateToActivity()
        XCTAssertTrue(app.waitAndTapToolbarAction("activity-workout-menu"))
        let menu = app.scrollViews["workout-menu-screen"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 8))
        XCTAssertTrue(app.revealFullyVisible("workout-menu-fitness-machine", in: menu))
        addScreenshotAttachment(named: "Workout menu Bluetooth equipment entry")
        app.buttons["workout-menu-fitness-machine"].firstMatch.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)["fitness-machine-start-screen"].firstMatch
            .waitForExistence(timeout: 8))
    }
}
