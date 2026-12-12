@preconcurrency import XCTest

@MainActor
final class LifeIntakeUITests: UITestBaseCase {
    override var initialTabSelectionArgument: String? { "life" }

    override var additionalLaunchArguments: [String] {
        ["--ui-test-intake", "-morningBriefingDisabled", "YES",
         "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func reveal(_ identifier: String) -> XCUIElement {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(identifier, maxSwipes: 12),
                      "\(identifier) should be reachable in Life")
        return element(identifier)
    }

    private func openIntake() {
        navigateToLife()
        XCTAssertTrue(app.scrollToElementIfNeeded("life-intake-summary", maxSwipes: 12),
                      "Intake summary should be in the Life Quick Journal")
    }

    func testSelectedDateSummaryAndEmptyGoalAreVisible() throws {
        openIntake()
        XCTAssertTrue(element("life-journal-date").exists,
                      "Intake summary should share the Quick Journal selected date")
        XCTAssertTrue(element("life-intake-summary").exists)
        addScreenshotAttachment(named: "life-design-map-intake-empty-summary")

        reveal("life-intake-goals").tap()
        XCTAssertTrue(app.textFields["life-intake-water-goal"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.textFields["life-intake-caffeine-limit"].firstMatch.exists)
        addScreenshotAttachment(named: "life-design-map-intake-unset-goals")
        XCTAssertTrue(app.fillTextInput("life-intake-water-goal", with: "2000"))
        _ = app.dismissKeyboardIfPresent()
        let save = app.buttons["life-intake-save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        let water = element("life-intake-water")
        XCTAssertTrue(water.waitForExistence(timeout: 5))
        XCTAssertTrue(water.label.contains("2,000"))
        addScreenshotAttachment(named: "life-design-map-intake-water-goal")
    }

    func testAddWaterHistorySourceAndUndo() throws {
        openIntake()
        reveal("life-intake-add").tap()
        XCTAssertTrue(element("life-intake-kind").waitForExistence(timeout: 5))
        XCTAssertTrue(element("life-intake-time-mode").exists)
        XCTAssertTrue(app.fillTextInput("life-intake-amount", with: "250"),
                      "Water quantity should accept millilitres")
        addScreenshotAttachment(named: "life-design-map-intake-water-form")
        _ = app.dismissKeyboardIfPresent()
        let save = app.buttons["life-intake-save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertTrue(save.isEnabled)
        save.tap()
        let water = element("life-intake-water")
        XCTAssertTrue(water.waitForExistence(timeout: 5))
        XCTAssertTrue(water.label.contains("250"))
        addScreenshotAttachment(named: "life-design-map-intake-water-saved")

        reveal("life-intake-history").tap()
        XCTAssertTrue(element("life-intake-history-list").waitForExistence(timeout: 5))
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "life-intake-record-")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "The saved water entry should appear in history")
        XCTAssertTrue(row.label.contains("250"), "History should show the recorded amount")
        XCTAssertTrue(row.label.contains("iPhone"), "History should identify the originating device")
        addScreenshotAttachment(named: "life-design-map-intake-history-source")

        XCTAssertTrue(element("life-intake-undo").waitForExistence(timeout: 5),
                      "The saved entry should offer undo")
        element("life-intake-undo").tap()
        let removed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: row)
        XCTAssertEqual(XCTWaiter.wait(for: [removed], timeout: 5), .completed,
                       "Undo should remove the newly saved entry from history")
        addScreenshotAttachment(named: "life-design-map-intake-undone")
    }

    func testCancelDeletionThenConfirmAndRestoreIntake() {
        openIntake()
        reveal("life-intake-add").tap()
        XCTAssertTrue(app.fillTextInput("life-intake-amount", with: "250"))
        _ = app.dismissKeyboardIfPresent()
        let save = app.buttons["life-intake-save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        reveal("life-intake-history").tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "life-intake-record-")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let delete = app.buttons["life-intake-delete"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        let confirmation = app.alerts.firstMatch
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "life-design-map-intake-delete")
        confirmation.buttons["Cancel"].tap()
        XCTAssertTrue(delete.waitForExistence(timeout: 5),
                      "Cancel should keep the entry open for editing")
        delete.tap()
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.buttons["Delete intake"].tap()
        XCTAssertTrue(element("life-intake-history-list").waitForExistence(timeout: 5))
        XCTAssertFalse(row.exists)
        reveal("life-intake-undo").tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
    }

    func testCaffeineTimeSelectionAndDailyCard() throws {
        if ProcessInfo.processInfo.environment["DUNE_VISUAL_AUDIT_FOLD"] == "1" {
            VisualAudit.capture("FOLD:openFlat L01 before opening intake")
        }
        openIntake()
        reveal("life-intake-add").tap()

        let kind = app.segmentedControls["life-intake-kind"].firstMatch
        let caffeine = kind.buttons["Caffeine"]
        XCTAssertTrue(caffeine.waitForExistence(timeout: 5))
        caffeine.tap()

        let time = app.segmentedControls["life-intake-time-mode"].firstMatch
        XCTAssertTrue(time.buttons["Earlier"].exists)
        time.buttons["Earlier"].tap()
        XCTAssertTrue(element("life-intake-datetime").waitForExistence(timeout: 5))
        VisualAudit.capture("L14 caffeine earlier time form")
        addScreenshotAttachment(named: "life-design-map-intake-caffeine-earlier")
        time.buttons["Now"].tap()

        XCTAssertTrue(app.fillTextInput("life-intake-amount", with: "75"))
        _ = app.dismissKeyboardIfPresent()
        let save = app.buttons["life-intake-save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()

        let card = reveal("life-intake-caffeine")
        XCTAssertTrue(card.label.contains("75"))
        XCTAssertTrue(card.label.contains("Last at"))
        VisualAudit.capture("L01 saved caffeine total and last time")
        addScreenshotAttachment(named: "life-design-map-intake-caffeine-saved")

        reveal("life-intake-history").tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "life-intake-record-")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("Caffeine"))
        XCTAssertTrue(row.label.contains("75"))
        XCTAssertTrue(row.label.contains("iPhone"))
        VisualAudit.capture("L15 caffeine amount time and source")
        addScreenshotAttachment(named: "life-design-map-intake-caffeine-history")
    }
}
