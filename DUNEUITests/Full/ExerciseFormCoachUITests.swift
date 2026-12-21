@preconcurrency import XCTest

@MainActor
final class ExerciseFormCoachUITests: SeededUITestBaseCase {
    private let currentReportID = "F0C00000-0000-4000-8000-000000000002"
    private let priorReportID = "F0C00000-0000-4000-8000-000000000001"
    private let linkedWorkoutID = "F0C00000-0000-4000-8000-000000000003"
    override var initialTabSelectionArgument: String? { "wellness" }
    override var additionalLaunchArguments: [String] {
        let cameraLayout = name.contains("PhoneWatchConnectionSheet")
        return ["--ui-form-coach-fixture", "-AppleLanguages", cameraLayout ? "(ko)" : "(en)",
                "-AppleLocale", cameraLayout ? "ko_KR" : "en_US"] +
            (name.contains("AnalysisError") ? ["--ui-form-coach-fail-analysis"] : [])
    }

    private func openCoach() {
        navigateToWellness()
        XCTAssertTrue(app.waitAndTapToolbarAction("wellness-toolbar-add"))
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
        capture("Form Coach camera fallback and recording controls")
        let picker = app.buttons["realtime-exercise-picker-button"]
        picker.tap()
        let press = app.buttons["posture-exercise-push-press"]
        if !press.isHittable { app.swipeUp() }
        XCTAssertTrue(press.waitForExistence(timeout: 5))
        press.tap()
        XCTAssertEqual(picker.value as? String, "push-press")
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
        let summary = app.scrollViews["form-report-summary"].firstMatch
        let firstRep = app.buttons["form-report-rep-1"].firstMatch
        let footer = app.buttons["form-report-done"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("form-report-rep-1", in: summary, maxMoves: 6))
        for _ in 0..<3 where footer.exists && firstRep.frame.maxY >= footer.frame.minY { summary.swipeUp() }
        XCTAssertTrue(firstRep.isHittable)
        firstRep.tap()
        XCTAssertTrue(app.descendants(matching: .any)["form-replay-screen"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["form-replay-play"].exists)
        let replay = app.scrollViews["form-replay-screen"].firstMatch
        for number in 1...3 {
            let rep = app.buttons["form-replay-rep-\(number)"].firstMatch
            XCTAssertTrue(rep.waitForExistence(timeout: 5))
            XCTAssertTrue(app.revealFullyVisible("form-replay-rep-\(number)", in: replay, maxMoves: 6))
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
        XCTAssertEqual(rate.value as? String, "0.5×")
        let slider = app.sliders["form-replay-scrubber"].firstMatch
        XCTAssertTrue(slider.exists)
        slider.adjust(toNormalizedSliderPosition: 0.5)
        XCTAssertNotEqual(app.staticTexts["form-replay-position"].label, "0.50 s")
        app.buttons["form-replay-previous"].tap()
        app.buttons["form-replay-next"].tap()
        app.buttons["form-replay-rep-2"].tap()
        XCTAssertEqual(app.staticTexts["form-replay-selected-rep"].label, "Rep 2")
        let start = app.buttons["form-replay-start"].firstMatch
        let replay = app.scrollViews["form-replay-screen"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("form-replay-start", in: replay, maxMoves: 5))
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        XCTAssertEqual(app.staticTexts["form-replay-position"].label, "2.00 s")
        XCTAssertTrue(app.revealFullyVisible("form-replay-play", in: replay, maxMoves: 5))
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
        let summary = app.scrollViews["form-report-summary"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("form-report-compare", in: summary, maxMoves: 6))
        let compare = app.buttons["form-report-compare"].firstMatch
        let footer = app.buttons["form-report-done"].firstMatch
        for _ in 0..<3 where footer.exists && compare.frame.maxY >= footer.frame.minY { summary.swipeUp() }
        XCTAssertTrue(compare.isHittable)
        compare.tap()
        XCTAssertTrue(app.descendants(matching: .any)["form-report-comparison"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["No previous set"].exists)
        capture("Form Coach previous set comparison")
        let navBack = app.navigationBars["Previous Set"].buttons["BackButton"].firstMatch
        let toolbarBack = app.toolbars.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@", "BackButton", "Back")).firstMatch
        let back = navBack.exists ? navBack : toolbarBack
        XCTAssertTrue(back.waitForExistence(timeout: 5) && back.isHittable)
        back.tap()
        XCTAssertTrue(app.revealFullyVisible("form-report-barbell", in: summary, maxMoves: 6))
        let barbell = app.buttons["form-report-barbell"].firstMatch
        for _ in 0..<3 where footer.exists && barbell.frame.maxY >= footer.frame.minY { summary.swipeUp() }
        XCTAssertTrue(barbell.isHittable)
        barbell.tap()
        XCTAssertTrue(app.descendants(matching: .any)["form-report-path"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Speed is unavailable without a tracked and calibrated barbell."].exists)
        XCTAssertTrue(app.buttons["form-report-calibrate"].exists)
        capture("Form Coach barbell path without calibration")
        app.buttons["form-report-calibrate"].tap()
        let region = app.descendants(matching: .any)["form-calibration-region"].firstMatch
        XCTAssertTrue(region.waitForExistence(timeout: 10))
        let apply = app.buttons["form-calibration-apply"].firstMatch
        XCTAssertFalse(apply.isEnabled)
        let from = region.coordinate(withNormalizedOffset: CGVector(dx: 0.42, dy: 0.42))
        let to = region.coordinate(withNormalizedOffset: CGVector(dx: 0.58, dy: 0.58))
        from.press(forDuration: 0.1, thenDragTo: to)
        XCTAssertTrue(apply.isEnabled)
        capture("Form Coach barbell calibration selection")
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["form-report-path"].firstMatch.exists)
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

    private func selectNativeVideo() throws {
        let album = app.buttons["form-coach-album"].firstMatch
        XCTAssertTrue(album.isEnabled)
        album.tap()
        let photos = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", ["Videos", "비디오", "동영상"])).firstMatch
        XCTAssertTrue(photos.waitForExistence(timeout: 10))
        capture("Form Coach native video picker")
        let video = app.images.matching(NSPredicate(format: "identifier == %@ AND label BEGINSWITH %@", "PXGGridLayout-Info", "Video")).firstMatch
        XCTAssertTrue(video.waitForExistence(timeout: 10), "The seeded video thumbnail must be visible")
        video.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    func testVideoImportAndSaveStandaloneAnalysis() throws {
        openCoach()
        try selectNativeVideo()
        let summary = app.descendants(matching: .any)["form-report-summary"].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 120), "A preloaded simulator video must open through the native picker")
        capture("Form Coach imported video analysis")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(summary.waitForExistence(timeout: 10), "An unsaved report should remain available after returning to the app")
        app.buttons["form-report-change-exercise"].tap()
        let squat = app.buttons["form-report-exercise-barbell-squat"].firstMatch
        XCTAssertTrue(squat.waitForExistence(timeout: 5))
        squat.tap()
        app.buttons["form-report-save"].tap()
        let keep = app.switches["form-link-keep-video"].firstMatch
        XCTAssertTrue(keep.waitForExistence(timeout: 5))
        XCTAssertEqual(keep.value as? String, "1")
        keep.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        let switchedOff = NSPredicate(format: "value == %@", "0")
        XCTAssertTrue(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: switchedOff, object: keep)], timeout: 5) == .completed)
        capture("Form Coach save analysis without video")
        app.buttons["form-link-save"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["form-report-saved"].firstMatch.waitForExistence(timeout: 15))
        app.buttons["form-report-done"].tap()
        XCTAssertTrue(app.buttons["form-coach-library"].waitForExistence(timeout: 10))
        app.buttons["form-coach-library"].tap()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "form-library-report-"))
        XCTAssertGreaterThanOrEqual(rows.count, 3)
        let stored = rows.firstMatch
        XCTAssertTrue(stored.label.contains("Analysis only"))
        XCTAssertFalse(stored.label.contains("Video retained"))
        stored.tap()
        XCTAssertTrue(summary.waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["form-report-saved"].firstMatch.exists)
        XCTAssertEqual(app.descendants(matching: .any)["form-report-reps"].firstMatch.value as? String, "0")
        XCTAssertFalse(app.buttons["form-report-rep-1"].exists)
    }

    func testAnalysisErrorRetryCancellation() throws {
        openCoach()
        try selectNativeVideo()
        let retry = app.buttons["form-coach-retry"].firstMatch
        XCTAssertTrue(retry.waitForExistence(timeout: 30))
        capture("Form Coach analysis processing failure")
        retry.tap()
        XCTAssertTrue(retry.waitForExistence(timeout: 30))
        app.buttons["form-coach-cancel-analysis"].tap()
        XCTAssertTrue(app.buttons["form-coach-album"].waitForExistence(timeout: 8))
        XCTAssertFalse(retry.exists)
    }

    func testLinkedWorkoutOpensSavedAnalysis() {
        navigateToActivity()
        let row = app.buttons["activity-recent-workout-\(linkedWorkoutID)"].firstMatch
        let activity = app.scrollViews["activity-root-scroll"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("activity-recent-workout-\(linkedWorkoutID)", in: activity, maxMoves: 6))
        XCTAssertTrue(row.waitForExistence(timeout: 8))
        row.tap()
        let detail = app.scrollViews["exercise-session-detail-scroll"].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 8))
        let reportID = "exercise-form-report-\(currentReportID)"
        XCTAssertTrue(app.revealFullyVisible(reportID, in: detail, maxMoves: 8))
        capture("Form Coach linked workout record")
        app.buttons[reportID].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["form-report-summary"].firstMatch.waitForExistence(timeout: 8))
        XCTAssertEqual(app.staticTexts["form-report-score"].label, "84")
    }

    func testPhoneWatchConnectionSheet() {
        openCoach()
        let album = app.buttons["form-coach-album"].firstMatch
        let record = app.buttons["form-coach-record"].firstMatch
        let reports = app.buttons["form-coach-library"].firstMatch
        let watch = app.buttons["form-coach-watch"].firstMatch
        XCTAssertTrue(album.waitForExistence(timeout: 5))
        XCTAssertTrue(record.exists && reports.exists && watch.exists)
        XCTAssertTrue(album.label.contains("앨범"))
        XCTAssertTrue(reports.label.contains("리포트"))
        XCTAssertEqual(album.frame.midY, record.frame.midY, accuracy: 2)
        XCTAssertEqual(reports.frame.midY, record.frame.midY, accuracy: 2)
        XCTAssertEqual(record.frame.midX - album.frame.midX,
                       reports.frame.midX - record.frame.midX, accuracy: 2)
        XCTAssertGreaterThanOrEqual(album.frame.height, 44)
        XCTAssertGreaterThanOrEqual(reports.frame.height, 44)
        XCTAssertGreaterThanOrEqual(watch.frame.height, 44)
        XCTAssertLessThan(watch.frame.maxY, record.frame.minY)
        XCTAssertTrue(watch.isHittable)
        capture("Form Coach aligned camera actions")
        watch.tap()
        let continueButton = app.buttons["form-coach-watch-continue"].firstMatch
        XCTAssertTrue(continueButton.waitForExistence(timeout: 5))
        capture("Form Coach iPhone Watch connection")
        continueButton.tap()
        XCTAssertTrue(reports.waitForExistence(timeout: 5))
        reports.tap()
        XCTAssertTrue(app.descendants(matching: .any)["form-coach-report-library"].firstMatch.waitForExistence(timeout: 5))
    }
}
