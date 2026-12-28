import XCTest

/// Verifies that every persisted phone theme has a legible Watch entry scene.
@MainActor
final class WatchThemeMatrixUITests: WatchUITestBaseCase {
    func testDesertWorkoutTheme() { captureWorkoutTheme("desertWarm", named: "Desert") }
    func testOceanWorkoutTheme() { captureWorkoutTheme("oceanCool", named: "Ocean") }
    func testForestWorkoutTheme() { captureWorkoutTheme("forestGreen", named: "Forest") }
    func testSakuraWorkoutTheme() { captureWorkoutTheme("sakuraCalm", named: "Sakura") }
    func testArcticWorkoutTheme() { captureWorkoutTheme("arcticDawn", named: "Arctic") }
    func testSolarWorkoutTheme() { captureWorkoutTheme("solarPop", named: "Solar") }
    func testContourWorkoutTheme() { captureWorkoutTheme("contourAtlas", named: "Contour") }
    func testWaterLiliesWorkoutTheme() { captureWorkoutTheme("waterLilies", named: "Water Lilies") }
    func testPatisserieWorkoutTheme() { captureWorkoutTheme("patisserie", named: "Pâtisserie") }
    func testCrimsonWakeWorkoutTheme() { captureWorkoutTheme("crimsonWake", named: "Crimson Wake") }
    func testQuietHandWorkoutTheme() { captureWorkoutTheme("quietHand", named: "The Quiet Hand") }
    func testNacreWorkoutTheme() { captureWorkoutTheme("nacre", named: "Nacre") }
    func testRedBreathWorkoutTheme() { captureWorkoutTheme("redBreath", named: "Red Breath") }

    func testDesertHomeAndExerciseList() { captureHomeAndExerciseList("desertWarm", named: "Desert") }

    func testPrimaryAppIconOnLauncher() {
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5)
                      || app.state == .runningBackgroundSuspended)

        let launcher = XCUIApplication(bundleIdentifier: "com.apple.Carousel")
        let icon = launcher.descendants(matching: .any).matching(
            NSPredicate(format: "label ==[c] %@", "DUNE")
        ).firstMatch
        if !icon.waitForExistence(timeout: 3) {
            XCUIDevice.shared.press(.home)
        }
        XCTAssertTrue(icon.waitForExistence(timeout: 5), launcher.debugDescription)
        XCTAssertTrue(icon.isHittable, "DUNE icon must be visible on the Watch launcher")
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Watch system DUNE launcher icon"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        icon.tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
    }

    func testOceanHomeAndExerciseList() { captureHomeAndExerciseList("oceanCool", named: "Ocean") }
    func testForestHomeAndExerciseList() { captureHomeAndExerciseList("forestGreen", named: "Forest") }
    func testSakuraHomeAndExerciseList() { captureHomeAndExerciseList("sakuraCalm", named: "Sakura") }
    func testArcticHomeAndExerciseList() { captureHomeAndExerciseList("arcticDawn", named: "Arctic") }
    func testSolarHomeAndExerciseList() { captureHomeAndExerciseList("solarPop", named: "Solar") }
    func testContourHomeAndExerciseList() { captureHomeAndExerciseList("contourAtlas", named: "Contour") }
    func testWaterLiliesHomeAndExerciseList() { captureHomeAndExerciseList("waterLilies", named: "Water Lilies") }
    func testPatisserieHomeAndExerciseList() { captureHomeAndExerciseList("patisserie", named: "Pâtisserie") }
    func testCrimsonWakeHomeAndExerciseList() { captureHomeAndExerciseList("crimsonWake", named: "Crimson Wake") }
    func testQuietHandHomeAndExerciseList() { captureHomeAndExerciseList("quietHand", named: "The Quiet Hand") }
    func testNacreHomeAndExerciseList() { captureHomeAndExerciseList("nacre", named: "Nacre") }
    func testRedBreathHomeAndExerciseList() { captureHomeAndExerciseList("redBreath", named: "Red Breath") }

    func testWeightRepsDesignMapCapture() {
        captureDesignMapMetrics(WatchAXID.quickStartExerciseSquat, state: "S01")
    }

    func testRepsOnlyDesignMapCapture() {
        captureDesignMapMetrics(WatchAXID.quickStartExerciseCrunch, state: "S02")
    }

    func testDurationDesignMapCapture() {
        captureDesignMapMetrics(WatchAXID.quickStartExercisePlank, state: "S03")
    }

    func testStoreScreenshotForCrunchWorkout() {
        captureDesignMapMetrics(
            WatchAXID.quickStartExerciseCrunch,
            state: "Store Watch workout",
            extraLaunchArguments: ["-workoutBackupIncomplete", "NO"]
        )
        XCTAssertFalse(elementExists("workout-backup-incomplete", timeout: 1))
    }

    private func captureHomeAndExerciseList(_ rawValue: String, named name: String) {
        launchApp(with: LaunchConfiguration(
            scenario: .defaultSeeded,
            additionalArguments: ["--ui-theme", rawValue, "-workoutBackupIncomplete", "NO"]
        ))
        ensureThemeHomeVisible()
        captureThemeScene("\(name) Watch Home")

        openThemeExerciseList()
        XCTAssertNotNil(findQuickStartExercise(identifier: WatchAXID.quickStartExerciseSquat))
        captureThemeScene("\(name) Watch All Exercises")
    }

    private func captureWorkoutTheme(_ rawValue: String, named name: String) {
        launchApp(with: LaunchConfiguration(
            scenario: .defaultSeeded,
            additionalArguments: ["--ui-theme", rawValue, "-workoutBackupIncomplete", "NO"]
        ))
        ensureThemeHomeVisible()
        openThemeExerciseList()
        guard let squat = findQuickStartExercise(identifier: WatchAXID.quickStartExerciseSquat) else {
            XCTFail("\(name): fixture squat must be reachable")
            return
        }
        squat.tap()
        XCTAssertTrue(elementExists(WatchAXID.workoutPreviewScreen, timeout: 5))
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewStartButton))
        dismissSetInputSheetIfNeeded()
        XCTAssertTrue(elementExists(WatchAXID.sessionMetricsScreen, timeout: 8))
        captureThemeScene("\(name) Watch Workout")
    }

    private func ensureThemeHomeVisible() {
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        XCTAssertTrue(elementExists(WatchAXID.homeRoot, timeout: 10))
        // The lazy carousel initially exposes Popular cards. The outer root
        // identifier replaces the carousel identifier, and All Exercises is below.
        let card = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "watch-home-card-")
        ).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "Seeded Home must render an exercise card")
        XCTAssertTrue(card.isHittable, "The first Home exercise card must be visible")
    }

    private func openThemeExerciseList() {
        let home = app.scrollViews[WatchAXID.homeRoot].firstMatch
        let allExercises = app.buttons[WatchAXID.homeAllExercisesCard].firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 5))
        for swipe in 0...10 {
            if allExercises.exists && allExercises.isHittable {
                allExercises.tap()
                ensureQuickStartVisible()
                return
            }
            if swipe < 10 {
                home.swipeUp(velocity: .slow)
            }
        }
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "Theme-Home-unreachable-All-Exercises"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        XCTFail("All Exercises must be reachable by scrolling the seeded Home")
    }

    private func captureThemeScene(_ name: String) {
        XCTAssertFalse(elementExists("workout-backup-incomplete", timeout: 1), "Backup status obscures \(name)")
        addScreenshotAttachment(named: name)
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "hierarchy-\(name)"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
    }

    private func captureDesignMapMetrics(
        _ exerciseIdentifier: String,
        state: String,
        extraLaunchArguments: [String] = []
    ) {
        launchApp(with: LaunchConfiguration(
            scenario: .defaultSeeded,
            additionalArguments: ["--ui-theme", "desertWarm"] + extraLaunchArguments
        ))
        ensureHomeVisible()
        openAllExercises()
        guard let exercise = findQuickStartExercise(identifier: exerciseIdentifier) else {
            XCTFail("\(state): fixture exercise must be reachable")
            return
        }
        exercise.tap()
        XCTAssertTrue(elementExists(WatchAXID.workoutPreviewScreen, timeout: 5))
        XCTAssertTrue(tapElement(WatchAXID.workoutPreviewStartButton))
        dismissSetInputSheetIfNeeded()
        captureDesignState(state, visible: WatchAXID.sessionMetricsScreen)
    }
}
