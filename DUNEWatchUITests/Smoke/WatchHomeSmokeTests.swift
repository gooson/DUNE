import XCTest

@MainActor
final class WatchHomeSmokeTests: WatchUITestBaseCase {
    func testHomeRenders() throws {
        ensureHomeVisible()
    }

    func testNavigateToAllExercises() throws {
        openAllExercises()
    }

    func testAllExercisesShowsFixtureSurface() throws {
        openAllExercises()
        XCTAssertNotNil(
            findQuickStartExercise(identifier: WatchAXID.quickStartExerciseSquat),
            "Fixture Squat should be hittable in the All Exercises list"
        )
    }

    func testStartPromptReturnsAfterCarouselScroll() throws {
        launchApp(with: LaunchConfiguration(scenario: .responsiveLayout))

        app.swipeUp()
        let exerciseCards = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "watch-home-card-preferred-")
        )
        let viewport = app.frame
        let exerciseCard = exerciseCards.allElementsBoundByIndex.first { card in
            viewport.contains(CGPoint(x: card.frame.midX, y: card.frame.midY)) && card.isHittable
        }

        XCTAssertNotNil(exerciseCard, "A preferred exercise should be visible after scrolling")
        guard let exerciseCard else { return }
        let start = app.buttons[exerciseCard.identifier.replacingOccurrences(of: "watch-home-card-", with: "watch-home-start-")].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 5), "Start should reappear when scrolling stops")
        XCTAssertTrue(start.isHittable, "The settled card should expose a separate Start action")
        addScreenshotAttachment(named: "watch-design-map-H03")
        exerciseCard.tap()
        XCTAssertTrue(elementExists(WatchAXID.workoutPreviewScreen))
    }

    func testRecentStrengthCardStartsDirectly() throws {
        launchApp(with: LaunchConfiguration(scenario: .defaultSeeded,
                                           additionalArguments: ["--ui-watch-recent-card"]))
        let card = app.buttons["watch-home-card-recent-ui-test-squat"].firstMatch
        let start = app.buttons["watch-home-start-recent-ui-test-squat"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "The seeded recent card should render")
        XCTAssertTrue(start.waitForExistence(timeout: 5), "The recent card should have a direct Start action")
        XCTAssertTrue(start.isHittable)
        addScreenshotAttachment(named: "watch-design-map-H02-direct-start")
        start.tap()
        XCTAssertNotNil(waitForAny([
            WatchAXID.sessionPagingRoot,
            WatchAXID.setInputScreen,
            WatchAXID.sessionMetricsScreen,
            WatchAXID.sessionMetricsCompleteSetButton
        ], timeout: 8), "Start should open a workout session without opening the preview")
        XCTAssertFalse(app.descendants(matching: .any)[WatchAXID.workoutPreviewScreen].firstMatch.exists)
        addScreenshotAttachment(named: "watch-home-direct-strength-running")
    }

    func testStairCardStartsDirectly() throws {
        launchApp(with: LaunchConfiguration(scenario: .responsiveLayout,
                                           additionalArguments: ["-workoutBackupIncomplete", "NO"]))
        let start = app.buttons["watch-home-start-preferred-stair-climber"].firstMatch
        for _ in 0..<8 {
            if start.exists, start.isHittable, app.frame.contains(CGPoint(x: start.frame.midX, y: start.frame.midY)) {
                break
            }
            app.swipeUp()
        }
        XCTAssertTrue(start.exists && start.isHittable && app.frame.contains(CGPoint(x: start.frame.midX, y: start.frame.midY)))
        start.tap()
        XCTAssertTrue(app.staticTexts["watch-cardio-elapsed-time"].firstMatch.waitForExistence(timeout: 8))
        XCTAssertTrue(elementExists("watch-cardio-machine-level"), "The main metrics should show the restored or default stair level")
        XCTAssertFalse(app.descendants(matching: .any)[WatchAXID.workoutPreviewScreen].firstMatch.exists)
        addScreenshotAttachment(named: "watch-home-direct-stair-running")
    }

    func testHomeStartControlsDesignMap() throws {
        launchApp(with: LaunchConfiguration(scenario: .responsiveLayout,
                                           additionalArguments: ["--ui-watch-design-routine"]))
        let routineStart = app.buttons["watch-home-start-routine-00000000-0000-4000-8000-000000000001"].firstMatch
        XCTAssertTrue(routineStart.waitForExistence(timeout: 5))
        XCTAssertTrue(routineStart.isHittable)
        XCTAssertTrue(app.frame.contains(routineStart.frame), "Routine Start must fit in the initial viewport")
        addScreenshotAttachment(named: "watch-design-map-H01-direct-start")

        launchApp(with: LaunchConfiguration(scenario: .defaultSeeded,
                                           additionalArguments: ["--ui-watch-recent-card"]))
        XCTAssertTrue(app.buttons["watch-home-start-recent-ui-test-squat"]
            .firstMatch.waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "watch-design-map-H02-direct-start")

        launchApp(with: LaunchConfiguration(scenario: .responsiveLayout))
        app.swipeUp()
        let preferredStarts = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "watch-home-start-preferred-")
        )
        let start = preferredStarts.allElementsBoundByIndex.first { $0.isHittable }
        XCTAssertNotNil(start, "The settled preferred card should have a direct Start action")
        addScreenshotAttachment(named: "watch-design-map-H03-direct-start")
    }
}
