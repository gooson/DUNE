@preconcurrency import XCTest

@MainActor
final class ExerciseFormCoachUITests: SeededUITestBaseCase {
    private let currentReportID = "F0C00000-0000-4000-8000-000000000002"
    private let priorReportID = "F0C00000-0000-4000-8000-000000000001"
    override var initialTabSelectionArgument: String? { "wellness" }
    override var additionalLaunchArguments: [String] {
        ["--ui-form-coach-fixture", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    private func openCoach() {
        navigateToWellness()
        XCTAssertTrue(app.waitAndTapToolbarAction("Add record"))
        let action = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@",
                                                      "wellness-menu-realtime-posture", "Realtime Analysis")).firstMatch
        XCTAssertTrue(action.waitForExistence(timeout: 5))
        action.tap()
        XCTAssertTrue(app.buttons["realtime-exercise-picker-button"].waitForExistence(timeout: 10))
    }

    private func openReport(id: String) {
        openCoach()
        app.buttons["form-coach-library"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["form-coach-report-library"].firstMatch.waitForExistence(timeout: 5))
        let row = app.buttons["form-library-report-\(id)"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.descendants(matching: .any)["form-report-summary"].firstMatch.waitForExistence(timeout: 5))
    }

    private func openCurrentReport() { openReport(id: currentReportID) }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testCameraFallbackAndExercisePicker() {
        openCoach()
        let fallback = app.descendants(matching: .any)["realtime-camera-unavailable"].firstMatch
        XCTAssertTrue(fallback.waitForExistence(timeout: 10))
        app.buttons["realtime-camera-retry"].tap()
        XCTAssertTrue(fallback.waitForExistence(timeout: 5))
        let picker = app.buttons["realtime-exercise-picker-button"]
        picker.tap()
        let squat = app.buttons["posture-exercise-barbell-squat"]
        XCTAssertTrue(squat.waitForExistence(timeout: 5))
        squat.tap()
        XCTAssertEqual(picker.value as? String, "barbell-squat")
        picker.tap()
        XCTAssertTrue(squat.waitForExistence(timeout: 5) && squat.isSelected)
        capture("Form Coach camera unavailable and squat selected")
    }

    func testReportLibrarySummaryAndRepetitionReplay() {
        openCurrentReport()
        let repetitions = app.descendants(matching: .any)["form-report-reps"].firstMatch
        XCTAssertEqual(repetitions.value as? String, "3")
        XCTAssertEqual(app.staticTexts["form-report-score"].label, "84")
        capture("Form Coach saved report summary three reps")
        for number in 1...3 {
            let card = app.buttons["form-report-rep-\(number)"].firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: 5))
        }
        app.buttons["form-report-rep-1"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["form-replay-screen"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["form-replay-play"].exists)
        for number in 1...3 {
            let rep = app.buttons["form-replay-rep-\(number)"].firstMatch
            XCTAssertTrue(rep.waitForExistence(timeout: 5))
            rep.tap()
            XCTAssertEqual(app.staticTexts["form-replay-selected-rep"].label, "Rep \(number)")
        }
        capture("Form Coach replay third rep with retained video")
    }

    func testPlaybackControlsAndScrubber() {
        openCurrentReport()
        app.buttons["form-report-rep-1"].tap()
        let play = app.buttons["form-replay-play"].firstMatch
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        let skeleton = app.buttons["form-replay-skeleton"].firstMatch
        XCTAssertTrue(skeleton.isSelected)
        skeleton.tap()
        XCTAssertFalse(skeleton.isSelected)
        skeleton.tap()
        XCTAssertTrue(skeleton.isSelected)
        let path = app.buttons["form-replay-path-toggle"].firstMatch
        XCTAssertTrue(path.isEnabled)
        path.tap()
        XCTAssertTrue(path.isSelected)
        let rate = app.buttons["form-replay-rate"].firstMatch
        XCTAssertEqual(rate.label, "Playback speed")
        rate.tap()
        XCTAssertTrue(rate.isEnabled)
        let slider = app.sliders["form-replay-scrubber"].firstMatch
        XCTAssertTrue(slider.exists)
        slider.adjust(toNormalizedSliderPosition: 0.5)
        XCTAssertNotEqual(app.staticTexts["form-replay-position"].label, "0.50 s")
        app.buttons["form-replay-previous"].tap()
        app.buttons["form-replay-next"].tap()
        app.buttons["form-replay-rep-2"].tap()
        XCTAssertEqual(app.staticTexts["form-replay-selected-rep"].label, "Rep 2")
        let start = app.buttons["form-replay-start"].firstMatch
        if !start.isHittable { app.swipeUp() }
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        XCTAssertEqual(app.staticTexts["form-replay-position"].label, "2.00 s")
        if !play.isHittable { app.swipeDown() }
        capture("Form Coach replay controls and second rep")
        play.tap()
        XCTAssertEqual(play.label, "Pause")
        play.tap()
        XCTAssertEqual(play.label, "Play")
    }

    func testPriorReportWithoutVideo() {
        openReport(id: priorReportID)
        app.buttons["form-report-rep-1"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["form-replay-no-video"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["form-replay-play"].exists)
        capture("Form Coach saved report without video")
    }

    func testPreviousSetAndMissingCalibration() {
        openCurrentReport()
        app.buttons["form-report-compare"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["form-report-comparison"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["No previous set"].exists)
        capture("Form Coach previous set comparison")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["form-report-barbell"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["form-report-path"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Speed is unavailable without a tracked and calibrated barbell."].exists)
        XCTAssertTrue(app.buttons["form-report-calibrate"].exists)
        capture("Form Coach barbell path without calibration")
    }

    func testDeleteSavedReportPersistsInLibrary() {
        openCurrentReport()
        app.buttons["form-report-delete"].tap()
        let delete = app.buttons["Delete"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        XCTAssertFalse(app.buttons["form-library-report-\(currentReportID)"].waitForExistence(timeout: 3))
        capture("Form Coach library after report deletion")
    }

    func testVideoImportAndSaveStandaloneAnalysis() throws {
        openCoach()
        let album = app.buttons["form-coach-album"].firstMatch
        XCTAssertTrue(album.isEnabled)
        album.tap()
        let photos = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", ["Photos", "Photo Library", "사진", "사진 보관함"])).firstMatch
        XCTAssertTrue(photos.waitForExistence(timeout: 10))
        capture("Form Coach native video picker")
        guard app.frame.width < 600 else { throw XCTSkip("Native photo picker grid requires phone width") }
        let tile = app.frame.width / 3
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: tile / 2, dy: photos.frame.maxY + tile / 2)).tap()
        let summary = app.descendants(matching: .any)["form-report-summary"].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 120), "A preloaded simulator video must open through the native picker")
        capture("Form Coach imported video analysis")
        app.buttons["form-report-save"].tap()
        let keep = app.switches["form-link-keep-video"].firstMatch
        XCTAssertTrue(keep.waitForExistence(timeout: 5))
        keep.tap()
        XCTAssertEqual(keep.value as? String, "0")
        capture("Form Coach save analysis without video")
        app.buttons["form-link-save"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["form-report-saved"].firstMatch.waitForExistence(timeout: 15))
        app.buttons["form-report-done"].tap()
        XCTAssertTrue(app.buttons["form-coach-library"].waitForExistence(timeout: 10))
        app.buttons["form-coach-library"].tap()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "form-library-report-"))
        XCTAssertGreaterThanOrEqual(rows.count, 3)
        rows.firstMatch.tap()
        XCTAssertTrue(summary.waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["form-report-saved"].firstMatch.exists)
    }
}
