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
            XCTAssertTrue(app.scrollToHittableElementIfNeeded(identifier, maxSwipes: 12))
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
