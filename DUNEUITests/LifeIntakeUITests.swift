@preconcurrency import XCTest

@MainActor
private extension XCUIApplication {
    func finishIntakeInput() {
        guard keyboards.firstMatch.exists else { return }
        let done = buttons["life-intake-keyboard-done"].firstMatch
        if done.waitForExistence(timeout: 2), done.isHittable {
            done.tap()
        } else {
            let hide = keyboards.buttons.matching(
                NSPredicate(format: "label IN %@", ["키보드 가리기", "Hide Keyboard", "Dismiss Keyboard"])
            ).firstMatch
            guard hide.exists, hide.isHittable else {
                XCTFail("No accessible way to dismiss the intake keyboard")
                return
            }
            hide.tap()
        }
        XCTAssertTrue(keyboards.firstMatch.waitForNonExistence(timeout: 3))
    }

    func includeCoffeeInWater() {
        let toggle = switches["life-intake-coffee-include-water"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        let control = toggle.switches.firstMatch
        (control.exists ? control : toggle).tap()
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1'"), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 3), .completed)
    }
}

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

    private func waitForWaterLabel(containing expected: String) -> Bool {
        let water = element("life-intake-water")
        let condition = NSPredicate(format: "label CONTAINS %@", expected)
        return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: condition, object: water)],
                              timeout: 5) == .completed
    }

    func testQuickWaterProgressAndUndo() {
        navigateToLife()
        if ProcessInfo.processInfo.environment["DUNE_VISUAL_AUDIT_FOLD"] == "1" {
            VisualAudit.capture("FOLD:openFlat L01 before opening intake")
        }
        XCTAssertTrue(app.scrollToElementIfNeeded("life-intake-summary", maxSwipes: 12))
        let water = element("life-intake-water")
        XCTAssertTrue(water.waitForExistence(timeout: 5))
        XCTAssertTrue(water.label.contains("No water recorded"), "Empty water state should be explicit")
        VisualAudit.capture("L01 empty water and quick actions")
        addScreenshotAttachment(named: "life-design-map-intake-water-empty")

        reveal("life-intake-goals").tap()
        XCTAssertTrue(app.textFields["life-intake-water-goal"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.fillTextInput("life-intake-water-goal", with: "2000"))
        _ = app.dismissKeyboardIfPresent()
        let save = app.buttons["life-intake-save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertTrue(waitForWaterLabel(containing: "2,000"), "The goal should appear on the water card")

        let small = reveal("life-intake-water-250")
        let large = element("life-intake-water-500")
        XCTAssertTrue(large.waitForExistence(timeout: 5))
        XCTAssertTrue(small.isHittable && large.isHittable)
        XCTAssertGreaterThanOrEqual(small.frame.height, 56)
        XCTAssertGreaterThanOrEqual(large.frame.height, 56)
        let gap = max(large.frame.minX - small.frame.maxX, large.frame.minY - small.frame.maxY)
        XCTAssertGreaterThanOrEqual(gap, 9, "Quick water buttons need distinct touch targets")
        small.tap()
        XCTAssertTrue(waitForWaterLabel(containing: "250 mL"))
        XCTAssertTrue(water.label.contains("2,000"))
        XCTAssertTrue(water.label.contains("13%"), "250 of 2,000 mL should display rounded progress")
        VisualAudit.capture("L01 water 250 of 2000")
        addScreenshotAttachment(named: "life-design-map-intake-water-250")

        reveal("life-intake-water-500").tap()
        XCTAssertTrue(waitForWaterLabel(containing: "750 mL"))
        XCTAssertTrue(water.label.contains("38%"), "750 of 2,000 mL should display rounded progress")
        VisualAudit.capture("L01 water 750 of 2000")
        addScreenshotAttachment(named: "life-design-map-intake-water-750")

        reveal("life-intake-undo").tap()
        XCTAssertTrue(waitForWaterLabel(containing: "250 mL"), "Undo should remove the latest 500 mL entry")
        VisualAudit.capture("L01 water after undo")
        addScreenshotAttachment(named: "life-design-map-intake-water-after-undo")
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
        let sourceName = app.isIPadLayout ? "iPad" : "iPhone"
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
        XCTAssertTrue(row.label.contains(sourceName),
                      "History should identify the originating device")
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
        let sourceName = app.isIPadLayout ? "iPad" : "iPhone"
        reveal("life-intake-caffeine-add").tap()

        let kind = app.segmentedControls["life-intake-kind"].firstMatch
        let caffeine = kind.buttons["Caffeine"]
        XCTAssertTrue(caffeine.waitForExistence(timeout: 5))
        XCTAssertTrue(caffeine.isSelected, "The caffeine shortcut should open the form in caffeine mode")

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
        XCTAssertTrue(row.label.contains(sourceName))
        VisualAudit.capture("L15 caffeine amount time and source")
        addScreenshotAttachment(named: "life-design-map-intake-caffeine-history")
    }

    func testCoffeeDetailsFavoriteHistoryEditAndUndo() {
        openIntake()
        reveal("life-intake-history").tap()
        XCTAssertTrue(element("life-intake-history-list").waitForExistence(timeout: 5))
        let add = app.buttons["life-intake-sheet-add"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()

        let kind = app.segmentedControls["life-intake-kind"].firstMatch
        XCTAssertTrue(kind.waitForExistence(timeout: 5))
        kind.buttons["Caffeine"].tap()
        XCTAssertTrue(reveal("life-intake-amount").exists)
        XCTAssertTrue(app.fillTextInput("life-intake-amount", with: "125", clearExisting: false))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        addScreenshotAttachment(named: "life-design-map-coffee-keyboard")
        app.finishIntakeInput()
        XCTAssertTrue(reveal("life-intake-coffee-volume").exists)
        XCTAssertTrue(app.fillTextInput("life-intake-coffee-volume", with: "300", clearExisting: false))
        app.finishIntakeInput()
        app.includeCoffeeInWater()
        XCTAssertTrue(app.fillTextInput("life-intake-coffee-name", with: "Test coffee", clearExisting: false))
        app.finishIntakeInput()
        reveal("life-intake-coffee-favorite-save").tap()
        XCTAssertTrue(element("life-intake-coffee-favorites").waitForExistence(timeout: 5),
                      "The saved coffee should be available as a favorite")
        XCTAssertTrue(reveal("life-intake-amount").isHittable)
        reveal("life-intake-coffee-step-plus").tap()
        XCTAssertEqual(app.textFields["life-intake-amount"].firstMatch.value as? String, "130")
        reveal("life-intake-coffee-favorites").tap()
        app.buttons["life-intake-coffee-favorite-125"].firstMatch.tap()
        XCTAssertEqual(app.textFields["life-intake-amount"].firstMatch.value as? String, "125",
                       "Selecting a favorite should restore its caffeine amount")
        XCTAssertEqual(app.textFields["life-intake-coffee-volume"].firstMatch.value as? String, "300",
                       "Selecting a favorite should restore its drink volume")
        VisualAudit.capture("L14 coffee custom mg volume water inclusion and favorite")
        addScreenshotAttachment(named: "life-design-map-intake-coffee-details")

        let save = app.buttons["life-intake-save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(element("life-intake-history-list").waitForExistence(timeout: 5))
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "life-intake-record-")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("125"))
        XCTAssertTrue(row.label.contains("300"))
        XCTAssertTrue(row.label.contains("Included in water"))
        VisualAudit.capture("L15 saved coffee with mg volume and water inclusion")
        addScreenshotAttachment(named: "life-design-map-intake-coffee-history")

        row.tap()
        XCTAssertTrue(app.textFields["life-intake-amount"].firstMatch.waitForExistence(timeout: 5))
        reveal("life-intake-coffee-step-plus").tap()
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertTrue(element("life-intake-history-list").waitForExistence(timeout: 5))
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("130"), "Editing should replace the coffee amount")
        reveal("life-intake-undo").tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("125"), "Undo should restore the prior coffee amount")
    }

    func testHistoryBackDiscardsEditedCoffeeWithoutClosingSheet() {
        openIntake()
        reveal("life-intake-history").tap()
        XCTAssertTrue(element("life-intake-history-list").waitForExistence(timeout: 5))
        app.buttons["life-intake-sheet-add"].firstMatch.tap()
        let kind = app.segmentedControls["life-intake-kind"].firstMatch
        XCTAssertTrue(kind.waitForExistence(timeout: 5))
        kind.buttons["Caffeine"].tap()
        XCTAssertTrue(app.fillTextInput("life-intake-amount", with: "85"))
        app.finishIntakeInput()
        app.buttons["life-intake-save"].firstMatch.tap()

        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "life-intake-record-")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        reveal("life-intake-coffee-step-plus").tap()
        XCTAssertEqual(app.textFields["life-intake-amount"].firstMatch.value as? String, "90")
        let back = app.buttons["life-intake-sheet-back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.tap()
        let discard = app.alerts.buttons["life-intake-discard-confirm"].firstMatch
        XCTAssertTrue(discard.waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "life-coffee-discard")
        discard.tap()
        XCTAssertTrue(element("life-intake-history-list").waitForExistence(timeout: 5),
                      "Back should return to history within the sheet")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("85"), "Discard must preserve the saved record")
        let close = app.buttons["life-intake-sheet-close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        close.tap()
        XCTAssertTrue(element("life-intake-summary").waitForExistence(timeout: 5))
    }
}

@MainActor
final class LifeIntakeKoreanUITests: UITestBaseCase {
    override var initialTabSelectionArgument: String? { "life" }

    override var additionalLaunchArguments: [String] {
        var arguments = ["--ui-test-intake", "-morningBriefingDisabled", "YES",
                         "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        if name.contains("testKoreanHistoryBackIsNavigationRatherThanBodyPart") {
            arguments += ["--ui-test-theme", "redBreath", "--ui-test-style", "dark"]
        }
        return arguments
    }

    func testKoreanHistoryBackIsNavigationRatherThanBodyPart() {
        navigateToLife()
        let fold = ProcessInfo.processInfo.environment["DUNE_VISUAL_AUDIT_FOLD"] == "1"
        if fold { VisualAudit.capture("FOLD:closed L01 coffee entry") }
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("life-intake-history", maxSwipes: 12))
        app.buttons["life-intake-history"].firstMatch.tap()
        XCTAssertTrue(app.buttons["life-intake-sheet-add"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["life-intake-sheet-add"].firstMatch.tap()
        let back = app.buttons["life-intake-sheet-back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertEqual(back.label, "섭취 내역으로 돌아가기")
        let caffeine = app.segmentedControls["life-intake-kind"].buttons["카페인"].firstMatch
        XCTAssertTrue(caffeine.waitForExistence(timeout: 5))
        let waterKind = app.segmentedControls["life-intake-kind"].buttons["물"].firstMatch
        let amount = app.textFields["life-intake-amount"].firstMatch
        let save = app.buttons["life-intake-save"].firstMatch
        XCTAssertTrue(app.fillTextInput("life-intake-amount", with: "250", clearExisting: false))
        app.finishIntakeInput()
        caffeine.tap()
        XCTAssertFalse(save.isEnabled, "Water volume must never become a caffeine dose")
        XCTAssertNotEqual(amount.value as? String, "250")
        VisualAudit.capture("L14 coffee independent empty dose")
        addScreenshotAttachment(named: "life-coffee-empty-dose")
        let plus = app.buttons["life-intake-coffee-step-plus"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 5))
        XCTAssertTrue(app.fillTextInput("life-intake-amount", with: "75", clearExisting: false))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        app.finishIntakeInput()
        plus.tap()
        XCTAssertEqual(app.textFields["life-intake-amount"].firstMatch.value as? String, "80")
        XCTAssertTrue(app.fillTextInput("life-intake-coffee-volume", with: "300", clearExisting: false))
        app.finishIntakeInput()
        app.includeCoffeeInWater()
        waterKind.tap()
        XCTAssertEqual(amount.value as? String, "250")
        VisualAudit.capture("L14 coffee restored water")
        addScreenshotAttachment(named: "life-coffee-restored-water")
        caffeine.tap()
        XCTAssertEqual(amount.value as? String, "80")
        XCTAssertEqual(app.textFields["life-intake-coffee-volume"].firstMatch.value as? String, "300")
        XCTAssertEqual(app.switches["life-intake-coffee-include-water"].firstMatch.value as? String, "1")
        VisualAudit.capture("L14 coffee 80 mg 300 mL")
        addScreenshotAttachment(named: "life-coffee-ko-add")
        app.buttons["life-intake-save"].firstMatch.tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "life-intake-record-")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("80") && row.label.contains("300") && row.label.contains("수분에 포함"))
        VisualAudit.capture("L15 coffee history")
        addScreenshotAttachment(named: "life-coffee-ko-history")
        row.tap()
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertEqual(back.label, "섭취 내역으로 돌아가기")
        VisualAudit.capture("L14 coffee edit")
        addScreenshotAttachment(named: "life-coffee-ko-edit")
        if !fold {
            app.textFields["life-intake-amount"].firstMatch.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
            addScreenshotAttachment(named: "life-coffee-ko-edit-keyboard")
            app.finishIntakeInput()
        }
        if fold {
            VisualAudit.capture("FOLD:openFlat L14 coffee edit")
            XCTAssertTrue(back.waitForExistence(timeout: 5))
            XCTAssertEqual(app.textFields["life-intake-amount"].firstMatch.value as? String, "80")
        }
        back.tap()
        XCTAssertTrue(app.descendants(matching: .any)["life-intake-history-list"].firstMatch
            .waitForExistence(timeout: 5))
        if fold { VisualAudit.capture("L15 unfolded coffee history") }
        app.buttons["life-intake-sheet-close"].firstMatch.tap()
        let water = app.descendants(matching: .any)["life-intake-water"].firstMatch
        XCTAssertTrue(water.waitForExistence(timeout: 5))
        XCTAssertTrue(water.label.contains("300"))
    }

    func testKoreanWaterAndCaffeinePresentation() {
        navigateToLife()
        XCTAssertTrue(app.scrollToElementIfNeeded("life-intake-summary", maxSwipes: 12))
        let water = app.descendants(matching: .any)["life-intake-water"].firstMatch
        func checkWater(_ label: String, screenshot: String) {
            let condition = NSPredicate(format: "label CONTAINS %@", label)
            let expected = XCTNSPredicateExpectation(predicate: condition, object: water)
            XCTAssertEqual(XCTWaiter.wait(for: [expected], timeout: 5), .completed)
            addScreenshotAttachment(named: "life-design-map-intake-ko-\(screenshot)")
        }
        func tap(_ identifier: String) {
            XCTAssertTrue(app.scrollToHittableElementIfNeeded(identifier, maxSwipes: 6)
                || app.scrollToHittableElementIfNeeded(identifier, maxSwipes: 12, direction: .down))
            app.buttons[identifier].firstMatch.tap()
        }

        XCTAssertTrue(water.waitForExistence(timeout: 5))
        checkWater("아직 물 기록이 없어요", screenshot: "water-empty")
        tap("life-intake-water-250")
        checkWater("250 mL", screenshot: "water-250")
        tap("life-intake-undo")
        checkWater("아직 물 기록이 없어요", screenshot: "water-undone")

        tap("life-intake-caffeine-add")
        let kind = app.segmentedControls["life-intake-kind"].firstMatch
        XCTAssertTrue(kind.waitForExistence(timeout: 5))
        XCTAssertTrue(kind.buttons["물"].exists)
        XCTAssertTrue(kind.buttons["카페인"].isSelected)
        XCTAssertTrue(app.staticTexts["mg"].firstMatch.waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "life-design-map-intake-ko-caffeine-form")
    }
}

@MainActor
final class LifeCoffeeComparisonUITests: UITestBaseCase {
    override var initialTabSelectionArgument: String? { "life" }
    override var additionalLaunchArguments: [String] {
        ["--ui-test-intake", "--ui-test-coffee-comparison", "-morningBriefingDisabled", "YES",
         "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
    }

    func testCoffeeComparisonShowsBothVolumesAndCountsOnlyOneEntry() {
        navigateToLife()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("life-intake-goals", maxSwipes: 12))
        app.buttons["life-intake-goals"].firstMatch.tap()
        XCTAssertTrue(app.textFields["life-intake-water-goal"].firstMatch.waitForExistence(timeout: 5))
        let fold = ProcessInfo.processInfo.environment["DUNE_VISUAL_AUDIT_FOLD"] == "1"
        if fold {
            VisualAudit.capture("FOLD:closed L16 coffee goals")
            VisualAudit.capture("FOLD:openFlat L16 coffee goals")
        }
        addScreenshotAttachment(named: "life-coffee-ko-goals")
        let close = app.buttons["life-intake-sheet-close"].firstMatch
        close.tap()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("life-intake-compare", maxSwipes: 12))
        app.buttons["life-intake-compare"].firstMatch.tap()
        let apply = app.buttons["life-intake-compare-save"].firstMatch
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        if fold {
            VisualAudit.capture("L17 coffee comparison")
            VisualAudit.capture("FOLD:closed L17 coffee comparison")
        }
        addScreenshotAttachment(named: "life-coffee-ko-compare")
        let choices = app.switches.matching(NSPredicate(format: "identifier BEGINSWITH %@", "life-intake-include-"))
        XCTAssertTrue(choices.matching(NSPredicate(format: "label CONTAINS '300'")).firstMatch.exists)
        XCTAssertTrue(choices.matching(NSPredicate(format: "label CONTAINS '250'")).firstMatch.exists)
        apply.tap()
        XCTAssertTrue(app.buttons["life-intake-sheet-add"].firstMatch.waitForExistence(timeout: 5))
        if fold { VisualAudit.capture("L15 coffee excluded") }
        addScreenshotAttachment(named: "life-coffee-ko-excluded")
        close.tap()
        let water = app.descendants(matching: .any)["life-intake-water"].firstMatch
        XCTAssertTrue(water.waitForExistence(timeout: 5))
        XCTAssertTrue(water.label.contains("300"))
        let caffeine = app.descendants(matching: .any)["life-intake-caffeine"].firstMatch
        XCTAssertTrue(caffeine.label.contains("80"))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("life-intake-history", maxSwipes: 12))
        if fold {
            VisualAudit.capture("L01 coffee day totals")
            VisualAudit.capture("FOLD:openFlat L01 coffee day totals")
        }
        addScreenshotAttachment(named: "life-coffee-ko-summary")
    }
}

/// The trend fixture includes three recorded days in an isolated ledger.
@MainActor
final class LifeIntakeTrendsUITests: SeededUITestBaseCase {
    private let persistenceID = UUID().uuidString
    override var initialTabSelectionArgument: String? { "life" }
    override var additionalLaunchArguments: [String] {
        var arguments = ["--ui-test-intake", "--ui-test-intake-recent", "--ui-life-journal-fixture",
                         "--ui-life-journal-reset-pins", "-morningBriefingDisabled", "YES"]
        if name.contains("testPinnedHabitsAboveIntakeAndPinEditor") {
            arguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR",
                          "--ui-test-theme", "desertWarm", "--ui-test-style", "dark"]
        } else {
            arguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        }
        if name.contains("testRepeatedIntakePersistsAcrossRelaunchAndUndo") {
            arguments += ["--ui-test-intake-persistent-id", persistenceID]
        }
        return arguments
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func reveal(_ id: String) -> XCUIElement {
        let target = element(id)
        if !target.exists || !target.isHittable {
            let reached = app.scrollToHittableElementIfNeeded(id, maxSwipes: 6)
                || app.scrollToHittableElementIfNeeded(id, maxSwipes: 8, direction: .down)
            XCTAssertTrue(reached, "Could not reach \(id)")
        }
        return target
    }

    private func tap(_ id: String) {
        let button = reveal(id)
        XCTAssertTrue(button.isEnabled, "\(id) should be enabled")
        button.tap()
    }

    private func assertLabel(_ id: String, contains expected: String) {
        let target = element(id)
        XCTAssertTrue(target.waitForExistence(timeout: 5), "Missing \(id)")
        let predicate = NSPredicate(format: "label CONTAINS %@", expected)
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: target)],
                                     timeout: 5), .completed,
                       "\(id) should show \(expected), found \(target.label)")
    }

    private func capture(_ name: String) {
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "AX-" + name
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        addScreenshotAttachment(named: name)
    }

    private func selectThreeDaysAgo(in kind: String) {
        tap("life-intake-\(kind)")
        XCTAssertTrue(element("life-intake-trend").waitForExistence(timeout: 5))
        for _ in 0..<3 { tap("life-intake-trend-previous") }
    }

    func testPinnedHabitsAboveIntakeAndPinEditor() {
        navigateToLife()
        XCTAssertTrue(element("life-journal-no-pins").waitForExistence(timeout: 5))
        XCTAssertFalse(element("life-intake-duration-pin").exists)
        XCTAssertFalse(element("life-intake-duration-add").exists)
        capture("life-design-map-habit-pins-empty")

        func pin(named name: String) -> XCUIElement {
            let candidate = app.switches
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "life-journal-pin-"))
                .matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
            XCTAssertTrue(candidate.waitForExistence(timeout: 5))
            return candidate
        }

        func setPin(_ pin: XCUIElement, _ selected: Bool) {
            let expected = selected ? "1" : "0"
            if pin.value as? String == expected { return }
            let control = pin.switches.firstMatch
            let button = control.exists ? control : pin
            XCTAssertTrue(button.isHittable)
            button.tap()
            let changed = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "value == %@", expected), object: pin
            )
            XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 5), .completed)
        }

        func quickID(_ pin: XCUIElement) -> String {
            pin.identifier.replacingOccurrences(of: "life-journal-pin-", with: "life-journal-quick-")
        }

        tap("life-journal-pins")
        XCTAssertTrue(app.navigationBars["고정할 습관"].firstMatch.waitForExistence(timeout: 5))
        let stretchID = quickID(pin(named: "Morning Stretch"))
        let readID = quickID(pin(named: "Read"))
        XCTAssertEqual(pin(named: "Morning Stretch").value as? String, "0")
        XCTAssertEqual(pin(named: "Read").value as? String, "0")
        setPin(pin(named: "Read"), true)
        tap("life-journal-pins-cancel")

        XCTAssertTrue(element("life-journal-no-pins").waitForExistence(timeout: 5))
        XCTAssertFalse(element(readID).exists)

        tap("life-journal-pins")
        XCTAssertEqual(pin(named: "Read").value as? String, "0", "Cancel should discard draft selections")
        setPin(pin(named: "Morning Stretch"), true)
        capture("life-design-map-habit-pins-editor")
        tap("life-journal-pins-save")
        let stretch = reveal(stretchID)
        XCTAssertTrue(stretch.label.contains("Morning Stretch"))
        XCTAssertFalse(element(readID).exists)
        let caffeine = element("life-intake-caffeine")
        XCTAssertTrue(caffeine.waitForExistence(timeout: 5))
        XCTAssertLessThan(stretch.frame.maxY, caffeine.frame.minY, "The pinned habit belongs above intake cards")
        capture("life-design-map-habit-pins-one")

        tap("life-journal-pins")
        XCTAssertEqual(pin(named: "Morning Stretch").value as? String, "1")
        setPin(pin(named: "Read"), true)
        tap("life-journal-pins-save")
        let read = reveal(readID)
        XCTAssertTrue(read.label.contains("Read"))
        XCTAssertTrue(element(stretchID).exists)
        XCTAssertFalse(element("life-intake-duration-add").exists, "Duration habits use the same pinned list")
        XCTAssertLessThan(read.frame.maxY, caffeine.frame.minY, "All pins belong above intake")
        capture("life-design-map-habit-pins-multiple")

        tap(readID)
        XCTAssertTrue(element("life-quick-record-hero").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Read"].firstMatch.exists)
        tap("life-quick-record-cancel")
        XCTAssertTrue(element(readID).waitForExistence(timeout: 5))

        let caffeineWidth = reveal("life-intake-caffeine").frame.width
        let waterWidth = reveal("life-intake-water").frame.width
        XCTAssertEqual(caffeineWidth, waterWidth, accuracy: 2, "The intake cards retain equal widths")
        tap("life-journal-pins")
        XCTAssertEqual(pin(named: "Read").value as? String, "1")
        XCTAssertEqual(pin(named: "Morning Stretch").value as? String, "1")
        setPin(pin(named: "Read"), false)
        setPin(pin(named: "Morning Stretch"), false)
        tap("life-journal-pins-save")
        XCTAssertTrue(element("life-journal-no-pins").waitForExistence(timeout: 5))
        XCTAssertFalse(element(readID).exists)
        XCTAssertFalse(element(stretchID).exists)
        XCTAssertFalse(element("life-intake-duration-pin").exists)
        XCTAssertTrue(element("life-intake-caffeine").exists)
        XCTAssertTrue(element("life-intake-water").exists)

        for kind in ["caffeine", "water"] {
            tap("life-intake-\(kind)")
            XCTAssertTrue(element("life-intake-trend").waitForExistence(timeout: 5))
            tap("life-intake-sheet-close")
            XCTAssertTrue(element("life-journal-no-pins").waitForExistence(timeout: 5))
        }
    }

    func testWaterTrendPeriodsSelectedDayAndMissingDay() {
        navigateToLife()
        tap("life-intake-water")
        XCTAssertTrue(element("life-intake-trend").waitForExistence(timeout: 5))
        XCTAssertTrue(element("life-intake-trend-chart").exists)
        tap("life-intake-period-7")
        XCTAssertTrue(element("life-intake-period-7").isSelected)
        assertLabel("life-intake-trend-statistics", contains: "600")
        assertLabel("life-intake-trend-statistics", contains: "1 / 7")
        capture("life-design-map-water-trend-7-days")
        tap("life-intake-period-30")
        XCTAssertTrue(element("life-intake-period-30").isSelected)
        assertLabel("life-intake-trend-statistics", contains: "550")
        assertLabel("life-intake-trend-statistics", contains: "2 / 30")
        capture("life-design-map-water-trend-30-days")
        tap("life-intake-period-90")
        XCTAssertTrue(element("life-intake-period-90").isSelected)
        assertLabel("life-intake-trend-statistics", contains: "450")
        assertLabel("life-intake-trend-statistics", contains: "3 / 90")
        capture("life-design-map-water-trend-90-days")
        tap("life-intake-period-7")

        for _ in 0..<3 { tap("life-intake-trend-previous") }
        assertLabel("life-intake-trend-selected", contains: "600")
        assertLabel("life-intake-trend-selected", contains: "2,000")
        capture("life-design-map-water-trend-recorded-day")
        let records = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "life-intake-record-"))
        let entry = records.matching(NSPredicate(format: "label CONTAINS %@", "325")).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        XCTAssertTrue(entry.label.contains("iPhone"))
        _ = reveal(entry.identifier)
        capture("life-design-map-water-trend-recorded-history")
        tap("life-intake-trend-next")
        XCTAssertTrue(records.firstMatch.waitForNonExistence(timeout: 5), "A day without records should remain a gap")
        assertLabel("life-intake-trend-selected", contains: "No water recorded")
        capture("life-design-map-water-trend-missing-day")
        tap("life-intake-sheet-close")
        assertLabel("life-intake-water", contains: "No water recorded")
    }

    func testChartTapSelectsDayAndTrendAddReturnsToSelection() {
        navigateToLife()
        tap("life-intake-water")
        let chart = reveal("life-intake-trend-chart")
        let initial = chart.value as? String
        XCTAssertNotNil(initial, "The chart should expose its selected date")
        chart.tap()
        let changed = NSPredicate(format: "value != %@", initial ?? "")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: changed, object: chart)],
                                     timeout: 5), .completed,
                       "A chart tap should select another day")
        let tappedDate = chart.value as? String
        let dragStart = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.48))
        let dragEnd = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.72, dy: 0.48))
        dragStart.press(forDuration: 0.05, thenDragTo: dragEnd)
        let dragged = NSPredicate(format: "value != %@", tappedDate ?? "")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: dragged, object: chart)],
                                     timeout: 5), .completed,
                       "Horizontal chart scrubbing should select another day")
        let selectedDate = chart.value as? String
        XCTAssertNotNil(selectedDate)
        capture("life-design-map-water-trend-direct-selection")

        tap("life-intake-trend-add")
        XCTAssertTrue(element("life-intake-datetime").waitForExistence(timeout: 5))
        XCTAssertTrue(app.textFields["life-intake-amount"].firstMatch.exists)
        XCTAssertFalse(element("life-intake-save").isEnabled, "An empty amount cannot be saved")
        tap("life-intake-sheet-back")
        XCTAssertTrue(chart.waitForExistence(timeout: 5))
        XCTAssertEqual(chart.value as? String, selectedDate)
        tap("life-intake-sheet-close")
        XCTAssertTrue(element("life-journal-date").waitForExistence(timeout: 5))
    }

    func testCaffeineTrendPeriodsAndSelectedServing() {
        navigateToLife()
        tap("life-intake-caffeine")
        XCTAssertTrue(element("life-intake-trend").waitForExistence(timeout: 5))
        tap("life-intake-period-30")
        XCTAssertTrue(element("life-intake-period-30").isSelected)
        capture("life-design-map-caffeine-trend-30-days")
        tap("life-intake-period-90")
        tap("life-intake-period-7")
        for _ in 0..<3 { tap("life-intake-trend-previous") }
        assertLabel("life-intake-trend-selected", contains: "85")
        assertLabel("life-intake-trend-selected", contains: "Last at")
        assertLabel("life-intake-trend-selected", contains: "400")
        capture("life-design-map-caffeine-trend-recorded-day")
        let records = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "life-intake-record-"))
        let coffee = records.matching(NSPredicate(format: "label CONTAINS %@", "Test latte")).firstMatch
        XCTAssertTrue(coffee.waitForExistence(timeout: 5))
        XCTAssertTrue(coffee.label.contains("275"))
        XCTAssertTrue(coffee.label.contains("Included in water"))
        _ = reveal(coffee.identifier)
        capture("life-design-map-caffeine-trend-recorded-history")
        tap("life-intake-sheet-close")
        assertLabel("life-intake-caffeine", contains: "85")
    }

    func testRepeatWaterCreatesFreshEntryAndUndoRestoresReadback() {
        navigateToLife()
        assertLabel("life-intake-repeat-water", contains: "325")
        tap("life-intake-repeat-water")
        assertLabel("life-intake-water", contains: "325 mL")
        _ = reveal("life-intake-undo")
        capture("life-design-map-water-repeat-confirmation")
        tap("life-intake-history")
        let records = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "life-intake-record-"))
        let row = records.firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(records.count, 1)
        XCTAssertTrue(row.label.contains("325"))
        capture("life-design-map-water-repeat-history")
        tap("life-intake-undo")
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        tap("life-intake-sheet-close")
        assertLabel("life-intake-water", contains: "No water recorded")
        tap("life-intake-history")
        XCTAssertTrue(element("life-intake-history-list").waitForExistence(timeout: 5))
        XCTAssertFalse(records.firstMatch.exists)
        capture("life-design-map-water-repeat-undone")
    }

    func testRepeatCoffeeKeepsServingAndIncludedWaterAndUndoRestoresReadback() {
        navigateToLife()
        assertLabel("life-intake-repeat-caffeine", contains: "85")
        assertLabel("life-intake-repeat-caffeine", contains: "Test latte")
        tap("life-intake-repeat-caffeine")
        assertLabel("life-intake-caffeine", contains: "85")
        assertLabel("life-intake-water", contains: "275")
        tap("life-intake-history")
        let records = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "life-intake-record-"))
        let row = records.firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(records.count, 1)
        XCTAssertTrue(row.label.contains("Test latte"))
        XCTAssertTrue(row.label.contains("85"))
        XCTAssertTrue(row.label.contains("275"))
        XCTAssertTrue(row.label.contains("Included in water"))
        capture("life-design-map-coffee-repeat-history")
        tap("life-intake-undo")
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        tap("life-intake-sheet-close")
        assertLabel("life-intake-water", contains: "No water recorded")
        tap("life-intake-history")
        XCTAssertTrue(element("life-intake-history-list").waitForExistence(timeout: 5))
        XCTAssertFalse(records.firstMatch.exists)
    }

    func testRepeatedIntakePersistsAcrossRelaunchAndUndo() {
        navigateToLife()
        tap("life-intake-repeat-water")
        tap("life-intake-repeat-caffeine")
        assertLabel("life-intake-water", contains: "600 mL")
        assertLabel("life-intake-caffeine", contains: "85 mg")
        tap("life-intake-history")
        let records = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "life-intake-record-"))
        XCTAssertTrue(records.firstMatch.waitForExistence(timeout: 5))
        let originalIDs = Set(records.allElementsBoundByIndex.map(\.identifier))
        XCTAssertEqual(originalIDs.count, 2)
        capture("life-design-map-intake-persistent-first-save")

        // Relaunch the same private fixture file without retaining the process's in-memory ledger.
        launchApp()
        navigateToLife()
        assertLabel("life-intake-water", contains: "600 mL")
        assertLabel("life-intake-caffeine", contains: "85 mg")
        tap("life-intake-history")
        let reloadedRecords = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "life-intake-record-"))
        XCTAssertTrue(reloadedRecords.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(Set(reloadedRecords.allElementsBoundByIndex.map(\.identifier)), originalIDs)
        let water = reloadedRecords.matching(NSPredicate(format: "label CONTAINS %@", "325")).firstMatch
        XCTAssertTrue(water.exists)
        let coffee = reloadedRecords.matching(NSPredicate(format: "label CONTAINS %@", "Test latte")).firstMatch
        XCTAssertTrue(coffee.exists)
        XCTAssertTrue(coffee.label.contains("85"))
        XCTAssertTrue(coffee.label.contains("275"))
        XCTAssertTrue(coffee.label.contains("Included in water"))
        capture("life-design-map-intake-persistent-first-relaunch")
        tap("life-intake-sheet-close")

        tap("life-intake-repeat-caffeine")
        assertLabel("life-intake-water", contains: "875 mL")
        assertLabel("life-intake-caffeine", contains: "170 mg")
        tap("life-intake-undo")
        assertLabel("life-intake-water", contains: "600 mL")
        assertLabel("life-intake-caffeine", contains: "85 mg")

        launchApp()
        navigateToLife()
        assertLabel("life-intake-water", contains: "600 mL")
        assertLabel("life-intake-caffeine", contains: "85 mg")
        tap("life-intake-history")
        let finalRecords = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "life-intake-record-"))
        XCTAssertTrue(finalRecords.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(Set(finalRecords.allElementsBoundByIndex.map(\.identifier)), originalIDs,
                       "Undo must be persisted without changing the original records")
        capture("life-design-map-intake-persistent-undo-relaunch")
    }

    func testPastWaterRepeatRequiresTimeConfirmationAndAllowsCancel() {
        navigateToLife()
        selectThreeDaysAgo(in: "water")
        tap("life-intake-sheet-close")
        tap("life-intake-repeat-water")
        let input = app.textFields["life-intake-amount"].firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        XCTAssertEqual(input.value as? String, "325")
        XCTAssertTrue(element("life-intake-datetime").exists)
        XCTAssertTrue(element("life-intake-save").isEnabled)
        capture("life-design-map-water-repeat-past-confirmation")
        tap("life-intake-sheet-close")
        assertLabel("life-intake-water", contains: "600")

        tap("life-intake-repeat-water")
        tap("life-intake-save")
        assertLabel("life-intake-water", contains: "925")
        tap("life-intake-undo")
        assertLabel("life-intake-water", contains: "600")
    }

    func testPastCoffeeRepeatRequiresTimeConfirmationAndKeepsServing() {
        navigateToLife()
        selectThreeDaysAgo(in: "caffeine")
        tap("life-intake-sheet-close")
        tap("life-intake-repeat-caffeine")
        let input = app.textFields["life-intake-amount"].firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        XCTAssertEqual(input.value as? String, "85")
        XCTAssertEqual(app.textFields["life-intake-coffee-volume"].firstMatch.value as? String, "275")
        XCTAssertEqual(app.textFields["life-intake-coffee-name"].firstMatch.value as? String, "Test latte")
        XCTAssertEqual(app.switches["life-intake-coffee-include-water"].firstMatch.value as? String, "1")
        XCTAssertTrue(element("life-intake-datetime").exists)
        capture("life-design-map-coffee-repeat-past-confirmation")
        tap("life-intake-sheet-close")
        assertLabel("life-intake-caffeine", contains: "85")
        assertLabel("life-intake-water", contains: "600")
    }
}
