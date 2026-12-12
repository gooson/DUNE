@preconcurrency import XCTest

/// Covers the first workout's contextual Apple Health offer without presenting
/// a system authorization sheet. Each launch resets the saved offer choice.
@MainActor
final class WorkoutHealthAccessUITests: UITestBaseCase {
    override var initialTabSelectionArgument: String? { "train" }

    override var additionalLaunchArguments: [String] {
        ["--ui-workout-health-offer", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    func testStrengthWorkoutCanStartWithoutConnecting() {
        openWorkoutPreparation(exerciseID: "barbell-bench-press", search: "Bench Press")
        assertOfferVisible()
        capture("Workout Health strength offer")

        app.buttons["workout-health-skip"].firstMatch.tap()
        XCTAssertTrue(element("workout-session-screen").waitForExistence(timeout: 10))
        XCTAssertFalse(element("workout-health-preparation").exists)
        capture("Workout Health strength skipped")
    }

    func testStrengthWorkoutConnectionRequiresStartConfirmation() {
        openWorkoutPreparation(exerciseID: "barbell-bench-press", search: "Bench Press")
        assertOfferVisible()

        app.buttons["workout-health-connect"].firstMatch.tap()
        let start = app.buttons["workout-health-start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        XCTAssertFalse(element("workout-session-screen").exists,
                       "Connecting must leave the workout at the preparation step")
        addScreenshotAttachment(named: "Workout Health connection confirmed")

        start.tap()
        XCTAssertTrue(element("workout-session-screen").waitForExistence(timeout: 10))
    }

    func testDecliningWorkoutWriteStillAllowsLocalWorkout() {
        var configuration = launchConfiguration
        configuration.additionalArguments += ["--ui-deny-workout-write"]
        launchApp(with: configuration)
        openWorkoutPreparation(exerciseID: "barbell-bench-press", search: "Bench Press")
        assertOfferVisible()

        app.buttons["workout-health-connect"].firstMatch.tap()
        let start = app.buttons["workout-health-start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Workout saving to Apple Health is off. You can still record in DUNE."].exists)
        XCTAssertFalse(element("workout-session-screen").exists)
        addScreenshotAttachment(named: "Workout Health local-only confirmation")
        start.tap()
        XCTAssertTrue(element("workout-session-screen").waitForExistence(timeout: 10))
    }

    func testCardioWorkoutShowsOfferAfterModeSelection() {
        openPickerExercise(exerciseID: "running", search: "Running")
        let cardioStart = element("cardio-start-screen")
        XCTAssertTrue(cardioStart.waitForExistence(timeout: 10))
        let indoor = app.buttons["cardio-start-indoor"].firstMatch
        XCTAssertTrue(indoor.waitForExistence(timeout: 5))
        indoor.tap()

        assertOfferVisible()
        addScreenshotAttachment(named: "Workout Health cardio offer")
    }

    private func openWorkoutPreparation(exerciseID: String, search: String) {
        openPickerSearch(search)
        let done = app.buttons["picker-search-done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))

        let detail = app.buttons["picker-detail-\(exerciseID)"].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 5) && detail.isHittable)
        detail.tap()
        let detailStart = app.buttons[AXID.exerciseDetailStart].firstMatch
        XCTAssertTrue(detailStart.waitForExistence(timeout: 8))
        detailStart.tap()
        XCTAssertTrue(element("exercise-start-screen").waitForExistence(timeout: 10))
        let start = app.buttons["exercise-start-button"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
    }

    private func openPickerExercise(exerciseID: String, search: String) {
        openPickerSearch(search)
        let row = app.buttons["picker-row-\(exerciseID)"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
    }

    private func openPickerSearch(_ search: String) {
        navigateToActivity()
        let add = app.buttons["activity-toolbar-add"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        XCTAssertTrue(element("picker-root-list").waitForExistence(timeout: 10))
        let searchField = app.textFields["picker-search-field"].firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.tap()
        searchField.typeText(search)
    }

    private func assertOfferVisible() {
        XCTAssertTrue(element("workout-health-preparation").waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["workout-health-connect"].firstMatch.exists)
        XCTAssertTrue(app.buttons["workout-health-skip"].firstMatch.exists)
        XCTAssertFalse(app.buttons["workout-health-start"].firstMatch.exists)
    }

    private func capture(_ name: String) {
        if VisualAudit.isEnabled {
            VisualAudit.capture(name)
        } else {
            addScreenshotAttachment(named: name)
        }
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }
}
