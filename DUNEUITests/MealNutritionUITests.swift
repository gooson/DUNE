@preconcurrency import XCTest

@MainActor
final class MealNutritionUITests: UITestBaseCase {
    override var initialTabSelectionArgument: String? { "life" }
    override var additionalLaunchArguments: [String] {
        var arguments = [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-morningBriefingDisabled", "YES",
            "--ui-test-meal-capture", "--ui-test-meal-glucose"
        ]
        if name.contains("testCaptureUnavailable") {
            arguments.append("--ui-test-meal-capture-unavailable")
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

    private func waitForLabel(_ element: XCUIElement, containing text: String, timeout: TimeInterval = 5) -> Bool {
        XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", text), object: element)],
                       timeout: timeout) == .completed
    }
}
