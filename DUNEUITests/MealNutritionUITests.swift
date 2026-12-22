@preconcurrency import XCTest

@MainActor
final class MealNutritionUITests: UITestBaseCase {
    override var initialTabSelectionArgument: String? { "life" }
    override var additionalLaunchArguments: [String] {
        var arguments = [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-morningBriefingDisabled", "YES",
            "--ui-test-meal-capture", "--ui-test-meal-glucose", "--ui-test-meal-health"
        ]
        if name.contains("testCaptureUnavailable") {
            arguments.append("--ui-test-meal-capture-unavailable")
        }
        if name.contains("testHealthExportAndPending") {
            arguments.append("--ui-test-meal-health-fail")
        }
        if name.contains("testLabelUnknownBasisRequiresConfirmation") {
            arguments.append("--ui-test-meal-capture-unknown-basis")
        }
        return arguments
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func reveal(_ identifier: String) -> XCUIElement {
        if !app.scrollToHittableElementIfNeeded(identifier, maxSwipes: 8, timeoutPerCheck: 0.5) {
            XCTAssertTrue(app.scrollToHittableElementIfNeeded(identifier, maxSwipes: 8, direction: .down,
                                                              timeoutPerCheck: 0.5), "\(identifier) must be reachable")
        }
        return element(identifier)
    }

    private func tap(_ identifier: String) {
        reveal(identifier).tap()
    }

    private func finishInput() {
        guard app.keyboards.firstMatch.exists else { return }
        let done = app.buttons["meal-item-keyboard-done"].firstMatch
        if done.exists && done.isHittable {
            done.tap()
        } else {
            _ = app.dismissKeyboardIfPresent()
        }
    }

    private func enter(_ identifier: String, _ value: String) {
        _ = reveal(identifier)
        XCTAssertTrue(app.fillTextInput(identifier, with: value), "\(identifier) should accept \(value)")
        finishInput()
    }

    private func addMeal() {
        navigateToLife()
        tap("life-meal-add")
        XCTAssertTrue(element("meal-editor-save").waitForExistence(timeout: 5))
    }

    private func enterManualFood() {
        tap("meal-editor-manual")
        XCTAssertTrue(element("meal-item-name").waitForExistence(timeout: 5))
        enter("meal-item-name", "Synthetic oats")
        enter("meal-item-amount", "150")
        enter("meal-item-energy", "200")
        enter("meal-item-carbs", "30")
        enter("meal-item-protein", "6")
        enter("meal-item-fat", "5")
    }

    private func saveMeal() {
        let save = element("meal-editor-save")
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))
    }

    private func assertMeal(_ name: String, energy: String? = nil) {
        let row = reveal("life-meal-record")
        XCTAssertTrue(row.label.contains(name), "Saved record should include \(name): \(row.label)")
        if let energy { XCTAssertTrue(row.label.contains(energy), "Saved record should include \(energy): \(row.label)") }
    }

    func testManualMealCreateEditDelete() {
        addMeal()
        XCTAssertFalse(element("meal-editor-save").isEnabled)
        addScreenshotAttachment(named: "meal-life-editor-empty")
        enterManualFood()
        addScreenshotAttachment(named: "meal-life-manual-nutrition")
        tap("meal-item-confirm")
        saveMeal()
        assertMeal("Synthetic oats", energy: "300 kcal")
        addScreenshotAttachment(named: "meal-life-saved")

        tap("life-meal-record")
        tap("meal-editor-item")
        XCTAssertEqual(element("meal-item-name").value as? String, "Synthetic oats")
        XCTAssertEqual(element("meal-item-amount").value as? String, "150")
        enter("meal-item-amount", "200")
        tap("meal-item-confirm")
        saveMeal()
        assertMeal("Synthetic oats", energy: "400 kcal")
        addScreenshotAttachment(named: "meal-life-edited")

        tap("life-meal-record")
        tap("meal-editor-delete")
        let confirm = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", "Delete meal", "meal-editor-delete")).allElementsBoundByIndex.first
        XCTAssertTrue(confirm?.exists == true)
        confirm?.tap()
        XCTAssertTrue(element("life-meal-empty").waitForExistence(timeout: 5))
        XCTAssertFalse(element("life-meal-record").exists)
        addScreenshotAttachment(named: "meal-life-deleted")
    }

    func testCancelManualMeal() {
        addMeal()
        tap("meal-editor-manual")
        enter("meal-item-name", "Discarded food")
        tap("meal-item-confirm")
        tap("meal-editor-cancel")
        XCTAssertTrue(app.buttons["Discard"].waitForExistence(timeout: 5))
        app.buttons["Discard"].tap()
        XCTAssertTrue(element("life-meal-empty").waitForExistence(timeout: 5))
        XCTAssertFalse(element("life-meal-record").exists)
        addScreenshotAttachment(named: "meal-life-discarded")
    }

    func testCatalogFoodFavoriteAndRecent() {
        addMeal()
        tap("meal-editor-search")
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("nonsensezz")
        XCTAssertTrue(element("meal-search-empty").waitForExistence(timeout: 8))
        addScreenshotAttachment(named: "meal-search-empty")
        if let clear = app.buttons.matching(NSPredicate(format: "label == %@", "Clear text")).allElementsBoundByIndex.first,
           clear.isHittable {
            clear.tap()
        } else {
            search.typeKey("a", modifierFlags: .command)
            search.typeText(XCUIKeyboardKey.delete.rawValue)
        }
        let match = element("meal-search-result")
        XCTAssertTrue(match.waitForExistence(timeout: 30))
        addScreenshotAttachment(named: "meal-search-catalog")
        match.tap()
        XCTAssertTrue(element("meal-item-name").waitForExistence(timeout: 5))
        let selectedName = element("meal-item-name").value as? String ?? ""
        XCTAssertFalse(selectedName.isEmpty)
        enter("meal-item-amount", "100")
        tap("meal-item-favorite")
        XCTAssertTrue(element("meal-item-favorite").label.contains("Remove favorite"))
        addScreenshotAttachment(named: "meal-item-catalog-favorite")
        tap("meal-item-confirm")
        saveMeal()
        assertMeal(selectedName)
        addScreenshotAttachment(named: "meal-life-catalog-saved")

        addMeal()
        tap("meal-editor-search")
        XCTAssertTrue(element("meal-search-favorite").waitForExistence(timeout: 5))
        XCTAssertTrue(element("meal-search-favorite").label.contains(selectedName))
        XCTAssertTrue(element("meal-search-recent").waitForExistence(timeout: 5))
        XCTAssertTrue(element("meal-search-recent").label.contains(selectedName))
        addScreenshotAttachment(named: "meal-search-favorite-recents")
        tap("meal-search-favorite")
        XCTAssertTrue(element("meal-item-name").waitForExistence(timeout: 5))
        XCTAssertEqual(element("meal-item-name").value as? String, selectedName)
        tap("meal-item-favorite")
        XCTAssertTrue(element("meal-item-favorite").label.contains("Add favorite"))
        tap("meal-item-confirm")
    }

    func testUSDAPackInstallRemove() {
        exerciseCatalogPack("meal-pack-food-us", attachment: "meal-food-pack-usda")
    }

    func testKoreanProductPackInstallRemove() {
        exerciseCatalogPack("meal-pack-food-products", attachment: "meal-food-pack-products")
    }

    private func exerciseCatalogPack(_ identifier: String, attachment: String) {
        addMeal()
        tap("meal-editor-search")
        tap("meal-search-packs")
        let pack = reveal(identifier)
        XCTAssertTrue(pack.waitForExistence(timeout: 5))
        let initial = pack.label.contains("Remove")
        if initial {
            pack.tap()
            XCTAssertTrue(waitForLabel(pack, containing: "Install", timeout: 60))
        }
        addScreenshotAttachment(named: "\(attachment)-available")
        pack.tap()
        XCTAssertTrue(waitForLabel(pack, containing: "Remove", timeout: 90))
        addScreenshotAttachment(named: "\(attachment)-installed")
        pack.tap()
        XCTAssertTrue(waitForLabel(pack, containing: "Install", timeout: 90))
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        XCTAssertTrue(element("meal-search-packs").waitForExistence(timeout: 5))
    }

    func testWellnessSummaryDayAndWeek() {
        addMeal()
        enterManualFood()
        tap("meal-item-confirm")
        saveMeal()
        navigateToWellness()
        tap("wellness-meal-summary")
        XCTAssertTrue(element("meal-nutrition-score-pending").waitForExistence(timeout: 5))
        XCTAssertEqual(element("meal-summary-energy").label, "300")
        addScreenshotAttachment(named: "meal-wellness-day")
        XCTAssertTrue(waitForLabel(element("meal-nutrition-recorded-days"), containing: "1/1"))
        app.buttons["7 days"].tap()
        XCTAssertTrue(waitForLabel(element("meal-nutrition-recorded-days"), containing: "1/7"))
        XCTAssertEqual(element("meal-summary-energy").label, "300")
        addScreenshotAttachment(named: "meal-wellness-seven-days")
        app.buttons["Day"].tap()
        XCTAssertTrue(waitForLabel(element("meal-nutrition-recorded-days"), containing: "1/1"))
        XCTAssertTrue(element("meal-nutrition-score-pending").exists)
        tap("meal-nutrition-done")
        XCTAssertTrue(element("wellness-meal-summary").waitForExistence(timeout: 5))
    }

    func testCaptureUnavailableAndCameraFallback() {
        addMeal()
        tap("meal-editor-photo")
        XCTAssertTrue(element("meal-capture-photo").waitForExistence(timeout: 5))
        tap("meal-capture-camera")
        XCTAssertTrue(element("meal-capture-error").waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "meal-capture-camera-unavailable")
        tap("meal-capture-fixture")
        XCTAssertTrue(element("meal-capture-error").waitForExistence(timeout: 5))
        XCTAssertTrue(element("meal-capture-error").label.contains("unavailable on this device"))
        addScreenshotAttachment(named: "meal-capture-model-unavailable")
        tap("meal-capture-return-search")
        XCTAssertTrue(element("meal-editor-search").waitForExistence(timeout: 5))
    }

    func testCaptureEntryAndCancel() {
        addMeal()
        tap("meal-editor-photo")
        XCTAssertTrue(element("meal-capture-photo").waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "meal-capture-source")
        tap("meal-capture-photo")
        let cancel = app.buttons.matching(NSPredicate(format: "label == %@", "Cancel")).allElementsBoundByIndex.last
        XCTAssertTrue(cancel?.exists == true)
        cancel?.tap()
        XCTAssertTrue(element("meal-capture-photo").waitForExistence(timeout: 5))
        tap("meal-capture-cancel")
        XCTAssertTrue(element("meal-editor-photo").waitForExistence(timeout: 5))
        XCTAssertFalse(element("meal-editor-item").exists)
    }

    func testSyntheticPhotoCandidateReview() {
        addMeal()
        tap("meal-editor-photo")
        tap("meal-capture-fixture")
        XCTAssertTrue(element("meal-capture-review").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Synthetic rice"].exists)
        XCTAssertTrue(app.staticTexts["Amount unknown"].exists)
        addScreenshotAttachment(named: "meal-photo-candidate-review")
        tap("meal-capture-review")
        XCTAssertTrue(element("meal-editor-item").waitForExistence(timeout: 5))
        XCTAssertFalse(element("meal-editor-save").isEnabled)
        tap("meal-editor-item")
        XCTAssertEqual(element("meal-item-name").value as? String, "Synthetic rice")
        XCTAssertEqual(reveal("meal-item-review-evidence").label, "Synthetic grain photo")
        tap("meal-item-review-photo")
        XCTAssertTrue(element("meal-item-review-photo-done").waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "meal-photo-correction-source")
        tap("meal-item-review-photo-done")
        enter("meal-item-amount", "120")
        tap("meal-item-confirm")
        saveMeal()
        assertMeal("Synthetic rice")
        addScreenshotAttachment(named: "meal-photo-saved-partial")
    }

    func testSyntheticNutritionLabelReview() {
        addMeal()
        tap("meal-editor-label")
        tap("meal-capture-fixture")
        XCTAssertTrue(element("meal-capture-review").waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "meal-label-photo-review")
        tap("meal-capture-review")
        XCTAssertTrue(element("meal-item-name").waitForExistence(timeout: 5))
        XCTAssertEqual(element("meal-item-name").value as? String, "Sample yogurt")
        tap("meal-item-review-label-toggle")
        XCTAssertTrue(reveal("meal-item-review-label-text").label.contains("Calories 120 kcal"))
        addScreenshotAttachment(named: "meal-label-correction-source")
        tap("meal-item-review-label-toggle")
        enter("meal-item-amount", "150")
        let confirmBasis = app.switches["meal-item-confirm-basis"].firstMatch
        if confirmBasis.exists && confirmBasis.value as? String == "0" { confirmBasis.tap() }
        _ = reveal("meal-item-energy")
        XCTAssertEqual(element("meal-item-energy").value as? String, "120")
        addScreenshotAttachment(named: "meal-label-transcription")
        tap("meal-item-confirm")
        saveMeal()
        assertMeal("Sample yogurt", energy: "120 kcal")
        addScreenshotAttachment(named: "meal-label-saved")
    }

    func testSyntheticBarcodeUnknownProduct() {
        addMeal()
        tap("meal-editor-barcode")
        tap("meal-capture-fixture")
        XCTAssertTrue(element("meal-capture-review").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["8801234567893"].exists)
        addScreenshotAttachment(named: "meal-barcode-photo-review")
        tap("meal-capture-review")
        XCTAssertTrue(element("meal-search-empty").waitForExistence(timeout: 30))
        XCTAssertEqual(app.searchFields.firstMatch.value as? String, "8801234567893")
        addScreenshotAttachment(named: "meal-barcode-unregistered")
    }

    func testGlucoseFixtureReadback() {
        navigateToWellness()
        tap("wellness-meal-summary")
        tap("meal-glucose-load")
        XCTAssertTrue(element("meal-glucose-reading").waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "meal-glucose-measurements")
        tap("meal-glucose-reading")
        XCTAssertTrue(app.scrollToElementIfNeeded("meal-glucose-source", maxSwipes: 8))
        XCTAssertTrue(app.staticTexts["Synthetic glucose sensor"].firstMatch.exists)
        XCTAssertTrue(app.staticTexts["Test sensor"].firstMatch.exists)
        addScreenshotAttachment(named: "meal-glucose-source")
    }


    func testHealthImportDuplicate() {
        navigateToLife()
        tap("life-meal-import")
        tap("meal-health-load")
        XCTAssertTrue(element("meal-health-duplicate").waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Fixture Kitchen"].exists)
        XCTAssertTrue(app.staticTexts["Fixture Diary"].exists)
        addScreenshotAttachment(named: "meal-health-import-duplicates")

        tap("meal-health-duplicate")
        XCTAssertTrue(app.buttons["Import as separate meal"].waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "meal-health-import-duplicate-review")
        app.buttons["Cancel"].tap()
        XCTAssertFalse(app.staticTexts["Already imported"].exists)
        tap("meal-health-duplicate")
        XCTAssertTrue(app.buttons["Import as separate meal"].waitForExistence(timeout: 5))
        app.buttons["Import as separate meal"].tap()
        XCTAssertTrue(app.staticTexts["Already imported"].waitForExistence(timeout: 5))

        tap("meal-health-duplicate")
        XCTAssertTrue(app.buttons["Import as separate meal"].waitForExistence(timeout: 5))
        app.buttons["Import as separate meal"].tap()
        let imported = NSPredicate(format: "count == 2")
        let labels = app.staticTexts.matching(NSPredicate(format: "label == %@", "Already imported"))
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: imported, object: labels)], timeout: 5),
                       .completed)
        XCTAssertFalse(element("meal-health-duplicate").exists)
        addScreenshotAttachment(named: "meal-health-imported-both")
        app.buttons["Done"].tap()
        let records = app.buttons.matching(identifier: "life-meal-record")
        XCTAssertTrue(reveal("life-meal-record").label.contains("Fixture Oats"))
        XCTAssertEqual(records.count, 2)
        XCTAssertTrue(records.allElementsBoundByIndex.allSatisfy { $0.label.contains("180 kcal") })
        addScreenshotAttachment(named: "meal-health-import-life-readback")
    }

    func testHealthExportSuccessful() {
        addMeal()
        enterManualFood()
        tap("meal-item-confirm")
        let toggle = reveal("meal-editor-health-export")
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "1")
        addScreenshotAttachment(named: "meal-health-export-option")
        saveMeal()
        assertMeal("Synthetic oats", energy: "300 kcal")
        XCTAssertFalse(element("life-meal-pending").exists)
        addScreenshotAttachment(named: "meal-health-export-saved")
    }

    func testHealthExportAndPending() {
        addMeal()
        enterManualFood()
        tap("meal-item-confirm")
        let toggle = reveal("meal-editor-health-export")
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "1")
        saveMeal()
        assertMeal("Synthetic oats", energy: "300 kcal")
        tap("life-meal-pending")
        XCTAssertTrue(element("meal-health-sync").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Synthetic oats"].exists)
        addScreenshotAttachment(named: "meal-health-sync-pending")
        tap("meal-health-sync")
        XCTAssertTrue(app.staticTexts["Health sync is incomplete. Check permissions and retry."].waitForExistence(timeout: 5))
        XCTAssertTrue(element("meal-health-sync").isEnabled)
        XCTAssertTrue(app.staticTexts["Synthetic oats"].exists)
        addScreenshotAttachment(named: "meal-health-sync-failed")
        app.buttons["Done"].tap()
        XCTAssertTrue(element("life-meal-pending").waitForExistence(timeout: 5))
        assertMeal("Synthetic oats", energy: "300 kcal")
    }

    func testAmountUnknownUnitAndMealKind() {
        addMeal()
        tap("meal-editor-manual")
        enter("meal-item-name", "Unknown portion drink")
        let unknown = reveal("meal-item-unknown")
        XCTAssertEqual(unknown.value as? String, "1")
        unknown.tap()
        XCTAssertEqual(unknown.value as? String, "0")
        XCTAssertEqual(element("meal-item-amount").value as? String, "100")
        tap("meal-item-unit")
        XCTAssertTrue(app.buttons["mL"].waitForExistence(timeout: 5))
        app.buttons["mL"].tap()
        XCTAssertTrue(element("meal-item-unit").label.contains("mL")
                      || (element("meal-item-unit").value as? String)?.contains("mL") == true)
        unknown.tap()
        XCTAssertEqual(unknown.value as? String, "1")
        tap("meal-item-confirm")
        let kind = reveal("meal-editor-kind")
        kind.tap()
        XCTAssertTrue(app.buttons["Lunch"].waitForExistence(timeout: 5))
        app.buttons["Lunch"].tap()
        XCTAssertTrue(kind.label.contains("Lunch") || (kind.value as? String)?.contains("Lunch") == true)
        saveMeal()
        let row = reveal("life-meal-record")
        XCTAssertTrue(row.label.contains("Lunch"))
        XCTAssertTrue(row.label.contains("Unknown portion drink"))
        row.tap()
        tap("meal-editor-item")
        XCTAssertEqual(reveal("meal-item-unknown").value as? String, "1")
        let unit = reveal("meal-item-unit")
        XCTAssertTrue(unit.label.contains("mL") || (unit.value as? String)?.contains("mL") == true)
        addScreenshotAttachment(named: "meal-unknown-portion-readback")
    }

    func testLabelUnknownBasisRequiresConfirmation() {
        addMeal()
        tap("meal-editor-label")
        tap("meal-capture-fixture")
        XCTAssertTrue(element("meal-capture-review").waitForExistence(timeout: 5))
        tap("meal-capture-review")
        XCTAssertTrue(element("meal-item-name").waitForExistence(timeout: 5))
        XCTAssertFalse(element("meal-item-confirm").isEnabled)
        enter("meal-item-amount", "150")
        enter("meal-item-basis", "150")
        let basis = reveal("meal-item-confirm-basis")
        XCTAssertEqual(basis.value as? String, "0")
        XCTAssertFalse(element("meal-item-confirm").isEnabled)
        addScreenshotAttachment(named: "meal-label-unknown-reference")
        basis.tap()
        XCTAssertEqual(basis.value as? String, "1")
        XCTAssertTrue(element("meal-item-confirm").isEnabled)
        tap("meal-item-confirm")
        saveMeal()
        assertMeal("Sample yogurt", energy: "120 kcal")
    }

    private func waitForLabel(_ element: XCUIElement, containing text: String, timeout: TimeInterval = 5) -> Bool {
        XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", text), object: element)],
                       timeout: timeout) == .completed
    }
}
