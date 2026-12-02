import XCTest

/// Verifies the first visible watch viewport before any scrolling or Crown input.
@MainActor
final class WatchResponsiveWorkoutLayoutTests: WatchUITestBaseCase {
    override var uiScenario: LaunchScenario? { .responsiveLayout }

    func testStairClimberPreviewKeepsStartAndLevelControlsVisible() throws {
        openPreview(for: "stair-climber")
        assertFirstViewportButtons([
            WatchAXID.workoutPreviewLevelDecrease,
            WatchAXID.workoutPreviewLevelIncrease,
            WatchAXID.workoutPreviewCardioIndoorButton
        ], screenshot: "stair-climber-preview")
        XCTAssertTrue(elementExists(WatchAXID.workoutPreviewLevelValue, timeout: 2))
        XCTAssertFalse(app.buttons[WatchAXID.workoutPreviewCardioOutdoorButton].exists)
        assertTouchTargetsAtLeast44([
            WatchAXID.workoutPreviewLevelDecrease,
            WatchAXID.workoutPreviewLevelIncrease,
            WatchAXID.workoutPreviewCardioIndoorButton
        ])

        let level = app.staticTexts[WatchAXID.workoutPreviewLevelValue].firstMatch
        let initialLevel = level.label
        app.buttons[WatchAXID.workoutPreviewLevelIncrease].tap()
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label != %@", initialLevel),
                object: level
            )], timeout: 5),
            .completed,
            "Preview level control should update its visible value"
        )
    }

    func testEllipticalPreviewKeepsStartAndLevelControlsVisible() throws {
        openPreview(for: "elliptical")
        assertFirstViewportButtons([
            WatchAXID.workoutPreviewLevelDecrease,
            WatchAXID.workoutPreviewLevelIncrease,
            WatchAXID.workoutPreviewCardioIndoorButton
        ], screenshot: "elliptical-preview")
        XCTAssertTrue(elementExists(WatchAXID.workoutPreviewLevelValue, timeout: 2))
        XCTAssertFalse(app.buttons[WatchAXID.workoutPreviewCardioOutdoorButton].exists)
    }

    func testStairClimberRecallsFinalLevelAfterRelaunch() throws {
        let configuration = LaunchConfiguration(
            resetState: false, scenario: .responsiveLayout,
            // The simulated session has no HealthKit workout UUID. Capture the normal saved-workout layout.
            additionalArguments: ["--ui-watch-home-empty", "-workoutBackupIncomplete", "NO",
                                  "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        )
        launchApp(with: configuration)
        openPreview(for: "stair-climber")
        let preview = app.staticTexts[WatchAXID.workoutPreviewLevelValue]
        let initial = try XCTUnwrap(Int(preview.label))
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewCardioIndoorButton))
        XCTAssertTrue(elementExists("watch-cardio-main-metrics", timeout: 10))
        for _ in 0..<2 { app.swipeLeft() }
        let live = app.staticTexts[WatchAXID.cardioLevelValue]
        XCTAssertTrue(live.waitForExistence(timeout: 5))
        XCTAssertEqual(live.label, String(initial))
        let finalLevel = initial == 6 ? 7 : 6
        let adjustment = finalLevel > initial ? WatchAXID.cardioLevelIncrease : WatchAXID.cardioLevelDecrease
        for _ in 0..<abs(finalLevel - initial) { XCTAssertTrue(tapElement(adjustment)) }
        XCTAssertEqual(live.label, String(finalLevel))

        for _ in 0..<3 { app.swipeRight() }
        XCTAssertTrue(tapElement(WatchAXID.sessionControlsEndButton))
        let confirm = app.buttons.matching(NSPredicate(format: "label IN %@", ["End Workout", "운동 종료"])).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        if elementExists(WatchAXID.sessionSummaryEffortSheet, timeout: 5) {
            XCTAssertTrue(tapElement(WatchAXID.sessionSummaryEffortDoneButton))
        }
        captureDesignState("F07", visible: WatchAXID.sessionSummaryScreen)
        XCTAssertTrue(tapElement(WatchAXID.sessionSummaryDoneButton))
        XCTAssertTrue(elementExists(WatchAXID.homeRoot, timeout: 10))

        launchApp(with: configuration)
        openPreview(for: "stair-climber")
        let recalled = app.staticTexts[WatchAXID.workoutPreviewLevelValue]
        XCTAssertEqual(recalled.label, String(finalLevel))
        let startButton = app.buttons[WatchAXID.workoutPreviewCardioIndoorButton]
        XCTAssertLessThanOrEqual(recalled.frame.maxY, startButton.frame.minY)
        captureDesignState("P04", visible: WatchAXID.workoutPreviewLevelValue)
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewCardioIndoorButton))
        let started = app.staticTexts["watch-cardio-machine-level"]
        XCTAssertTrue(started.waitForExistence(timeout: 10))
        XCTAssertEqual(started.label, String(finalLevel))
    }

    func testRunningPreviewKeepsIndoorAndOutdoorStartsVisible() throws {
        openPreview(for: "running")
        assertFirstViewportButtons([
            WatchAXID.workoutPreviewCardioIndoorButton,
            WatchAXID.workoutPreviewCardioOutdoorButton
        ], screenshot: "running-preview")
        XCTAssertFalse(app.buttons[WatchAXID.workoutPreviewLevelIncrease].exists)
        assertTouchTargetsAtLeast44([
            WatchAXID.workoutPreviewCardioIndoorButton,
            WatchAXID.workoutPreviewCardioOutdoorButton
        ])
    }

    func testOutdoorStartErrorStillAllowsIndoorRecovery() throws {
        relaunchApp(withAdditionalArguments: ["--ui-force-cardio-start-error"])
        openPreview(for: "running")
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewCardioOutdoorButton, timeout: 5))
        XCTAssertTrue(elementExists("watch-workout-preview-start-error", timeout: 5))
        assertFirstViewportButtons([
            WatchAXID.workoutPreviewCardioIndoorButton,
            WatchAXID.workoutPreviewCardioOutdoorButton
        ], screenshot: "running-start-error")
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewCardioIndoorButton, timeout: 5))
        XCTAssertTrue(elementExists(WatchAXID.sessionPagingRoot, timeout: 10),
                      "Indoor start should remain available after an outdoor failure")
    }

    func testStrengthPreviewKeepsStartVisible() throws {
        openPreview(for: "ui-test-squat")
        XCTAssertTrue(elementExists(WatchAXID.workoutPreviewStrengthList, timeout: 3))
        assertFirstViewportButtons([WatchAXID.workoutPreviewStartButton], screenshot: "strength-preview")
        assertTouchTargetsAtLeast44([WatchAXID.workoutPreviewStartButton])
    }

    func testKoreanXXXLStairClimberKeepsStartVisibleAndLevelReachable() throws {
        relaunchApp(withAdditionalArguments: [
            "-AppleLanguages", "(ko)",
            "-AppleLocale", "ko_KR",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"
        ])
        openPreview(for: "stair-climber")
        assertFirstViewportButtons([WatchAXID.workoutPreviewCardioIndoorButton], screenshot: "korean-xxxl-stair-preview")

        let decrease = app.buttons[WatchAXID.workoutPreviewLevelDecrease]
        let increase = app.buttons[WatchAXID.workoutPreviewLevelIncrease]
        XCTAssertTrue(decrease.waitForExistence(timeout: 5))
        XCTAssertTrue(increase.waitForExistence(timeout: 5))
        let scrollView = app.scrollViews.firstMatch
        XCTAssertTrue(scrollView.exists, "Cardio preview should offer a scroll fallback at large text sizes")
        for _ in 0..<3 where !(decrease.isHittable && increase.isHittable) {
            scrollView.swipeUp()
        }
        XCTAssertTrue(decrease.isHittable, "Decrease level should be reachable with bounded scrolling")
        XCTAssertTrue(increase.isHittable, "Increase level should be reachable with bounded scrolling")
        addScreenshotAttachment(named: defaultArtifactName(suffix: "korean-xxxl-stair-level"))
    }

    func testActiveMachineLevelControlsFitAfterCardioStart() throws {
        openPreview(for: "stair-climber")
        assertFirstViewportButtons([WatchAXID.workoutPreviewCardioIndoorButton], screenshot: "stair-climber-before-start")
        app.buttons[WatchAXID.workoutPreviewCardioIndoorButton].tap()
        XCTAssertTrue(elementExists(WatchAXID.sessionPagingRoot, timeout: 10))

        // Cardio opens on Main Metrics; the secondary page is two left swipes away.
        for _ in 0..<2 { app.swipeLeft() }
        XCTAssertTrue(elementExists(WatchAXID.cardioLevelValue, timeout: 5), "Machine level page should open")
        let level = app.staticTexts[WatchAXID.cardioLevelValue].firstMatch
        let initialLevel = level.label
        app.buttons[WatchAXID.cardioLevelIncrease].tap()
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label != %@", initialLevel),
                object: level
            )], timeout: 5),
            .completed,
            "Active machine level should change during the workout"
        )
        assertFirstViewportButtons([
            WatchAXID.cardioLevelDecrease,
            WatchAXID.cardioLevelIncrease
        ], screenshot: "active-machine-level")
        assertTouchTargetsAtLeast44([WatchAXID.cardioLevelDecrease, WatchAXID.cardioLevelIncrease])
    }

    func testKoreanXXXLCardioBottomMetricsRemainReachable() throws {
        relaunchApp(withAdditionalArguments: [
            "-AppleLanguages", "(ko)",
            "-AppleLocale", "ko_KR",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"
        ])
        openPreview(for: "running")
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewCardioIndoorButton, timeout: 5))
        XCTAssertTrue(elementExists(WatchAXID.sessionPagingRoot, timeout: 10))
        XCTAssertTrue(elementExists("watch-running-distance-metrics", timeout: 5))
        app.swipeLeft()
        XCTAssertTrue(app.staticTexts["달리기"].firstMatch.waitForExistence(timeout: 5),
                      "The cardio activity title should use the Watch Korean catalog")

        XCTAssertTrue(elementExists("watch-cardio-calories-value"), "The activity header should include calories")
        let bottomMetric = app.descendants(matching: .any)["watch-cardio-main-heart-rate-zones"].firstMatch
        let scrollView = app.scrollViews["watch-cardio-main-metrics"].firstMatch
        XCTAssertTrue(scrollView.exists, "Cardio metrics should offer vertical scrolling")
        for _ in 0..<3 where !bottomMetric.isHittable {
            scrollView.swipeUp()
        }
        XCTAssertTrue(bottomMetric.exists && bottomMetric.isHittable, "Heart rate zones should be reachable at large text sizes")
        addScreenshotAttachment(named: defaultArtifactName(suffix: "korean-xxxl-cardio-bottom"))
    }

    func testKoreanXXXLRestTimerKeepsPrimaryActionsReachable() throws {
        relaunchApp(withAdditionalArguments: [
            "-AppleLanguages", "(ko)",
            "-AppleLocale", "ko_KR",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"
        ])
        startFixtureStrengthWorkout()
        completeOneSetAndReachRestTimer()

        let countdown = app.staticTexts["watch-rest-timer-countdown"]
        XCTAssertTrue(countdown.waitForExistence(timeout: 5))
        XCTAssertTrue(countdown.isHittable, "Remaining rest time should be visible without scrolling")
        let rpe = app.buttons[WatchAXID.restTimerRPERate]
        XCTAssertTrue(rpe.waitForExistence(timeout: 5), "RPE entry should remain discoverable at large text sizes")
        XCTAssertTrue(rpe.isHittable, "RPE entry should be reachable without scrolling")

        let actions = ["watch-rest-timer-add-time", WatchAXID.restTimerSkipButton]
        let scrollView = app.scrollViews.firstMatch
        for _ in 0..<3 where !actions.allSatisfy({ app.buttons[$0].isHittable }) && scrollView.exists {
            scrollView.swipeUp()
        }
        for identifier in actions {
            let button = app.buttons[identifier]
            XCTAssertTrue(button.waitForExistence(timeout: 5), "Missing \(identifier)")
            XCTAssertTrue(button.isHittable, "\(identifier) should be reachable with bounded scrolling")
            XCTAssertGreaterThanOrEqual(button.frame.height, 44, "\(identifier) should have a practical touch target")
        }
        addScreenshotAttachment(named: defaultArtifactName(suffix: "korean-xxxl-rest-actions"))
    }

    func testKoreanXXXLStrengthControlsKeepPrimaryActionsReachable() throws {
        relaunchApp(withAdditionalArguments: [
            "--ui-watch-strength-start-controls",
            "-AppleLanguages", "(ko)",
            "-AppleLocale", "ko_KR",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"
        ])
        startFixtureStrengthWorkout()
        openControlsPage()

        let actions = [WatchAXID.sessionControlsPauseResumeButton, WatchAXID.sessionControlsEndButton]
        assertFirstViewportButtons(actions, screenshot: "korean-xxxl-strength-controls")
        assertTouchTargetsAtLeast44(actions)
    }

    private func assertTouchTargetsAtLeast44(_ identifiers: [String]) {
        for identifier in identifiers {
            let button = app.buttons[identifier].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 5), "Missing \(identifier)")
            XCTAssertGreaterThanOrEqual(button.frame.width, 44,
                                        "\(identifier) should have a practical touch target width")
            XCTAssertGreaterThanOrEqual(button.frame.height, 44,
                                        "\(identifier) should have a practical touch target height")
        }
    }

    private func openPreview(for exerciseID: String) {
        openAllExercises()
        let identifier = "watch-quickstart-exercise-\(exerciseID)"
        guard let exercise = findQuickStartExercise(identifier: identifier, maxSwipes: 20) else {
            XCTFail("Fixture \(exerciseID) should be hittable in All Exercises")
            return
        }
        exercise.tap()
        XCTAssertTrue(elementExists(WatchAXID.workoutPreviewScreen, timeout: 5))
    }

}
