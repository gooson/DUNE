import XCTest

@MainActor
final class WatchSetRPEEntryUITests: WatchUITestBaseCase {
    func testRestTimerShortTapAndLongPressAdjustment() throws {
        relaunchApp(withAdditionalArguments: [
            "--ui-watch-recent-card", "-workoutBackupIncomplete", "NO",
            "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"
        ])
        startFixtureStrengthWorkout(fromRecentCard: true)
        completeOneSetAndReachRestTimer()

        let countdown = app.staticTexts["watch-rest-timer-countdown"].firstMatch
        let addTime = app.buttons["watch-rest-timer-add-time"].firstMatch
        XCTAssertTrue(countdown.waitForExistence(timeout: 5))
        assertFirstViewportButtons(
            ["watch-rest-timer-add-time", WatchAXID.restTimerRPERate, WatchAXID.restTimerSkipButton],
            screenshot: "watch-rest-adjustment-default"
        )
        XCTAssertFalse(elementExists("workout-backup-incomplete", timeout: 1),
                       "Backup status should not cover the rest timer capture")
        captureDesignState("S09", visible: WatchAXID.restTimerScreen)

        let beforeShortTap = try countdownSample(countdown)
        addTime.tap()
        let afterShortTap = try countdownSample(countdown)
        assertTimerAdjustment(from: beforeShortTap, to: afterShortTap, expectedSeconds: 30)

        let beforeLongPress = try countdownSample(countdown)
        addTime.press(forDuration: 0.7)
        let decrease = app.buttons["watch-rest-timer-decrease-time"].firstMatch
        let increase = app.buttons["watch-rest-timer-increase-time"].firstMatch
        let done = app.buttons["watch-rest-timer-adjustment-done"].firstMatch
        assertFirstViewportButtons(
            ["watch-rest-timer-decrease-time", "watch-rest-timer-increase-time", "watch-rest-timer-adjustment-done"],
            screenshot: "watch-rest-adjustment-controls"
        )
        XCTAssertTrue(elementExists(WatchAXID.restTimerScreen, timeout: 5), "Adjustment should stay on the timer")
        let afterLongPress = try countdownSample(countdown)
        assertTimerAdjustment(from: beforeLongPress, to: afterLongPress, expectedSeconds: 0)
        for button in [decrease, increase, done] {
            XCTAssertGreaterThanOrEqual(button.frame.width, 44)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44)
        }
        XCTAssertFalse(elementExists("workout-backup-incomplete", timeout: 1),
                       "Backup status should not cover the rest timer capture")
        captureDesignState("S18", visible: WatchAXID.restTimerScreen)

        let beforeDecrease = try countdownSample(countdown)
        decrease.tap()
        let afterDecrease = try countdownSample(countdown)
        assertTimerAdjustment(from: beforeDecrease, to: afterDecrease, expectedSeconds: -10)

        let beforeIncrease = try countdownSample(countdown)
        increase.tap()
        let afterIncrease = try countdownSample(countdown)
        assertTimerAdjustment(from: beforeIncrease, to: afterIncrease, expectedSeconds: 10)

        let runningLabel = countdown.label
        XCTAssertEqual(
            XCTWaiter.wait(
                for: [XCTNSPredicateExpectation(
                    predicate: NSPredicate(format: "label != %@", runningLabel),
                    object: countdown
                )],
                timeout: 5
            ),
            .completed,
            "Countdown should continue while adjustment controls are open"
        )
        done.tap()
        XCTAssertTrue(addTime.waitForExistence(timeout: 5), "Done should restore the +30s control")
        XCTAssertTrue(addTime.isHittable)
        XCTAssertFalse(decrease.exists, "Done should dismiss adjustment controls")

        addTime.press(forDuration: 0.7)
        XCTAssertTrue(decrease.waitForExistence(timeout: 5))
        for _ in 0..<15 {
            guard decrease.exists, decrease.isEnabled else { break }
            decrease.tap()
        }
        XCTAssertTrue(elementExists(WatchAXID.setInputScreen, timeout: 15),
                      "Rest should finish at the adjusted deadline while the controls are open")
        XCTAssertFalse(elementExists(WatchAXID.restTimerScreen, timeout: 1))
    }

    func testFirstSetCanRateRPEWhenNoEstimateExists() throws {
        startFixtureStrengthWorkout()
        completeOneSetAndReachRestTimer()

        XCTAssertFalse(elementExists(WatchAXID.restTimerRPEBadge, timeout: 1))
        let addTime = app.buttons["watch-rest-timer-add-time"].firstMatch
        let rateRPE = app.buttons[WatchAXID.restTimerRPERate].firstMatch
        let skip = app.buttons[WatchAXID.restTimerSkipButton].firstMatch
        XCTAssertTrue(addTime.waitForExistence(timeout: 5))
        XCTAssertTrue(rateRPE.waitForExistence(timeout: 5))
        XCTAssertTrue(skip.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(rateRPE.frame.width, 44)
        XCTAssertGreaterThanOrEqual(rateRPE.frame.minX - addTime.frame.maxX, 3)
        XCTAssertGreaterThanOrEqual(skip.frame.minX - rateRPE.frame.maxX, 3)
        XCTAssertTrue(rateRPE.isHittable)
        // Let the Watch transition finish before saving the actual screen frame.
        sleep(1)
        captureDesignState("S09", visible: WatchAXID.restTimerScreen)
        XCTAssertTrue(tapElement(WatchAXID.restTimerRPERate, timeout: 5))
        XCTAssertTrue(elementExists(WatchAXID.restTimerRPEConfirm, timeout: 5))
        assertFirstViewportButtons([WatchAXID.restTimerRPEConfirm], screenshot: "rest-rpe-confirm-first-viewport")
        XCTAssertGreaterThanOrEqual(app.buttons[WatchAXID.restTimerRPEConfirm].firstMatch.frame.height, 44)
        captureDesignState("S10", visible: "watch-rest-timer-rpe-sheet")
        XCTAssertTrue(tapElement(WatchAXID.restTimerRPEConfirm, timeout: 5))
        XCTAssertTrue(elementExists(WatchAXID.restTimerScreen, timeout: 5))
        XCTAssertTrue(elementExists(WatchAXID.restTimerRPEBadge, timeout: 5))
        captureDesignState("S16", visible: WatchAXID.restTimerScreen)
    }

    func testLastSetRPEConfirmationReturnsToFinishOptions() throws {
        startFixtureStrengthWorkout()

        for setIndex in 1...fixtureStrengthSetCount {
            dismissSetInputSheetIfNeeded()
            XCTAssertTrue(
                tapElement(WatchAXID.sessionMetricsCompleteSetButton, timeout: 5),
                "Complete Set should be available for set \(setIndex)"
            )
            if setIndex < fixtureStrengthSetCount {
                XCTAssertTrue(elementExists(WatchAXID.restTimerScreen, timeout: 5))
                skipRestTimer()
            }
        }

        XCTAssertTrue(tapElement(WatchAXID.lastSetRPEAction, timeout: 5))
        XCTAssertTrue(elementExists(WatchAXID.lastSetRPESheet, timeout: 5))
        XCTAssertTrue(tapElement(WatchAXID.lastSetRPEIncrement, timeout: 5))
        XCTAssertTrue(tapElement(WatchAXID.lastSetRPEDecrement, timeout: 5))
        XCTAssertTrue(tapElement(WatchAXID.lastSetRPEConfirm, timeout: 5))
        XCTAssertTrue(elementExists(WatchAXID.sessionMetricsLastSetFinish, timeout: 5))
    }

    func testCoachAppliesWeightAndRepsAfterRest() throws {
        let plan = openCoachForMissedTarget()
        captureDesignState("S09-coach", visible: "watch-next-set-detail")
        XCTAssertTrue(tapElement("watch-next-set-reason"))
        XCTAssertTrue(app.staticTexts["지난 운동"].waitForExistence(timeout: 3))
        XCTAssertTrue(tapElement("watch-next-set-back"))
        XCTAssertTrue(tapElement("watch-next-set-apply"))
        XCTAssertTrue(app.buttons["watch-next-set-summary"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["watch-next-set-summary"].label.contains("선택 완료"))
        captureDesignState("S09-selected", visible: "watch-next-set-summary")
        skipRestTimer()
        XCTAssertTrue(elementExists(WatchAXID.setInputScreen))
        XCTAssertEqual(app.staticTexts["watch-set-input-weight-value"].label, "37.5")
        XCTAssertEqual(app.staticTexts["watch-set-input-reps-value"].label, "7")
        captureDesignState("S07-coach", visible: "watch-set-input-reps-value")
        dismissSetInputSheetIfNeeded()
        XCTAssertTrue(tapElement(WatchAXID.sessionMetricsCompleteSetButton))
        XCTAssertTrue(tapElement("watch-next-set-summary"))
        XCTAssertTrue(elementExists("watch-next-set-detail"))
        XCTAssertTrue(tapElement("watch-next-set-keep"))
        assertNextSetMatchesPlan(plan)
    }

    func testCoachKeepPreservesPlanAfterRest() {
        let plan = openCoachForMissedTarget()
        let summary = app.buttons["watch-next-set-summary"]
        XCTAssertTrue(tapElement("watch-next-set-keep"))
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertTrue(summary.label.contains("선택 완료"))
        assertNextSetMatchesPlan(plan)
    }

    func testCoachUndoRestoresPlanAfterRest() {
        let plan = openCoachForMissedTarget()
        let summary = app.buttons["watch-next-set-summary"]
        XCTAssertTrue(tapElement("watch-next-set-apply"))
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertTrue(summary.label.contains("선택 완료"))
        XCTAssertTrue(tapElement("watch-next-set-summary"))
        XCTAssertFalse(elementExists("watch-next-set-apply", timeout: 1))
        XCTAssertTrue(tapElement("watch-next-set-undo"))
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertFalse(summary.label.contains("선택 완료"))
        assertUnselectedInput(plan)
    }

    func testCoachKeepThenUndoPreservesInputAfterRest() {
        let plan = openCoachForMissedTarget()
        XCTAssertTrue(tapElement("watch-next-set-keep"))
        XCTAssertTrue(tapElement("watch-next-set-summary"))
        XCTAssertFalse(elementExists("watch-next-set-apply", timeout: 1))
        XCTAssertTrue(tapElement("watch-next-set-undo"))
        assertUnselectedInput(plan)
    }

    func testCoachWithoutSelectionPreservesInputAfterRest() {
        let plan = openCoachForMissedTarget(showDetail: false)
        assertUnselectedInput(plan)
    }

    private func assertUnselectedInput(_ plan: (weight: String, reps: String)) {
        skipRestTimer()
        XCTAssertTrue(elementExists(WatchAXID.setInputScreen))
        XCTAssertEqual(app.staticTexts["watch-set-input-weight-value"].label, plan.weight)
        XCTAssertEqual(app.staticTexts["watch-set-input-reps-value"].label, "7")
        XCTAssertTrue(elementExists("watch-set-input-use-lighter-weight"))
    }

    private func openCoachForMissedTarget(showDetail: Bool = true) -> (weight: String, reps: String) {
        relaunchApp(withAdditionalArguments: [
            "--ui-watch-next-set-coach", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"
        ])
        startFixtureStrengthWorkout()
        let weight = app.staticTexts["watch-set-input-weight-value"]
        let reps = app.staticTexts["watch-set-input-reps-value"]
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        XCTAssertTrue(reps.waitForExistence(timeout: 5))
        let plan = (weight: weight.label, reps: reps.label)
        XCTAssertTrue(tapElement("watch-set-input-reps-decrement"))
        dismissSetInputSheetIfNeeded()
        XCTAssertTrue(tapElement(WatchAXID.sessionMetricsCompleteSetButton))
        XCTAssertTrue(tapElement(WatchAXID.restTimerRPERate))
        XCTAssertTrue(tapElement("watch-rest-rpe-increase"))
        XCTAssertTrue(tapElement("watch-rest-rpe-increase"))
        XCTAssertTrue(tapElement(WatchAXID.restTimerRPEConfirm))
        XCTAssertTrue(elementExists(WatchAXID.restTimerRPEBadge))
        guard showDetail else { return plan }
        XCTAssertTrue(tapElement("watch-next-set-summary"))
        XCTAssertTrue(elementExists("watch-next-set-detail"))
        return plan
    }

    private func assertNextSetMatchesPlan(_ plan: (weight: String, reps: String)) {
        skipRestTimer()
        XCTAssertTrue(elementExists(WatchAXID.setInputScreen))
        XCTAssertEqual(app.staticTexts["watch-set-input-weight-value"].label, plan.weight)
        XCTAssertEqual(app.staticTexts["watch-set-input-reps-value"].label, plan.reps)
    }

    func testMissedTargetOffersExplicitLighterWeight() throws {
        startFixtureStrengthWorkout()
        XCTAssertTrue(elementExists(WatchAXID.setInputScreen, timeout: 5))
        XCTAssertTrue(tapElement("watch-set-input-reps-decrement", timeout: 5))
        dismissSetInputSheetIfNeeded()
        XCTAssertTrue(tapElement(WatchAXID.sessionMetricsCompleteSetButton, timeout: 5))
        XCTAssertTrue(elementExists(WatchAXID.restTimerScreen, timeout: 5))
        skipRestTimer()

        XCTAssertTrue(elementExists(WatchAXID.setInputScreen, timeout: 5))
        XCTAssertTrue(elementExists("watch-set-input-use-lighter-weight", timeout: 5))
        captureDesignState("S07", visible: "watch-set-input-use-lighter-weight")
        XCTAssertTrue(tapElement("watch-set-input-use-lighter-weight", timeout: 5))
        XCTAssertFalse(elementExists("watch-set-input-use-lighter-weight", timeout: 1))
    }

    private func countdownSample(_ countdown: XCUIElement) throws -> (seconds: Int, time: Date) {
        let label = countdown.label
        let time = Date()
        let components = label.split(separator: ":")
        let minutes = components.first.flatMap { Int($0) }
        let seconds = components.count == 2 ? Int(components[1]) : nil
        let validSeconds = try XCTUnwrap(seconds, "Countdown should expose m:ss: \(label)")
        XCTAssertTrue((0..<60).contains(validSeconds), "Countdown seconds should be 0...59: \(label)")
        return (try XCTUnwrap(minutes, "Countdown should expose m:ss: \(label)") * 60 + validSeconds, time)
    }

    private func assertTimerAdjustment(
        from before: (seconds: Int, time: Date),
        to after: (seconds: Int, time: Date),
        expectedSeconds: Int
    ) {
        let elapsed = after.time.timeIntervalSince(before.time)
        let adjustedSeconds = Double(after.seconds - before.seconds) + elapsed
        XCTAssertEqual(adjustedSeconds, Double(expectedSeconds), accuracy: 5,
                       "Timer should change by \(expectedSeconds)s after accounting for elapsed time")
    }
}
