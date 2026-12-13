@preconcurrency import XCTest

/// The seeded lookup represents a confirmed imported workout without a DUNE record.
@MainActor
final class GymKitRecheckUITests: ActivityExerciseSeededUITestBaseCase {
    private let fixtureWorkoutID = UUID().uuidString

    override var additionalLaunchArguments: [String] {
        ["--gymkit-recheck-fixture", fixtureWorkoutID, "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    func testCheckAgainOpensImportedStairWorkoutAndSavesConsoleFloors() {
        launchApp()
        let detail = openImportedStairWorkout()
        let floorCount = app.descendants(matching: .any)["cardio-detail-stair-floor-count"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("cardio-detail-stair-floor-count", in: detail, maxMoves: 8))
        XCTAssertTrue(floorCount.label.contains("No floors recorded"), floorCount.label)
        let edit = app.buttons["cardio-detail-stair-floor-edit"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("cardio-detail-stair-floor-edit", in: detail, maxMoves: 8))
        addScreenshotAttachment(named: "W28 imported stair workout without floors")

        edit.auditTap()
        let input = app.textFields["cardio-stair-floor-input"].firstMatch
        let save = app.buttons["cardio-stair-floor-save"].firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        XCTAssertTrue(save.exists)
        XCTAssertFalse(save.isEnabled)
        addScreenshotAttachment(named: "W28 imported stair floor editor")
        input.auditTap()
        input.typeText("52")
        XCTAssertTrue(save.isEnabled)
        save.auditTap()

        XCTAssertTrue(floorCount.waitForExistence(timeout: 5))
        XCTAssertTrue(floorCount.label.contains("52"), floorCount.label)
        addScreenshotAttachment(named: "W28 imported stair floor correction")
        VisualAudit.capture("W28 equipment floors saved")
    }

    func testLinkedImportedStairWorkoutUsesLevelHistory() {
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "--ui-cardio-detail-fixture", "--ui-cardio-stair-floor-fixture",
            "--ui-cardio-stair-floor-linked", fixtureWorkoutID
        ]
        launchApp(with: configuration)
        let detail = openImportedStairWorkout()
        XCTAssertTrue(app.revealFullyVisible("cardio-detail-stair-floor-count", in: detail, maxMoves: 8))
        let floorCount = app.descendants(matching: .any)["cardio-detail-stair-floor-count"].firstMatch
        XCTAssertTrue(floorCount.label.contains("25"), floorCount.label)
        XCTAssertTrue(app.staticTexts["Levels · PowerMill reference"].firstMatch.exists)
        addScreenshotAttachment(named: "W28 linked stair level estimate")
        VisualAudit.capture("W28 linked stair level estimate")
    }

    private func openImportedStairWorkout() -> XCUIElement {
        navigateToActivity()
        XCTAssertTrue(app.waitAndTapToolbarAction("activity-workout-menu"))
        let menu = app.scrollViews["workout-menu-screen"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 8))
        XCTAssertTrue(app.revealFullyVisible("workout-menu-gymkit", in: menu))
        app.buttons["workout-menu-gymkit"].firstMatch.auditTap()

        let guide = app.collectionViews["workout-gymkit-guide"].firstMatch
        XCTAssertTrue(guide.waitForExistence(timeout: 5))
        let pending = app.descendants(matching: .any)["workout-gymkit-pending"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("workout-gymkit-pending", in: guide))
        addScreenshotAttachment(named: "GymKit check again pending")
        VisualAudit.capture("GymKit equipment pending")
        XCTAssertTrue(app.revealFullyVisible("workout-gymkit-recheck", in: guide))
        app.buttons["workout-gymkit-recheck"].firstMatch.auditTap()

        let workoutID = "workout-gymkit-record-\(fixtureWorkoutID)"
        let row = app.descendants(matching: .any)[workoutID].firstMatch
        XCTAssertTrue(app.revealFullyVisible(workoutID, in: guide))
        XCTAssertFalse(pending.exists)
        addScreenshotAttachment(named: "GymKit confirmed imported workout")
        row.auditTap()

        let detail = app.scrollViews["healthkit-workout-detail-screen"].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 8))
        XCTAssertTrue(app.revealFullyVisible("workout-detail-gymkit-source", in: detail, maxMoves: 8))
        return detail
    }
}
