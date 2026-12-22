@preconcurrency import XCTest

@MainActor
final class LifeRegressionTests: SeededUITestBaseCase {
    override var initialTabSelectionArgument: String? { "life" }

    override var additionalLaunchArguments: [String] {
        [
            "-AppleLanguages",
            "(en)",
            "-AppleLocale",
            "en_US"
        ]
    }

    @MainActor
    override func setUp() async throws {
        try await super.setUp()
    }

    func testDesertHeroKeepsTodayReachableWithoutChecklistCTA() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments += ["--ui-test-theme", "desertWarm"]
        launchApp(with: configuration)
        ensureLifeRoot()

        XCTAssertTrue(waitForElement(AXID.lifeHeroProgress, timeout: 8).exists)
        XCTAssertFalse(app.buttons["life-hero-checklist-button"].exists,
                       "The compact hero should leave checklist navigation to the Today section")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.lifeSectionHabits, maxSwipes: 6),
                      "Today should remain reachable by scrolling below the compact hero")
        XCTAssertTrue(waitForElement("life-habit-group-today").exists)
    }

    func testScrollReturnKeepsLifeHeroAtOriginalPosition() throws {
        ensureLifeRoot()
        let hero = app.descendants(matching: .any)[AXID.lifeHeroProgress].firstMatch
        let scroll = app.scrollViews.firstMatch
        XCTAssertTrue(hero.waitForExistence(timeout: 15))
        XCTAssertTrue(scroll.waitForExistence(timeout: 8))
        let visible = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: hero)
        XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 5), .completed)
        let initialY = hero.frame.minY
        addScreenshotAttachment(named: "Life scroll return initial")

        for _ in 0..<8 where hero.frame.intersects(scroll.frame) {
            scroll.swipeUp(velocity: .slow)
        }
        XCTAssertFalse(hero.frame.intersects(scroll.frame), "The hero must leave the viewport before returning")
        for _ in 0..<12 where hero.frame.minY < initialY - 12 {
            scroll.swipeDown(velocity: .slow)
        }
        for _ in 0..<3 {
            scroll.swipeDown(velocity: .slow)
            let settled = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in
                    hero.exists && hero.isHittable && abs(hero.frame.minY - initialY) <= 12
                },
                object: nil
            )
            XCTAssertEqual(XCTWaiter.wait(for: [settled], timeout: 5), .completed,
                           "Repeated returns must preserve the original hero position")
        }
        addScreenshotAttachment(named: "Life scroll return settled")
    }

    func testLifeRootRendersAndAddFlowCreatesNewHabit() throws {
        ensureLifeRoot()
        XCTAssertTrue(waitForElement(AXID.lifeHeroProgress, timeout: 15).exists, "Life hero should exist in seeded state")
        XCTAssertTrue(app.scrollToElementIfNeeded(AXID.lifeSectionHabits, maxSwipes: 4), "Habits section should be reachable")
        XCTAssertTrue(elementExists(AXID.lifeSectionHabits, timeout: 5), "Habits section should render in seeded state")

        XCTAssertTrue(app.openLifeNewHabitForm(), "New Habit menu action should open the habit form")

        let nameField = app.textFields[AXID.habitFormName].firstMatch
        XCTAssertTrue(nameField.waitForExistence(timeout: 5), "Habit form should appear from the Life toolbar")
        XCTAssertEqual(app.staticTexts["habit-form-hero-title"].firstMatch.label, "New Habit")
        VisualAudit.capture("L02 new habit hero")
        nameField.auditTap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        VisualAudit.capture("L02 focused habit name and software keyboard")
        XCTAssertTrue(app.fillTextInput(AXID.habitFormName, with: "Evening Walk"), "Habit name field should accept a new habit")
        XCTAssertEqual(app.staticTexts["habit-form-hero-name"].firstMatch.label, "Evening Walk")
        _ = app.dismissKeyboardIfPresent()
        VisualAudit.capture("L02 new habit named preview")

        let form = app.collectionViews.firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 5))
        XCTAssertTrue(app.revealFullyVisible("habit-form-icon-fitness", in: form))
        let fitnessIcon = app.buttons["habit-form-icon-fitness"].firstMatch
        fitnessIcon.auditTap()
        XCTAssertTrue(fitnessIcon.isSelected)
        VisualAudit.capture("L02 selected icon grid")

        let saveButton = app.descendants(matching: .any)[AXID.habitFormSave].firstMatch
        for _ in 0..<8 where !(saveButton.exists && saveButton.isHittable) { form.swipeDown(velocity: .slow) }
        XCTAssertTrue(saveButton.waitForExistence(timeout: 5), "Habit save button should exist")
        XCTAssertTrue(saveButton.isHittable, "Habit Save must be reachable after choosing an icon")
        saveButton.auditTap()

        let dismissed = NSPredicate(format: "exists == false")
        expectation(for: dismissed, evaluatedWith: nameField)
        waitForExpectations(timeout: 5)

        XCTAssertTrue(
            app.openLifeHabitActions(named: "Evening Walk", maxSwipes: 8),
            "Newly saved habit should expose its action menu on the Life list"
        )
    }

    func testWeeklyAndFutureRecurringHabitsStayOutsideTodayProgress() throws {
        ensureLifeRoot()
        let hero = app.descendants(matching: .any)[AXID.lifeHeroProgress].firstMatch
        XCTAssertTrue(hero.waitForExistence(timeout: 10), "Seeded Life hero should render")
        let baselineProgress = hero.label
        XCTAssertEqual(baselineProgress, "Life progress 1 of 3", "The seed should start with one of three daily habits completed")

        createScheduledHabit(named: "Weekly Swim", frequencyID: AXID.habitFormFrequencyWeekly)
        XCTAssertEqual(hero.label, baselineProgress, "A weekly goal must not increase today's denominator")

        createScheduledHabit(named: "Seven Day Reset", frequencyID: "habit-form-frequency-interval", startsOnFirstCompletion: true)
        XCTAssertEqual(hero.label, baselineProgress, "A future recurring habit must not increase today's denominator")

        let today = app.descendants(matching: .any)["life-habit-group-today"].firstMatch
        let weekly = app.descendants(matching: .any)["life-habit-group-weekly"].firstMatch
        let upcoming = app.descendants(matching: .any)["life-habit-group-upcoming"].firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 5), "Seeded daily habits should remain in Today")
        XCTAssertTrue(weekly.waitForExistence(timeout: 5), "Weekly group should appear after adding a weekly habit")
        XCTAssertTrue(upcoming.waitForExistence(timeout: 5), "Upcoming group should appear for a recurring habit awaiting its first completion")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.lifeHeroProgress, maxSwipes: 8, direction: .down))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("life-completed-toggle", maxSwipes: 8))
        let completedToggle = app.buttons["life-completed-toggle"].firstMatch
        XCTAssertTrue(completedToggle.waitForExistence(timeout: 5), "Completed habits should have a disclosure")
        completedToggle.auditTap()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.lifeHabitRow("Morning Stretch"), maxSwipes: 8))
        XCTAssertTrue(today.descendants(matching: .any)[AXID.lifeHabitRow("Morning Stretch")].firstMatch.exists)
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.lifeHabitRow("Weekly Swim"), maxSwipes: 8))
        XCTAssertTrue(weekly.descendants(matching: .any)[AXID.lifeHabitRow("Weekly Swim")].firstMatch.exists)
        let upcomingToggle = app.buttons["life-upcoming-toggle"].firstMatch
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("life-upcoming-toggle", maxSwipes: 8))
        upcomingToggle.auditTap()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.lifeHabitRow("Seven Day Reset"), maxSwipes: 8))
        XCTAssertTrue(upcoming.descendants(matching: .any)[AXID.lifeHabitRow("Seven Day Reset")].firstMatch.exists)
        XCTAssertFalse(today.descendants(matching: .any)[AXID.lifeHabitRow("Weekly Swim")].firstMatch.exists)
        XCTAssertFalse(today.descendants(matching: .any)[AXID.lifeHabitRow("Seven Day Reset")].firstMatch.exists)

        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.lifeHeroProgress, maxSwipes: 8, direction: .down))
        attachLifeScreenshot("L01 Today hero with scheduled habits")
        for (groupID, name) in [
            ("life-habit-group-today", "L01 Today checklist"),
            ("life-habit-group-weekly", "L01 Weekly habits"),
            ("life-habit-group-upcoming", "L01 Upcoming habits")
        ] {
            XCTAssertTrue(app.scrollToHittableElementIfNeeded(groupID, maxSwipes: 10), "\(name) should be reachable")
            if groupID == "life-habit-group-upcoming" {
                // A hittable group can still extend below an iPad's viewport.
                // Capture the complete pending schedule and its explanatory copy.
                let group = app.descendants(matching: .any)[groupID].firstMatch
                let scroll = app.scrollViews.firstMatch
                let viewport = scroll.frame.intersection(app.windows.firstMatch.frame)
                for _ in 0..<6 where !viewport.contains(group.frame) {
                    if group.frame.maxY > viewport.maxY {
                        scroll.swipeUp(velocity: .slow)
                    } else {
                        scroll.swipeDown(velocity: .slow)
                    }
                }
                XCTAssertTrue(viewport.contains(group.frame), "Upcoming schedule copy should fit completely in the capture viewport")
            }
            attachLifeScreenshot(name)
        }
    }

    func testEditFlowRenamesSeededHabit() throws {
        openActionsMenu(for: "Morning Stretch")

        let editButton = app.descendants(matching: .any)[AXID.lifeHabitActionEdit].firstMatch
        XCTAssertTrue(editButton.waitForExistence(timeout: 5), "Edit action should appear from the habit actions menu")
        editButton.auditTap()

        let nameField = app.textFields[AXID.habitFormName].firstMatch
        XCTAssertTrue(nameField.waitForExistence(timeout: 5), "Edit habit form should appear")
        XCTAssertEqual(app.staticTexts["habit-form-hero-title"].firstMatch.label, "Edit Habit")
        XCTAssertEqual(app.staticTexts["habit-form-hero-name"].firstMatch.label, "Morning Stretch")
        XCTAssertTrue(app.fillTextInput(AXID.habitFormName, with: "Morning Stretch AM"), "Edit form should allow renaming a habit")
        XCTAssertEqual(nameField.value as? String, "Morning Stretch AM")
        XCTAssertEqual(app.staticTexts["habit-form-hero-name"].firstMatch.label, "Morning Stretch AM")
        attachLifeScreenshot("L02 Edit habit name before save")

        let saveButton = app.buttons[AXID.habitFormSave].firstMatch
        XCTAssertTrue(saveButton.waitForExistence(timeout: 5), "Habit save button should exist in edit mode")
        saveButton.auditTap()

        let dismissed = NSPredicate(format: "exists == false")
        expectation(for: dismissed, evaluatedWith: nameField)
        waitForExpectations(timeout: 5)

        XCTAssertTrue(
            app.scrollToElementIfNeeded(AXID.lifeHabitActions("Morning Stretch AM"), maxSwipes: 6),
            "Edited habit should refresh its actions identifier after saving"
        )
    }

    func testHabitFormNewAndEditAtMaximumAccessibilitySize() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        launchApp(with: configuration)
        ensureLifeRoot()
        XCTAssertTrue(app.openLifeNewHabitForm())
        let form = app.collectionViews.firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 5))
        XCTAssertTrue(app.revealTextBody("habit-form-hero-title", in: form))
        XCTAssertEqual(app.staticTexts["habit-form-hero-title"].firstMatch.label, "New Habit")
        VisualAudit.capture("L02 MAX new habit hero")

        let finalIcon = app.buttons["habit-form-icon-chores"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("habit-form-icon-chores", in: form, maxMoves: 20))
        XCTAssertTrue(finalIcon.isHittable && finalIcon.frame.width >= 44 && finalIcon.frame.height >= 44)
        finalIcon.auditTap()
        XCTAssertTrue(finalIcon.isSelected)
        VisualAudit.capture("L02 MAX final icon selected")
        let cancel = app.buttons[AXID.habitFormCancel].firstMatch
        for _ in 0..<10 where !(cancel.exists && cancel.isHittable) { form.swipeDown(velocity: .slow) }
        XCTAssertTrue(cancel.waitForExistence(timeout: 5) && cancel.isHittable)
        cancel.auditTap()
        XCTAssertTrue(app.textFields[AXID.habitFormName].firstMatch.waitForNonExistence(timeout: 5))

        openActionsMenu(for: "Morning Stretch")
        app.buttons[AXID.lifeHabitActionEdit].firstMatch.auditTap()
        XCTAssertTrue(app.staticTexts["habit-form-hero-title"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["habit-form-hero-title"].firstMatch.label, "Edit Habit")
        XCTAssertEqual(app.staticTexts["habit-form-hero-name"].firstMatch.label, "Morning Stretch")
        VisualAudit.capture("L02 MAX edit habit hero")
        XCTAssertTrue(app.buttons[AXID.habitFormCancel].firstMatch.waitForExistence(timeout: 5))
        app.buttons[AXID.habitFormCancel].firstMatch.auditTap()
        XCTAssertTrue(app.textFields[AXID.habitFormName].firstMatch.waitForNonExistence(timeout: 5))
    }

    func testHabitHistoryShowsSeededEntriesAndDismisses() throws {
        openHistory(for: "Morning Stretch")

        let historyScreen = app.descendants(matching: .any)[AXID.lifeHabitHistoryScreen].firstMatch
        XCTAssertTrue(historyScreen.waitForExistence(timeout: 8), "History should open from the seeded habit actions menu")
        XCTAssertEqual(historyScreen.label, "Morning Stretch")
        let recordCount = app.staticTexts["life-habit-history-count"].firstMatch
        XCTAssertTrue(recordCount.waitForExistence(timeout: 5))
        XCTAssertFalse(recordCount.label.isEmpty)
        let historyScroll = app.scrollViews["life-habit-history-scroll"].firstMatch
        XCTAssertTrue(historyScroll.waitForExistence(timeout: 5) && historyScroll.isHittable)
        if app.windows.firstMatch.horizontalSizeClass == .regular {
            let countFrame = recordCount.frame
            let viewport = historyScroll.frame.intersection(app.windows.firstMatch.frame)
            XCTAssertGreaterThan(countFrame.width, 0)
            XCTAssertGreaterThan(countFrame.height, 0)
            XCTAssertTrue(recordCount.isHittable && viewport.contains(countFrame))
        } else {
            XCTAssertTrue(app.revealTextBody("life-habit-history-count", in: historyScroll))
        }
        VisualAudit.capture("L05 seeded history hero and count")

        let habitSummary = app.descendants(matching: .any)[AXID.lifeHabitRow("Morning Stretch")].firstMatch
        if app.windows.firstMatch.horizontalSizeClass == .regular {
            XCTAssertTrue(habitSummary.exists, "Habit summary should remain alongside its history inspector")
        }

        let firstRow = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "life-habit-history-row-"))
            .firstMatch
        for _ in 0..<12 where !firstRow.exists { historyScroll.swipeUp(velocity: .slow) }
        XCTAssertTrue(firstRow.waitForExistence(timeout: 5), "Seeded habit history should expose at least one action row")
        let rowText = ([firstRow.label] + firstRow.staticTexts.allElementsBoundByIndex.map(\.label))
            .joined(separator: " ")
        XCTAssertTrue(rowText.contains("Completed"), "Seeded Morning Stretch history should show its completion")
        XCTAssertTrue(app.revealFullyVisible(firstRow.identifier, in: historyScroll, maxMoves: 12))
        VisualAudit.capture("L05 seeded history action and date")
        let pastRecord = app.buttons["life-habit-history-past-record"].firstMatch
        XCTAssertTrue(pastRecord.exists, "History retains its optional Past Record route")
        let historyClose = app.buttons[AXID.lifeHabitHistoryClose].firstMatch
        for _ in 0..<10 where !(historyClose.exists && historyClose.isHittable) {
            historyScroll.swipeDown(velocity: .slow)
        }
        XCTAssertTrue(historyClose.waitForExistence(timeout: 5) && historyClose.isHittable)

        XCTAssertTrue(
            app.dismissModalIfPresent(cancelIdentifiers: [AXID.lifeHabitHistoryClose]),
            "History should dismiss through its close action"
        )
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: historyScreen)
        waitForExpectations(timeout: 5)
        XCTAssertTrue(habitSummary.waitForExistence(timeout: 5), "Closing history should preserve the original habit summary")
        XCTAssertTrue(app.openLifeHabitActions(named: "Morning Stretch", maxSwipes: 8))
        app.buttons[AXID.lifeHabitActionHistory].firstMatch.auditTap()
        let directPastRecord = app.buttons["life-habit-history-past-record"].firstMatch
        XCTAssertTrue(directPastRecord.waitForExistence(timeout: 5))
        directPastRecord.auditTap()
        XCTAssertTrue(app.navigationBars["Past Record"].waitForExistence(timeout: 5),
                      "History's Past Record action should open the existing form")
        XCTAssertTrue(app.staticTexts["habit-past-record-hero-date"].firstMatch.waitForExistence(timeout: 5))
        VisualAudit.capture("L05 Past Record route from history")
        app.buttons["habit-past-record-cancel"].firstMatch.auditTap()
        XCTAssertTrue(app.navigationBars["Past Record"].waitForNonExistence(timeout: 5))
    }

    func testHabitHistoryShowsEmptyStateForHabitWithoutLogs() throws {
        openHistory(for: "Read")

        let historyScreen = app.descendants(matching: .any)[AXID.lifeHabitHistoryScreen].firstMatch
        XCTAssertTrue(historyScreen.waitForExistence(timeout: 8), "History sheet should open for a habit without logs")

        let emptyState = app.descendants(matching: .any)[AXID.lifeHabitHistoryEmpty].firstMatch
        XCTAssertTrue(emptyState.waitForExistence(timeout: 5), "History sheet should show an empty state when no cycle actions exist")
        let historyScroll = app.scrollViews["life-habit-history-scroll"].firstMatch
        XCTAssertTrue(historyScroll.waitForExistence(timeout: 5) && historyScroll.isHittable)
        XCTAssertTrue(app.revealTextBody(AXID.lifeHabitHistoryEmpty, in: historyScroll))
        VisualAudit.capture("L05 empty history")
        let close = app.buttons[AXID.lifeHabitHistoryClose].firstMatch
        for _ in 0..<10 where !(close.exists && close.isHittable) { historyScroll.swipeDown(velocity: .slow) }
        XCTAssertTrue(close.waitForExistence(timeout: 5) && close.isHittable)

        XCTAssertTrue(
            app.dismissModalIfPresent(cancelIdentifiers: [AXID.lifeHabitHistoryClose]),
            "Empty history sheet should dismiss through the shared modal helper"
        )
    }

    func testVisualAuditWeeklyReport() throws {
        guard VisualAudit.isEnabled else { throw XCTSkip("Opt-in visual audit only") }
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("life-weekly-report-button", maxSwipes: 8),
                      "UNVERIFIED: weekly report entry is unavailable")
        app.buttons["life-weekly-report-button"].firstMatch.auditTap()
        XCTAssertTrue(app.navigationBars["Weekly Report"].waitForExistence(timeout: 5), "Weekly report should open")
        let reportScroll = app.scrollViews["life-weekly-report-scroll"].firstMatch
        XCTAssertTrue(reportScroll.waitForExistence(timeout: 5), "The report must own its scroll container")
        XCTAssertTrue(app.revealTextBody("life-weekly-report-period", in: reportScroll))
        XCTAssertEqual(app.staticTexts["life-weekly-report-period"].firstMatch.label, "This Week")
        let rate = app.staticTexts["life-weekly-report-rate"].firstMatch
        let total = app.staticTexts["life-weekly-report-total"].firstMatch
        XCTAssertTrue(app.revealTextBody("life-weekly-report-rate", in: reportScroll))
        let observedHeroRate = rate.label
        XCTAssertTrue(observedHeroRate.hasSuffix("%"))
        VisualAudit.capture("L08 weekly report rate")
        XCTAssertTrue(app.revealTextBody("life-weekly-report-total", in: reportScroll))
        XCTAssertTrue(total.label.contains("completed"))
        for identifier in ["life-weekly-report-comparison-current", "life-weekly-report-comparison-previous"] {
            XCTAssertTrue(app.revealTextBody(identifier, in: reportScroll))
            XCTAssertTrue(app.staticTexts[identifier].firstMatch.label.hasSuffix("%"))
        }
        XCTAssertEqual(app.staticTexts["life-weekly-report-comparison-current"].firstMatch.label, observedHeroRate)
        XCTAssertTrue(app.revealFullyVisible("life-weekly-report-comparison-trend", in: reportScroll))
        XCTAssertTrue(app.images["life-weekly-report-comparison-trend"].firstMatch.exists)
        VisualAudit.capture("L08 weekly report total and comparison")
        for identifier in ["life-weekly-report-best", "life-weekly-report-improvement"] {
            let landmark = app.descendants(matching: .any)[identifier].firstMatch
            for _ in 0..<10 where !(landmark.exists && landmark.isHittable) {
                reportScroll.swipeUp(velocity: .slow)
            }
            XCTAssertTrue(app.revealTextBody(identifier, in: reportScroll), "Report section must be reachable: \(identifier)")
            VisualAudit.capture("L08 weekly report section \(identifier)")
        }
        XCTAssertTrue(returnFromLifeDetail(named: "Weekly Report"))
        XCTAssertTrue(reportScroll.waitForNonExistence(timeout: 5))
    }

    func testVisualAuditHabitHeatmap() throws {
        guard VisualAudit.isEnabled else { throw XCTSkip("Opt-in visual audit only") }
        let heatmap = app.buttons["habit-heatmap"].firstMatch
        let rootScroll = app.scrollViews.firstMatch
        for _ in 0..<16 where !(heatmap.exists && heatmap.isHittable) {
            let towardTop = heatmap.exists && heatmap.frame.midY < rootScroll.frame.midY
            let startY = towardTop ? 0.25 : 0.75
            let endY = towardTop ? 0.75 : 0.25
            rootScroll.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: startY))
                .press(forDuration: 0.05, thenDragTo: rootScroll.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: endY)))
        }
        XCTAssertTrue(heatmap.exists && heatmap.isHittable,
                      "UNVERIFIED: habit heatmap entry is unavailable")
        VisualAudit.capture("Life root heatmap before opening detail")
        app.descendants(matching: .any)["habit-heatmap"].firstMatch.auditTap()
        XCTAssertTrue(app.navigationBars["Activity Detail"].waitForExistence(timeout: 5), "Heatmap detail should open")
        let detailScroll = app.scrollViews["habit-heatmap-detail-scroll"].firstMatch
        XCTAssertTrue(detailScroll.waitForExistence(timeout: 5) && detailScroll.isHittable)
        XCTAssertTrue(app.revealTextBody("habit-heatmap-period", in: detailScroll))
        XCTAssertEqual(app.staticTexts["habit-heatmap-period"].firstMatch.label, "Last 90 Days")
        for identifier in ["habit-heatmap-total", "habit-heatmap-average", "habit-heatmap-streak", "habit-heatmap-active-days"] {
            XCTAssertTrue(app.revealTextBody(identifier, in: detailScroll, maxMoves: 16),
                          "Actual heatmap value must be reachable: \(identifier)")
            let value = app.staticTexts[identifier].firstMatch
            XCTAssertFalse(value.label.isEmpty, "Actual heatmap value missing: \(identifier)")
            VisualAudit.capture("L07 heatmap value \(identifier)")
        }
        for identifier in ["habit-heatmap-map-title", "habit-heatmap-weekday-title"] {
            XCTAssertTrue(app.revealTextBody(identifier, in: detailScroll, maxMoves: 16))
            VisualAudit.capture("L07 heatmap section \(identifier)")
        }
        for day in 0..<7 {
            let identifier = "habit-heatmap-detail-grid-day-\(day)"
            XCTAssertTrue(app.revealTextBody(identifier, in: detailScroll, maxMoves: 16))
            XCTAssertFalse(app.staticTexts[identifier].firstMatch.label.isEmpty)
        }
        for identifier in ["habit-heatmap-detail-legend-less", "habit-heatmap-detail-legend-more"] {
            XCTAssertTrue(app.revealTextBody(identifier, in: detailScroll, maxMoves: 16))
        }
        VisualAudit.capture("L07 heatmap grid and legend")
        for day in 0..<7 {
            let identifier = "habit-heatmap-weekday-count-\(day)"
            XCTAssertTrue(app.revealTextBody(identifier, in: detailScroll, maxMoves: 16))
            XCTAssertNotNil(Int(app.staticTexts[identifier].firstMatch.label))
        }
        VisualAudit.capture("L07 heatmap weekday values")
        XCTAssertTrue(app.staticTexts["By Weekday"].firstMatch.exists)
    }

    func testVisualAuditHabitManagement() throws {
        openActionsMenu(for: "Morning Stretch")
        XCTAssertTrue(app.waitAndTap(AXID.lifeHabitActionArchive), "Seeded habit should be archivable")
        let entryID = "life-archived-habits-link"
        let identifiedEntry = app.descendants(matching: .any)[entryID].firstMatch
        let labeledEntry = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "1 archived habits"))
        let rootScroll = app.scrollViews.firstMatch
        var entry: XCUIElement?
        for attempt in 0...8 {
            let candidate = identifiedEntry.exists && identifiedEntry.isHittable
                ? identifiedEntry : labeledEntry.allElementsBoundByIndex.first(where: \.isHittable)
            if let candidate, app.windows.firstMatch.frame.contains(candidate.frame) {
                entry = candidate
                break
            }
            guard attempt < 8 else { break }
            rootScroll.swipeUp(velocity: .slow)
        }
        let managementEntry = try XCTUnwrap(entry, "Archived habits entry must be reachable")
        managementEntry.auditTap()

        let management = app.scrollViews[AXID.habitManagementScreen].firstMatch
        XCTAssertTrue(management.waitForExistence(timeout: 8))
        XCTAssertTrue(app.revealTextBody("habit-management-hero-count", in: management))
        XCTAssertEqual(app.staticTexts["habit-management-hero-filter"].firstMatch.label, "Active")
        XCTAssertFalse(app.staticTexts["habit-management-hero-count"].firstMatch.label.isEmpty)
        VisualAudit.capture("L04 active management hero")

        XCTAssertTrue(app.revealFullyVisible(AXID.habitManagementFilter, in: management))
        let archived = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Archived")).firstMatch
        XCTAssertTrue(archived.waitForExistence(timeout: 5) && archived.isHittable)
        archived.auditTap()
        XCTAssertTrue(app.revealTextBody("habit-management-hero-count", in: management))
        XCTAssertEqual(app.staticTexts["habit-management-hero-count"].firstMatch.label, "1")
        XCTAssertEqual(app.staticTexts["habit-management-hero-filter"].firstMatch.label, "Archived")
        VisualAudit.capture("L04 archived management hero")

        let historyID = "habit-management-history-Morning Stretch"
        XCTAssertTrue(app.revealFullyVisible(historyID, in: management))
        XCTAssertTrue(management.staticTexts["Morning Stretch"].firstMatch.waitForExistence(timeout: 5))
        let history = app.buttons[historyID].firstMatch
        VisualAudit.capture("L04 archived row and History")
        history.auditTap()
        let historySheet = app.staticTexts.matching(identifier: "habit-management-history-screen")
            .matching(NSPredicate(format: "label == %@", "Morning Stretch")).firstMatch
        XCTAssertTrue(historySheet.waitForExistence(timeout: 8) && historySheet.isHittable)
        XCTAssertEqual(historySheet.label, "Morning Stretch")
        let historyScroll = app.scrollViews["habit-management-history-scroll"].firstMatch
        XCTAssertTrue(historyScroll.waitForExistence(timeout: 5) && historyScroll.isHittable)
        XCTAssertTrue(app.revealTextBody("habit-management-history-screen", in: historyScroll))
        XCTAssertTrue(historyScroll.staticTexts["History"].firstMatch.exists)
        let completed = historyScroll.staticTexts.matching(NSPredicate(format: "label == %@", "Completed")).firstMatch
        for _ in 0..<10 where !completed.exists { historyScroll.swipeUp(velocity: .slow) }
        XCTAssertTrue(completed.waitForExistence(timeout: 5))
        let actionID = completed.identifier
        XCTAssertTrue(actionID.hasPrefix("habit-management-history-action-"))
        let dateID = actionID.replacingOccurrences(of: "-action-", with: "-date-")
        XCTAssertTrue(app.revealTextBody(actionID, in: historyScroll, maxMoves: 10))
        XCTAssertTrue(app.revealTextBody(dateID, in: historyScroll, maxMoves: 10))
        XCTAssertFalse(historyScroll.staticTexts[dateID].firstMatch.label.isEmpty)
        VisualAudit.capture("L06 archived history hero and action")
        let close = app.buttons["habit-management-history-close"].firstMatch
        for _ in 0..<10 where !(close.exists && close.isHittable) {
            historyScroll.swipeDown(velocity: .slow)
        }
        XCTAssertTrue(close.waitForExistence(timeout: 5) && close.isHittable)
        close.auditTap()
        XCTAssertTrue(historySheet.waitForNonExistence(timeout: 5))

        let restoreID = AXID.habitManagementRestore("Morning Stretch")
        XCTAssertTrue(app.revealFullyVisible(restoreID, in: management))
        app.buttons[restoreID].firstMatch.auditTap()
        XCTAssertTrue(app.buttons[restoreID].firstMatch.waitForNonExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["No Archived Habits"].firstMatch.waitForExistence(timeout: 5))
        VisualAudit.capture("L04 archived filter after Restore")

        let namedBack = app.navigationBars["Habits"].buttons["Life"].firstMatch
        let floatingCandidates = app.buttons.matching(identifier: "BackButton").allElementsBoundByIndex
            .filter { $0.exists && $0.isHittable }
        let back = namedBack.exists && namedBack.isHittable
            ? namedBack : floatingCandidates.count == 1 ? floatingCandidates[0] : nil
        XCTAssertNotNil(back, "Management needs a unique route back to Life")
        back?.auditTap()
        XCTAssertTrue(management.waitForNonExistence(timeout: 8))
        XCTAssertTrue(app.descendants(matching: .any)[AXID.lifeHeroProgress].firstMatch.waitForExistence(timeout: 8))
    }

    func testHabitHistoryAndManagementAtMaximumAccessibilitySize() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        launchApp(with: configuration)
        openHistory(for: "Morning Stretch")
        let title = app.staticTexts["life-habit-history-screen"].firstMatch
        let count = app.staticTexts["life-habit-history-count"].firstMatch
        let sheetScroll = app.scrollViews["life-habit-history-scroll"].firstMatch
        XCTAssertTrue(sheetScroll.waitForExistence(timeout: 5) && sheetScroll.isHittable)
        XCTAssertTrue(app.revealTextBody("life-habit-history-screen", in: sheetScroll))
        XCTAssertEqual(title.label, "Morning Stretch")
        XCTAssertTrue(count.waitForExistence(timeout: 5))
        VisualAudit.capture("L05 MAX history title and count")
        let row = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "life-habit-history-row-"))
            .firstMatch
        for _ in 0..<20 where !row.exists { sheetScroll.swipeUp(velocity: .slow) }
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(app.revealFullyVisible(row.identifier, in: sheetScroll, maxMoves: 20))
        let rowText = ([row.label] + row.staticTexts.allElementsBoundByIndex.map(\.label))
            .joined(separator: " ")
        XCTAssertTrue(rowText.contains("Completed"))
        VisualAudit.capture("L05 MAX history row and date")
        let close = app.buttons[AXID.lifeHabitHistoryClose].firstMatch
        for _ in 0..<12 where !(close.exists && close.isHittable) { sheetScroll.swipeDown(velocity: .slow) }
        XCTAssertTrue(close.waitForExistence(timeout: 5) && close.isHittable)
        XCTAssertGreaterThanOrEqual(close.frame.width, 44)
        XCTAssertGreaterThanOrEqual(close.frame.height, 44)
        close.auditTap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))

        // The existing L04 archive/restore method covers management state transitions.
        // This MAX case inspects the redesigned history sheet after opening management.
        XCTAssertTrue(app.openLifeHabitActions(named: "Morning Stretch", maxSwipes: 8))
        XCTAssertTrue(app.waitAndTap(AXID.lifeHabitActionArchive))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("life-archived-habits-link", maxSwipes: 12))
        app.descendants(matching: .any)["life-archived-habits-link"].firstMatch.auditTap()
        let management = app.scrollViews[AXID.habitManagementScreen].firstMatch
        XCTAssertTrue(management.waitForExistence(timeout: 8))
        let archived = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Archived")).firstMatch
        XCTAssertTrue(app.revealFullyVisible(AXID.habitManagementFilter, in: management))
        archived.auditTap()
        XCTAssertTrue(app.revealFullyVisible("habit-management-history-Morning Stretch", in: management, maxMoves: 20))
        app.buttons["habit-management-history-Morning Stretch"].firstMatch.auditTap()
        let managementTitle = app.staticTexts["habit-management-history-screen"].firstMatch
        let managementScroll = app.scrollViews["habit-management-history-scroll"].firstMatch
        XCTAssertTrue(managementScroll.waitForExistence(timeout: 5) && managementScroll.isHittable)
        XCTAssertTrue(app.revealTextBody("habit-management-history-screen", in: managementScroll))
        XCTAssertEqual(managementTitle.label, "Morning Stretch")
        let completed = managementScroll.staticTexts.matching(NSPredicate(format: "label == %@", "Completed")).firstMatch
        for _ in 0..<12 where !completed.exists { managementScroll.swipeUp(velocity: .slow) }
        XCTAssertTrue(completed.waitForExistence(timeout: 5))
        let actionID = completed.identifier
        XCTAssertTrue(actionID.hasPrefix("habit-management-history-action-"))
        let dateID = actionID.replacingOccurrences(of: "-action-", with: "-date-")
        XCTAssertTrue(app.revealTextBody(actionID, in: managementScroll, maxMoves: 20))
        XCTAssertTrue(app.revealTextBody(dateID, in: managementScroll, maxMoves: 20))
        XCTAssertFalse(managementScroll.staticTexts[dateID].firstMatch.label.isEmpty)
        VisualAudit.capture("L06 MAX history title and action")
        let managementClose = app.buttons["habit-management-history-close"].firstMatch
        for _ in 0..<12 where !(managementClose.exists && managementClose.isHittable) {
            managementScroll.swipeDown(velocity: .slow)
        }
        XCTAssertTrue(managementClose.waitForExistence(timeout: 5) && managementClose.isHittable)
        XCTAssertGreaterThanOrEqual(managementClose.frame.width, 44)
        XCTAssertGreaterThanOrEqual(managementClose.frame.height, 44)
        managementClose.auditTap()
        XCTAssertTrue(managementTitle.waitForNonExistence(timeout: 5))
    }

    func testHabitAnalyticsAtMaximumAccessibilitySize() throws {
        executionTimeAllowance = 600
        var configuration = launchConfiguration
        configuration.additionalArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        launchApp(with: configuration)
        ensureLifeRoot()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("life-weekly-report-button", maxSwipes: 12))
        app.buttons["life-weekly-report-button"].firstMatch.auditTap()
        let reportScroll = app.scrollViews["life-weekly-report-scroll"].firstMatch
        XCTAssertTrue(reportScroll.waitForExistence(timeout: 5))
        var observedHeroRate = ""
        for identifier in ["life-weekly-report-period", "life-weekly-report-rate", "life-weekly-report-total",
                           "life-weekly-report-best", "life-weekly-report-improvement"] {
            XCTAssertTrue(app.revealTextBody(identifier, in: reportScroll, maxMoves: 20), "L08 MAX content: \(identifier)")
            if identifier == "life-weekly-report-rate" {
                observedHeroRate = app.staticTexts[identifier].firstMatch.label
                XCTAssertTrue(observedHeroRate.hasSuffix("%"))
            }
            VisualAudit.capture("L08 MAX \(identifier)")
        }
        for identifier in ["life-weekly-report-comparison-current", "life-weekly-report-comparison-previous"] {
            XCTAssertTrue(app.revealTextBody(identifier, in: reportScroll, maxMoves: 20))
            XCTAssertTrue(app.staticTexts[identifier].firstMatch.label.hasSuffix("%"))
        }
        XCTAssertEqual(app.staticTexts["life-weekly-report-comparison-current"].firstMatch.label,
                       observedHeroRate)
        XCTAssertTrue(app.revealFullyVisible("life-weekly-report-comparison-trend", in: reportScroll, maxMoves: 20))
        XCTAssertTrue(app.images["life-weekly-report-comparison-trend"].firstMatch.exists)
        VisualAudit.capture("L08 MAX comparison values and trend")
        XCTAssertTrue(returnFromLifeDetail(named: "Weekly Report"))
        XCTAssertTrue(reportScroll.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.revealFullyVisible(
            "habit-heatmap",
            in: app.scrollViews.containing(.button, identifier: "habit-heatmap").firstMatch,
            maxMoves: 20
        ))
        app.buttons["habit-heatmap"].firstMatch.auditTap()
        XCTAssertTrue(app.navigationBars["Activity Detail"].waitForExistence(timeout: 5))
        let heatmapScroll = app.scrollViews["habit-heatmap-detail-scroll"].firstMatch
        XCTAssertTrue(heatmapScroll.waitForExistence(timeout: 5) && heatmapScroll.isHittable)
        for identifier in ["habit-heatmap-period", "habit-heatmap-total", "habit-heatmap-total-label",
                           "habit-heatmap-average", "habit-heatmap-streak", "habit-heatmap-active-days",
                           "habit-heatmap-map-title", "habit-heatmap-weekday-title"] {
            XCTAssertTrue(app.revealTextBody(identifier, in: heatmapScroll, maxMoves: 20), "L07 MAX content: \(identifier)")
            VisualAudit.capture("L07 MAX \(identifier)")
        }
        for day in 0..<7 {
            let identifier = "habit-heatmap-detail-grid-day-\(day)"
            XCTAssertTrue(app.revealTextBody(identifier, in: heatmapScroll, maxMoves: 20))
            XCTAssertFalse(app.staticTexts[identifier].firstMatch.label.isEmpty)
        }
        for identifier in ["habit-heatmap-detail-legend-less", "habit-heatmap-detail-legend-more"] {
            XCTAssertTrue(app.revealTextBody(identifier, in: heatmapScroll, maxMoves: 20))
        }
        VisualAudit.capture("L07 MAX grid and legend")
        for day in 0..<7 {
            let identifier = "habit-heatmap-weekday-count-\(day)"
            XCTAssertTrue(app.revealTextBody(identifier, in: heatmapScroll, maxMoves: 20))
            XCTAssertNotNil(Int(app.staticTexts[identifier].firstMatch.label))
        }
        VisualAudit.capture("L07 MAX weekday values")
        XCTAssertTrue(returnFromLifeDetail(named: "Activity Detail"))
        XCTAssertTrue(heatmapScroll.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)[AXID.lifeHeroProgress].firstMatch.waitForExistence(timeout: 5))
    }

    private func returnFromLifeDetail(named route: String) -> Bool {
        let named = app.navigationBars[route].buttons["Life"].firstMatch
        if named.exists && named.isHittable {
            named.auditTap()
            return true
        }
        let floating = app.buttons.matching(identifier: "BackButton").allElementsBoundByIndex
            .filter { $0.exists && $0.isHittable }
        guard floating.count == 1 else { return false }
        floating[0].auditTap()
        return true
    }

    private func captureLifeAuditScroll(_ route: String) {
        VisualAudit.capture("\(route) initial viewport")
        guard let scroll = app.scrollViews.allElementsBoundByIndex.last(where: { $0.isHittable }) else {
            XCTFail("UNVERIFIED: \(route) has no visible scroll container")
            return
        }
        for index in 1...5 {
            scroll.swipeUp()
            VisualAudit.capture("\(route) lower viewport \(index) of 5")
        }
        for _ in 0..<5 { scroll.swipeDown() }
        VisualAudit.capture("\(route) returned upper viewport")
    }

    private func createScheduledHabit(
        named name: String,
        frequencyID: String,
        startsOnFirstCompletion: Bool = false
    ) {
        XCTAssertTrue(app.openLifeNewHabitForm(), "New Habit form should open for \(name)")
        let nameField = app.textFields[AXID.habitFormName].firstMatch
        XCTAssertTrue(app.fillTextInput(AXID.habitFormName, with: name))
        _ = app.dismissKeyboardIfPresent()
        XCTAssertTrue(app.scrollToElementInPrimaryFormIfNeeded(frequencyID, maxSwipes: 6), "Frequency option should be reachable")
        app.descendants(matching: .any)[frequencyID].firstMatch.auditTap()

        if startsOnFirstCompletion {
            XCTAssertTrue(app.scrollToElementInPrimaryFormIfNeeded("habit-interval-stepper", maxSwipes: 6))
            let intervalStepper = app.descendants(matching: .any)["habit-interval-stepper"].firstMatch
            XCTAssertTrue(intervalStepper.waitForExistence(timeout: 5), "Recurring form should expose its day interval")
            XCTAssertTrue(intervalStepper.label.contains("7"), "Recurring habit should use the default seven-day interval")
            XCTAssertTrue(app.scrollToElementInPrimaryFormIfNeeded("habit-interval-start-point", maxSwipes: 6))
            app.descendants(matching: .any)["habit-interval-start-point"].firstMatch.auditTap()
            let firstCompletion = app.buttons["First Completion"].firstMatch
            XCTAssertTrue(firstCompletion.waitForExistence(timeout: 5), "First Completion should be available as a start point")
            firstCompletion.auditTap()
            let startHint = app.staticTexts["Schedule starts after the first completion"].firstMatch
            let form = app.collectionViews.firstMatch
            for _ in 0..<6 where !startHint.exists {
                form.swipeUp()
            }
            XCTAssertTrue(startHint.waitForExistence(timeout: 5),
                          "Recurring habit should wait for its first completion")
        }

        // The sheet's navigation buttons leave the AX tree while its Form is scrolled.
        // Restore the form's top before looking for Save.
        let saveButton = app.buttons[AXID.habitFormSave].firstMatch
        let form = app.collectionViews.firstMatch
        XCTAssertTrue(form.exists, "\(name) form should expose its scroll container")
        for _ in 0..<6 where !saveButton.exists {
            form.swipeDown()
        }
        XCTAssertTrue(saveButton.waitForExistence(timeout: 5), "\(name) Save action should return at the top of the form")
        saveButton.auditTap()
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: nameField)
        waitForExpectations(timeout: 5)
        if startsOnFirstCompletion {
            XCTAssertTrue(app.scrollToHittableElementIfNeeded("life-upcoming-toggle", maxSwipes: 8))
            app.buttons["life-upcoming-toggle"].firstMatch.auditTap()
        }
        XCTAssertTrue(app.descendants(matching: .any)[AXID.lifeHabitRow(name)].firstMatch.waitForExistence(timeout: 8),
                      "\(name) should appear on the Life list")
        if startsOnFirstCompletion {
            app.buttons["life-upcoming-toggle"].firstMatch.auditTap()
        }
    }

    private func attachLifeScreenshot(_ name: String) {
        VisualAudit.capture(name)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func ensureLifeRoot() {
        let hero = app.descendants(matching: .any)[AXID.lifeHeroProgress].firstMatch
        if hero.exists || hero.waitForExistence(timeout: 8) {
            return
        }

        navigateToLife()
        XCTAssertTrue(hero.waitForExistence(timeout: 10), "Life hero should exist after returning to the root tab")
    }

    private func openActionsMenu(for habitName: String) {
        ensureLifeRoot()
        if habitName == "Morning Stretch" {
            let completedToggle = app.buttons["life-completed-toggle"].firstMatch
            XCTAssertTrue(app.scrollToHittableElementIfNeeded("life-completed-toggle", maxSwipes: 8))
            completedToggle.auditTap()
        }
        XCTAssertTrue(
            app.openLifeHabitActions(named: habitName, maxSwipes: 8),
            "\(habitName) actions menu should be reachable"
        )
    }

    private func openHistory(for habitName: String) {
        openActionsMenu(for: habitName)

        let historyButton = app.descendants(matching: .any)[AXID.lifeHabitActionHistory].firstMatch
        XCTAssertTrue(historyButton.waitForExistence(timeout: 5), "History action should appear from the habit actions menu")
        historyButton.auditTap()
    }
}
