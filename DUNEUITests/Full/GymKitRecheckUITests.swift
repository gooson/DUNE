@preconcurrency import XCTest

/// The seeded lookup represents a confirmed imported workout without a DUNE record.
@MainActor
final class GymKitRecheckUITests: ActivityExerciseSeededUITestBaseCase {
    override var additionalLaunchArguments: [String] {
        ["--gymkit-recheck-fixture", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    func testCheckAgainOpensImportedStairWorkoutAndSavesConsoleFloors() {
        launchApp()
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
        XCTAssertTrue(app.revealFullyVisible("workout-gymkit-recheck", in: guide))
        app.buttons["workout-gymkit-recheck"].firstMatch.auditTap()

        let workoutID = "workout-gymkit-record-F7000000-0000-4000-8000-000000000028"
        let row = app.descendants(matching: .any)[workoutID].firstMatch
        XCTAssertTrue(app.revealFullyVisible(workoutID, in: guide))
        XCTAssertFalse(pending.exists)
        addScreenshotAttachment(named: "GymKit confirmed imported workout")
        row.auditTap()

        let detail = app.scrollViews["healthkit-workout-detail-screen"].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 8))
        XCTAssertTrue(app.revealFullyVisible("workout-detail-gymkit-source", in: detail, maxMoves: 8))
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
    }
}
