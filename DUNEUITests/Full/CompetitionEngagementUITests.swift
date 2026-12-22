@preconcurrency import XCTest
import UIKit

@MainActor
final class CompetitionEngagementUITests: SeededUITestBaseCase {
    override var initialTabSelectionArgument: String? {
        name.contains("SystemNotification") ? "wellness" : "today"
    }

    override var uiScenario: LaunchScenario? {
        name.contains("Notification") ? .notificationRoutingSeeded : super.uiScenario
    }

    override var additionalLaunchArguments: [String] {
        var arguments = [
            "--competition-fixture", "--ui-disable-animations", "-morningBriefingDisabled", "YES",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        if name.contains("Connected") || name.contains("Standing") || name.contains("WorkoutCompletion") || name.contains("LeagueSettings") || name.contains("Denied") {
            arguments.append("--competition-connected")
        }
        if name.contains("Notification") { arguments.append("--ui-competition-notification") }
        if name.contains("SystemNotification") {
            arguments += ["--ui-open-notification-title", "Workout League Route Fixture"]
        }
        if name.contains("Denied") { arguments.append("--competition-reminder-denied") }
        if name.contains("Reminder") {
            arguments += ["--competition-reminders-persist", "--competition-reminders-reset"]
        }
        return arguments
    }

    private func target(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func reveal(_ id: String, scrollID: String = "dashboard-root-scroll") -> XCUIElement {
        let element = target(id)
        XCTAssertTrue(element.waitForExistence(timeout: 12), "Missing \(id)")
        if !element.isHittable {
            XCTAssertTrue(app.revealFullyVisible(id, in: app.scrollViews[scrollID].firstMatch, maxMoves: 14))
        }
        return element
    }

    private func capture(_ name: String) {
        addScreenshotAttachment(named: name)
    }

    private func back(to identifier: String) {
        let rail = app.buttons["BackButton"].firstMatch
        let back = rail.exists && rail.isHittable ? rail : app.navigationBars.buttons.firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5) && back.isHittable)
        back.tap()
        XCTAssertTrue(target(identifier).waitForExistence(timeout: 12), "Back should return to \(identifier)")
    }

    private func assertSelectedTab(_ title: String) {
        let tab = app.tabBars.buttons[title].firstMatch
        if tab.exists && tab.isHittable {
            XCTAssertTrue(tab.isSelected, "Expected \(title) to remain selected")
        }
    }

    private func openSettingsGameCenter(fromToday: Bool = true) {
        let settings = target(fromToday ? AXID.dashboardToolbarSettings : "app-tab-toolbar-settings")
        XCTAssertTrue(settings.waitForExistence(timeout: 8))
        settings.tap()
        openSettingsCategory("settings-hub-game-center")
        XCTAssertTrue(target("settings-game-center-connection").waitForExistence(timeout: 8))
    }

    private func tapReminderSwitch(_ element: XCUIElement) {
        // The native switch's AX frame spans its label. Tap its visible trailing thumb.
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
    }

    private func assertToggleValue(_ element: XCUIElement, _ value: String) {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", value), object: element
        )
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 8), .completed)
    }

    private func assertConnection(_ expected: String) {
        let status = target("settings-game-center-connection")
        let predicate = NSPredicate { _, _ in
            status.label.contains(expected) || (status.value as? String) == expected
                || self.app.staticTexts[expected].exists
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: nil)], timeout: 8), .completed)
    }

    func testTodayInvitationDismissPersistsForSameWeek() {
        let invitation = reveal("today-competition-invitation")
        capture("competition-engagement-today-invitation")
        reveal("today-competition-dismiss").tap()
        XCTAssertTrue(invitation.waitForNonExistence(timeout: 5))

        var relaunch = launchConfiguration
        relaunch.resetState = false
        relaunch.shouldSeedMockData = false
        relaunch.scenario = .empty
        launchApp(with: relaunch)
        let ready = NSPredicate { _, _ in
            self.target(AXID.dashboardHeroCondition).exists || self.target("dashboard-empty-state").exists
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: ready, object: nil)], timeout: 15), .completed)
        XCTAssertFalse(target("today-competition-invitation").exists)
    }

    func testTodayInvitationOpensExistingLeague() {
        _ = reveal("today-competition-invitation")
        let join = target("today-competition-join")
        XCTAssertTrue(app.revealFullyVisible("today-competition-join", in: app.scrollViews["dashboard-root-scroll"].firstMatch, maxMoves: 8))
        capture("competition-engagement-today-invitation")
        join.tap()
        XCTAssertTrue(target("competition-connect").waitForExistence(timeout: 12))
        assertSelectedTab("Today")
        capture("competition-engagement-today-to-league")
        back(to: "today-competition-join")
        assertSelectedTab("Today")
        capture("competition-navigation-today-invitation-back")
        var relaunch = launchConfiguration
        relaunch.resetState = false
        relaunch.shouldSeedMockData = false
        relaunch.scenario = .empty
        launchApp(with: relaunch)
        _ = reveal("today-competition-invitation")
    }

    func testTodayStandingOpensExistingLeague() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPad league is read-only and has no saved participation fixture")
        let standing = reveal("today-competition-standing")
        XCTAssertTrue(target("competition-engagement-rank").waitForExistence(timeout: 8))
        capture("competition-engagement-today-standing")
        standing.tap()
        XCTAssertTrue(target("competition-event-weekly").waitForExistence(timeout: 12))
        assertSelectedTab("Today")
        capture("competition-navigation-today-standing-league")
        back(to: "today-competition-standing")
        assertSelectedTab("Today")
        capture("competition-navigation-today-standing-back")
    }

    func testTodayConnectedLeagueDetailStack() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "Saved participation fixture is iPhone-only")
        reveal("today-competition-standing").tap()
        XCTAssertTrue(target("competition-event-weekly").waitForExistence(timeout: 12))
        let world = target("competition-world")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("competition-world", maxSwipes: 8))
        world.tap()
        XCTAssertTrue(target("competition-scope-world").waitForExistence(timeout: 8))
        assertSelectedTab("Today")
        capture("competition-navigation-today-world")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("competition-rank-1", maxSwipes: 8))
        target("competition-rank-1").tap()
        XCTAssertTrue(target("competition-rank-detail").waitForExistence(timeout: 8))
        capture("competition-navigation-today-rank")
        back(to: "competition-scope-world")
        back(to: "competition-event-weekly")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("competition-score", maxSwipes: 8))
        target("competition-score").tap()
        XCTAssertTrue(target("competition-score-summary").waitForExistence(timeout: 8))
        capture("competition-navigation-today-score")
        back(to: "competition-event-weekly")
        target("competition-settings").tap()
        XCTAssertTrue(target("competition-disconnect").waitForExistence(timeout: 8))
        capture("competition-navigation-today-settings")
        back(to: "competition-event-weekly")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("competition-badges", maxSwipes: 8))
        target("competition-badges").tap()
        XCTAssertTrue(target("seasonal-mission-hub").waitForExistence(timeout: 8))
        capture("competition-navigation-today-badges")
        back(to: "competition-event-weekly")
        back(to: "today-competition-standing")
        assertSelectedTab("Today")
    }

    func testSettingsDisconnectedOpensLeague() {
        openSettingsGameCenter()
        XCTAssertTrue(target("competition-weekly-reminders-toggle").waitForExistence(timeout: 8))
        assertConnection("Disconnected")
        XCTAssertFalse(target("competition-weekly-reminders-toggle").isEnabled)
        capture("competition-engagement-settings-disconnected")
        target("settings-game-center-open-league").tap()
        XCTAssertTrue(target("competition-connect").waitForExistence(timeout: 12))
        capture("competition-navigation-today-settings-league")
        back(to: "settings-game-center-connection")
        capture("competition-navigation-today-settings-back")
    }

    func testWellnessSettingsOpensLeagueAndReturns() {
        navigateToWellness()
        openSettingsGameCenter(fromToday: false)
        target("settings-game-center-open-league").tap()
        XCTAssertTrue(target("competition-connect").waitForExistence(timeout: 12))
        assertSelectedTab("Wellness")
        capture("competition-navigation-wellness-settings-league")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("competition-badges", maxSwipes: 8))
        target("competition-badges").tap()
        XCTAssertTrue(target("seasonal-mission-hub").waitForExistence(timeout: 8))
        back(to: "competition-connect")
        back(to: "settings-game-center-connection")
        capture("competition-navigation-wellness-settings-back")
    }

    func testNotificationHubOpensLeagueAndReturns() {
        target(AXID.dashboardToolbarNotifications).tap()
        XCTAssertTrue(target(AXID.notificationHubScreen).waitForExistence(timeout: 8))
        let title = app.staticTexts["Workout League Route Fixture"].firstMatch
        let inbox = target(AXID.notificationHubScreen)
        for _ in 0..<12 where !title.exists || !title.isHittable {
            inbox.swipeUp()
        }
        XCTAssertTrue(title.exists && title.isHittable)
        title.tap()
        XCTAssertTrue(target("competition-connect").waitForExistence(timeout: 12))
        assertSelectedTab("Today")
        capture("competition-navigation-inbox-league")
        back(to: AXID.notificationHubScreen)
        for _ in 0..<12 where !title.exists || !title.isHittable {
            inbox.swipeUp()
        }
        XCTAssertTrue(title.exists && title.isHittable)
        let row = app.buttons.containing(.staticText, identifier: "Workout League Route Fixture").firstMatch
        XCTAssertTrue(row.exists)
        XCTAssertFalse(row.label.contains("Unread"))
        capture("competition-navigation-inbox-back")
        back(to: "dashboard-root-scroll")
    }

    func testSystemNotificationOpensLeagueInActiveTab() {
        XCTAssertTrue(target("competition-connect").waitForExistence(timeout: 15))
        assertSelectedTab("Wellness")
        capture("competition-navigation-notification-wellness")
        back(to: AXID.wellnessHeroScore)
        assertSelectedTab("Wellness")
        capture("competition-navigation-notification-wellness-back")
    }

    func testSettingsConnectedReminderTogglePersists() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPad league is read-only and has no saved participation fixture")
        openSettingsGameCenter()
        let toggle = target("competition-weekly-reminders-toggle")
        XCTAssertTrue(toggle.waitForExistence(timeout: 8))
        XCTAssertTrue(toggle.isEnabled)
        assertConnection("Connected")
        XCTAssertEqual(toggle.value as? String, "0")
        tapReminderSwitch(toggle)
        assertToggleValue(toggle, "1")
        capture("competition-engagement-settings-reminders-on")

        var relaunch = launchConfiguration
        relaunch.resetState = false
        relaunch.additionalArguments.removeAll { $0 == "--competition-reminders-reset" }
        launchApp(with: relaunch)
        openSettingsGameCenter()
        let persisted = target("competition-weekly-reminders-toggle")
        XCTAssertTrue(persisted.waitForExistence(timeout: 8))
        XCTAssertEqual(persisted.value as? String, "1")
        tapReminderSwitch(persisted)
        assertToggleValue(persisted, "0")
        capture("competition-engagement-settings-reminders-off")
    }

    func testSettingsSearchOpensGameCenter() {
        let settings = target(AXID.dashboardToolbarSettings)
        XCTAssertTrue(settings.waitForExistence(timeout: 8))
        settings.tap()
        target("settings-hub-search").tap()
        let field = app.textFields["settings-search-field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Game Center")
        let result = target("settings-search-result-game-center")
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        result.tap()
        XCTAssertTrue(target("settings-game-center-connection").waitForExistence(timeout: 8))
        capture("competition-engagement-settings-search")
    }

    func testLeagueSettingsReminderMatchesGameCenterSettings() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPad league is read-only")
        reveal("today-competition-standing").tap()
        XCTAssertTrue(target("competition-event-weekly").waitForExistence(timeout: 12))
        let leagueSettings = target("competition-settings")
        XCTAssertTrue(leagueSettings.waitForExistence(timeout: 8))
        leagueSettings.tap()
        let leagueToggle = target("competition-weekly-reminders-toggle")
        XCTAssertTrue(leagueToggle.waitForExistence(timeout: 8))
        if !leagueToggle.isHittable {
            XCTAssertTrue(app.scrollToHittableElementIfNeeded("competition-weekly-reminders-toggle", maxSwipes: 8))
        }
        XCTAssertEqual(leagueToggle.value as? String, "0")
        tapReminderSwitch(leagueToggle)
        assertToggleValue(leagueToggle, "1")
        capture("competition-engagement-league-settings-reminders-on")
        var relaunch = launchConfiguration
        relaunch.resetState = false
        relaunch.additionalArguments.removeAll { $0 == "--competition-reminders-reset" }
        launchApp(with: relaunch)
        openSettingsGameCenter()
        XCTAssertEqual(target("competition-weekly-reminders-toggle").value as? String, "1")
    }

    func testDeniedReminderShowsNativeSettingsAction() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPad league is read-only")
        openSettingsGameCenter()
        let toggle = target("competition-weekly-reminders-toggle")
        XCTAssertTrue(toggle.waitForExistence(timeout: 8) && toggle.isEnabled)
        tapReminderSwitch(toggle)
        let openSystemSettings = target("competition-weekly-reminders-open-settings")
        XCTAssertTrue(openSystemSettings.waitForExistence(timeout: 8))
        assertToggleValue(toggle, "1")
        capture("competition-engagement-reminder-denied")
        openSystemSettings.tap()
        let systemSettings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        XCTAssertTrue(systemSettings.wait(for: .runningForeground, timeout: 10))
    }

    private func revealWorkoutControl(_ identifier: String, maxSwipes: Int = 10) -> Bool {
        let control = target(identifier)
        let container = app.scrollViews["workout-session-controls"].firstMatch
        guard container.waitForExistence(timeout: 5) else { return false }
        for _ in 0..<maxSwipes {
            let containerFrame = container.frame
            let viewport = containerFrame.intersection(app.windows.firstMatch.frame).insetBy(dx: 8, dy: 8)
            if control.exists {
                let midpoint = CGPoint(x: control.frame.midX, y: control.frame.midY)
                if viewport.contains(midpoint) && control.isHittable { return true }
                let delta = midpoint.y - viewport.midY
                let travel = min(max(abs(delta), 20), containerFrame.height * 0.25) / max(containerFrame.height, 1)
                let startY: CGFloat = delta < 0 ? 0.3 : 0.7
                let endY = startY + (delta < 0 ? travel : -travel)
                container.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: startY))
                    .press(forDuration: 0.05, thenDragTo: container.coordinate(
                        withNormalizedOffset: CGVector(dx: 0.5, dy: endY)
                    ), withVelocity: .slow, thenHoldForDuration: 0.2)
            } else {
                container.swipeUp(velocity: .slow)
            }
        }
        return control.exists && control.isHittable
    }

    func testWorkoutCompletionShowsCurrentLeagueStanding() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPad league is read-only and has no saved participation fixture")
        navigateToActivity()
        target(AXID.activityToolbarAdd).tap()
        XCTAssertTrue(target(AXID.pickerRootList).waitForExistence(timeout: 8))
        XCTAssertTrue(app.fillTextInput(AXID.pickerSearchField, with: "Bench Press"))
        let searchDone = app.buttons["picker-search-done"].firstMatch
        if searchDone.isHittable { searchDone.tap() }
        let detailID = AXID.pickerExerciseDetailButton("barbell-bench-press")
        XCTAssertTrue(app.scrollToHittablePickerElementIfNeeded(detailID, maxSwipes: 8))
        target(detailID).tap()
        XCTAssertTrue(target(AXID.exerciseDetailScreen).waitForExistence(timeout: 8))
        target(AXID.exerciseDetailStart).tap()
        XCTAssertTrue(target(AXID.exerciseStartScreen).waitForExistence(timeout: 8))
        target(AXID.exerciseStartButton).tap()
        XCTAssertTrue(target(AXID.workoutSessionScreen).waitForExistence(timeout: 10))
        let complete = app.buttons[AXID.workoutSessionCompleteSet].firstMatch
        XCTAssertTrue(complete.waitForExistence(timeout: 5))
        if !complete.isEnabled {
            for id in ["+2.5", "+1"] {
                XCTAssertTrue(revealWorkoutControl(id))
                app.buttons[id].firstMatch.tap()
            }
        }
        if !complete.isHittable {
            XCTAssertTrue(revealWorkoutControl(AXID.workoutSessionCompleteSet))
        }
        XCTAssertTrue(complete.isEnabled && complete.isHittable)
        complete.tap()
        let lastSet = app.scrollViews["workout-session-last-set-sheet"].firstMatch
        if lastSet.waitForExistence(timeout: 5) {
            let finish = app.buttons["workout-session-finish"].firstMatch
            XCTAssertTrue(finish.waitForExistence(timeout: 5) && finish.isHittable)
            finish.tap()
        } else {
            let done = app.buttons[AXID.workoutSessionDone].firstMatch
            let controls = app.scrollViews["workout-session-controls"].firstMatch
            for _ in 0..<8 where !(done.exists && done.isHittable) {
                controls.swipeDown(velocity: .slow)
            }
            XCTAssertTrue(done.waitForExistence(timeout: 8) && done.isEnabled && done.isHittable)
            done.tap()
        }
        XCTAssertTrue(target("workout-completion-sheet").waitForExistence(timeout: 10))
        let summary = reveal("workout-completion-competition", scrollID: "workout-completion-scroll")
        XCTAssertTrue(summary.exists)
        let rank = target("competition-engagement-rank")
        XCTAssertTrue(rank.waitForExistence(timeout: 8))
        XCTAssertTrue(rank.label.contains("440 pts") && rank.label.contains("Rank 8"))
        capture("competition-engagement-workout-completion")
    }
}
