import XCTest

@MainActor
final class WatchWorkoutStartSmokeTests: WatchUITestBaseCase {
    func testStrengthWorkoutCanStartFromQuickStartList() throws {
        startFixtureStrengthWorkout()
    }

    func testStrengthWorkoutShowsInputAndMetricsSurfaces() throws {
        startFixtureStrengthWorkout()
        XCTAssertTrue(elementExists(WatchAXID.setInputScreen, timeout: 5))
        dismissSetInputSheetIfNeeded()
        XCTAssertTrue(elementExists(WatchAXID.sessionMetricsScreen, timeout: 5))
        XCTAssertTrue(elementExists(WatchAXID.sessionMetricsCompleteSetButton, timeout: 5))
        addScreenshotAttachment(named: defaultArtifactName(suffix: "active-strength-metrics"))
    }

    func testActiveStrengthWorkoutOpensScrollableExerciseNote() throws {
        relaunchApp(withAdditionalArguments: ["--ui-watch-exercise-note", "--ui-watch-recent-card"])
        ensureHomeVisible()
        XCTAssertTrue(tapElement("watch-home-card-recent-ui-test-squat"))
        XCTAssertTrue(elementExists(WatchAXID.workoutPreviewScreen, timeout: 5))
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewStartButton, timeout: 5))
        dismissSetInputSheetIfNeeded()
        XCTAssertTrue(elementExists(WatchAXID.sessionMetricsScreen, timeout: 5))

        let noteButton = app.descendants(matching: .any)[WatchAXID.sessionExerciseNoteButton].firstMatch
        XCTAssertTrue(noteButton.waitForExistence(timeout: 5))
        addScreenshotAttachment(named: defaultArtifactName(suffix: "strength-note-preview"))
        noteButton.tap()

        let noteScreen = app.descendants(matching: .any)[WatchAXID.sessionExerciseNoteScreen].firstMatch
        XCTAssertTrue(noteScreen.waitForExistence(timeout: 5))
        let noteText = app.descendants(matching: .any)[WatchAXID.sessionExerciseNoteText].firstMatch
        XCTAssertTrue(noteText.waitForExistence(timeout: 5))
        XCTAssertTrue(noteText.label.contains("Finish with full range."))
        noteScreen.swipeUp()
        addScreenshotAttachment(named: defaultArtifactName(suffix: "strength-note-scrolled"))
    }
}
