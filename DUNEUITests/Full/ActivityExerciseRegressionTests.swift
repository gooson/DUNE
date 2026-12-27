@preconcurrency import XCTest
import UIKit

@MainActor
final class ActivityExerciseRegressionTests: ActivityExerciseSeededUITestBaseCase {
    func testW15CalendarShowsPlansActualsRestAndMonthNavigation() {
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "--ui-reset-weekly-workout-plan", "--ui-w15-calendar-fixture",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ] + VisualAudit.crimsonWakeArguments
        launchApp(with: configuration)
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        defer { if isPad { XCUIDevice.shared.orientation = .portrait } }
        if isPad {
            XCUIDevice.shared.orientation = .landscapeLeft
            let window = app.windows.firstMatch
            let landscape = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in window.frame.width > window.frame.height }, object: window
            )
            XCTAssertEqual(XCTWaiter.wait(for: [landscape], timeout: 8), .completed)
        }
        func returnFromDetail(to title: String) {
            let backButtons = app.buttons.matching(identifier: "BackButton").allElementsBoundByIndex
            let visible = backButtons.filter(\.isHittable)
            let back = visible.first { $0.label == title }
                ?? visible.first
                ?? app.navigationBars.buttons.firstMatch
            guard back.waitForExistence(timeout: 5), back.isHittable else {
                XCTFail("Missing Back button to \(title)")
                return
            }
            back.auditTap()
        }
        navigateToActivity()
        if VisualAudit.isEnabled { dismissIconConfirmation() }
        XCTAssertTrue(app.waitAndTapToolbarAction("activity-workout-menu"))
        XCTAssertTrue(app.buttons["workout-menu-today"].firstMatch.waitForExistence(timeout: 8))
        for id in ["workout-menu-week", "workout-menu-time", "workout-menu-history"] {
            XCTAssertTrue(app.buttons[id].firstMatch.exists, "Workout menu keeps all four routes")
        }
        captureW15Calendar("workout-menu-overview")
        let historyLink = app.buttons["workout-menu-history"].firstMatch
        historyLink.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).auditTap()
        XCTAssertTrue(app.descendants(matching: .any)["workout-menu-history-screen"].firstMatch
            .waitForExistence(timeout: 8))
        let recentRow = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "activity-recent-workout-"
        )).firstMatch
        XCTAssertTrue(recentRow.waitForExistence(timeout: 8), "Seeded workouts appear in dated history")
        captureW15Calendar("workout-menu-recent-records")
        returnFromDetail(to: "Workout Menu")
        XCTAssertTrue(app.waitAndTap("workout-menu-week"))
        XCTAssertTrue(app.descendants(matching: .any)["weekly-workout-plan"].firstMatch.waitForExistence(timeout: 8))

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
        func key(_ date: Date) -> String {
            let parts = calendar.dateComponents([.year, .month, .day], from: date)
            return "\(parts.year!)-\(parts.month!)-\(parts.day!)"
        }
        let todayButton = app.buttons["weekly-plan-day-\(key(today))"].firstMatch
        XCTAssertTrue(todayButton.waitForExistence(timeout: 5))
        let dayState = todayButton.value as? String ?? ""
        XCTAssertTrue(dayState.contains("Planned") && dayState.contains("Completed"),
                      "A day can have both pending plans and completed workouts.")
        todayButton.auditTap()

        let completedID = "A1500000-0000-4000-8000-000000000001"
        let pendingID = "A1500000-0000-4000-8000-000000000002"
        let secondPendingID = "A1500000-0000-4000-8000-000000000003"
        let restID = "A1500000-0000-4000-8000-000000000004"
        let linkedRecordID = "A1500000-0000-4000-8000-000000000011"
        let separateRecordID = "A1500000-0000-4000-8000-000000000012"
        let restDayRecordID = "A1500000-0000-4000-8000-000000000013"
        let detailsScroll = app.scrollViews["weekly-plan-template-list"].firstMatch
        XCTAssertTrue(detailsScroll.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["calendar-selected-date"].firstMatch.exists)
        if isPad {
            XCTAssertLessThan(todayButton.frame.maxX, detailsScroll.frame.minX,
                              "Landscape iPad should show the calendar alongside the selected day's details.")
        }
        for identifier in ["workout-calendar-completed-\(completedID)",
                           "workout-calendar-entry-detail-\(pendingID)",
                           "workout-calendar-entry-detail-\(secondPendingID)"] {
            XCTAssertTrue(app.buttons[identifier].firstMatch.waitForExistence(timeout: 5),
                          "Today should retain each planned entry's navigation action.")
        }
        for id in [linkedRecordID, separateRecordID] {
            XCTAssertTrue(app.descendants(matching: .any)["workout-calendar-actual-record-\(id)"].firstMatch
                .waitForExistence(timeout: 5), "Today should show the actual record separately: \(id)")
        }
        XCTAssertTrue(app.revealFullyVisible("workout-calendar-actual-record-\(separateRecordID)", in: detailsScroll))
        captureW15Calendar("W15 weekly today plans and actuals")
        let filterID = "workout-calendar-sport-filter"
        XCTAssertTrue(app.revealFullyVisible(filterID, in: detailsScroll))
        let filter = app.buttons[filterID].firstMatch
        filter.tap()
        app.buttons["Running"].firstMatch.tap()
        XCTAssertTrue(app.buttons["workout-calendar-actual-record-\(separateRecordID)"].exists)
        XCTAssertFalse(app.buttons["workout-calendar-actual-record-\(linkedRecordID)"].exists)
        filter.tap()
        app.buttons["All Sports"].firstMatch.tap()

        XCTAssertTrue(app.revealFullyVisible("workout-calendar-entry-detail-\(pendingID)", in: detailsScroll))
        app.buttons["workout-calendar-entry-detail-\(pendingID)"].firstMatch.auditTap()
        XCTAssertTrue(app.navigationBars["Stair intervals"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["weekly-plan-start-\(pendingID)"].firstMatch.waitForExistence(timeout: 5),
                      "Scheduled routine should keep a preparation action")
        captureW15Calendar("W15 scheduled routine detail")
        returnFromDetail(to: "Workout Calendar")

        XCTAssertTrue(app.revealFullyVisible("workout-calendar-completed-\(completedID)", in: detailsScroll))
        let completed = app.buttons["workout-calendar-completed-\(completedID)"].firstMatch
        XCTAssertTrue(completed.waitForExistence(timeout: 5))
        completed.auditTap()
        let linkedDetailID = "workout-calendar-detail-record-\(linkedRecordID)"
        XCTAssertTrue(app.buttons[linkedDetailID].firstMatch
            .waitForExistence(timeout: 5), "Completed plan should resolve its saved record")
        XCTAssertFalse(app.buttons["workout-calendar-detail-record-\(separateRecordID)"].firstMatch.exists,
                       "Unlinked work on the same day must not become that plan's completion")
        let savedRow = app.buttons[linkedDetailID].firstMatch
        XCTAssertTrue(savedRow.label.contains("30 min") && savedRow.label.contains("3 sets"),
                      "Linked workout should show its saved duration and completed sets.")
        captureW15Calendar("W15 completed plan linked saved record only")
        app.buttons[linkedDetailID].firstMatch.auditTap()
        XCTAssertTrue(app.scrollViews["exercise-session-detail-scroll"].firstMatch.waitForExistence(timeout: 5),
                      "Linked history row should open the saved record detail")
        captureW15Calendar("W15 linked saved workout detail")
        returnFromDetail(to: "Completed Workouts")
        returnFromDetail(to: "Workout Calendar")

        let selectedDate = app.descendants(matching: .any)["calendar-selected-date"].firstMatch
        XCTAssertTrue(selectedDate.waitForExistence(timeout: 5))
        let originalDateLabel = selectedDate.label
        let previous = app.buttons["calendar-previous-period"].firstMatch
        let next = app.buttons["calendar-next-period"].firstMatch
        XCTAssertTrue(previous.waitForExistence(timeout: 5) && next.waitForExistence(timeout: 5))
        if !next.isHittable { XCTAssertTrue(app.revealFullyVisible("calendar-next-period", in: detailsScroll)) }
        next.auditTap()
        XCTAssertNotEqual(selectedDate.label, originalDateLabel, "Next must change the weekly period")
        captureW15Calendar("W15 next week")
        previous.auditTap()
        XCTAssertEqual(selectedDate.label, originalDateLabel, "Previous must restore the original week")

        let monthToggle = app.buttons["calendar-month-toggle"].firstMatch
        XCTAssertTrue(monthToggle.waitForExistence(timeout: 5))
        monthToggle.auditTap()
        let monthGrid = app.descendants(matching: .any)["calendar-month-grid"].firstMatch
        XCTAssertTrue(monthGrid.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(monthGrid.buttons.count, 28)
        captureW15Calendar("W15 month grid")
        let initialMonthDays = monthGrid.buttons.allElementsBoundByIndex.map(\.identifier)
        previous.auditTap()
        let priorMonthDays = monthGrid.buttons.allElementsBoundByIndex.map(\.identifier)
        XCTAssertNotEqual(priorMonthDays, initialMonthDays, "Previous month should update the grid")
        captureW15Calendar("W15 previous month")
        next.auditTap()
        XCTAssertEqual(monthGrid.buttons.allElementsBoundByIndex.map(\.identifier), initialMonthDays)
        next.auditTap()
        XCTAssertNotEqual(monthGrid.buttons.allElementsBoundByIndex.map(\.identifier), initialMonthDays,
                          "Next month should update the grid")
        captureW15Calendar("W15 next month")
        previous.auditTap()

        // A rest prescription and an actual workout may coexist on one past day.
        if !monthGrid.buttons["weekly-plan-day-\(key(yesterday))"].exists {
            previous.auditTap()
        }
        let restDay = app.buttons["weekly-plan-day-\(key(yesterday))"].firstMatch
        XCTAssertTrue(restDay.waitForExistence(timeout: 5))
        restDay.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)["workout-calendar-entry-detail-\(restID)"].firstMatch
            .waitForExistence(timeout: 5), "Rest day should remain a distinct planned state")
        XCTAssertTrue(app.descendants(matching: .any)["workout-calendar-actual-record-\(restDayRecordID)"].firstMatch
            .waitForExistence(timeout: 5), "A rest plan must not erase actual activity")
        XCTAssertTrue(app.revealFullyVisible("workout-calendar-actual-record-\(restDayRecordID)", in: detailsScroll))
        captureW15Calendar("W15 rest day with separately recorded workout")
        XCTAssertTrue(app.revealFullyVisible("workout-calendar-entry-detail-\(restID)", in: detailsScroll))
        app.buttons["workout-calendar-entry-detail-\(restID)"].firstMatch.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)["workout-calendar-actual-record-\(restDayRecordID)"].firstMatch
            .waitForExistence(timeout: 5), "Rest detail should preserve the separately recorded workout")
        captureW15Calendar("W15 rest detail with recorded workout")
    }

    private func captureW15Calendar(_ name: String) {
        if VisualAudit.isEnabled {
            VisualAudit.capture(name)
            return
        }
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let device = isPad ? "iPad" : "iPhone"
        // App-only screenshots can crop the right edge of a rotated iPad window.
        let screenshot = XCTAttachment(screenshot: isPad ? XCUIScreen.main.screenshot() : app.screenshot())
        screenshot.name = "\(device) \(name) PNG"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "\(device) \(name) AX"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
    }

    func testWorkoutMenuTimeAndCheckInReachRealPreparation() {
        var fresh = launchConfiguration
        fresh.additionalArguments += ["--ui-reset-weekly-workout-plan", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        launchApp(with: fresh)
        navigateToActivity()
        XCTAssertTrue(app.waitAndTapToolbarAction("activity-workout-menu"))
        let menu = app.descendants(matching: .any)["workout-menu-screen"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 8))
        captureWorkoutMenu("Train workout menu")

        app.buttons["workout-menu-time"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["workout-menu-time-screen"].firstMatch.waitForExistence(timeout: 5))
        let minutes = app.textFields["workout-menu-minutes"].firstMatch
        XCTAssertTrue(minutes.waitForExistence(timeout: 5))
        XCTAssertEqual(minutes.value as? String, "27")
        XCTAssertTrue(app.fillTextInput("workout-menu-minutes", with: "28"),
                      "Available time should accept a custom minute value")
        let find = app.buttons["workout-menu-find"].firstMatch
        XCTAssertTrue(find.waitForExistence(timeout: 5))
        if !find.isHittable { app.swipeUp() }
        XCTAssertTrue(find.isHittable, "Show Workouts must be reachable after numeric input")
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists { captureWorkoutMenu("Editing custom minutes with numeric keyboard") }
        find.tap()
        let keyboardDismissed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: keyboard
        )
        XCTAssertEqual(XCTWaiter.wait(for: [keyboardDismissed], timeout: 5), .completed,
                       "Show Workouts should dismiss the numeric keyboard after a valid search")
        XCTAssertEqual(minutes.value as? String, "28", "Searching must keep the custom minute value")
        let stair = app.buttons["workout-menu-result-stair25"].firstMatch
        XCTAssertTrue(stair.waitForExistence(timeout: 5))
        XCTAssertTrue(stair.label.contains("3 min left"),
                      "25 minutes must leave 3 from a custom 28-minute budget")
        captureWorkoutMenu("28 minute workout results")
        stair.tap()
        XCTAssertTrue(app.descendants(matching: .any)["workout-menu-ready-screen"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["workout-menu-checkin"].firstMatch.exists)
        XCTAssertTrue(app.buttons["workout-menu-add-to-plan"].firstMatch.exists)
        XCTAssertTrue(app.buttons["workout-menu-start"].firstMatch.exists)
        captureWorkoutMenu("Stair 25 start preparation")
        app.buttons["workout-menu-checkin"].firstMatch.tap()
        XCTAssertTrue(app.buttons["workout-menu-start"].firstMatch.exists,
                      "Optional check-in must not prevent the original workout")
        app.buttons["workout-menu-add-to-plan"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Added to today's plan."].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["workout-menu-add-to-plan"].firstMatch.isEnabled)
        captureWorkoutMenu("Stair 25 saved to today")

        var reopened = launchConfiguration
        reopened.additionalArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        launchApp(with: reopened)
        navigateToActivity()
        XCTAssertTrue(app.waitAndTapToolbarAction("activity-workout-menu"))
        app.buttons["workout-menu-today"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["workout-menu-today-screen"].firstMatch.waitForExistence(timeout: 5))
        let plannedRows = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "workout-menu-planned-"))
        XCTAssertTrue(plannedRows.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(plannedRows.count, 1, "Repeated Add must keep one plan entry")
        XCTAssertFalse(app.descendants(matching: .any)["cardio-session-screen"].firstMatch.exists,
                       "Reopening a saved plan must not start a workout")
        captureWorkoutMenu("Saved stair plan after relaunch")
    }

    func testWorkoutMenuSetsAndClearsRestDayInKorean() {
        var fresh = launchConfiguration
        fresh.additionalArguments += ["--ui-reset-weekly-workout-plan", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        launchApp(with: fresh)
        navigateToActivity()
        XCTAssertTrue(app.waitAndTapToolbarAction("activity-workout-menu"))
        XCTAssertTrue(app.waitAndTap("workout-menu-week"))
        let restDay = app.buttons["weekly-plan-rest-toggle"].firstMatch
        XCTAssertTrue(restDay.waitForExistence(timeout: 8))
        XCTAssertEqual(restDay.label, "휴식일로 지정")
        restDay.tap()
        let restDaySet = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", "휴식일 해제"), object: restDay
        )
        XCTAssertEqual(XCTWaiter.wait(for: [restDaySet], timeout: 5), .completed)
        XCTAssertFalse(app.buttons["weekly-plan-remove"].firstMatch.exists,
                       "A rest day should have only the rest-day toggle as its removal action")
        captureWorkoutMenu("주간 계획에 지정한 휴식일")
        restDay.tap()
        let restDayCleared = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", "휴식일로 지정"), object: restDay
        )
        XCTAssertEqual(XCTWaiter.wait(for: [restDayCleared], timeout: 5), .completed)
    }

    func testPlannedStairCompletesOnlyAfterActualSave() {
        var fresh = launchConfiguration
        // This flow verifies persistence across processes; --ui-reset uses an
        // in-memory store, which would discard the saved ExerciseRecord on relaunch.
        fresh.resetState = false
        fresh.shouldSeedMockData = false
        fresh.scenario = .empty
        fresh.additionalArguments += ["--ui-reset-weekly-workout-plan", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        launchApp(with: fresh)
        navigateToActivity()
        XCTAssertTrue(app.waitAndTapToolbarAction("activity-workout-menu"))
        app.buttons["workout-menu-time"].firstMatch.tap()
        app.buttons["workout-menu-find"].firstMatch.tap()
        let stair = app.buttons["workout-menu-result-stair25"].firstMatch
        XCTAssertTrue(stair.waitForExistence(timeout: 5))
        stair.tap()
        app.buttons["workout-menu-add-to-plan"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Added to today's plan."].firstMatch.waitForExistence(timeout: 5))
        app.buttons["workout-menu-start"].firstMatch.tap()

        XCTAssertTrue(app.descendants(matching: .any)["cardio-start-screen"].firstMatch.waitForExistence(timeout: 8))
        app.buttons["cardio-start-indoor"].firstMatch.tap()
        func dismissMotionPermissionIfShown() {
            let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            let alert = springboard.alerts.firstMatch
            guard alert.waitForExistence(timeout: 2),
                  alert.staticTexts.matching(NSPredicate(
                    format: "label CONTAINS[c] %@ AND label CONTAINS[c] %@", "Motion", "Fitness"
                  )).firstMatch.exists else { return }
            let allow = alert.buttons["OK"]
            XCTAssertTrue(allow.exists, "The simulator Motion & Fitness permission should have an OK action")
            allow.tap()
            let dismissed = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "exists == false"), object: alert
            )
            XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: 5), .completed)
        }
        dismissMotionPermissionIfShown()
        XCTAssertTrue(app.descendants(matching: .any)["cardio-session-screen"].firstMatch.waitForExistence(timeout: 8))
        let interval = app.descendants(matching: .any)["cardio-stair-interval"].firstMatch
        XCTAssertTrue(interval.waitForExistence(timeout: 5))
        let motionNotice = app.alerts["Notice"].firstMatch
        if motionNotice.waitForExistence(timeout: 2) {
            XCTAssertTrue(motionNotice.staticTexts["Could not start motion tracking. Steps may be incomplete."].exists)
            motionNotice.buttons["OK"].tap()
        }
        let targetLevel = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Target Level")).firstMatch
        XCTAssertTrue(targetLevel.waitForExistence(timeout: 5),
                      "The live stair interval should show its target level")
        XCTAssertTrue(targetLevel.label.contains("3")
                      || app.descendants(matching: .any)
                          .matching(NSPredicate(format: "label == %@", "3")).firstMatch.exists,
                      "The warm-up target level should be 3")
        captureWorkoutMenu("Live stair interval with target")

        // A target is guidance. Only an explicitly entered machine level is saved.
        let increase = app.buttons["cardio-level-increase"].firstMatch
        XCTAssertTrue(increase.waitForExistence(timeout: 5))
        increase.tap()
        XCTAssertEqual(app.staticTexts["cardio-level-value"].firstMatch.label, "2")
        app.buttons["cardio-session-end"].firstMatch.tap()
        app.buttons["cardio-session-confirm-end"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["cardio-session-summary-screen"].firstMatch.waitForExistence(timeout: 8))
        dismissMotionPermissionIfShown()
        let summaryScroll = app.descendants(matching: .any)["cardio-session-summary-screen"].firstMatch.scrollViews.firstMatch
        XCTAssertTrue(app.revealFullyVisible("cardio-level-history-selection", in: summaryScroll))
        let summaryLevel = app.descendants(matching: .any)["cardio-level-history-selection"].firstMatch
        XCTAssertTrue(summaryLevel.waitForExistence(timeout: 5))
        let savedLevelLabel = summaryLevel.label
        XCTAssertTrue(savedLevelLabel.contains("Level"))
        captureWorkoutMenu("Actual stair workout summary before save")
        let save = app.buttons["cardio-session-summary-save"].firstMatch
        XCTAssertTrue(save.isEnabled)
        save.tap()
        let saved = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@ AND isEnabled == false OR exists == false", "Saved!"),
            object: save
        )
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 8), .completed,
                       "Save should commit locally before the summary closes")

        var reopened = fresh
        reopened.additionalArguments.removeAll { $0 == "--ui-reset-weekly-workout-plan" }
        launchApp(with: reopened)
        navigateToActivity()
        XCTAssertTrue(app.waitAndTapToolbarAction("activity-workout-menu"))
        app.buttons["workout-menu-today"].firstMatch.tap()
        let planned = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "workout-menu-planned-"))
            .firstMatch
        XCTAssertTrue(planned.waitForExistence(timeout: 8))
        XCTAssertTrue(planned.label.contains("Stair intervals"))
        planned.tap()
        XCTAssertTrue(app.descendants(matching: .any)["workout-menu-completed-history"].firstMatch.waitForExistence(timeout: 8))
        // This newly created plan has exactly one local record. A screen title
        // alone also exists for an empty/missing record and cannot prove saving.
        let historyRows = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "activity-recent-workout-"
        ))
        let savedRow = historyRows.firstMatch
        XCTAssertTrue(savedRow.waitForExistence(timeout: 8),
                      "The completed plan must resolve the actual saved ExerciseRecord after relaunch")
        XCTAssertEqual(historyRows.count, 1, "Only the record linked to this new plan should appear")
        XCTAssertNotNil(UUID(uuidString: String(savedRow.identifier.dropFirst("activity-recent-workout-".count))))
        // ExerciseListItem uses the exercise catalog's localizedName for manual records.
        XCTAssertTrue(savedRow.label.contains("천국의 계단") || savedRow.staticTexts["천국의 계단"].exists,
                      "The saved row must describe the actual stair exercise: \(savedRow.debugDescription)")
        XCTAssertTrue(savedRow.label.contains("min") || savedRow.staticTexts
            .matching(NSPredicate(format: "label ENDSWITH %@", " min")).firstMatch.exists,
                      "The saved row must include its recorded duration")
        XCTAssertFalse(app.staticTexts["No recent workouts"].exists)
        captureWorkoutMenu("Saved stair workout in planned history")
        savedRow.tap()
        let detailScroll = app.scrollViews["exercise-session-detail-scroll"].firstMatch
        XCTAssertTrue(detailScroll.waitForExistence(timeout: 8))
        XCTAssertTrue(app.revealFullyVisible("cardio-level-history-selection", in: detailScroll))
        let persistedLevel = app.descendants(matching: .any)["cardio-level-history-selection"].firstMatch
        XCTAssertTrue(persistedLevel.waitForExistence(timeout: 5))
        XCTAssertEqual(persistedLevel.label, savedLevelLabel,
                       "The persisted record must retain the actual level history shown before save")
        captureWorkoutMenu("Persisted stair record and actual level history")
    }

    func testWorkoutNotesSaveAndReopenPreparationAndSession() throws {
        launchWorkoutNoteScenario()
        openWorkoutNotePreparation()
        XCTAssertTrue(revealWorkoutNoteControl("workout-exercise-note-edit", maxSwipes: 8))
        app.buttons["workout-exercise-note-edit"].firstMatch.auditTap()
        XCTAssertTrue(app.fillTextInput("workout-exercise-note-input", with: "Keep feet planted"))
        captureWorkoutNoteState("W06 exercise note editor")
        app.buttons["workout-exercise-note-save"].firstMatch.auditTap()
        assertWorkoutNoteText("workout-exercise-note-value", equals: "Keep feet planted")
        captureWorkoutNoteState("W06 saved reusable note")

        completeWorkoutForNotes()
        let exerciseInput = "workout-completion-exercise-note-\(Fixture.benchPressID)"
        XCTAssertTrue(revealWorkoutNoteControl(exerciseInput, maxSwipes: 10))
        XCTAssertTrue(app.fillTextInput(exerciseInput, with: "Keep feet planted and brace"))
        XCTAssertTrue(revealWorkoutNoteControl("workout-completion-reflection", maxSwipes: 8))
        XCTAssertTrue(app.fillTextInput("workout-completion-reflection", with: "Last set felt steady"))
        captureWorkoutNoteState("W10 reusable note and session reflection before save")
        XCTAssertTrue(revealWorkoutNoteControl(AXID.workoutCompletionDone, maxSwipes: 10))
        app.buttons[AXID.workoutCompletionDone].firstMatch.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)["workout-notes-result"].firstMatch.waitForExistence(timeout: 8))
        assertWorkoutNoteText("workout-notes-result-note-\(Fixture.benchPressID)", equals: "Keep feet planted and brace")
        assertWorkoutNoteText("workout-notes-result-reflection", equals: "Last set felt steady")
        XCTAssertTrue(app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "workout-notes-result-record-"
        )).firstMatch.exists)
        captureWorkoutNoteState("Saved exercise note and session reflection result")
        closeWorkoutNotesAndReturnToHistory()
        openSavedWorkoutNoteDetail()
        assertWorkoutNoteText("workout-exercise-note-value", equals: "Keep feet planted and brace")
        assertWorkoutNoteText("workout-reflection-value", equals: "Last set felt steady")
        captureWorkoutNoteState("W27 saved exercise note and separate reflection")

        XCTAssertTrue(revealWorkoutNoteControl("workout-reflection-edit", maxSwipes: 8))
        app.buttons["workout-reflection-edit"].firstMatch.auditTap()
        XCTAssertTrue(app.fillTextInput("workout-reflection-edit-input", with: "Last set felt steady after rest"))
        captureWorkoutNoteState("W27 reflection editor")
        app.buttons["workout-reflection-edit-save"].firstMatch.auditTap()
        assertWorkoutNoteText("workout-reflection-value", equals: "Last set felt steady after rest")
        app.buttons["exercise-inspector-close"].firstMatch.auditTap()
        openSavedWorkoutNoteDetail()
        assertWorkoutNoteText("workout-reflection-value", equals: "Last set felt steady after rest")
        captureWorkoutNoteState("W27 reopened edited reflection")
        app.buttons["exercise-inspector-close"].firstMatch.auditTap()

        openWorkoutNotePreparation(fromExerciseList: true)
        assertWorkoutNoteText("workout-exercise-note-value", equals: "Keep feet planted and brace")
        XCTAssertFalse(app.staticTexts["Last set felt steady after rest"].exists,
                       "The previous session reflection must not become reusable exercise guidance")
        captureWorkoutNoteState("W06 next workout retains only reusable note")
    }

    func testWorkoutNotesSkipReflectionKeepsExerciseNote() throws {
        launchWorkoutNoteScenario()
        openWorkoutNotePreparation()
        completeWorkoutForNotes()
        let exerciseInput = "workout-completion-exercise-note-\(Fixture.benchPressID)"
        XCTAssertTrue(revealWorkoutNoteControl(exerciseInput, maxSwipes: 10))
        XCTAssertTrue(app.fillTextInput(exerciseInput, with: "Pause at the bottom"))
        XCTAssertTrue(revealWorkoutNoteControl("workout-completion-reflection", maxSwipes: 8))
        XCTAssertTrue(app.fillTextInput("workout-completion-reflection", with: "This reflection should be skipped"))
        captureWorkoutNoteState("W10 reflection draft before explicit skip")
        XCTAssertTrue(revealWorkoutNoteControl("workout-reflection-skip", maxSwipes: 10))
        app.buttons["workout-reflection-skip"].firstMatch.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)["workout-notes-result"].firstMatch.waitForExistence(timeout: 8))
        assertWorkoutNoteText("workout-notes-result-note-\(Fixture.benchPressID)", equals: "Pause at the bottom")
        assertWorkoutNoteText("workout-notes-result-reflection", equals: "No reflection recorded")
        captureWorkoutNoteState("Saved exercise note and skipped reflection result")
        closeWorkoutNotesAndReturnToHistory()
        openSavedWorkoutNoteDetail()
        assertWorkoutNoteText("workout-exercise-note-value", equals: "Pause at the bottom")
        assertWorkoutNoteText("workout-reflection-value", equals: "No reflection recorded")
        XCTAssertFalse(app.staticTexts["This reflection should be skipped"].exists)
        captureWorkoutNoteState("W27 skipped reflection preserves saved workout and reusable note")
        app.buttons["exercise-inspector-close"].firstMatch.auditTap()
        openSavedWorkoutNoteDetail()
        assertWorkoutNoteText("workout-reflection-value", equals: "No reflection recorded")
        captureWorkoutNoteState("W27 reopened workout after reflection skip")
    }

    func testWatchReflectionDraftReopensAndPromotesAfterDelayedReceipt() throws {
        var configuration = launchConfiguration
        // Pending drafts must survive process death, so this fixture uses the dedicated simulator's store.
        configuration.resetState = false
        configuration.additionalArguments += [
            "--ui-watch-reflection-fixture", "--ui-reset-watch-reflection-fixture",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        launchApp(with: configuration)
        openWatchReflectionFixtureDetail()
        XCTAssertTrue(app.descendants(matching: .any)["workout-reflection-waiting"].firstMatch.waitForExistence(timeout: 8))
        captureWorkoutNoteState("W28 archive arrived before Watch record")
        XCTAssertTrue(revealWorkoutNoteControl("watch-reflection-edit", maxSwipes: 8))
        app.buttons["watch-reflection-edit"].firstMatch.auditTap()
        XCTAssertTrue(app.fillTextInput("watch-reflection-input", with: "Offline draft before receipt"))
        captureWorkoutNoteState("W28 offline draft before process restart")

        configuration.additionalArguments.removeAll { $0 == "--ui-reset-watch-reflection-fixture" }
        launchApp(with: configuration)
        openWatchReflectionFixtureDetail()
        assertWorkoutNoteText("watch-reflection-draft", equals: "Offline draft before receipt")
        XCTAssertTrue(app.descendants(matching: .any)["workout-reflection-waiting"].firstMatch.exists)
        captureWorkoutNoteState("W28 unsubmitted draft restored after process restart")
        XCTAssertTrue(revealWorkoutNoteControl("watch-reflection-edit", maxSwipes: 8))
        app.buttons["watch-reflection-edit"].firstMatch.auditTap()
        XCTAssertTrue(revealWorkoutNoteControl("watch-reflection-skip", maxSwipes: 8))
        app.buttons["watch-reflection-skip"].firstMatch.auditTap()
        let draft = app.staticTexts["watch-reflection-draft"].firstMatch
        XCTAssertTrue(draft.waitForNonExistence(timeout: 5), "Skip should clear only the pending reflection draft")
        captureWorkoutNoteState("W28 skipped offline draft still waiting for Watch record")

        app.buttons["watch-reflection-edit"].firstMatch.auditTap()
        XCTAssertTrue(app.fillTextInput("watch-reflection-input", with: "Steady rhythm on the Watch"))
        XCTAssertTrue(revealWorkoutNoteControl("watch-reflection-save", maxSwipes: 8))
        app.buttons["watch-reflection-save"].firstMatch.auditTap()
        assertWorkoutNoteText("watch-reflection-draft", equals: "Steady rhythm on the Watch")
        XCTAssertTrue(app.descendants(matching: .any)["workout-reflection-waiting"].firstMatch.exists)
        captureWorkoutNoteState("W28 submitted reflection retained while Watch record is unavailable")

        // DEBUG fixture delivers the record and invokes the production promotion transaction.
        // This validates local arrival handling, not WatchConnectivity transport.
        configuration.additionalArguments.append("--ui-receive-watch-reflection-fixture")
        launchApp(with: configuration)
        openWatchReflectionFixtureDetail()
        assertWorkoutNoteText("workout-reflection-value", equals: "Steady rhythm on the Watch")
        XCTAssertFalse(app.descendants(matching: .any)["workout-reflection-waiting"].firstMatch.exists)
        XCTAssertFalse(app.staticTexts["watch-reflection-draft"].firstMatch.exists)
        captureWorkoutNoteState("W28 received workout owns the submitted reflection after relaunch")
    }

    private func openWatchReflectionFixtureDetail() {
        openNotificationHub()
        let rowID = AXID.notificationWorkoutRow(Fixture.notificationWorkoutRouteID)
        let hub = app.collectionViews[AXID.notificationHubScreen].firstMatch
        let row = app.buttons[rowID].firstMatch
        for _ in 0..<12 where !(row.exists && row.isHittable) { hub.swipeUp(velocity: .slow) }
        XCTAssertTrue(row.waitForExistence(timeout: 8) && row.isHittable)
        row.auditTap()
        XCTAssertTrue(app.scrollViews[AXID.healthkitWorkoutDetailScreen].firstMatch.waitForExistence(timeout: 10))
    }

    private func launchWorkoutNoteScenario() {
        var configuration = launchConfiguration
        configuration.additionalArguments += ["--ui-design-map-one-set", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        launchApp(with: configuration)
    }

    private func openWorkoutNotePreparation(fromExerciseList: Bool = false) {
        if fromExerciseList {
            app.descendants(matching: .any)[AXID.exerciseToolbarAdd].firstMatch.auditTap()
            app.descendants(matching: .any)[AXID.exerciseMenuSingle].firstMatch.auditTap()
            XCTAssertTrue(app.descendants(matching: .any)[AXID.pickerRootList].firstMatch.waitForExistence(timeout: 8))
        } else {
            openExerciseSingleExercisePicker()
        }
        XCTAssertTrue(app.fillTextInput(AXID.pickerSearchField, with: "Bench Press"))
        dismissSearchKeyboardIfPresent()
        let detailID = AXID.pickerExerciseDetailButton(Fixture.benchPressID)
        XCTAssertTrue(app.scrollToHittablePickerElementIfNeeded(detailID, maxSwipes: 8))
        app.descendants(matching: .any)[detailID].firstMatch.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.exerciseDetailScreen].firstMatch.waitForExistence(timeout: 8))
        captureWorkoutNoteState("W05 exercise detail before preparation")
        app.descendants(matching: .any)[AXID.exerciseDetailStart].firstMatch.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.exerciseStartScreen].firstMatch.waitForExistence(timeout: 8))
        XCTAssertTrue(revealWorkoutNoteControl("workout-exercise-note-value", maxSwipes: 8))
        captureWorkoutNoteState("W06 exercise note in preparation")
    }

    private func completeWorkoutForNotes() {
        app.buttons[AXID.exerciseStartButton].firstMatch.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.workoutSessionScreen].firstMatch.waitForExistence(timeout: 10))
        for control in ["+2.5", "+1"] {
            XCTAssertTrue(scrollToWorkoutControl(control, maxSwipes: 10))
            app.buttons[control].firstMatch.auditTap()
        }
        let complete = app.buttons[AXID.workoutSessionCompleteSet].firstMatch
        XCTAssertTrue(complete.waitForExistence(timeout: 5) && complete.isEnabled)
        // At normal text size Complete Set is a pinned sibling below the controls
        // scroll. Only the compact accessibility layout puts it inside that scroll.
        if !complete.isHittable || !app.windows.firstMatch.frame.contains(complete.frame) {
            XCTAssertTrue(scrollToWorkoutControl(AXID.workoutSessionCompleteSet, maxSwipes: 10))
        }
        XCTAssertTrue(complete.isHittable && app.windows.firstMatch.frame.contains(complete.frame))
        complete.auditTap()
        let lastSet = app.scrollViews["workout-session-last-set-sheet"].firstMatch
        if lastSet.waitForExistence(timeout: 5) {
            let finish = app.buttons["workout-session-finish"].firstMatch
            XCTAssertTrue(finish.waitForExistence(timeout: 5) && finish.isHittable)
            finish.auditTap()
        } else {
            let done = app.buttons[AXID.workoutSessionDone].firstMatch
            let controls = app.scrollViews["workout-session-controls"].firstMatch
            for _ in 0..<8 where !(done.exists && done.isHittable) { controls.swipeDown(velocity: .slow) }
            XCTAssertTrue(done.waitForExistence(timeout: 8) && waitForEnabled(done, timeout: 8) && done.isHittable)
            done.auditTap()
        }
        XCTAssertTrue(app.descendants(matching: .any)[AXID.workoutCompletionSheet].firstMatch.waitForExistence(timeout: 10))
        captureWorkoutNoteState("W10 completed real workout before notes")
    }

    private func closeWorkoutNotesAndReturnToHistory() {
        app.buttons["workout-notes-result-close"].firstMatch.auditTap()
        let preparation = app.scrollViews[AXID.exerciseStartScreen].firstMatch
        XCTAssertTrue(preparation.waitForExistence(timeout: 8))
        app.navigationBars.buttons["Cancel"].firstMatch.auditTap()
        XCTAssertTrue(preparation.waitForNonExistence(timeout: 8))
    }

    private func openSavedWorkoutNoteDetail() {
        XCTAssertTrue(app.descendants(matching: .any)[AXID.exerciseViewScreen].firstMatch.waitForExistence(timeout: 10))
        let rowID = AXID.exerciseRow(Fixture.benchPressID)
        XCTAssertTrue(revealWorkoutNoteControl(rowID, maxSwipes: 10))
        app.buttons[rowID].firstMatch.auditTap()
        XCTAssertTrue(app.scrollViews["exercise-session-detail-scroll"].firstMatch.waitForExistence(timeout: 10))
    }

    private func assertWorkoutNoteText(_ identifier: String, equals text: String) {
        XCTAssertTrue(revealWorkoutNoteControl(identifier, maxSwipes: 10))
        let value = app.staticTexts[identifier].firstMatch
        XCTAssertTrue(value.waitForExistence(timeout: 5))
        let matches = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", text), object: value)
        XCTAssertEqual(XCTWaiter.wait(for: [matches], timeout: 5), .completed,
                       "\(identifier) must display the saved text")
    }

    private func captureWorkoutNoteState(_ name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "\(name) accessibility"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        VisualAudit.capture(name)
    }

    private func revealWorkoutNoteControl(_ identifier: String, maxSwipes: Int = 10) -> Bool {
        // Prefer the presented screen over the Activity root behind a sheet or iPad inspector.
        let completionScroll = app.scrollViews["workout-completion-scroll"].firstMatch
        if completionScroll.exists {
            return app.revealFullyVisible(identifier, in: completionScroll, maxMoves: maxSwipes, avoidingKeyboard: true)
        }
        let containers = [
            app.scrollViews[AXID.exerciseStartScreen].firstMatch,
            app.scrollViews["exercise-session-detail-scroll"].firstMatch,
            app.scrollViews[AXID.healthkitWorkoutDetailScreen].firstMatch
        ]
        if let scroll = containers.first(where: { $0.exists && $0.isHittable }) {
            return app.revealFullyVisible(identifier, in: scroll, maxMoves: maxSwipes, avoidingKeyboard: true)
        }
        return app.scrollToHittableElementIfNeeded(identifier, maxSwipes: maxSwipes)
    }

    private func captureWorkoutMenu(_ name: String) {
        if VisualAudit.isEnabled {
            VisualAudit.capture(name)
            return
        }
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testGymKitWorkoutMenuShowsBothSystemConnectionPaths() {
        var configuration = launchConfiguration
        configuration.additionalArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        launchApp(with: configuration)
        navigateToActivity()
        XCTAssertTrue(app.waitAndTapToolbarAction("activity-workout-menu"))
        let menu = app.scrollViews["workout-menu-screen"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 8))
        XCTAssertTrue(app.revealFullyVisible("workout-menu-gymkit", in: menu))
        captureWorkoutMenu("GymKit workout menu entry")
        app.buttons["workout-menu-gymkit"].firstMatch.auditTap()

        let watchSteps = app.descendants(matching: .any)["workout-gymkit-watch-steps"].firstMatch
        let iPhoneSteps = app.descendants(matching: .any)["workout-gymkit-iphone-steps"].firstMatch
        XCTAssertTrue(watchSteps.waitForExistence(timeout: 5))
        XCTAssertTrue(iPhoneSteps.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["workout-gymkit-iphone-finish"].firstMatch.waitForExistence(timeout: 5))
        captureWorkoutMenu("GymKit iPhone and Watch connection guidance")
        let guide = app.collectionViews.firstMatch
        XCTAssertTrue(app.revealFullyVisible("workout-gymkit-watch-finish", in: guide))
        XCTAssertTrue(app.revealFullyVisible("workout-gymkit-record-note", in: guide))
        captureWorkoutMenu("GymKit workout finish and record guidance")
    }

    func testGymKitWorkoutSourceAppearsOnlyForSeededGymKitRecord() {
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "--ui-gymkit-workout-fixture", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        func openSeededWorkoutDetail() -> XCUIElement {
            launchApp(with: configuration)
            openNotificationHub()
            let hub = app.collectionViews[AXID.notificationHubScreen].firstMatch
            let row = app.buttons[AXID.notificationWorkoutRow(Fixture.notificationWorkoutRouteID)].firstMatch
            for _ in 0..<12 where !(row.exists && row.isHittable) { hub.swipeUp(velocity: .slow) }
            XCTAssertTrue(row.waitForExistence(timeout: 8) && row.isHittable)
            row.auditTap()
            let detail = app.scrollViews[AXID.healthkitWorkoutDetailScreen].firstMatch
            XCTAssertTrue(detail.waitForExistence(timeout: 10))
            return detail
        }

        let detail = openSeededWorkoutDetail()
        let source = app.descendants(matching: .any)["workout-detail-gymkit-source"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("workout-detail-gymkit-source", in: detail, maxMoves: 8))
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        captureWorkoutMenu("W28 GymKit workout source")

        configuration.additionalArguments.removeAll { $0 == "--ui-gymkit-workout-fixture" }
        _ = openSeededWorkoutDetail()
        XCTAssertFalse(app.descendants(matching: .any)["workout-detail-gymkit-source"].firstMatch.exists,
                       "Unverified workout records must not display a GymKit source")
        captureWorkoutMenu("W28 workout without GymKit source")
    }

    private enum Fixture {
        static let benchPressID = "barbell-bench-press"
        static let benchPressLocalizedName = "바벨 벤치프레스"
        static let deadliftID = "conventional-deadlift"
        static let manualStrengthTypeKey = "manual-strength"
        static let runningID = "running"
        static let singleTemplate = "Codex Strength Starter"
        static let updatedTemplate = "Codex Strength Updated"
        static let circuitTemplate = "Codex Circuit Builder"
        static let createdTemplate = "Codex Builder Template"
        static let customExercise = "Codex Planner Move"
        static let createdCategory = "Codex Recovery"
        static let notificationWorkoutRouteTitle = "Workout Detail Route"
        static let notificationMissingRouteTitle = "Missing Workout Route"
        static let notificationWorkoutRouteID = "ui-test-activity-workout-running"
        static let notificationMissingRouteID = "ui-test-activity-workout-missing"
    }

    func testVisualAuditTemplatePlanAtNormalText() throws {
        try auditTemplatePlan(maximumText: false)
    }

    func testVisualAuditTemplatePlanAtMaximumText() throws {
        try auditTemplatePlan(maximumText: true)
    }

    private func auditTemplatePlan(maximumText: Bool) throws {
        guard VisualAudit.isEnabled else { throw XCTSkip("Opt-in B13 native visual audit only") }
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-UIPreferredContentSizeCategoryName",
            maximumText ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        ]
        launchApp(with: configuration)
        let size = maximumText ? "MAX" : "normal"

        openTemplateList()
        let list = app.collectionViews[AXID.workoutTemplateListScreen].firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 8))
        let row = app.buttons[AXID.workoutTemplateRow(Fixture.circuitTemplate)].firstMatch
        for _ in 0..<12 where !(row.exists && row.isHittable) { list.swipeUp(velocity: .slow) }
        XCTAssertTrue(row.waitForExistence(timeout: 8) && row.isHittable)
        XCTAssertTrue(row.label.contains("2 exercises") && row.label.contains("Squat"),
                      "W12 seeded circuit row should preserve count and exercise names")
        VisualAudit.capture("W12 \(size) seeded template row and exercise names")

        XCTAssertTrue(app.waitAndTapToolbarAction("workout-weekly-plan-open"))
        let plan = app.descendants(matching: .any)["weekly-workout-plan"].firstMatch
        XCTAssertTrue(plan.waitForExistence(timeout: 8))
        let templateList = app.scrollViews["weekly-plan-template-list"].firstMatch
        XCTAssertTrue(templateList.waitForExistence(timeout: 5))
        // The isolated model is seeded, but weekly assignments live in AppStorage
        // and may persist across launches. Count the seven day buttons regardless
        // of whether their second label is Rest Day or an assigned template.
        let calendarPane = app.scrollViews.containing(.button, identifier: "calendar-next-period").firstMatch
        XCTAssertTrue(calendarPane.waitForExistence(timeout: 5))
        let next = app.buttons["calendar-next-period"].firstMatch
        let previous = app.buttons["calendar-previous-period"].firstMatch
        func dayLabels() -> [String] {
            calendarPane.buttons.matching(NSPredicate(
                format: "identifier BEGINSWITH %@", "weekly-plan-day-"
            )).allElementsBoundByIndex.map(\.label)
        }
        let before = dayLabels()
        XCTAssertEqual(before.count, 7, "W15 should display seven calendar day rows")
        VisualAudit.capture("W15 \(size) current seven-day plan and template pane")
        XCTAssertTrue(next.waitForExistence(timeout: 5) && next.isHittable)
        next.auditTap()
        let after = dayLabels()
        XCTAssertEqual(after.count, 7)
        XCTAssertNotEqual(after, before, "Next Week must change the visible seven-day period")
        VisualAudit.capture("W15 \(size) next week dates")
        XCTAssertTrue(previous.exists && previous.isHittable)
        previous.auditTap()
        XCTAssertEqual(dayLabels(), before,
                       "Previous Week must restore the original period")

        let templateID = "22222222-2222-4222-8222-222222222222"
        let assign = app.buttons["weekly-plan-template-\(templateID)"].firstMatch
        for _ in 0..<8 where !(assign.exists && assign.isHittable) {
            templateList.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(assign.waitForExistence(timeout: 5) && assign.isHittable)
        assign.auditTap()
        let selected = app.buttons["weekly-plan-selected-template"].firstMatch
        for _ in 0..<8 where !(selected.exists && selected.isHittable) {
            templateList.swipeDown(velocity: .slow)
        }
        XCTAssertTrue(selected.waitForExistence(timeout: 5) && selected.isHittable
                      && selected.label.contains(Fixture.singleTemplate))
        VisualAudit.capture("W15 \(size) assigned seeded template")
        let remove = app.buttons["weekly-plan-remove"].firstMatch
        func removeViewport() -> CGRect {
            let window = app.windows.firstMatch.frame
            let pane = templateList.frame.intersection(window)
            let tabBar = app.tabBars.firstMatch
            let bottom = tabBar.exists && tabBar.frame.minY > pane.minY
                ? min(pane.maxY, tabBar.frame.minY) : pane.maxY
            return CGRect(x: pane.minX + 8, y: pane.minY + 12,
                          width: max(0, pane.width - 16),
                          height: max(0, bottom - pane.minY - 24))
        }
        for _ in 0..<12 {
            let viewport = removeViewport()
            if remove.exists && remove.isHittable && viewport.contains(remove.frame) { break }
            let moveUp = !remove.exists || remove.frame.midY >= viewport.midY
            let startY: CGFloat = moveUp ? 0.68 : 0.42
            let endY: CGFloat = moveUp ? 0.46 : 0.64
            let start = templateList.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: startY))
            let end = templateList.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: endY))
            if maximumText && UIDevice.current.userInterfaceIdiom == .phone {
                start.press(forDuration: 0.05, thenDragTo: end,
                            withVelocity: XCUIGestureVelocity(rawValue: 80),
                            thenHoldForDuration: 0.35)
            } else {
                start.press(forDuration: 0.05, thenDragTo: end)
            }
        }
        let removeViewport = removeViewport()
        XCTAssertTrue(remove.exists && remove.isHittable && removeViewport.contains(remove.frame),
                      "The whole Remove action must be visible in the active template pane")
        if maximumText && UIDevice.current.userInterfaceIdiom == .phone {
            VisualAudit.capture("W15 MAX full Remove after settled scroll")
        }
        remove.auditTap()
        let assignmentRemoved = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: selected
        )
        XCTAssertEqual(XCTWaiter.wait(for: [assignmentRemoved], timeout: 5), .completed,
                       "Removing assignment must restore Rest Day")
    }

    func testVisualAuditWorkoutRecordsAtNormalText() throws {
        try auditWorkoutRecords(maximumText: false)
    }

    func testVisualAuditWorkoutRecordsAtMaximumText() throws {
        try auditWorkoutRecords(maximumText: true)
    }

    private func auditWorkoutRecords(maximumText: Bool) throws {
        guard VisualAudit.isEnabled else { throw XCTSkip("Opt-in B12 native visual audit only") }
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-UIPreferredContentSizeCategoryName",
            maximumText ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        ]
        launchApp(with: configuration)
        let size = maximumText ? "MAX" : "normal"

        openExerciseViewFromRecentWorkouts()
        let workoutID = AXID.exerciseRow(Fixture.benchPressID)
        XCTAssertTrue(app.scrollToElementIfNeeded(workoutID, maxSwipes: 12))
        let workout = app.descendants(matching: .any)[workoutID].firstMatch
        XCTAssertTrue(workout.waitForExistence(timeout: 8) && workout.isHittable)
        workout.auditTap()
        let detail = app.scrollViews["exercise-session-detail-scroll"].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 8))
        VisualAudit.capture("W27 \(size) strength record header")
        let setOne = app.staticTexts.matching(NSPredicate(format: "label == %@", "Set 1")).firstMatch
        let reps = app.staticTexts.matching(NSPredicate(format: "label == %@", "10 reps")).firstMatch
        for _ in 0..<12 where !(setOne.exists && setOne.isHittable && reps.exists && reps.isHittable) {
            detail.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(setOne.exists && setOne.isHittable && reps.exists && reps.isHittable,
                      "W27 seeded set number and repetitions should be readable")
        VisualAudit.capture("W27 \(size) completed set values")

        let historyLink = app.buttons[AXID.exerciseSessionViewHistory].firstMatch
        for _ in 0..<12 where !(historyLink.exists && historyLink.isHittable) {
            detail.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(historyLink.exists && historyLink.isHittable)
        historyLink.auditTap()
        let history = app.scrollViews[AXID.exerciseHistoryScreen].firstMatch
        XCTAssertTrue(history.waitForExistence(timeout: 10) && history.isHittable,
                      "History must be in front of the selected workout inspector")
        if UIDevice.current.userInterfaceIdiom == .phone {
            let historyClose = app.buttons["exercise-history-close"].firstMatch
            XCTAssertTrue(historyClose.waitForExistence(timeout: 5) && historyClose.isHittable,
                          "Compact History must own a reachable Done action")
            historyClose.auditTap()
            XCTAssertTrue(detail.waitForExistence(timeout: 5) && detail.isHittable,
                          "Closing compact History returns to the selected workout detail")
            XCTAssertTrue(historyLink.waitForExistence(timeout: 5) && historyLink.isHittable)
            historyLink.auditTap()
            XCTAssertTrue(history.waitForExistence(timeout: 10) && history.isHittable,
                          "Reopened History must remain in front of the inspector")
        }
        VisualAudit.capture("W26 \(size) history chart and selected metric")
        let sessionsStat = app.staticTexts.matching(NSPredicate(format: "label == %@", "Sessions")).firstMatch
        for _ in 0..<12 where !(sessionsStat.exists && sessionsStat.isHittable) {
            history.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(sessionsStat.exists && sessionsStat.isHittable, "W26 Sessions stat should be readable")
        VisualAudit.capture("W26 \(size) sessions stat card")
        let repsStat = app.staticTexts.matching(NSPredicate(format: "label == %@", "Total Reps")).firstMatch
        for _ in 0..<12 where !(repsStat.exists && repsStat.isHittable) {
            history.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(repsStat.exists && repsStat.isHittable, "W26 Total Reps stat should be readable")
        VisualAudit.capture("W26 \(size) total reps stat card")

        // The seeded Bench Press record has three completed sets; its native row has no AXID.
        let session = history.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "3 sets")).firstMatch
        for _ in 0..<12 where !(session.exists && session.isHittable) {
            history.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(session.exists && session.isHittable, "W26 session row should be reachable")
        session.press(forDuration: 1.1)
        let share = app.buttons["Share"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 5) && share.isHittable,
                      "W26 session context menu should retain Share")
        share.auditTap()
        let shareSheet = app.descendants(matching: .any)["share-image-sheet"].firstMatch
        XCTAssertTrue(shareSheet.waitForExistence(timeout: 10), "W11 rendered image sheet should open")
        let shareAction = app.buttons.matching(NSPredicate(format: "label == %@", "Share")).firstMatch
        XCTAssertTrue(shareAction.waitForExistence(timeout: 5) && shareAction.isHittable,
                      "W11 native Share action should remain reachable")
        VisualAudit.capture("W11 \(size) rendered workout share action")
    }

    func testVisualAuditEmbeddedAIBuilderAtNormalText() throws {
        try auditEmbeddedAIBuilder(maximumText: false)
    }

    func testVisualAuditEmbeddedAIBuilderAtMaximumText() throws {
        try auditEmbeddedAIBuilder(maximumText: true)
    }

    private func auditEmbeddedAIBuilder(maximumText: Bool) throws {
        guard VisualAudit.isEnabled else { throw XCTSkip("Opt-in W34 native visual audit only") }
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-UIPreferredContentSizeCategoryName",
            maximumText ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        ]
        launchApp(with: configuration)
        let size = maximumText ? "MAX" : "normal"
        ensureActivityRoot()
        let activityScroll = app.scrollViews[AXID.activityRootScroll].firstMatch
        XCTAssertTrue(activityScroll.waitForExistence(timeout: 5))
        let builder = app.buttons[AXID.activityAIWorkoutBuilder].firstMatch
        for _ in 0..<24 {
            let viewport = activityScroll.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 4, dy: 80)
            if builder.exists && builder.isHittable && viewport.contains(builder.frame) { break }
            if builder.exists && builder.frame.midY < viewport.midY {
                activityScroll.swipeDown(velocity: .slow)
            } else {
                activityScroll.swipeUp(velocity: .slow)
            }
        }
        let entryViewport = activityScroll.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 4, dy: 80)
        XCTAssertTrue(builder.exists && builder.isHittable && entryViewport.contains(builder.frame))
        builder.auditTap()
        let form = app.collectionViews[AXID.templateFormScreen].firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 8))
        let prompt = app.descendants(matching: .any)[AXID.templateFormAIPrompt].firstMatch
        let generate = app.buttons[AXID.templateFormAIGenerate].firstMatch
        let availability = app.staticTexts["template-form-ai-availability"].firstMatch
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        func revealPromptAndCapture(_ caption: String) {
            for _ in 0..<12 {
                let frame = form.frame.intersection(app.windows.firstMatch.frame)
                let keyboard = app.keyboards.firstMatch
                let bottom = keyboard.exists ? min(frame.maxY, keyboard.frame.minY) : frame.maxY
                let viewport = CGRect(x: frame.minX + 8, y: frame.minY + 12,
                                      width: max(0, frame.width - 16),
                                      height: max(0, bottom - frame.minY - 24))
                if prompt.isHittable && viewport.contains(prompt.frame) {
                    VisualAudit.capture(caption)
                    return
                }
                let down = prompt.frame.midY < viewport.midY
                form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: down ? 0.4 : 0.65))
                    .press(forDuration: 0.05, thenDragTo: form.coordinate(
                        withNormalizedOffset: CGVector(dx: 0.5, dy: down ? 0.65 : 0.4)))
            }
            XCTFail("W34 prompt must fit wholly above the keyboard inside its own Form")
        }
        revealPromptAndCapture("W34 \(size) empty full prompt")
        XCTAssertTrue(generate.waitForExistence(timeout: 5) && !generate.isEnabled,
                      "An empty prompt keeps Generate Template disabled")
        XCTAssertTrue(availability.waitForExistence(timeout: 5))
        let supportsGeneration = availability.label ==
            "Generating a template will replace the current exercise list."
        XCTAssertTrue(supportsGeneration || availability.label ==
            "Workout generation is available on supported Apple Intelligence devices.")
        if maximumText && UIDevice.current.userInterfaceIdiom == .pad {
            let navigationBar = app.navigationBars["New Template"].firstMatch
            XCTAssertTrue(navigationBar.waitForExistence(timeout: 5))
            func visibleFormViewport() -> CGRect {
                let frame = form.frame.intersection(app.windows.firstMatch.frame)
                let top = max(frame.minY + 12, navigationBar.frame.maxY + 12)
                return CGRect(x: frame.minX + 8, y: top,
                              width: max(0, frame.width - 16),
                              height: max(0, frame.maxY - 12 - top))
            }
            for _ in 0..<12 {
                let viewport = visibleFormViewport()
                let combined = generate.frame.union(availability.frame)
                if generate.isHittable && viewport.contains(combined) { break }
                let moveUp = combined.maxY > viewport.maxY
                let overflow = moveUp ? combined.maxY - viewport.maxY
                                      : viewport.minY - combined.minY
                let fraction = min(0.14, max(0.035, (overflow + 12) / max(form.frame.height, 1)))
                let startY: CGFloat = moveUp ? 0.62 : 0.38
                let endY: CGFloat = moveUp ? startY - fraction : startY + fraction
                form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: startY))
                    .press(forDuration: 0.05, thenDragTo: form.coordinate(
                        withNormalizedOffset: CGVector(dx: 0.5, dy: endY)),
                        withVelocity: XCUIGestureVelocity(rawValue: 80),
                        thenHoldForDuration: 0.35)
            }
            let viewport = visibleFormViewport()
            XCTAssertTrue(generate.isHittable
                          && viewport.contains(generate.frame.union(availability.frame)),
                          "W34 button and availability message must be fully visible below navigation")
        } else {
            for _ in 0..<8 {
                let viewport = form.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 8, dy: 12)
                if generate.isHittable && viewport.contains(generate.frame)
                    && viewport.contains(availability.frame) { break }
                if generate.frame.midY < viewport.midY {
                    form.swipeDown(velocity: .slow)
                } else {
                    form.swipeUp(velocity: .slow)
                }
            }
            let viewport = form.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 8, dy: 12)
            XCTAssertTrue(generate.isHittable && viewport.contains(generate.frame)
                          && viewport.contains(availability.frame),
                          "W34 button and availability message must be fully visible")
        }
        VisualAudit.capture("W34 \(size) empty AI prompt and availability")
        XCTAssertTrue(app.fillTextInput(AXID.templateFormAIPrompt, with: "30 minute shoulder workout"))
        XCTAssertEqual(generate.isEnabled, supportsGeneration,
                       "Prompt enables generation only on supported devices")
        revealPromptAndCapture("W34 \(size) filled full prompt and supported state")
        let cancel = app.buttons[AXID.templateFormCancel].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.activityHeroReadiness].firstMatch
            .waitForExistence(timeout: 10), "Cancel returns without generating a template")
    }

    func testVisualAuditWorkoutCompletionAtNormalText() throws {
        try auditWorkoutCompletion(maximumText: false)
    }

    func testVisualAuditWorkoutCompletionAtMaximumText() throws {
        try auditWorkoutCompletion(maximumText: true)
    }

    private func auditWorkoutCompletion(maximumText: Bool) throws {
        guard VisualAudit.isEnabled else { throw XCTSkip("Opt-in B12 native visual audit only") }
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-UIPreferredContentSizeCategoryName",
            maximumText ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        ]
        launchApp(with: configuration)
        let size = maximumText ? "MAX" : "normal"

        openExerciseSingleExercisePicker()
        startQuickStartExerciseFromDetail(search: "Bench Press", exerciseID: Fixture.benchPressID)
        for control in ["+2.5", "+1"] {
            XCTAssertTrue(scrollToWorkoutControl(control, maxSwipes: 10))
            let button = app.buttons[control].firstMatch
            XCTAssertTrue(button.exists && button.isHittable)
            button.auditTap()
        }
        let complete = app.buttons[AXID.workoutSessionCompleteSet].firstMatch
        XCTAssertTrue(complete.waitForExistence(timeout: 5) && complete.isEnabled)
        if !complete.isHittable || !app.windows.firstMatch.frame.contains(complete.frame) {
            XCTAssertTrue(scrollToWorkoutControl(AXID.workoutSessionCompleteSet, maxSwipes: 10),
                          "W10 Complete Set should be reachable when inline at iPad MAX")
        }
        XCTAssertTrue(complete.isHittable && app.windows.firstMatch.frame.contains(complete.frame))
        complete.auditTap()
        let sessionDone = app.buttons[AXID.workoutSessionDone].firstMatch
        let sessionControls = app.scrollViews["workout-session-controls"].firstMatch
        for _ in 0..<6 where !(sessionDone.exists && sessionDone.isHittable) {
            sessionControls.swipeDown(velocity: .slow)
        }
        XCTAssertTrue(sessionDone.waitForExistence(timeout: 8) && waitForEnabled(sessionDone, timeout: 8)
            && sessionDone.isHittable)
        sessionDone.auditTap()

        let sheet = app.descendants(matching: .any)[AXID.workoutCompletionSheet].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        let summary = app.staticTexts["\(Fixture.benchPressLocalizedName) · 1 set"].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        VisualAudit.capture("W10 \(size) saved workout summary")
        let effort = app.staticTexts["workout-effort-selection-status"].firstMatch
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("workout-effort-selection-status", maxSwipes: 8))
        XCTAssertTrue(effort.exists && effort.isHittable)
        VisualAudit.capture("W10 \(size) effort input and selection status")
        let done = app.buttons[AXID.workoutCompletionDone].firstMatch
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.workoutCompletionDone, maxSwipes: 8))
        XCTAssertTrue(done.exists && done.isHittable)
        VisualAudit.capture("W10 \(size) completion Done action")
        done.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.exerciseViewScreen].firstMatch.waitForExistence(timeout: 10))
    }

    func testVisualAuditImportedWorkoutAtNormalText() throws {
        try auditImportedWorkout(maximumText: false)
    }

    func testVisualAuditImportedWorkoutAtMaximumText() throws {
        try auditImportedWorkout(maximumText: true)
    }

    private func auditImportedWorkout(maximumText: Bool) throws {
        guard VisualAudit.isEnabled else { throw XCTSkip("Opt-in B12 native visual audit only") }
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-UIPreferredContentSizeCategoryName",
            maximumText ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        ]
        launchApp(with: configuration)
        let size = maximumText ? "MAX" : "normal"

        openNotificationHub()
        let hub = app.collectionViews[AXID.notificationHubScreen].firstMatch
        XCTAssertTrue(hub.waitForExistence(timeout: 5))
        let row = app.buttons[AXID.notificationWorkoutRow(Fixture.notificationWorkoutRouteID)].firstMatch
        for _ in 0..<16 where !(row.exists && row.isHittable) {
            hub.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(row.waitForExistence(timeout: 8) && row.isHittable)
        row.auditTap()
        let detail = app.scrollViews[AXID.healthkitWorkoutDetailScreen].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 10))
        VisualAudit.capture("W28 \(size) imported workout header")
        let heartRateStat = app.staticTexts.matching(NSPredicate(format: "label == %@", "Avg Heart Rate")).firstMatch
        for _ in 0..<12 where !(heartRateStat.exists && heartRateStat.isHittable) {
            detail.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(heartRateStat.exists && heartRateStat.isHittable,
                      "W28 running workout heart-rate stat should be readable")
        VisualAudit.capture("W28 \(size) imported workout metric card")
        let edit = app.buttons[AXID.healthkitWorkoutEditTitle].firstMatch
        for _ in 0..<6 where !(edit.exists && edit.isHittable) {
            detail.swipeDown(velocity: .slow)
        }
        XCTAssertTrue(edit.waitForExistence(timeout: 5) && edit.isHittable)
        edit.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.healthkitWorkoutTitleEditorScreen].firstMatch
            .waitForExistence(timeout: 8))
        VisualAudit.capture("W28 \(size) title editor")
        VisualAudit.capture("W33 \(size) workout name editor fresh")
        let cancel = app.buttons[AXID.healthkitWorkoutTitleCancel].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 5) && cancel.isHittable)
        cancel.auditTap()
        XCTAssertTrue(detail.waitForExistence(timeout: 8))
    }

    func testWeeklyStatsValuesAtMaximumAccessibilityTextSize() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments.append(contentsOf: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ])
        launchApp(with: configuration)
        XCTAssertTrue(app.hasPrimaryNavigation(timeout: 8))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("activity-section-weeklystats", maxSwipes: 12))
        let scroll = app.scrollViews["activity-root-scroll"].firstMatch
        XCTAssertTrue(scroll.exists)
        for stat in ["volume", "calories", "duration", "activeDays"] {
            let value = app.staticTexts["activity-weekly-stat-value-\(stat)"].firstMatch
            for _ in 0..<12 {
                let viewport = scroll.frame.intersection(app.windows.firstMatch.frame)
                if value.exists && viewport.contains(value.frame) { break }
                if value.exists && value.frame.midY < viewport.midY {
                    scroll.swipeDown(velocity: .slow)
                } else {
                    scroll.swipeUp(velocity: .slow)
                }
            }
            XCTAssertTrue(value.exists, "Seeded weekly \(stat) should render")
            XCTAssertFalse(value.label.isEmpty)
            XCTAssertTrue(scroll.frame.intersection(app.windows.firstMatch.frame).contains(value.frame),
                          "The full weekly \(stat) value should fit in the scroll viewport")
            VisualAudit.capture("Weekly \(stat) value at maximum accessibility size")
        }
    }

    func testVisualAuditWorkoutInsights() throws {
        guard VisualAudit.isEnabled else { throw XCTSkip("Opt-in visual audit only") }
        try verifyWorkoutInsightsReturnsToWorkout(useQuickStart: true)
    }

    func testVisualAuditWorkoutInsightsSheetFallback() throws {
        guard VisualAudit.isEnabled else { throw XCTSkip("Opt-in visual audit only") }
        var configuration = launchConfiguration
        configuration.additionalArguments.append("--ui-design-map-insights-sheet")
        launchApp(with: configuration)
        XCTAssertTrue(app.hasPrimaryNavigation(timeout: 8))
        openQuickStartPicker()
        startQuickStartExerciseFromDetail(search: "Bench Press", exerciseID: Fixture.benchPressID)
        XCTAssertTrue(app.waitAndTapToolbarAction("workout-session-insights"))
        XCTAssertTrue(app.descendants(matching: .any)["activity-weeklystats-detail-screen"].firstMatch
            .waitForExistence(timeout: 10), "Workout Insights sheet should open on iPad")
        VisualAudit.capture("Workout Insights iPad sheet fallback")
        VisualAudit.capture("W32 iPad sheet fallback normal top")
        let done = app.buttons["workout-insights-close"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5) && done.isHittable,
                      "W32 fallback sheet must keep Close reachable")
        XCTAssertTrue(app.windows.firstMatch.frame.insetBy(dx: 4, dy: 4).contains(done.frame),
                      "W32 Done must fit fully within the iPad window")
        done.auditTap()
        let dismissed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: app.descendants(matching: .any)["activity-weeklystats-detail-screen"].firstMatch
        )
        XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: 10), .completed,
                       "W32 sheet must close before returning to the workout")
        let controls = app.scrollViews["workout-session-controls"].firstMatch
        XCTAssertTrue(controls.waitForExistence(timeout: 10) && controls.isHittable,
                      "Dismissing W32 must restore the active workout")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.workoutSessionCompleteSet, maxSwipes: 8),
                      "The workout must remain interactive after W32 dismissal")
        VisualAudit.capture("W32 iPad sheet fallback returned to workout")
    }

    func testWorkoutInsightsReturnsToInteractiveWorkoutAtMaximumAccessibilityTextSize() throws {
        if VisualAudit.isEnabled { executionTimeAllowance = 420 }
        var configuration = launchConfiguration
        configuration.additionalArguments.append(contentsOf: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ])
        launchApp(with: configuration)
        XCTAssertTrue(app.hasPrimaryNavigation(timeout: 8))
        try verifyWorkoutInsightsReturnsToWorkout(useQuickStart: true, checkPeriodMenu: true)
    }

    func testLegacyPhoneInsightsContentRecoversPrimaryWorkoutUI() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments.append("--ui-legacy-insights-content")
        launchApp(with: configuration)
        XCTAssertTrue(app.descendants(matching: .any)["legacy-insights-recovered"].firstMatch
            .waitForExistence(timeout: 8), "The legacy scene content must recover the phone UI")
        XCTAssertTrue(app.hasPrimaryNavigation(timeout: 8))
        XCTAssertFalse(app.buttons["workout-insights-close"].firstMatch.exists,
                       "A recovered phone scene must not depend on unsupported window closing")
        openQuickStartPicker()
        startQuickStartExerciseFromDetail(search: "Bench Press", exerciseID: Fixture.benchPressID)
        XCTAssertTrue(scrollToWorkoutControl(AXID.workoutSessionField("kg")))
        let weight = app.textFields[AXID.workoutSessionField("kg")].firstMatch
        let original = try XCTUnwrap(Double(weight.value as? String ?? ""))
        XCTAssertTrue(scrollToWorkoutControl("+2.5"))
        app.buttons["+2.5"].firstMatch.auditTap()
        XCTAssertEqual(try XCTUnwrap(Double(weight.value as? String ?? "")), original + 2.5, accuracy: 0.01)
        VisualAudit.capture("Recovered legacy phone scene accepts workout input")
        XCUIDevice.shared.press(.home)
        configuration.resetState = false
        launchApp(with: configuration)
        XCTAssertTrue(app.hasPrimaryNavigation(timeout: 8))
        openExerciseViewFromRecentWorkouts(maxSwipes: 24)
        let resume = app.buttons["exercise-resume-draft"].firstMatch
        XCTAssertTrue(resume.waitForExistence(timeout: 8), "Recovery must retain the persisted workout draft")
        resume.auditTap()
        let start = app.buttons[AXID.exerciseStartButton].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 8), "Resume must offer the exercise start screen")
        start.auditTap()
        XCTAssertTrue(scrollToWorkoutControl(AXID.workoutSessionField("kg")))
        XCTAssertEqual(try XCTUnwrap(Double(app.textFields[AXID.workoutSessionField("kg")]
            .firstMatch.value as? String ?? "")), original + 2.5, accuracy: 0.01)
        VisualAudit.capture("Recovered legacy phone content resumes persisted workout draft")
    }

    private func verifyWorkoutInsightsReturnsToWorkout(useQuickStart: Bool = false, checkPeriodMenu: Bool = false) throws {
        if useQuickStart {
            openQuickStartPicker()
        } else {
            openExerciseSingleExercisePicker()
        }
        startQuickStartExerciseFromDetail(search: "Bench Press", exerciseID: Fixture.benchPressID)
        XCTAssertTrue(app.waitAndTapToolbarAction("workout-session-insights"))
        XCTAssertTrue(
            app.descendants(matching: .any)["activity-weeklystats-detail-screen"].firstMatch.waitForExistence(timeout: 10),
            "Workout Insights should show the weekly statistics content"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["activity-weeklystats-summary-grid"].firstMatch
                .waitForExistence(timeout: 10),
            "Insights must load advanced mock statistics before checking window return"
        )
        XCTAssertFalse(app.staticTexts["Unable to load data."].exists)
        VisualAudit.capture("Workout Insights presentation")
        if VisualAudit.isEnabled {
            let route = UIDevice.current.userInterfaceIdiom == .pad
                ? "S07 iPad separate window" : "W32 workout insights sheet"
            let size = checkPeriodMenu ? "MAX" : "normal"
            VisualAudit.capture("\(route) \(size) loaded statistics and close")
        }
        captureFunctionalCheckpoint("Insights loaded at maximum accessibility size")
        if useQuickStart {
            let statsScroll = app.scrollViews["activity-weeklystats-detail-screen"].firstMatch
            let chartHeading = statsScroll.staticTexts["weeklystats-chart-heading"].firstMatch
            let metricPicker = checkPeriodMenu
                ? statsScroll.buttons["weeklystats-chart-metric-picker"].firstMatch
                : statsScroll.segmentedControls["weeklystats-chart-metric-picker"].firstMatch
            let window = app.windows.firstMatch
            let close = app.buttons["workout-insights-close"].firstMatch
            XCTAssertTrue(statsScroll.exists && window.exists && close.exists,
                          "Insights should expose its own scroll, window, and native close action")
            XCTAssertTrue(chartHeading.waitForExistence(timeout: 5) && metricPicker.waitForExistence(timeout: 5),
                          "The daily chart should expose both heading and metric menu")

            func visibleContent() -> CGRect {
                let scrollFrame = statsScroll.frame.intersection(window.frame)
                var top = scrollFrame.minY
                var bottom = scrollFrame.maxY
                let navigation = app.navigationBars.firstMatch
                if navigation.exists && navigation.frame.minY < scrollFrame.midY && navigation.frame.maxY > top {
                    top = min(bottom, navigation.frame.maxY)
                }
                if close.isHittable && close.frame.midY > scrollFrame.midY && close.frame.minY < bottom {
                    bottom = max(top, close.frame.minY)
                }
                return CGRect(x: scrollFrame.minX + 4, y: top + 4,
                              width: max(0, scrollFrame.width - 8), height: max(0, bottom - top - 8))
            }

            if checkPeriodMenu {
                let period = statsScroll.buttons["weeklystats-period-picker"].firstMatch
                XCTAssertTrue(period.waitForExistence(timeout: 10) && period.isHittable,
                              "The maximum-text period menu must be reachable")
                XCTAssertGreaterThanOrEqual(period.frame.width, 44)
                XCTAssertGreaterThanOrEqual(period.frame.height, 44)
                XCTAssertTrue(visibleContent().contains(period.frame),
                              "The complete period menu must fit the visible Insights viewport")
                let range = statsScroll.descendants(matching: .any)["activity-weeklystats-previous-period"].firstMatch
                XCTAssertTrue(range.waitForExistence(timeout: 10), "The seeded comparison must expose its date range")
                let initialRange = range.label
                XCTAssertFalse(initialRange.isEmpty)
                let choices: [(id: String, names: [String])] = [
                    ("Last Week", ["Last Week", "지난 주", "先週"]),
                    ("This Month", ["This Month", "이번 달", "今月"]),
                    ("This Week", ["This Week", "이번 주", "今週"])
                ]
                XCTAssertTrue(["This Week", "이번 주", "今週"].contains(period.value as? String ?? ""),
                              "The selected period must expose the complete translated label")
                VisualAudit.capture("Weekly stats maximum AX period menu")
                if VisualAudit.isEnabled {
                    let route = UIDevice.current.userInterfaceIdiom == .pad ? "S07" : "W32"
                    VisualAudit.capture("\(route) MAX period menu fully visible")
                }
                addScreenshotAttachment(named: "Weekly stats maximum AX period menu")
                var previousRange = initialRange
                for choice in choices {
                    period.auditTap()
                    let option = app.buttons["weeklystats-period-option-\(choice.id)"].firstMatch
                    XCTAssertTrue(option.waitForExistence(timeout: 5) && option.isHittable,
                                  "The period menu must expose \(choice.id)")
                    let selectedLabel = option.label
                    XCTAssertTrue(choice.names.contains(selectedLabel), "The menu option must show its complete label")
                    option.auditTap()
                    let changed = XCTNSPredicateExpectation(
                        predicate: NSPredicate(format: "exists == true AND label != '' AND label != %@", previousRange),
                        object: range
                    )
                    XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 10), .completed,
                                   "Selecting a period must change the actual comparison range")
                    XCTAssertEqual(period.value as? String, selectedLabel,
                                   "The selected period must expose the same complete translated label")
                    XCTAssertTrue(period.isHittable && visibleContent().contains(period.frame),
                                  "The selected menu must remain fully visible")
                    VisualAudit.capture("Weekly stats maximum AX period \(choice.id)")
                    addScreenshotAttachment(named: "Weekly stats maximum AX period \(choice.id)")
                    previousRange = range.label
                }
                XCTAssertEqual(range.label, initialRange, "Returning to This Week must restore its comparison range")
            }

            for _ in 0..<8 {
                let viewport = visibleContent()
                let chartControls = chartHeading.frame.union(metricPicker.frame)
                if viewport.contains(chartControls) && chartHeading.isHittable && metricPicker.isHittable {
                    break
                }
                let displacement: CGFloat
                if chartControls.minY < viewport.minY {
                    displacement = min(max(viewport.minY - chartControls.minY + 12, 44), viewport.height * 0.35)
                } else if chartControls.maxY > viewport.maxY {
                    displacement = -min(max(chartControls.maxY - viewport.maxY + 12, 44), viewport.height * 0.35)
                } else {
                    break
                }
                let origin = statsScroll.frame.origin
                let start = statsScroll.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: viewport.midX - origin.x, dy: viewport.midY - origin.y))
                let end = statsScroll.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: viewport.midX - origin.x,
                                         dy: viewport.midY + displacement - origin.y))
                start.press(forDuration: 0.05, thenDragTo: end)
            }
            let chartControls = chartHeading.frame.union(metricPicker.frame)
            XCTAssertTrue(visibleContent().contains(chartControls),
                          "The complete chart heading and menu must share the visible scroll viewport")
            XCTAssertTrue(chartHeading.isHittable && metricPicker.isHittable,
                          "The chart title and metric menu must both be reachable at maximum accessibility size")
            if checkPeriodMenu {
                XCTAssertLessThanOrEqual(chartHeading.frame.maxY, metricPicker.frame.minY,
                                         "The chart title must remain above its metric menu")
            } else {
                XCTAssertLessThanOrEqual(chartHeading.frame.maxX, metricPicker.frame.minX,
                                         "The normal chart title must remain beside its segmented control")
                let sharedRowHeight = min(chartHeading.frame.maxY, metricPicker.frame.maxY)
                    - max(chartHeading.frame.minY, metricPicker.frame.minY)
                XCTAssertGreaterThan(sharedRowHeight, 0,
                                     "The normal title and segmented control must share a row")
            }
            addScreenshotAttachment(named: "Daily chart heading and accessible metric menu")
            VisualAudit.capture("Daily chart heading and accessible metric menu")
            if checkPeriodMenu {
                metricPicker.auditTap()
                let volume = app.buttons.matching(NSPredicate(
                    format: "label IN %@", ["Volume (kg)", "볼륨 (kg)", "ボリューム (kg)"]
                )).firstMatch
                XCTAssertTrue(volume.waitForExistence(timeout: 5) && volume.isHittable,
                              "The chart menu must expose the complete volume label")
                VisualAudit.capture("Daily chart metric choices")
                volume.auditTap()
                XCTAssertTrue(metricPicker.label.contains("kg"),
                              "Selecting volume must update the chart metric")
            } else {
                let volume = metricPicker.buttons.matching(NSPredicate(
                    format: "label IN %@", ["Volume (kg)", "볼륨 (kg)", "ボリューム (kg)"]
                )).firstMatch
                XCTAssertTrue(volume.waitForExistence(timeout: 5) && volume.isHittable,
                              "The segmented control must expose the original Volume choice")
                VisualAudit.capture("Daily chart normal segmented metric choices")
                volume.auditTap()
                XCTAssertTrue(volume.isSelected || (volume.value as? String) == "1",
                              "Selecting Volume must select its actual segmented child")
            }
            VisualAudit.capture("Daily volume chart after selecting volume")
        }
        for index in 1...3 {
            if app.scrollViews.firstMatch.exists { app.scrollViews.firstMatch.swipeUp(velocity: .slow) }
            VisualAudit.capture("Workout Insights lower viewport \(index)")
            captureFunctionalCheckpoint("Insights lower viewport \(index)")
        }
        let close = app.buttons["workout-insights-close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5) && close.isHittable,
                      "Insights must have a usable close action after scrolling")
        close.auditTap()
        let closeDisappeared = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: close
        )
        XCTAssertEqual(XCTWaiter.wait(for: [closeDisappeared], timeout: 10), .completed,
                       "The Insights window must close; a workout in a background window is insufficient")
        let controls = app.scrollViews["workout-session-controls"].firstMatch
        XCTAssertTrue(controls.waitForExistence(timeout: 10) && controls.isHittable,
                      "Closing Insights must return to the active workout")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.workoutSessionCompleteSet, maxSwipes: 8),
                      "The resumed workout must accept interaction")
        captureFunctionalCheckpoint("Workout interactive after closing Insights")
    }

    func testVisualAuditTemplateFromActivityPicker() throws {
        guard VisualAudit.isEnabled else { throw XCTSkip("Opt-in visual audit only") }
        XCTAssertTrue(app.waitAndTapToolbarAction(AXID.activityToolbarAdd))
        let row = app.buttons["picker-template-33333333-3333-4333-8333-333333333333"].firstMatch
        for _ in 0..<10 where !(row.exists && row.isHittable) {
            app.tables[AXID.pickerRootList].firstMatch.swipeUp(velocity: .slow)
        }
        VisualAudit.capture("Activity template picker row")
        XCTAssertTrue(row.exists && row.isHittable)
        row.auditTap()
        let start = app.buttons[AXID.templateWorkoutTransitionStart].firstMatch
        // The transition advances automatically after five seconds, including
        // time spent waiting for the host to capture the picker dismissal.
        if start.exists && start.isHittable {
            start.auditTap()
        }
        XCTAssertTrue(
            app.scrollViews["workout-session-controls"].firstMatch.waitForExistence(timeout: 10),
            "Selecting an Activity template should enter its workout"
        )
        VisualAudit.capture("Template session")
    }

    func testTemplateEntryDefaultsRemainEditableAtMaximumAccessibilityTextSize() throws {
        let textSizeArguments = [
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        var configuration = launchConfiguration
        configuration.additionalArguments.append(contentsOf: textSizeArguments)
        launchApp(with: configuration)
        XCTAssertEqual(Array(app.launchArguments.suffix(2)), textSizeArguments)
        XCTAssertTrue(app.hasPrimaryNavigation(timeout: 8))

        openTemplateList()
        openSeededSingleTemplateEditor()

        let sets = app.steppers.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND identifier ENDSWITH %@",
            "template-entry-", "-sets"
        )).firstMatch
        let form = app.descendants(matching: .any)[AXID.templateFormScreen].firstMatch
        for _ in 0..<12 where !sets.exists { form.swipeUp(velocity: .slow) }
        XCTAssertTrue(sets.waitForExistence(timeout: 5), "Seeded entry should expose its sets stepper")
        let entryID = String(sets.identifier.dropFirst("template-entry-".count).dropLast("-sets".count))
        XCTAssertNotNil(UUID(uuidString: entryID), "Entry controls should share a UUID-based identifier")

        let prefix = "template-entry-\(entryID)-"
        let reps = app.steppers["\(prefix)reps"].firstMatch
        let weight = app.textFields["\(prefix)weight"].firstMatch
        let rest = app.buttons["\(prefix)rest"].firstMatch
        for (identifier, control) in [
            ("sets", sets), ("reps", reps), ("weight", weight), ("rest", rest)
        ] {
            XCTAssertTrue(
                app.scrollToHittableElementIfNeeded("\(prefix)\(identifier)", maxSwipes: 12),
                "\(identifier) must be reachable at maximum accessibility text size"
            )
            XCTAssertTrue(control.isHittable, "\(identifier) must be tappable")
            VisualAudit.capture("Template entry \(identifier) reachable at maximum accessibility text size")
        }

        XCTAssertTrue(app.scrollToHittableElementIfNeeded("\(prefix)sets", maxSwipes: 12, direction: .down))
        let setsIncrement = app.buttons["\(prefix)sets-Increment"].firstMatch
        XCTAssertTrue(setsIncrement.isHittable, "Sets increment must be reachable")
        setsIncrement.auditTap()

        XCTAssertTrue(app.scrollToHittableElementIfNeeded("\(prefix)reps", maxSwipes: 12))
        let repsIncrement = app.buttons["\(prefix)reps-Increment"].firstMatch
        XCTAssertTrue(repsIncrement.isHittable, "Reps increment must be reachable")
        repsIncrement.auditTap()

        XCTAssertTrue(app.scrollToHittableElementIfNeeded("\(prefix)rest", maxSwipes: 12))
        rest.auditTap()
        let ninetySeconds = app.descendants(matching: .any).matching(NSPredicate(
            format: "label IN %@", ["90s", "90초", "90秒"]
        )).firstMatch
        XCTAssertTrue(ninetySeconds.waitForExistence(timeout: 5), "Rest menu should offer 90 seconds")
        let selectedRestLabel = ninetySeconds.label
        ninetySeconds.auditTap()

        XCTAssertTrue(app.scrollToHittableElementIfNeeded("\(prefix)weight", maxSwipes: 12, direction: .down))
        XCTAssertTrue(app.fillTextInput("\(prefix)weight", with: "65"), "Weight should accept an edited value")
        XCTAssertEqual(weight.value as? String, "65")
        let keyboardDone = app.buttons["template-form-keyboard-done"].firstMatch
        XCTAssertTrue(keyboardDone.waitForExistence(timeout: 3) && keyboardDone.isHittable)
        keyboardDone.auditTap()

        let save = app.buttons[AXID.templateFormSave].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5) && save.isEnabled, "Edited template should be saveable")
        save.auditTap()
        XCTAssertTrue(app.buttons[AXID.workoutTemplateRow(Fixture.singleTemplate)].firstMatch.waitForExistence(timeout: 8))

        openSeededSingleTemplateEditor()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("\(prefix)weight", maxSwipes: 12),
                      "Saved weight should remain reachable")
        XCTAssertTrue(weight.waitForExistence(timeout: 5), "Saved entry should retain its identifier")
        XCTAssertEqual(weight.value as? String, "65", "Edited weight should persist after reopening")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("\(prefix)rest", maxSwipes: 12))
        let savedRest = [rest.label, rest.value as? String ?? ""].joined(separator: " ")
        XCTAssertTrue(savedRest.contains(selectedRestLabel),
                      "Edited rest duration should persist after reopening (actual: \(savedRest))")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("\(prefix)sets", maxSwipes: 12, direction: .down))
        XCTAssertTrue(sets.label.contains("3") || (sets.value as? String)?.contains("3") == true,
                      "Edited sets should persist after reopening")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("\(prefix)reps", maxSwipes: 12))
        XCTAssertTrue(reps.label.contains("9") || (reps.value as? String)?.contains("9") == true,
                      "Edited reps should persist after reopening")
    }

    func testVisualAuditWorkoutPreservesInputsAcrossFoldStates() throws {
        guard VisualAudit.isEnabled,
              ProcessInfo.processInfo.environment["DUNE_VISUAL_AUDIT_FOLD"] == "1" else {
            throw XCTSkip("Opt-in fold continuity audit only")
        }
        // Real Device Hub transitions include host capture handshakes.
        // Keep the larger allowance confined to this opt-in diagnostic case.
        executionTimeAllowance = 600
        try verifyWorkoutDraftAndRest(performFoldTransitions: true, foldPhase: .draft)
    }

    func testVisualAuditRestTimerAcrossFoldStates() throws {
        guard VisualAudit.isEnabled,
              ProcessInfo.processInfo.environment["DUNE_VISUAL_AUDIT_FOLD"] == "1" else {
            throw XCTSkip("Opt-in fold continuity audit only")
        }
        executionTimeAllowance = 600
        var configuration = launchConfiguration
        configuration.additionalArguments.append("--ui-fold-audit-long-rest")
        launchApp(with: configuration)
        XCTAssertTrue(app.hasPrimaryNavigation(timeout: 8))
        try verifyWorkoutDraftAndRest(performFoldTransitions: true, foldPhase: .rest)
    }

    func testWorkoutDraftAndRestTimerAtMaximumAccessibilityTextSize() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments.append(contentsOf: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ])
        launchApp(with: configuration)
        XCTAssertTrue(app.hasPrimaryNavigation(timeout: 8))
        try verifyWorkoutDraftAndRest(performFoldTransitions: false, expectsAutomaticInputScroll: true)
    }

    func testWorkoutDraftAcrossRotationAtDefaultTextSize() throws {
        try verifyWorkoutDraftAcrossRotation(contentSize: "UICTContentSizeCategoryL")
    }

    func testTrainingVolumeSummaryAtMaximumAccessibilityTextSize() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments.append(contentsOf: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ])
        launchApp(with: configuration)
        let contentID = "activity-section-volume-content"
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(contentID, maxSwipes: 24))
        let card = app.buttons[contentID].firstMatch
        let viewport = app.scrollViews[AXID.activityRootScroll].firstMatch.frame
            .intersection(app.windows.firstMatch.frame)
        XCTAssertTrue(card.exists && card.isHittable)
        XCTAssertTrue(viewport.contains(CGPoint(x: card.frame.midX, y: card.frame.midY)))
        VisualAudit.capture("Maximum AX training volume summary labels")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.activitySectionVolume,
                                                         maxSwipes: 8, direction: .down))
        app.buttons[AXID.activitySectionVolume].firstMatch.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.activityTrainingVolumeDetailScreen]
            .firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)[AXID.activityTrainingVolumeOverview]
            .firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(app.descendants(matching: .any)["activity-training-volume-current-active-days"]
            .firstMatch.waitForExistence(timeout: 15))
        VisualAudit.capture("Maximum AX training volume detail overview")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("activity-training-volume-previous-period", maxSwipes: 8))
        VisualAudit.capture("Maximum AX training volume previous comparison")
    }

    func testExerciseHistoryAtMaximumAccessibilityTextSize() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments.append(contentsOf: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ])
        launchApp(with: configuration)
        openExerciseViewFromRecentWorkouts(maxSwipes: 24)
        VisualAudit.capture("Maximum AX complete suggested exercise names")
        let list = app.collectionViews[AXID.exerciseViewScreen].firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 5), "The exercise history collection must exist")
        let benchPressRow = app.descendants(matching: .any)[AXID.exerciseRow(Fixture.benchPressID)].firstMatch
        var sawBenchPress = benchPressRow.exists
        for index in 1...3 {
            list.swipeUp(velocity: .slow)
            sawBenchPress = sawBenchPress || benchPressRow.exists
            VisualAudit.capture("Maximum AX workout history full names and metrics \(index)")
        }
        XCTAssertTrue(sawBenchPress, "Scrolling must reveal the seeded Bench Press history row")
    }

    func testWorkoutDraftAcrossRotationAtMaximumAccessibilityTextSize() throws {
        try verifyWorkoutDraftAcrossRotation(contentSize: "UICTContentSizeCategoryAccessibilityXXXL")
    }

    private func verifyWorkoutDraftAcrossRotation(contentSize: String) throws {
        var configuration = launchConfiguration
        configuration.additionalArguments.append(contentsOf: ["-UIPreferredContentSizeCategoryName", contentSize])
        let hostOrientation = VisualAudit.isEnabled
            && ProcessInfo.processInfo.environment["DUNE_VISUAL_AUDIT_HOST_ONLY"] == "1"
            && ProcessInfo.processInfo.environment["DUNE_VISUAL_AUDIT_FOLD"] == "1"
        if hostOrientation { executionTimeAllowance = 600 }
        if !hostOrientation { XCUIDevice.shared.orientation = .portrait }
        defer { XCUIDevice.shared.orientation = .portrait }
        launchApp(with: configuration)
        if hostOrientation { VisualAudit.capture("ORIENT:portrait") }
        openQuickStartPicker()
        startQuickStartExerciseFromDetail(search: "Bench Press", exerciseID: Fixture.benchPressID)
        XCTAssertTrue(scrollToWorkoutControl("+2.5"))
        app.buttons["+2.5"].firstMatch.auditTap()
        XCTAssertTrue(scrollToWorkoutControl("+1"))
        app.buttons["+1"].firstMatch.auditTap()
        let weight = try XCTUnwrap(app.textFields[AXID.workoutSessionField("kg")].firstMatch.value as? String)
        let reps = try XCTUnwrap(app.textFields[AXID.workoutSessionField("reps")].firstMatch.value as? String)
        VisualAudit.capture("Workout portrait before rotation \(contentSize)")
        let window = app.windows.firstMatch
        let initialViewport = window.frame.size
        if hostOrientation {
            VisualAudit.capture("ORIENT:landscapeLeft")
        } else {
            XCUIDevice.shared.orientation = .landscapeLeft
        }
        let landscape = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in window.frame.size != initialViewport }, object: window
        )
        XCTAssertEqual(XCTWaiter.wait(for: [landscape], timeout: 8), .completed,
                       "The active workout viewport must actually rotate")
        assertActiveWorkoutInputsAfterFold(weight: weight, reps: reps)
        VisualAudit.capture("Workout rotated viewport preserves inputs \(contentSize)")
        if hostOrientation {
            VisualAudit.capture("ORIENT:portrait")
        } else {
            XCUIDevice.shared.orientation = .portrait
        }
        let restored = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in window.frame.size == initialViewport }, object: window
        )
        XCTAssertEqual(XCTWaiter.wait(for: [restored], timeout: 8), .completed,
                       "Portrait must restore the original workout viewport")
        assertActiveWorkoutInputsAfterFold(weight: weight, reps: reps)
        VisualAudit.capture("Workout portrait after rotation \(contentSize)")
    }

    private enum FoldAuditPhase { case draft, rest }

    private func verifyWorkoutDraftAndRest(
        performFoldTransitions: Bool,
        foldPhase: FoldAuditPhase? = nil,
        expectsAutomaticInputScroll: Bool = false
    ) throws {
        let foldCheckpoints = performFoldTransitions
            ? ["FOLD:partiallyOpen", "FOLD:openFlat", "FOLD:closed"] : []
        // Fold continuity starts from the same toolbar route as the functional
        // check; navigating the long history surface is a separate regression.
        openQuickStartPicker()
        startQuickStartExerciseFromDetail(search: "Bench Press", exerciseID: Fixture.benchPressID)
        let weight = app.textFields[AXID.workoutSessionField("kg")].firstMatch
        let reps = app.textFields[AXID.workoutSessionField("reps")].firstMatch
        XCTAssertTrue(scrollToWorkoutControl(AXID.workoutSessionField("kg")))
        let originalWeight = try XCTUnwrap(Double(weight.value as? String ?? ""))
        XCTAssertTrue(scrollToWorkoutControl("+2.5"))
        app.buttons["+2.5"].firstMatch.auditTap()
        let weightDraft = try XCTUnwrap(weight.value as? String)
        XCTAssertEqual(try XCTUnwrap(Double(weightDraft)), originalWeight + 2.5, accuracy: 0.01)
        XCTAssertTrue(scrollToWorkoutControl(AXID.workoutSessionField("reps")))
        let originalReps = try XCTUnwrap(Int(reps.value as? String ?? ""))
        XCTAssertTrue(scrollToWorkoutControl("+1"))
        app.buttons["+1"].firstMatch.auditTap()
        let repsDraft = try XCTUnwrap(reps.value as? String)
        XCTAssertEqual(try XCTUnwrap(Int(repsDraft)), originalReps + 1)

        assertActiveWorkoutInputsAfterFold(weight: weightDraft, reps: repsDraft)
        if foldPhase != .rest {
            for checkpoint in foldCheckpoints {
                VisualAudit.capture(checkpoint)
                assertActiveWorkoutInputsAfterFold(weight: weightDraft, reps: repsDraft)
            }
        }
        if foldPhase == .draft { return }

        let completeSet = app.buttons[AXID.workoutSessionCompleteSet].firstMatch
        if app.scrollViews["workout-session-controls"].buttons[AXID.workoutSessionCompleteSet].firstMatch.exists {
            XCTAssertTrue(scrollToWorkoutControl(AXID.workoutSessionCompleteSet, mustFitInViewport: true),
                          "The whole current set action should be reachable before completing it")
        }
        XCTAssertTrue(completeSet.waitForExistence(timeout: 5) && completeSet.isHittable)
        completeSet.auditTap()
        assertCompletedSetSummaryDuringRest(weight: weightDraft, reps: repsDraft)

        let addRest = app.buttons["workout-session-add-rest"].firstMatch
        XCTAssertTrue(scrollToWorkoutControl("workout-session-add-rest"),
                      "Rest controls must be reachable in the workout scroll viewport")
        XCTAssertTrue(addRest.waitForExistence(timeout: 5) && addRest.isHittable,
                      "The active rest timer should expose +30s")
        var additions = 0
        while try restCountdownSeconds() < 240 && additions < 12 {
            addRest.tap()
            additions += 1
        }
        var previousSeconds = try restCountdownSeconds()
        XCTAssertGreaterThanOrEqual(previousSeconds, 240, "Rest should be long enough to audit every fold state")
        var previousSampleTime = Date()
        VisualAudit.capture("Rest timer initial after first completed set")
        assertCompletedSetSummaryDuringRest(weight: weightDraft, reps: repsDraft)
        if !performFoldTransitions {
            let countdown = app.staticTexts["workout-session-rest-countdown"].firstMatch
            let initialLabel = countdown.label
            let timerAdvanced = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label != %@", initialLabel), object: countdown
            )
            XCTAssertEqual(XCTWaiter.wait(for: [timerAdvanced], timeout: 8), .completed,
                           "The active rest timer must count down without manual interaction")
            let currentSeconds = try restCountdownSeconds()
            XCTAssertGreaterThan(currentSeconds, 0)
            XCTAssertLessThan(currentSeconds, previousSeconds)
            assertCompletedSetSummaryDuringRest(weight: weightDraft, reps: repsDraft)
        }
        for checkpoint in foldCheckpoints {
            VisualAudit.capture(checkpoint)
            assertCompletedSetSummaryDuringRest(weight: weightDraft, reps: repsDraft)
            let currentSeconds = try restCountdownSeconds()
            let sampleTime = Date()
            let elapsed = sampleTime.timeIntervalSince(previousSampleTime)
            XCTAssertGreaterThan(currentSeconds, 0, "Rest countdown must remain active after folding")
            XCTAssertLessThanOrEqual(currentSeconds, previousSeconds,
                                     "Rest countdown must not reset after folding")
            XCTAssertLessThanOrEqual(
                abs(Double(currentSeconds) - (Double(previousSeconds) - elapsed)), 3,
                "Rest countdown should track elapsed wall time across the fold transition"
            )
            previousSeconds = currentSeconds
            previousSampleTime = sampleTime
            XCTAssertTrue(scrollToWorkoutControl("workout-session-rest-countdown", mustFitInViewport: true),
                          "The running countdown must remain reachable after folding")
            let countdown = app.staticTexts["workout-session-rest-countdown"].firstMatch
            let controls = app.scrollViews["workout-session-controls"].firstMatch
            let visible = controls.frame.intersection(app.windows.firstMatch.frame)
            XCTAssertTrue(visible.contains(countdown.frame),
                          "The full countdown must fit in the active scroll viewport")
            VisualAudit.capture("Full rest countdown after \(checkpoint)")
        }

        let skipRest = app.buttons[AXID.workoutSessionSkipRest].firstMatch
        XCTAssertTrue(scrollToWorkoutControl(AXID.workoutSessionSkipRest),
                      "Rest Skip must be reachable after the viewport changes")
        XCTAssertTrue(skipRest.waitForExistence(timeout: 5) && skipRest.isHittable,
                      "Rest Skip should remain actionable after folding")
        skipRest.auditTap()
        XCTAssertTrue(completeSet.waitForExistence(timeout: 5) && completeSet.isEnabled,
                      "The next set should be actionable after skipping rest")
        VisualAudit.capture("Next set immediately after skipping rest")
        if expectsAutomaticInputScroll {
            let nextInputsViewport = app.scrollViews["workout-session-controls"].firstMatch.frame
                .intersection(app.windows.firstMatch.frame)
            for field in ["kg", "reps"] {
                XCTAssertTrue(nextInputsViewport.contains(app.textFields[AXID.workoutSessionField(field)].firstMatch.frame),
                              "The next-set \(field) value should be fully visible immediately after rest")
            }
        }
        // Seeded later sets may already contain values from an earlier workout.
        // Folding must preserve the active draft; it must not overwrite those
        // existing defaults with the just-completed set.
        for field in ["kg", "reps"] {
            let identifier = AXID.workoutSessionField(field)
            XCTAssertTrue(scrollToWorkoutControl(identifier, mustFitInViewport: true),
                          "The whole next-set \(field) draft should be reachable")
            XCTAssertFalse((app.textFields[identifier].firstMatch.value as? String ?? "").isEmpty,
                           "Next-set \(field) draft should remain usable")
            VisualAudit.capture("Next-set \(field) fully visible after skipping rest")
        }
        let done = app.buttons[AXID.workoutSessionDone].firstMatch
        let controls = app.scrollViews["workout-session-controls"].firstMatch
        for _ in 0..<6 where !done.exists { controls.swipeDown() }
        XCTAssertTrue(done.waitForExistence(timeout: 5) && done.isEnabled,
                      "The completed first set should keep session Done enabled")
    }

    @MainActor
    override func setUp() async throws {
        if name == "-[ActivityExerciseRegressionTests testActivityExerciseMixAtMaximumAccessibilityTextSize]" {
            // This exact MAX case includes host capture handshakes and real chart interactions.
            executionTimeAllowance = 360
        }
        try await super.setUp()
    }

    func testActivityRootShowsPrimaryRegressionAnchors() throws {
        ensureActivityRoot()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.activityRootScroll].firstMatch.waitForExistence(timeout: 10),
            "Activity root scroll should exist for the seeded surface"
        )
        XCTAssertTrue(
            app.scrollToElementIfNeeded(AXID.activitySectionWeeklyStats, maxSwipes: 4),
            "Weekly stats section should be reachable from the Activity root"
        )
        XCTAssertTrue(
            app.scrollToElementIfNeeded(AXID.activitySectionPR, maxSwipes: 10),
            "Personal records section should be reachable from the Activity root"
        )
        XCTAssertTrue(
            app.scrollToElementIfNeeded(AXID.activitySectionConsistency, maxSwipes: 10),
            "Consistency section should be reachable from the Activity root"
        )
    }

    func testTrainingReadinessDetailShowsTrendAndSubscoreSections() throws {
        if VisualAudit.isEnabled {
            var configuration = launchConfiguration
            configuration.additionalArguments += [
                "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
            ]
            launchApp(with: configuration)
            XCTAssertTrue(app.hasPrimaryNavigation(timeout: 8))
        }
        openTrainingReadinessDetail()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.trainingReadinessPeriodPicker].firstMatch.waitForExistence(timeout: 15),
            "Training readiness detail should expose the period picker"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.trainingReadinessChartTrend].firstMatch.waitForExistence(timeout: 15),
            "Training readiness detail should render the trend chart"
        )

        tapSegment(in: AXID.trainingReadinessPeriodPicker, index: 1, timeout: 10)

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.trainingReadinessSubscoreHRV].firstMatch.waitForExistence(timeout: 15),
            "HRV subscore chart should appear after leaving day mode"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.trainingReadinessSubscoreRHR].firstMatch.waitForExistence(timeout: 15),
            "RHR subscore chart should appear after leaving day mode"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.trainingReadinessSubscoreSleep].firstMatch.waitForExistence(timeout: 15),
            "Sleep subscore chart should appear after leaving day mode"
        )
        if VisualAudit.isEnabled {
            let scroll = app.scrollViews[AXID.activityTrainingReadinessDetailScreen].firstMatch
            XCTAssertTrue(scroll.waitForExistence(timeout: 5), "Readiness detail should own its scroll viewport")
            for (identifier, checkpoint) in [
                (AXID.trainingReadinessChartTrend, "trend and axes"),
                (AXID.trainingReadinessSubscoreHRV, "HRV subscore"),
                (AXID.trainingReadinessSubscoreRHR, "RHR subscore"),
                (AXID.trainingReadinessSubscoreSleep, "Sleep subscore")
            ] {
                let section = app.descendants(matching: .any)[identifier].firstMatch
                for _ in 0..<14 {
                    let viewport = scroll.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 8, dy: 8)
                    if section.exists && viewport.contains(CGPoint(x: section.frame.midX, y: section.frame.midY)) { break }
                    if section.exists && section.frame.midY < viewport.midY { scroll.swipeDown(velocity: .slow) }
                    else { scroll.swipeUp(velocity: .slow) }
                }
                let viewport = scroll.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 8, dy: 8)
                XCTAssertTrue(section.exists && viewport.contains(CGPoint(x: section.frame.midX, y: section.frame.midY)),
                              "Readiness \(checkpoint) should reach the visible viewport")
                VisualAudit.capture("Readiness maximum AX \(checkpoint) viewport")
            }
        }
    }

    func testActivityDetailRoutesOpenExpectedScreens() throws {
        let readinessHero = waitForElement(AXID.activityHeroReadiness, timeout: 15)
        readinessHero.auditTap()
        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.activityTrainingReadinessDetailScreen].firstMatch.waitForExistence(timeout: 10),
            "Training Readiness detail should appear"
        )

        tapBackButton()
        ensureActivityRoot()

        XCTAssertTrue(app.scrollToElementIfNeeded(AXID.activitySectionMuscleMap, maxSwipes: 8))
        XCTAssertTrue(
            app.scrollToHittableElementIfNeeded(AXID.activityMuscleMapDetailLink, maxSwipes: 10),
            "Muscle Map detail link should be reachable"
        )
        waitForElement(AXID.activityMuscleMapDetailLink, timeout: 5).auditTap()
        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.activityMuscleMapDetailScreen].firstMatch.waitForExistence(timeout: 10),
            "Muscle Map detail should open"
        )

        tapBackButton()
        ensureActivityRoot()

        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.activitySectionWeeklyStats, maxSwipes: 12))
        waitForElement(AXID.activitySectionWeeklyStats, timeout: 5).auditTap()
        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.activityWeeklyStatsDetailScreen].firstMatch.waitForExistence(timeout: 10),
            "Weekly Stats detail should appear"
        )

        tapBackButton()
        ensureActivityRoot()

        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.activitySectionVolume, maxSwipes: 12))
        waitForElement(AXID.activitySectionVolume, timeout: 5).auditTap()
        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.activityTrainingVolumeDetailScreen].firstMatch.waitForExistence(timeout: 10),
            "Training Volume detail should open"
        )

        let exerciseTypeRow = app.descendants(matching: .any)[AXID.activityTrainingVolumeRow("manual-strength")].firstMatch
        XCTAssertTrue(exerciseTypeRow.waitForExistence(timeout: 8), "Seeded manual strength exercise type row should exist")
    }

    func testVisualAuditWeeklyStatsDetailDirect() throws {
        ensureActivityRoot()
        let rootScroll = app.scrollViews[AXID.activityRootScroll].firstMatch
        XCTAssertTrue(rootScroll.waitForExistence(timeout: 8))
        let weekly = app.buttons[AXID.activitySectionWeeklyStats].firstMatch
        for _ in 0..<14 where !weekly.isHittable { rootScroll.swipeUp(velocity: .slow) }
        XCTAssertTrue(weekly.isHittable, "Weekly stats link should be visible")
        weekly.auditTap()
        let detail = app.descendants(matching: .any)[AXID.activityWeeklyStatsDetailScreen].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 10))

        // The destination exists before its asynchronous comparison finishes loading.
        let summary = app.descendants(matching: .any)[AXID.activityWeeklyStatsSummaryGrid].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 15), "Weekly stats summary should finish loading")
        for id in ["volume", "duration", "calories", "activeDays", "sessions"] {
            let value = app.staticTexts["activity-weekly-stat-value-\(id)"].firstMatch
            XCTAssertTrue(value.waitForExistence(timeout: 10), "Current \(id) should exist")
            XCTAssertFalse(value.label.isEmpty, "Current \(id) should have a value")
        }
        VisualAudit.capture("Weekly stats detail")

        let detailScroll = app.scrollViews[AXID.activityWeeklyStatsDetailScreen].firstMatch
        let window = app.windows.firstMatch
        XCTAssertTrue(detailScroll.waitForExistence(timeout: 5) && window.exists,
                      "Weekly stats should own its scroll viewport")

        func visibleContent() -> CGRect {
            let base = detailScroll.frame.intersection(window.frame)
            var top = base.minY
            var bottom = base.maxY
            let navigation = app.navigationBars.firstMatch
            if navigation.exists && !navigation.frame.isEmpty && navigation.frame.intersects(base)
                && navigation.frame.midY < base.midY {
                top = min(bottom, max(top, navigation.frame.maxY))
            }
            let tabBar = app.tabBars.firstMatch
            if tabBar.exists && !tabBar.frame.isEmpty && tabBar.frame.intersects(base)
                && tabBar.frame.midY > base.midY {
                bottom = max(top, min(bottom, tabBar.frame.minY))
            }
            return CGRect(x: base.minX, y: top + 2,
                          width: max(0, base.width), height: max(0, bottom - top - 4))
        }

        func revealWhole(_ target: XCUIElement, value: XCUIElement) {
            for _ in 0..<12 {
                let viewport = visibleContent()
                let targetFrame = target.frame
                let valueFrame = value.frame
                if viewport.width > 0 && viewport.height > 0 && !targetFrame.isEmpty && !valueFrame.isEmpty
                    && viewport.contains(targetFrame) && viewport.contains(valueFrame)
                    && target.isHittable && value.isHittable { return }
                guard viewport.height > 44, !targetFrame.isEmpty else { break }
                let displacement: CGFloat
                if targetFrame.minY < viewport.minY {
                    displacement = min(max(viewport.minY - targetFrame.minY + 12, 44), viewport.height * 0.35)
                } else if targetFrame.maxY > viewport.maxY {
                    displacement = -min(max(targetFrame.maxY - viewport.maxY + 12, 44), viewport.height * 0.35)
                } else {
                    break
                }
                let origin = detailScroll.frame.origin
                let start = detailScroll.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: viewport.midX - origin.x, dy: viewport.midY - origin.y))
                let end = detailScroll.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: viewport.midX - origin.x,
                                         dy: viewport.midY + displacement - origin.y))
                start.press(forDuration: 0.05, thenDragTo: end)
            }
            let viewport = visibleContent()
            XCTAssertTrue(viewport.width > 0 && viewport.height > 0 && !target.frame.isEmpty
                          && !value.frame.isEmpty && viewport.contains(target.frame)
                          && viewport.contains(value.frame) && target.isHittable && value.isHittable,
                          "The whole comparison item and its value should be visible and hittable")
        }

        let caption = app.staticTexts["activity-weeklystats-previous-period"].firstMatch
        XCTAssertTrue(caption.waitForExistence(timeout: 15), "Previous comparison should include its date range")
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let previousStart = try XCTUnwrap(calendar.date(byAdding: .day, value: -14, to: today))
        let previousEnd = try XCTUnwrap(calendar.date(byAdding: .day, value: -8, to: today))
        let supportedLocales = [Locale.current, Locale(identifier: "en_US"),
                                Locale(identifier: "ko_KR"), Locale(identifier: "ja_JP")]
        let expectedCaptions = supportedLocales.map { locale in
            let format = Date.FormatStyle(date: .abbreviated, time: .omitted).locale(locale)
            return "\(previousStart.formatted(format)) – \(previousEnd.formatted(format))"
        }
        XCTAssertTrue(expectedCaptions.contains(caption.label),
                      "The previous caption should show the real previous start and end dates")
        XCTAssertEqual(app.staticTexts.matching(identifier: "activity-weeklystats-previous-period").count, 1)
        revealWhole(caption, value: caption)
        VisualAudit.capture("A05 previous comparison date")

        for id in ["volume", "duration", "calories", "sessions"] {
            let row = app.descendants(matching: .any)["activity-weeklystats-previous-\(id)"].firstMatch
            let value = app.staticTexts["activity-weeklystats-previous-value-\(id)"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10), "Previous \(id) row should exist")
            XCTAssertTrue(value.waitForExistence(timeout: 10), "Previous \(id) value should exist")
            XCTAssertFalse(value.label.isEmpty, "Previous \(id) should have a value")
            revealWhole(row, value: value)
            VisualAudit.capture("A05 previous comparison \(id) row")
        }

        tapBackButton()
        XCTAssertTrue(detail.waitForNonExistence(timeout: 8), "Weekly stats detail should dismiss")
        ensureActivityRoot()
    }

    func testActivitySecondaryDetailRoutesOpenExpectedScreens() throws {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.activitySectionPR, maxSwipes: 12))
        waitForElement(AXID.activitySectionPR, timeout: 5).auditTap()
        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.activityPersonalRecordsDetailScreen].firstMatch.waitForExistence(timeout: 10),
            "Personal Records should open"
        )

        tapBackButton()
        ensureActivityRoot()

        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.activitySectionConsistency, maxSwipes: 12))
        waitForElement(AXID.activitySectionConsistency, timeout: 5).auditTap()
        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.activityConsistencyDetailScreen].firstMatch.waitForExistence(timeout: 10),
            "Consistency detail should open"
        )
    }

    func testActivityExerciseMixRouteOpensExpectedScreen() throws {
        try assertExerciseMixDetail(maxText: false)
    }

    func testActivityExerciseMixAtMaximumAccessibilityTextSize() throws {
        try assertExerciseMixDetail(maxText: true)
    }

    private func assertExerciseMixDetail(maxText: Bool) throws {
        var configuration = launchConfiguration
        configuration.additionalArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        if maxText {
            configuration.additionalArguments.append(contentsOf: [
                "--ui-test-style", "dark",
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
            ])
        }
        launchApp(with: configuration)
        openActivityDetail(sectionIdentifier: AXID.activitySectionExerciseMix,
                           destinationIdentifier: AXID.activityExerciseMixDetailScreen, maxSwipes: maxText ? 32 : 12)
        let scroll = app.scrollViews[AXID.activityExerciseMixDetailScreen].firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 10))

        func viewport() -> CGRect {
            let base = scroll.frame.intersection(app.windows.firstMatch.frame)
            var top = base.minY
            var bottom = base.maxY
            let navigation = app.navigationBars.firstMatch
            if navigation.exists && !navigation.frame.isEmpty && navigation.frame.intersects(base)
                && navigation.frame.midY < base.midY {
                top = min(bottom, max(top, navigation.frame.maxY))
            }
            let tabBar = app.tabBars.firstMatch
            if tabBar.exists && !tabBar.frame.isEmpty && tabBar.frame.intersects(base)
                && tabBar.frame.midY > base.midY {
                bottom = max(top, min(bottom, tabBar.frame.minY))
            }
            return CGRect(x: base.minX, y: top + 2, width: max(0, base.width),
                          height: max(0, bottom - top - 4))
        }

        func visible(_ id: String) -> XCUIElement {
            let matches = app.descendants(matching: .any).matching(identifier: id)
            XCTAssertTrue(matches.firstMatch.waitForExistence(timeout: 10), "Missing \(id)")
            let isDonut = id == "activity-exercise-mix-donut-chart"

            func target() -> XCUIElement {
                guard isDonut else { return matches.firstMatch }
                // Chart may expose both a larger semantic container and the 200pt plot.
                // Choose by intrinsic frame area, never by whether it already fits the viewport.
                return matches.allElementsBoundByIndex.filter { !$0.frame.isEmpty }.min {
                    $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height
                } ?? matches.firstMatch
            }

            for _ in 0..<24 {
                let element = target()
                let bounds = viewport()
                let frame = element.frame
                if !frame.isEmpty && bounds.contains(frame) { break }
                if isDonut && !frame.isEmpty && frame.maxY >= bounds.minY - bounds.height
                    && frame.minY <= bounds.maxY + bounds.height {
                    // Short bounded drags avoid oscillating past a plot near the viewport.
                    let delta = min(bounds.height * 0.3, max(-bounds.height * 0.3, bounds.midY - frame.midY))
                    if abs(delta) < 1 { break }
                    let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
                        .withOffset(CGVector(dx: bounds.midX - scroll.frame.minX,
                                             dy: bounds.midY - scroll.frame.minY))
                    start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: delta)))
                } else if element.exists && frame.midY < bounds.midY {
                    scroll.swipeDown(velocity: .slow)
                } else {
                    scroll.swipeUp(velocity: .slow)
                }
            }
            let element = target()
            XCTAssertFalse(element.frame.isEmpty, "Empty frame: \(id)")
            if isDonut {
                XCTAssertEqual(element.frame.height, 200, accuracy: 1, "Expected the actual 200pt chart plot")
            }
            XCTAssertTrue(viewport().contains(element.frame), "Not fully visible: \(id)")
            return element
        }

        let total = visible("activity-exercise-mix-total")
        let parsedTotal = Int(total.label.replacingOccurrences(of: ",", with: ""))
        XCTAssertNotNil(parsedTotal, "The total must be an actual formatted integer: \(total.label)")
        XCTAssertGreaterThan(parsedTotal ?? 0, 0, "The seeded route must contain workout records")
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let firstDay = try XCTUnwrap(calendar.date(byAdding: .day, value: -27, to: today))
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US")
        dateFormatter.calendar = calendar
        dateFormatter.timeZone = calendar.timeZone
        dateFormatter.setLocalizedDateFormatFromTemplate("MMMd")
        let dateRange = visible("activity-exercise-mix-date-range").label
        XCTAssertTrue(dateRange.contains(dateFormatter.string(from: firstDay)), dateRange)
        XCTAssertTrue(dateRange.contains(dateFormatter.string(from: today)), dateRange)
        var categoryTotal = 0
        for category in ["strength", "cardio", "other"] {
            let id = "activity-exercise-mix-category-count-\(category)"
            let candidate = app.descendants(matching: .any)[id].firstMatch
            if category == "other" && !candidate.exists { continue }
            let value = visible(id).label.replacingOccurrences(of: ",", with: "")
            let count = try XCTUnwrap(Int(value), "Invalid category value: \(value)")
            XCTAssertGreaterThanOrEqual(count, 0)
            categoryTotal += count
        }
        XCTAssertEqual(categoryTotal, parsedTotal, "Category counts must sum to the displayed total")
        VisualAudit.capture("A12 exercise mix summary \(maxText ? "MAX" : "normal")")
        _ = visible("activity-exercise-mix-weekly-heading")
        let week = visible("activity-exercise-mix-weekly-total")
        XCTAssertNotNil(Int(week.label.replacingOccurrences(of: ",", with: "")))
        VisualAudit.capture("A12 exercise mix weekly \(maxText ? "MAX" : "normal")")
        _ = visible("activity-exercise-mix-muscle-heading")
        let muscleSets = app.descendants(matching: .any)["activity-exercise-mix-muscle-sets"].firstMatch
        let muscleLeaf = visible(muscleSets.exists ? "activity-exercise-mix-muscle-sets" : "activity-exercise-mix-muscle-empty")
        XCTAssertFalse(muscleLeaf.label.isEmpty)
        VisualAudit.capture("A12 exercise mix muscles \(maxText ? "MAX" : "normal")")
        _ = visible("activity-exercise-mix-cardio-heading")
        let cardioCount = app.descendants(matching: .any)["activity-exercise-mix-cardio-count"].firstMatch
        let cardioLeaf = visible(cardioCount.exists ? "activity-exercise-mix-cardio-count" : "activity-exercise-mix-cardio-empty")
        XCTAssertFalse(cardioLeaf.label.isEmpty)
        VisualAudit.capture("A12 exercise mix cardio \(maxText ? "MAX" : "normal")")

        // The chart draws the first eight entries of the eager full-frequency list.
        // Derive expected names and counts from the real list, not fixture constants.
        let namePrefix = "activity-exercise-mix-frequency-name-"
        let countPrefix = "activity-exercise-mix-frequency-count-"
        let names = app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH %@", namePrefix))
            .allElementsBoundByIndex.sorted { $0.frame.minY < $1.frame.minY }
        XCTAssertGreaterThanOrEqual(names.count, 2, "Two real chart sectors are required")
        var plotted: [(key: String, name: String, count: Int, countLabel: String)] = []
        for name in names.prefix(8) {
            let key = String(name.identifier.dropFirst(namePrefix.count))
            XCTAssertFalse(key.isEmpty)
            let countElement = app.staticTexts[countPrefix + key].firstMatch
            XCTAssertTrue(countElement.waitForExistence(timeout: 10), "Missing count for \(key)")
            let text = countElement.label
            XCTAssertTrue(text.hasSuffix("x"), text)
            let count = try XCTUnwrap(Int(String(text.dropLast()).replacingOccurrences(of: ",", with: "")))
            XCTAssertGreaterThan(count, 0)
            plotted.append((key, name.label, count, text))
        }
        let first = try XCTUnwrap(plotted.first, "Missing first plotted frequency")
        let second = try XCTUnwrap(plotted.dropFirst().first, "Missing second plotted frequency")
        let plottedTotal = plotted.reduce(0) { $0 + $1.count }
        var allFrequencyTotal = 0
        for name in names {
            let key = String(name.identifier.dropFirst(namePrefix.count))
            let count = app.staticTexts[countPrefix + key].firstMatch
            XCTAssertTrue(count.waitForExistence(timeout: 10))
            let text = count.label
            XCTAssertTrue(text.hasSuffix("x"), text)
            allFrequencyTotal += try XCTUnwrap(Int(String(text.dropLast()).replacingOccurrences(of: ",", with: "")))
        }
        XCTAssertGreaterThan(plottedTotal, 0)
        XCTAssertNotEqual(first.key, second.key)

        var preceding = 0
        for (index, row) in plotted.prefix(2).enumerated() {
            let chart = visible("activity-exercise-mix-donut-chart")
            if index == 0 { VisualAudit.capture("A12 exercise mix full donut \(maxText ? "MAX" : "normal")") }
            let angle = 2 * Double.pi * (Double(preceding) + Double(row.count) / 2) / Double(plottedTotal)
            let radius = 0.8 * min(chart.frame.width, chart.frame.height) / 2
            let plotFrame = chart.frame
            let window = app.windows.firstMatch
            let windowFrame = window.frame
            let point = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
                dx: plotFrame.midX + radius * CGFloat(sin(angle)) - windowFrame.minX,
                dy: plotFrame.midY - radius * CGFloat(cos(angle)) - windowFrame.minY
            ))
            point.press(forDuration: 1)
            let selectedName = app.staticTexts["activity-exercise-mix-selected-name-\(row.key)"].firstMatch
            XCTAssertTrue(selectedName.waitForExistence(timeout: 10), "Expected selected sector \(row.key)")
            XCTAssertEqual(visible(selectedName.identifier).label, row.name)
            let selectedCount = visible("activity-exercise-mix-selected-count-\(row.key)")
            XCTAssertEqual(selectedCount.label, row.countLabel)
            VisualAudit.capture(index == 1 ? "A12 exercise mix selected donut \(maxText ? "MAX" : "normal")" : "A12 exercise mix first selected donut \(maxText ? "MAX" : "normal")")
            preceding += row.count
        }
        for row in plotted.prefix(2) {
            XCTAssertEqual(visible(namePrefix + row.key).label, row.name)
            XCTAssertEqual(visible(countPrefix + row.key).label, row.countLabel)
        }
        VisualAudit.capture("A12 exercise mix frequency \(maxText ? "MAX" : "normal")")
        _ = visible("activity-exercise-mix-clear-selection")
        let clear = app.buttons["activity-exercise-mix-clear-selection"].firstMatch
        XCTAssertTrue(clear.isHittable, "Clear selection must be usable")
        clear.tap()
        XCTAssertTrue(clear.waitForNonExistence(timeout: 10), "Clear should disappear after use")
        let selected = app.staticTexts.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "activity-exercise-mix-selected-name-"
        )).firstMatch
        XCTAssertTrue(selected.waitForNonExistence(timeout: 10), "Clearing must remove the selected exercise")
        let donutTotal = visible("activity-exercise-mix-donut-total")
        XCTAssertEqual(Int(donutTotal.label.replacingOccurrences(of: ",", with: "")), allFrequencyTotal,
                       "Clearing must restore the actual total for all exercises")
        VisualAudit.capture("A12 exercise mix cleared selection \(maxText ? "MAX" : "normal")")
        tapBackButton()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.activityRootScroll].firstMatch.waitForExistence(timeout: 10),
                      "Back should return to Activity")
        XCTAssertTrue(calendar.isDateInToday(today), "The date range assertions require one local day")
    }

    func testActivityRiskAndReportRoutesOpen() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments.append("--ui-design-map-activity-routes")
        launchApp(with: configuration)
        let activityScroll = app.scrollViews[AXID.activityRootScroll].firstMatch
        let riskLink = app.descendants(matching: .any)["activity-injuryrisk-detail-link"].firstMatch
        XCTAssertTrue(activityScroll.waitForExistence(timeout: 5))
        for _ in 0..<24 where !riskLink.isHittable { activityScroll.swipeUp(velocity: .slow) }
        XCTAssertTrue(riskLink.isHittable)
        waitForElement("activity-injuryrisk-detail-link", timeout: 5).auditTap()
        XCTAssertTrue(app.descendants(matching: .any)["activity-injury-risk-detail-screen"].firstMatch
            .waitForExistence(timeout: 10))

        // This score and two factors are the existing DEBUG route fixture, not production risk inputs.
        let score = app.staticTexts["activity-injury-risk-score"].firstMatch
        XCTAssertTrue(score.waitForExistence(timeout: 10))
        XCTAssertEqual(score.label, "42")
        let rows = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "activity-injury-risk-factor-"
        ))
        XCTAssertEqual(rows.count, 2, "The route fixture supplies exactly two risk factors")
        for (type, value) in [("muscleFatigue", "+24"), ("sleepDeficit", "+18")] {
            XCTAssertTrue(app.descendants(matching: .any)["activity-injury-risk-factor-\(type)"]
                .firstMatch.waitForExistence(timeout: 5))
            let contribution = app.staticTexts["activity-injury-risk-contribution-\(type)"].firstMatch
            XCTAssertEqual(contribution.label, value)
        }
        XCTAssertTrue(app.descendants(matching: .any)["activity-injury-risk-recommendations"]
            .firstMatch.waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "Injury Risk loaded DEBUG route assessment")
        VisualAudit.capture("Injury Risk loaded DEBUG route assessment")

        tapBackButton()
        ensureActivityRoot()

        let reportLink = app.descendants(matching: .any)["activity-weeklyreport-detail-link"].firstMatch
        for _ in 0..<24 where !reportLink.isHittable { activityScroll.swipeUp(velocity: .slow) }
        XCTAssertTrue(reportLink.isHittable)
        waitForElement("activity-weeklyreport-detail-link", timeout: 5).auditTap()
        let report = app.descendants(matching: .any)["activity-weekly-report-detail-screen"].firstMatch
        XCTAssertTrue(report.waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["activity-weekly-report-volume"].firstMatch.label, "2.4k")
        XCTAssertEqual(app.staticTexts["activity-weekly-report-sessions"].firstMatch.label, "3")
        XCTAssertEqual(app.staticTexts["activity-weekly-report-active-days"].firstMatch.label, "3")
        XCTAssertEqual(app.staticTexts["activity-weekly-report-duration"].firstMatch.label, "5400 min")
        XCTAssertEqual(app.staticTexts["activity-weekly-report-intensity"].firstMatch.label, "72%")
        XCTAssertEqual(app.staticTexts["activity-weekly-report-change"].firstMatch.label, "+12%")
        XCTAssertFalse(app.staticTexts["activity-weekly-report-date"].firstMatch.label.isEmpty)
        addScreenshotAttachment(named: "Activity Weekly Report A09 loaded hero")
        VisualAudit.capture("Activity Weekly Report A09 loaded hero")

        let summary = app.staticTexts["activity-weekly-report-summary"].firstMatch
        let highlight = app.staticTexts["activity-weekly-report-highlight"].firstMatch
        XCTAssertTrue(summary.exists)
        XCTAssertFalse(summary.label.isEmpty)
        XCTAssertTrue(highlight.exists)
        XCTAssertFalse(highlight.label.isEmpty)
        let muscleValues = app.staticTexts.matching(identifier: "activity-weekly-report-muscle-volume")
        XCTAssertEqual(muscleValues.count, 2)
        XCTAssertEqual(Set((0..<muscleValues.count).map { muscleValues.element(boundBy: $0).label }),
                       Set(["1.1k", "1.3k"]))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("activity-weekly-report-muscle-volume", maxSwipes: 8))
        addScreenshotAttachment(named: "Activity Weekly Report A09 highlights and muscle breakdown")
        VisualAudit.capture("Activity Weekly Report A09 highlights and muscle breakdown")
        tapBackButton()
        ensureActivityRoot()
    }

    func testWeeklyReportAtMaximumAccessibilityTextSize() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments.append(contentsOf: [
            "--ui-design-map-activity-routes",
            "--ui-test-style", "dark",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ])
        launchApp(with: configuration)

        let window = app.windows.firstMatch
        let activityScroll = app.scrollViews[AXID.activityRootScroll].firstMatch
        let reportLink = app.buttons["activity-weeklyreport-detail-link"].firstMatch
        XCTAssertTrue(activityScroll.waitForExistence(timeout: 5))
        for _ in 0..<32 {
            let viewport = activityScroll.frame.intersection(window.frame)
            if reportLink.exists && reportLink.isHittable && viewport.contains(reportLink.frame) { break }
            if reportLink.exists && reportLink.frame.midY < viewport.midY {
                activityScroll.swipeDown(velocity: .slow)
            } else {
                activityScroll.swipeUp(velocity: .slow)
            }
        }
        XCTAssertTrue(reportLink.exists && reportLink.isHittable,
                      "The report link should be reachable in the AX Activity root")
        reportLink.auditTap()

        let reportScroll = app.scrollViews["activity-weekly-report-detail-screen"].firstMatch
        XCTAssertTrue(reportScroll.waitForExistence(timeout: 10))

        func revealInReport(_ element: XCUIElement, name: String) {
            for _ in 0..<12 {
                let viewport = reportScroll.frame.intersection(window.frame)
                if element.exists && element.isHittable && viewport.contains(element.frame) { return }
                if element.exists && element.frame.midY < viewport.midY {
                    reportScroll.swipeDown(velocity: .slow)
                } else {
                    reportScroll.swipeUp(velocity: .slow)
                }
            }
            let viewport = reportScroll.frame.intersection(window.frame)
            XCTAssertTrue(element.exists && element.isHittable && viewport.contains(element.frame),
                          "\(name) should fit within the A09 report scroll viewport")
        }

        // These exact numbers are the existing DEBUG report fixture, not personal workouts.
        let volume = app.staticTexts["activity-weekly-report-volume"].firstMatch
        let sessions = app.staticTexts["activity-weekly-report-sessions"].firstMatch
        let activeDays = app.staticTexts["activity-weekly-report-active-days"].firstMatch
        let duration = app.staticTexts["activity-weekly-report-duration"].firstMatch
        let intensity = app.staticTexts["activity-weekly-report-intensity"].firstMatch
        let change = app.staticTexts["activity-weekly-report-change"].firstMatch
        XCTAssertTrue(volume.waitForExistence(timeout: 10))
        XCTAssertEqual(volume.label, "2.4k")
        XCTAssertEqual(sessions.label, "3")
        XCTAssertEqual(activeDays.label, "3")
        XCTAssertEqual(duration.label, "5400 min")
        XCTAssertEqual(intensity.label, "72%")
        XCTAssertEqual(change.label, "+12%")
        XCTAssertFalse(app.staticTexts["activity-weekly-report-date"].firstMatch.label.isEmpty)
        revealInReport(volume, name: "Report volume")
        addScreenshotAttachment(named: "A09 dark maximum AX report hero")
        VisualAudit.capture("A09 dark maximum AX report hero")
        revealInReport(duration, name: "Report duration in minutes")
        addScreenshotAttachment(named: "A09 dark maximum AX hero duration")
        VisualAudit.capture("A09 dark maximum AX hero duration")

        let summary = app.staticTexts["activity-weekly-report-summary"].firstMatch
        let highlight = app.staticTexts["activity-weekly-report-highlight"].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertTrue(highlight.waitForExistence(timeout: 5))
        XCTAssertFalse(summary.label.isEmpty)
        XCTAssertFalse(highlight.label.isEmpty)
        revealInReport(summary, name: "Report summary")
        addScreenshotAttachment(named: "A09 dark maximum AX summary")
        VisualAudit.capture("A09 dark maximum AX summary")
        revealInReport(highlight, name: "Report highlight")
        addScreenshotAttachment(named: "A09 dark maximum AX highlight")
        VisualAudit.capture("A09 dark maximum AX highlight")

        let muscles = app.staticTexts.matching(identifier: "activity-weekly-report-muscle-volume")
        XCTAssertEqual(muscles.count, 2)
        XCTAssertEqual(muscles.element(boundBy: 0).label, "1.1k")
        XCTAssertEqual(muscles.element(boundBy: 1).label, "1.3k")
        revealInReport(muscles.element(boundBy: 1), name: "Second muscle volume")
        addScreenshotAttachment(named: "A09 dark maximum AX relative muscle bars")
        VisualAudit.capture("A09 dark maximum AX relative muscle bars")

        tapBackButton()
        ensureActivityRoot()
    }

    func testInjuryRiskAtMaximumAccessibilityTextSize() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments.append(contentsOf: [
            "--ui-design-map-activity-routes",
            "--ui-test-style", "dark",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ])
        launchApp(with: configuration)

        let activityScroll = app.scrollViews[AXID.activityRootScroll].firstMatch
        let riskLink = app.descendants(matching: .any)["activity-injuryrisk-detail-link"].firstMatch
        XCTAssertTrue(activityScroll.waitForExistence(timeout: 5))
        for _ in 0..<24 where !riskLink.isHittable { activityScroll.swipeUp(velocity: .slow) }
        XCTAssertTrue(riskLink.isHittable)
        riskLink.auditTap()

        let riskScroll = app.scrollViews["activity-injury-risk-detail-screen"].firstMatch
        XCTAssertTrue(riskScroll.waitForExistence(timeout: 10))
        let window = app.windows.firstMatch
        XCTAssertTrue(window.exists)

        func revealInRiskScroll(_ element: XCUIElement, name: String) {
            for _ in 0..<10 {
                let viewport = riskScroll.frame.intersection(window.frame)
                if element.exists && element.isHittable && viewport.contains(element.frame) { return }
                if element.exists && element.frame.midY < viewport.midY {
                    riskScroll.swipeDown(velocity: .slow)
                } else {
                    riskScroll.swipeUp(velocity: .slow)
                }
            }
            let viewport = riskScroll.frame.intersection(window.frame)
            XCTAssertTrue(element.exists && element.isHittable && viewport.contains(element.frame),
                          "\(name) should fit within the Injury Risk detail scroll viewport")
        }

        // These values belong only to the existing DEBUG route assessment.
        let score = app.staticTexts["activity-injury-risk-score"].firstMatch
        XCTAssertTrue(score.waitForExistence(timeout: 10))
        XCTAssertEqual(score.label, "42")
        revealInRiskScroll(score, name: "Risk score")
        XCTAssertTrue(app.descendants(matching: .any)["activity-injury-risk-level"].firstMatch.exists)
        addScreenshotAttachment(named: "Injury Risk A08 dark maximum AX hero")
        VisualAudit.capture("Injury Risk A08 dark maximum AX hero")

        let factors = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "activity-injury-risk-factor-"
        ))
        XCTAssertEqual(factors.count, 2)
        for (type, value) in [("muscleFatigue", "+24"), ("sleepDeficit", "+18")] {
            let row = app.descendants(matching: .any)["activity-injury-risk-factor-\(type)"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            revealInRiskScroll(row, name: "\(type) factor")
            XCTAssertEqual(app.staticTexts["activity-injury-risk-contribution-\(type)"].firstMatch.label, value)
        }
        addScreenshotAttachment(named: "Injury Risk A08 dark maximum AX factors")
        VisualAudit.capture("Injury Risk A08 dark maximum AX factors")

        let recommendations = app.descendants(matching: .any)["activity-injury-risk-recommendations"].firstMatch
        XCTAssertTrue(recommendations.waitForExistence(timeout: 5))
        let lastRecommendation = app.staticTexts["activity-injury-risk-recommendation-2"].firstMatch
        XCTAssertTrue(lastRecommendation.waitForExistence(timeout: 5))
        revealInRiskScroll(lastRecommendation, name: "Last recommendation")
        XCTAssertFalse(lastRecommendation.label.isEmpty)
        addScreenshotAttachment(named: "Injury Risk A08 dark maximum AX last recommendation")
        VisualAudit.capture("Injury Risk A08 dark maximum AX last recommendation")

        tapBackButton()
        ensureActivityRoot()
    }

    func testVisualAuditPersonalRecordsExplanation() throws {
        try verifyPersonalRecordsExplanation(maxText: false)
    }

    func testPersonalRecordsExplanationAtMaximumAccessibilityTextSize() throws {
        try verifyPersonalRecordsExplanation(maxText: true)
    }

    private func verifyPersonalRecordsExplanation(maxText: Bool) throws {
        var configuration = launchConfiguration
        configuration.additionalArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if maxText {
            configuration.additionalArguments += [
                "--ui-test-style", "dark",
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
            ]
        }
        launchApp(with: configuration)
        openActivityInfo(button: "activity-pr-info", sheet: "activity-personal-records-info-sheet")
        // openActivityInfo keeps the original, pre-scroll canonical capture.
        let sheet = app.scrollViews["activity-personal-records-info-sheet"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        let window = app.windows.firstMatch
        let grabbers = app.buttons.matching(NSPredicate(
            format: "label IN %@", ["Sheet Grabber", "Sheet grabber", "시트 손잡이"]
        ))
        XCTAssertEqual(grabbers.count, 1)
        let grabber = grabbers.element(boundBy: 0)
        XCTAssertTrue(grabber.exists && grabber.isHittable)
        XCTAssertTrue(window.frame.contains(grabber.frame) && sheet.frame.intersects(grabber.frame))
        XCTAssertLessThanOrEqual(abs(grabber.frame.midY - sheet.frame.minY), grabber.frame.height)
        // Preserve the initial detent capture, then expand with the real native control.
        // Short content drags can resize a medium sheet instead of scrolling its text.
        let detentLabel = maxText ? "dark MAX" : "normal"
        let initialValue = grabber.value as? String
        VisualAudit.capture("A17 Personal Records \(detentLabel) initial detent")
        if initialValue != "Expanded" {
            let start = grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(
                CGVector(dx: 0, dy: -window.frame.height * 0.35)
            ))
            XCTAssertEqual(grabber.value as? String, "Expanded",
                           "The native grabber must report the large detent after the upward drag")
        }
        XCTAssertEqual(grabber.value as? String, "Expanded",
                       "Read the remaining explanation from the native large detent")
        VisualAudit.capture("A17 Personal Records \(detentLabel) expanded sheet")

        var oversizedTextIndex = 0
        func reveal(_ expected: String) {
            let item = sheet.staticTexts.matching(NSPredicate(format: "label == %@", expected)).firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 10), "Missing exact text: \(expected)")
            XCTAssertEqual(item.label, expected, "Text must be complete: \(expected)")
            XCTAssertFalse(item.frame.isEmpty)
            func viewport() -> CGRect { sheet.frame.intersection(window.frame) }
            func horizontallyContained() -> Bool {
                let visible = viewport()
                return item.frame.minX >= visible.minX && item.frame.maxX <= visible.maxX
            }
            func drag(_ direction: CGFloat) {
                let visible = viewport()
                let origin = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
                    dx: visible.midX - window.frame.minX, dy: visible.midY - window.frame.minY
                ))
                origin.press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(
                    dx: 0, dy: direction * visible.height * 0.18
                )))
            }
            XCTAssertTrue(horizontallyContained(), "Text overflows sheet width: \(expected)")
            if item.frame.height <= viewport().height {
                for _ in 0..<30 where !viewport().contains(item.frame) {
                    drag(item.frame.midY < viewport().midY ? 1 : -1)
                }
                XCTAssertTrue(viewport().contains(item.frame), "Short text must fit fully: \(expected)")
                return
            }
            // An oversized AX Text cannot fit vertically in a single viewport. Observe
            // its top and bottom, with overlapping content intervals between captures.
            for _ in 0..<30 where !(item.frame.minY >= viewport().minY && item.frame.minY < viewport().maxY) {
                drag(item.frame.minY < viewport().minY ? 1 : -1)
            }
            XCTAssertTrue(item.frame.minY >= viewport().minY && item.frame.minY < viewport().maxY,
                          "Tall text top must be visible: \(expected)")
            XCTAssertTrue(horizontallyContained())
            oversizedTextIndex += 1
            VisualAudit.capture("A17 Personal Records tall text \(oversizedTextIndex) top \(maxText ? "MAX" : "normal")")
            var reachedBottom = item.frame.maxY <= viewport().maxY
            for _ in 0..<30 where !reachedBottom {
                let before = item.frame.intersection(viewport())
                let beforeEnd = before.maxY - item.frame.minY
                drag(-1)
                let after = item.frame.intersection(viewport())
                let afterStart = after.minY - item.frame.minY
                let afterEnd = after.maxY - item.frame.minY
                XCTAssertFalse(after.isEmpty, "Tall text interval disappeared")
                XCTAssertTrue(horizontallyContained(), "Tall text overflows sheet width")
                XCTAssertLessThanOrEqual(afterStart, beforeEnd + 1,
                                         "Tall text intervals must overlap")
                XCTAssertGreaterThan(afterEnd, beforeEnd + 1,
                                     "Tall text scroll must make visible progress")
                reachedBottom = item.frame.maxY <= viewport().maxY && !after.isEmpty
            }
            XCTAssertTrue(reachedBottom, "Tall text bottom must be visible: \(expected)")
            VisualAudit.capture("A17 Personal Records tall text \(oversizedTextIndex) bottom \(maxText ? "MAX" : "normal")")
        }

        reveal("Personal Records (PR)")
        XCTAssertFalse(sheet.staticTexts["Personal Records"].exists, "Repeated subtitle should be gone")
        let sections: [(String, [String])] = [
            ("Overview", [
                "Tracks your personal bests by analyzing both strength and cardio records. View your progress on one screen and use it to adjust your training direction."
            ]),
            ("How It's Measured", [
                "Strength records include weight records, estimated 1RM, rep-max records, and session volume.",
                "Abnormal values are automatically excluded (e.g., 0 or out-of-range values)"
            ]),
            ("HealthKit Integration", [
                "Displays heart rate, steps, weather, and indoor/outdoor info when available",
                "Cards are hidden with a notice when permissions are missing or data is unavailable"
            ]),
            ("NEW Badge", [
                "Shown on records updated within the last 7 days",
                "Visually track your consistent progress"
            ]),
            ("Tips", [
                "Review weight trends for strength and pace/distance trends for cardio",
                "Consistent repetition beats aggressive intensity for long-term gains"
            ])
        ]
        for (heading, texts) in sections {
            reveal(heading)
            for text in texts { reveal(text) }
            VisualAudit.capture("A17 Personal Records \(heading) \(maxText ? "MAX" : "normal")")
        }

        if !maxText {
            // Read the native sheet's two detents separately rather than relying
            // on a long fling to skip the medium stop after content scrolling.
            XCTAssertEqual(grabber.value as? String, "Expanded")
            let collapseStart = grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            collapseStart.press(forDuration: 0.1, thenDragTo: collapseStart.withOffset(CGVector(
                dx: 0, dy: window.frame.height * 0.4
            )), withVelocity: XCUIGestureVelocity(rawValue: 400), thenHoldForDuration: 0)
            let collapsed = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "value == %@", "Half screen"), object: grabber
            )
            XCTAssertEqual(XCTWaiter.wait(for: [collapsed], timeout: 5), .completed,
                           "Native sheet should collapse to its medium detent")
            VisualAudit.capture("A17 Personal Records normal collapsed sheet")
        }
        XCTAssertTrue(grabber.exists && grabber.isHittable)
        XCTAssertTrue(window.frame.contains(grabber.frame) && sheet.frame.intersects(grabber.frame))
        XCTAssertLessThanOrEqual(abs(grabber.frame.midY - sheet.frame.minY), grabber.frame.height)
        let endY = window.frame.maxY - 40
        XCTAssertGreaterThan(endY - grabber.frame.midY, window.frame.height * 0.3)
        let start = grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: grabber.frame.midX - window.frame.minX, dy: endY - window.frame.minY
        ))
        start.press(forDuration: 0.1, thenDragTo: end,
                    withVelocity: XCUIGestureVelocity(rawValue: 1_000), thenHoldForDuration: 0)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 10), "Native sheet should dismiss")
        XCTAssertTrue(app.scrollViews[AXID.activityRootScroll].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["activity-pr-info"].firstMatch.waitForExistence(timeout: 5),
                      "Dismissal should return to Activity personal records")
        VisualAudit.capture("A17 Personal Records dismissed \(maxText ? "MAX" : "normal")")
    }

    func testVisualAuditConsistencyExplanation() throws {
        try verifyConsistencyExplanation(maxText: false)
    }

    func testConsistencyExplanationAtMaximumAccessibilityTextSize() throws {
        try verifyConsistencyExplanation(maxText: true)
    }

    private func verifyConsistencyExplanation(maxText: Bool) throws {
        var configuration = launchConfiguration
        configuration.additionalArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if maxText {
            configuration.additionalArguments += [
                "--ui-test-style", "dark",
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
            ]
        }
        launchApp(with: configuration)
        // At MAX text the root content exceeds 20,000 points; the original
        // 30 swipes leave this real entry below the viewport.
        openActivityInfo(button: "activity-consistency-info", sheet: "activity-consistency-info-sheet",
                         maxSwipes: maxText ? 40 : 30)
        // openActivityInfo preserves the original, pre-scroll canonical capture.
        let sheet = app.scrollViews["activity-consistency-info-sheet"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        let window = app.windows.firstMatch
        let grabbers = app.buttons.matching(NSPredicate(
            format: "label IN %@", ["Sheet Grabber", "Sheet grabber", "시트 손잡이"]
        ))
        XCTAssertEqual(grabbers.count, 1)
        let grabber = grabbers.element(boundBy: 0)
        XCTAssertTrue(grabber.exists && grabber.isHittable)
        XCTAssertTrue(window.frame.contains(grabber.frame) && sheet.frame.intersects(grabber.frame))
        XCTAssertLessThanOrEqual(abs(grabber.frame.midY - sheet.frame.minY), grabber.frame.height)
        // Preserve the initial detent capture, then expand with the real native control.
        // Short content drags can resize a medium sheet instead of scrolling its text.
        let detentLabel = maxText ? "dark MAX" : "normal"
        let initialValue = grabber.value as? String
        VisualAudit.capture("A18 consistency info \(detentLabel) initial detent")
        if initialValue != "Expanded" {
            let start = grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(
                CGVector(dx: 0, dy: -window.frame.height * 0.35)
            ))
            XCTAssertEqual(grabber.value as? String, "Expanded",
                           "The native grabber must report the large detent after the upward drag")
        }
        XCTAssertEqual(grabber.value as? String, "Expanded",
                       "Read the remaining explanation from the native large detent")
        VisualAudit.capture("A18 consistency info \(detentLabel) expanded sheet")

        var oversizedTextIndex = 0
        func reveal(_ expected: String) {
            let item = sheet.staticTexts.matching(NSPredicate(format: "label == %@", expected)).firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 10), "Missing exact text: \(expected)")
            XCTAssertEqual(item.label, expected, "Text must be complete: \(expected)")
            XCTAssertFalse(item.frame.isEmpty)
            func viewport() -> CGRect { sheet.frame.intersection(window.frame) }
            func horizontallyContained() -> Bool {
                let visible = viewport()
                return item.frame.minX >= visible.minX && item.frame.maxX <= visible.maxX
            }
            func drag(_ direction: CGFloat) {
                let visible = viewport()
                let origin = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
                    dx: visible.midX - window.frame.minX, dy: visible.midY - window.frame.minY
                ))
                origin.press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(
                    dx: 0, dy: direction * visible.height * 0.18
                )))
            }
            XCTAssertTrue(horizontallyContained(), "Text overflows sheet width: \(expected)")
            if item.frame.height <= viewport().height {
                for _ in 0..<30 where !viewport().contains(item.frame) {
                    drag(item.frame.midY < viewport().midY ? 1 : -1)
                }
                XCTAssertTrue(viewport().contains(item.frame), "Short text must fit fully: \(expected)")
                return
            }
            // An oversized AX Text cannot fit vertically in a single viewport. Observe
            // its top and bottom, with overlapping content intervals between captures.
            for _ in 0..<30 where !(item.frame.minY >= viewport().minY && item.frame.minY < viewport().maxY) {
                drag(item.frame.minY < viewport().minY ? 1 : -1)
            }
            XCTAssertTrue(item.frame.minY >= viewport().minY && item.frame.minY < viewport().maxY,
                          "Tall text top must be visible: \(expected)")
            XCTAssertTrue(horizontallyContained())
            oversizedTextIndex += 1
            VisualAudit.capture("A18 consistency info tall text \(oversizedTextIndex) top \(maxText ? "MAX" : "normal")")
            var reachedBottom = item.frame.maxY <= viewport().maxY
            for _ in 0..<30 where !reachedBottom {
                let before = item.frame.intersection(viewport())
                let beforeEnd = before.maxY - item.frame.minY
                drag(-1)
                let after = item.frame.intersection(viewport())
                let afterStart = after.minY - item.frame.minY
                let afterEnd = after.maxY - item.frame.minY
                XCTAssertFalse(after.isEmpty, "Tall text interval disappeared")
                XCTAssertTrue(horizontallyContained(), "Tall text overflows sheet width")
                XCTAssertLessThanOrEqual(afterStart, beforeEnd + 1,
                                         "Tall text intervals must overlap")
                XCTAssertGreaterThan(afterEnd, beforeEnd + 1,
                                     "Tall text scroll must make visible progress")
                reachedBottom = item.frame.maxY <= viewport().maxY && !after.isEmpty
            }
            XCTAssertTrue(reachedBottom, "Tall text bottom must be visible: \(expected)")
            VisualAudit.capture("A18 consistency info tall text \(oversizedTextIndex) bottom \(maxText ? "MAX" : "normal")")
        }

        reveal("Workout Consistency")
        XCTAssertEqual(sheet.staticTexts.matching(NSPredicate(
            format: "label == %@", "Workout Consistency"
        )).count, 1, "The duplicated title must be removed")
        let sections: [(String, [String])] = [
            ("Overview", [
                "Tracks how consistently you work out. Check your consistency through workout streaks and monthly progress."
            ]),
            ("Current Streak", [
                "A day counts when at least one workout lasts 20 minutes or more.",
            ]),
            ("Best Streak", [
                "Automatically updated when the current streak exceeds the record"
            ]),
            ("Monthly Progress", [
                "Compare this month's qualifying workout days against your goal",
                "Default goal: 16 workout days per month (about 4 per week)",
            ]),
            ("Tips", [
                "Rest days are essential for recovery — you don't need to train every day"
            ])
        ]
        for (heading, texts) in sections {
            reveal(heading)
            for text in texts { reveal(text) }
            VisualAudit.capture("A18 consistency info \(heading) \(maxText ? "MAX" : "normal")")
        }

        if !maxText {
            // Read the native sheet's two detents separately rather than relying
            // on a long fling to skip the medium stop after content scrolling.
            XCTAssertEqual(grabber.value as? String, "Expanded")
            let collapseStart = grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            collapseStart.press(forDuration: 0.1, thenDragTo: collapseStart.withOffset(CGVector(
                dx: 0, dy: window.frame.height * 0.4
            )), withVelocity: XCUIGestureVelocity(rawValue: 400), thenHoldForDuration: 0)
            let collapsed = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "value == %@", "Half screen"), object: grabber
            )
            XCTAssertEqual(XCTWaiter.wait(for: [collapsed], timeout: 5), .completed,
                           "Native sheet should collapse to its medium detent")
            VisualAudit.capture("A18 consistency info normal collapsed sheet")
        }
        XCTAssertTrue(grabber.exists && grabber.isHittable)
        XCTAssertTrue(window.frame.contains(grabber.frame) && sheet.frame.intersects(grabber.frame))
        XCTAssertLessThanOrEqual(abs(grabber.frame.midY - sheet.frame.minY), grabber.frame.height)
        let endY = window.frame.maxY - 40
        XCTAssertGreaterThan(endY - grabber.frame.midY, window.frame.height * 0.3)
        let start = grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: grabber.frame.midX - window.frame.minX, dy: endY - window.frame.minY
        ))
        start.press(forDuration: 0.1, thenDragTo: end,
                    withVelocity: XCUIGestureVelocity(rawValue: 1_000), thenHoldForDuration: 0)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 10), "Native sheet should dismiss")
        XCTAssertTrue(app.scrollViews[AXID.activityRootScroll].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["activity-consistency-info"].firstMatch.waitForExistence(timeout: 5),
                      "Dismissal should return to Activity")
        VisualAudit.capture("A18 consistency info dismissed \(maxText ? "MAX" : "normal")")
    }

    func testVisualAuditExerciseMixExplanation() throws {
        try verifyExerciseMixExplanation(maxText: false)
    }

    func testExerciseMixExplanationAtMaximumAccessibilityTextSize() throws {
        try verifyExerciseMixExplanation(maxText: true)
    }

    private func verifyExerciseMixExplanation(maxText: Bool) throws {
        var configuration = launchConfiguration
        configuration.additionalArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if maxText {
            configuration.additionalArguments += [
                "--ui-test-style", "dark",
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
            ]
        }
        launchApp(with: configuration)
        openActivityInfo(button: "activity-exercise-mix-info", sheet: "activity-exercise-mix-info-sheet",
                         maxSwipes: maxText ? 40 : 30)
        // openActivityInfo preserves the original, pre-scroll canonical capture.
        let sheet = app.scrollViews["activity-exercise-mix-info-sheet"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        let window = app.windows.firstMatch
        let grabbers = app.buttons.matching(NSPredicate(
            format: "label IN %@", ["Sheet Grabber", "Sheet grabber", "시트 손잡이"]
        ))
        XCTAssertEqual(grabbers.count, 1)
        let grabber = grabbers.element(boundBy: 0)
        XCTAssertTrue(grabber.exists && grabber.isHittable)
        XCTAssertTrue(window.frame.contains(grabber.frame) && sheet.frame.intersects(grabber.frame))
        XCTAssertLessThanOrEqual(abs(grabber.frame.midY - sheet.frame.minY), grabber.frame.height)
        // Preserve the initial detent capture, then expand with the real native control.
        // Short content drags can resize a medium sheet instead of scrolling its text.
        let detentLabel = maxText ? "dark MAX" : "normal"
        let initialValue = grabber.value as? String
        VisualAudit.capture("A19 exercise mix info \(detentLabel) initial detent")
        if initialValue != "Expanded" {
            let start = grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(
                CGVector(dx: 0, dy: -window.frame.height * 0.35)
            ))
            XCTAssertEqual(grabber.value as? String, "Expanded",
                           "The native grabber must report the large detent after the upward drag")
        }
        XCTAssertEqual(grabber.value as? String, "Expanded",
                       "Read the remaining explanation from the native large detent")
        VisualAudit.capture("A19 exercise mix info \(detentLabel) expanded sheet")

        var oversizedTextIndex = 0
        func reveal(_ expected: String) {
            let item = sheet.staticTexts.matching(NSPredicate(format: "label == %@", expected)).firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 10), "Missing exact text: \(expected)")
            XCTAssertEqual(item.label, expected, "Text must be complete: \(expected)")
            XCTAssertFalse(item.frame.isEmpty)
            func viewport() -> CGRect { sheet.frame.intersection(window.frame) }
            func horizontallyContained() -> Bool {
                let visible = viewport()
                return item.frame.minX >= visible.minX && item.frame.maxX <= visible.maxX
            }
            func drag(_ direction: CGFloat) {
                let visible = viewport()
                let origin = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
                    dx: visible.midX - window.frame.minX, dy: visible.midY - window.frame.minY
                ))
                origin.press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(
                    dx: 0, dy: direction * visible.height * 0.18
                )))
            }
            XCTAssertTrue(horizontallyContained(), "Text overflows sheet width: \(expected)")
            if item.frame.height <= viewport().height {
                for _ in 0..<30 where !viewport().contains(item.frame) {
                    drag(item.frame.midY < viewport().midY ? 1 : -1)
                }
                XCTAssertTrue(viewport().contains(item.frame), "Short text must fit fully: \(expected)")
                return
            }
            // An oversized AX Text cannot fit vertically in a single viewport. Observe
            // its top and bottom, with overlapping content intervals between captures.
            for _ in 0..<30 where !(item.frame.minY >= viewport().minY && item.frame.minY < viewport().maxY) {
                drag(item.frame.minY < viewport().minY ? 1 : -1)
            }
            XCTAssertTrue(item.frame.minY >= viewport().minY && item.frame.minY < viewport().maxY,
                          "Tall text top must be visible: \(expected)")
            XCTAssertTrue(horizontallyContained())
            oversizedTextIndex += 1
            VisualAudit.capture("A19 exercise mix info tall text \(oversizedTextIndex) top \(maxText ? "MAX" : "normal")")
            var reachedBottom = item.frame.maxY <= viewport().maxY
            for _ in 0..<30 where !reachedBottom {
                let before = item.frame.intersection(viewport())
                let beforeEnd = before.maxY - item.frame.minY
                drag(-1)
                let after = item.frame.intersection(viewport())
                let afterStart = after.minY - item.frame.minY
                let afterEnd = after.maxY - item.frame.minY
                XCTAssertFalse(after.isEmpty, "Tall text interval disappeared")
                XCTAssertTrue(horizontallyContained(), "Tall text overflows sheet width")
                XCTAssertLessThanOrEqual(afterStart, beforeEnd + 1,
                                         "Tall text intervals must overlap")
                XCTAssertGreaterThan(afterEnd, beforeEnd + 1,
                                     "Tall text scroll must make visible progress")
                reachedBottom = item.frame.maxY <= viewport().maxY && !after.isEmpty
            }
            XCTAssertTrue(reachedBottom, "Tall text bottom must be visible: \(expected)")
            VisualAudit.capture("A19 exercise mix info tall text \(oversizedTextIndex) bottom \(maxText ? "MAX" : "normal")")
        }

        reveal("Exercise Mix")
        XCTAssertEqual(sheet.staticTexts.matching(NSPredicate(
            format: "label == %@", "Exercise Mix"
        )).count, 1, "The sheet title must not be duplicated")
        let sections: [(String, [String])] = [
            ("Overview", [
                "Analyzes which exercises you perform and how often. Check the balance of your exercise mix and discover underworked areas."
            ]),
            ("How It's Measured", [
                "Counts how often each exercise appears in the last 4 weeks",
            ]),
            ("Balanced Composition", [
                "Aim for balanced full-body development with varied exercise patterns"
            ]),
            ("Tips", [
                "Regularly check your upper/lower body ratio"
            ])
        ]
        for (heading, texts) in sections {
            reveal(heading)
            for text in texts { reveal(text) }
            VisualAudit.capture("A19 exercise mix info \(heading) \(maxText ? "MAX" : "normal")")
        }

        if !maxText {
            // Read the native sheet's two detents separately rather than relying
            // on a long fling to skip the medium stop after content scrolling.
            XCTAssertEqual(grabber.value as? String, "Expanded")
            let collapseStart = grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            collapseStart.press(forDuration: 0.1, thenDragTo: collapseStart.withOffset(CGVector(
                dx: 0, dy: window.frame.height * 0.4
            )), withVelocity: XCUIGestureVelocity(rawValue: 400), thenHoldForDuration: 0)
            let collapsed = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "value == %@", "Half screen"), object: grabber
            )
            XCTAssertEqual(XCTWaiter.wait(for: [collapsed], timeout: 5), .completed,
                           "Native sheet should collapse to its medium detent")
            VisualAudit.capture("A19 exercise mix info normal collapsed sheet")
        }
        XCTAssertTrue(grabber.exists && grabber.isHittable)
        XCTAssertTrue(window.frame.contains(grabber.frame) && sheet.frame.intersects(grabber.frame))
        XCTAssertLessThanOrEqual(abs(grabber.frame.midY - sheet.frame.minY), grabber.frame.height)
        let endY = window.frame.maxY - 40
        XCTAssertGreaterThan(endY - grabber.frame.midY, window.frame.height * 0.3)
        let start = grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: grabber.frame.midX - window.frame.minX, dy: endY - window.frame.minY
        ))
        start.press(forDuration: 0.1, thenDragTo: end,
                    withVelocity: XCUIGestureVelocity(rawValue: 1_000), thenHoldForDuration: 0)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 10), "Native sheet should dismiss")
        XCTAssertTrue(app.scrollViews[AXID.activityRootScroll].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["activity-exercise-mix-info"].firstMatch.waitForExistence(timeout: 5),
                      "Dismissal should return to Activity")
        VisualAudit.capture("A19 exercise mix info dismissed \(maxText ? "MAX" : "normal")")
    }

    func testVisualAuditRecoveryAlgorithmExplanation() throws {
        try verifyRecoveryAlgorithmExplanation(maxText: false)
    }

    func testRecoveryAlgorithmExplanationAtMaximumAccessibilityTextSize() throws {
        try verifyRecoveryAlgorithmExplanation(maxText: true)
    }

    private func verifyRecoveryAlgorithmExplanation(maxText: Bool) throws {
        var configuration = launchConfiguration
        configuration.additionalArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if maxText {
            configuration.additionalArguments += ["--ui-test-style", "dark",
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        launchApp(with: configuration)
        openActivityInfo(button: "activity-muscle-map-algorithm-info", sheet: "activity-fatigue-algorithm-sheet")
        let sheet = app.scrollViews["activity-fatigue-algorithm-sheet"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        func reveal(_ id: String) -> XCUIElement {
            let item = app.descendants(matching: .any)[id].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 10), "Missing \(id)")
            for _ in 0..<24 {
                let viewport = sheet.frame.intersection(app.windows.firstMatch.frame)
                if !item.frame.isEmpty && viewport.contains(item.frame) { break }
                let window = app.windows.firstMatch
                let direction: CGFloat = item.frame.midY < viewport.midY ? 1 : -1
                let start = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
                    dx: viewport.midX - window.frame.minX, dy: viewport.midY - window.frame.minY))
                start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: direction * viewport.height * 0.18)))
            }
            XCTAssertFalse(item.frame.isEmpty)
            XCTAssertTrue(sheet.frame.intersection(app.windows.firstMatch.frame).contains(item.frame), "Not fully visible: \(id)")
            return item
        }
        XCTAssertEqual(reveal("activity-fatigue-algorithm-formula").label, "Fatigue = Σ (Load × e^(-elapsed/τ))")
        VisualAudit.capture("A15 fatigue formula")
        XCTAssertEqual(reveal("activity-fatigue-algorithm-tau").label,
                       "τ = max(2 × recovery hours ÷ max(sleep × readiness, 0.1), 1 hour)")
        VisualAudit.capture("A15 effective tau")
        for level in 1...10 {
            let item = reveal("activity-fatigue-algorithm-level-\(level)")
            XCTAssertFalse(item.label.isEmpty, "Missing level \(level) description")
            if [1, 5, 10].contains(level) { VisualAudit.capture("A15 fatigue level \(level) \(maxText ? "MAX" : "normal")") }
        }
        VisualAudit.capture("A15 fatigue scale last level")
        let legend = app.descendants(matching: .any)["activity-fatigue-algorithm-legend"].firstMatch
        XCTAssertTrue(legend.waitForExistence(timeout: 10), "The original legend should remain")
        let grabbers = app.buttons.matching(NSPredicate(format: "label IN %@", ["Sheet Grabber", "Sheet grabber", "시트 손잡이"]))
        XCTAssertEqual(grabbers.count, 1, "The native algorithm sheet should expose one grabber")
        let grabber = grabbers.element(boundBy: 0)
        XCTAssertTrue(grabber.exists && grabber.isHittable, "The native algorithm sheet grabber should be reachable")
        let window = app.windows.firstMatch
        XCTAssertTrue(window.exists && window.frame.contains(sheet.frame),
                      "Algorithm content should be inside the active window")
        XCTAssertTrue(window.frame.contains(grabber.frame) && sheet.frame.intersects(grabber.frame),
                      "The native drag indicator should overlap the algorithm sheet's top edge")
        XCTAssertLessThanOrEqual(abs(grabber.frame.midY - sheet.frame.minY), grabber.frame.height,
                                 "The native drag indicator should be at the algorithm sheet's top edge")
        let endY = min(window.frame.maxY - 60, grabber.frame.midY + window.frame.height * 0.6)
        XCTAssertGreaterThan(endY - grabber.frame.midY, window.frame.height * 0.3,
                             "The dismiss drag should travel down inside the window")
        let start = grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: grabber.frame.midX - window.frame.minX, dy: endY - window.frame.minY))
        start.press(forDuration: 0.1, thenDragTo: end)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 10), "The native sheet should dismiss")
        XCTAssertTrue(app.scrollViews[AXID.activityRootScroll].firstMatch.waitForExistence(timeout: 10))
    }

    func testVisualAuditVolumeAlgorithmExplanation() throws {
        try verifyVolumeAlgorithmExplanation(maxText: false)
    }

    func testVolumeAlgorithmExplanationAtMaximumAccessibilityTextSize() throws {
        try verifyVolumeAlgorithmExplanation(maxText: true)
    }

    private func verifyVolumeAlgorithmExplanation(maxText: Bool) throws {
        var configuration = launchConfiguration
        configuration.additionalArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if maxText {
            configuration.additionalArguments += ["--ui-test-style", "dark", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        launchApp(with: configuration)
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("activity-muscle-map-algorithm-info", maxSwipes: 10))
        let mode = app.segmentedControls["activity-muscle-map-mode"].firstMatch
        XCTAssertTrue(mode.waitForExistence(timeout: 5))
        let volume = mode.buttons.element(boundBy: 1)
        XCTAssertTrue(volume.waitForExistence(timeout: 5))
        volume.auditTap()
        let info = app.buttons["activity-muscle-map-algorithm-info"].firstMatch
        let rootScroll = app.scrollViews[AXID.activityRootScroll].firstMatch
        for _ in 0..<30 where !info.isHittable { rootScroll.swipeDown(velocity: .slow) }
        XCTAssertTrue(info.isHittable, "Volume calculation info should be visible")
        info.auditTap()
        let sheet = app.scrollViews["activity-volume-algorithm-sheet"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        VisualAudit.capture("Volume algorithm explanation")
        func reveal(_ id: String) -> XCUIElement {
            let item = sheet.descendants(matching: .any)[id].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 10), "Missing \(id)")
            for _ in 0..<24 {
                let window = app.windows.firstMatch
                let viewport = sheet.frame.intersection(window.frame)
                if !item.frame.isEmpty && viewport.contains(item.frame) { break }
                let direction: CGFloat = item.frame.midY < viewport.midY ? 1 : -1
                let start = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: viewport.midX - window.frame.minX, dy: viewport.midY - window.frame.minY))
                start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: direction * viewport.height * 0.18)))
            }
            XCTAssertFalse(item.frame.isEmpty)
            XCTAssertTrue(sheet.frame.intersection(app.windows.firstMatch.frame).contains(item.frame), "Not fully visible: \(id)")
            return item
        }
        XCTAssertTrue(reveal("activity-volume-algorithm-secondary").label.contains("For each record, halve the completed sets, round down, and credit at least 1 set"))
        XCTAssertEqual(reveal("activity-volume-algorithm-formula").label, "Volume = Σ primary sets + Σ max(⌊secondary sets ÷ 2⌋, 1)")
        VisualAudit.capture("A16 volume formula \(maxText ? "MAX" : "normal")")
        for level in 0...4 {
            let item = reveal("activity-volume-algorithm-level-\(level)")
            XCTAssertFalse(item.label.isEmpty, "Missing volume level \(level)")
            if [0, 2, 4].contains(level) { VisualAudit.capture("A16 volume level \(level) \(maxText ? "MAX" : "normal")") }
        }
        let legend = sheet.descendants(matching: .any)["activity-volume-algorithm-legend"].firstMatch
        XCTAssertTrue(legend.waitForExistence(timeout: 10), "Original volume legend must remain")
        if maxText {
            let horizontal = reveal("activity-volume-algorithm-legend-scroll")
            for label in ["0 sets", "16+"] {
                let item = horizontal.staticTexts[label].firstMatch
                XCTAssertTrue(item.waitForExistence(timeout: 5))
                for _ in 0..<8 where !horizontal.frame.intersection(sheet.frame).contains(item.frame) {
                    if item.frame.midX < horizontal.frame.midX { horizontal.swipeRight(velocity: .slow) }
                    else { horizontal.swipeLeft(velocity: .slow) }
                }
                XCTAssertFalse(item.frame.isEmpty)
                XCTAssertTrue(horizontal.frame.intersection(sheet.frame).contains(item.frame), "The full legend label must fit")
                VisualAudit.capture("A16 volume legend \(label) MAX")
            }
        } else {
            _ = reveal("activity-volume-algorithm-legend")
            VisualAudit.capture("A16 volume legend normal")
        }
        let grabbers = app.buttons.matching(NSPredicate(format: "label IN %@", ["Sheet Grabber", "Sheet grabber", "시트 손잡이"]))
        XCTAssertEqual(grabbers.count, 1)
        let grabber = grabbers.element(boundBy: 0)
        XCTAssertTrue(grabber.exists && grabber.isHittable)
        let window = app.windows.firstMatch
        XCTAssertTrue(window.frame.contains(sheet.frame) && window.frame.contains(grabber.frame) && sheet.frame.intersects(grabber.frame))
        XCTAssertLessThanOrEqual(abs(grabber.frame.midY - sheet.frame.minY), grabber.frame.height)
        let endY = window.frame.maxY - 40
        XCTAssertGreaterThan(endY - grabber.frame.midY, window.frame.height * 0.3)
        let start = grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: grabber.frame.midX - window.frame.minX, dy: endY - window.frame.minY))
        start.press(forDuration: 0.1, thenDragTo: end,
                    withVelocity: XCUIGestureVelocity(rawValue: 1_000), thenHoldForDuration: 0)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 10))
        XCTAssertTrue(rootScroll.waitForExistence(timeout: 10))
        VisualAudit.capture("A16 volume dismissed \(maxText ? "MAX" : "normal")")
    }

    func testVisualAuditMuscleDetailPopover() throws {
        try assertMuscleDetailPopover(maxText: false)
    }

    func testVisualAuditMuscleDetailPopoverAtMaximumAccessibilityTextSize() throws {
        try assertMuscleDetailPopover(maxText: true)
    }

    private func assertMuscleDetailPopover(maxText: Bool) throws {
        var configuration = launchConfiguration
        configuration.additionalArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if maxText {
            configuration.additionalArguments += ["--ui-test-style", "dark",
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        launchApp(with: configuration)
        let muscle = app.buttons["musclemap-body-front-chest"].firstMatch
        let activityScroll = app.scrollViews[AXID.activityRootScroll].firstMatch
        XCTAssertTrue(activityScroll.waitForExistence(timeout: 5))
        for _ in 0..<(maxText ? 32 : 24) where !muscle.isHittable { activityScroll.swipeUp(velocity: .slow) }
        XCTAssertTrue(muscle.isHittable)
        muscle.auditTap()
        let title = app.staticTexts["activity-muscle-detail-popover-sheet"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        let detailScroll = app.scrollViews["activity-muscle-detail-scroll"].firstMatch
        XCTAssertTrue(detailScroll.waitForExistence(timeout: 5))
        func visible(_ identifier: String) -> XCUIElement {
            let element = app.descendants(matching: .any)[identifier].firstMatch
            for _ in 0..<16 {
                let viewport = detailScroll.frame.intersection(app.windows.firstMatch.frame)
                if element.exists && !element.frame.isEmpty && viewport.contains(element.frame) { break }
                let window = app.windows.firstMatch
                let direction: CGFloat = element.exists && element.frame.midY < viewport.midY ? 1 : -1
                let start = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
                    dx: viewport.midX - window.frame.minX,
                    dy: viewport.midY - window.frame.minY
                ))
                let end = start.withOffset(CGVector(dx: 0, dy: direction * viewport.height * 0.18))
                start.press(forDuration: 0.05, thenDragTo: end)
            }
            XCTAssertTrue(element.waitForExistence(timeout: 5), "Missing \(identifier)")
            XCTAssertFalse(element.frame.isEmpty, "Empty frame: \(identifier)")
            XCTAssertTrue(detailScroll.frame.intersection(app.windows.firstMatch.frame).contains(element.frame),
                          "The full \(identifier) should fit in the sheet viewport")
            return element
        }
        XCTAssertEqual(visible("activity-muscle-detail-popover-sheet").label, "Chest")
        let status = visible("activity-muscle-detail-status")
        XCTAssertFalse(status.label.isEmpty, "The selected muscle should expose its actual fatigue status")
        if !maxText { VisualAudit.capture("Muscle detail popover") }
        VisualAudit.capture("A13 muscle detail hero \(maxText ? "MAX" : "normal")")
        for metric in ["fatigue", "weekly-volume", "last-trained", "sleep-modifier"] {
            let value = visible("activity-muscle-detail-value-\(metric)")
            XCTAssertFalse(value.label.isEmpty, "The seeded \(metric) value should be readable")
            VisualAudit.capture("A13 muscle detail \(metric) \(maxText ? "MAX" : "normal")")
        }
        if !maxText { VisualAudit.capture("Muscle detail popover values") }
        let calculation = visible("activity-muscle-detail-calculation")
        XCTAssertTrue(calculation.isHittable, "The seeded compound score should retain its calculation action")
        VisualAudit.capture("A13 muscle detail calculation \(maxText ? "MAX" : "normal")")
        let grabber = app.buttons.matching(NSPredicate(format: "label IN %@", ["Sheet Grabber", "Sheet grabber", "시트 손잡이"])).firstMatch
        XCTAssertTrue(grabber.waitForExistence(timeout: 5) && grabber.isHittable,
                      "The native sheet drag indicator should be reachable")
        let window = app.windows.firstMatch
        let endY = min(window.frame.maxY - 30, grabber.frame.midY + window.frame.height * 0.55)
        XCTAssertGreaterThan(endY, grabber.frame.midY)
        let start = grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: grabber.frame.midX - window.frame.minX, dy: endY - window.frame.minY))
        start.press(forDuration: 0.1, thenDragTo: end)
        XCTAssertTrue(detailScroll.waitForNonExistence(timeout: 5), "Native dismissal should close the sheet")
        XCTAssertTrue(activityScroll.waitForExistence(timeout: 5) && activityScroll.isHittable,
                      "Activity should remain usable after dismissal")
        VisualAudit.capture("A13 muscle detail dismissed \(maxText ? "MAX" : "normal")")
    }

    func testVisualAuditMuscleFatigueExplanation() throws {
        try assertMuscleFatigueExplanation(maxText: false)
    }

    func testVisualAuditMuscleFatigueExplanationAtMaximumAccessibilityTextSize() throws {
        try assertMuscleFatigueExplanation(maxText: true)
    }

    private func assertMuscleFatigueExplanation(maxText: Bool) throws {
        var configuration = launchConfiguration
        configuration.additionalArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if maxText {
            configuration.additionalArguments += ["--ui-test-style", "dark",
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        launchApp(with: configuration)
        let muscle = app.buttons["musclemap-body-front-chest"].firstMatch
        let activityScroll = app.scrollViews[AXID.activityRootScroll].firstMatch
        XCTAssertTrue(activityScroll.waitForExistence(timeout: 5))
        for _ in 0..<(maxText ? 32 : 24) where !muscle.isHittable { activityScroll.swipeUp(velocity: .slow) }
        XCTAssertTrue(muscle.isHittable)
        muscle.auditTap()
        let muscleTitle = app.descendants(matching: .any)["activity-muscle-detail-popover-sheet"].firstMatch
        XCTAssertTrue(muscleTitle.waitForExistence(timeout: 10))
        let calculation = app.buttons["activity-muscle-detail-calculation"].firstMatch
        XCTAssertTrue(calculation.waitForExistence(timeout: 8))
        let detailScroll = app.scrollViews["activity-muscle-detail-scroll"].firstMatch
        XCTAssertTrue(detailScroll.waitForExistence(timeout: 5))
        for _ in 0..<16 {
            let window = app.windows.firstMatch
            let viewport = detailScroll.frame.intersection(window.frame)
            if !calculation.frame.isEmpty && viewport.contains(calculation.frame) && calculation.isHittable { break }
            let direction: CGFloat = calculation.frame.midY < viewport.midY ? 1 : -1
            let start = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
                dx: viewport.midX - window.frame.minX,
                dy: viewport.midY - window.frame.minY
            ))
            let end = start.withOffset(CGVector(dx: 0, dy: direction * viewport.height * 0.18))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        XCTAssertFalse(calculation.frame.isEmpty)
        XCTAssertTrue(detailScroll.frame.intersection(app.windows.firstMatch.frame).contains(calculation.frame),
                      "The complete calculation action must fit in the muscle detail viewport")
        XCTAssertTrue(calculation.isHittable, "The calculation action should be reachable")
        calculation.auditTap()
        let sheet = app.scrollViews["activity-fatigue-info-sheet"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))

        func visibleValue(_ suffix: String) -> XCUIElement {
            let value = sheet.staticTexts["activity-fatigue-info-" + suffix].firstMatch
            XCTAssertTrue(value.waitForExistence(timeout: 10), "Missing \(suffix)")
            for _ in 0..<16 {
                let viewport = sheet.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 2, dy: 2)
                if !value.frame.isEmpty && viewport.contains(value.frame) { break }
                if value.frame.midY < viewport.midY { sheet.swipeDown(velocity: .slow) }
                else { sheet.swipeUp(velocity: .slow) }
            }
            XCTAssertFalse(value.label.isEmpty, "Empty \(suffix)")
            XCTAssertFalse(value.frame.isEmpty, "Empty frame for \(suffix)")
            XCTAssertTrue(sheet.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 2, dy: 2).contains(value.frame),
                          "The entire \(suffix) must be inside the visible sheet")
            VisualAudit.capture("A14 fatigue \(suffix) \(maxText ? "MAX" : "normal")")
            return value
        }
        func number(_ text: String) throws -> Double {
            let cleaned = text.replacingOccurrences(of: "×", with: "")
                .replacingOccurrences(of: "h", with: "")
                .replacingOccurrences(of: ",", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let value = try XCTUnwrap(Double(cleaned), "Not a number: \(text)")
            XCTAssertTrue(value.isFinite)
            return value
        }

        let level = visibleValue("level")
        XCTAssertFalse(level.label.isEmpty)
        VisualAudit.capture("Muscle fatigue explanation")
        let raw = sheet.staticTexts["activity-fatigue-info-contribution-raw"].firstMatch
        var subtotal: Double?
        if raw.exists {
            let rawValue = try number(visibleValue("contribution-raw").label)
            let decayed = try number(visibleValue("contribution-decayed").label)
            XCTAssertGreaterThanOrEqual(rawValue + 0.06, decayed, "Decay cannot increase a contribution")
            XCTAssertGreaterThanOrEqual(decayed, 0)
            subtotal = try number(visibleValue("subtotal").label)
        } else {
            XCTAssertTrue(sheet.staticTexts["No workout records"].exists,
                          "Missing contributions must expose the real empty state")
        }
        let sleep = try number(visibleValue("sleep-value").label)
        XCTAssertTrue((0.5...1.25).contains(sleep))
        let readiness = try number(visibleValue("readiness-value").label)
        XCTAssertTrue((0.6...1.2).contains(readiness))
        let resultValue = visibleValue("result-value")
        XCTAssertLessThanOrEqual(resultValue.frame.height, resultValue.frame.width,
                                 "The four-character fatigue value must remain on one line")
        let result = try number(resultValue.label)
        _ = visibleValue("result-level")
        XCTAssertTrue((0.0...1.0).contains(result))
        if let subtotal {
            // Chest saturation is 12; allow for the two displayed decimal roundings.
            XCTAssertEqual(result, min(subtotal / 12, 1), accuracy: 0.01)
        }
        let tau = try number(visibleValue("tau-value").label)
        // Chest base τ is 48h × 2. Allow for displayed two-decimal modifiers and rounded hours.
        let lowerTau = max(1, 96 / ((sleep + 0.005) * (readiness + 0.005))) - 0.51
        let upperTau = max(1, 96 / ((sleep - 0.005) * (readiness - 0.005))) + 0.51
        XCTAssertTrue((lowerTau...upperTau).contains(tau), "The displayed τ must match the actual modifiers")
        VisualAudit.capture("Muscle fatigue explanation result")
        let grabbers = app.buttons.matching(NSPredicate(format: "label IN %@", ["Sheet Grabber", "Sheet grabber", "시트 손잡이"]))
        XCTAssertEqual(grabbers.count, 1, "The native calculation sheet should expose one grabber")
        let grabber = grabbers.element(boundBy: 0)
        XCTAssertTrue(grabber.exists && grabber.isHittable, "The native calculation sheet grabber should be reachable")
        let window = app.windows.firstMatch
        XCTAssertTrue(window.exists && window.frame.contains(sheet.frame),
                      "Calculation content should be inside the active window")
        XCTAssertTrue(window.frame.contains(grabber.frame) && sheet.frame.intersects(grabber.frame),
                      "The native drag indicator should overlap the calculation sheet's top edge")
        XCTAssertLessThanOrEqual(abs(grabber.frame.midY - sheet.frame.minY), grabber.frame.height,
                                 "The native drag indicator should be at the calculation sheet's top edge")
        let endY = min(window.frame.maxY - 60, grabber.frame.midY + window.frame.height * 0.6)
        XCTAssertGreaterThan(endY - grabber.frame.midY, window.frame.height * 0.3,
                             "The dismiss drag should travel down inside the window")
        let start = grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: grabber.frame.midX - window.frame.minX, dy: endY - window.frame.minY))
        start.press(forDuration: 0.1, thenDragTo: end)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 10), "Dismissing the calculation should return to muscle detail")
        XCTAssertTrue(muscleTitle.waitForExistence(timeout: 5))
        VisualAudit.capture("A14 fatigue dismissed \(maxText ? "MAX" : "normal")")
    }

    func testVisualAuditRecommendationEquipmentInfo() throws {
        try verifyRecommendationEquipment(maxText: false)
    }

    func testRecommendationEquipmentAtMaximumAccessibilityTextSize() throws {
        try verifyRecommendationEquipment(maxText: true)
    }

    private func verifyRecommendationEquipment(maxText: Bool) throws {
        var configuration = launchConfiguration
        configuration.additionalArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if maxText {
            configuration.additionalArguments += ["--ui-test-style", "dark", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        launchApp(with: configuration)
        let target = app.buttons["activity-recommendation-equipment-info"].firstMatch
        let root = app.scrollViews[AXID.activityRootScroll].firstMatch
        XCTAssertTrue(root.waitForExistence(timeout: 8))
        for _ in 0..<(maxText ? 40 : 30) where !target.isHittable { root.swipeUp(velocity: .slow) }
        XCTAssertTrue(target.isHittable)
        target.auditTap()
        let sheet = app.descendants(matching: .any)["activity-recommendation-equipment-sheet"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        VisualAudit.capture("Recommendation equipment sheet") // Original canonical capture before changes.
        let list = app.collectionViews["activity-recommendation-equipment-sheet"].firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        let hero = app.descendants(matching: .any)["activity-recommendation-equipment-hero-title"].firstMatch
        XCTAssertTrue(hero.waitForExistence(timeout: 5))
        let window = app.windows.firstMatch
        let sheetBars = app.navigationBars.matching(NSPredicate(
            format: "identifier IN %@", ["Gym Equipment", "Home Equipment"]
        ))
        XCTAssertEqual(sheetBars.count, 1, "One equipment sheet navigation bar is required")
        let sheetBar = sheetBars.element(boundBy: 0)
        func viewport() -> CGRect {
            let intersection = list.frame.intersection(window.frame)
            guard !intersection.isNull, !intersection.isEmpty else { return .null }
            let bar = sheetBar.frame.intersection(intersection)
            guard !bar.isNull, !bar.isEmpty else { return intersection }
            return CGRect(x: intersection.minX, y: max(intersection.minY, bar.maxY),
                          width: intersection.width, height: max(0, intersection.maxY - bar.maxY))
        }
        func drag(_ delta: CGFloat) {
            let area = viewport()
            XCTAssertFalse(area.isNull || area.isEmpty, "No unobscured list viewport")
            let start = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
                dx: area.midX - window.frame.minX, dy: area.midY - window.frame.minY
            ))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: delta)))
        }
        func reveal(_ element: XCUIElement, upward: Bool) {
            // SwiftUI List lazily materializes distant rows: use the caller's
            // direction only until a real, nonempty frame is available.
            for _ in 0..<30 {
                if element.exists && !element.frame.isEmpty { break }
                let area = viewport()
                XCTAssertFalse(area.isNull || area.isEmpty, "No unobscured list viewport")
                drag((upward ? -1 : 1) * area.height * 0.18)
            }
            XCTAssertTrue(element.exists && !element.frame.isEmpty, "Equipment content did not materialize")
            func widthFits() -> Bool {
                let area = viewport(), frame = element.frame
                return !area.isNull && !area.isEmpty && frame.minX >= area.minX && frame.maxX <= area.maxX
            }
            XCTAssertTrue(widthFits(), "Equipment content overflows the unobscured list width")
            if element.frame.height <= viewport().height {
                for _ in 0..<30 where !viewport().contains(element.frame) {
                    let area = viewport(), frame = element.frame
                    let needed = frame.minY < area.minY ? area.minY - frame.minY : area.maxY - frame.maxY
                    let step = min(abs(needed) + 4, area.height * 0.18)
                    drag(needed > 0 ? step : -step)
                }
                XCTAssertTrue(widthFits() && viewport().contains(element.frame),
                              "Short content must fit fully below the navigation bar")
                return
            }
            // Oversized text must be read across overlapping, progressing visible intervals.
            for _ in 0..<30 where !(element.frame.minY >= viewport().minY && element.frame.minY < viewport().maxY) {
                let area = viewport(), needed = area.minY + 4 - element.frame.minY
                let step = min(abs(needed), area.height * 0.18)
                drag(needed > 0 ? step : -step)
            }
            XCTAssertTrue(widthFits() && element.frame.minY >= viewport().minY && element.frame.minY < viewport().maxY,
                          "Tall content top must be readable below the navigation bar")
            var reachedBottom = element.frame.maxY <= viewport().maxY
            for _ in 0..<30 where !reachedBottom {
                let beforeFrame = element.frame, before = beforeFrame.intersection(viewport())
                XCTAssertFalse(before.isEmpty)
                let beforeEnd = before.maxY - beforeFrame.minY
                drag(-viewport().height * 0.18)
                let afterFrame = element.frame, after = afterFrame.intersection(viewport())
                XCTAssertFalse(after.isEmpty, "Tall content interval disappeared")
                XCTAssertTrue(widthFits(), "Tall content overflows list width")
                XCTAssertLessThanOrEqual(after.minY - afterFrame.minY, beforeEnd + 1,
                                         "Tall content intervals must overlap")
                XCTAssertGreaterThan(after.maxY - afterFrame.minY, beforeEnd + 1,
                                     "Tall content must make visible progress")
                reachedBottom = afterFrame.maxY <= viewport().maxY && !after.isEmpty
            }
            XCTAssertTrue(reachedBottom, "Tall content bottom must be readable")
        }
        reveal(hero, upward: false)
        let initialContext = hero.label
        XCTAssertTrue(["Gym Equipment", "Home Equipment"].contains(initialContext))
        let explanation = list.staticTexts.matching(NSPredicate(
            format: "label == %@",
            "At least one equipment is always kept to avoid an empty recommendation."
        )).firstMatch
        XCTAssertTrue(explanation.waitForExistence(timeout: 5))
        reveal(explanation, upward: true)
        VisualAudit.capture("A20 equipment hero \(maxText ? "dark MAX" : "normal")")
        let first = list.switches["activity-recommendation-equipment-barbell"].firstMatch
        let last = list.switches["activity-recommendation-equipment-stabilityBall"].firstMatch
        reveal(first, upward: true)
        VisualAudit.capture("A20 first equipment \(maxText ? "MAX" : "normal")")
        guard let firstValue = first.value as? String, ["0", "1"].contains(firstValue) else {
            XCTFail("Barbell switch must expose its boolean value"); return
        }
        reveal(last, upward: true)
        VisualAudit.capture("A20 last equipment \(maxText ? "MAX" : "normal")")
        guard let lastValue = last.value as? String, ["0", "1"].contains(lastValue) else {
            XCTFail("Stability Ball switch must expose its boolean value"); return
        }
        // Choose an off row if possible; if both are on, another observed row stays enabled.
        let changeFirst = firstValue == "0" || lastValue == "1"
        let selected = changeFirst ? first : last
        let original = changeFirst ? firstValue : lastValue
        reveal(selected, upward: changeFirst ? false : true)
        func setNativeSwitch(_ expected: String) {
            let children = selected.switches
            XCTAssertEqual(children.count, 1, "Expected one native switch control")
            let control = children.element(boundBy: 0)
            XCTAssertTrue(control.exists && control.isHittable && !control.frame.isEmpty)
            XCTAssertTrue(selected.frame.contains(control.frame) && viewport().contains(control.frame),
                          "Native switch must be fully visible in its row")
            control.tap()
            for element in [selected, control] {
                let expectedValue = XCTNSPredicateExpectation(
                    predicate: NSPredicate(format: "value == %@", expected), object: element
                )
                XCTAssertEqual(XCTWaiter.wait(for: [expectedValue], timeout: 3), .completed,
                               "Native and row switch values must reach the expected state")
            }
        }
        let changed = original == "1" ? "0" : "1"
        setNativeSwitch(changed)
        VisualAudit.capture("A20 equipment changed \(maxText ? "MAX" : "normal")")
        let done = app.buttons["Done"].firstMatch
        func closeWithDone(captureToolbar: Bool = false) {
            if !done.isHittable { drag(viewport().height * 0.18) }
            if captureToolbar { VisualAudit.capture("A20 native toolbar ready MAX") }
            XCTAssertTrue(done.waitForExistence(timeout: 5) && done.isHittable)
            done.tap()
        }
        closeWithDone()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 10))
        XCTAssertTrue(target.waitForExistence(timeout: 5))
        XCTAssertTrue(target.isHittable); target.auditTap()
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        reveal(selected, upward: true)
        if maxText { VisualAudit.capture("A20 reopened after reveal before restore MAX") }
        XCTAssertEqual(selected.value as? String, changed, "The real context retains the selection after reopening")
        setNativeSwitch(original)
        XCTAssertEqual(selected.value as? String, original, "Restore the original equipment selection")
        if maxText { VisualAudit.capture("A20 restored before reverse drag MAX") }
        closeWithDone(captureToolbar: maxText)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 10))
        if !maxText {
            let other = initialContext == "Gym Equipment" ? "Home" : "Gym"
            let initial = initialContext == "Gym Equipment" ? "Gym" : "Home"
            let otherButton = app.buttons[other].firstMatch
            XCTAssertTrue(otherButton.waitForExistence(timeout: 5)); XCTAssertTrue(otherButton.isHittable)
            otherButton.tap()
            XCTAssertTrue(target.waitForExistence(timeout: 5)); XCTAssertTrue(target.isHittable)
            target.auditTap()
            XCTAssertTrue(sheet.waitForExistence(timeout: 10))
            XCTAssertTrue(hero.waitForExistence(timeout: 5))
            XCTAssertEqual(hero.label, other + " Equipment", "Hero reflects the real selected context")
            VisualAudit.capture("A20 alternate context normal")
            closeWithDone()
            XCTAssertTrue(sheet.waitForNonExistence(timeout: 10))
            let initialButton = app.buttons[initial].firstMatch
            XCTAssertTrue(initialButton.waitForExistence(timeout: 5)); XCTAssertTrue(initialButton.isHittable)
            initialButton.tap()
        }
        XCTAssertTrue(target.waitForExistence(timeout: 5))
        XCTAssertTrue(target.isHittable, "Done returns to the real Activity equipment entry")
        VisualAudit.capture("A20 equipment dismissed \(maxText ? "MAX" : "normal")")
    }

    private func openActivityInfo(button: String, sheet: String, maxSwipes: Int = 30) {
        let target = app.buttons[button].firstMatch
        let rootScroll = app.scrollViews[AXID.activityRootScroll].firstMatch
        XCTAssertTrue(rootScroll.waitForExistence(timeout: 8))
        for _ in 0..<maxSwipes where !target.isHittable {
            rootScroll.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(target.isHittable, "\(button) should be reachable")
        target.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[sheet].firstMatch.waitForExistence(timeout: 10),
                      "\(sheet) should open")
        VisualAudit.capture(sheet)
    }

    func testVisualAuditPersonalRecordShareSheet() throws {
        XCTAssertTrue(app.scrollToElementIfNeeded(AXID.activitySectionPR, maxSwipes: 10))
        waitForElement(AXID.activitySectionPR, timeout: 5).auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.activityPersonalRecordsDetailScreen].firstMatch
            .waitForExistence(timeout: 10))

        let shareID = "activity-personal-records-share-button"
        let share = app.buttons[shareID].firstMatch
        let detailScroll = app.scrollViews[AXID.activityPersonalRecordsDetailScreen].firstMatch
        XCTAssertTrue(detailScroll.waitForExistence(timeout: 5))
        for _ in 0..<8 where !share.isHittable { detailScroll.swipeDown(velocity: .slow) }
        for _ in 0..<12 where !share.isHittable { detailScroll.swipeUp(velocity: .slow) }
        XCTAssertTrue(share.isHittable, "Personal record share button should be visible")
        share.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)["share-image-sheet"].firstMatch
            .waitForExistence(timeout: 10))
        VisualAudit.capture("Personal record image share sheet")
    }

    func testExerciseTypeDetailShowsTrendSurface() throws {
        try verifyManualExerciseTypeDetailAndCapture()
    }

    func testExerciseTypeDetailAtMaximumAccessibilityTextSize() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
            "--ui-test-style", "dark"
        ]
        launchApp(with: configuration)
        try verifyManualExerciseTypeDetailAndCapture(maximumAccessibilitySize: true)
    }

    private func verifyManualExerciseTypeDetailAndCapture(maximumAccessibilitySize: Bool = false) throws {
        openTrainingVolumeDetailSurface(maximumAccessibilitySize: maximumAccessibilitySize)

        // On the AX route, scope later reveals to the pushed detail scrolls. Activity's
        // root scroll can remain in the accessibility tree behind a navigation push.
        func revealInDetailScroll(_ scrollID: String, targetID: String, maxSwipes: Int = 12) -> Bool {
            let scroll = app.scrollViews[scrollID].firstMatch
            guard scroll.waitForExistence(timeout: 5) else { return false }
            let target = app.descendants(matching: .any)[targetID].firstMatch
            let window = app.windows.firstMatch
            for _ in 0..<maxSwipes {
                let viewport = scroll.frame.intersection(window.frame)
                if target.exists && target.isHittable
                    && viewport.contains(CGPoint(x: target.frame.midX, y: target.frame.midY)) {
                    return true
                }
                if target.exists && target.frame.midY < viewport.midY {
                    scroll.swipeDown(velocity: .slow)
                } else {
                    scroll.swipeUp(velocity: .slow)
                }
            }
            let viewport = scroll.frame.intersection(window.frame)
            return target.exists && target.isHittable
                && viewport.contains(CGPoint(x: target.frame.midX, y: target.frame.midY))
        }

        if maximumAccessibilitySize {
            XCTAssertTrue(app.descendants(matching: .any)[AXID.activityTrainingVolumeTypeList]
                .firstMatch.waitForExistence(timeout: 10),
                "Exercise type list should exist in Training Volume detail")
            XCTAssertTrue(
                revealInDetailScroll(
                    AXID.activityTrainingVolumeDetailScreen,
                    targetID: AXID.activityTrainingVolumeRow(Fixture.manualStrengthTypeKey)
                ),
                "Manual strength row should be reachable in Training Volume detail"
            )
        } else {
            XCTAssertTrue(
                app.scrollToElementIfNeeded(AXID.activityTrainingVolumeTypeList, maxSwipes: 10),
                "Exercise type list should be reachable in Training Volume detail"
            )
            XCTAssertTrue(
                app.scrollToHittableElementIfNeeded(
                    AXID.activityTrainingVolumeRow(Fixture.manualStrengthTypeKey), maxSwipes: 10
                ),
                "Manual strength row should be reachable in Training Volume detail"
            )
        }
        let row = app.descendants(matching: .any)[AXID.activityTrainingVolumeRow(Fixture.manualStrengthTypeKey)].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 8), "Manual strength row should exist in Training Volume detail")
        row.auditTap()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.activityExerciseTypeDetailScreen].firstMatch.waitForExistence(timeout: 10),
            "Exercise type detail should open from the Training Volume detail list"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.activityExerciseTypePeriodPicker].firstMatch.waitForExistence(timeout: 15),
            "Exercise type detail should expose the period picker"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.activityExerciseTypeTrendChart].firstMatch.waitForExistence(timeout: 15),
            "Exercise type detail should render the trend chart"
        )

        let primaryValue = app.staticTexts["activity-exercise-type-primary-value"].firstMatch
        let comparisonVolume = app.staticTexts["activity-exercise-type-comparison-current-volume"].firstMatch
        XCTAssertTrue(primaryValue.waitForExistence(timeout: 15), "Seeded manual strength hero must finish loading")
        XCTAssertEqual(primaryValue.label, "6.4t", "The actual completed-set weight × reps total should lead")
        XCTAssertTrue(comparisonVolume.waitForExistence(timeout: 5))
        XCTAssertEqual(comparisonVolume.label, primaryValue.label,
                       "Hero and comparison must use the same selected type total")
        XCTAssertFalse(app.descendants(matching: .any)[AXID.activityExerciseTypeRecentSessions].firstMatch.exists,
                       "A manual type must not invent HealthKit workout history")
        VisualAudit.capture("Exercise type manual strength Week loaded")
        XCTAssertTrue(
            maximumAccessibilitySize
                ? revealInDetailScroll(
                    AXID.activityExerciseTypeDetailScreen,
                    targetID: "activity-exercise-type-comparison-row-volume"
                )
                : app.scrollToHittableElementIfNeeded("activity-exercise-type-comparison-row-volume", maxSwipes: 8),
            "The real weighted-volume comparison should be reachable"
        )
        VisualAudit.capture("Exercise type manual strength Week comparison")

        XCTAssertTrue(
            maximumAccessibilitySize
                ? revealInDetailScroll(
                    AXID.activityExerciseTypeDetailScreen,
                    targetID: AXID.activityExerciseTypePeriodPicker
                )
                : app.scrollToHittableElementIfNeeded(
                    AXID.activityExerciseTypePeriodPicker, maxSwipes: 8, direction: .down
                ),
            "The exercise type period control should remain reachable after comparison"
        )
        tapSegment(in: AXID.activityExerciseTypePeriodPicker, index: 1, timeout: 10)

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.activityExerciseTypeTrendChart].firstMatch.waitForExistence(timeout: 15),
            "Exercise type detail should keep the trend chart visible after period switching"
        )
        XCTAssertEqual(primaryValue.label, "6.4t",
                       "The seeded three manual sessions remain in the Month window")
        VisualAudit.capture("Exercise type manual strength Month loaded")
    }

    func testCaptureA10AchievementDayGroupNative() throws {
        guard VisualAudit.isEnabled else { throw XCTSkip("Opt-in A10 native capture only") }
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL",
            "--ui-test-style", "light",
            "--ui-visual-personal-records-recent-fixture"
        ]
        launchApp(with: configuration)
        openActivityDetail(
            sectionIdentifier: AXID.activitySectionPR,
            destinationIdentifier: AXID.activityPersonalRecordsDetailScreen,
            maxSwipes: 24
        )

        let scroll = app.scrollViews[AXID.activityPersonalRecordsDetailScreen].firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        let firstDay = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "activity-personal-records-achievement-day-"
        )).firstMatch
        let titlePrefix = "activity-personal-records-achievement-title-"
        let firstTitle = app.staticTexts.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", titlePrefix
        )).firstMatch
        XCTAssertTrue(firstDay.waitForExistence(timeout: 10), "The seeded achievement date should exist")
        XCTAssertTrue(firstTitle.waitForExistence(timeout: 10), "The first seeded achievement should exist")
        let eventID = String(firstTitle.identifier.dropFirst(titlePrefix.count))
        XCTAssertFalse(eventID.isEmpty)
        let firstDetail = app.staticTexts["activity-personal-records-achievement-detail-\(eventID)"].firstMatch
        XCTAssertTrue(firstDetail.waitForExistence(timeout: 10),
                      "The first visible title and detail should belong to the same seeded reward")

        func viewport() -> CGRect {
            let window = app.windows.firstMatch.frame
            var visible = scroll.frame.intersection(window).insetBy(dx: 8, dy: 8)
            let navigation = app.navigationBars.firstMatch
            if navigation.exists && navigation.frame.intersects(visible) {
                let top = max(visible.minY, navigation.frame.maxY + 8)
                visible = CGRect(x: visible.minX, y: top,
                                 width: visible.width, height: max(0, visible.maxY - top))
            }
            let tabs = app.tabBars.firstMatch
            if tabs.exists && tabs.frame.intersects(visible) {
                visible.size.height = max(0, min(visible.maxY, tabs.frame.minY - 8) - visible.minY)
            }
            return visible
        }
        for _ in 0..<18 {
            let visible = viewport()
            if firstDay.frame.minY >= visible.minY,
               firstDay.frame.minY < visible.maxY,
               visible.contains(firstTitle.frame),
               visible.contains(firstDetail.frame) { break }
            if firstDay.frame.minY < visible.minY { scroll.swipeDown(velocity: .slow) }
            else { scroll.swipeUp(velocity: .slow) }
        }
        let secondTitle = app.staticTexts.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", titlePrefix
        )).element(boundBy: 1)
        // Stop as soon as the date and two events are visible, including at the end of the list.
        for _ in 0..<8 {
            let visible = viewport()
            if firstDay.frame.minY >= visible.minY,
               visible.contains(firstTitle.frame), visible.contains(firstDetail.frame),
               secondTitle.exists && visible.contains(secondTitle.frame) { break }
            let displacement = firstDay.frame.minY - (visible.minY + 20)
            if abs(displacement) < 8 { break }
            let step = max(-160, min(160, displacement))
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.72, dy: 0.55))
            let end = start.withOffset(CGVector(dx: 0, dy: -step))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        let visible = viewport()
        XCTAssertTrue(firstDay.frame.minY >= visible.minY && firstDay.frame.minY < visible.maxY,
                      "The date must be visible with its first two rewards")
        XCTAssertTrue(visible.contains(firstTitle.frame), "The first achievement title should be fully visible")
        XCTAssertTrue(visible.contains(firstDetail.frame), "The matching reward detail should be fully visible")
        XCTAssertTrue(secondTitle.exists && visible.contains(secondTitle.frame),
                      "At least two same-day rewards should be visible in the native capture")
        VisualAudit.capture("A10 achievement date group and first rewards")
        addScreenshotAttachment(named: "A10-achievement-date-group")
    }

    func testPersonalRecordsDetailShowsTimelineRewardsAndHistory() throws {
        if VisualAudit.isEnabled {
            var configuration = launchConfiguration
            configuration.additionalArguments += [
                "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
                "--ui-test-style", "dark",
                "--ui-visual-personal-records-recent-fixture"
            ]
            launchApp(with: configuration)
            XCTAssertTrue(app.hasPrimaryNavigation(timeout: 8))
        }
        openActivityDetail(
            sectionIdentifier: AXID.activitySectionPR,
            destinationIdentifier: AXID.activityPersonalRecordsDetailScreen,
            maxSwipes: 24
        )

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.activityPersonalRecordsPeriodPicker].firstMatch.waitForExistence(timeout: 15),
            "Personal Records detail should expose the period picker"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.activityPersonalRecordsTimelineChart].firstMatch.waitForExistence(timeout: 15),
            "Personal Records detail should render the timeline chart"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.activityPersonalRecordsRewardProgress].firstMatch.waitForExistence(timeout: 15),
            "Personal Records detail should show reward progress"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.activityPersonalRecordsAchievementHistory].firstMatch.waitForExistence(timeout: 15),
            "Personal Records detail should show the achievement history"
        )
        let dayHeaders = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "activity-personal-records-achievement-day-")
        )
        XCTAssertGreaterThan(dayHeaders.count, 0, "Seeded achievements should group by day")
        if VisualAudit.isEnabled {
            let scroll = app.scrollViews[AXID.activityPersonalRecordsDetailScreen].firstMatch
            XCTAssertTrue(scroll.waitForExistence(timeout: 5), "Personal Records should own its scroll viewport")

            func viewport() -> CGRect {
                let window = app.windows.firstMatch.frame
                var visible = scroll.frame.intersection(window).insetBy(dx: 8, dy: 8)
                let nav = app.navigationBars.firstMatch
                if nav.exists && nav.frame.intersects(visible) && nav.frame.midY < visible.midY {
                    let top = min(visible.maxY, nav.frame.maxY)
                    visible = CGRect(x: visible.minX, y: top, width: visible.width, height: visible.maxY - top)
                }
                let tab = app.tabBars.firstMatch
                if tab.exists && tab.isHittable && tab.frame.intersects(visible) && tab.frame.midY > visible.midY {
                    visible.size.height = max(0, tab.frame.minY - visible.minY)
                }
                return visible
            }

            func reveal(_ element: XCUIElement, named name: String) {
                XCTAssertTrue(element.waitForExistence(timeout: 10), "\(name) should exist")
                for _ in 0..<20 {
                    let visible = viewport()
                    if visible.contains(element.frame) && element.isHittable { return }
                    if element.frame.midY < visible.midY { scroll.swipeDown(velocity: .slow) }
                    else { scroll.swipeUp(velocity: .slow) }
                }
                XCTAssertTrue(viewport().contains(element.frame) && element.isHittable,
                              "The complete \(name) should be reachable in the detail viewport")
            }

            func captureLeaf(_ element: XCUIElement, named name: String) {
                reveal(element, named: name)
                VisualAudit.capture("Personal Records maximum AX \(name)")
                addScreenshotAttachment(named: "Personal Records maximum AX \(name)")
            }

            let heading = app.staticTexts["activity-personal-records-best-heading"].firstMatch
            reveal(heading, named: "current best heading")
            XCTAssertEqual(heading.label, "Current Best")
            let maximumTraits = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge)
            let headingLine = UIFont.preferredFont(forTextStyle: .headline, compatibleWith: maximumTraits).lineHeight
            XCTAssertLessThanOrEqual(heading.frame.height, headingLine * 2 + 1,
                                     "Current Best should use at most two headline lines")
            let newBadge = app.staticTexts["activity-personal-records-best-new"].firstMatch
            reveal(newBadge, named: "new record badge")
            XCTAssertEqual(newBadge.label, "NEW")
            let badgeLine = UIFont.preferredFont(forTextStyle: .caption2, compatibleWith: maximumTraits).lineHeight
            XCTAssertLessThanOrEqual(newBadge.frame.height, badgeLine + 2 * 4 + 1,
                                     "NEW should remain on one readable line")
            VisualAudit.capture("Personal Records maximum AX best heading and new badge")
            addScreenshotAttachment(named: "Personal Records maximum AX best heading and new badge")

            let best = app.staticTexts["activity-personal-records-best-value"].firstMatch
            XCTAssertTrue(best.waitForExistence(timeout: 10))
            XCTAssertFalse(best.label.isEmpty)
            captureLeaf(best, named: "best value")
            let share = app.buttons["activity-personal-records-share-button"].firstMatch
            reveal(share, named: "Share")
            XCTAssertGreaterThanOrEqual(share.frame.width, 44, "Share must have a 44-point target")
            XCTAssertGreaterThanOrEqual(share.frame.height, 44, "Share must have a 44-point target")
            VisualAudit.capture("Personal Records maximum AX Share")
            addScreenshotAttachment(named: "Personal Records maximum AX Share")

            let periodMenu = app.buttons[AXID.activityPersonalRecordsPeriodPicker].firstMatch
            reveal(periodMenu, named: "period menu")
            XCTAssertGreaterThanOrEqual(periodMenu.frame.height, 44)
            XCTAssertGreaterThanOrEqual(periodMenu.frame.width, 44)
            let range = app.staticTexts["activity-personal-records-chart-range"].firstMatch
            XCTAssertTrue(range.waitForExistence(timeout: 10))
            let defaultRange = range.label
            let originalBest = best.label
            XCTAssertFalse(defaultRange.isEmpty)
            XCTAssertEqual(periodMenu.value as? String, "6M")
            VisualAudit.capture("Personal Records maximum AX period menu")
            addScreenshotAttachment(named: "Personal Records maximum AX period menu")
            var previousRange = defaultRange
            for period in ["D", "W", "M", "Y", "6M"] {
                reveal(periodMenu, named: "period menu")
                periodMenu.tap()
                let option = app.buttons["activity-personal-records-period-\(period)"].firstMatch
                XCTAssertTrue(option.waitForExistence(timeout: 5), "\(period) menu choice should exist")
                option.tap()
                let changed = XCTNSPredicateExpectation(
                    predicate: NSPredicate(format: "label != %@", previousRange), object: range
                )
                XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 10), .completed,
                               "The selected period should update its actual date range")
                XCTAssertEqual(periodMenu.value as? String, period)
                XCTAssertEqual(best.label, originalBest, "Period selection must preserve the all-time best")
                previousRange = range.label
            }
            XCTAssertEqual(range.label, defaultRange, "Returning to 6M restores its original date range")
            captureLeaf(app.descendants(matching: .any)["personal-records-timeline-latest-value"].firstMatch,
                        named: "timeline latest value")
            captureLeaf(app.descendants(matching: .any)["activity-personal-records-timeline-plot"].firstMatch,
                        named: "timeline plot and axes")
            captureLeaf(app.staticTexts["activity-personal-records-reward-level"].firstMatch,
                        named: "reward level")
            captureLeaf(app.staticTexts["activity-personal-records-reward-points"].firstMatch,
                        named: "reward points")
            reveal(app.descendants(matching: .any)["activity-personal-records-level-progress"].firstMatch,
                   named: "level progress")
            let badgesScroll = app.scrollViews["activity-personal-records-badges-scroll"].firstMatch
            reveal(badgesScroll, named: "badge trophy viewport")
            let badgeName = app.staticTexts["activity-personal-records-badge-name-badge-10-prs"].firstMatch
            XCTAssertTrue(badgeName.waitForExistence(timeout: 10), "PR Collector badge should exist")
            for _ in 0..<8 {
                let visible = badgesScroll.frame.intersection(viewport())
                let target = badgeName.frame
                if !visible.isEmpty && !target.isEmpty && visible.contains(target) { break }
                guard visible.width > 44, !target.isEmpty else { break }
                let displacement: CGFloat
                if target.minX < visible.minX {
                    displacement = min(max(visible.minX - target.minX + 12, 1), visible.width * 0.35)
                } else if target.maxX > visible.maxX {
                    displacement = -min(max(target.maxX - visible.maxX + 12, 1), visible.width * 0.35)
                } else {
                    break
                }
                let origin = badgesScroll.frame.origin
                let start = badgesScroll.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: visible.midX - origin.x, dy: visible.midY - origin.y))
                let end = badgesScroll.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: visible.midX + displacement - origin.x,
                                         dy: visible.midY - origin.y))
                start.press(forDuration: 0.05, thenDragTo: end)
            }
            let badgeViewport = badgesScroll.frame.intersection(viewport())
            XCTAssertEqual(badgeName.label, "PR Collector")
            XCTAssertFalse(badgeName.frame.isEmpty)
            // Retain complete containment with a bounded subpoint tolerance.
            // The prior rounded AX dump does not establish the exact edge mismatch.
            XCTAssertTrue(!badgeViewport.isEmpty && badgeViewport.insetBy(dx: -0.5, dy: -0.5).contains(badgeName.frame),
                          "The complete actual badge name must fit the visible trophy viewport (0.5pt edge tolerance)")
            VisualAudit.capture("Personal Records maximum AX badge PR Collector")
            addScreenshotAttachment(named: "Personal Records maximum AX badge PR Collector")

            let titlePrefix = "activity-personal-records-achievement-title-"
            let firstTitle = app.staticTexts.matching(
                NSPredicate(format: "identifier BEGINSWITH %@", titlePrefix)
            ).firstMatch
            let empty = app.staticTexts["activity-personal-records-history-empty"].firstMatch
            // Revealing the section lets lazy accessibility children be materialized before choosing a branch.
            let history = app.descendants(matching: .any)[AXID.activityPersonalRecordsAchievementHistory].firstMatch
            for _ in 0..<20 where !firstTitle.exists && !empty.exists { scroll.swipeUp(velocity: .slow) }
            XCTAssertTrue(history.exists)
            if firstTitle.exists {
                let eventID = String(firstTitle.identifier.dropFirst(titlePrefix.count))
                XCTAssertFalse(eventID.isEmpty)
                captureLeaf(firstTitle, named: "history event title")
                captureLeaf(app.staticTexts["activity-personal-records-achievement-detail-\(eventID)"].firstMatch,
                            named: "history event detail")
                let firstDay = dayHeaders.firstMatch
                captureLeaf(firstDay, named: "history day group")
                addScreenshotAttachment(named: "R13-screen")
            } else {
                XCTAssertTrue(empty.waitForExistence(timeout: 5), "History should show an event or its real empty state")
                XCTAssertFalse(empty.label.isEmpty)
                captureLeaf(empty, named: "history empty state")
            }
        }
    }

    func testVisualAuditRewardExplanation() throws {
        try verifyRewardExplanation(maxText: false)
    }

    func testRewardExplanationAtMaximumAccessibilityTextSize() throws {
        try verifyRewardExplanation(maxText: true)
    }

    private func verifyRewardExplanation(maxText: Bool) throws {
        var configuration = launchConfiguration
        configuration.additionalArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if maxText {
            configuration.additionalArguments += ["--ui-test-style", "dark", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        launchApp(with: configuration)
        openActivityDetail(sectionIdentifier: AXID.activitySectionPR,
                           destinationIdentifier: AXID.activityPersonalRecordsDetailScreen, maxSwipes: 24)
        let info = app.buttons["activity-personal-records-reward-info"].firstMatch
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("activity-personal-records-reward-info", maxSwipes: 30))
        XCTAssertTrue(info.isHittable); info.tap()
        let sheet = app.scrollViews["activity-personal-records-reward-info-sheet"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        VisualAudit.capture("Reward info sheet")
        let window = app.windows.firstMatch
        let handles = app.buttons.matching(NSPredicate(format: "label IN %@", ["Sheet Grabber", "Sheet grabber", "시트 손잡이"]))
        XCTAssertEqual(handles.count, 1)
        let handle = handles.element(boundBy: 0)
        XCTAssertTrue(handle.exists && handle.isHittable && window.frame.contains(handle.frame))
        func viewport() -> CGRect {
            let visible = sheet.frame.intersection(window.frame)
            let handleOverlap = visible.intersection(handle.frame)
            guard !handleOverlap.isNull && !handleOverlap.isEmpty else { return visible }
            let top = max(visible.minY, handleOverlap.maxY)
            return CGRect(x: visible.minX, y: top, width: visible.width, height: max(0, visible.maxY - top))
        }
        func drag(_ dy: CGFloat, startY: CGFloat? = nil) {
            let rect = viewport()
            XCTAssertFalse(rect.isNull || rect.isEmpty)
            let start = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
                dx: rect.midX - window.frame.minX, dy: (startY ?? rect.midY) - window.frame.minY))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: dy)))
        }
        func read(_ text: String, index: Int) {
            let item = sheet.staticTexts.matching(NSPredicate(format: "label == %@", text)).firstMatch
            for _ in 0..<30 {
                if item.exists && !item.frame.isEmpty { break }
                drag(-viewport().height * 0.18)
            }
            XCTAssertTrue(item.exists && item.label == text && !item.frame.isEmpty, "Missing full exact text")
            func widthFits() -> Bool {
                let v = viewport(), f = item.frame
                return !v.isNull && !v.isEmpty && f.minX >= v.minX && f.maxX <= v.maxX
            }
            XCTAssertTrue(widthFits(), "Text must fit sheet width")
            // Small remaining clearance cannot absorb a full proven reading step.
            // Read those leaves through overlapping intervals, as for tall text.
            if item.frame.height + 2 * viewport().height * 0.18 <= viewport().height {
                for _ in 0..<30 where !viewport().contains(item.frame) {
                    let v = viewport(), f = item.frame
                    let error = f.minY < v.minY ? v.minY - f.minY : v.maxY - f.maxY
                    let readStep = v.height * 0.18
                    drag(error > 0 ? readStep : -readStep)
                }
                XCTAssertTrue(widthFits() && viewport().contains(item.frame), "Short text must fit viewport")
            } else {
                for _ in 0..<30 where !(item.frame.minY >= viewport().minY && item.frame.minY < viewport().maxY) {
                    let v = viewport(), error = v.minY + 4 - item.frame.minY
                    let readStep = v.height * 0.18
                    drag(error > 0 ? readStep : -readStep)
                }
                XCTAssertTrue(widthFits() && item.frame.minY >= viewport().minY && item.frame.minY < viewport().maxY)
                VisualAudit.capture("A21 tall text \(index) top \(maxText ? "MAX" : "normal")")
                var reached = item.frame.maxY <= viewport().maxY
                for _ in 0..<30 where !reached {
                    let beforeFrame = item.frame, before = beforeFrame.intersection(viewport())
                    XCTAssertFalse(before.isEmpty)
                    let beforeEnd = before.maxY - beforeFrame.minY
                    // Start on the visible text interval, then verify actual progress.
                    drag(-viewport().height * 0.18, startY: before.midY)
                    let afterFrame = item.frame, after = afterFrame.intersection(viewport())
                    XCTAssertFalse(after.isEmpty); XCTAssertTrue(widthFits())
                    XCTAssertLessThanOrEqual(after.minY - afterFrame.minY, beforeEnd + 1)
                    XCTAssertGreaterThan(after.maxY - afterFrame.minY, beforeEnd + 1)
                    reached = afterFrame.maxY <= viewport().maxY && !after.isEmpty
                }
                XCTAssertTrue(reached, "Tall text bottom must be readable")
                VisualAudit.capture("A21 tall text \(index) bottom \(maxText ? "MAX" : "normal")")
            }
        }
        let texts = [
            "How Rewards Work", "Levels",
            "Earn points for new distance, step, or duration milestones and new cardio personal records. Every 200 points raises your level.",
            "Badges", "Unlock badges by hitting milestones: PR counts, volume targets, workout streaks, and more.",
            "Personal Records", "View strength bests (1RM, rep max, volume) and cardio bests (pace, distance, duration). New cardio personal records earn points.",
            "Milestones", "Reach a new distance, step, or duration milestone to earn bonus points. Workout days can unlock badges."
        ]
        for (i, text) in texts.enumerated() { read(text, index: i) }
        VisualAudit.capture("A21 reward final text \(maxText ? "MAX" : "normal")")
        // The product has only the medium detent; do not attempt expansion.
        XCTAssertTrue(handle.exists && handle.isHittable && window.frame.contains(handle.frame))
        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: handle.frame.midX - window.frame.minX, dy: window.frame.height - 4))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: XCUIGestureVelocity(rawValue: 1000), thenHoldForDuration: 0)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.scrollViews[AXID.activityPersonalRecordsDetailScreen].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(info.waitForExistence(timeout: 5))
        VisualAudit.capture("A21 reward dismissed \(maxText ? "MAX" : "normal")")
    }

    func testPersonalRecordsPaceHistoryShowsWorkoutsInMonth() throws {
        openActivityDetail(
            sectionIdentifier: AXID.activitySectionPR,
            destinationIdentifier: AXID.activityPersonalRecordsDetailScreen,
            maxSwipes: 24
        )

        let paceChip = app.buttons["activity-personal-records-kind-fastestPace"].firstMatch
        XCTAssertTrue(paceChip.waitForExistence(timeout: 10))
        let chipBar = app.scrollViews["activity-personal-records-chip-bar"].firstMatch
        XCTAssertTrue(chipBar.waitForExistence(timeout: 5))
        for _ in 0..<6 where !paceChip.isHittable { chipBar.swipeLeft() }
        XCTAssertTrue(paceChip.isHittable)
        paceChip.tap()
        let best = app.staticTexts["activity-personal-records-best-value"].firstMatch
        XCTAssertTrue(best.waitForExistence(timeout: 10), "The selected pace should have an all-time best")
        let allTimeBest = best.label
        XCTAssertFalse(allTimeBest.isEmpty)

        let scroll = app.scrollViews[AXID.activityPersonalRecordsDetailScreen].firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        let sixMonths = app.buttons["activity-personal-records-period-6M"].firstMatch
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("activity-personal-records-period-6M", maxSwipes: 8))
        sixMonths.tap()
        XCTAssertTrue(sixMonths.isSelected)
        let hero = app.descendants(matching: .any)["activity-personal-records-current-best"].firstMatch
        XCTAssertTrue(hero.waitForExistence(timeout: 5))
        for _ in 0..<12 where !scroll.frame.intersection(app.windows.firstMatch.frame).contains(hero.frame) {
            if hero.frame.midY < scroll.frame.midY { scroll.swipeDown(velocity: .slow) }
            else { scroll.swipeUp(velocity: .slow) }
        }
        XCTAssertTrue(scroll.frame.intersection(app.windows.firstMatch.frame).contains(hero.frame),
                      "The normal-size canonical hero should be fully visible")
        VisualAudit.capture("Personal Records A10 fastest pace six-month hero")
        addScreenshotAttachment(named: "Personal Records A10 fastest pace six-month hero")

        XCTAssertTrue(app.scrollToHittableElementIfNeeded("activity-personal-records-period-D", maxSwipes: 8))
        let range = app.staticTexts["activity-personal-records-chart-range"].firstMatch
        XCTAssertTrue(range.waitForExistence(timeout: 5))
        var dayRange = ""
        for period in ["D", "W", "M", "6M", "Y"] {
            let control = app.buttons["activity-personal-records-period-\(period)"].firstMatch
            XCTAssertTrue(control.waitForExistence(timeout: 5), "The \(period) period should be available")
            control.tap()
            XCTAssertTrue(control.isSelected, "The \(period) period should become selected")
            XCTAssertEqual(best.label, allTimeBest, "Changing chart period must not change the all-time best")
            XCTAssertFalse(range.label.isEmpty, "The selected period should show its date range")
            if period == "D" { dayRange = range.label }
            if period == "M" { XCTAssertNotEqual(range.label, dayRange, "Day and month ranges should differ") }
        }
        let month = app.buttons["activity-personal-records-period-M"].firstMatch
        month.tap()

        let pacePoint = app.descendants(matching: .any)["personal-records-timeline-latest-value"].firstMatch
        XCTAssertTrue(pacePoint.waitForExistence(timeout: 10),
                      "A recent workout pace should appear in the monthly chart")
        VisualAudit.capture("Personal Records pace history")

        let rewardInfo = app.buttons["activity-personal-records-reward-info"].firstMatch
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("activity-personal-records-reward-info", maxSwipes: 16),
                      "The seeded reward progress should be reachable")
        XCTAssertTrue(rewardInfo.isHittable)
        VisualAudit.capture("Personal Records A10 reward progress")
        addScreenshotAttachment(named: "Personal Records A10 reward progress")

        let historyID = AXID.activityPersonalRecordsAchievementHistory
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(historyID, maxSwipes: 20),
                      "Achievement history should be reachable")
        let history = app.descendants(matching: .any)[historyID].firstMatch
        XCTAssertTrue(history.isHittable)
        VisualAudit.capture("Personal Records A10 achievement history")
        addScreenshotAttachment(named: "Personal Records A10 achievement history")

        tapBackButton()
        ensureActivityRoot()
    }

    func testConsistencyDetailShowsCalendarAndHistorySections() throws {
        try assertSeededConsistencyDetail(maxText: false)
    }

    func testConsistencyDetailAtMaximumAccessibilityTextSize() throws {
        try assertSeededConsistencyDetail(maxText: true)
    }

    private func assertSeededConsistencyDetail(maxText: Bool) throws {
        // TestDataSeeder: manual 30/40/50 minute records on today and the two
        // preceding days. SimulatorAdvancedMockData: qualifying workouts on
        // days 1, 2, 4, 6, 8, 11, 15, 18, 21 and 25 before the reference date.
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let qualifyingOffsets = [0, 1, 2, 4, 6, 8, 11, 15, 18, 21, 25]
        let dates = try qualifyingOffsets.map { offset in
            try XCTUnwrap(calendar.date(byAdding: .day, value: -offset, to: today))
        }
        let monthCount = dates.filter { calendar.isDate($0, equalTo: today, toGranularity: .month) }.count
        let start = try XCTUnwrap(calendar.date(byAdding: .day, value: -2, to: today))
        func dateFormats(_ date: Date) -> [String] {
            [DateFormatter.Style.medium, .long, .full].map { style in
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US")
                formatter.calendar = calendar
                formatter.timeZone = calendar.timeZone
                formatter.dateStyle = style
                formatter.timeStyle = .none
                return formatter.string(from: date)
            }
        }

        var configuration = launchConfiguration
        configuration.additionalArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        if maxText {
            configuration.additionalArguments.append(contentsOf: [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
            ])
        }
        launchApp(with: configuration)
        openActivityDetail(
            sectionIdentifier: AXID.activitySectionConsistency,
            destinationIdentifier: AXID.activityConsistencyDetailScreen,
            maxSwipes: maxText ? 28 : 10
        )
        let scroll = app.scrollViews[AXID.activityConsistencyDetailScreen].firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 15))

        func visibleContent() -> CGRect {
            let base = scroll.frame.intersection(app.windows.firstMatch.frame)
            var top = base.minY
            var bottom = base.maxY
            let navigation = app.navigationBars.firstMatch
            if navigation.exists && !navigation.frame.isEmpty && navigation.frame.intersects(base)
                && navigation.frame.midY < base.midY {
                top = min(bottom, max(top, navigation.frame.maxY))
            }
            let tabBar = app.tabBars.firstMatch
            if tabBar.exists && !tabBar.frame.isEmpty && tabBar.frame.intersects(base)
                && tabBar.frame.midY > base.midY {
                bottom = max(top, min(bottom, tabBar.frame.minY))
            }
            return CGRect(x: base.minX, y: top + 2,
                          width: max(0, base.width), height: max(0, bottom - top - 4))
        }

        func visible(_ identifier: String) -> XCUIElement {
            let element = app.descendants(matching: .any)[identifier].firstMatch
            let dayPrefix = "activity-consistency-day-"
            let requestedDay = identifier.hasPrefix(dayPrefix)
                ? Int(identifier.dropFirst(dayPrefix.count).prefix { $0.isNumber }) : nil
            for _ in 0..<24 {
                let viewport = visibleContent()
                let horizontal = app.scrollViews["activity-consistency-calendar-horizontal"].firstMatch
                let dayViewport = maxText && requestedDay != nil && horizontal.exists
                    ? viewport.intersection(horizontal.frame) : viewport
                if element.exists && !element.frame.isEmpty && dayViewport.contains(element.frame) { break }
                if element.exists && element.frame.maxY > viewport.maxY {
                    scroll.swipeUp(velocity: .slow)
                } else if element.exists && element.frame.minY < viewport.minY {
                    scroll.swipeDown(velocity: .slow)
                } else if maxText, requestedDay != nil, horizontal.exists,
                          !element.frame.isEmpty, !dayViewport.isEmpty {
                    let target = element.frame
                    let overflow = target.minX < dayViewport.minX
                        ? dayViewport.minX - target.minX + 12 : target.maxX - dayViewport.maxX + 12
                    let distance = min(max(overflow, 1), dayViewport.width * 0.35)
                    let start = horizontal.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
                        .withOffset(CGVector(dx: dayViewport.midX - horizontal.frame.minX,
                                             dy: target.midY - horizontal.frame.minY))
                    let delta = target.minX < dayViewport.minX ? distance : -distance
                    start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: delta, dy: 0)))
                } else if !element.exists, let requestedDay {
                    // LazyVGrid may not expose offscreen cells until their row is revealed.
                    let cells = app.descendants(matching: .any).matching(
                        NSPredicate(format: "identifier BEGINSWITH %@", dayPrefix)
                    ).allElementsBoundByIndex
                    let days = cells.compactMap { cell in
                        Int(cell.identifier.dropFirst(dayPrefix.count).prefix { $0.isNumber })
                    }
                    if let first = days.min(), requestedDay < first {
                        scroll.swipeDown(velocity: .slow)
                    } else {
                        scroll.swipeUp(velocity: .slow)
                    }
                } else {
                    scroll.swipeUp(velocity: .slow)
                }
            }
            XCTAssertTrue(element.waitForExistence(timeout: 15), "Missing \(identifier)")
            let viewport = visibleContent()
            let horizontal = app.scrollViews["activity-consistency-calendar-horizontal"].firstMatch
            if maxText && requestedDay != nil {
                XCTAssertTrue(horizontal.exists, "Calendar horizontal scroll should exist at maximum text")
            }
            let visibleFrame = maxText && requestedDay != nil && horizontal.exists
                ? viewport.intersection(horizontal.frame) : viewport
            XCTAssertFalse(element.frame.isEmpty, "Empty frame: \(identifier)")
            XCTAssertTrue(visibleFrame.contains(element.frame), "Not fully visible: \(identifier)")
            return element
        }

        XCTAssertEqual(visible("activity-consistency-current-value").label, "3")
        XCTAssertEqual(visible("activity-consistency-best-value").label, "3")
        VisualAudit.capture("A11 consistency current and best \(maxText ? "MAX" : "normal")")
        let day = calendar.component(.day, from: today)
        let todayCell = visible("activity-consistency-day-\(day)-workout-today")
        XCTAssertTrue(dateFormats(today).contains(todayCell.label), todayCell.label)
        XCTAssertEqual(todayCell.value as? String, "Workout")
        if maxText { VisualAudit.capture("A11 consistency today calendar MAX") }
        let monthDays = try XCTUnwrap(calendar.range(of: .day, in: .month, for: today))
        let usedDays = Set(dates.filter { calendar.isDate($0, equalTo: today, toGranularity: .month) }
            .map { calendar.component(.day, from: $0) })
        if maxText {
            let targetDay = 28 // Present in every calendar month and always two digits.
            var components = calendar.dateComponents([.year, .month], from: today)
            components.day = targetDay
            let targetDate = try XCTUnwrap(calendar.date(from: components))
            let suffix = usedDays.contains(targetDay) ? "workout" : "nonqualifying"
            let todaySuffix = targetDay == day ? "-today" : ""
            let cell = visible("activity-consistency-day-\(targetDay)-\(suffix)\(todaySuffix)")
            XCTAssertTrue(dateFormats(targetDate).contains(cell.label), cell.label)
            let traits = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge)
            let caption = UIFont.preferredFont(forTextStyle: .caption2, compatibleWith: traits)
            let digits = UIFont.monospacedDigitSystemFont(ofSize: caption.pointSize, weight: .regular)
            let requiredWidth = ("28" as NSString).size(withAttributes: [.font: digits]).width
            XCTAssertGreaterThanOrEqual(cell.frame.width + 0.5, requiredWidth,
                                        "Both day digits should fit in the seven-column cell")
            // The day Text has four points of vertical padding on each side.
            XCTAssertLessThanOrEqual(cell.frame.height, max(28, ceil(caption.lineHeight + 8)) + 1,
                                     "The two-digit day should occupy one caption line")
            VisualAudit.capture("A11 consistency two-digit day MAX")
        }
        if let missedDay = monthDays.first(where: { $0 < day && !usedDays.contains($0) }) {
            var components = calendar.dateComponents([.year, .month], from: today)
            components.day = missedDay
            let missedDate = try XCTUnwrap(calendar.date(from: components))
            let missedCell = visible("activity-consistency-day-\(missedDay)-nonqualifying")
            XCTAssertTrue(dateFormats(missedDate).contains(missedCell.label), missedCell.label)
            XCTAssertEqual(missedCell.value as? String, "No workout of 20 minutes or more")
        }
        if let futureDay = monthDays.first(where: { $0 > day }) {
            let futureCell = visible("activity-consistency-day-\(futureDay)-nonqualifying")
            XCTAssertEqual(futureCell.value as? String ?? "", "")
        }
        XCTAssertEqual(visible("activity-consistency-month-progress").label, "\(monthCount)/16")
        VisualAudit.capture("A11 consistency calendar and progress \(maxText ? "MAX" : "normal")")
        let days = visible("activity-consistency-history-days-0")
        XCTAssertTrue(days.label.contains("3"), "Latest streak should span the three seeded days")
        let range = visible("activity-consistency-history-dates-0")
        XCTAssertTrue(dateFormats(start).contains { range.label.contains($0) }, range.label)
        XCTAssertTrue(dateFormats(today).contains { range.label.contains($0) }, range.label)
        VisualAudit.capture("A11 consistency latest history \(maxText ? "MAX" : "normal")")
        XCTAssertFalse(app.descendants(matching: .any)[AXID.activityConsistencyEmptyState].firstMatch.exists)
        tapBackButton()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.activityToolbarAdd].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(calendar.isDateInToday(today), "Seed and assertions must stay on the same local day")
    }

    func testImportedRunInspectorSurvivesPartialDismissalAndReopens() throws {
        let compact = app.windows.firstMatch.horizontalSizeClass == .compact
        openExerciseViewFromRecentWorkouts()
        let rowID = "exercise-row-mock-workout-running-tempo"
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(rowID, maxSwipes: 8))
        let row = app.buttons[rowID].firstMatch
        row.auditTap()

        let detail = app.scrollViews[AXID.healthkitWorkoutDetailScreen].firstMatch
        let done = app.buttons["exercise-inspector-close"].firstMatch
        let journey = app.buttons["cardio-atlas-journey"].firstMatch
        XCTAssertTrue(journey.waitForExistence(timeout: 10), "Wait for Atlas history to populate")
        XCTAssertTrue(detail.isHittable, "Imported workout content should be reachable")
        XCTAssertTrue(done.wait(for: \.isHittable, toEqual: true, timeout: 5),
                      "The inspector close control should be reachable")

        let edit = app.buttons["healthkit-workout-edit-title"].firstMatch
        func sheetHeader() -> XCUICoordinate {
            done.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .withOffset(CGVector(dx: (edit.frame.midX - done.frame.midX) / 2, dy: 0))
        }
        let sideToolbar = app.toolbars
            .containing(.button, identifier: "exercise-inspector-close")
            .containing(.button, identifier: "healthkit-workout-edit-title")
            .firstMatch
        let bar = app.navigationBars["Tempo Run"].firstMatch
        let closePoint = CGPoint(x: done.frame.midX, y: done.frame.midY)
        // The Duo cover display places native toolbar actions in its system rail.
        let usesSideToolbar = compact && sideToolbar.exists && bar.exists && !bar.frame.contains(closePoint)
        if usesSideToolbar {
            XCTAssertTrue(edit.isHittable)
            XCTAssertEqual(done.frame.midX, edit.frame.midX, accuracy: 4)
            XCTAssertLessThan(done.frame.midY, edit.frame.midY)
        } else if compact {
            XCTAssertTrue(edit.isHittable)
            XCTAssertEqual(done.frame.midY, edit.frame.midY, accuracy: 4)
            let header = sheetHeader()
            header.press(forDuration: 0.15, thenDragTo: header.withOffset(CGVector(dx: 0, dy: 32)),
                         withVelocity: .slow, thenHoldForDuration: 0.4)
            XCTAssertTrue(detail.isHittable && done.isHittable, "A partial drag must keep the detail visible")
            XCTAssertTrue(bar.exists)
            XCTAssertTrue(bar.frame.contains(CGPoint(x: done.frame.midX, y: done.frame.midY)),
                          "The close action should remain in the workout navigation bar")
        } else {
            XCTAssertGreaterThanOrEqual(done.frame.minY, detail.frame.maxY)
        }
        addScreenshotAttachment(named: "W28 imported run after loading")
        done.auditTap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        XCTAssertTrue(row.isHittable)
        addScreenshotAttachment(named: "W01 after closing imported run")
        row.auditTap()
        XCTAssertTrue(detail.waitForExistence(timeout: 8) && detail.isHittable)
        XCTAssertTrue(done.isHittable)
        if compact && !usesSideToolbar {
            let header = sheetHeader()
            header.press(forDuration: 0.1, thenDragTo: header.withOffset(CGVector(dx: 0, dy: app.frame.height * 0.65)))
        } else {
            done.auditTap()
        }
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        XCTAssertTrue(row.isHittable, "Closing should return to the selected workout in the list")
    }

    func testRecentWorkoutsSeeAllOpensExerciseHistory() throws {
        openExerciseViewFromRecentWorkouts()

        XCTAssertTrue(
            app.scrollToElementIfNeeded(AXID.exerciseRow(Fixture.benchPressID), maxSwipes: 8),
            "Bench Press row should be reachable in Exercise screen"
        )
        let benchPressRow = app.descendants(matching: .any)[AXID.exerciseRow(Fixture.benchPressID)].firstMatch
        XCTAssertTrue(benchPressRow.waitForExistence(timeout: 8), "Bench Press row should exist in Exercise screen")
        benchPressRow.auditTap()

        let historyLink = app.descendants(matching: .any)[AXID.exerciseSessionViewHistory].firstMatch
        let inspectorClose = app.buttons["exercise-inspector-close"].firstMatch
        XCTAssertTrue(inspectorClose.waitForExistence(timeout: 5), "Selected workout inspector should expose Done\n\(app.debugDescription)")
        XCTAssertTrue(inspectorClose.isHittable, "Workout inspector Done should be reachable\n\(app.debugDescription)")
        inspectorClose.auditTap()
        let inspectorDismissed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: inspectorClose
        )
        XCTAssertEqual(XCTWaiter.wait(for: [inspectorDismissed], timeout: 5), .completed,
                       "Done should close the selected workout inspector")
        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.exerciseViewScreen].firstMatch.waitForExistence(timeout: 5),
            "Closing the inspector should return to the workout list"
        )
        XCTAssertTrue(
            app.scrollToHittableElementIfNeeded(AXID.exerciseRow(Fixture.benchPressID), maxSwipes: 8),
            "The selected workout should remain accessible after closing its inspector"
        )
        benchPressRow.auditTap()
        let detailScroll = app.scrollViews["exercise-session-detail-scroll"].firstMatch
        XCTAssertTrue(detailScroll.waitForExistence(timeout: 5), "Selected workout details should appear\n\(app.debugDescription)")
        let workoutBars = app.navigationBars.matching(NSPredicate(
            format: "identifier IN %@", [Fixture.benchPressLocalizedName, "Barbell Bench Press", "バーベルベンチプレス"]
        ))
        XCTAssertTrue(workoutBars.firstMatch.waitForExistence(timeout: 5),
                      "The navigation title must show the recorded exercise")
        addScreenshotAttachment(named: "W27 native workout title")
        for _ in 0..<6 where !historyLink.isHittable { detailScroll.swipeUp() }
        XCTAssertTrue(historyLink.exists && historyLink.isHittable,
                      "Reopening the same workout should make its history reachable\n\(app.debugDescription)")
        historyLink.auditTap()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.exerciseHistoryScreen].firstMatch.waitForExistence(timeout: 10),
            "Exercise history screen should open"
        )
        if app.windows.firstMatch.horizontalSizeClass == .compact {
            let historyBar = workoutBars.containing(.button, identifier: "exercise-history-close").firstMatch
            XCTAssertTrue(historyBar.waitForExistence(timeout: 5), "Exercise history should use the same workout name")
        }
        addScreenshotAttachment(named: "W26 native history title")
    }

    func testVisualAuditExerciseHistoryFromSelectedWorkout() throws {
        openExerciseViewFromRecentWorkouts()
        XCTAssertTrue(app.scrollToElementIfNeeded(AXID.exerciseRow(Fixture.benchPressID), maxSwipes: 8))
        app.descendants(matching: .any)[AXID.exerciseRow(Fixture.benchPressID)].firstMatch.auditTap()

        let historyLink = app.descendants(matching: .any)[AXID.exerciseSessionViewHistory].firstMatch
        let detailScroll = app.scrollViews["exercise-session-detail-scroll"].firstMatch
        XCTAssertTrue(detailScroll.waitForExistence(timeout: 5))
        for _ in 0..<8 where !historyLink.isHittable { detailScroll.swipeUp() }
        XCTAssertTrue(historyLink.exists && historyLink.isHittable)
        historyLink.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.exerciseHistoryScreen].firstMatch
            .waitForExistence(timeout: 10))
    }

    func testQuickStartPickerShowsDetailAndSearchResults() throws {
        openQuickStartPicker()

        XCTAssertTrue(app.fillTextInput(AXID.pickerSearchField, with: "Bench Press"), "Picker search should accept Bench Press")
        dismissSearchKeyboardIfPresent()

        let detailButton = app.descendants(matching: .any)[AXID.pickerExerciseDetailButton(Fixture.benchPressID)].firstMatch
        XCTAssertTrue(
            app.scrollToHittablePickerElementIfNeeded(AXID.pickerExerciseDetailButton(Fixture.benchPressID), maxSwipes: 8),
            "Bench Press detail button should be reachable after search"
        )
        XCTAssertTrue(detailButton.waitForExistence(timeout: 8), "Bench Press detail button should exist")
        detailButton.auditTap()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.exerciseDetailScreen].firstMatch.waitForExistence(timeout: 8),
            "Exercise detail sheet should appear"
        )

        let closeButton = app.descendants(matching: .any)[AXID.exerciseDetailClose].firstMatch
        XCTAssertTrue(closeButton.waitForExistence(timeout: 5), "Detail close button should exist")
        closeButton.auditTap()

        XCTAssertTrue(app.fillTextInput(AXID.pickerSearchField, with: "Deadlift"), "Picker search should accept Deadlift")
        dismissSearchKeyboardIfPresent()

        let resultRow = app.descendants(matching: .any)[AXID.pickerExerciseRow(Fixture.deadliftID)].firstMatch
        XCTAssertTrue(
            app.scrollToHittablePickerElementIfNeeded(AXID.pickerExerciseRow(Fixture.deadliftID), maxSwipes: 8),
            "Deadlift result should be reachable after search"
        )
        XCTAssertTrue(resultRow.waitForExistence(timeout: 8), "Deadlift result should appear after search")
    }

    func testRecommendedRoutineCardOpensExerciseStart() throws {
        ensureActivityRoot()
        XCTAssertTrue(
            app.scrollToElementIfNeeded(AXID.activityRecommendedRoutineCard, maxSwipes: 8),
            "Recommended routine card should be reachable"
        )

        let recommendationCard = app.descendants(matching: .any)[AXID.activityRecommendedRoutineCard].firstMatch
        XCTAssertTrue(recommendationCard.waitForExistence(timeout: 8), "Recommended routine card should exist")
        recommendationCard.auditTap()

        let strengthStart = app.descendants(matching: .any)[AXID.exerciseStartScreen].firstMatch
        let cardioStart = app.descendants(matching: .any)[AXID.cardioStartScreen].firstMatch
        XCTAssertTrue(
            strengthStart.waitForExistence(timeout: 3) || cardioStart.waitForExistence(timeout: 7),
            "Tapping a recommended routine should open the appropriate start flow"
        )
    }

    func testActivityAIWorkoutBuilderOpensTemplateForm() throws {
        ensureActivityRoot()
        XCTAssertTrue(
            app.scrollToElementIfNeeded(AXID.activityAIWorkoutBuilder, maxSwipes: 10),
            "AI Workout Builder entry should be reachable from Activity"
        )

        let builderEntry = app.descendants(matching: .any)[AXID.activityAIWorkoutBuilder].firstMatch
        XCTAssertTrue(builderEntry.waitForExistence(timeout: 8), "AI Workout Builder entry should exist")
        builderEntry.auditTap()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.templateFormScreen].firstMatch.waitForExistence(timeout: 8),
            "Template form should open from Activity AI builder entry"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.templateFormAIPrompt].firstMatch.waitForExistence(timeout: 5),
            "Template form should expose the AI prompt field in create mode"
        )
    }

    func testCrunchCanAddAndRemoveWeightDuringSession() throws {
        openExerciseSingleExercisePicker()
        startQuickStartExerciseFromDetail(search: "Crunch", exerciseID: "crunch")
        let toggle = app.buttons["workout-session-toggle-weight"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        let unit = app.buttons["workout-weight-unit-button"].firstMatch
        XCTAssertTrue(unit.waitForExistence(timeout: 5))
        if unit.label.uppercased().contains("LB") { unit.tap() }
        XCTAssertFalse(app.textFields[AXID.workoutSessionField("kg")].exists)
        toggle.tap()
        let weight = app.textFields[AXID.workoutSessionField("kg")].firstMatch
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        XCTAssertTrue(app.fillTextInput(AXID.workoutSessionField("kg"), with: "10"))
        XCTAssertEqual(weight.value as? String, "10")
        let keyboardDone = app.buttons["workout-keyboard-done-button"].firstMatch
        if keyboardDone.exists { keyboardDone.tap() }
        XCTAssertTrue(unit.waitForExistence(timeout: 5))
        unit.tap()
        let pounds = app.textFields[AXID.workoutSessionField("lb")].firstMatch
        XCTAssertTrue(pounds.waitForExistence(timeout: 5))
        let poundsValue = try XCTUnwrap(Double(try XCTUnwrap(pounds.value as? String)))
        XCTAssertEqual(poundsValue, 22.0462, accuracy: 0.001)
        addScreenshotAttachment(named: "crunch-added-weight-toolbar")
        unit.tap()
        toggle.tap()
        XCTAssertFalse(pounds.exists)
        XCTAssertTrue(app.textFields[AXID.workoutSessionField("reps")].exists)
    }

    func testManualWorkoutSessionSavesAndDismissesCompletionSheet() throws {
        try verifyManualWorkoutCompletion(showsShareSheet: false)
    }

    func testVisualAuditSetRPEAndHelp() throws {
        openQuickStartPicker()
        startQuickStartExerciseFromDetail(search: "Bench Press", exerciseID: Fixture.benchPressID)

        let rpe = app.buttons["set-rpe-activate"].firstMatch
        let slider = app.sliders["set-rpe-slider"].firstMatch
        let controls = app.scrollViews["workout-session-controls"].firstMatch
        XCTAssertTrue(controls.waitForExistence(timeout: 5))
        for _ in 0..<12 where !rpe.isHittable && !slider.isHittable {
            controls.swipeUp(velocity: .slow)
        }
        if rpe.isHittable { rpe.auditTap() }
        for _ in 0..<6 where !slider.isHittable {
            controls.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(slider.isHittable, "RPE slider should be visible")
        VisualAudit.capture("RPE active picker")

        let rpeHelp = app.buttons["set-rpe-help"].firstMatch
        for _ in 0..<6 where !rpeHelp.isHittable { controls.swipeUp(velocity: .slow) }
        XCTAssertTrue(rpeHelp.isHittable, "RPE help should be reachable")
        let help = app.buttons["set-rpe-help"].firstMatch
        XCTAssertTrue(help.waitForExistence(timeout: 5))
        help.auditTap()
        XCTAssertTrue(app.scrollViews["rpe-help-sheet"].firstMatch.waitForExistence(timeout: 5))
        VisualAudit.capture("RPE help sheet")
    }

    func testVisualAuditExercisePicker() throws {
        openQuickStartPicker()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.pickerRootList].firstMatch
            .waitForExistence(timeout: 8), "Exercise picker should open")
        VisualAudit.capture("Exercise picker initial viewport")
        addScreenshotAttachment(named: "W01 exercise picker equipment icons")
    }

    func testVisualAuditSetAssistanceAtNormalText() throws {
        try auditSetAssistance(maximumText: false)
    }

    func testVisualAuditSetAssistanceAtMaximumText() throws {
        try auditSetAssistance(maximumText: true)
    }

    private func auditSetAssistance(maximumText: Bool) throws {
        guard VisualAudit.isEnabled else { throw XCTSkip("Opt-in B11 native visual audit only") }
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-UIPreferredContentSizeCategoryName",
            maximumText ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        ]
        launchApp(with: configuration)
        let size = maximumText ? "MAX" : "normal"

        // The Activity template lane opens WorkoutSessionView, whose rest timer is separate.
        // Use the existing Compound setup route, which instantiates RestTimerView and SetRPEPickerView.
        openExerciseViewFromRecentWorkouts()
        let add = app.descendants(matching: .any)[AXID.exerciseToolbarAdd].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5) && add.isHittable)
        add.auditTap()
        let compound = app.descendants(matching: .any)[AXID.exerciseMenuCompound].firstMatch
        XCTAssertTrue(compound.waitForExistence(timeout: 5) && compound.isHittable)
        compound.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.compoundWorkoutSetupScreen].firstMatch
            .waitForExistence(timeout: 8))
        addCompoundExercise(Fixture.benchPressID)
        addCompoundExercise("barbell-squat")

        let setup = app.collectionViews[AXID.compoundWorkoutSetupScreen].firstMatch
        let startID = AXID.compoundWorkoutSetupStart
        let startCandidate = app.descendants(matching: .any)[startID].firstMatch
        for _ in 0..<10 where !(startCandidate.exists && startCandidate.isHittable) {
            setup.swipeUp(velocity: .slow)
        }
        let start = app.descendants(matching: .any).matching(identifier: startID)
            .allElementsBoundByIndex.last ?? startCandidate
        XCTAssertTrue(start.waitForExistence(timeout: 5) && waitForEnabled(start, timeout: 5) && start.isHittable)
        start.auditTap()

        let scroll = app.scrollViews[AXID.compoundWorkoutScreen].firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 10))
        // This flow audits set assistance, using the existing valid seeded set.
        // Numeric replacement is unchanged app behavior and is outside this gate.
        let weight = app.textFields[AXID.setRowField(1, "weight")].firstMatch
        let reps = app.textFields[AXID.setRowField(1, "reps")].firstMatch
        XCTAssertTrue(weight.waitForExistence(timeout: 5) && reps.waitForExistence(timeout: 5))
        XCTAssertEqual(weight.value as? String, "60")
        XCTAssertEqual(reps.value as? String, "10")
        let complete = app.buttons[AXID.setRowComplete(1)].firstMatch
        for _ in 0..<12 where !(complete.exists && complete.isHittable) { scroll.swipeUp(velocity: .slow) }
        XCTAssertTrue(complete.waitForExistence(timeout: 5) && complete.isHittable)
        complete.auditTap()

        let addTime = app.buttons.matching(NSPredicate(format: "label == %@", "+30s")).firstMatch
        let skip = app.buttons.matching(NSPredicate(format: "label == %@", "Skip")).firstMatch
        let window = app.windows.firstMatch.frame
        let tabBar = app.tabBars.firstMatch
        var timerViewport = scroll.frame.intersection(window)
        if tabBar.exists && tabBar.frame.minY > window.midY {
            timerViewport.size.height = min(timerViewport.maxY, tabBar.frame.minY) - timerViewport.minY
        }
        timerViewport = timerViewport.insetBy(dx: 4, dy: 4)
        let timerTitle = app.staticTexts["Rest Timer"].firstMatch
        for _ in 0..<16 where !(addTime.exists && addTime.isHittable && skip.exists && skip.isHittable
                               && timerViewport.contains(addTime.frame) && timerViewport.contains(skip.frame)
                               && timerTitle.exists && timerViewport.contains(timerTitle.frame)) {
            scroll.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(addTime.waitForExistence(timeout: 5) && addTime.isHittable
                      && timerViewport.contains(addTime.frame),
                      "W07 rest timer +30s must be fully visible in Compound workout")
        XCTAssertTrue(skip.waitForExistence(timeout: 5) && skip.isHittable
                      && timerViewport.contains(skip.frame), "W07 Skip must be fully visible above the tab bar")
        XCTAssertTrue(timerTitle.exists && timerViewport.contains(timerTitle.frame))
        VisualAudit.capture("W07 \(size) rest timer before adding time")
        addTime.auditTap()
        XCTAssertTrue(skip.exists && skip.isHittable, "W07 Skip must remain reachable after adding time")
        VisualAudit.capture("W07 \(size) rest timer after adding time")
        skip.auditTap()

        let activate = app.buttons["set-rpe-activate"].firstMatch
        for _ in 0..<16 where !(activate.exists && activate.isHittable) { scroll.swipeDown(velocity: .slow) }
        XCTAssertTrue(activate.waitForExistence(timeout: 5) && activate.isHittable)
        activate.auditTap()
        let slider = app.sliders["set-rpe-slider"].firstMatch
        for _ in 0..<8 where !(slider.exists && slider.isHittable) { scroll.swipeUp(velocity: .slow) }
        XCTAssertTrue(slider.waitForExistence(timeout: 5) && slider.isHittable)
        VisualAudit.capture("W08 \(size) active RPE and category labels")
        if maximumText {
            let legend = app.scrollViews["set-rpe-category-labels"].firstMatch
            let sessionViewport = scroll.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 4, dy: 4)
            for _ in 0..<8 where !(legend.exists && sessionViewport.contains(legend.frame)) {
                scroll.swipeUp(velocity: .slow)
            }
            XCTAssertTrue(legend.waitForExistence(timeout: 5) && sessionViewport.contains(legend.frame),
                          "W08 MAX category legend must fit in the session viewport")
            let lastCategory = legend.staticTexts["Max"].firstMatch
            let legendViewport = legend.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 2, dy: 0)
            for _ in 0..<8 where !(lastCategory.exists && legendViewport.contains(lastCategory.frame)) {
                legend.swipeLeft(velocity: .slow)
            }
            XCTAssertTrue(lastCategory.exists && legendViewport.contains(lastCategory.frame),
                          "W08 MAX final category must be readable after horizontal panning")
            VisualAudit.capture("W08 MAX category legend end")
        }

        let help = app.buttons["set-rpe-help"].firstMatch
        for _ in 0..<8 where !(help.exists && help.isHittable) { scroll.swipeDown(velocity: .slow) }
        XCTAssertTrue(help.waitForExistence(timeout: 5) && help.isHittable)
        help.auditTap()
        let helpSheet = app.scrollViews["rpe-help-sheet"].firstMatch
        XCTAssertTrue(helpSheet.waitForExistence(timeout: 5))
        VisualAudit.capture("W09 \(size) RPE help sheet initial")
        let lastRange = helpSheet.staticTexts["9–10"].firstMatch
        let lastRIR = helpSheet.staticTexts["0–1 reps left"].firstMatch
        for _ in 0..<8 where !(lastRange.exists && helpSheet.frame.contains(lastRange.frame)
                              && lastRIR.exists && helpSheet.frame.contains(lastRIR.frame)) {
            helpSheet.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(lastRange.exists && helpSheet.frame.contains(lastRange.frame),
                      "W09 last range must be readable after scrolling the help sheet")
        XCTAssertTrue(lastRIR.exists && helpSheet.frame.contains(lastRIR.frame),
                      "W09 last effort meaning must remain readable")
        VisualAudit.capture("W09 \(size) RPE help sheet last range")
        let done = app.navigationBars["RPE Guide"].buttons["Done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5) && done.isHittable)
        done.auditTap()
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
    }

    func testVisualAuditTemplateAuthoringAtNormalText() throws {
        try auditTemplateAuthoring(maximumText: false)
    }

    func testVisualAuditTemplateAuthoringAtMaximumText() throws {
        try auditTemplateAuthoring(maximumText: true)
    }

    private func auditTemplateAuthoring(maximumText: Bool) throws {
        guard VisualAudit.isEnabled else { throw XCTSkip("Opt-in B13 native visual audit only") }
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-UIPreferredContentSizeCategoryName",
            maximumText ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        ]
        launchApp(with: configuration)
        let size = maximumText ? "MAX" : "normal"

        ensureActivityRoot()
        let activityScroll = app.scrollViews[AXID.activityRootScroll].firstMatch
        XCTAssertTrue(activityScroll.waitForExistence(timeout: 5))
        let builder = app.buttons[AXID.activityAIWorkoutBuilder].firstMatch
        for _ in 0..<24 {
            let viewport = activityScroll.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 4, dy: 80)
            if builder.exists && builder.isHittable && viewport.contains(builder.frame) { break }
            if builder.exists && builder.frame.midY < viewport.midY {
                activityScroll.swipeDown(velocity: .slow)
            } else {
                activityScroll.swipeUp(velocity: .slow)
            }
        }
        let builderViewport = activityScroll.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 4, dy: 80)
        XCTAssertTrue(builder.exists && builder.isHittable && builderViewport.contains(builder.frame),
                      "The whole Activity AI Builder action must be visible before opening W13")
        builder.auditTap()
        let form = app.collectionViews[AXID.templateFormScreen].firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 8))
        let save = app.buttons[AXID.templateFormSave].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5) && !save.isEnabled)
        VisualAudit.capture("W13 \(size) blank template form and disabled Save")

        // W34 is the AI section embedded in W13 create mode, not another route.
        let aiPrompt = app.descendants(matching: .any)[AXID.templateFormAIPrompt].firstMatch
        let aiGenerate = app.buttons[AXID.templateFormAIGenerate].firstMatch
        XCTAssertTrue(aiPrompt.waitForExistence(timeout: 5), "W34 prompt must exist in create mode")
        XCTAssertTrue(aiGenerate.waitForExistence(timeout: 5) && !aiGenerate.isEnabled,
                      "Empty AI prompt must keep Generate Template disabled")
        let availableHint = app.staticTexts[
            "Generating a template will replace the current exercise list."
        ].firstMatch
        let unavailableHint = app.staticTexts[
            "Workout generation is available on supported Apple Intelligence devices."
        ].firstMatch
        XCTAssertTrue(availableHint.exists || unavailableHint.exists,
                      "W34 must explain the current AI availability state")
        for _ in 0..<8 {
            let viewport = form.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 8, dy: 12)
            if aiGenerate.exists && aiGenerate.isHittable && viewport.contains(aiGenerate.frame) { break }
            if aiGenerate.exists && aiGenerate.frame.midY < viewport.midY {
                form.swipeDown(velocity: .slow)
            } else {
                form.swipeUp(velocity: .slow)
            }
        }
        let aiViewport = form.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 8, dy: 12)
        XCTAssertTrue(aiGenerate.isHittable && aiViewport.contains(aiGenerate.frame),
                      "W34 Generate Template control must fit in the W13 create Form viewport")
        VisualAudit.capture("W13 W34 \(size) embedded AI generator availability")

        let addExercise = app.buttons[AXID.templateFormAddExercise].firstMatch
        func revealAndTapAddExercise() {
            for _ in 0..<12 {
                let viewport = form.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 8, dy: 12)
                if addExercise.exists && viewport.contains(addExercise.frame) && addExercise.isHittable { break }
                if addExercise.exists && addExercise.frame.midY < viewport.midY {
                    form.swipeDown(velocity: .slow)
                } else {
                    form.swipeUp(velocity: .slow)
                }
            }
            let viewport = form.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 8, dy: 12)
            XCTAssertTrue(addExercise.exists && addExercise.isHittable && viewport.contains(addExercise.frame),
                          "W13 Add Exercise must be wholly visible in the active Form")
            if addExercise.exists && addExercise.isHittable { addExercise.auditTap() }
        }
        revealAndTapAddExercise()

        let picker = app.descendants(matching: .any)[AXID.pickerRootList].firstMatch
        func typeInFullPickerSearch(_ value: String) {
            // SwiftUI places .searchable in a picker Toolbar on Phone and in
            // the picker navigation bar on iPad. The exact native label is unique.
            let matches = app.searchFields.matching(NSPredicate(format: "label == %@", "Search exercises"))
            let search = matches.firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 5) && search.isHittable,
                          "The presented full picker should expose its native search field")
            XCTAssertEqual(matches.count, 1, "The presented picker should own one Search exercises field")
            XCTAssertTrue(picker.frame.contains(search.frame),
                          "The Search exercises field must be inside the visible full picker")
            search.auditTap()
            search.typeText(value)
            let filled = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "value == %@", value), object: search
            )
            XCTAssertEqual(XCTWaiter.wait(for: [filled], timeout: 3), .completed,
                           "Full picker search must contain the requested exercise name")
        }

        XCTAssertTrue(picker.waitForExistence(timeout: 8), "W14 full exercise picker should open")
        VisualAudit.capture("W14 \(size) template exercise picker initial")
        typeInFullPickerSearch("Bench Press")
        dismissSearchKeyboardIfPresent()
        let rowID = AXID.pickerExerciseRow(Fixture.benchPressID)
        XCTAssertTrue(app.scrollToHittablePickerElementIfNeeded(rowID, maxSwipes: 10))
        let row = app.buttons[rowID].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 8) && row.isHittable)
        VisualAudit.capture("W14 \(size) seeded Bench Press selection")
        row.auditTap()

        XCTAssertTrue(form.waitForExistence(timeout: 8), "Selection should return to W13 form")
        let benchName = app.staticTexts[Fixture.benchPressLocalizedName].firstMatch
        for _ in 0..<12 {
            let viewport = form.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 8, dy: 12)
            if benchName.exists && viewport.contains(benchName.frame) { break }
            if benchName.exists && benchName.frame.midY < viewport.midY {
                form.swipeDown(velocity: .slow)
            } else {
                form.swipeUp(velocity: .slow)
            }
        }
        let nameViewport = form.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 8, dy: 12)
        XCTAssertTrue(benchName.waitForExistence(timeout: 5) && nameViewport.contains(benchName.frame),
                      "W13 selected strength exercise name must fit in the Form viewport")
        VisualAudit.capture("W13 \(size) strength exercise name")
        let sets = app.steppers.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND identifier ENDSWITH %@", "template-entry-", "-sets"
        )).firstMatch
        for _ in 0..<12 where !(sets.exists && sets.isHittable) { form.swipeUp(velocity: .slow) }
        XCTAssertTrue(sets.waitForExistence(timeout: 5) && sets.isHittable)
        let entryID = String(sets.identifier.dropFirst("template-entry-".count).dropLast("-sets".count))
        XCTAssertNotNil(UUID(uuidString: entryID))
        let reps = app.steppers["template-entry-\(entryID)-reps"].firstMatch
        XCTAssertTrue(reps.waitForExistence(timeout: 5))
        XCTAssertTrue(sets.label.contains("3") || (sets.value as? String)?.contains("3") == true,
                      "New strength entry retains three default sets")
        XCTAssertTrue(reps.label.contains("10") || (reps.value as? String)?.contains("10") == true,
                      "New strength entry retains ten default reps")
        XCTAssertFalse(save.isEnabled, "An unnamed selected exercise must not enable Save")
        VisualAudit.capture("W13 \(size) strength defaults 3 sets and 10 reps")

        revealAndTapAddExercise()
        XCTAssertTrue(picker.waitForExistence(timeout: 8), "W14 full picker should reopen for session exercise")
        typeInFullPickerSearch("Running")
        dismissSearchKeyboardIfPresent()
        let runningID = AXID.pickerExerciseRow(Fixture.runningID)
        XCTAssertTrue(app.scrollToHittablePickerElementIfNeeded(runningID, maxSwipes: 10))
        let running = app.buttons[runningID].firstMatch
        XCTAssertTrue(running.waitForExistence(timeout: 8) && running.isHittable)
        running.auditTap()
        XCTAssertTrue(form.waitForExistence(timeout: 8))
        let duration = app.staticTexts["Duration"].firstMatch
        let distance = app.staticTexts["Distance"].firstMatch
        let runningName = app.staticTexts["달리기"].firstMatch
        for _ in 0..<12 {
            let viewport = form.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 8, dy: 12)
            if runningName.exists && duration.exists && distance.exists
                && viewport.contains(runningName.frame)
                && viewport.contains(duration.frame) && viewport.contains(distance.frame) { break }
            form.swipeUp(velocity: .slow)
        }
        let summaryViewport = form.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 8, dy: 12)
        XCTAssertTrue(runningName.waitForExistence(timeout: 5)
                      && duration.waitForExistence(timeout: 5) && distance.waitForExistence(timeout: 5)
                      && summaryViewport.contains(runningName.frame)
                      && summaryViewport.contains(duration.frame) && summaryViewport.contains(distance.frame),
                      "W13 Running must show the session-driven Duration · Distance summary")
        VisualAudit.capture("W13 \(size) session exercise Duration and Distance summary")
        let name = app.textFields[AXID.templateFormName].firstMatch
        for _ in 0..<12 where !(name.exists && name.isHittable) { form.swipeDown(velocity: .slow) }
        XCTAssertTrue(name.exists && name.isHittable)
        XCTAssertTrue(app.fillTextInput(AXID.templateFormName, with: "B13 Audit Template"))
        XCTAssertTrue(save.isEnabled, "Name plus selected exercises should enable Save")
        VisualAudit.capture("W13 \(size) filled name and enabled Save before Cancel")
        let cancel = app.buttons[AXID.templateFormCancel].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 5) && cancel.isHittable)
        cancel.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.activityHeroReadiness].firstMatch
            .waitForExistence(timeout: 10), "Cancel should return without saving a template")
    }

    func testVisualAuditTemplateWorkoutFirstSession() throws {
        openTemplateList()
        let rowID = AXID.workoutTemplateRow(Fixture.circuitTemplate)
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(rowID, maxSwipes: 12))
        let row = app.buttons[rowID].firstMatch
        row.auditTap()
        let container = app.descendants(matching: .any)[AXID.templateWorkoutContainerScreen].firstMatch
        if !container.waitForExistence(timeout: 3) {
            let title = row.staticTexts.firstMatch
            if title.exists && title.isHittable { title.auditTap() }
        }
        XCTAssertTrue(container.waitForExistence(timeout: 8))
        let start = app.buttons[AXID.templateWorkoutTransitionStart].firstMatch
        let session = app.descendants(matching: .any)[AXID.workoutSessionScreen].firstMatch
        XCTAssertTrue(waitForEither(start, session, timeout: 8),
                      "Template should offer Start or open its first session")
        if start.exists { start.auditTap() }
        XCTAssertTrue(app.descendants(matching: .any)[AXID.workoutSessionScreen].firstMatch
            .waitForExistence(timeout: 10), "Template's first workout should open")
        VisualAudit.capture("Template workout first session")
    }

    func testVisualAuditStrengthStartSessionLastSetAtNormalText() throws {
        try auditStrengthStartSessionLastSet(maximumText: false)
    }

    func testVisualAuditStrengthStartSessionLastSetAtMaximumText() throws {
        try auditStrengthStartSessionLastSet(maximumText: true)
    }

    private func auditStrengthStartSessionLastSet(maximumText: Bool) throws {
        guard VisualAudit.isEnabled else { throw XCTSkip("Opt-in B10 native visual audit only") }
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "--ui-design-map-one-set", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-UIPreferredContentSizeCategoryName",
            maximumText ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        ]
        launchApp(with: configuration)
        openQuickStartPicker()
        XCTAssertTrue(app.fillTextInput(AXID.pickerSearchField, with: "Bench Press"))
        dismissSearchKeyboardIfPresent()
        let detailID = AXID.pickerExerciseDetailButton(Fixture.benchPressID)
        XCTAssertTrue(app.scrollToHittablePickerElementIfNeeded(detailID, maxSwipes: 8))
        let detail = app.descendants(matching: .any)[detailID].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 8) && detail.isHittable)
        detail.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.exerciseDetailScreen].firstMatch.waitForExistence(timeout: 8))
        let detailStart = app.descendants(matching: .any)[AXID.exerciseDetailStart].firstMatch
        XCTAssertTrue(detailStart.waitForExistence(timeout: 5) && detailStart.isHittable)
        detailStart.auditTap()

        let size = maximumText ? "MAX" : "normal"
        let startScreen = app.descendants(matching: .any)[AXID.exerciseStartScreen].firstMatch
        XCTAssertTrue(startScreen.waitForExistence(timeout: 10))
        let start = app.buttons[AXID.exerciseStartButton].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 5) && start.isHittable,
                      "W05 fixed Start Workout action must remain reachable")
        VisualAudit.capture("W05 \(size) strength start and pinned action")
        start.auditTap()

        let session = app.descendants(matching: .any)[AXID.workoutSessionScreen].firstMatch
        XCTAssertTrue(session.waitForExistence(timeout: 10))
        let overview = app.descendants(matching: .any)[AXID.workoutSessionOverview].firstMatch
        XCTAssertTrue(overview.waitForExistence(timeout: 8))
        let name = app.staticTexts.matching(NSPredicate(
            format: "identifier == %@ AND label IN %@", AXID.workoutSessionOverview,
            [Fixture.benchPressLocalizedName, "Barbell Bench Press"]
        )).firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5), "W06 overview must retain the exercise name")
        let sessionWindow = app.windows.firstMatch.frame.insetBy(dx: 8, dy: 8)
        if !(name.isHittable && sessionWindow.contains(name.frame)) {
            XCTAssertTrue(scrollToWorkoutControl(AXID.workoutSessionOverview,
                                               maxSwipes: 10, mustFitInViewport: true),
                          "W06 full exercise name must be reachable in the workout overview")
        }
        XCTAssertTrue(name.isHittable && sessionWindow.contains(name.frame),
                      "W06 full exercise name must fit in the visible window")
        VisualAudit.capture("W06 \(size) overview icon and exercise name")
        for field in ["kg", "reps"] {
            XCTAssertTrue(scrollToWorkoutControl(AXID.workoutSessionField(field), maxSwipes: 10),
                          "W06 \(field) input must remain reachable")
        }
        VisualAudit.capture("W06 \(size) strength input and exercise icon")

        for control in ["+2.5", "+1"] {
            XCTAssertTrue(scrollToWorkoutControl(control, maxSwipes: 10))
            let button = app.buttons[control].firstMatch
            XCTAssertTrue(button.isHittable)
            button.auditTap()
        }
        let complete = app.buttons[AXID.workoutSessionCompleteSet].firstMatch
        XCTAssertTrue(complete.waitForExistence(timeout: 5) && complete.isEnabled,
                      "Complete Set action must remain enabled")
        let actionViewport = app.windows.firstMatch.frame.insetBy(dx: 8, dy: 8)
        if !(complete.isHittable && actionViewport.contains(complete.frame)) {
            XCTAssertTrue(scrollToWorkoutControl(AXID.workoutSessionCompleteSet,
                                                maxSwipes: 10, mustFitInViewport: true),
                          "Complete Set must be fully reachable in compact scroll chrome")
        }
        XCTAssertTrue(complete.isHittable && actionViewport.contains(complete.frame),
                      "The whole Complete Set action must fit and be reachable in the window")
        VisualAudit.capture("W31 \(size) whole Complete Set before last-set sheet")
        complete.auditTap()

        let sheet = app.scrollViews[AXID.workoutSessionLastSetSheet].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10), "W31 scrollable last-set sheet should open")
        let addSet = app.buttons[AXID.workoutSessionAddSet].firstMatch
        let finish = app.buttons[AXID.workoutSessionFinish].firstMatch
        XCTAssertTrue(addSet.waitForExistence(timeout: 5))
        XCTAssertTrue(finish.waitForExistence(timeout: 5))
        VisualAudit.capture(UIDevice.current.userInterfaceIdiom == .phone
                            ? "W31 \(size) medium last-set choices"
                            : "W31 \(size) initial last-set choices")

        if UIDevice.current.userInterfaceIdiom == .phone {
            let before = sheet.frame
            let window = app.windows.firstMatch
            let windowHeight = window.frame.height
            let startY = (before.minY + 10) / windowHeight
            let endY = max(0.05, startY - 0.25)
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: startY))
                .press(forDuration: 0.1, thenDragTo: window.coordinate(
                    withNormalizedOffset: CGVector(dx: 0.5, dy: endY)
                ), withVelocity: .slow, thenHoldForDuration: 0.2)
            XCTAssertGreaterThan(sheet.frame.height, before.height + 20,
                                 "W31 sheet must expand from medium to large")
            VisualAudit.capture("W31 \(size) large last-set choices")
        }

        for _ in 0..<8 where !(finish.exists && finish.isHittable) {
            sheet.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(finish.exists && finish.isHittable, "Finish choice must be reachable without saving")
        for _ in 0..<8 where !(addSet.exists && addSet.isHittable) {
            sheet.swipeDown(velocity: .slow)
        }
        XCTAssertTrue(addSet.exists && addSet.isHittable, "+1 Set choice must be reachable")
        addSet.auditTap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@", "of 2"
        )).firstMatch.waitForExistence(timeout: 8), "Original +1 Set action should increase the count to two")
    }

    func testVisualAuditLastSetOptions() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments += ["--ui-design-map-one-set", "-AppleLanguages", "(en)",
                                              "-AppleLocale", "en_US"]
        launchApp(with: configuration)
        openQuickStartPicker()
        startQuickStartExerciseFromDetail(search: "Bench Press", exerciseID: Fixture.benchPressID)

        for control in ["+2.5", "+1"] {
            XCTAssertTrue(scrollToWorkoutControl(control), "\(control) should be reachable")
            app.buttons[control].firstMatch.auditTap()
        }
        let completeSet = app.buttons[AXID.workoutSessionCompleteSet].firstMatch
        XCTAssertTrue(completeSet.waitForExistence(timeout: 5))
        if !completeSet.isHittable {
            XCTAssertTrue(scrollToWorkoutControl(AXID.workoutSessionCompleteSet))
        }
        completeSet.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)["workout-session-last-set-sheet"].firstMatch
            .waitForExistence(timeout: 10), "Last-set options should open after the only set")
        VisualAudit.capture("Last-set options")
    }

    func testNextSetCoachDuringRest() throws {
        openNextSetCoachDuringRest()
        let keep = app.buttons["workout-next-set-keep"].firstMatch
        XCTAssertTrue(keep.waitForExistence(timeout: 10))
        if !keep.isHittable { XCTAssertTrue(scrollToWorkoutControl("workout-next-set-keep")) }
        addScreenshotAttachment(named: "W07-next-set-coach")
        keep.auditTap()
        XCTAssertTrue(app.staticTexts["선택됨"].firstMatch.waitForExistence(timeout: 5))
        let skip = app.buttons[AXID.workoutSessionSkipRest].firstMatch
        if !skip.isHittable { XCTAssertTrue(scrollToWorkoutControl(AXID.workoutSessionSkipRest)) }
        skip.auditTap()
        XCTAssertTrue(skip.waitForNonExistence(timeout: 5))
        XCTAssertTrue(scrollToWorkoutControl(AXID.workoutSessionField("kg")))
        XCTAssertEqual(app.textFields[AXID.workoutSessionField("kg")].firstMatch.value as? String, "60")
        XCTAssertTrue(scrollToWorkoutControl(AXID.workoutSessionField("reps")))
        XCTAssertEqual(app.textFields[AXID.workoutSessionField("reps")].firstMatch.value as? String, "10")
    }

    func testNextSetCoachApplyUpdatesNextSetAfterRest() throws {
        openNextSetCoachDuringRest(repsChange: "-1")
        let apply = app.buttons["workout-next-set-apply"].firstMatch
        XCTAssertTrue(apply.waitForExistence(timeout: 10))
        if !apply.isHittable { XCTAssertTrue(scrollToWorkoutControl("workout-next-set-apply")) }
        let card = app.descendants(matching: .any)["workout-next-set-coach"].firstMatch
        let suggestion = card.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "×")).firstMatch
        XCTAssertTrue(suggestion.waitForExistence(timeout: 5))
        let values = suggestion.label.components(separatedBy: "×")
        XCTAssertEqual(values.count, 2)
        let expectedWeight = try XCTUnwrap(Double(values[0].split(separator: " ").first ?? ""))
        let expectedReps = try XCTUnwrap(Int(values[1].filter { $0.isNumber }))

        apply.auditTap()
        XCTAssertTrue(app.staticTexts["선택됨"].firstMatch.waitForExistence(timeout: 5))
        let skip = app.buttons[AXID.workoutSessionSkipRest].firstMatch
        if !skip.isHittable { XCTAssertTrue(scrollToWorkoutControl(AXID.workoutSessionSkipRest)) }
        skip.auditTap()
        XCTAssertTrue(skip.waitForNonExistence(timeout: 5))
        let weight = app.textFields[AXID.workoutSessionField("kg")].firstMatch
        let reps = app.textFields[AXID.workoutSessionField("reps")].firstMatch
        XCTAssertTrue(scrollToWorkoutControl(AXID.workoutSessionField("kg")))
        XCTAssertEqual(Double(weight.value as? String ?? ""), expectedWeight)
        XCTAssertTrue(scrollToWorkoutControl(AXID.workoutSessionField("reps")))
        XCTAssertEqual(Int(reps.value as? String ?? ""), expectedReps)
    }

    private func openNextSetCoachDuringRest(repsChange: String = "+1") {
        var configuration = launchConfiguration
        configuration.additionalArguments += ["--ui-next-set-coach", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        launchApp(with: configuration)
        openQuickStartPicker()
        startQuickStartExerciseFromDetail(search: "Bench Press", exerciseID: Fixture.benchPressID)
        for control in ["+2.5", repsChange] {
            XCTAssertTrue(scrollToWorkoutControl(control))
            app.buttons[control].firstMatch.auditTap()
        }
        let completeSet = app.buttons[AXID.workoutSessionCompleteSet].firstMatch
        XCTAssertTrue(completeSet.waitForExistence(timeout: 5))
        if !completeSet.isHittable { XCTAssertTrue(scrollToWorkoutControl(AXID.workoutSessionCompleteSet)) }
        completeSet.auditTap()
    }

    func testVisualAuditRestTimerFromQuickStart() throws {
        guard VisualAudit.isEnabled else { throw XCTSkip("Opt-in visual audit only") }
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"
        ]
        launchApp(with: configuration)
        openQuickStartPicker()
        startQuickStartExerciseFromDetail(search: "Bench Press", exerciseID: Fixture.benchPressID)
        for control in ["+2.5", "+1"] {
            XCTAssertTrue(scrollToWorkoutControl(control))
            app.buttons[control].firstMatch.auditTap()
        }
        let completeSet = app.buttons[AXID.workoutSessionCompleteSet].firstMatch
        XCTAssertTrue(completeSet.waitForExistence(timeout: 5))
        if !completeSet.isHittable {
            XCTAssertTrue(scrollToWorkoutControl(AXID.workoutSessionCompleteSet))
        }
        completeSet.auditTap()
        XCTAssertTrue(app.buttons["workout-session-add-rest"].firstMatch.waitForExistence(timeout: 10))
        VisualAudit.capture("Rest timer after first completed set")
    }

    func testRestLiveActivityAppearsInNotificationCenterAfterFirstSet() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "--ui-fold-audit-long-rest",
            "--ui-test-theme", "desertWarm",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        launchApp(with: configuration)
        openQuickStartPicker()
        startQuickStartExerciseFromDetail(search: "Bench Press", exerciseID: Fixture.benchPressID)
        for control in ["+2.5", "+1"] {
            XCTAssertTrue(scrollToWorkoutControl(control), "\(control) should be reachable")
            app.buttons[control].firstMatch.auditTap()
        }
        let completeSet = app.buttons[AXID.workoutSessionCompleteSet].firstMatch
        XCTAssertTrue(completeSet.waitForExistence(timeout: 5))
        if !completeSet.isHittable {
            XCTAssertTrue(scrollToWorkoutControl(AXID.workoutSessionCompleteSet))
        }
        completeSet.auditTap()
        XCTAssertTrue(app.buttons["workout-session-add-rest"].firstMatch.waitForExistence(timeout: 8),
                      "Completing the first set should start a real rest interval")

        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let top = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.01))
        let bottom = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.72))
        top.press(forDuration: 0.05, thenDragTo: bottom)

        // A first Live Activity may require system permission; the extension uses
        // SpringBoard's language rather than the app launch locale.
        let allow = springboard.buttons.matching(
            NSPredicate(format: "label IN %@", ["Allow", "허용", "許可"])
        ).firstMatch
        if allow.waitForExistence(timeout: 2) { allow.tap() }

        let title = springboard.staticTexts.matching(
            NSPredicate(format: "label IN %@", ["바벨 벤치프레스", "Barbell Bench Press"])
        ).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 12), "The real Bench Press rest activity should appear")
        let activity = springboard.otherElements.containing(.staticText, identifier: title.label)
            .allElementsBoundByIndex
            .filter { $0.frame.width > 250 && $0.frame.height > 70 && $0.frame.height < 220 }
            .min { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
        let container = try XCTUnwrap(activity, "SpringBoard should expose the rest activity container")
        let hierarchy = container.debugDescription
        let screenshot = XCTAttachment(screenshot: container.screenshot())
        screenshot.name = "Rest Live Activity notification center"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let hierarchyAttachment = XCTAttachment(string: hierarchy)
        hierarchyAttachment.name = "Rest Live Activity system hierarchy"
        hierarchyAttachment.lifetime = .keepAlways
        add(hierarchyAttachment)

        XCTAssertTrue(hierarchy.contains(title.label))
        XCTAssertTrue(["Rest Timer", "휴식 타이머", "休憩タイマー"].contains(where: hierarchy.contains),
                      "The real activity should identify the rest timer")
        XCTAssertTrue(["Set 1", "세트 1", "セット 1"].contains(where: hierarchy.contains),
                      "The real activity should show the completed set")

        let countdown = container.staticTexts.matching(
            NSPredicate(format: "label MATCHES %@ OR value MATCHES %@", ".*[0-9]+:[0-9]{2}.*", ".*[0-9]+:[0-9]{2}.*")
        ).firstMatch
        XCTAssertTrue(countdown.waitForExistence(timeout: 3), "The real countdown should be visible")
        let initialCountdown = countdown.label + String(describing: countdown.value)
        let changed = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in countdown.exists && countdown.label + String(describing: countdown.value) != initialCountdown },
            object: nil
        )
        let didUpdateAccessibilityLabel = XCTWaiter.wait(for: [changed], timeout: 3) == .completed
        print("Rest Live Activity countdown AX label updated within three seconds: \(didUpdateAccessibilityLabel)")
        app.activate()
        let skipRest = app.buttons["workout-session-skip-rest"].firstMatch
        if skipRest.waitForExistence(timeout: 5) && skipRest.isHittable { skipRest.tap() }

    }

    func testVisualAuditNewExerciseAtDefaultTextSize() throws {
        guard VisualAudit.isEnabled else { throw XCTSkip("Opt-in visual audit only") }
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"
        ]
        launchApp(with: configuration)
        openTemplateList()
        let addTemplate = app.descendants(matching: .any)[AXID.workoutTemplateListAdd].firstMatch
        XCTAssertTrue(addTemplate.waitForExistence(timeout: 5))
        addTemplate.auditTap()
        let form = app.descendants(matching: .any)[AXID.templateFormScreen].firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 8))
        let addExercise = app.descendants(matching: .any)[AXID.templateFormAddExercise].firstMatch
        let formScroll = app.collectionViews[AXID.templateFormScreen].firstMatch
        for _ in 0..<12 where !(addExercise.exists && addExercise.isHittable) {
            formScroll.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(addExercise.exists && addExercise.isHittable)
        addExercise.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.pickerRootList].firstMatch.waitForExistence(timeout: 8))
        let create = app.descendants(matching: .any)[AXID.pickerCreateCustomButton].firstMatch
        XCTAssertTrue(app.scrollToHittablePickerElementIfNeeded(AXID.pickerCreateCustomButton, maxSwipes: 12))
        XCTAssertTrue(create.waitForExistence(timeout: 8) && create.isHittable)
        create.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.createCustomExerciseScreen].firstMatch
            .waitForExistence(timeout: 8))
        VisualAudit.capture("New exercise form at default text size")
    }

    func testVisualAuditWorkoutSharePreview() throws {
        guard VisualAudit.isEnabled else { throw XCTSkip("Opt-in visual audit only") }
        try verifyManualWorkoutCompletion(showsShareSheet: true)
    }

    func testNativeWorkoutReviewAppearsOnlyAfterThirdCompletedWorkout() throws {
        for attempt in 1...4 {
            try verifyManualWorkoutCompletion(showsShareSheet: false, reviewAttempt: attempt)
        }
    }

    func testNativeWorkoutReviewUsingIncrementControls() throws {
        // The fixture supplies two completed sessions. The third workout still uses
        // the production save and dismissal paths.
        try verifyManualWorkoutCompletion(showsShareSheet: false, reviewAttempt: 3, reviewFixture: .twoSessions)
    }

    func testNativeWorkoutReviewExistingVersionDoesNotAppear() throws {
        // Run independently so device-specific animation delays in the first test
        // cannot consume this test's execution allowance.
        try verifyManualWorkoutCompletion(showsShareSheet: false, reviewAttempt: 4, reviewFixture: .requestedVersion)
    }

    private enum WorkoutReviewFixture {
        case twoSessions
        case requestedVersion
    }

    private func verifyManualWorkoutCompletion(
        showsShareSheet: Bool,
        reviewAttempt: Int? = nil,
        reviewFixture: WorkoutReviewFixture? = nil
    ) throws {
        var configuration = launchConfiguration
        configuration.additionalArguments.append(contentsOf: [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ])
        if let reviewAttempt {
            // --ui-reset clears UserDefaults, including the review attempt count.
            configuration.resetState = reviewAttempt == 1 || reviewFixture != nil
            switch reviewFixture {
            case .twoSessions:
                configuration.additionalArguments.append("--ui-test-workout-review-two-sessions")
            case .requestedVersion:
                configuration.additionalArguments.append("--ui-test-workout-review-version-requested")
            case nil:
                configuration.additionalArguments.append(
                    reviewAttempt == 1 ? "--ui-test-workout-review-reset" : "--ui-test-workout-review"
                )
            }
        }
        launchApp(with: configuration)
        openExerciseSingleExercisePicker()
        startQuickStartExerciseFromDetail(search: "Bench Press", exerciseID: Fixture.benchPressID)

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.workoutSessionScreen].firstMatch.waitForExistence(timeout: 10),
            "Workout session screen should open"
        )

        let sessionControls = app.scrollViews["workout-session-controls"].firstMatch
        XCTAssertTrue(
            sessionControls.waitForExistence(timeout: 5),
            "Workout controls should expose their scroll container\n\(app.debugDescription)"
        )
        let doneButton = app.buttons[AXID.workoutSessionDone].firstMatch
        XCTAssertTrue(doneButton.waitForExistence(timeout: 5), "Session Done should exist before editing")
        XCTAssertFalse(doneButton.isEnabled, "Starting a session should not complete its first set")

        let weightIncrease = sessionControls.buttons["+2.5"].firstMatch
        XCTAssertTrue(weightIncrease.waitForExistence(timeout: 5), "Weight increment button should exist in current set controls")
        XCTAssertTrue(
            scrollToWorkoutControl("+2.5", mustFitInViewport: true),
            "The whole weight increment should be revealed before hit testing and tapping"
        )
        weightIncrease.auditTap()
        for _ in 0..<6 where !doneButton.exists {
            sessionControls.swipeDown()
        }
        XCTAssertTrue(doneButton.waitForExistence(timeout: 5), "Done should return after editing weight")
        XCTAssertFalse(
            doneButton.isEnabled,
            "Incrementing weight must not complete a set\n\(app.debugDescription)"
        )

        let repsIncrease = sessionControls.buttons["+1"].firstMatch
        XCTAssertTrue(
            repsIncrease.waitForExistence(timeout: 5),
            "Reps increment button should exist after scrolling. Controls: \(sessionControls.debugDescription)\n\(app.debugDescription)"
        )
        XCTAssertTrue(
            scrollToWorkoutControl("+1", mustFitInViewport: true),
            "The whole reps increment should be revealed before hit testing and tapping"
        )
        repsIncrease.auditTap()
        // Duo collapses the navigation toolbar while the controls scroll.
        // Reveal it before querying the completion action's enabled state.
        for _ in 0..<6 where !doneButton.exists {
            sessionControls.swipeDown()
        }
        XCTAssertTrue(doneButton.waitForExistence(timeout: 5), "Done should return when scrolling toward the top")
        XCTAssertFalse(doneButton.isEnabled, "Incrementing repetitions must not complete a set\n\(app.debugDescription)")

        let completeSetButton = app.buttons[AXID.workoutSessionCompleteSet].firstMatch
        XCTAssertTrue(completeSetButton.waitForExistence(timeout: 5), "Complete Set button should exist")
        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.workoutSessionOverview].firstMatch.exists,
            "Previous workout overview should coexist with current set controls"
        )

        let repsField = app.textFields[AXID.workoutSessionField("reps")].firstMatch
        XCTAssertTrue(repsField.waitForExistence(timeout: 5), "Current set repetitions should be editable")
        XCTAssertTrue(scrollToWorkoutControl(AXID.workoutSessionField("reps"), mustFitInViewport: true),
                      "The whole repetitions input should be revealed before tapping")
        let incrementedReps = try XCTUnwrap(repsField.value as? String, "Repetitions should expose an input value")
        XCTAssertFalse(incrementedReps.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Incrementing repetitions should populate the field")
        XCTAssertGreaterThan(Int(incrementedReps) ?? 0, 0, "Incremented repetitions should be valid before completing the set")
        if reviewAttempt == nil {
            repsField.auditTap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3), "Repetition entry should open the keyboard")
            XCTAssertTrue(
                completeSetButton.isHittable,
                "Complete Set should remain accessible while entering repetitions\n\(app.debugDescription)"
            )
            XCTAssertTrue(app.windows.firstMatch.frame.contains(completeSetButton.frame),
                          "The whole completion control must remain on screen while editing")
            XCTAssertLessThanOrEqual(completeSetButton.frame.maxY, app.keyboards.firstMatch.frame.minY,
                                     "The completion control must stay above the keyboard")
            VisualAudit.capture("Workout complete set fully above active keyboard")
        } else {
            // The weight/reps increments already enter a valid set. Rating tests use this
            // normal path so the iPad's floating number pad cannot intercept Complete Set.
            if !completeSetButton.isHittable {
                XCTAssertTrue(scrollToWorkoutControl(AXID.workoutSessionCompleteSet, maxSwipes: 10))
            }
            XCTAssertTrue(completeSetButton.isHittable && completeSetButton.isEnabled,
                          "Complete Set should be available after entering valid increments")
        }
        completeSetButton.auditTap()

        for _ in 0..<6 where !(doneButton.exists && doneButton.isHittable) {
            sessionControls.swipeDown()
        }
        XCTAssertTrue(doneButton.waitForExistence(timeout: 5), "Done button should exist")
        let setCompleted = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "enabled == true"),
            object: doneButton
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [setCompleted], timeout: 5),
            .completed,
            "Done should enable after completing a set. Alerts: \(app.alerts.debugDescription)\n\(app.debugDescription)"
        )
        doneButton.auditTap()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.workoutCompletionSheet].firstMatch.waitForExistence(timeout: 10),
            "Workout completion sheet should appear"
        )
        // ExerciseDefinition stores this resource name independently of the
        // interface locale; the saved summary uses localizedName, not name.
        let completionSummary = app.staticTexts["\(Fixture.benchPressLocalizedName) · 1 set"].firstMatch
        XCTAssertTrue(completionSummary.waitForExistence(timeout: 5),
                      "Completion should display the saved exercise and set count")
        if reviewAttempt != nil {
            XCTAssertFalse(nativeWorkoutReviewDismissButton().exists,
                           "The review request must wait until the completion sheet is dismissed")
        }

        if showsShareSheet {
            XCTAssertTrue(app.scrollToHittableElementIfNeeded("workout-completion-share", maxSwipes: 6))
            app.buttons["workout-completion-share"].firstMatch.auditTap()
            let sharePreviewTitle = app.descendants(matching: .any).matching(
                NSPredicate(format: "label == %@", "\(Fixture.benchPressLocalizedName) Workout")
            ).firstMatch
            XCTAssertTrue(sharePreviewTitle.waitForExistence(timeout: 10),
                          "The system share sheet should show the workout preview title\n\(app.debugDescription)")
            // The completion sheet's Close remains in the AX tree underneath
            // the popover. Target the observed system share header, not that
            // earlier label match in the presenting sheet.
            let shareDismiss = app.buttons["header.closeButton"].firstMatch
            XCTAssertTrue(shareDismiss.waitForExistence(timeout: 5) && shareDismiss.isHittable,
                          "The system share sheet should provide an accessible dismiss control\n\(app.debugDescription)")
            VisualAudit.capture("Workout system share sheet; no recipient selected")
            shareDismiss.auditTap()
            let shareDismissed = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "exists == false"), object: sharePreviewTitle
            )
            XCTAssertEqual(XCTWaiter.wait(for: [shareDismissed], timeout: 8), .completed,
                           "Dismissing system share should remove its preview")
            XCTAssertTrue(app.descendants(matching: .any)[AXID.workoutCompletionSheet].firstMatch
                .waitForExistence(timeout: 5), "Share cancellation should return to workout completion")
            XCTAssertTrue(completionSummary.waitForExistence(timeout: 5),
                          "Share cancellation should preserve the exercise and set summary")
            VisualAudit.capture("Workout completion after dismissing system share")
        }

        let completionDoneButton = app.descendants(matching: .any)[AXID.workoutCompletionDone].firstMatch
        XCTAssertTrue(completionDoneButton.waitForExistence(timeout: 5), "Workout completion done button should exist")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.workoutCompletionDone, maxSwipes: 6))
        completionDoneButton.auditTap()
        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.exerciseViewScreen].firstMatch.waitForExistence(timeout: 10),
            "Completion sheet dismissal should return to Exercise root"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.exerciseStartScreen].firstMatch.waitForNonExistence(timeout: 8),
            "The outer workout preparation sheet must close before asking for a review"
        )
        if let reviewAttempt {
            let promptAppears = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in self.nativeWorkoutReviewDismissButton().exists }, object: app
            )
            if reviewAttempt != 3 {
                XCTAssertEqual(XCTWaiter.wait(for: [promptAppears], timeout: 2), .timedOut,
                               "Review should not appear after completed workout \(reviewAttempt)")
            } else {
                // StoreKit displays the native dialog in development mode. The shipping
                // app can legitimately suppress it according to App Store policy.
                XCTAssertEqual(XCTWaiter.wait(for: [promptAppears], timeout: 12), .completed,
                              "The native StoreKit review prompt should appear after workout three.\n\(app.debugDescription)")
                let dismiss = nativeWorkoutReviewDismissButton()
                let promptHost = nativeWorkoutReviewHost()
                let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                screenshot.name = "Native StoreKit review after third completed workout"
                screenshot.lifetime = .keepAlways
                add(screenshot)
                XCTAssertTrue(promptHost.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "Dune")).firstMatch.exists,
                              "The native review prompt should name DUNE.\n\(promptHost.debugDescription)")
                XCTAssertEqual(promptHost.buttons.matching(identifier: "star").count, 5,
                               "The native StoreKit prompt should expose five star controls")
                dismiss.tap()
                let dismissed = XCTNSPredicateExpectation(
                    predicate: NSPredicate(format: "exists == false"), object: dismiss
                )
                XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: 8), .completed)
                XCTAssertTrue(app.descendants(matching: .any)[AXID.exerciseViewScreen].firstMatch.exists,
                              "Not Now should leave the saved workout flow on Exercise")
            }
        }
    }

    private func nativeWorkoutReviewDismissButton() -> XCUIElement {
        nativeWorkoutReviewHost().buttons.matching(NSPredicate(format: "label IN %@", ["Not Now", "지금 안 함", "今はしない"])).firstMatch
    }

    private func nativeWorkoutReviewHost() -> XCUIApplication {
        // The operating system's language may differ from the app's language, and
        // the actual StoreKit view can be exposed as buttons rather than XCUI alerts.
        if app.buttons.matching(identifier: "star").firstMatch.exists { return app }
        return XCUIApplication(bundleIdentifier: "com.apple.springboard")
    }

    func testWeeklyPlanExerciseNoteSavesAndReopensWithPreviousSets() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "--ui-reset-weekly-workout-plan", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        launchApp(with: configuration)
        openTemplateList()
        XCTAssertTrue(app.waitAndTapToolbarAction("workout-weekly-plan-open"))
        let plan = app.descendants(matching: .any)["weekly-workout-plan"].firstMatch
        XCTAssertTrue(plan.waitForExistence(timeout: 8))
        let templateList = app.scrollViews["weekly-plan-template-list"].firstMatch
        XCTAssertTrue(templateList.waitForExistence(timeout: 5))
        let templateID = "weekly-plan-template-22222222-2222-4222-8222-222222222222"
        XCTAssertTrue(app.revealFullyVisible(templateID, in: templateList, maxMoves: 16))
        app.buttons[templateID].firstMatch.auditTap()

        let exerciseLinkID = "weekly-plan-exercise-detail-\(Fixture.benchPressID)"
        XCTAssertTrue(app.revealFullyVisible(exerciseLinkID, in: templateList, maxMoves: 16))
        let link = app.buttons[exerciseLinkID].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 5) && link.isHittable)
        captureWorkoutNoteState("W15 planned bench press entry")
        link.auditTap()
        let previous = app.descendants(matching: .any)["planned-exercise-previous-workout"].firstMatch
        XCTAssertTrue(previous.waitForExistence(timeout: 8), "Planned exercise should open within the current navigation flow")
        let detailScroll = app.scrollViews.containing(.any, identifier: "planned-exercise-previous-workout").firstMatch
        XCTAssertTrue(detailScroll.waitForExistence(timeout: 5))
        let activityTab = app.tabBars.buttons.matching(NSPredicate(
            format: "identifier == %@ OR label == %@", "tab-activity", "Activity"
        )).firstMatch
        if activityTab.exists {
            XCTAssertTrue(activityTab.isSelected, "Opening planned exercise guidance must keep the Activity tab selected")
        }

        // SwiftUI propagates the section identifier to its children; the first
        // match can be a leaf. Scope row labels to the visible detail scroll.
        // The default bench fixture contains three completed sets of ten reps.
        let lastSet = detailScroll.staticTexts.matching(NSPredicate(format: "label == %@", "Set 3")).firstMatch
        XCTAssertTrue(lastSet.waitForExistence(timeout: 8), "The planned exercise should resolve its actual previous record")
        for _ in 0..<8 where !lastSet.isHittable { detailScroll.swipeUp(velocity: .slow) }
        XCTAssertTrue(lastSet.isHittable)
        XCTAssertEqual(detailScroll.staticTexts.matching(NSPredicate(format: "label == %@", "10 reps")).count, 3)
        XCTAssertFalse(detailScroll.staticTexts.matching(NSPredicate(format: "label == %@", "No previous sets for this exercise")).firstMatch.exists)
        captureWorkoutNoteState("W15 planned exercise previous three completed sets")

        XCTAssertTrue(app.revealFullyVisible("workout-exercise-note-edit", in: detailScroll, maxMoves: 12))
        app.buttons["workout-exercise-note-edit"].firstMatch.auditTap()
        XCTAssertTrue(app.fillTextInput("workout-exercise-note-input", with: "Keep shoulders down in the next planned session"))
        captureWorkoutNoteState("W15 planned exercise note editor")
        app.buttons["workout-exercise-note-save"].firstMatch.auditTap()
        XCTAssertTrue(app.revealFullyVisible("workout-exercise-note-value", in: detailScroll, maxMoves: 12))
        let note = app.staticTexts["workout-exercise-note-value"].firstMatch
        let saved = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", "Keep shoulders down in the next planned session"), object: note
        )
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 5), .completed)
        captureWorkoutNoteState("W15 planned exercise saved reusable note")

        tapBackButton()
        XCTAssertTrue(plan.waitForExistence(timeout: 8), "Back should return to the same weekly plan")
        XCTAssertTrue(app.revealFullyVisible(exerciseLinkID, in: templateList, maxMoves: 12))
        app.buttons[exerciseLinkID].firstMatch.auditTap()
        XCTAssertTrue(previous.waitForExistence(timeout: 8))
        XCTAssertTrue(app.revealFullyVisible("workout-exercise-note-value", in: detailScroll, maxMoves: 12))
        XCTAssertEqual(note.label, "Keep shoulders down in the next planned session")
        XCTAssertTrue(lastSet.waitForExistence(timeout: 5))
        captureWorkoutNoteState("W15 reopened planned exercise retains note and previous sets")
    }

    func testPlannedRoutineExerciseDetailUsesWorkoutPreparation() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "--ui-reset-weekly-workout-plan", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        launchApp(with: configuration)
        openTemplateList()
        XCTAssertTrue(app.waitAndTapToolbarAction("workout-weekly-plan-open"))
        let templateList = app.scrollViews["weekly-plan-template-list"].firstMatch
        XCTAssertTrue(templateList.waitForExistence(timeout: 5))
        let routine = "weekly-plan-routine-strength30"
        XCTAssertTrue(app.revealFullyVisible(routine, in: templateList, maxMoves: 16))
        app.buttons[routine].firstMatch.auditTap()

        let exercise = "weekly-plan-exercise-detail-bodyweight-squat"
        XCTAssertTrue(app.revealFullyVisible(exercise, in: templateList, maxMoves: 16))
        app.buttons[exercise].firstMatch.auditTap()
        XCTAssertTrue(app.buttons["planned-exercise-prepare"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["planned-exercise-start"].firstMatch.exists)
        app.buttons["planned-exercise-prepare"].firstMatch.auditTap()
        XCTAssertTrue(app.buttons["workout-menu-checkin"].firstMatch.waitForExistence(timeout: 5),
                      "Planned routine exercise detail must pass through the same preparation and check-in screen")
    }

    func testWeeklyPlanAssignsTemplateToSelectedDay() throws {
        openTemplateList()
        XCTAssertTrue(app.waitAndTapToolbarAction("workout-weekly-plan-open"),
                      "Templates should expose weekly planning directly or in toolbar overflow\n\(app.debugDescription)")
        let plan = app.descendants(matching: .any)["weekly-workout-plan"].firstMatch
        XCTAssertTrue(plan.waitForExistence(timeout: 8), "Weekly plan should open")

        let remove = app.buttons["weekly-plan-remove"].firstMatch
        if remove.exists {
            remove.auditTap()
        }

        let assignTemplate = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "weekly-plan-template-", Fixture.singleTemplate
        )).firstMatch
        XCTAssertTrue(assignTemplate.waitForExistence(timeout: 5), "Seeded template should be available for assignment")
        let templateList = app.scrollViews["weekly-plan-template-list"].firstMatch
        XCTAssertTrue(templateList.waitForExistence(timeout: 5), "Template pane should expose its scroll container")
        for _ in 0..<4 where !assignTemplate.isHittable {
            templateList.swipeUp()
        }
        XCTAssertTrue(assignTemplate.isHittable, "Template assignment should be accessible without dragging")
        assignTemplate.auditTap()

        let selectedTemplate = app.buttons["weekly-plan-selected-template"].firstMatch
        for _ in 0..<4 where !selectedTemplate.isHittable {
            templateList.swipeDown()
        }
        XCTAssertTrue(selectedTemplate.waitForExistence(timeout: 5), "Selected day should expose its assigned workout")
        XCTAssertTrue(selectedTemplate.label.contains(Fixture.singleTemplate), "Selected day should use the chosen template")
        XCTAssertTrue(app.waitAndTap("weekly-plan-remove"), "Assigned workout should be removable from the plan")
        let assignmentRemoved = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: selectedTemplate
        )
        XCTAssertEqual(XCTWaiter.wait(for: [assignmentRemoved], timeout: 5), .completed,
                       "Removing the assignment should restore the selected day to a rest day")
        XCTAssertTrue(assignTemplate.exists, "Removing a plan assignment must preserve the template")
    }

    func testTemplateListSupportsCreateEditAndTemplateStart() throws {
        if VisualAudit.isEnabled {
            executionTimeAllowance = 600
            var configuration = launchConfiguration
            configuration.additionalArguments += [
                "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
            ]
            launchApp(with: configuration)
            XCTAssertTrue(app.hasPrimaryNavigation(timeout: 8))
        }
        openTemplateList()

        func revealWholeRow(_ row: XCUIElement, in list: XCUIElement, preferUp: Bool, maxDrags: Int = 16) -> Bool {
            guard list.waitForExistence(timeout: 5) else { return false }
            for _ in 0..<maxDrags {
                let viewport = list.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 8, dy: 80)
                if row.exists && viewport.contains(row.frame) && row.isHittable { return true }
                let moveUp = row.exists ? row.frame.midY >= viewport.midY : preferUp
                let startY: CGFloat = moveUp ? 0.72 : 0.28
                let endY: CGFloat = moveUp ? 0.47 : 0.53
                list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: startY))
                    .press(forDuration: 0.05, thenDragTo: list.coordinate(
                        withNormalizedOffset: CGVector(dx: 0.5, dy: endY)
                    ), withVelocity: .slow, thenHoldForDuration: 0.2)
            }
            let viewport = list.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 8, dy: 80)
            return row.exists && viewport.contains(row.frame) && row.isHittable
        }

        let addButton = app.descendants(matching: .any)[AXID.workoutTemplateListAdd].firstMatch
        XCTAssertTrue(addButton.waitForExistence(timeout: 5), "Template add button should exist")
        addButton.auditTap()

        let templateForm = app.descendants(matching: .any)[AXID.templateFormScreen].firstMatch
        XCTAssertTrue(templateForm.waitForExistence(timeout: 8), "Template form should appear")

        let saveButton = app.buttons[AXID.templateFormSave].firstMatch
        XCTAssertTrue(saveButton.waitForExistence(timeout: 5), "Template save button should exist")
        XCTAssertFalse(saveButton.isEnabled, "Template save should be disabled without name and entries")

        let addExercise = app.buttons[AXID.templateFormAddExercise].firstMatch
        let formScroll = app.collectionViews[AXID.templateFormScreen].firstMatch
        XCTAssertTrue(formScroll.waitForExistence(timeout: 5), "Template form should expose its scroll viewport")
        for _ in 0..<12 {
            let viewport = formScroll.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 8, dy: 12)
            if addExercise.exists && viewport.contains(addExercise.frame) && addExercise.isHittable { break }
            if addExercise.exists && addExercise.frame.midY < viewport.midY {
                formScroll.swipeDown(velocity: .slow)
            } else {
                formScroll.swipeUp(velocity: .slow)
            }
        }
        XCTAssertTrue(addExercise.exists && addExercise.isHittable
                      && formScroll.frame.intersection(app.windows.firstMatch.frame)
                        .insetBy(dx: 8, dy: 12).contains(addExercise.frame),
                      "The whole Add Exercise button should be revealed before tapping")
        VisualAudit.capture("Template form revealed Add Exercise row at maximum AX")
        addExercise.auditTap()

        let createCustomButton = app.descendants(matching: .any)[AXID.pickerCreateCustomButton].firstMatch
        XCTAssertTrue(createCustomButton.waitForExistence(timeout: 8), "Create custom button should exist in full picker")
        createCustomButton.auditTap()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.createCustomExerciseScreen].firstMatch.waitForExistence(timeout: 8),
            "Create custom exercise screen should appear"
        )
        XCTAssertTrue(
            app.fillTextInput(AXID.createCustomExerciseName, with: Fixture.customExercise),
            "Custom exercise name should be editable"
        )
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists {
            let returnKey = keyboard.buttons["Return"].firstMatch
            XCTAssertTrue(returnKey.waitForExistence(timeout: 3) && returnKey.isHittable,
                          "The custom exercise name keyboard should expose Return")
            returnKey.auditTap()
            let keyboardDismissed = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "exists == false"), object: keyboard
            )
            XCTAssertEqual(XCTWaiter.wait(for: [keyboardDismissed], timeout: 5), .completed,
                           "Return should dismiss the keyboard before revealing muscles")
        }
        XCTAssertEqual(app.textFields[AXID.createCustomExerciseName].firstMatch.value as? String,
                       Fixture.customExercise, "Dismissing the keyboard should preserve the custom name")
        let shouldersChip = app.buttons[AXID.createCustomExerciseMuscle("shoulders")].firstMatch
        let customForm = app.collectionViews[AXID.createCustomExerciseScreen].firstMatch
        XCTAssertTrue(revealWholeRow(shouldersChip, in: customForm, preferUp: true, maxDrags: 20),
                      "The whole Shoulders chip should be revealed below the form's input controls")
        if VisualAudit.isEnabled {
            let musclesHeading = app.staticTexts["Primary Muscles"].firstMatch
            XCTAssertTrue(musclesHeading.exists, "The muscle section heading should provide a text-height reference")
            XCTAssertEqual(shouldersChip.label, "Shoulders", "The full muscle label should remain exposed")
            XCTAssertLessThanOrEqual(shouldersChip.frame.height, musclesHeading.frame.height,
                                     "Shoulders should not stack into more lines than the two-word section heading")
            XCTAssertGreaterThan(shouldersChip.frame.width, shouldersChip.frame.height,
                                 "The Shoulders chip should stay wider than its text stack")
        }
        VisualAudit.capture("Custom exercise Shoulders chip fully revealed above keyboard area")
        shouldersChip.auditTap()
        app.descendants(matching: .any)[AXID.createCustomExerciseCreate].firstMatch.auditTap()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.templateFormScreen].firstMatch.waitForExistence(timeout: 8),
            "Template form should return after custom exercise creation"
        )
        let templateName = app.textFields[AXID.templateFormName].firstMatch
        XCTAssertTrue(revealWholeRow(templateName, in: formScroll, preferUp: false),
                      "Template name should be reachable after returning from custom exercise creation")
        XCTAssertTrue(app.fillTextInput(AXID.templateFormName, with: Fixture.createdTemplate), "Template name should be editable")
        XCTAssertTrue(saveButton.isEnabled, "Template save should enable after required inputs")
        saveButton.auditTap()

        let createdTemplateRow = app.buttons[AXID.workoutTemplateRow(Fixture.createdTemplate)].firstMatch
        let templateList = app.collectionViews[AXID.workoutTemplateListScreen].firstMatch
        XCTAssertTrue(revealWholeRow(createdTemplateRow, in: templateList, preferUp: false),
                      "Created template should appear as a whole row in the list")

        let seedCell = app.buttons[AXID.workoutTemplateRow(Fixture.singleTemplate)].firstMatch
        XCTAssertTrue(revealWholeRow(seedCell, in: templateList, preferUp: true),
                      "Seeded single template should be fully reachable for editing")
        seedCell.swipeRight()

        let editButton = app.buttons[AXID.workoutTemplateEdit(Fixture.singleTemplate)].firstMatch
        XCTAssertTrue(editButton.waitForExistence(timeout: 5), "Edit swipe action should appear")
        editButton.auditTap()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.templateFormScreen].firstMatch.waitForExistence(timeout: 8),
            "Edit template form should appear"
        )
        XCTAssertTrue(revealWholeRow(templateName, in: formScroll, preferUp: false),
                      "Existing template name should be reachable for editing")
        XCTAssertTrue(app.fillTextInput(AXID.templateFormName, with: Fixture.updatedTemplate), "Seeded template name should be editable")
        app.buttons[AXID.templateFormSave].firstMatch.auditTap()

        let updatedRow = app.buttons[AXID.workoutTemplateRow(Fixture.updatedTemplate)].firstMatch
        XCTAssertTrue(revealWholeRow(updatedRow, in: templateList, preferUp: false),
                      "Updated template should appear as a whole row")

        let circuitTemplate = app.buttons[AXID.workoutTemplateRow(Fixture.circuitTemplate)].firstMatch
        XCTAssertTrue(revealWholeRow(circuitTemplate, in: templateList, preferUp: true),
                      "Seeded circuit template should be fully reachable before starting")
        XCTAssertTrue(circuitTemplate.label.contains("Squat") && circuitTemplate.label.contains("Bench Press"),
                      "Seeded circuit should list both expected exercises before starting")
        if VisualAudit.isEnabled {
            VisualAudit.capture("Circuit Builder list row with Squat and Bench Press")
        }
        circuitTemplate.auditTap()
        if VisualAudit.isEnabled {
            let container = app.descendants(matching: .any)[AXID.templateWorkoutContainerScreen].firstMatch
            if !container.waitForExistence(timeout: 2) {
                // Keep the row-center failure evidence, then test a painted label.
                let title = circuitTemplate.staticTexts.firstMatch
                if title.exists && title.isHittable { title.auditTap() }
            }
        }

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.templateWorkoutContainerScreen].firstMatch.waitForExistence(timeout: 10),
            "Template workout container should open for multi-exercise template"
        )
        if VisualAudit.isEnabled {
            let sessionProgress = app.staticTexts.matching(NSPredicate(
                format: "identifier == %@ AND label == %@", AXID.workoutSessionScreen, "Exercise 1 of 2"
            )).firstMatch
            XCTAssertTrue(app.navigationBars[Fixture.circuitTemplate].firstMatch.waitForExistence(timeout: 5)
                          || sessionProgress.waitForExistence(timeout: 2),
                          "The presented container should retain the selected circuit identity")
            VisualAudit.capture("Circuit Builder workout container with first exercise")
        }
        let transitionStart = app.buttons[AXID.templateWorkoutTransitionStart].firstMatch
        let workoutSessionDone = app.buttons[AXID.workoutSessionDone].firstMatch
        XCTAssertTrue(
            waitForEither(transitionStart, workoutSessionDone, timeout: 8),
            "Template workflow should expose a transition start CTA or enter the workout session directly"
        )
        if transitionStart.exists {
            if VisualAudit.isEnabled {
                XCTAssertTrue(app.windows.firstMatch.frame.insetBy(dx: 4, dy: 4).contains(transitionStart.frame),
                              "The whole template Start action should fit in the window")
            }
            transitionStart.auditTap()
        }

        XCTAssertTrue(
            workoutSessionDone.waitForExistence(timeout: 10),
            "Starting the template transition should enter the workout session lane"
        )
        XCTAssertTrue(app.staticTexts["Exercise 1 of 2"].firstMatch.waitForExistence(timeout: 5),
                      "The workout should retain two-exercise template progress")
        XCTAssertTrue(app.staticTexts["바벨 스쿼트"].firstMatch.waitForExistence(timeout: 5),
                      "The workout session should begin with the circuit's first library exercise")
        VisualAudit.capture("Circuit Builder first workout session with two-exercise progress")
    }

    func testVisualAuditCustomMuscleChipFoldReadability() throws {
        guard VisualAudit.isEnabled,
              ProcessInfo.processInfo.environment["DUNE_VISUAL_AUDIT_FOLD"] == "1" else {
            throw XCTSkip("Opt-in native custom muscle chip fold audit only")
        }
        executionTimeAllowance = 600
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        launchApp(with: configuration)
        XCTAssertTrue(app.hasPrimaryNavigation(timeout: 8))
        openTemplateList()

        func revealWhole(_ element: XCUIElement, in scroll: XCUIElement, maxDrags: Int = 20) -> Bool {
            guard scroll.waitForExistence(timeout: 5) else { return false }
            let navigationTitle = scroll.identifier == AXID.templateFormScreen ? "New Template" : "New Exercise"
            let navigationBar = app.navigationBars[navigationTitle].firstMatch
            func viewport() -> CGRect {
                let base = scroll.frame.intersection(app.windows.firstMatch.frame)
                let top = max(base.minY, navigationBar.exists ? navigationBar.frame.maxY + 4 : base.minY + 80)
                return CGRect(x: base.minX + 8, y: top, width: max(0, base.width - 16),
                              height: max(0, base.maxY - 12 - top))
            }
            for attempt in 0..<maxDrags {
                let visible = viewport()
                if element.exists && visible.contains(element.frame) && element.isHittable { return true }
                let moveUp = element.exists ? element.frame.midY >= visible.midY : attempt < maxDrags / 2
                let startY: CGFloat = moveUp ? 0.72 : 0.28
                let endY: CGFloat = moveUp ? 0.47 : 0.53
                scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: startY))
                    .press(forDuration: 0.05, thenDragTo: scroll.coordinate(
                        withNormalizedOffset: CGVector(dx: 0.5, dy: endY)
                    ), withVelocity: .slow, thenHoldForDuration: 0.2)
            }
            return element.exists && viewport().contains(element.frame) && element.isHittable
        }

        let listAdd = app.buttons[AXID.workoutTemplateListAdd].firstMatch
        XCTAssertTrue(listAdd.waitForExistence(timeout: 5) && listAdd.isHittable)
        listAdd.auditTap()
        let form = app.collectionViews[AXID.templateFormScreen].firstMatch
        let addExercise = app.buttons[AXID.templateFormAddExercise].firstMatch
        XCTAssertTrue(revealWhole(addExercise, in: form), "Add Exercise should be wholly reachable in the form")
        addExercise.auditTap()
        let createCustom = app.buttons[AXID.pickerCreateCustomButton].firstMatch
        XCTAssertTrue(createCustom.waitForExistence(timeout: 8) && createCustom.isHittable)
        createCustom.auditTap()

        let customForm = app.collectionViews[AXID.createCustomExerciseScreen].firstMatch
        let shoulders = app.buttons[AXID.createCustomExerciseMuscle("shoulders")].firstMatch
        XCTAssertTrue(revealWhole(shoulders, in: customForm), "Shoulders should be reachable in the custom form")
        let heading = app.staticTexts["Primary Muscles"].firstMatch
        XCTAssertTrue(heading.exists && heading.frame.height > 0,
                      "The two-word section heading should provide a measured text-height reference")
        let headingHeight = heading.frame.height

        for state in ["closed", "openFlat", "partiallyOpen"] {
            VisualAudit.capture("FOLD:\(state)")
            XCTAssertTrue(revealWhole(shoulders, in: customForm),
                          "The whole Shoulders chip should remain reachable after \(state)")
            XCTAssertEqual(shoulders.label, "Shoulders", "The full muscle label should remain exposed")
            XCTAssertLessThanOrEqual(shoulders.frame.height, headingHeight,
                                     "Shoulders should not form a multi-character vertical stack in \(state)")
            XCTAssertGreaterThan(shoulders.frame.width, shoulders.frame.height,
                                 "The Shoulders chip should remain wider than its label stack in \(state)")
            VisualAudit.capture("Custom exercise \(state) full Shoulders chip and label")
        }

        let customCancel = app.navigationBars["New Exercise"].buttons["Cancel"].firstMatch
        XCTAssertTrue(customCancel.waitForExistence(timeout: 5) && customCancel.isHittable)
        customCancel.auditTap()
        let pickerCancel = app.buttons[AXID.pickerCancelButton].firstMatch
        XCTAssertTrue(pickerCancel.waitForExistence(timeout: 5) && pickerCancel.isHittable)
        pickerCancel.auditTap()
        let formCancel = app.buttons[AXID.templateFormCancel].firstMatch
        XCTAssertTrue(formCancel.waitForExistence(timeout: 5) && formCancel.isHittable)
        formCancel.auditTap()
        XCTAssertTrue(app.collectionViews[AXID.workoutTemplateListScreen].firstMatch.waitForExistence(timeout: 8),
                      "Cancel should return to the template list without saving a test exercise")
    }

    func testVisualAuditCompoundSessionAtNormalText() throws {
        try auditB14CompoundSession(maximumText: false)
    }

    func testVisualAuditCompoundSessionAtMaximumText() throws {
        try auditB14CompoundSession(maximumText: true)
    }

    private func auditB14CompoundSession(maximumText: Bool) throws {
        guard VisualAudit.isEnabled else { throw XCTSkip("Opt-in B14 native visual audit only") }
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-UIPreferredContentSizeCategoryName",
            maximumText ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        ]
        launchApp(with: configuration)
        let size = maximumText ? "MAX" : "normal"
        openExerciseViewFromRecentWorkouts()
        XCTAssertTrue(app.waitAndTapToolbarAction(AXID.exerciseToolbarAdd, timeout: 8))
        let option = app.buttons[AXID.exerciseMenuCompound].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5) && option.isHittable)
        option.auditTap()
        let setup = app.collectionViews[AXID.compoundWorkoutSetupScreen].firstMatch
        XCTAssertTrue(setup.waitForExistence(timeout: 8))
        let superset = setup.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Superset")).firstMatch
        XCTAssertTrue(superset.waitForExistence(timeout: 5) && superset.isHittable)
        if maximumText { superset.auditTap() }
        let circuit = app.buttons.matching(NSPredicate(format: "label == %@", "Circuit")).firstMatch
        XCTAssertTrue(circuit.waitForExistence(timeout: 5) && circuit.isHittable)
        circuit.auditTap()
        XCTAssertTrue(app.staticTexts["Cycle through 3+ exercises in rounds."].firstMatch.waitForExistence(timeout: 5))
        VisualAudit.capture("W19 \(size) Circuit mode and full label")
        let circuitSelected = setup.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Circuit")).firstMatch
        if maximumText { circuitSelected.auditTap() }
        let supersetChoice = app.buttons.matching(NSPredicate(format: "label == %@", "Superset")).firstMatch
        XCTAssertTrue(supersetChoice.waitForExistence(timeout: 5) && supersetChoice.isHittable)
        supersetChoice.auditTap()
        XCTAssertTrue(app.staticTexts["Alternate between 2 exercises with minimal rest."].firstMatch
            .waitForExistence(timeout: 5))

        let add = app.buttons[AXID.compoundWorkoutSetupAddExercise].firstMatch
        XCTAssertTrue(openCompoundPicker(using: add, in: setup), "W20 full picker should open")
        let picker = app.descendants(matching: .any)[AXID.pickerRootList].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        VisualAudit.capture("W20 \(size) full compound exercise picker")
        let benchID = AXID.pickerExerciseRow(Fixture.benchPressID)
        XCTAssertTrue(app.scrollToHittablePickerElementIfNeeded(benchID, maxSwipes: 8))
        let bench = app.buttons[benchID].firstMatch
        XCTAssertTrue(bench.waitForExistence(timeout: 5) && bench.isHittable)
        bench.auditTap()
        XCTAssertTrue(setup.waitForExistence(timeout: 8))
        addCompoundExercise("barbell-squat")
        let count = app.descendants(matching: .any)[AXID.compoundWorkoutSetupSelectionCount].firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 5))
        XCTAssertEqual(count.label, "Exercises (2)")
        let start = app.buttons[AXID.compoundWorkoutSetupStart].firstMatch
        for _ in 0..<12 where !(start.exists && start.isHittable) { setup.swipeUp(velocity: .slow) }
        XCTAssertTrue(start.waitForExistence(timeout: 5) && start.isHittable && start.isEnabled)
        VisualAudit.capture("W19 \(size) selected exercises and Start")
        start.auditTap()

        let session = app.scrollViews[AXID.compoundWorkoutScreen].firstMatch
        XCTAssertTrue(session.waitForExistence(timeout: 10))
        XCTAssertTrue(session.staticTexts["Round 1 / 3"].firstMatch.waitForExistence(timeout: 5))
        let elapsed = session.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]+:[0-9]{2}")).firstMatch
        XCTAssertTrue(elapsed.waitForExistence(timeout: 5), "W21 elapsed time must remain visible")
        let squatTab = session.buttons.matching(NSPredicate(format: "label CONTAINS %@", "바벨 스쿼트")).firstMatch
        let tabStrip = session.scrollViews.firstMatch
        for _ in 0..<8 where !(squatTab.exists && squatTab.isHittable) { tabStrip.swipeLeft(velocity: .slow) }
        XCTAssertTrue(squatTab.waitForExistence(timeout: 5) && squatTab.isHittable)
        VisualAudit.capture("W21 \(size) round time and exercise tabs")
        squatTab.auditTap()
        let benchTab = session.buttons.matching(NSPredicate(format: "label CONTAINS %@", Fixture.benchPressLocalizedName)).firstMatch
        for _ in 0..<8 where !(benchTab.exists && benchTab.isHittable) { tabStrip.swipeRight(velocity: .slow) }
        XCTAssertTrue(benchTab.exists && benchTab.isHittable)
        benchTab.auditTap()
        let summary = session.staticTexts["Summary"].firstMatch
        for _ in 0..<16 where !(summary.exists && summary.isHittable) { session.swipeUp(velocity: .slow) }
        XCTAssertTrue(summary.exists && summary.isHittable)
        XCTAssertGreaterThanOrEqual(session.staticTexts.matching(NSPredicate(format: "label == %@", "0 sets")).count, 2)
        VisualAudit.capture("W21 \(size) two-exercise summary")
        let next = session.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Next Exercise")).firstMatch
        for _ in 0..<10 where !(next.exists && next.isHittable) { session.swipeDown(velocity: .slow) }
        XCTAssertTrue(next.waitForExistence(timeout: 5) && next.isHittable)
        next.auditTap()
        let addTime = app.buttons["+30s"].firstMatch
        let transitionStart = app.buttons["Start"].firstMatch
        for _ in 0..<16 where !(addTime.exists && addTime.isHittable && transitionStart.exists && transitionStart.isHittable) {
            session.swipeUp(velocity: .slow)
        }
        let window = app.windows.firstMatch.frame.insetBy(dx: 4, dy: 4)
        XCTAssertTrue(addTime.exists && addTime.isHittable && window.contains(addTime.frame))
        XCTAssertTrue(transitionStart.exists && transitionStart.isHittable && window.contains(transitionStart.frame))
        let completeSet = session.descendants(matching: .any)["set-row-complete-1"].firstMatch
        XCTAssertFalse(completeSet.exists, "Sets must wait for the next exercise to start")
        VisualAudit.capture("W21 \(size) transition plus30 and Start")
        transitionStart.auditTap()
        XCTAssertTrue(completeSet.waitForExistence(timeout: 5), "Start should enable the next exercise's sets")
        XCTAssertTrue(session.staticTexts["Round 1 / 3"].firstMatch.waitForExistence(timeout: 5))
        tapBackButton()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.exerciseViewScreen].firstMatch.waitForExistence(timeout: 8))
    }

    func testVisualAuditTemplateTransitionAtNormalText() throws {
        try auditB14TemplateTransition(maximumText: false)
    }

    func testVisualAuditTemplateTransitionAtMaximumText() throws {
        try auditB14TemplateTransition(maximumText: true)
    }

    private func auditB14TemplateTransition(maximumText: Bool) throws {
        guard VisualAudit.isEnabled else { throw XCTSkip("Opt-in B14 native visual audit only") }
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-UIPreferredContentSizeCategoryName",
            maximumText ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        ]
        launchApp(with: configuration)
        let size = maximumText ? "MAX" : "normal"
        ensureActivityRoot()
        let root = app.scrollViews[AXID.activityRootScroll].firstMatch
        XCTAssertTrue(root.waitForExistence(timeout: 5))
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", Fixture.circuitTemplate)).firstMatch
        for _ in 0..<40 {
            let viewport = root.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 4, dy: 12)
            if card.exists && card.isHittable && viewport.contains(card.frame) { break }
            if card.exists && card.frame.midY >= viewport.minY && card.frame.midY <= viewport.maxY
                && (card.frame.minX >= viewport.maxX || card.frame.maxX <= viewport.minX) {
                // Normal text uses a horizontal template strip; MAX uses a vertical stack.
                let window = app.windows.firstMatch
                let direction: CGFloat = card.frame.minX >= viewport.maxX ? -1 : 1
                let startX = direction < 0 ? viewport.maxX - 32 : viewport.minX + 32
                let start = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
                    dx: startX - window.frame.minX, dy: card.frame.midY - window.frame.minY
                ))
                start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(
                    dx: direction * viewport.width * 0.55, dy: 0
                )))
            } else if card.exists && card.frame.midY < viewport.midY {
                root.swipeDown(velocity: .slow)
            } else {
                root.swipeUp(velocity: .slow)
            }
        }
        let viewport = root.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 4, dy: 12)
        XCTAssertTrue(card.exists && card.isHittable && viewport.contains(card.frame),
                      "Seeded Circuit Builder card must be fully visible in Activity")
        card.auditTap()
        let container = app.descendants(matching: .any)[AXID.templateWorkoutContainerScreen].firstMatch
        XCTAssertTrue(container.waitForExistence(timeout: 5), "W16 wrapper should open from Activity template card")
        let transition = app.descendants(matching: .any)[AXID.templateWorkoutTransitionScreen].firstMatch
        XCTAssertTrue(transition.exists, "W22 auto transition must be observed before its five-second advance")
        let defaults = ["2 sets", "6 reps", "80 kg"]
        for label in defaults {
            let value = app.staticTexts.matching(NSPredicate(
                format: "identifier == %@ AND label == %@", AXID.templateWorkoutTransitionScreen, label
            )).firstMatch
            XCTAssertTrue(value.exists, "W22 original \(label) default should appear")
        }
        VisualAudit.capture("W22 \(size) template defaults transition")
        XCTAssertTrue(app.staticTexts["Exercise 1 of 2"].firstMatch.waitForExistence(timeout: 10),
                      "W16 should advance to the first session")
        VisualAudit.capture("W16 \(size) first template session after transition")
    }

    func testTemplateWorkoutContainerCloseDismissesFullScreenFlow() throws {
        openTemplateList()

        let circuitTemplate = app.buttons[AXID.workoutTemplateRow(Fixture.circuitTemplate)].firstMatch
        XCTAssertTrue(circuitTemplate.waitForExistence(timeout: 8), "Seeded multi template should exist")
        circuitTemplate.auditTap()
        if VisualAudit.isEnabled {
            let container = app.descendants(matching: .any)[AXID.templateWorkoutContainerScreen].firstMatch
            if !container.waitForExistence(timeout: 2) {
                // Keep the row-center failure evidence, then test a painted label.
                let title = circuitTemplate.staticTexts.firstMatch
                if title.exists && title.isHittable { title.auditTap() }
            }
        }

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.templateWorkoutContainerScreen].firstMatch.waitForExistence(timeout: 10),
            "Template workout container should open for multi-exercise template"
        )

        let closeButton = app.buttons[AXID.templateWorkoutContainerClose].firstMatch
        XCTAssertTrue(closeButton.waitForExistence(timeout: 5), "Template container close button should exist")
        closeButton.auditTap()

        let endTemplate = app.buttons[AXID.templateWorkoutContainerEnd].firstMatch
        XCTAssertTrue(endTemplate.waitForExistence(timeout: 5), "Template end confirmation should appear")
        endTemplate.auditTap()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.workoutTemplateListScreen].firstMatch.waitForExistence(timeout: 10),
            "Ending the template flow should return to the template list"
        )
    }

    func testCompoundWorkoutSetupStartsWorkoutAndFinishesFlow() throws {
        openExerciseViewFromRecentWorkouts()

        let addMenu = app.descendants(matching: .any)[AXID.exerciseToolbarAdd].firstMatch
        XCTAssertTrue(addMenu.waitForExistence(timeout: 5), "Exercise add menu should exist")
        addMenu.auditTap()

        let compoundOption = app.descendants(matching: .any)[AXID.exerciseMenuCompound].firstMatch
        XCTAssertTrue(compoundOption.waitForExistence(timeout: 5), "Superset / Circuit menu item should exist")
        compoundOption.auditTap()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.compoundWorkoutSetupScreen].firstMatch.waitForExistence(timeout: 8),
            "Compound workout setup should appear"
        )

        addCompoundExercise(Fixture.benchPressID)
        addCompoundExercise("barbell-squat")

        let selectionCount = app.descendants(matching: .any)[AXID.compoundWorkoutSetupSelectionCount].firstMatch
        XCTAssertTrue(selectionCount.waitForExistence(timeout: 5), "Compound setup selection count should exist")
        XCTAssertEqual(selectionCount.label, "Exercises (2)", "Compound setup should reflect both selected exercises")

        let setupScroll = app.collectionViews[AXID.compoundWorkoutSetupScreen].firstMatch
        let startCandidate = app.buttons[AXID.compoundWorkoutSetupStart].firstMatch
        for _ in 0..<8 where !(startCandidate.exists && startCandidate.isHittable) {
            setupScroll.swipeUp()
        }
        VisualAudit.capture("Compound setup with reachable Start")
        let startButtons = app.descendants(matching: .any)
            .matching(identifier: AXID.compoundWorkoutSetupStart)
            .allElementsBoundByIndex
        let startButton = startButtons.last ?? app.descendants(matching: .any)[AXID.compoundWorkoutSetupStart].firstMatch
        XCTAssertTrue(startButton.waitForExistence(timeout: 5), "Compound start button should exist")
        XCTAssertTrue(
            waitForEnabled(startButton, timeout: 5),
            "Compound start should enable after two selections"
        )
        startButton.auditTap()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.compoundWorkoutScreen].firstMatch.waitForExistence(timeout: 10),
            "Compound workout screen should open"
        )
        VisualAudit.capture("Compound workout active session")

        XCTAssertTrue(
            app.fillTextInput(AXID.setRowField(1, "weight"), with: "60"),
            "Compound workout first set weight should be editable"
        )
        XCTAssertTrue(
            app.fillTextInput(AXID.setRowField(1, "reps"), with: "8"),
            "Compound workout first set reps should be editable"
        )
        XCTAssertEqual(app.textFields[AXID.setRowField(1, "weight")].value as? String, "60")
        XCTAssertEqual(app.textFields[AXID.setRowField(1, "reps")].value as? String, "8")
        VisualAudit.capture("Compound edited values with keyboard")

        let completeSetButton = app.buttons[AXID.setRowComplete(1)].firstMatch
        XCTAssertTrue(completeSetButton.waitForExistence(timeout: 5), "Compound workout complete-set button should exist")
        completeSetButton.auditTap()

        if VisualAudit.isEnabled {
            let sessionScroll = app.scrollViews[AXID.compoundWorkoutScreen].firstMatch
            let skipRest = app.buttons["rest-timer-skip"].firstMatch
            for _ in 0..<16 where !(skipRest.exists && skipRest.isHittable) {
                sessionScroll.swipeUp()
            }
            XCTAssertTrue(skipRest.exists && skipRest.isHittable, "Rest timer Skip must be reachable after completing a set")
            VisualAudit.capture("Compound rest timer with reachable Skip")
            skipRest.auditTap()
        }
        let finishButton = app.buttons[AXID.compoundWorkoutFinish].firstMatch
        for _ in 0..<16 where !(finishButton.exists && finishButton.isHittable) {
            app.scrollViews[AXID.compoundWorkoutScreen].firstMatch.swipeDown()
        }
        XCTAssertTrue(finishButton.waitForExistence(timeout: 5), "Compound workout finish button should exist")
        XCTAssertTrue(waitForEnabled(finishButton, timeout: 5), "Compound workout finish button should enable after one completed set")
        finishButton.auditTap()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.workoutCompletionSheet].firstMatch.waitForExistence(timeout: 10),
            "Finishing a compound workout should show the completion sheet"
        )
    }

    func testCardioFlowReachesSummary() throws {
        try verifyCardioFlowReachesSummary(accessibilityText: true)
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

    func testRunningEnvironmentRoundTripAndSavedHistory() {
        startEnvironmentWorkout("running", mode: "indoor")
        assertEnvironment("indoor")
        switchEnvironment(confirm: false)
        assertEnvironment("indoor")
        switchEnvironment()
        assertEnvironment("outdoor")
        XCTAssertFalse(app.buttons["treadmill-incline-button"].exists)
        captureEnvironment(named: "W24-running-outdoor")
        switchEnvironment()
        assertEnvironment("indoor")
        XCTAssertTrue(app.buttons["treadmill-incline-button"].waitForExistence(timeout: 5))
        finishEnvironmentWorkout("running", expected: "indoor,outdoor,indoor")
    }

    func testWalkingEnvironmentPendingCancelAndResume() {
        startEnvironmentWorkout("walking", mode: "outdoor")
        assertEnvironment("outdoor")
        tapEnvironmentControl("cardio-session-pause-resume")
        assertWorkoutStatus("Paused")
        switchEnvironment()
        assertEnvironment("Indoor on resume")
        captureEnvironment(named: "W24-walking-pending-indoor")
        tapEnvironmentControl("cardio-environment")
        assertEnvironment("outdoor")
        switchEnvironment()
        assertEnvironment("Indoor on resume")
        tapEnvironmentControl("cardio-session-pause-resume")
        assertEnvironment("indoor")
        assertWorkoutStatus("Active")
        finishEnvironmentWorkout("walking", expected: "outdoor,indoor")
    }

    private func assertWorkoutStatus(_ expected: String) {
        let badge = app.descendants(matching: .any)[AXID.cardioSessionScreen].firstMatch
        let state = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", expected), object: badge)
        XCTAssertEqual(XCTWaiter.wait(for: [state], timeout: 5), .completed)
    }

    func testImportedRunningWithoutEnvironmentHistory() {
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "--ui-cardio-atlas-fixture", "--ui-cardio-detail-fixture",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        launchApp(with: configuration)
        openExerciseViewFromRecentWorkouts(maxSwipes: 24)
        let row = AXID.exerciseRow("mock-workout-running-tempo")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(row, maxSwipes: 20))
        app.buttons[row].firstMatch.auditTap()
        let detail = app.scrollViews[AXID.healthkitWorkoutDetailScreen].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["cardio-atlas-journey"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.descendants(matching: .any)["cardio-environment-history"].exists)
        captureEnvironment(named: "W28-imported-running")
    }

    private func startEnvironmentWorkout(_ exercise: String, mode: String) {
        var configuration = launchConfiguration
        configuration.additionalArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        launchApp(with: configuration)
        openQuickStartPicker()
        XCTAssertTrue(app.fillTextInput(AXID.pickerSearchField, with: exercise.capitalized))
        dismissSearchKeyboardIfPresent()
        let detail = AXID.pickerExerciseDetailButton(exercise)
        XCTAssertTrue(app.scrollToHittablePickerElementIfNeeded(detail, maxSwipes: 8))
        app.descendants(matching: .any)[detail].firstMatch.auditTap()
        app.descendants(matching: .any)[AXID.exerciseDetailStart].firstMatch.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.cardioStartScreen].firstMatch.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons[AXID.cardioStartIndoor].exists)
        XCTAssertTrue(app.buttons[AXID.cardioStartOutdoor].exists)
        app.buttons["cardio-start-\(mode)"].firstMatch.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.cardioSessionScreen].firstMatch.waitForExistence(timeout: 8))
    }

    private func tapEnvironmentControl(_ id: String) {
        var button = app.buttons[id].firstMatch
        if id == AXID.cardioSessionConfirmEnd, !button.waitForExistence(timeout: 1) {
            button = app.buttons["End Workout"].firstMatch
        }
        XCTAssertTrue(button.waitForExistence(timeout: 5), id)
        if !button.isHittable {
            if id == "cardio-environment" {
                app.swipeDown()
            } else if id == AXID.cardioSessionEnd || id == "cardio-session-pause-resume" {
                app.swipeUp()
            }
        }
        XCTAssertTrue(waitForHittable(button, timeout: 5), id)
        button.auditTap()
    }

    private func switchEnvironment(confirm: Bool = true) {
        tapEnvironmentControl("cardio-environment")
        let apply = app.buttons["cardio-environment-confirm"].firstMatch
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["cardio-environment-cancel"].exists)
        if !confirm { captureEnvironment(named: "W24-environment-confirmation") }
        tapEnvironmentControl(confirm ? "cardio-environment-confirm" : "cardio-environment-cancel")
        XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
    }

    private func handleCardioPermissions() {
        // SpringBoard keeps the simulator language even when the app runs in English.
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<2 {
            let permission = system.alerts.firstMatch
            guard permission.waitForExistence(timeout: 1) else { break }
            let allow = permission.buttons.matching(NSPredicate(
                format: "identifier == %@ OR label IN %@", "kTCCServiceMotion-allow-button",
                ["Allow While Using App", "Allow Once", "Allow", "OK",
                 "앱을 사용하는 동안 허용", "앱 사용 중에만 허용", "한 번 허용", "허용", "확인",
                 "アプリの使用中は許可", "一度だけ許可", "許可"]
            )).firstMatch
            guard allow.waitForExistence(timeout: 2) else {
                XCTFail("Unexpected permission dialog: \(permission.debugDescription)")
                return
            }
            allow.tap()
        }
    }

    private func assertEnvironment(_ expected: String) {
        let button = app.buttons["cardio-environment"].firstMatch
        handleCardioPermissions()
        let notice = app.alerts["Notice"].firstMatch
        if notice.waitForExistence(timeout: 1) { notice.buttons["OK"].tap() }
        let value = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", expected), object: button)
        XCTAssertEqual(XCTWaiter.wait(for: [value], timeout: 5), .completed, "Expected \(expected), got \(button)")
    }

    private func finishEnvironmentWorkout(_ exercise: String, expected: String) {
        tapEnvironmentControl(AXID.cardioSessionEnd)
        tapEnvironmentControl(AXID.cardioSessionConfirmEnd)
        let summary = app.descendants(matching: .any)[AXID.cardioSessionSummaryScreen].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 10))
        handleCardioPermissions()
        let summaryID = "cardio-environment-summary"
        XCTAssertTrue(app.revealFullyVisible(summaryID, in: summary.scrollViews.firstMatch))
        XCTAssertEqual(app.descendants(matching: .any)[summaryID].firstMatch.value as? String, expected)
        let heading = app.descendants(matching: .any)[summaryID].firstMatch
        if heading.frame.minY > app.frame.height * 0.58 {
            summary.scrollViews.firstMatch.swipeUp(velocity: .slow)
        }
        captureEnvironment(named: "W25-\(exercise)-environment-summary")
        tapEnvironmentControl(AXID.cardioSessionSummarySave)
        XCTAssertTrue(summary.waitForNonExistence(timeout: 10))

        openExerciseViewFromRecentWorkouts(maxSwipes: 24)
        let row = AXID.exerciseRow(exercise)
        XCTAssertTrue(app.scrollToElementIfNeeded(row, maxSwipes: 12))
        app.descendants(matching: .any)[row].firstMatch.auditTap()
        let detail = app.scrollViews["exercise-session-detail-scroll"].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 8))
        let historyID = "cardio-environment-history"
        XCTAssertTrue(app.revealFullyVisible(historyID, in: detail))
        XCTAssertEqual(app.descendants(matching: .any)[historyID].firstMatch.value as? String, expected)
        captureEnvironment(named: "W27-\(exercise)-environment-history")
    }

    func testIndoorRunningInclineCanChangeDuringWorkout() throws {
        func capture(_ screen: String) {
            addScreenshotAttachment(named: "treadmill-\(screen)")
            VisualAudit.capture("treadmill \(screen)")
        }

        var configuration = launchConfiguration
        configuration.additionalArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        launchApp(with: configuration)
        openQuickStartPicker()
        XCTAssertTrue(app.fillTextInput(AXID.pickerSearchField, with: "Running"))
        dismissSearchKeyboardIfPresent()
        let detailID = AXID.pickerExerciseDetailButton(Fixture.runningID)
        XCTAssertTrue(app.scrollToHittablePickerElementIfNeeded(detailID, maxSwipes: 8))
        app.descendants(matching: .any)[detailID].firstMatch.auditTap()
        app.descendants(matching: .any)[AXID.exerciseDetailStart].firstMatch.auditTap()

        let incline = app.buttons["treadmill-incline-button"].firstMatch
        XCTAssertTrue(waitForHittable(incline, timeout: 8))
        capture("W23")
        incline.tap()
        let wheel = app.pickerWheels.firstMatch
        XCTAssertTrue(wheel.waitForExistence(timeout: 5))
        wheel.adjust(toPickerWheelValue: "2.5%")
        app.buttons["treadmill-incline-apply"].firstMatch.tap()
        app.buttons[AXID.cardioStartIndoor].firstMatch.auditTap()

        let motionPrompt = app.alerts["Notice"]
        if motionPrompt.waitForExistence(timeout: 2) { motionPrompt.buttons["OK"].tap() }
        XCTAssertTrue(waitForHittable(incline, timeout: 8))
        XCTAssertEqual(incline.value as? String, "2.5%")
        incline.tap()
        XCTAssertTrue(wheel.waitForExistence(timeout: 5))
        wheel.adjust(toPickerWheelValue: "10%")
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "10%"), object: wheel)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed)
        capture("W24-editor")
        app.buttons["treadmill-incline-apply"].firstMatch.tap()
        XCTAssertTrue(waitForHittable(incline, timeout: 5))
        XCTAssertEqual(incline.value as? String, "10%")
        capture("W24")

        let end = app.buttons[AXID.cardioSessionEnd].firstMatch
        if !end.isHittable { app.swipeUp() }
        end.auditTap()
        app.buttons[AXID.cardioSessionConfirmEnd].firstMatch.auditTap()
        let summary = app.descendants(matching: .any)[AXID.cardioSessionSummaryScreen].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 10))
        let motionPermission = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if motionPermission.waitForExistence(timeout: 3) {
            let allow = motionPermission.buttons.matching(
                NSPredicate(format: "label IN %@", ["Allow", "허용", "許可"])
            ).firstMatch
            if allow.exists { allow.tap() }
        }
        let scroll = summary.scrollViews.firstMatch
        for index in 0...1 {
            let identifier = "treadmill-incline-history-row-\(index)"
            XCTAssertTrue(app.revealFullyVisible(identifier, in: scroll))
            let row = app.descendants(matching: .any)[identifier].firstMatch
            XCTAssertTrue(row.label.contains(index == 0 ? "2.5%" : "10%"))
        }
        capture("W25")
        app.buttons[AXID.cardioSessionSummarySave].firstMatch.auditTap()
        XCTAssertTrue(summary.waitForNonExistence(timeout: 10))

        openExerciseViewFromRecentWorkouts(maxSwipes: 24)
        let savedRowID = AXID.exerciseRow(Fixture.runningID)
        XCTAssertTrue(app.scrollToElementIfNeeded(savedRowID, maxSwipes: 12))
        app.descendants(matching: .any)[savedRowID].firstMatch.auditTap()
        let detailScroll = app.scrollViews["exercise-session-detail-scroll"].firstMatch
        XCTAssertTrue(detailScroll.waitForExistence(timeout: 8))
        XCTAssertTrue(app.revealFullyVisible("treadmill-incline-history-row-1", in: detailScroll))
        let savedIncline = app.descendants(matching: .any)["treadmill-incline-history-row-1"].firstMatch
        XCTAssertTrue(savedIncline.label.contains("10%"))
        capture("W27")
    }

    func testStairClimberLevelChangesAppearInSummary() throws {
        openQuickStartPicker()
        XCTAssertTrue(app.fillTextInput(AXID.pickerSearchField, with: "천국의 계단"))
        dismissSearchKeyboardIfPresent()

        let detailID = AXID.pickerExerciseDetailButton("stair-climber")
        XCTAssertTrue(app.scrollToHittablePickerElementIfNeeded(detailID, maxSwipes: 8))
        app.descendants(matching: .any)[detailID].firstMatch.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.exerciseDetailScreen].firstMatch.waitForExistence(timeout: 8))
        app.descendants(matching: .any)[AXID.exerciseDetailStart].firstMatch.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.cardioStartScreen].firstMatch.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons[AXID.cardioStartOutdoor].exists)
        app.buttons[AXID.cardioStartIndoor].firstMatch.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.cardioSessionScreen].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["cardio-environment"].exists)

        let increase = app.buttons["cardio-level-increase"].firstMatch
        XCTAssertTrue(increase.waitForExistence(timeout: 5))
        increase.auditTap()
        let firstRecordedLevel = app.staticTexts["cardio-level-value"].firstMatch.label
        XCTAssertEqual(firstRecordedLevel, "2")
        increase.auditTap()
        let finalRecordedLevel = app.staticTexts["cardio-level-value"].firstMatch.label
        XCTAssertEqual(finalRecordedLevel, "3")

        app.buttons[AXID.cardioSessionEnd].firstMatch.auditTap()
        app.buttons[AXID.cardioSessionConfirmEnd].firstMatch.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.cardioSessionSummaryScreen].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["cardio-summary-duration"].firstMatch.exists)
        XCTAssertFalse(app.descendants(matching: .any)["cardio-summary-distance"].firstMatch.exists)
        let scroll = app.descendants(matching: .any)[AXID.cardioSessionSummaryScreen].firstMatch.scrollViews.firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        XCTAssertTrue(app.revealFullyVisible("cardio-level-history-row-0", in: scroll),
                      "First recorded level row must be loaded and visible")
        let firstLevel = app.descendants(matching: .any)["cardio-level-history-row-0"].firstMatch
        XCTAssertTrue(firstLevel.exists && firstLevel.label.hasSuffix(firstRecordedLevel),
                      "The first history row should match the first live stepper reading")
        XCTAssertTrue(app.revealFullyVisible("cardio-level-history-row-1", in: scroll),
                      "Final recorded level row must be loaded and visible before tapping")
        let finalLevel = app.descendants(matching: .any)["cardio-level-history-row-1"].firstMatch
        XCTAssertTrue(finalLevel.exists && finalLevel.label.hasSuffix(finalRecordedLevel),
                      "The final history row should match the second live stepper reading")
        let chart = app.descendants(matching: .any)["cardio-level-history-chart"].firstMatch
        XCTAssertTrue(chart.waitForExistence(timeout: 5))
        XCTAssertTrue((chart.value as? String)?.contains(finalRecordedLevel) == true)
        let save = app.buttons["cardio-session-summary-save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        // The summary scroll's accessibility frame extends underneath its pinned Save footer.
        let footerTop = save.frame.minY - 16
        for _ in 0..<4 where finalLevel.frame.maxY > footerTop {
            scroll.swipeUp(velocity: .slow)
        }
        XCTAssertLessThanOrEqual(finalLevel.frame.maxY, footerTop,
                                 "The pinned save footer must clear the row before tapping it")
        let navBar = app.navigationBars.firstMatch
        if navBar.exists {
            XCTAssertGreaterThanOrEqual(finalLevel.frame.midY, navBar.frame.maxY)
        }
        finalLevel.auditTap()
        let selection = app.descendants(matching: .any)["cardio-level-history-selection"].firstMatch
        XCTAssertTrue(selection.waitForExistence(timeout: 5) && selection.label.hasSuffix("3"),
                      "Selected level should follow the tapped final change")
        XCTAssertTrue(app.revealFullyVisible("cardio-level-history-chart", in: scroll),
                      "The selected level chart must be fully visible in the summary")
        addScreenshotAttachment(named: "R12-screen")

        XCTAssertTrue(save.waitForExistence(timeout: 5) && save.isHittable)
        save.auditTap()
        let summary = app.descendants(matching: .any)[AXID.cardioSessionSummaryScreen].firstMatch
        let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: summary)
        XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: 30), .completed)

        openExerciseViewFromRecentWorkouts(maxSwipes: 24)
        let savedRowID = AXID.exerciseRow("stair-climber")
        XCTAssertTrue(app.scrollToElementIfNeeded(savedRowID, maxSwipes: 12))
        let savedRow = app.descendants(matching: .any)[savedRowID].firstMatch
        XCTAssertTrue(savedRow.waitForExistence(timeout: 8) && savedRow.isHittable)
        savedRow.auditTap()
        let detailScroll = app.scrollViews["exercise-session-detail-scroll"].firstMatch
        XCTAssertTrue(detailScroll.waitForExistence(timeout: 8))
        let savedChart = app.descendants(matching: .any)["cardio-level-history-chart"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("cardio-level-history-chart", in: detailScroll),
                      "Saved workout detail should show the complete machine-level chart")
        XCTAssertTrue((savedChart.value as? String)?.contains("3") == true)
        addScreenshotAttachment(named: "W27-stair-level-history-saved-detail")
    }

    func testVisualAuditCardioAtDefaultTextSize() throws {
        guard VisualAudit.isEnabled else { throw XCTSkip("Opt-in visual audit only") }
        try verifyCardioFlowReachesSummary(accessibilityText: false)
    }

    private func verifyCardioFlowReachesSummary(accessibilityText: Bool) throws {
        if VisualAudit.isEnabled {
            var configuration = launchConfiguration
            configuration.additionalArguments += [
                "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                "-UIPreferredContentSizeCategoryName",
                accessibilityText ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
            ]
            launchApp(with: configuration)
            XCTAssertTrue(app.hasPrimaryNavigation(timeout: 8))
        }
        openQuickStartPicker()
        XCTAssertTrue(app.fillTextInput(AXID.pickerSearchField, with: "Running"), "Picker search should accept Running")
        dismissSearchKeyboardIfPresent()

        let detailButton = app.descendants(matching: .any)[AXID.pickerExerciseDetailButton(Fixture.runningID)].firstMatch
        XCTAssertTrue(
            app.scrollToHittablePickerElementIfNeeded(AXID.pickerExerciseDetailButton(Fixture.runningID), maxSwipes: 8),
            "Running detail button should be reachable"
        )
        XCTAssertTrue(detailButton.waitForExistence(timeout: 8), "Running detail button should exist")
        detailButton.auditTap()

        let detailScreen = app.descendants(matching: .any)[AXID.exerciseDetailScreen].firstMatch
        XCTAssertTrue(detailScreen.waitForExistence(timeout: 8), "Exercise detail sheet should appear for Running")

        let detailStartButton = app.descendants(matching: .any)[AXID.exerciseDetailStart].firstMatch
        XCTAssertTrue(detailStartButton.waitForExistence(timeout: 5), "Exercise detail start button should exist")
        detailStartButton.auditTap()

        let cardioStartScreen = app.descendants(matching: .any)[AXID.cardioStartScreen].firstMatch
        XCTAssertTrue(cardioStartScreen.waitForExistence(timeout: 10), "Cardio start sheet should appear")

        let indoorButton = app.buttons[AXID.cardioStartIndoor].firstMatch
        XCTAssertTrue(indoorButton.waitForExistence(timeout: 5), "Indoor cardio start button should exist")
        indoorButton.auditTap()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.cardioSessionScreen].firstMatch.waitForExistence(timeout: 10),
            "Cardio session should start"
        )

        let cardioSessionEndButton = app.descendants(matching: .any)[AXID.cardioSessionEnd].firstMatch
        XCTAssertTrue(cardioSessionEndButton.waitForExistence(timeout: 5), "Cardio end button should exist")
        cardioSessionEndButton.auditTap()
        let endWorkout = app.descendants(matching: .any)[AXID.cardioSessionConfirmEnd].firstMatch
        XCTAssertTrue(endWorkout.waitForExistence(timeout: 5), "End Workout confirmation should appear")
        endWorkout.auditTap()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.cardioSessionSummaryScreen].firstMatch.waitForExistence(timeout: 10),
            "Cardio summary should appear after ending session"
        )

        let systemAlert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if systemAlert.exists {
            let allow = systemAlert.buttons.matching(NSPredicate(
                format: "label IN %@", ["Allow", "허용", "許可"]
            )).firstMatch
            if allow.exists { allow.tap() }
        }
        if VisualAudit.isEnabled {
            XCTAssertTrue(app.staticTexts["Workout Complete!"].firstMatch.waitForExistence(timeout: 8),
                          "Summary title should render after the permission dialog is handled")
        }
        let distance = app.descendants(matching: .any)["cardio-summary-distance"].firstMatch
        let duration = app.descendants(matching: .any)["cardio-summary-duration"].firstMatch
        XCTAssertTrue(distance.exists && duration.exists, "Running result and duration should be visible")
        XCTAssertLessThan(distance.frame.minY, duration.frame.minY, "Distance should precede duration")
        XCTAssertTrue(app.descendants(matching: .any)["cardio-summary-secondary-metrics"].firstMatch.exists)
        let save = app.buttons["cardio-session-summary-save"].firstMatch
        XCTAssertTrue(waitForHittable(save, timeout: 5), "Summary Save must be reachable\n\(app.debugDescription)")
        XCTAssertTrue(app.windows.firstMatch.frame.insetBy(dx: 4, dy: 4).contains(save.frame),
                      "The whole summary Save action should fit above the window edge")
        addScreenshotAttachment(named: "R10-screen")
        VisualAudit.capture("W25 cardio \(accessibilityText ? "MAX" : "normal") summary top and full Save")
        if VisualAudit.isEnabled {
            let summaryScroll = app.descendants(matching: .any)[AXID.cardioSessionSummaryScreen].firstMatch.scrollViews.firstMatch
            XCTAssertTrue(summaryScroll.waitForExistence(timeout: 5), "Cardio summary should own a metric scroll view")
            for (metric, checkpoint) in [("Steps", "steps"), ("Cadence", "cadence")] {
                let label = summaryScroll.staticTexts[metric].firstMatch
                for _ in 0..<20 {
                    let scrollFrame = summaryScroll.frame.intersection(app.windows.firstMatch.frame)
                    let viewport = CGRect(x: scrollFrame.minX + 8, y: scrollFrame.minY + 8,
                                          width: max(0, scrollFrame.width - 16),
                                          height: max(0, min(scrollFrame.maxY, save.frame.minY) - scrollFrame.minY - 16))
                    if label.exists && viewport.contains(label.frame) { break }
                    let offset = label.exists ? label.frame.midY - viewport.midY : viewport.height
                    let distance = min(max(abs(offset), viewport.height * 0.15), viewport.height * 0.5)
                    let start = summaryScroll.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
                        dx: viewport.midX - summaryScroll.frame.minX,
                        dy: viewport.midY - summaryScroll.frame.minY
                    ))
                    start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(
                        dx: 0, dy: offset < 0 ? distance : -distance
                    )))
                }
                let scrollFrame = summaryScroll.frame.intersection(app.windows.firstMatch.frame)
                    let viewport = CGRect(x: scrollFrame.minX + 8, y: scrollFrame.minY + 8,
                                          width: max(0, scrollFrame.width - 16),
                                          height: max(0, min(scrollFrame.maxY, save.frame.minY) - scrollFrame.minY - 16))
                XCTAssertTrue(label.exists && viewport.contains(label.frame),
                              "Cardio summary \(checkpoint) should reach the visible scroll viewport")
                XCTAssertTrue(save.isHittable, "Save should remain reachable while reviewing summary metrics")
                XCTAssertTrue(app.windows.firstMatch.frame.insetBy(dx: 4, dy: 4).contains(save.frame),
                              "Summary Save should remain wholly visible while metrics scroll")
                VisualAudit.capture("W25 cardio \(accessibilityText ? "MAX" : "normal") lower \(checkpoint) and full Save")
            }
        }
    }

    func testVisualAuditUserCategoriesAtNormalText() throws {
        try auditUserCategories(maximumText: false)
    }

    func testVisualAuditUserCategoriesAtMaximumText() throws {
        try auditUserCategories(maximumText: true)
    }

    private func auditUserCategories(maximumText: Bool) throws {
        guard VisualAudit.isEnabled else { throw XCTSkip("Opt-in B16 native visual audit only") }
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-UIPreferredContentSizeCategoryName",
            maximumText ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        ]
        launchApp(with: configuration)
        let size = maximumText ? "MAX" : "normal"

        openExerciseViewFromRecentWorkouts()
        XCTAssertTrue(app.waitAndTapExerciseSecondaryAction(AXID.exerciseToolbarCategories),
                      "Categories route should open through its visible toolbar action")
        let list = app.descendants(matching: .any)[AXID.userCategoryManagementScreen].firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Built-in"].firstMatch.exists)
        XCTAssertTrue(app.staticTexts["Strength"].firstMatch.exists)
        XCTAssertTrue(app.staticTexts["Default"].firstMatch.exists)
        VisualAudit.capture("W29 \(size) built-in name icon and Default")
        let add = app.descendants(matching: .any)[AXID.userCategoryAdd].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5) && add.isHittable)
        add.auditTap()

        let form = app.descendants(matching: .any)[AXID.userCategoryEditScreen].firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 8))
        let name = app.textFields[AXID.userCategoryName].firstMatch
        let save = app.buttons[AXID.userCategorySave].firstMatch
        XCTAssertTrue(name.exists && save.exists && !save.isEnabled)
        XCTAssertTrue(app.staticTexts["Icon"].firstMatch.exists)
        VisualAudit.capture("W30 \(size) empty name and original icon choices")

        // Icon and color buttons have no individual IDs in the unchanged source.
        // Select the second visible grid button by its position under each section header.
        let iconHeader = app.staticTexts["Icon"].firstMatch
        let colorHeader = app.staticTexts["Color"].firstMatch
        let iconButtons = form.buttons.allElementsBoundByIndex.filter {
            $0.frame.minY > iconHeader.frame.maxY &&
                $0.frame.maxY < (colorHeader.exists ? colorHeader.frame.minY : app.windows.firstMatch.frame.maxY) &&
                $0.isHittable
        }
        XCTAssertGreaterThanOrEqual(iconButtons.count, 2, "At least two original icon choices should fit")
        XCTAssertTrue(app.windows.firstMatch.frame.contains(iconButtons[1].frame))
        iconButtons[1].auditTap()
        VisualAudit.capture("W30 \(size) selected original icon choice")

        for _ in 0..<8 where !colorHeader.isHittable { form.swipeUp(velocity: .slow) }
        XCTAssertTrue(colorHeader.exists && colorHeader.isHittable)
        let inputHeader = app.staticTexts["Default Input Type"].firstMatch
        let colorButtons = form.buttons.allElementsBoundByIndex.filter {
            $0.frame.minY > colorHeader.frame.maxY &&
                $0.frame.maxY < (inputHeader.exists ? inputHeader.frame.minY : app.windows.firstMatch.frame.maxY) &&
                $0.isHittable
        }
        XCTAssertGreaterThanOrEqual(colorButtons.count, 2, "At least two original color choices should fit")
        XCTAssertTrue(app.windows.firstMatch.frame.contains(colorButtons[1].frame))
        colorButtons[1].auditTap()
        VisualAudit.capture("W30 \(size) selected original color choice")

        let inputType = form.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Input Type")).firstMatch
        for _ in 0..<8 where !inputType.isHittable { form.swipeUp(velocity: .slow) }
        XCTAssertTrue(inputType.exists && inputType.isHittable)
        inputType.auditTap()
        let durationDistance = app.descendants(matching: .any)["Duration + Distance"].firstMatch
        XCTAssertTrue(durationDistance.waitForExistence(timeout: 5))
        durationDistance.auditTap()
        VisualAudit.capture("W30 \(size) selected Duration and Distance input type")

        let categoryName = "Codex Recovery Readability Category For Long Rows"
        for _ in 0..<8 where !name.isHittable { form.swipeDown(velocity: .slow) }
        XCTAssertTrue(name.exists && name.isHittable)
        XCTAssertTrue(app.fillTextInput(AXID.userCategoryName, with: categoryName))
        XCTAssertTrue(save.isEnabled)
        VisualAudit.capture("W30 \(size) long name valid Save and editor")
        save.auditTap()
        let created = app.staticTexts[categoryName].firstMatch
        for _ in 0..<8 where !created.isHittable { list.swipeUp(velocity: .slow) }
        XCTAssertTrue(created.waitForExistence(timeout: 8) && created.isHittable)
        XCTAssertTrue(app.staticTexts["Duration + Distance"].firstMatch.exists)
        if maximumText {
            let categoryList = app.collectionViews[AXID.userCategoryManagementScreen].firstMatch
            let row = categoryList.buttons.matching(
                NSPredicate(format: "label CONTAINS %@", categoryName)
            ).firstMatch
            let rowName = row.staticTexts[categoryName].firstMatch
            let rowInputType = row.staticTexts["Duration + Distance"].firstMatch
            let navigation = app.navigationBars["Categories"].firstMatch
            let tabBar = app.tabBars.firstMatch
            XCTAssertTrue(categoryList.exists && navigation.exists)
            if UIDevice.current.userInterfaceIdiom == .phone { XCTAssertTrue(tabBar.exists) }

            func visibleCategoryListFrame() -> CGRect {
                let window = app.windows.firstMatch.frame
                let frame = categoryList.frame.intersection(window)
                var top = max(frame.minY, navigation.frame.maxY)
                var bottom = frame.maxY
                if tabBar.exists {
                    if tabBar.frame.midY >= window.midY {
                        bottom = min(bottom, tabBar.frame.minY)
                    } else {
                        top = max(top, tabBar.frame.maxY)
                    }
                }
                top += 4
                bottom -= 4
                return CGRect(x: frame.minX, y: top, width: frame.width,
                              height: max(0, bottom - top))
            }

            for _ in 0..<12 {
                let viewport = visibleCategoryListFrame()
                if row.exists && rowName.exists && rowInputType.exists &&
                    viewport.contains(row.frame) && viewport.contains(rowName.frame) &&
                    viewport.contains(rowInputType.frame) { break }
                categoryList.swipeUp(velocity: .slow)
            }
            let viewport = visibleCategoryListFrame()
            XCTAssertTrue(row.exists && rowName.exists && rowInputType.exists,
                          "MAX custom row must expose its own name and input type")
            XCTAssertTrue(viewport.contains(row.frame) && viewport.contains(rowName.frame) &&
                          viewport.contains(rowInputType.frame),
                          "MAX custom row, full long name, and input type must fit above the tab bar")
        }
        VisualAudit.capture(maximumText
            ? "W29 MAX full custom category row and input type"
            : "W29 normal long custom category row and input type")
        created.auditTap()
        XCTAssertTrue(form.waitForExistence(timeout: 8))
        XCTAssertEqual(name.value as? String, categoryName)
        VisualAudit.capture("W30 \(size) reopened custom category editor")
        let cancel = app.navigationBars["Edit Category"].buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 5) && cancel.isHittable)
        cancel.auditTap()
        let editorDismissed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: form
        )
        XCTAssertEqual(XCTWaiter.wait(for: [editorDismissed], timeout: 8), .completed)
        XCTAssertTrue(list.waitForExistence(timeout: 8))
    }

    func testUserCategoryManagementCreatesCategory() throws {
        openExerciseViewFromRecentWorkouts()

        let categoriesButton = app.descendants(matching: .any)[AXID.exerciseToolbarCategories].firstMatch
        XCTAssertTrue(categoriesButton.waitForExistence(timeout: 5), "Categories toolbar button should exist")
        categoriesButton.auditTap()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.userCategoryManagementScreen].firstMatch.waitForExistence(timeout: 8),
            "User category management should appear"
        )

        app.descendants(matching: .any)[AXID.userCategoryAdd].firstMatch.auditTap()
        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.userCategoryEditScreen].firstMatch.waitForExistence(timeout: 8),
            "Category edit screen should appear"
        )
        XCTAssertTrue(app.fillTextInput(AXID.userCategoryName, with: Fixture.createdCategory), "Category name should be editable")
        app.descendants(matching: .any)[AXID.userCategorySave].firstMatch.auditTap()

        XCTAssertTrue(app.staticTexts[Fixture.createdCategory].firstMatch.waitForExistence(timeout: 8), "Created category should appear")
    }

    func testNotificationWorkoutRouteOpensMockWorkoutDetail() throws {
        openNotificationHub()

        let workoutRouteRow = app.buttons[AXID.notificationWorkoutRow(Fixture.notificationWorkoutRouteID)].firstMatch
        XCTAssertTrue(workoutRouteRow.waitForExistence(timeout: 8), "Workout route notification should exist")
        workoutRouteRow.auditTap()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.healthkitWorkoutDetailScreen].firstMatch.waitForExistence(timeout: 10),
            "Mock HealthKit workout detail should open from notification"
        )
    }

    func testNotificationWorkoutRouteOpensHealthKitDetailAndTitleEditor() throws {
        openNotificationHub()

        let workoutRouteRow = app.buttons[AXID.notificationWorkoutRow(Fixture.notificationWorkoutRouteID)].firstMatch
        XCTAssertTrue(workoutRouteRow.waitForExistence(timeout: 8), "Workout route notification should exist")
        workoutRouteRow.auditTap()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.healthkitWorkoutDetailScreen].firstMatch.waitForExistence(timeout: 10),
            "HealthKit workout detail should open from the notification workout route"
        )

        let editTitleButton = app.buttons[AXID.healthkitWorkoutEditTitle].firstMatch
        XCTAssertTrue(editTitleButton.waitForExistence(timeout: 5), "HealthKit workout detail should expose the edit title action")
        editTitleButton.auditTap()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.healthkitWorkoutTitleEditorScreen].firstMatch.waitForExistence(timeout: 8),
            "HealthKit title editor should appear"
        )
        XCTAssertTrue(
            app.fillTextInput(AXID.healthkitWorkoutTitleField, with: "Codex Route Title"),
            "HealthKit workout title field should be editable"
        )

        let saveButton = app.buttons[AXID.healthkitWorkoutTitleSave].firstMatch
        XCTAssertTrue(saveButton.waitForExistence(timeout: 5), "HealthKit title editor save button should exist")
        saveButton.auditTap()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.healthkitWorkoutDetailScreen].firstMatch.waitForExistence(timeout: 10),
            "Saving the title edit should return to the HealthKit workout detail"
        )
    }

    func testVisualAuditHeartRateRecoveryExplanation() throws {
        openHeartRateRecoveryExplanation(maximumAX: false)
        assertHeartRateRecoveryExplanation(checkInitialCloseTarget: true)
    }

    func testHeartRateRecoveryExplanationAtMaximumAccessibilitySize() throws {
        openHeartRateRecoveryExplanation(maximumAX: true)
        assertHeartRateRecoveryExplanation(checkInitialCloseTarget: false)
    }

    private func openHeartRateRecoveryExplanation(maximumAX: Bool) {
        var configuration = launchConfiguration
        configuration.additionalArguments.append("--ui-design-map-heart-rate-recovery")
        configuration.additionalArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if maximumAX {
            configuration.additionalArguments += [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
            ]
        }
        launchApp(with: configuration)
        openNotificationHub()
        let route = app.buttons[AXID.notificationWorkoutRow(Fixture.notificationWorkoutRouteID)].firstMatch
        if maximumAX {
            let hub = app.collectionViews[AXID.notificationHubScreen].firstMatch
            XCTAssertTrue(hub.waitForExistence(timeout: 5))
            for _ in 0..<12 where !(route.exists && route.isHittable) {
                hub.swipeUp(velocity: .slow)
            }
            XCTAssertTrue(route.exists && route.isHittable,
                          "Seeded workout route must be reachable in the notification hub")
        } else {
            XCTAssertTrue(route.waitForExistence(timeout: 8))
        }
        route.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.healthkitWorkoutDetailScreen].firstMatch
            .waitForExistence(timeout: 10))

        let infoID = "heart-rate-recovery-info-button"
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(infoID, maxSwipes: 10))
        app.buttons[infoID].firstMatch.auditTap()
        XCTAssertTrue(app.scrollViews["heart-rate-recovery-info-sheet"].firstMatch.waitForExistence(timeout: 5))
    }

    private func assertHeartRateRecoveryExplanation(checkInitialCloseTarget: Bool) {
        let scroll = app.scrollViews["heart-rate-recovery-info-sheet"].firstMatch
        let title = app.staticTexts["heart-rate-recovery-info-title"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("heart-rate-recovery-info-title", in: scroll))
        XCTAssertEqual(title.label, "What is Heart Rate Recovery?")
        VisualAudit.capture("H14 recovery explanation title")
        if checkInitialCloseTarget {
            let close = app.buttons["heart-rate-recovery-info-close"].firstMatch
            XCTAssertTrue(close.isHittable)
            XCTAssertGreaterThanOrEqual(close.frame.width, 44)
            XCTAssertGreaterThanOrEqual(close.frame.height, 44)
        }

        let sections: [(String, String, String)] = [
            ("definition", "Definition", "Heart Rate Recovery (HRR₁) measures how quickly your heart rate drops in the first minute after exercise. A faster drop indicates better cardiovascular fitness and autonomic nervous system recovery."),
            ("measurement", "How It's Measured", "Your peak heart rate at the end of the workout is compared to the heart rate measured about 60 seconds after the workout ends. The difference is your HRR₁ value.")
        ]
        for (key, heading, body) in sections {
            let prefix = "heart-rate-recovery-info-\(key)"
            XCTAssertTrue(app.revealFullyVisible(prefix, in: scroll))
            XCTAssertTrue(app.descendants(matching: .any)[prefix].firstMatch.label.contains(heading))
            XCTAssertEqual(app.staticTexts["\(prefix)-body"].firstMatch.label, body)
            XCTAssertTrue(app.revealTextBody("\(prefix)-body", in: scroll))
            let paragraph = app.staticTexts["\(prefix)-body"].firstMatch
            if paragraph.isHittable && scroll.frame.intersection(app.windows.firstMatch.frame).contains(paragraph.frame) {
                VisualAudit.capture("H14 recovery \(key) body")
            }
        }
        XCTAssertTrue(app.revealFullyVisible("heart-rate-recovery-info-guide", in: scroll))
        XCTAssertTrue(app.descendants(matching: .any)["heart-rate-recovery-info-guide"].firstMatch.label.contains("Rating Guide"))
        for (rating, label, range) in [("good", "Good", "> 20 bpm"),
                                       ("normal", "Normal", "12–20 bpm"),
                                       ("low", "Low", "< 12 bpm")] {
            let identifier = "heart-rate-recovery-info-rating-\(rating)"
            XCTAssertTrue(app.revealFullyVisible(identifier, in: scroll))
            let rowLabel = app.descendants(matching: .any)[identifier].firstMatch.label
            XCTAssertTrue(rowLabel.contains(label) && rowLabel.contains(range))
        }
        VisualAudit.capture("H14 recovery rating guide")
        XCTAssertTrue(app.revealFullyVisible("heart-rate-recovery-info-close", in: scroll))
        let close = app.buttons["heart-rate-recovery-info-close"].firstMatch
        XCTAssertTrue(close.isHittable)
        XCTAssertGreaterThanOrEqual(close.frame.width, 44)
        XCTAssertGreaterThanOrEqual(close.frame.height, 44)
        close.auditTap()
        XCTAssertTrue(scroll.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)[AXID.healthkitWorkoutDetailScreen].firstMatch.exists)
    }

    func testNotificationMissingWorkoutRouteShowsFallback() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        launchApp(with: configuration)
        openNotificationHub()

        let missingRouteRow = app.buttons[AXID.notificationWorkoutRow(Fixture.notificationMissingRouteID)].firstMatch
        XCTAssertTrue(missingRouteRow.waitForExistence(timeout: 8), "Missing route notification should exist")
        missingRouteRow.auditTap()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.notificationTargetNotFoundScreen].firstMatch.waitForExistence(timeout: 10),
            "Missing workout route should open fallback screen"
        )
        XCTAssertEqual(app.staticTexts["notification-target-not-found-title"].firstMatch.label,
                       "Exercise not found")
        XCTAssertEqual(app.staticTexts["notification-target-not-found-message"].firstMatch.label,
                       "The notification target has been deleted or is not synced.")
        XCTAssertEqual(app.staticTexts["notification-target-not-found-id"].firstMatch.label,
                       "ID: \(Fixture.notificationMissingRouteID)")
        addScreenshotAttachment(named: "T14 missing workout target before Back")
        VisualAudit.capture("T14 missing workout target before Back")
    }

    func testNotificationMissingWorkoutRouteDarkMaximumAccessibilitySize() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "--ui-test-style", "dark",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        launchApp(with: configuration)
        openNotificationHub()

        let missingRouteRow = app.buttons[AXID.notificationWorkoutRow(Fixture.notificationMissingRouteID)].firstMatch
        XCTAssertTrue(t14RevealMissingWorkoutRouteRow(missingRouteRow),
                      "The missing workout notification should be reachable in the front hub list")
        missingRouteRow.auditTap()

        let scroll = app.scrollViews[AXID.notificationTargetNotFoundScreen].firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 10), "The front fallback scroll should open")
        let title = app.staticTexts["notification-target-not-found-title"].firstMatch
        let message = app.staticTexts["notification-target-not-found-message"].firstMatch
        let identifier = app.staticTexts["notification-target-not-found-id"].firstMatch
        XCTAssertEqual(title.label, "Exercise not found")
        XCTAssertEqual(message.label, "The notification target has been deleted or is not synced.")
        XCTAssertEqual(identifier.label, "ID: \(Fixture.notificationMissingRouteID)")

        t14RevealFallbackText(title, in: scroll, position: .whole)
        addScreenshotAttachment(named: "T14 dark maximum text title")
        VisualAudit.capture("T14 dark maximum text title")
        t14RevealFallbackText(message, in: scroll, position: .start)
        addScreenshotAttachment(named: "T14 dark maximum text message start")
        t14RevealFallbackText(message, in: scroll, position: .end)
        addScreenshotAttachment(named: "T14 dark maximum text message end")
        // Selectable Text reports its AX origin at the scroll edge despite inset glyphs.
        // Keep the ID inside the actual clip bounds without a synthetic 4-point inset.
        t14RevealFallbackText(identifier, in: scroll, position: .whole, horizontalInset: 0)
        addScreenshotAttachment(named: "T14 dark maximum text actual ID before Back")
        VisualAudit.capture("T14 dark maximum text actual ID before Back")

        tapBackButton()
        XCTAssertTrue(scroll.waitForNonExistence(timeout: 8),
                      "Native Back should dismiss the missing workout fallback")
        let activityRoot = app.scrollViews[AXID.activityRootScroll].firstMatch
        XCTAssertTrue(activityRoot.waitForExistence(timeout: 8), "Native Back should return to Activity")
        XCTAssertTrue(activityRoot.isHittable, "Activity should be frontmost and interactive")

        let replay = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in scroll.exists || !activityRoot.exists || !activityRoot.isHittable },
            object: nil
        )
        replay.isInverted = true
        XCTAssertEqual(XCTWaiter.wait(for: [replay], timeout: 3), .completed,
                       "The fallback must remain dismissed and Activity interactive while navigation settles")
    }

    private func t14RevealMissingWorkoutRouteRow(_ row: XCUIElement) -> Bool {
        let hub = app.collectionViews[AXID.notificationHubScreen].firstMatch
        guard hub.exists else { return false }
        let window = app.windows.firstMatch.frame
        let navigationBar = app.navigationBars["Notifications"].firstMatch
        let tabBar = app.tabBars.firstMatch
        let top = max(window.minY, navigationBar.exists ? navigationBar.frame.maxY : window.minY)
        let bottom = tabBar.exists && tabBar.isHittable && tabBar.frame.minY > window.midY
            ? min(window.maxY, tabBar.frame.minY) : window.maxY
        let viewport = hub.frame.intersection(CGRect(x: window.minX, y: top,
                                                     width: window.width, height: max(0, bottom - top)))
            .insetBy(dx: 0, dy: 4)
        guard !viewport.isNull && viewport.height > 80 && hub.frame.height > 0 else { return false }

        for attempt in 0..<10 {
            if row.exists {
                let frame = row.frame
                if viewport.contains(frame) && row.isHittable { return true }
            }
            if attempt == 9 { break }
            let startY = viewport.minY + viewport.height * 0.75
            let endY = viewport.minY + viewport.height * 0.35
            let start = hub.coordinate(withNormalizedOffset:
                CGVector(dx: 0.5, dy: (startY - hub.frame.minY) / hub.frame.height))
            let end = hub.coordinate(withNormalizedOffset:
                CGVector(dx: 0.5, dy: (endY - hub.frame.minY) / hub.frame.height))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        return false
    }

    private enum T14FallbackTextPosition { case whole, start, end }

    private func t14FallbackViewport(for scroll: XCUIElement, horizontalInset: CGFloat = 4) -> CGRect {
        let scrollFrame = scroll.frame
        var viewport = scrollFrame.intersection(app.windows.firstMatch.frame).insetBy(dx: horizontalInset, dy: 0)
        let navigationBar = app.navigationBars["Notification"].firstMatch
        if navigationBar.exists && navigationBar.frame.maxY < scrollFrame.midY {
            let bottom = viewport.maxY
            viewport.origin.y = max(viewport.minY, navigationBar.frame.maxY + 4)
            viewport.size.height = max(0, bottom - viewport.minY)
        }
        let tabBar = app.tabBars.firstMatch
        if tabBar.exists && tabBar.isHittable && tabBar.frame.minY > scrollFrame.midY {
            viewport.size.height = max(0, min(viewport.maxY, tabBar.frame.minY - 4) - viewport.minY)
        }
        return viewport
    }

    private func t14RevealFallbackText(_ element: XCUIElement, in scroll: XCUIElement,
                                       position: T14FallbackTextPosition, horizontalInset: CGFloat = 4) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        for _ in 0..<12 {
            let viewport = t14FallbackViewport(for: scroll, horizontalInset: horizontalInset)
            XCTAssertGreaterThan(viewport.height, 72, "The fallback should have a readable viewport")
            let frame = element.frame
            let horizontalFit = frame.minX >= viewport.minX && frame.maxX <= viewport.maxX
            let reached: Bool
            switch position {
            case .whole:
                reached = viewport.contains(frame) && element.isHittable
            case .start:
                reached = horizontalFit && frame.minY >= viewport.minY
                    && frame.intersection(viewport).height >= 24
            case .end:
                reached = horizontalFit && frame.maxY <= viewport.maxY
                    && frame.intersection(viewport).height >= 24
            }
            if reached { return }

            let moveUp: Bool
            switch position {
            case .whole, .start: moveUp = frame.minY >= viewport.midY
            case .end: moveUp = frame.maxY > viewport.maxY
            }
            let startY = moveUp ? viewport.maxY - 24 : viewport.minY + 24
            let endY = moveUp ? viewport.minY + 36 : viewport.maxY - 36
            let start = scroll.coordinate(withNormalizedOffset:
                CGVector(dx: 0.5, dy: (startY - scroll.frame.minY) / scroll.frame.height))
            let end = scroll.coordinate(withNormalizedOffset:
                CGVector(dx: 0.5, dy: (endY - scroll.frame.minY) / scroll.frame.height))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        let viewport = t14FallbackViewport(for: scroll, horizontalInset: horizontalInset)
        let frame = element.frame
        XCTAssertGreaterThanOrEqual(frame.minX, viewport.minX, "Text should fit horizontally")
        XCTAssertLessThanOrEqual(frame.maxX, viewport.maxX, "Text should fit horizontally")
        switch position {
        case .whole:
            XCTAssertTrue(viewport.contains(frame) && element.isHittable,
                          "The whole title or ID should be readable")
        case .start:
            XCTAssertGreaterThanOrEqual(frame.minY, viewport.minY)
            XCTAssertGreaterThanOrEqual(frame.intersection(viewport).height, 24)
        case .end:
            XCTAssertLessThanOrEqual(frame.maxY, viewport.maxY)
            XCTAssertGreaterThanOrEqual(frame.intersection(viewport).height, 24)
        }
    }

    // MARK: - Helpers

    private func openTrainingReadinessDetail() {
        ensureActivityRoot()
        let readinessHero = waitForElement(AXID.activityHeroReadiness, timeout: 15)
        readinessHero.auditTap()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.activityTrainingReadinessDetailScreen].firstMatch.waitForExistence(timeout: 10),
            "Training Readiness detail should open from the Activity hero"
        )
    }

    private func openTrainingVolumeDetailSurface(maximumAccessibilitySize: Bool = false) {
        if maximumAccessibilitySize {
            ensureActivityRoot()
            let contentID = "activity-section-volume-content"
            // AX puts this section several screens below the initial viewport. The
            // Existing summary navigation reveals visible content, then the header.
            XCTAssertTrue(app.scrollToHittableElementIfNeeded(contentID, maxSwipes: 32))
            let card = app.buttons[contentID].firstMatch
            let activityScroll = app.scrollViews[AXID.activityRootScroll].firstMatch
            let viewport = activityScroll.frame.intersection(app.windows.firstMatch.frame)
            XCTAssertTrue(card.exists && card.isHittable)
            XCTAssertTrue(viewport.intersects(card.frame))
            XCTAssertTrue(app.scrollToHittableElementIfNeeded(
                AXID.activitySectionVolume, maxSwipes: 8, direction: .down
            ))
            app.buttons[AXID.activitySectionVolume].firstMatch.auditTap()
            XCTAssertTrue(app.descendants(matching: .any)[AXID.activityTrainingVolumeDetailScreen]
                .firstMatch.waitForExistence(timeout: 10))
        } else {
            openActivityDetail(
                sectionIdentifier: AXID.activitySectionVolume,
                destinationIdentifier: AXID.activityTrainingVolumeDetailScreen,
                maxSwipes: 8
            )
        }
    }

    private func openActivityDetail(
        sectionIdentifier: String,
        destinationIdentifier: String,
        maxSwipes: Int
    ) {
        ensureActivityRoot()
        XCTAssertTrue(
            app.scrollToHittableElementIfNeeded(sectionIdentifier, maxSwipes: maxSwipes),
            "\(sectionIdentifier) should be reachable before opening detail"
        )
        let section = waitForElement(sectionIdentifier, timeout: 8)
        section.auditTap()

        XCTAssertTrue(
            app.descendants(matching: .any)[destinationIdentifier].firstMatch.waitForExistence(timeout: 10),
            "\(destinationIdentifier) should open from the Activity surface"
        )
    }

    private func ensureActivityRoot() {
        let activityAddButton = app.descendants(matching: .any)[AXID.activityToolbarAdd].firstMatch
        if !activityAddButton.waitForExistence(timeout: 3) {
            let backButton = app.navigationBars.buttons["BackButton"].firstMatch
            if backButton.waitForExistence(timeout: 2) {
                backButton.auditTap()
            }
        }

        let hero = app.descendants(matching: .any)[AXID.activityHeroReadiness].firstMatch
        XCTAssertTrue(hero.waitForExistence(timeout: 15), "Activity hero should exist")
        XCTAssertTrue(activityAddButton.waitForExistence(timeout: 5), "Activity add button should exist")
    }

    private func openQuickStartPicker() {
        ensureActivityRoot()
        let addButton = app.descendants(matching: .any)[AXID.activityToolbarAdd].firstMatch
        XCTAssertTrue(addButton.waitForExistence(timeout: 5), "Activity add button should exist")
        addButton.auditTap()

        let picker = app.descendants(matching: .any)[AXID.pickerRootList].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 8), "Quick Start picker should appear")
    }

    private func openExerciseViewFromRecentWorkouts(maxSwipes: Int = 10) {
        ensureActivityRoot()
        let seeAllButton = app.buttons[AXID.activityRecentSeeAll].firstMatch
        let exerciseScreen = app.descendants(matching: .any)[AXID.exerciseViewScreen].firstMatch
        let exerciseToolbarAdd = app.descendants(matching: .any)[AXID.exerciseToolbarAdd].firstMatch
        let rootScroll = app.scrollViews[AXID.activityRootScroll].firstMatch
        XCTAssertTrue(rootScroll.waitForExistence(timeout: 5), "Activity root scroll should exist")
        for _ in 0..<2 {
            for _ in 0..<max(24, maxSwipes) where !seeAllButton.isHittable {
                rootScroll.swipeUp(velocity: .slow)
            }
            XCTAssertTrue(seeAllButton.isHittable,
                          "Recent workouts See All should be reachable and tappable")
            XCTAssertTrue(seeAllButton.waitForExistence(timeout: 5), "Recent workouts See All should exist")
            // A partially visible row can be reported as hittable while its
            // center is under the collapsed navigation bar. Reveal the whole
            // action in the interior of the scroll viewport before tapping.
            for _ in 0..<2 {
                for _ in 0..<8 {
                    let viewport = rootScroll.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 4, dy: 80)
                    if seeAllButton.isHittable && viewport.contains(seeAllButton.frame) { break }
                    if seeAllButton.frame.midY < viewport.midY { rootScroll.swipeDown(velocity: .slow) }
                    else { rootScroll.swipeUp(velocity: .slow) }
                }
                let viewport = rootScroll.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 4, dy: 80)
                guard seeAllButton.isHittable && viewport.contains(seeAllButton.frame) else { continue }
                seeAllButton.auditTap()

                if exerciseScreen.waitForExistence(timeout: 10) ||
                    exerciseToolbarAdd.waitForExistence(timeout: 10) {
                    return
                }
            }
        }

        XCTFail("Exercise screen should appear")
    }

    private func openExerciseSingleExercisePicker() {
        openExerciseViewFromRecentWorkouts()

        let addMenu = app.descendants(matching: .any)[AXID.exerciseToolbarAdd].firstMatch
        XCTAssertTrue(addMenu.waitForExistence(timeout: 5), "Exercise add menu should exist")
        addMenu.auditTap()

        let singleExerciseOption = app.descendants(matching: .any)[AXID.exerciseMenuSingle].firstMatch
        XCTAssertTrue(singleExerciseOption.waitForExistence(timeout: 5), "Single Exercise menu item should exist")
        singleExerciseOption.auditTap()

        let picker = app.descendants(matching: .any)[AXID.pickerRootList].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 8), "Exercise quick start picker should appear")
    }

    private func startQuickStartExerciseFromDetail(search: String, exerciseID: String) {
        XCTAssertTrue(app.fillTextInput(AXID.pickerSearchField, with: search), "Picker search should accept \(search)")
        dismissSearchKeyboardIfPresent()

        let detailButton = app.descendants(matching: .any)[AXID.pickerExerciseDetailButton(exerciseID)].firstMatch
        XCTAssertTrue(
            app.scrollToHittablePickerElementIfNeeded(AXID.pickerExerciseDetailButton(exerciseID), maxSwipes: 8),
            "Quick start detail button should be reachable for \(exerciseID)"
        )
        XCTAssertTrue(detailButton.waitForExistence(timeout: 8), "Quick start detail button should exist for \(exerciseID)")
        detailButton.auditTap()

        let detailScreen = app.descendants(matching: .any)[AXID.exerciseDetailScreen].firstMatch
        XCTAssertTrue(detailScreen.waitForExistence(timeout: 8), "Exercise detail sheet should appear")

        let detailStartButton = app.descendants(matching: .any)[AXID.exerciseDetailStart].firstMatch
        XCTAssertTrue(detailStartButton.waitForExistence(timeout: 5), "Exercise detail start button should exist")
        detailStartButton.auditTap()

        let exerciseStartScreen = app.descendants(matching: .any)[AXID.exerciseStartScreen].firstMatch
        XCTAssertTrue(exerciseStartScreen.waitForExistence(timeout: 10), "Exercise start sheet should appear")

        let startButton = app.buttons[AXID.exerciseStartButton].firstMatch
        XCTAssertTrue(startButton.waitForExistence(timeout: 5), "Exercise start button should exist")
        startButton.auditTap()
    }

    private func dismissSearchKeyboardIfPresent() {
        let pickerDone = app.buttons["picker-search-done"].firstMatch
        if pickerDone.exists && pickerDone.isHittable {
            pickerDone.auditTap()
            return
        }

        if app.textFields[AXID.pickerSearchField].firstMatch.exists {
            XCTAssertTrue(pickerDone.waitForExistence(timeout: 3), "Quick-start search should expose its Done action")
            XCTAssertTrue(pickerDone.isHittable, "Quick-start search Done should be reachable")
            pickerDone.auditTap()
            return
        }

        // Full-mode searchable uses the system keyboard rather than the inline action.
        let keyboard = app.keyboards.firstMatch
        guard keyboard.waitForExistence(timeout: 1) else { return }

        let exactCandidates = [
            keyboard.buttons["Search"],
            keyboard.buttons["search"]
        ]

        if let button = exactCandidates.first(where: { $0.exists && $0.isHittable }) {
            button.auditTap()
            return
        }

        let searchButton = keyboard.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'search'")).firstMatch
        if searchButton.exists && searchButton.isHittable {
            searchButton.auditTap()
            return
        }

        // Duo can expose an offscreen Search key. The picker explicitly uses
        // scrollDismissesKeyboard(.immediately), so use its identified list.
        let pickerList = app.descendants(matching: .any)[AXID.pickerRootList].firstMatch
        XCTAssertTrue(pickerList.waitForExistence(timeout: 3), "Picker list should be available to dismiss the keyboard")
        pickerList.swipeUp()
        let keyboardDismissed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: keyboard
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [keyboardDismissed], timeout: 3),
            .completed,
            "Scrolling the picker should dismiss the offscreen search keyboard"
        )
    }

    private func openTemplateList() {
        openExerciseViewFromRecentWorkouts()
        let secondaryActions = app.buttons["exercise-toolbar-secondary"].firstMatch
        if secondaryActions.exists { secondaryActions.auditTap() }
        XCTAssertTrue(app.waitAndTapToolbarAction(AXID.exerciseToolbarTemplates), "Templates action should be available")

        let templateScreen = app.descendants(matching: .any)[AXID.workoutTemplateListScreen].firstMatch
        XCTAssertTrue(templateScreen.waitForExistence(timeout: 8), "Template list screen should appear")
    }

    private func openSeededSingleTemplateEditor() {
        let row = app.buttons[AXID.workoutTemplateRow(Fixture.singleTemplate)].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 8), "Seeded single template should exist")
        if !row.isHittable {
            XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.workoutTemplateRow(Fixture.singleTemplate), maxSwipes: 8))
        }
        row.swipeRight()
        let edit = app.buttons[AXID.workoutTemplateEdit(Fixture.singleTemplate)].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 5) && edit.isHittable, "Seeded template edit should be reachable")
        edit.auditTap()
        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.templateFormScreen].firstMatch.waitForExistence(timeout: 8),
            "Seeded template editor should open"
        )
    }

    private func captureFunctionalCheckpoint(_ name: String) {
        guard !VisualAudit.isEnabled else { return }
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func scrollToWorkoutControl(
        _ identifier: String, maxSwipes: Int = 8, mustFitInViewport: Bool = false
    ) -> Bool {
        let control = app.descendants(matching: .any)[identifier].firstMatch
        let container = app.scrollViews["workout-session-controls"].firstMatch
        guard container.waitForExistence(timeout: 5) else { return false }
        for _ in 0..<maxSwipes {
            let containerFrame = container.frame
            let viewport = containerFrame.intersection(app.windows.firstMatch.frame).insetBy(dx: 8, dy: 8)
            let controlExists = control.exists
            let controlFrame = controlExists ? control.frame : .zero
            let fits = mustFitInViewport ? viewport.contains(controlFrame)
                : viewport.contains(CGPoint(x: controlFrame.midX, y: controlFrame.midY))
            // Query hit testing only once geometry places the target on screen.
            if controlExists && fits && control.isHittable { return true }
            if controlExists && containerFrame.height > 0 {
                let delta = controlFrame.midY - viewport.midY
                let travel = min(max(abs(delta), 20), containerFrame.height * 0.25) / containerFrame.height
                let startY: CGFloat = delta < 0 ? 0.3 : 0.7
                let endY = startY + (delta < 0 ? travel : -travel)
                container.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: startY))
                    .press(forDuration: 0.05, thenDragTo: container.coordinate(
                        withNormalizedOffset: CGVector(dx: 0.5, dy: endY)
                    ), withVelocity: .slow, thenHoldForDuration: 0.2)
            } else if controlExists && controlFrame.midY < containerFrame.midY {
                container.swipeDown(velocity: .slow)
            } else {
                container.swipeUp(velocity: .slow)
            }
        }
        let viewport = container.frame.intersection(app.windows.firstMatch.frame).insetBy(dx: 8, dy: 8)
        return control.exists && control.isHittable
            && (mustFitInViewport ? viewport.contains(control.frame)
                : viewport.contains(CGPoint(x: control.frame.midX, y: control.frame.midY)))
    }

    private func assertActiveWorkoutInputsAfterFold(weight: String, reps: String) {
        let session = app.descendants(matching: .any)[AXID.workoutSessionScreen].firstMatch
        XCTAssertTrue(session.waitForExistence(timeout: 10), "The active workout must survive each fold transition")
        let controls = app.scrollViews["workout-session-controls"].firstMatch
        XCTAssertTrue(controls.waitForExistence(timeout: 5), "Active workout controls must remain available")
        for (field, expected) in [("kg", weight), ("reps", reps)] {
            let identifier = AXID.workoutSessionField(field)
            VisualAudit.capture("Workout \(field) viewport before bounded input reveal")
            let revealed = scrollToWorkoutControl(identifier, mustFitInViewport: true)
            if !VisualAudit.isEnabled {
                let image = XCTAttachment(screenshot: app.screenshot())
                image.name = "Workout \(field) input after bounded reveal"
                image.lifetime = .keepAlways
                add(image)
                let hierarchy = XCTAttachment(string: app.debugDescription)
                hierarchy.name = "Workout \(field) viewport hierarchy"
                hierarchy.lifetime = .keepAlways
                add(hierarchy)
            }
            XCTAssertTrue(revealed,
                          "The full \(field) input must remain visible after folding")
            XCTAssertEqual(app.textFields[identifier].firstMatch.value as? String, expected,
                           "\(field) input must survive each fold transition")
        }
        let completeSet = app.buttons[AXID.workoutSessionCompleteSet].firstMatch
        XCTAssertTrue(completeSet.waitForExistence(timeout: 5) && completeSet.isEnabled,
                      "The current set must stay actionable after folding")
        let done = app.buttons[AXID.workoutSessionDone].firstMatch
        for _ in 0..<6 where !done.exists { controls.swipeDown() }
        XCTAssertTrue(done.waitForExistence(timeout: 5), "Session Done should remain available")
        XCTAssertFalse(done.isEnabled, "Folding must not complete an unfinished set")
    }

    private func assertCompletedSetSummaryDuringRest(weight: String, reps: String) {
        XCTAssertTrue(app.descendants(matching: .any)[AXID.workoutSessionScreen].firstMatch.waitForExistence(timeout: 5),
                      "The workout must remain active during rest")
        let summary = app.descendants(matching: .any)["workout-session-completed-set-summary"].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 5), "Completed first set should remain visible during rest")
        XCTAssertTrue(summary.label.contains(weight) && summary.label.contains(reps),
                      "Completed summary must retain the edited weight and reps (actual: \(summary.label))")
    }

    private func restCountdownSeconds() throws -> Int {
        let countdown = app.staticTexts["workout-session-rest-countdown"].firstMatch
        XCTAssertTrue(countdown.waitForExistence(timeout: 5), "Rest countdown should remain visible")
        let components = countdown.label.split(separator: ":")
        guard components.count == 2 else {
            XCTFail("Rest countdown should expose m:ss (actual: \(countdown.label))")
            return 0
        }
        let minutes = try XCTUnwrap(Int(components[0]), "Rest countdown minutes should be numeric")
        let seconds = try XCTUnwrap(Int(components[1]), "Rest countdown seconds should be numeric")
        XCTAssertTrue((0..<60).contains(seconds), "Rest countdown seconds should use a minute-second clock")
        return minutes * 60 + seconds
    }

    private func addCompoundExercise(_ exerciseID: String) {
        let setupScreen = app.descendants(matching: .any)[AXID.compoundWorkoutSetupScreen].firstMatch
        XCTAssertTrue(setupScreen.waitForExistence(timeout: 5), "Compound setup screen should exist")

        let addExercise = app.descendants(matching: .any)[AXID.compoundWorkoutSetupAddExercise].firstMatch
        XCTAssertTrue(addExercise.waitForExistence(timeout: 5), "Add exercise button should exist in setup")
        XCTAssertTrue(
            openCompoundPicker(using: addExercise, in: setupScreen),
            "Add exercise button should be reachable in compound setup"
        )
        VisualAudit.capture("Compound exercise picker")

        let pickerRow = app.descendants(matching: .any)[AXID.pickerExerciseRow(exerciseID)].firstMatch
        XCTAssertTrue(
            app.scrollToHittablePickerElementIfNeeded(AXID.pickerExerciseRow(exerciseID), maxSwipes: 8),
            "Compound picker row should be reachable for \(exerciseID)"
        )
        XCTAssertTrue(pickerRow.waitForExistence(timeout: 8), "Compound picker row should exist for \(exerciseID)")
        pickerRow.auditTap()

        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.compoundWorkoutSetupScreen].firstMatch.waitForExistence(timeout: 8),
            "Compound setup should return after picker selection"
        )
    }

    private func openNotificationHub() {
        navigateToDashboard()
        let dashboardHero = app.descendants(matching: .any)[AXID.dashboardHeroCondition].firstMatch
        XCTAssertTrue(dashboardHero.waitForExistence(timeout: 12), "Dashboard hero should appear before opening notifications")

        let notificationsButton = app.descendants(matching: .any)[AXID.dashboardToolbarNotifications].firstMatch
        XCTAssertTrue(notificationsButton.waitForExistence(timeout: 5), "Notifications button should exist on the dashboard")
        XCTAssertTrue(waitForNotificationButton(notificationsButton), "Notifications button should be tappable")
        notificationsButton.auditTap()

        let hub = app.descendants(matching: .any)[AXID.notificationHubScreen].firstMatch
        XCTAssertTrue(hub.waitForExistence(timeout: 8), "Notification hub should appear")
    }

    private func tapBackButton() {
        // Duo exposes its system rail back control outside navigationBars.
        let railBack = app.buttons["BackButton"].firstMatch
        if railBack.exists && railBack.isHittable {
            railBack.auditTap()
            return
        }
        let backButton = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(backButton.waitForExistence(timeout: 5), "Back button should exist")
        backButton.auditTap()
    }

    private func openCompoundPicker(using button: XCUIElement, in container: XCUIElement, maxSwipes: Int = 6) -> Bool {
        let picker = app.descendants(matching: .any)[AXID.pickerRootList].firstMatch

        if button.isHittable {
            button.auditTap()
            return picker.waitForExistence(timeout: 5)
        }

        for _ in 0..<maxSwipes {
            if button.exists {
                button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).auditTap()
                if picker.waitForExistence(timeout: 2) {
                    return true
                }
            }
            container.swipeUp()
        }

        for _ in 0..<maxSwipes {
            if button.exists {
                button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).auditTap()
                if picker.waitForExistence(timeout: 2) {
                    return true
                }
            }
            container.swipeDown()
        }

        return false
    }

    private func waitForEnabled(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let predicate = NSPredicate(format: "isEnabled == true")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    private func waitForHittable(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let predicate = NSPredicate(format: "exists == true AND hittable == true")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    private func waitForEither(_ first: XCUIElement, _ second: XCUIElement, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if first.exists || second.exists {
                return true
            }

            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        }

        return first.exists || second.exists
    }

    private func waitForNotificationButton(_ button: XCUIElement, timeout: TimeInterval = 12) -> Bool {
        let briefingScreen = app.descendants(matching: .any)[AXID.dashboardMorningBriefingScreen].firstMatch
        let dismissButton = app.descendants(matching: .any)[AXID.dashboardMorningBriefingDismiss].firstMatch
        let deadline = Date().addingTimeInterval(timeout)

        while Date() < deadline {
            if button.isHittable { return true }
            if briefingScreen.exists && dismissButton.isHittable {
                dismissButton.tap()
            }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        }
        return button.isHittable
    }

}
