import XCTest

@MainActor
final class WatchWorkoutFlowSmokeTests: WatchUITestBaseCase {
    func testCaptureDiscoveryDesignMap() throws {
        XCTAssertTrue(elementExists(WatchAXID.homeRoot, timeout: 8))
        XCTAssertTrue(tapElement("watch-home-posture-settings"))
        captureDesignState("G01", visible: "watch-posture-settings")
        let postureToggle = app.switches["watch-posture-monitor-toggle"].firstMatch
        XCTAssertTrue(postureToggle.waitForExistence(timeout: 5))
        postureToggle.tap()
        captureDesignState("G02", visible: "watch-posture-reminder-picker")
        app.swipeUp()
        captureDesignState("G03", visible: "watch-posture-today-header")

        launchApp(with: LaunchConfiguration(scenario: .defaultSeeded))
        openAllExercises()
        XCTAssertTrue(elementExists(WatchAXID.quickStartCategoryPicker, timeout: 5))
        XCTAssertTrue(tapElement(WatchAXID.quickStartCategoryPicker))
        addScreenshotAttachment(named: "watch-design-map-D03")
    }

    func testCaptureEmptyLibraryDesignMap() throws {
        launchApp(with: LaunchConfiguration(scenario: .empty))
        XCTAssertTrue(elementExists(WatchAXID.homeAllExercisesCard, timeout: 8))
        captureDesignState("H04", visible: WatchAXID.homeAllExercisesCard)
        XCTAssertTrue(tapElement(WatchAXID.homeAllExercisesCard))
        captureDesignState("D05", visible: "watch-quickstart-empty-title")
    }

    func testMachineAliasOpensWatchPreview() throws {
        relaunchApp(withAdditionalArguments: ["--ui-watch-machine-search"])
        openAllExercises()
        let id = "watch-quickstart-exercise-preacher-curl-machine"
        let curl = try XCTUnwrap(findQuickStartExercise(identifier: id))
        XCTAssertFalse(app.buttons[WatchAXID.quickStartExerciseSquat].exists)
        captureDesignState("D02-machine", visible: id)
        curl.tap()
        captureDesignState("P01-machine", visible: WatchAXID.workoutPreviewStartButton)
    }

    func testCaptureSearchDesignMap() throws {
        openAllExercises()
        let search = app.textFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        addScreenshotAttachment(named: "watch-design-map-D02")
    }

    func testCaptureNoResultsDesignMap() throws {
        relaunchApp(withAdditionalArguments: ["--ui-watch-no-search-results"])
        openAllExercises()
        app.swipeUp()
        captureDesignState("D04", visible: "watch-quickstart-no-results")
    }

    func testCaptureRepsAndDurationDesignMap() throws {
        openAllExercises()
        guard let crunch = findQuickStartExercise(identifier: WatchAXID.quickStartExerciseCrunch) else {
            XCTFail("Fixture crunch must be reachable")
            return
        }
        crunch.tap()
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewStartButton))
        captureDesignState("S05", visible: "watch-set-input-reps-increment")
        let toggle = app.switches["watch-set-input-added-weight"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        let nestedSwitch = toggle.switches.firstMatch
        (nestedSwitch.exists ? nestedSwitch : toggle).tap()
        captureDesignState("S15", visible: "watch-set-input-weight-increment")
        dismissSetInputSheetIfNeeded()
        captureDesignState("S02", visible: WatchAXID.sessionMetricsScreen)

        launchApp(with: LaunchConfiguration(scenario: .defaultSeeded))
        openAllExercises()
        guard let plank = findQuickStartExercise(identifier: WatchAXID.quickStartExercisePlank) else {
            XCTFail("Fixture plank must be reachable")
            return
        }
        plank.tap()
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewStartButton))
        captureDesignState("S03", visible: WatchAXID.sessionMetricsScreen)
    }

    func testCaptureEmptyHomeDesignMap() throws {
        launchApp(with: LaunchConfiguration(scenario: .empty,
                                           additionalArguments: ["--ui-watch-home-empty"]))
        captureDesignState("H05", visible: WatchAXID.homeBrowseAllLink)
    }

    func testCaptureSyncFailureDesignMap() throws {
        launchApp(with: LaunchConfiguration(scenario: .empty,
                                           additionalArguments: ["--ui-watch-sync-failed"]))
        XCTAssertTrue(tapElement(WatchAXID.homeAllExercisesCard))
        captureDesignState("D06", visible: "watch-sync-failed")
    }

    func testCaptureDurationInputDesignMap() throws {
        relaunchApp(withAdditionalArguments: ["--ui-watch-duration-input"])
        openAllExercises()
        guard let plank = findQuickStartExercise(identifier: WatchAXID.quickStartExercisePlank) else {
            XCTFail("Fixture plank must be reachable")
            return
        }
        plank.tap()
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewStartButton))
        captureDesignState("S06", visible: WatchAXID.setInputScreen)
    }

    func testCaptureNextExerciseDesignMap() throws {
        launchApp(with: LaunchConfiguration(scenario: .responsiveLayout,
                                           additionalArguments: [
                                               "--ui-watch-design-routine", "-workoutBackupIncomplete", "NO"
                                           ]))
        XCTAssertTrue(tapElement("watch-home-card-routine-00000000-0000-4000-8000-000000000001"))
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewStartButton))
        for index in 1...3 {
            dismissSetInputSheetIfNeeded()
            XCTAssertTrue(tapElement(WatchAXID.sessionMetricsCompleteSetButton))
            if index < 3 {
                skipRestTimer()
            }
        }
        let finish = app.buttons.matching(
            NSPredicate(format: "label IN %@", WatchAXID.sessionMetricsLastSetFinishLabels)
        ).firstMatch
        XCTAssertTrue(tapElement(WatchAXID.sessionMetricsLastSetFinish))
        XCTAssertTrue(finish.waitForNonExistence(timeout: 5), "All Sets Done must dismiss first")
        let transition = app.descendants(matching: .any)[WatchAXID.sessionMetricsNextExercise].firstMatch
        XCTAssertTrue(transition.waitForExistence(timeout: 5))
        let start = app.buttons[WatchAXID.sessionMetricsNextExerciseStart].firstMatch
        XCTAssertTrue(
            XCTWaiter.wait(
                for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: start)],
                timeout: 5
            ) == .completed,
            "Start must be tappable before capturing the next exercise"
        )
        XCTAssertFalse(app.buttons[WatchAXID.sessionMetricsCompleteSetButton].firstMatch.exists)
        addScreenshotAttachment(named: "watch-design-map-S14")
        start.tap()
        XCTAssertTrue(elementExists(WatchAXID.setInputScreen, timeout: 5))
    }

    func testCaptureNowPlayingDesignMap() throws {
        startFixtureStrengthWorkout()
        dismissSetInputSheetIfNeeded()
        XCUIDevice.shared.rotateDigitalCrown(delta: 1.5)
        XCTAssertTrue(elementExists(WatchAXID.sessionPagingRoot, timeout: 5))
        addScreenshotAttachment(named: "watch-design-map-X07")
    }

    func testCaptureCardioNoMovementDesignMap() throws {
        captureCardioPrompt(exerciseID: "running", argument: "--ui-watch-cardio-soft-nudge", code: "C08")
    }

    func testCaptureCardioAutoEndDesignMap() throws {
        captureCardioPrompt(exerciseID: "running", argument: "--ui-watch-cardio-auto-end", code: "C09")
    }

    func testStairWorkoutContinuesWithoutPromptDesignMap() throws {
        launchApp(with: LaunchConfiguration(
            scenario: .responsiveLayout,
            additionalArguments: ["--ui-watch-home-empty", "--ui-watch-stair-exit-regression",
                                  "-workoutBackupIncomplete", "NO"]
        ))
        openAllExercises()
        guard let exercise = findQuickStartExercise(identifier: "watch-quickstart-exercise-stair-climber") else {
            XCTFail("Stair climber fixture must be reachable")
            return
        }
        exercise.tap()
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewCardioIndoorButton))

        let elapsed = app.staticTexts["watch-cardio-elapsed-time"].firstMatch
        XCTAssertTrue(elapsed.waitForExistence(timeout: 10))
        let initialTime = elapsed.label
        let initialComponents = initialTime.split(separator: ":").compactMap { Int($0) }
        XCTAssertEqual(initialComponents.count, 2)
        XCTAssertGreaterThanOrEqual(initialComponents[0] * 60 + initialComponents[1], 120)
        let advanced = expectation(for: NSPredicate(format: "label != %@", initialTime), evaluatedWith: elapsed)
        wait(for: [advanced], timeout: 5)
        XCTAssertFalse(app.staticTexts["계단 운동을 마칠까요?"].firstMatch.exists)
        addScreenshotAttachment(named: "watch-design-map-C10")
    }

    func testStairFloorEstimateAppearsDuringWorkoutAndInSummary() throws {
        startStairZoneWorkout(arguments: ["--ui-watch-stair-floor-estimate"])

        let liveCount = app.descendants(matching: .any)["watch-cardio-stair-floor-count"].firstMatch
        for _ in 0..<3 where !liveCount.exists { app.swipeLeft() }
        XCTAssertTrue(liveCount.waitForExistence(timeout: 5))
        let elapsed = app.staticTexts["watch-cardio-elapsed-time"].firstMatch
        let clock = elapsed.label.split(separator: ":").compactMap { Int($0) }
        XCTAssertEqual(clock.count, 2)
        let activeSeconds = clock.reduce(0) { $0 * 60 + $1 }
        let expected = Double(activeSeconds) * 89 / (60 * 16.25)
        let liveFloors = try XCTUnwrap(Int(accessibleMetricText(liveCount).filter(\.isNumber)))
        XCTAssertEqual(Double(liveFloors), expected, accuracy: 1)
        XCTAssertTrue(app.staticTexts["PowerMill levels"].firstMatch.exists)
        addScreenshotAttachment(named: "watch-stair-floor-live-estimate")

        for _ in 0..<4 { app.swipeRight() }
        let pauseResume = app.buttons[WatchAXID.sessionControlsPauseResumeButton].firstMatch
        XCTAssertTrue(tapElement(WatchAXID.sessionControlsPauseResumeButton))
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label == %@", "Resume"),
                object: pauseResume
            )], timeout: 5),
            .completed
        )
        XCTAssertTrue(tapElement(WatchAXID.sessionControlsEndButton))
        let endConfirm = app.buttons.matching(
            NSPredicate(format: "label IN %@", ["End Workout", "운동 종료", "ワークアウトを終了"])
        ).firstMatch
        XCTAssertTrue(endConfirm.waitForExistence(timeout: 5))
        endConfirm.tap()
        if elementExists(WatchAXID.sessionSummaryEffortSheet, timeout: 5) {
            XCTAssertTrue(tapElement(WatchAXID.sessionSummaryEffortDoneButton))
        }
        XCTAssertTrue(elementExists(WatchAXID.sessionSummaryScreen, timeout: 8))

        let summaryCount = app.descendants(matching: .any)["watch-summary-stair-floor-count"].firstMatch
        let done = app.buttons[WatchAXID.sessionSummaryDoneButton].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        for _ in 0..<5 where !(summaryCount.exists && summaryCount.isHittable
            && summaryCount.frame.maxY <= done.frame.minY) { app.swipeUp() }
        XCTAssertTrue(summaryCount.exists && summaryCount.isHittable)
        XCTAssertLessThanOrEqual(summaryCount.frame.maxY, done.frame.minY,
                                 "The floor row should clear the fixed Done button")
        let summaryFloors = try XCTUnwrap(Int(accessibleMetricText(summaryCount).filter(\.isNumber)))
        XCTAssertGreaterThanOrEqual(summaryFloors, liveFloors)
        XCTAssertLessThanOrEqual(summaryFloors, liveFloors + 3)
        XCTAssertTrue(app.staticTexts["PowerMill levels"].firstMatch.exists)
        addScreenshotAttachment(named: "watch-stair-floor-summary-estimate")

        let saveStatus = app.staticTexts[WatchAXID.sessionSummarySaveStatus].firstMatch
        let saved = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label IN %@", ["Saved", "저장됨", "保存済み"]),
            object: saveStatus
        )
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 15), .completed)
        let edit = app.buttons["watch-summary-stair-floor-edit"].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.tap()
        XCTAssertTrue(elementExists("watch-stair-floor-input", timeout: 5))
        addScreenshotAttachment(named: "watch-stair-floor-editor")
    }

    func testStairFTMSLastValueKeepsWatchElapsedAndHeartRate() throws {
        startStairZoneWorkout(arguments: [
            "--ui-watch-six-zones", "--ui-watch-ftms-disconnected", "--ui-watch-stair-floor-estimate"
        ])

        let floors = app.descendants(matching: .any)["watch-cardio-stair-floor-count"].firstMatch
        XCTAssertTrue(floors.waitForExistence(timeout: 5))
        for _ in 0..<3 where !floors.isHittable { app.swipeLeft() }
        XCTAssertTrue(floors.isHittable, "Machine floors should be visible before capture")
        let estimate = try XCTUnwrap(Int(accessibleMetricText(floors).filter(\.isNumber)))
        XCTAssertTrue((54...59).contains(estimate), "Expected the live 10-minute level estimate")
        XCTAssertTrue(app.staticTexts["PowerMill levels"].firstMatch.exists)

        let status = app.descendants(matching: .any)["watch-machine-connection-status"].firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        XCTAssertTrue(status.label.contains("Link lost"))
        XCTAssertTrue(status.label.contains("Last"))
        XCTAssertTrue(status.label.contains("52"))
        XCTAssertLessThanOrEqual(status.frame.maxY, app.frame.maxY)
        XCTAssertTrue(app.buttons["watch-machine-reconnect"].firstMatch.exists)

        let elapsed = app.staticTexts["watch-cardio-elapsed-time"].firstMatch
        let heartRate = app.staticTexts["watch-cardio-main-heart-rate-value"].firstMatch
        XCTAssertTrue(elapsed.waitForExistence(timeout: 5))
        XCTAssertTrue(heartRate.waitForExistence(timeout: 5))
        XCTAssertTrue(accessibleMetricText(heartRate).contains("135"),
                      "Machine data must not replace Watch heart rate")
        let initialElapsed = elapsed.label
        let advanced = expectation(for: NSPredicate(format: "label != %@", initialElapsed), evaluatedWith: elapsed)
        wait(for: [advanced], timeout: 5)
        addScreenshotAttachment(named: "watch-design-map-C10-ftms-last-value")
    }

    func testCardioAlertDoesNotPauseElapsedTime() throws {
        launchApp(with: LaunchConfiguration(
            scenario: .responsiveLayout,
            additionalArguments: ["--ui-watch-home-empty", "--ui-watch-cardio-soft-nudge"]
        ))
        openAllExercises()
        guard let exercise = findQuickStartExercise(identifier: "watch-quickstart-exercise-running") else {
            XCTFail("Running fixture must be reachable")
            return
        }
        exercise.tap()
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewCardioIndoorButton))

        let alertTitle = app.staticTexts["움직임이 감지되지 않음"].firstMatch
        XCTAssertTrue(alertTitle.waitForExistence(timeout: 10))
        let shownAt = Date()
        let timePassed = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in Date().timeIntervalSince(shownAt) >= 3 },
            object: nil
        )
        XCTAssertEqual(XCTWaiter.wait(for: [timePassed], timeout: 5), .completed)

        XCTAssertTrue(tapElement("계속 운동"))
        let elapsed = app.staticTexts["watch-running-elapsed-value"].firstMatch
        XCTAssertTrue(elapsed.waitForExistence(timeout: 5))
        let components = accessibleMetricText(elapsed).split(separator: ":").compactMap { Int($0) }
        XCTAssertEqual(components.count, 2)
        XCTAssertGreaterThanOrEqual(components[0] * 60 + components[1], 3)
    }

    func testStairGPSExitReminderKeepsRecordingUntilUserChooses() throws {
        startStairGPSExitFixture()
        let title = app.staticTexts["계단 운동을 마칠까요?"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        addScreenshotAttachment(named: "watch-design-map-C19")

        // The regular inactivity countdown is 10s. This recommendation must outlive it.
        let shownAt = Date()
        let observation = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in Date().timeIntervalSince(shownAt) >= 12 },
            object: nil
        )
        XCTAssertEqual(XCTWaiter.wait(for: [observation], timeout: 15), .completed)
        XCTAssertTrue(title.exists)
        XCTAssertTrue(tapElement("계속 운동"))

        let elapsed = app.staticTexts["watch-cardio-elapsed-time"].firstMatch
        XCTAssertTrue(elapsed.waitForExistence(timeout: 5))
        let initialTime = elapsed.label
        let advanced = expectation(for: NSPredicate(format: "label != %@", initialTime), evaluatedWith: elapsed)
        wait(for: [advanced], timeout: 5)
        XCTAssertFalse(title.exists)
        XCTAssertTrue(elementExists("watch-cardio-main-metrics", timeout: 5))
        addScreenshotAttachment(named: "watch-stair-gps-exit-continued")
    }

    func testStairGPSExitReminderEndsOnlyOnExplicitAction() throws {
        startStairGPSExitFixture()
        XCTAssertTrue(app.staticTexts["계단 운동을 마칠까요?"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(tapElement("운동 종료"))
        XCTAssertTrue(elementExists(WatchAXID.sessionSummaryDoneButton, timeout: 10))
        XCTAssertFalse(elementExists("watch-cardio-main-metrics", timeout: 1))
    }

    private func startStairGPSExitFixture() {
        launchApp(with: LaunchConfiguration(
            scenario: .responsiveLayout,
            additionalArguments: ["--ui-watch-home-empty", "--ui-watch-stair-gps-exit"]
        ))
        openAllExercises()
        guard let exercise = findQuickStartExercise(identifier: "watch-quickstart-exercise-stair-climber") else {
            XCTFail("Stair climber fixture must be reachable")
            return
        }
        exercise.tap()
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewCardioIndoorButton))
    }

    private func captureCardioPrompt(exerciseID: String, argument: String, code: String) {
        launchApp(with: LaunchConfiguration(scenario: .responsiveLayout, additionalArguments: [argument]))
        openAllExercises()
        guard let exercise = findQuickStartExercise(identifier: "watch-quickstart-exercise-\(exerciseID)") else {
            XCTFail("Fixture \(exerciseID) must be reachable")
            return
        }
        exercise.tap()
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewCardioIndoorButton))
        let expectedTitle: String
        switch code {
        case "C08": expectedTitle = "움직임이 감지되지 않음"
        case "C09": expectedTitle = "운동을 곧 종료할까요?"
        default: XCTFail("Unsupported cardio prompt state: \(code)"); return
        }
        XCTAssertTrue(app.staticTexts[expectedTitle].firstMatch.waitForExistence(timeout: 10))
        addScreenshotAttachment(named: "watch-design-map-\(code)")
    }

    func testCaptureSavingDesignMap() throws {
        relaunchApp(withAdditionalArguments: ["--ui-watch-save-delay"])
        completeFixtureStrengthWorkoutToSummary()
        let status = app.staticTexts[WatchAXID.sessionSummarySaveStatus].firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 3))
        XCTAssertTrue(["Saving...", "저장 중...", "保存中..."].contains(status.label))
        addScreenshotAttachment(named: "watch-design-map-F05")
    }

    func testCaptureSaveErrorDesignMap() throws {
        relaunchApp(withAdditionalArguments: ["--ui-force-session-save-error", "--ui-watch-home-empty"])
        completeFixtureStrengthWorkoutToSummary()
        captureDesignState("F06", visible: "watch-session-summary-save-retry-button")
    }

    func testCaptureHomeCardsDesignMap() throws {
        launchApp(with: LaunchConfiguration(scenario: .responsiveLayout,
                                           additionalArguments: ["--ui-watch-design-routine", "--ui-watch-symbol-catalog"]))
        let routine = "watch-home-card-routine-00000000-0000-4000-8000-000000000001"
        captureDesignState("H01", visible: routine)

        launchApp(with: LaunchConfiguration(scenario: .defaultSeeded,
                                           additionalArguments: ["--ui-watch-recent-card", "--ui-watch-symbol-catalog"]))
        captureDesignState("H02", visible: "watch-home-card-recent-barbell-squat")

        launchApp(with: LaunchConfiguration(scenario: .responsiveLayout))
        app.swipeUp()
        let preferredCards = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "watch-home-card-preferred-")
        )
        let viewport = app.frame
        let preferredCard = preferredCards.allElementsBoundByIndex.first { card in
            viewport.contains(CGPoint(x: card.frame.midX, y: card.frame.midY)) && card.isHittable
        }
        XCTAssertNotNil(preferredCard)
        guard let preferredCard else { return }
        captureDesignState("H03", visible: preferredCard.identifier)
    }

    func testCaptureRoutineReorderDesignMap() throws {
        launchApp(with: LaunchConfiguration(scenario: .responsiveLayout,
                                           additionalArguments: ["--ui-watch-design-routine", "--ui-watch-strength-start-controls"]))
        XCTAssertTrue(tapElement("watch-home-card-routine-00000000-0000-4000-8000-000000000001"))
        XCTAssertTrue(tapElement("watch-workout-preview-reorder"))
        captureDesignState("P02", visible: "watch-workout-preview-move-down-0")
        XCTAssertTrue(tapElement("watch-workout-preview-reorder"))
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewStartButton))
        dismissSetInputSheetIfNeeded()
        openControlsPage()
        XCTAssertTrue(tapElement("watch-session-controls-reorder-button"))
        captureDesignState("X04", visible: "watch-exercise-reorder-screen")
    }

    func testCaptureRoundExerciseDesignMap() throws {
        launchApp(with: LaunchConfiguration(scenario: .responsiveLayout))
        openAllExercises()
        guard let circuit = findQuickStartExercise(identifier: "watch-quickstart-exercise-circuit") else {
            XCTFail("Fixture circuit must be reachable")
            return
        }
        circuit.tap()
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewStartButton))
        dismissSetInputSheetIfNeeded()
        captureDesignState("S17", visible: WatchAXID.sessionMetricsScreen)
    }

    func testCaptureCyclingDetailDesignMap() throws {
        captureCardioDetail(exerciseID: "cycling", code: "C05")
    }

    func testCaptureSwimmingDetailDesignMap() throws {
        captureCardioDetail(exerciseID: "swimming", code: "C06")
    }

    func testCaptureGenericCardioDetailDesignMap() throws {
        captureCardioDetail(exerciseID: "mixedCardio", code: "C07")
    }

    private func captureCardioDetail(exerciseID: String, code: String) {
        launchApp(with: LaunchConfiguration(scenario: .responsiveLayout))
        openAllExercises()
        guard let exercise = findQuickStartExercise(identifier: "watch-quickstart-exercise-\(exerciseID)") else {
            XCTFail("Fixture \(exerciseID) must be reachable")
            return
        }
        exercise.tap()
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewCardioIndoorButton))
        XCTAssertTrue(elementExists("watch-cardio-main-metrics", timeout: 10))
        for _ in 0..<2 { app.swipeLeft() }
        captureDesignState(code, visible: "watch-cardio-secondary")
    }

    func testCaptureRunningDesignMap() throws {
        launchApp(with: runningLaunchConfiguration())
        openRunningExerciseList()
        guard let running = findQuickStartExercise(identifier: "watch-quickstart-exercise-running") else {
            XCTFail("Fixture running must be reachable")
            return
        }
        running.tap()
        captureDesignState("P03", visible: WatchAXID.workoutPreviewCardioIndoorButton)
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewCardioIndoorButton))
        XCTAssertTrue(elementExists("watch-running-distance-metrics", timeout: 10))
        app.swipeLeft()
        captureDesignState("C01", visible: "watch-cardio-main-metrics")
        app.swipeLeft()
        captureDesignState("C03", visible: "watch-cardio-hr-zone")
        app.swipeLeft()
        captureDesignState("C04", visible: "watch-cardio-secondary")
        for _ in 0..<4 { app.swipeRight() }
        captureDesignState("X03", visible: WatchAXID.sessionControlsScreen)
        XCTAssertTrue(tapElement(WatchAXID.sessionControlsEndButton))
        let endConfirm = app.buttons.matching(NSPredicate(format: "label IN %@", ["End Workout", "운동 종료", "ワークアウトを終了"])).firstMatch
        XCTAssertTrue(endConfirm.waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "watch-design-map-X05")
        endConfirm.tap()
        if elementExists(WatchAXID.sessionSummaryEffortSheet, timeout: 5) {
            XCTAssertTrue(tapElement(WatchAXID.sessionSummaryEffortDoneButton))
        }
        captureDesignState("F02", visible: WatchAXID.sessionSummaryScreen)
    }

    private func captureEnvironment(named name: String) {
        let image = XCTAttachment(data: app.screenshot().pngRepresentation, uniformTypeIdentifier: "public.png")
        image.name = name
        image.lifetime = .keepAlways
        add(image)
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "AX-\(name)"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
    }

    func testRunningEnvironmentRoundTripAndSummary() throws {
        try startEnvironmentWorkout("running", mode: WatchAXID.workoutPreviewCardioIndoorButton)
        assertEnvironment("Indoor")
        switchEnvironment(confirm: false)
        assertEnvironment("Indoor")
        switchEnvironment()
        assertEnvironment("Outdoor")
        XCTAssertFalse(app.buttons["treadmill-incline-button"].exists)
        captureEnvironment(named: "watch-design-map-C14-running-outdoor")
        app.swipeLeft()
        XCTAssertTrue(elementExists("watch-cardio-main-metrics"))
        assertEnvironment("Outdoor")
        captureEnvironment(named: "watch-design-map-C01-running-outdoor")
        switchEnvironment()
        assertEnvironment("Indoor")
        captureEnvironment(named: "watch-design-map-C01-running-indoor")
        app.swipeRight()
        XCTAssertTrue(elementExists("watch-running-distance-metrics"))
        assertEnvironment("Indoor")
        XCTAssertTrue(app.buttons["treadmill-incline-button"].waitForExistence(timeout: 5))
        captureEnvironment(named: "watch-design-map-C14-running-indoor")
        finishEnvironmentWorkout(["Indoor", "Outdoor", "Indoor"])
    }

    func testRunningDistancePagePendingSwitchOnResume() throws {
        try startEnvironmentWorkout("running", mode: WatchAXID.workoutPreviewCardioIndoorButton)
        assertEnvironment("Indoor")
        toggleEnvironmentPause(expected: "Resume", page: "watch-running-distance-metrics")
        switchEnvironment()
        assertEnvironment("Outdoor on resume")
        captureEnvironment(named: "watch-design-map-C15-running-pending-outdoor")
        XCTAssertTrue(tapElement("watch-cardio-environment"))
        assertEnvironment("Indoor")
        switchEnvironment()
        toggleEnvironmentPause(expected: "Pause", page: "watch-running-distance-metrics")
        assertEnvironment("Outdoor")
        XCTAssertFalse(app.buttons["treadmill-incline-button"].exists)
        finishEnvironmentWorkout(["Indoor", "Outdoor"])
    }

    func testWalkingEnvironmentPendingCancelAndResume() throws {
        try startEnvironmentWorkout("walking", mode: WatchAXID.workoutPreviewCardioOutdoorButton)
        assertEnvironment("Outdoor")
        toggleEnvironmentPause(expected: "Resume")
        switchEnvironment()
        assertEnvironment("Indoor on resume")
        captureEnvironment(named: "watch-design-map-C01-walking-pending-indoor")
        XCTAssertTrue(tapElement("watch-cardio-environment"))
        assertEnvironment("Outdoor")
        switchEnvironment()
        assertEnvironment("Indoor on resume")
        toggleEnvironmentPause(expected: "Pause")
        assertEnvironment("Indoor")
        finishEnvironmentWorkout(["Outdoor", "Indoor"])
    }

    private func startEnvironmentWorkout(_ exercise: String, mode: String) throws {
        var configuration = runningLaunchConfiguration()
        // A previous simulated workout can leave the Health backup banner over the carousel.
        configuration.additionalArguments += ["-workoutBackupIncomplete", "NO"]
        if exercise == "walking" { configuration.additionalArguments.append("--ui-watch-treadmill-walking") }
        launchApp(with: configuration)
        openRunningExerciseList()
        let item = try XCTUnwrap(findQuickStartExercise(identifier: "watch-quickstart-exercise-\(exercise)"))
        item.tap()
        XCTAssertTrue(tapElement(mode))
        let page = exercise == "running" ? "watch-running-distance-metrics" : "watch-cardio-main-metrics"
        XCTAssertTrue(elementExists(page, timeout: 10))
    }

    private func assertEnvironment(_ expected: String) {
        let button = app.buttons["watch-cardio-environment"].firstMatch
        let value = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@ AND hittable == true", expected), object: button
        )
        XCTAssertEqual(XCTWaiter.wait(for: [value], timeout: 5), .completed, "Expected \(expected), got \(button)")
        XCTAssertTrue(app.frame.contains(button.frame))
    }

    private func switchEnvironment(confirm: Bool = true) {
        XCTAssertTrue(tapElement("watch-cardio-environment"))
        let apply = app.buttons["watch-cardio-environment-confirm"].firstMatch
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["watch-cardio-environment-cancel"].exists)
        if !confirm { captureEnvironment(named: "watch-design-map-cardio-environment-confirmation") }
        XCTAssertTrue(tapElement(confirm ? "watch-cardio-environment-confirm" : "watch-cardio-environment-cancel"))
        XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
    }

    private func toggleEnvironmentPause(expected: String, page: String = "watch-cardio-main-metrics") {
        app.swipeRight()
        XCTAssertTrue(elementExists(WatchAXID.sessionControlsScreen))
        XCTAssertTrue(tapElement(WatchAXID.sessionControlsPauseResumeButton))
        let control = app.buttons[WatchAXID.sessionControlsPauseResumeButton].firstMatch
        let state = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", expected), object: control)
        XCTAssertEqual(XCTWaiter.wait(for: [state], timeout: 5), .completed)
        app.swipeLeft()
        XCTAssertTrue(elementExists(page))
    }

    private func finishEnvironmentWorkout(_ expected: [String]) {
        let segments = String(expected.count)
        app.swipeRight()
        XCTAssertTrue(elementExists(WatchAXID.sessionControlsScreen))
        XCTAssertTrue(tapElement(WatchAXID.sessionControlsEndButton))
        let confirm = app.buttons["End Workout"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        if elementExists(WatchAXID.sessionSummaryEffortSheet, timeout: 5) {
            XCTAssertTrue(tapElement(WatchAXID.sessionSummaryEffortDoneButton))
        }
        XCTAssertTrue(elementExists(WatchAXID.sessionSummaryScreen))
        let status = app.staticTexts[WatchAXID.sessionSummarySaveStatus].firstMatch
        let saved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Saved"), object: status)
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 15), .completed)
        let summary = app.descendants(matching: .any)["watch-cardio-environment-summary"].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertEqual(summary.value as? String, segments)
        for (index, name) in expected.enumerated() {
            let row = app.staticTexts["watch-cardio-environment-segment-\(index)"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 4))
            XCTAssertTrue(row.label.hasPrefix(name), row.label)
        }
        let first = app.staticTexts["watch-cardio-environment-segment-0"].firstMatch
        for _ in 0..<4 where first.frame.minY > app.frame.height * 0.38 {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.56)).press(
                forDuration: 0.1,
                thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.28)),
                withVelocity: .slow, thenHoldForDuration: 0.15
            )
        }
        XCTAssertTrue(first.isHittable)
        captureEnvironment(named: "watch-design-map-F02-environment-\(segments)-segments")
        XCTAssertTrue(tapElement(WatchAXID.sessionSummaryDoneButton))
        XCTAssertTrue(summary.waitForNonExistence(timeout: 5))
        XCTAssertTrue(elementExists(WatchAXID.homeRoot, timeout: 8))
    }

    func testIndoorRunningRecordsInclineChanges() throws {
        launchApp(with: runningLaunchConfiguration())
        openRunningExerciseList()
        let running = try XCTUnwrap(findQuickStartExercise(identifier: "watch-quickstart-exercise-running"))
        running.tap()
        let inclineID = "treadmill-incline-button"
        let incline = app.buttons[inclineID].firstMatch
        XCTAssertTrue(incline.waitForExistence(timeout: 5))
        if !incline.isHittable { app.swipeUp() }
        XCTAssertTrue(incline.isHittable)
        addScreenshotAttachment(named: "treadmill-watch-P03")
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewCardioIndoorButton))
        XCTAssertTrue(elementExists("watch-running-distance-metrics", timeout: 10))
        assertRunningInclineInFirstViewport(inclineID: inclineID, state: "C14")
        let distance = app.staticTexts["watch-running-distance-value"].firstMatch
        distance.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.28)).tap()
        XCTAssertFalse(elementExists("treadmill-incline-picker", timeout: 1),
                       "Touching the distance digits must not open the incline editor")
        XCTAssertTrue(tapElement(inclineID))
        let applyID = "treadmill-incline-apply"
        XCTAssertTrue(elementExists("treadmill-incline-picker", timeout: 5))
        XCTAssertTrue(tapElement(applyID))
        XCTAssertTrue(tapElement(inclineID))
        XCTAssertTrue(elementExists("treadmill-incline-picker", timeout: 5))
        XCTAssertTrue(tapElement("treadmill-incline-increase"))
        XCTAssertTrue(tapElement("treadmill-incline-increase"))
        addScreenshotAttachment(named: "treadmill-watch-editor")
        XCTAssertTrue(tapElement(applyID))
        XCTAssertTrue(incline.waitForExistence(timeout: 5))
        XCTAssertEqual(incline.value as? String, "1%")
        assertRunningInclineInFirstViewport(inclineID: inclineID, state: "C14")
        addScreenshotAttachment(named: "treadmill-watch-C14")

        app.swipeRight()
        XCTAssertTrue(elementExists(WatchAXID.sessionControlsScreen, timeout: 5))
        XCTAssertTrue(tapElement(WatchAXID.sessionControlsPauseResumeButton))
        app.swipeLeft()
        captureDesignState("C15", visible: "watch-running-paused-indicator")
        assertRunningInclineInFirstViewport(inclineID: inclineID, state: "C15")
        addScreenshotAttachment(named: "treadmill-watch-C15")

        app.swipeRight()
        XCTAssertTrue(tapElement(WatchAXID.sessionControlsEndButton))
        let confirm = app.buttons["End Workout"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        if elementExists(WatchAXID.sessionSummaryEffortSheet, timeout: 5) {
            XCTAssertTrue(tapElement(WatchAXID.sessionSummaryEffortDoneButton))
        }
        XCTAssertTrue(tapElement("watch-incline-history-open"))
        let secondChange = app.descendants(matching: .any)["treadmill-incline-history-row-1"].firstMatch
        XCTAssertTrue(secondChange.waitForExistence(timeout: 5) && secondChange.label.contains("1%"))
        XCTAssertTrue(app.frame.contains(secondChange.frame))
        addScreenshotAttachment(named: "treadmill-watch-F02")
    }

    func testIndoorRunningInclineKoreanFirstViewport() throws {
        let configuration = LaunchConfiguration(
            resetState: true,
            scenario: .responsiveLayout,
            additionalArguments: [
                "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR",
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL",
                "-workoutBackupIncomplete", "NO",
                "--ui-watch-running-distance",
            ]
        )
        launchApp(with: configuration)
        openRunningExerciseList()
        let running = try XCTUnwrap(findQuickStartExercise(identifier: "watch-quickstart-exercise-running"))
        running.tap()
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewCardioIndoorButton))
        XCTAssertTrue(elementExists("watch-running-distance-metrics", timeout: 10))

        let inclineID = "treadmill-incline-button"
        assertRunningInclineInFirstViewport(inclineID: inclineID, state: "C14")
        XCTAssertFalse(elementExists("workout-backup-incomplete", timeout: 1))
        addScreenshotAttachment(named: "treadmill-watch-C14-ko")

        app.swipeRight()
        XCTAssertTrue(elementExists(WatchAXID.sessionControlsScreen, timeout: 5))
        XCTAssertTrue(tapElement(WatchAXID.sessionControlsPauseResumeButton))
        app.swipeLeft()
        XCTAssertTrue(elementExists("watch-running-paused-indicator", timeout: 5))
        assertRunningInclineInFirstViewport(inclineID: inclineID, state: "C15")
        addScreenshotAttachment(named: "treadmill-watch-C15-ko")
    }

    private func assertRunningInclineInFirstViewport(inclineID: String, state: String) {
        let incline = app.buttons[inclineID].firstMatch
        let distance = app.staticTexts["watch-running-distance-value"].firstMatch
        let zone = app.staticTexts["watch-running-heart-rate-zone-label"].firstMatch
        let zoneBar = app.descendants(matching: .any)["watch-running-heart-rate-zones"].firstMatch
        let elements = [incline, distance, zone, zoneBar]
        for element in elements {
            XCTAssertTrue(element.waitForExistence(timeout: 5), "\(state): missing \(element.identifier)")
        }

        let screen = app.frame
        XCTAssertGreaterThan(screen.width, 0)
        XCTAssertGreaterThan(screen.height, 0)
        XCTAssertTrue(incline.isHittable, "\(state): incline must be tappable without scrolling")
        XCTAssertGreaterThan(incline.frame.midX, screen.midX, "\(state): incline belongs on the right")
        XCTAssertLessThan(incline.frame.minY, distance.frame.minY, "\(state): incline belongs in the heading")
        for element in elements {
            let frame = element.frame
            XCTAssertGreaterThan(frame.width, 0, "\(state): \(element.identifier) has no visible width")
            XCTAssertGreaterThan(frame.height, 0, "\(state): \(element.identifier) has no visible height")
            XCTAssertGreaterThanOrEqual(frame.minX, screen.minX - 1, "\(state): \(element.identifier) clips at left edge")
            XCTAssertGreaterThanOrEqual(frame.minY, screen.minY - 1, "\(state): \(element.identifier) clips at top edge")
            XCTAssertLessThanOrEqual(frame.maxX, screen.maxX + 1, "\(state): \(element.identifier) clips at right edge")
            XCTAssertLessThanOrEqual(frame.maxY, screen.maxY + 1, "\(state): \(element.identifier) clips at bottom edge")
        }
        XCTAssertLessThanOrEqual(zoneBar.frame.maxY, screen.maxY - 8,
                                 "\(state): zone bar must clear the bottom page indicators")
    }

    func testIndoorInclineWalkingMainPage() throws {
        var configuration = runningLaunchConfiguration()
        configuration.additionalArguments.append("--ui-watch-treadmill-walking")
        launchApp(with: configuration)
        openRunningExerciseList()
        let walking = try XCTUnwrap(findQuickStartExercise(identifier: "watch-quickstart-exercise-walking"))
        walking.tap()
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewCardioIndoorButton))
        XCTAssertTrue(elementExists("watch-cardio-main-metrics", timeout: 10))
        let incline = app.buttons["treadmill-incline-button"].firstMatch
        if !incline.isHittable { app.swipeUp() }
        XCTAssertTrue(incline.exists && incline.isHittable)
        addScreenshotAttachment(named: "treadmill-watch-C01")
        incline.tap()
        XCTAssertTrue(tapElement("treadmill-incline-apply"))
    }

    func testRunningDistanceMetricsAndPausedDesignMap() throws {
        startFixtureRunningDistanceWorkout()

        let distance = app.staticTexts["watch-running-distance-value"].firstMatch
        XCTAssertTrue(distance.waitForExistence(timeout: 5))
        let initialDistance = accessibleMetricText(distance)
        XCTAssertTrue(initialDistance.replacingOccurrences(of: ",", with: ".").contains("3.24"),
                      "Seeded running distance should be shown in km")
        for identifier in [
            "watch-running-elapsed-value",
            "watch-running-average-pace-value",
            "watch-running-heart-rate-value"
        ] {
            let metric = app.staticTexts[identifier].firstMatch
            XCTAssertTrue(metric.waitForExistence(timeout: 5), "Missing running metric: \(identifier)")
            let metricText = accessibleMetricText(metric)
            XCTAssertFalse(metricText.isEmpty, "Running metric should have an accessible value: \(identifier)")
            XCTAssertFalse(metricText.contains("--"), "Seeded running metric should have a measurement: \(identifier)")
        }
        XCTAssertTrue(accessibleMetricText(app.staticTexts["watch-running-heart-rate-value"].firstMatch).contains("148"))
        let zone = app.staticTexts["watch-running-heart-rate-zone-label"].firstMatch
        XCTAssertTrue(zone.exists)
        XCTAssertFalse(zone.label.contains("--"))
        let zoneBar = app.descendants(matching: .any)["watch-running-heart-rate-zones"].firstMatch
        XCTAssertTrue(zoneBar.exists)
        XCTAssertEqual(zoneBar.value as? String, "Zone 3 of 5")
        XCTAssertLessThanOrEqual(zoneBar.frame.maxY, app.frame.maxY - 8,
                                 "The zone bar must fit above the small-Watch bottom edge")
        XCTAssertLessThanOrEqual(
            app.staticTexts["watch-running-heart-rate-value"].firstMatch.frame.maxY,
            app.frame.maxY,
            "Heart rate must fit in the default small-Watch viewport"
        )
        captureDesignState("C14", visible: "watch-running-distance-metrics")

        app.swipeLeft()
        XCTAssertTrue(elementExists("watch-cardio-main-metrics", timeout: 5), "Time-first metrics must remain reachable")
        app.swipeRight()
        XCTAssertTrue(elementExists("watch-running-distance-metrics", timeout: 5))
        app.swipeRight()
        XCTAssertTrue(elementExists(WatchAXID.sessionControlsScreen, timeout: 5), "Controls should be one right swipe away")

        let pauseResume = app.buttons[WatchAXID.sessionControlsPauseResumeButton].firstMatch
        XCTAssertTrue(pauseResume.waitForExistence(timeout: 5))
        pauseResume.tap()
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label IN %@", ["Resume", "재개", "再開"]),
                object: pauseResume
            )], timeout: 5),
            .completed
        )
        app.swipeLeft()
        captureDesignState("C15", visible: "watch-running-paused-indicator")
        XCTAssertTrue(elementExists("watch-running-distance-metrics", timeout: 5))
        XCTAssertEqual(accessibleMetricText(app.staticTexts["watch-running-distance-value"].firstMatch), initialDistance)
        XCTAssertTrue(app.staticTexts["watch-running-heart-rate-zone-label"].firstMatch.exists)

        app.swipeRight()
        XCTAssertTrue(tapElement(WatchAXID.sessionControlsPauseResumeButton))
        app.swipeLeft()
        XCTAssertTrue(elementExists("watch-running-distance-metrics", timeout: 5))
        XCTAssertFalse(elementExists("watch-running-paused-indicator", timeout: 1))
    }

    func testRunningDistanceShowsPersonalizedZoneCount() {
        var configuration = runningLaunchConfiguration(seededDistance: true)
        configuration.additionalArguments += ["--ui-watch-six-zones", "--ui-watch-first-zone"]
        launchApp(with: configuration)
        startRunningWorkoutFromHome()
        let zone = app.staticTexts["watch-running-heart-rate-zone-label"].firstMatch
        XCTAssertTrue(zone.waitForExistence(timeout: 5))
        XCTAssertTrue(zone.label.contains("1"))
        let bar = app.descendants(matching: .any)["watch-running-heart-rate-zones"].firstMatch
        XCTAssertEqual(bar.value as? String, "Zone 1 of 6")
        captureDesignState("C21", visible: "watch-running-heart-rate-zone-label")
        app.swipeLeft()
        let timeFirstZone = app.staticTexts["watch-cardio-main-heart-rate-zone-label"].firstMatch
        XCTAssertTrue(timeFirstZone.waitForExistence(timeout: 5))
        XCTAssertTrue(timeFirstZone.label.contains("1"))
        let timeFirstBar = app.descendants(matching: .any)["watch-cardio-main-heart-rate-zones"].firstMatch
        XCTAssertEqual(timeFirstBar.value as? String, "Zone 1 of 6")
        XCTAssertTrue(app.frame.insetBy(dx: 0, dy: 8).contains(timeFirstBar.frame),
                      "The time-first zone bar should clear the page indicators")
        captureDesignState("C01", visible: "watch-cardio-main-heart-rate-zone-label")
    }

    func testStairTimeFirstMetricsShowsPersonalizedHeartRateZone() {
        startStairZoneWorkout(arguments: ["--ui-watch-six-zones", "--ui-watch-first-zone"])

        XCTAssertTrue(app.staticTexts["watch-cardio-elapsed-time"].firstMatch.exists)
        XCTAssertFalse(app.buttons["watch-cardio-environment"].exists)
        let zone = app.staticTexts["watch-cardio-main-heart-rate-zone-label"].firstMatch
        XCTAssertTrue(zone.waitForExistence(timeout: 5))
        XCTAssertTrue(zone.label.contains("1"))
        let bar = app.descendants(matching: .any)["watch-cardio-main-heart-rate-zones"].firstMatch
        XCTAssertEqual(bar.value as? String, "Zone 1 of 6")
        assertStairZoneInFirstViewport(zone: zone, bar: bar)
        captureDesignState("C02", visible: "watch-cardio-main-heart-rate-zone-label")
    }

    func testStairTimeFirstMetricsWithoutHeartRateShowsNoZone() {
        startStairZoneWorkout(arguments: ["--ui-watch-six-zones", "--ui-watch-no-heart-rate"])

        let zone = app.staticTexts["watch-cardio-main-heart-rate-zone-label"].firstMatch
        XCTAssertTrue(zone.waitForExistence(timeout: 5))
        XCTAssertTrue(zone.label.contains("--"))
        let bar = app.descendants(matching: .any)["watch-cardio-main-heart-rate-zones"].firstMatch
        XCTAssertEqual(bar.value as? String, "No heart rate")
        assertStairZoneInFirstViewport(zone: zone, bar: bar)
    }

    func testRunningDistanceWithoutHeartRateShowsNoZone() {
        var configuration = runningLaunchConfiguration(seededDistance: true)
        configuration.additionalArguments += ["--ui-watch-no-heart-rate"]
        launchApp(with: configuration)
        startRunningWorkoutFromHome()
        let zone = app.staticTexts["watch-running-heart-rate-zone-label"].firstMatch
        XCTAssertTrue(zone.waitForExistence(timeout: 5))
        XCTAssertTrue(zone.label.contains("--"))
        XCTAssertTrue(accessibleMetricText(app.staticTexts["watch-running-heart-rate-value"].firstMatch).contains("--"))
        captureDesignState("C20", visible: "watch-running-heart-rate-zone-label")
    }

    func testRunningVoiceFeedbackTogglePersistsAcrossNavigationAndRelaunch() throws {
        startFixtureRunningDistanceWorkout()
        app.swipeRight()

        let voiceToggle = app.switches["watch-running-voice-feedback-toggle"].firstMatch
        XCTAssertTrue(voiceToggle.waitForExistence(timeout: 5))
        if !voiceToggle.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(voiceToggle.isHittable, "Voice Feedback control should be visible on the small Watch")
        captureDesignState("C16", visible: "watch-running-voice-feedback-toggle")
        guard let initialValue = voiceToggle.value as? String else {
            XCTFail("Voice Feedback switch should expose a state")
            return
        }
        voiceToggle.tap()
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "value != %@", initialValue),
                object: voiceToggle
            )], timeout: 5),
            .completed,
            "Voice Feedback should change state when tapped"
        )
        guard let changedValue = voiceToggle.value as? String else {
            XCTFail("Changed Voice Feedback switch should expose a state")
            return
        }

        app.swipeLeft()
        XCTAssertTrue(elementExists("watch-running-distance-metrics", timeout: 5))
        app.swipeRight()
        XCTAssertEqual(voiceToggle.value as? String, changedValue)

        launchApp(with: runningLaunchConfiguration(resetState: false))
        if elementExists(WatchAXID.homeRoot, timeout: 3) {
            startRunningWorkoutFromHome()
        }
        if elementExists("watch-running-distance-metrics", timeout: 3) {
            app.swipeRight()
        }
        let restoredToggle = app.switches["watch-running-voice-feedback-toggle"].firstMatch
        XCTAssertTrue(restoredToggle.waitForExistence(timeout: 5))
        XCTAssertEqual(restoredToggle.value as? String, changedValue,
                       "Voice Feedback preference should survive app relaunch")
    }

    func testRunningFeedbackSettingsPersistAcrossSheetAndRelaunch() throws {
        var running = runningLaunchConfiguration()
        running.additionalArguments.append("--ui-watch-direct-running")
        launchApp(with: running)
        XCTAssertTrue(elementExists("watch-running-distance-metrics", timeout: 10))
        app.swipeRight()
        openRunningFeedbackSettings()

        captureDesignState("C17", visible: "watch-running-feedback-settings")

        let distancePicker = app.descendants(matching: .any)["watch-running-feedback-distance"].firstMatch
        scrollToRunningFeedbackControl(distancePicker)
        XCTAssertTrue(distancePicker.waitForExistence(timeout: 5))
        let initialDistance = runningFeedbackPickerText(distancePicker)
        let chosenDistance = initialDistance.contains("2 km") ? "500 m" : "2 km"
        selectRunningFeedbackOption(chosenDistance, in: "watch-running-feedback-distance")
        assertRunningFeedbackPicker(distancePicker, contains: chosenDistance)

        let volume = app.sliders["watch-running-feedback-volume"].firstMatch
        scrollToRunningFeedbackControl(volume)
        XCTAssertTrue(volume.isHittable, "Volume must be adjustable on the small Watch")
        let initialVolume = volume.value as? String
        volume.adjust(toNormalizedSliderPosition: initialVolume?.contains("35") == true ? 0.7 : 0.35)
        guard let chosenVolume = volume.value as? String else {
            XCTFail("Feedback volume should expose its percentage")
            return
        }
        XCTAssertNotEqual(chosenVolume, initialVolume, "Volume adjustment should change the displayed level")

        let paceAlerts = app.switches["watch-running-pace-alerts-toggle"].firstMatch
        scrollToRunningFeedbackControl(paceAlerts)
        XCTAssertTrue(paceAlerts.exists && paceAlerts.isHittable, "The pace alerts switch should be reachable")
        if paceAlerts.value as? String != "1" {
            // watchOS exposes the full row as a switch; tap its trailing thumb.
            paceAlerts.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()
        }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "value == %@", "1"), object: paceAlerts
            )], timeout: 5), .completed,
            "Target pace alerts must be on before checking their settings"
        )
        let target = app.descendants(matching: .any)["watch-running-target-pace-value"].firstMatch
        scrollToRunningFeedbackControl(target)
        XCTAssertTrue(target.waitForExistence(timeout: 5), "Target pace should appear when alerts are enabled")
        let targetPace = runningTargetPaceText(target)
        XCTAssertTrue(targetPace.contains(":"), "Target pace should expose a minutes:seconds value")
        captureDesignState("C18", visible: "watch-running-target-pace-value")

        let tolerancePicker = app.descendants(matching: .any)["watch-running-pace-tolerance"].firstMatch
        scrollToRunningFeedbackControl(tolerancePicker)
        XCTAssertTrue(tolerancePicker.isHittable)
        let initialTolerance = runningFeedbackPickerText(tolerancePicker)
        let chosenTolerance = initialTolerance.contains("30 s") ? "60 s" : "30 s"
        selectRunningFeedbackOption(chosenTolerance, in: "watch-running-pace-tolerance")
        assertRunningFeedbackPicker(tolerancePicker, contains: chosenTolerance)

        XCTAssertTrue(tapElement("watch-running-feedback-settings-done"))
        openRunningFeedbackSettings()
        assertRunningFeedbackSettings(distance: chosenDistance, volume: chosenVolume,
                                      targetPace: targetPace, tolerance: chosenTolerance)
        XCTAssertTrue(tapElement("watch-running-feedback-settings-done"))

        running.resetState = false
        launchApp(with: running)
        XCTAssertTrue(elementExists("watch-running-distance-metrics", timeout: 10))
        app.swipeRight()
        openRunningFeedbackSettings()
        assertRunningFeedbackSettings(distance: chosenDistance, volume: chosenVolume,
                                      targetPace: targetPace, tolerance: chosenTolerance)
    }

    func testRunningVoiceStylesPersistAndPreviewWithFeedbackOff() throws {
        var running = runningLaunchConfiguration()
        running.additionalArguments.append("--ui-watch-direct-running")
        launchApp(with: running)
        XCTAssertTrue(elementExists("watch-running-distance-metrics", timeout: 10))
        app.swipeRight()
        openRunningFeedbackSettings()

        let feedback = app.switches["watch-running-feedback-enabled-toggle"].firstMatch
        scrollToRunningFeedbackControl(feedback)
        if feedback.value as? String != "0" {
            feedback.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()
        }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "value == %@", "0"), object: feedback
            )], timeout: 5), .completed,
            "Preview should remain available when voice feedback is off"
        )

        // A preceding settings test can persist zero volume. The Watch slider's
        // trailing plus control raises the volume through the production form.
        let volume = app.sliders["watch-running-feedback-volume"].firstMatch
        scrollToRunningFeedbackControl(volume)
        let positiveVolume = NSPredicate { _, _ in
            guard let value = volume.value as? String,
                  let amount = Double(value.filter { $0.isNumber || $0 == "." }) else { return false }
            return amount > 0
        }
        if !positiveVolume.evaluate(with: nil) {
            volume.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: positiveVolume, object: nil
        )], timeout: 5), .completed, "Set a positive volume before testing the preview")

        let voiceRow = app.buttons["watch-running-feedback-voice-style"].firstMatch
        scrollToRunningFeedbackControl(voiceRow)
        assertRunningFeedbackPicker(voiceRow, contains: "Arin")
        XCTAssertTrue(voiceRow.isHittable)
        addScreenshotAttachment(named: "watch-design-map-C22-settings")
        voiceRow.tap()

        let initialSelection = app.buttons["watch-running-feedback-voice-select-F5"].firstMatch
        XCTAssertTrue(initialSelection.waitForExistence(timeout: 5))
        XCTAssertTrue(initialSelection.isSelected)
        captureDesignState("C22", visible: "watch-running-feedback-voice-select-F5")

        let disclosure = app.staticTexts["watch-running-feedback-ai-disclosure"].firstMatch
        scrollToVoiceChoice(disclosure)
        XCTAssertTrue(disclosure.exists && disclosure.label.contains("AI-generated voice")
                      && app.frame.contains(CGPoint(x: disclosure.frame.midX, y: disclosure.frame.midY)),
                      "AI-generated voice disclosure should be readable in the viewport")
        addScreenshotAttachment(named: "watch-design-map-C22-disclosure")
        XCTAssertTrue(tapElement("watch-running-feedback-voice-back"))

        let styles = [("F5", "Arin"), ("F1", "Seoha"), ("M1", "Ian"), ("M5", "Taeo")]
        for (index, style) in styles.enumerated() {
            scrollToRunningFeedbackControl(voiceRow)
            voiceRow.tap()
            let selection = app.buttons["watch-running-feedback-voice-select-\(style.0)"].firstMatch
            scrollToVoiceChoice(selection)
            XCTAssertEqual(selection.label, style.1)
            selection.tap()
            XCTAssertTrue(selection.isSelected)

            let otherStyle = styles[(index + 1) % styles.count].0
            let preview = app.buttons["watch-running-feedback-voice-preview-\(otherStyle)"].firstMatch
            scrollToVoiceChoice(preview)
            XCTAssertTrue(preview.isEnabled && preview.isHittable,
                          "Voice preview should work with feedback off and positive volume")
            preview.tap()
            scrollToVoiceChoice(selection)
            XCTAssertTrue(selection.isSelected, "Previewing a different voice must keep the selection")

            XCTAssertTrue(tapElement("watch-running-feedback-voice-back"))
            scrollToRunningFeedbackControl(voiceRow)
            assertRunningFeedbackPicker(voiceRow, contains: style.1)

            XCTAssertTrue(tapElement("watch-running-feedback-settings-done"))
            openRunningFeedbackSettings()
            scrollToRunningFeedbackControl(voiceRow)
            assertRunningFeedbackPicker(voiceRow, contains: style.1)
        }

        XCTAssertTrue(tapElement("watch-running-feedback-settings-done"))
        running.resetState = false
        launchApp(with: running)
        XCTAssertTrue(elementExists("watch-running-distance-metrics", timeout: 10))
        app.swipeRight()
        openRunningFeedbackSettings()
        let relaunched = app.descendants(matching: .any)["watch-running-feedback-voice-style"].firstMatch
        scrollToRunningFeedbackControl(relaunched)
        assertRunningFeedbackPicker(relaunched, contains: "Taeo")
    }

    private func scrollToVoiceChoice(_ element: XCUIElement) {
        let choices = app.descendants(matching: .any)["watch-running-feedback-voice-choices"].firstMatch
        XCTAssertTrue(choices.waitForExistence(timeout: 5))
        for _ in 0..<8 {
            if element.exists && element.isHittable && choices.frame.insetBy(dx: 0, dy: 8).contains(
                CGPoint(x: element.frame.midX, y: element.frame.midY)
            ) { return }
            if element.exists && element.frame.maxY < choices.frame.midY {
                choices.swipeDown()
            } else {
                choices.swipeUp()
            }
        }
        XCTAssertTrue(element.exists && element.isHittable, "Voice choice should be reachable by scrolling")
    }

    private func openRunningFeedbackSettings() {
        let settingsButton = app.buttons["watch-running-feedback-settings-button"].firstMatch
        if !settingsButton.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
        XCTAssertTrue(settingsButton.isHittable)
        settingsButton.tap()
        XCTAssertTrue(elementExists("watch-running-feedback-settings", timeout: 5))
    }

    private func scrollToRunningFeedbackControl(_ element: XCUIElement) {
        let form = app.collectionViews["watch-running-feedback-settings"].firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 5))
        // Drag inside the form but outside the slider’s horizontal hit area.
        let lower = form.coordinate(withNormalizedOffset: CGVector(dx: 0.045, dy: 0.78))
        let upper = form.coordinate(withNormalizedOffset: CGVector(dx: 0.045, dy: 0.32))
        for _ in 0..<12 {
            if element.exists && element.isHittable && form.frame.insetBy(dx: 0, dy: 12).contains(
                CGPoint(x: element.frame.midX, y: element.frame.midY)
            ) { return }
            let isAbove = element.exists && element.frame.maxY < form.frame.midY
            let start = isAbove ? upper : lower
            let end = isAbove ? lower : upper
            start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        XCTAssertTrue(element.exists && element.isHittable,
                      "Running feedback control should be reachable by scrolling")
    }

    private func selectRunningFeedbackOption(_ option: String, in identifier: String) {
        let picker = app.descendants(matching: .any)[identifier].firstMatch
        scrollToRunningFeedbackControl(picker)
        XCTAssertTrue(picker.isHittable, "Picker \(identifier) should be reachable")
        picker.tap()
        let button = app.buttons[option].firstMatch
        let label = app.staticTexts[option].firstMatch
        for attempt in 0..<5 {
            if button.exists && button.isHittable {
                button.tap()
                return
            }
            if label.exists && label.isHittable {
                label.tap()
                return
            }
            if attempt == 0 {
                app.swipeDown()
            } else {
                app.swipeUp()
            }
        }
        XCTFail("Missing reachable picker choice: \(option)")
    }

    private func assertRunningFeedbackSettings(distance: String, volume: String,
                                               targetPace: String, tolerance: String) {
        let distancePicker = app.descendants(matching: .any)["watch-running-feedback-distance"].firstMatch
        scrollToRunningFeedbackControl(distancePicker)
        XCTAssertTrue(distancePicker.waitForExistence(timeout: 5))
        assertRunningFeedbackPicker(distancePicker, contains: distance)
        let volumeSlider = app.sliders["watch-running-feedback-volume"].firstMatch
        scrollToRunningFeedbackControl(volumeSlider)
        XCTAssertTrue(volumeSlider.waitForExistence(timeout: 5))
        XCTAssertEqual(volumeSlider.value as? String, volume)
        let target = app.descendants(matching: .any)["watch-running-target-pace-value"].firstMatch
        scrollToRunningFeedbackControl(target)
        XCTAssertTrue(target.waitForExistence(timeout: 5), "Pace alerts should remain enabled")
        XCTAssertEqual(runningTargetPaceText(target), targetPace)
        let tolerancePicker = app.descendants(matching: .any)["watch-running-pace-tolerance"].firstMatch
        scrollToRunningFeedbackControl(tolerancePicker)
        XCTAssertTrue(tolerancePicker.waitForExistence(timeout: 5))
        assertRunningFeedbackPicker(tolerancePicker, contains: tolerance)
    }

    private func runningFeedbackPickerText(_ picker: XCUIElement) -> String {
        ([picker.label, picker.value as? String ?? ""]
            + picker.staticTexts.allElementsBoundByIndex.map(\.label)).joined(separator: " ")
    }

    private func assertRunningFeedbackPicker(_ picker: XCUIElement, contains value: String) {
        let updated = XCTNSPredicateExpectation(predicate: NSPredicate { [self] _, _ in
            runningFeedbackPickerText(picker).contains(value)
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 5), .completed,
                       "Expected \(value); picker exposes \(runningFeedbackPickerText(picker))")
    }

    private func runningTargetPaceText(_ target: XCUIElement) -> String {
        let spoken = accessibleMetricText(target)
        if spoken.contains(":") { return spoken }
        let pace = target.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", ":")).firstMatch
        return pace.exists ? pace.label : spoken
    }

    private func startFixtureRunningDistanceWorkout() {
        launchApp(with: runningLaunchConfiguration(seededDistance: true))
        startRunningWorkoutFromHome()
    }

    private func runningLaunchConfiguration(
        resetState: Bool = true,
        seededDistance: Bool = false
    ) -> LaunchConfiguration {
        var arguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if seededDistance { arguments.append("--ui-watch-running-distance") }
        return LaunchConfiguration(resetState: resetState, scenario: .responsiveLayout,
                                   additionalArguments: arguments)
    }

    private func openRunningExerciseList() {
        // Home's outer identifier replaces the carousel identifier in watchOS AX.
        // Lazy cards, including All Exercises, become available after scrolling.
        let home = app.scrollViews[WatchAXID.homeRoot].firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 8))
        let allExercises = app.buttons[WatchAXID.homeAllExercisesCard].firstMatch
        for _ in 0..<16 {
            if allExercises.exists && allExercises.isHittable {
                allExercises.tap()
                // The following exercise lookup validates the real list content.
                // Avoid waiting for unrelated, lazily rendered fixture sections.
                XCTAssertTrue(elementExists(WatchAXID.quickStartScreen, timeout: 8))
                return
            }
            home.swipeUp()
        }
        XCTFail("All Exercises must be reachable from the running fixture home")
    }

    private func accessibleMetricText(_ element: XCUIElement) -> String {
        if let value = element.value as? String, !value.isEmpty { return value }
        return element.label
    }

    private func startRunningWorkoutFromHome() {
        openRunningExerciseList()
        guard let running = findQuickStartExercise(identifier: "watch-quickstart-exercise-running") else {
            XCTFail("Fixture running must be reachable")
            return
        }
        running.tap()
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewCardioIndoorButton))
        XCTAssertTrue(elementExists("watch-running-distance-metrics", timeout: 10))
    }

    private func startStairZoneWorkout(arguments: [String]) {
        launchApp(with: LaunchConfiguration(
            scenario: .responsiveLayout,
            additionalArguments: ["--ui-watch-home-empty", "-workoutBackupIncomplete", "NO",
                                  "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + arguments
        ))
        openAllExercises()
        guard let stair = findQuickStartExercise(identifier: "watch-quickstart-exercise-stair-climber") else {
            XCTFail("Stair climber fixture must be reachable")
            return
        }
        stair.tap()
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewCardioIndoorButton))
        XCTAssertTrue(elementExists("watch-cardio-main-metrics", timeout: 10))
    }

    private func assertStairZoneInFirstViewport(zone: XCUIElement, bar: XCUIElement) {
        let heartRate = app.staticTexts["watch-cardio-main-heart-rate-value"].firstMatch
        let calories = app.descendants(matching: .any)["watch-cardio-calories-value"].firstMatch
        let level = app.staticTexts["watch-cardio-machine-level"].firstMatch
        XCTAssertTrue(heartRate.exists)
        XCTAssertTrue(calories.exists)
        XCTAssertTrue(level.exists)
        for element in [level, heartRate, zone, bar, calories] {
            XCTAssertGreaterThan(element.frame.height, 0)
            XCTAssertGreaterThanOrEqual(element.frame.minY, app.frame.minY)
            XCTAssertLessThanOrEqual(element.frame.maxY, app.frame.maxY - 8,
                                     "Level, heart rate, zone, bar and calories must fit without scrolling")
        }
    }

    func testCaptureMachineDesignMap() throws {
        launchApp(with: LaunchConfiguration(scenario: .responsiveLayout,
                                           additionalArguments: ["--ui-watch-home-empty"]))
        openAllExercises()
        guard let stair = findQuickStartExercise(identifier: "watch-quickstart-exercise-stair-climber") else {
            XCTFail("Fixture stair climber must be reachable")
            return
        }
        stair.tap()
        captureDesignState("P04", visible: WatchAXID.workoutPreviewLevelValue)
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewCardioIndoorButton))
        captureDesignState("C02", visible: "watch-cardio-main-metrics")
        for _ in 0..<2 { app.swipeLeft() }
        captureDesignState("C11", visible: WatchAXID.cardioLevelValue)
        for _ in 0..<3 { app.swipeRight() }
        captureDesignState("X03", visible: WatchAXID.sessionControlsScreen)
        XCTAssertTrue(tapElement(WatchAXID.sessionControlsEndButton))
        let endConfirm = app.buttons.matching(NSPredicate(format: "label IN %@", ["End Workout", "운동 종료", "ワークアウトを終了"])).firstMatch
        XCTAssertTrue(endConfirm.waitForExistence(timeout: 5))
        endConfirm.tap()
        if elementExists(WatchAXID.sessionSummaryEffortSheet, timeout: 5) {
            XCTAssertTrue(tapElement(WatchAXID.sessionSummaryEffortDoneButton))
        }
        captureDesignState("F07", visible: WatchAXID.sessionSummaryScreen)
    }

    func testCaptureStartErrorDesignMap() throws {
        launchApp(with: LaunchConfiguration(scenario: .responsiveLayout,
                                           additionalArguments: ["--ui-force-cardio-start-error"]))
        openAllExercises()
        guard let running = findQuickStartExercise(identifier: "watch-quickstart-exercise-running") else {
            XCTFail("Fixture running must be reachable")
            return
        }
        running.tap()
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewCardioOutdoorButton))
        captureDesignState("P05", visible: "watch-workout-preview-start-error")
    }

    func testCaptureStrengthControlsDesignMap() throws {
        relaunchApp(withAdditionalArguments: ["--ui-watch-strength-start-controls"])
        startFixtureStrengthWorkout()
        captureDesignState("X01", visible: WatchAXID.sessionControlsScreen)
        XCTAssertTrue(tapElement(WatchAXID.sessionControlsPauseResumeButton))
        captureDesignState("X02", visible: WatchAXID.sessionControlsScreen)
        XCTAssertTrue(tapElement(WatchAXID.sessionControlsEndButton))
        XCTAssertTrue(app.buttons["AX_ActionContentControllerCancelButton"].firstMatch.waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "watch-design-map-X06")
    }

    func testCaptureCanonicalSquatSymbolDesignMap() throws {
        launchApp(with: LaunchConfiguration(
            scenario: .defaultSeeded,
            additionalArguments: ["--ui-watch-symbol-catalog", "--ui-watch-recent-card"]
        ))
        captureDesignState("H02", visible: "watch-home-card-recent-barbell-squat")

        openAllExercises()
        let squatID = "watch-quickstart-exercise-barbell-squat"
        guard let squat = findQuickStartExercise(identifier: squatID) else {
            XCTFail("Canonical squat must be reachable")
            return
        }
        captureDesignState("D01", visible: squatID)
        squat.tap()
        captureDesignState("P01", visible: WatchAXID.workoutPreviewScreen)
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewStartButton))
        captureDesignState("S04", visible: WatchAXID.setInputScreen)
        dismissSetInputSheetIfNeeded()
        captureDesignState("S01", visible: WatchAXID.sessionMetricsScreen)
    }

    func testCaptureStrengthDesignMap() throws {
        relaunchApp(withAdditionalArguments: ["--ui-watch-home-empty"])
        openAllExercises()
        captureDesignState("D01", visible: WatchAXID.quickStartScreen)
        guard let squat = findQuickStartExercise(identifier: WatchAXID.quickStartExerciseSquat) else {
            XCTFail("Fixture squat must be reachable")
            return
        }
        squat.tap()
        captureDesignState("P01", visible: WatchAXID.workoutPreviewScreen)
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewStartButton))
        captureDesignState("S04", visible: WatchAXID.setInputScreen)
        dismissSetInputSheetIfNeeded()
        captureDesignState("S01", visible: WatchAXID.sessionMetricsScreen)
        completeOneSetAndReachRestTimer()
        captureDesignState("S09", visible: WatchAXID.restTimerScreen)
        XCTAssertTrue(tapElement(WatchAXID.restTimerRPERate))
        captureDesignState("S10", visible: "watch-rest-timer-rpe-sheet")
        XCTAssertTrue(tapElement(WatchAXID.restTimerRPEConfirm))
        captureDesignState("S16", visible: WatchAXID.restTimerScreen)
        skipRestTimer()
        if tapElement("watch-set-input-previous-sets-button", timeout: 2) {
            captureDesignState("S08", visible: "watch-set-input-previous-sets-screen")
            XCTAssertTrue(tapElement("watch-set-input-previous-sets-back"))
        }
        dismissSetInputSheetIfNeeded()
        XCTAssertTrue(tapElement(WatchAXID.sessionMetricsCompleteSetButton))
        skipRestTimer()
        dismissSetInputSheetIfNeeded()
        XCTAssertTrue(tapElement(WatchAXID.sessionMetricsCompleteSetButton))
        captureDesignState("S12", visible: WatchAXID.sessionMetricsLastSetFinish)
        XCTAssertTrue(tapElement(WatchAXID.lastSetRPEAction))
        captureDesignState("S13", visible: WatchAXID.lastSetRPESheet)
        XCTAssertTrue(tapElement(WatchAXID.lastSetRPEConfirm))
        XCTAssertTrue(tapElement(WatchAXID.sessionMetricsLastSetFinish))
        XCTAssertTrue(elementExists(WatchAXID.sessionSummaryScreen, timeout: 8))
        if elementExists(WatchAXID.sessionSummaryEffortSheet, timeout: 5) {
            captureDesignState("F04", visible: WatchAXID.sessionSummaryEffortSheet)
            XCTAssertTrue(tapElement(WatchAXID.sessionSummaryEffortDoneButton))
        }
        captureDesignState("F01", visible: WatchAXID.sessionSummaryScreen)
        app.swipeUp()
        captureDesignState("F03", visible: "watch-session-summary-breakdown")
    }

    func testCrunchCanAddAndRemoveWeight() throws {
        openAllExercises()
        guard let crunch = findQuickStartExercise(identifier: WatchAXID.quickStartExerciseCrunch) else {
            XCTFail("Fixture Crunch should be hittable in the All Exercises list")
            return
        }
        crunch.tap()
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewStartButton, timeout: 5))
        XCTAssertTrue(elementExists(WatchAXID.setInputScreen, timeout: 10))
        let toggle = app.switches["watch-set-input-added-weight"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        let nestedSwitch = toggle.switches.firstMatch
        let switchControl = nestedSwitch.exists ? nestedSwitch : toggle
        XCTAssertFalse(elementExists("watch-set-input-weight-increment", timeout: 1))
        switchControl.tap()
        XCTAssertEqual(
            XCTWaiter.wait(
                for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "1"), object: toggle)],
                timeout: 5
            ),
            .completed,
            "Added Weight switch should turn on; actual value: \(String(describing: toggle.value))"
        )
        XCTAssertTrue(tapElement("watch-set-input-weight-increment", timeout: 5))
        switchControl.tap()
        XCTAssertEqual(
            XCTWaiter.wait(
                for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "0"), object: toggle)],
                timeout: 5
            ),
            .completed,
            "Added Weight switch should turn off; actual value: \(String(describing: toggle.value))"
        )
        XCTAssertFalse(elementExists("watch-set-input-weight-increment", timeout: 1))
        XCTAssertTrue(tapElement(WatchAXID.setInputDoneButton, timeout: 5))
        XCTAssertTrue(tapElement(WatchAXID.sessionMetricsCompleteSetButton, timeout: 5))
        XCTAssertTrue(tapElement(WatchAXID.restTimerSkipButton, timeout: 5))
        XCTAssertTrue(elementExists(WatchAXID.setInputScreen, timeout: 5))
        XCTAssertFalse(elementExists("watch-set-input-weight-increment", timeout: 1))
    }

    func testControlsSurfaceIsReachableDuringStrengthWorkout() throws {
        relaunchApp(withAdditionalArguments: ["--ui-watch-strength-start-controls"])
        startFixtureStrengthWorkout()
        openControlsPage()

        XCTAssertTrue(elementExists(WatchAXID.sessionControlsScreen, timeout: 5))
        XCTAssertTrue(elementExists(WatchAXID.sessionControlsEndButton, timeout: 5))
        XCTAssertTrue(elementExists(WatchAXID.sessionControlsPauseResumeButton, timeout: 5))
        assertFirstViewportButtons([
            WatchAXID.sessionControlsEndButton,
            WatchAXID.sessionControlsPauseResumeButton
        ], screenshot: "strength-controls")
        for identifier in [WatchAXID.sessionControlsEndButton, WatchAXID.sessionControlsPauseResumeButton] {
            XCTAssertGreaterThanOrEqual(app.buttons[identifier].firstMatch.frame.height, 44,
                                        "\(identifier) should have a practical touch target")
        }
    }

    func testStrengthControlsPauseAndResumeWithoutLeavingWorkout() throws {
        relaunchApp(withAdditionalArguments: ["--ui-watch-strength-start-controls"])
        startFixtureStrengthWorkout()
        openControlsPage()

        let pauseResume = app.buttons[WatchAXID.sessionControlsPauseResumeButton].firstMatch
        XCTAssertTrue(pauseResume.waitForExistence(timeout: 5))
        pauseResume.tap()
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label IN %@", ["Resume", "재개", "再開"]),
                object: pauseResume
            )], timeout: 5),
            .completed,
            "Pause should change the control to Resume"
        )
        pauseResume.tap()
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label IN %@", ["Pause", "일시정지", "一時停止"]),
                object: pauseResume
            )], timeout: 5),
            .completed,
            "Resume should restore the Pause control"
        )
        XCTAssertTrue(elementExists(WatchAXID.sessionControlsScreen, timeout: 5))
    }

    func testRestTimerAppearsAfterCompletingFirstSet() throws {
        startFixtureStrengthWorkout()
        completeOneSetAndReachRestTimer()

        XCTAssertTrue(elementExists(WatchAXID.restTimerScreen, timeout: 5))
        let countdown = app.staticTexts["watch-rest-timer-countdown"]
        XCTAssertTrue(countdown.waitForExistence(timeout: 5), "Remaining rest time should be accessible")
        XCTAssertFalse(countdown.label.isEmpty, "Remaining rest time should have a spoken value")
        XCTAssertTrue(elementExists(WatchAXID.restTimerRPERate, timeout: 5), "RPE entry should remain discoverable")
        assertFirstViewportButtons([
            WatchAXID.restTimerRPERate,
            "watch-rest-timer-add-time",
            WatchAXID.restTimerSkipButton,
            WatchAXID.restTimerEndButton
        ], screenshot: "strength-rest-timer")
        for identifier in [WatchAXID.restTimerRPERate, "watch-rest-timer-add-time", WatchAXID.restTimerSkipButton] {
            XCTAssertGreaterThanOrEqual(app.buttons[identifier].firstMatch.frame.height, 44,
                                        "\(identifier) should have a practical touch target")
        }
    }

    func testRestTimerContinuesAfterCancellingEnd() throws {
        startFixtureStrengthWorkout()
        completeOneSetAndReachRestTimer()
        let countdown = app.staticTexts["watch-rest-timer-countdown"]
        XCTAssertTrue(countdown.waitForExistence(timeout: 5))
        guard let initialSeconds = restSeconds(from: countdown.label) else {
            XCTFail("Countdown should expose minutes and seconds: \(countdown.label)")
            return
        }

        XCTAssertTrue(tapElement(WatchAXID.restTimerEndButton, timeout: 5))
        // watchOS exposes a confirmation dialog's cancel role as its system close button.
        let cancel = app.buttons["AX_ActionContentControllerCancelButton"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 5), "End confirmation should offer cancellation")
        cancel.tap()
        XCTAssertTrue(elementExists(WatchAXID.restTimerScreen, timeout: 5), "Workout should remain active")
        XCTAssertTrue(countdown.waitForExistence(timeout: 5))
        guard let resumedSeconds = restSeconds(from: countdown.label) else {
            XCTFail("Countdown should still expose minutes and seconds: \(countdown.label)")
            return
        }
        XCTAssertLessThan(resumedSeconds, initialSeconds, "Rest time should advance while confirmation is visible")
        let resumedValue = countdown.label
        XCTAssertEqual(
            XCTWaiter.wait(
                for: [XCTNSPredicateExpectation(
                    predicate: NSPredicate(format: "label != %@", resumedValue),
                    object: countdown
                )],
                timeout: 5
            ),
            .completed,
            "Remaining rest time should continue changing after cancellation"
        )
        XCTAssertTrue(app.buttons[WatchAXID.restTimerSkipButton].isHittable)
    }

    func testAddTimeExtendsRemainingRest() throws {
        startFixtureStrengthWorkout()
        completeOneSetAndReachRestTimer()
        let countdown = app.staticTexts["watch-rest-timer-countdown"]
        XCTAssertTrue(countdown.waitForExistence(timeout: 5))
        guard let initialSeconds = restSeconds(from: countdown.label) else {
            XCTFail("Countdown should expose minutes and seconds: \(countdown.label)")
            return
        }

        let addTime = app.buttons["watch-rest-timer-add-time"]
        XCTAssertTrue(addTime.isHittable)
        addTime.tap()
        guard let extendedSeconds = restSeconds(from: countdown.label) else {
            XCTFail("Countdown should remain readable after extending rest: \(countdown.label)")
            return
        }
        XCTAssertGreaterThan(extendedSeconds, initialSeconds, "+30s should extend the running rest timer")
        XCTAssertTrue(app.buttons[WatchAXID.restTimerSkipButton].isHittable)
    }

    func testSingleExerciseWorkoutCanReachSummarySurface() throws {
        completeFixtureStrengthWorkoutToSummary()

        if elementExists(WatchAXID.sessionSummaryEffortSheet, timeout: 3) {
            XCTAssertTrue(tapElement(WatchAXID.sessionSummaryEffortDoneButton, timeout: 5))
        }
        XCTAssertTrue(elementExists(WatchAXID.sessionSummaryScreen, timeout: 8))
        XCTAssertTrue(elementExists(WatchAXID.sessionSummaryEffortButton, timeout: 5))
        XCTAssertTrue(elementExists(WatchAXID.sessionSummaryDoneButton, timeout: 5))
        let duration = app.staticTexts["watch-session-summary-duration-value"].firstMatch
        XCTAssertTrue(duration.waitForExistence(timeout: 5), "Summary should show the duration hero")
        XCTAssertFalse(duration.label.isEmpty, "Summary duration should have an accessible value")
        XCTAssertTrue(duration.isHittable, "Summary duration should be visible before scrolling")
        XCTAssertTrue(elementExists("watch-session-summary-stats", timeout: 5),
                      "Summary should keep the workout statistics below the duration hero")
        XCTAssertGreaterThanOrEqual(app.buttons[WatchAXID.sessionSummaryDoneButton].firstMatch.frame.height, 44,
                                    "Summary Done should have a practical touch target")
        let saveStatus = app.staticTexts[WatchAXID.sessionSummarySaveStatus]
        XCTAssertEqual(
            XCTWaiter.wait(
                for: [XCTNSPredicateExpectation(
                    predicate: NSPredicate(format: "label IN %@", ["Saved", "저장됨", "保存済み"]),
                    object: saveStatus
                )],
                timeout: 15
            ),
            .completed,
            "Workout should save while its summary remains open"
        )
        assertFirstViewportButtons([WatchAXID.sessionSummaryDoneButton], screenshot: "strength-summary-done")

        // Leave the summary without tapping Done, as a user who lowers their wrist might.
        app.terminate()
        app.launch()
        XCTAssertTrue(elementExists(WatchAXID.homeRoot, timeout: 10), "Ended workout should not reopen as active")
    }

    func testSummarySaveFailureOffersVisibleRetry() throws {
        relaunchApp(withAdditionalArguments: ["--ui-force-session-save-error"])
        completeFixtureStrengthWorkoutToSummary()

        let retry = app.buttons["watch-session-summary-save-retry-button"].firstMatch
        XCTAssertTrue(retry.waitForExistence(timeout: 8), "A save error should keep Retry visible below summary scrolling")
        XCTAssertTrue(retry.isHittable, "Retry should be reachable without scrolling")
        XCTAssertGreaterThanOrEqual(retry.frame.height, 44)
        addScreenshotAttachment(named: defaultArtifactName(suffix: "summary-save-error"))

        retry.tap()
        if elementExists(WatchAXID.sessionSummaryEffortSheet, timeout: 5) {
            XCTAssertTrue(tapElement(WatchAXID.sessionSummaryEffortDoneButton, timeout: 5))
        }
        let status = app.staticTexts[WatchAXID.sessionSummarySaveStatus].firstMatch
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label IN %@", ["Saved", "저장됨", "保存済み"]),
                object: status
            )], timeout: 15),
            .completed,
            "Retry should save the workout without leaving the summary"
        )
    }

    func testCardioSummaryDoneStaysDismissedAfterBackgroundAndRelaunch() throws {
        startFixtureRunningDistanceWorkout()
        app.swipeRight()
        XCTAssertTrue(tapElement(WatchAXID.sessionControlsEndButton))
        let confirm = app.buttons.matching(NSPredicate(
            format: "label IN %@", ["End Workout", "운동 종료", "ワークアウトを終了"]
        )).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()

        if elementExists(WatchAXID.sessionSummaryEffortSheet, timeout: 5) {
            XCTAssertTrue(tapElement(WatchAXID.sessionSummaryEffortDoneButton))
        }
        let status = app.staticTexts[WatchAXID.sessionSummarySaveStatus].firstMatch
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label IN %@", ["Saved", "저장됨", "保存済み"]),
                object: status
            )], timeout: 15),
            .completed
        )
        captureDesignState("F02", visible: WatchAXID.sessionSummaryScreen)
        XCTAssertTrue(tapElement(WatchAXID.sessionSummaryDoneButton))
        XCTAssertTrue(elementExists(WatchAXID.homeRoot, timeout: 8))

        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5)
                      || app.state == .runningBackgroundSuspended)
        app.activate()
        XCTAssertTrue(elementExists(WatchAXID.homeRoot, timeout: 8))
        XCTAssertFalse(elementExists(WatchAXID.sessionSummaryScreen, timeout: 2))
        XCTAssertFalse(elementExists("watch-session-summary-save-retry-button", timeout: 1))
        addScreenshotAttachment(named: "watch-summary-done-after-background")

        app.terminate()
        app.launch()
        XCTAssertTrue(elementExists(WatchAXID.homeRoot, timeout: 8))
        XCTAssertFalse(elementExists(WatchAXID.sessionSummaryScreen, timeout: 2))
        addScreenshotAttachment(named: "watch-summary-done-after-relaunch")
    }

    private func restSeconds(from label: String) -> Int? {
        let components = label.split(separator: ":")
        guard components.count == 2,
              let minutes = Int(components[0]),
              let seconds = Int(components[1]),
              (0..<60).contains(seconds) else {
            return nil
        }
        return minutes * 60 + seconds
    }
}
