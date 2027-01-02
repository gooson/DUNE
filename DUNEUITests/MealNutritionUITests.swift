@preconcurrency import XCTest

@MainActor
final class MealNutritionUITests: UITestBaseCase {
    override var initialTabSelectionArgument: String? { "life" }
    override var additionalLaunchArguments: [String] {
        let koreanDark = name.contains("testKoreanDarkMealAndWellness")
        let koreanSource = name.contains("testKoreanDarkMealSource")
        let koreanReceipt = name.contains("testKoreanReceipt")
        let singleReceipt = name.contains("testKoreanSingleReceipt")
        let korean = koreanDark || koreanSource || koreanReceipt || singleReceipt
            || name.contains("testKoreanSaltBread") || name.contains("testKoreanPhoto")
        var arguments = [
            "-AppleLanguages", korean ? "(ko)" : "(en)",
            "-AppleLocale", korean ? "ko_KR" : "en_US",
            "-morningBriefingDisabled", "YES",
            "--ui-test-meal-glucose", "--ui-test-meal-health"
        ]
        if singleReceipt {
            arguments.append("--ui-test-meal-single-receipt")
        }
        let realSource = koreanSource || name.contains("testCaptureEntryAndCancel")
            || name.contains("testCaptureSourceInteractiveDismissal")
        if !realSource {
            arguments.append("--ui-test-meal-capture")
        }
        if koreanSource {
            arguments += ["--ui-test-style", "dark", "--ui-test-theme", "nacre"]
        }
        if name.contains("testKoreanDarkMealSourceLargeText") {
            arguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        if koreanReceipt {
            arguments.append("--ui-test-meal-receipt")
        }
        if name.contains("testMealHistory") {
            arguments.append("--ui-test-meal-history")
        }
        if name.contains("testKoreanPhotoMultiple") || name.contains("testCaptureLibraryImageReview") {
            arguments.append("--ui-test-meal-multiple-foods")
        } else if name.contains("testKoreanPhoto") {
            arguments.append("--ui-test-meal-suggestions")
        }
        if koreanDark {
            arguments += ["--ui-test-style", "dark", "--ui-test-theme", "desertWarm"]
        }
        if name.contains("testKoreanSaltBreadLegacy") {
            arguments.append("--ui-test-legacy-bread")
        }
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

    /// Identify the active native form using its own descendants. Behind a
    /// presented item sheet, the previous meal form may still be in XCTest's
    /// hierarchy and a generic scroll-container search can scroll that form.
    private func activeForm(containing identifier: String) -> XCUIElement? {
        let forms = app.collectionViews.allElementsBoundByIndex.reversed()
        if let form = forms.first(where: {
            $0.descendants(matching: .any)[identifier].exists && !$0.frame.isEmpty
        }) {
            return form
        }
        let anchor: String
        if identifier.hasPrefix("meal-item-") {
            anchor = "meal-item-name"
        } else if identifier.hasPrefix("meal-editor-") {
            anchor = "meal-editor-manual"
        } else if identifier.hasPrefix("meal-health-") {
            anchor = identifier == "meal-health-sync" ? "meal-health-sync" : "meal-health-load"
        } else {
            return nil
        }
        return forms.first { $0.descendants(matching: .any)[anchor].exists && !$0.frame.isEmpty }
    }

    private func reveal(_ identifier: String) -> XCUIElement {
        let target = element(identifier)
        if target.exists && target.isHittable { return target }

        var reachable = false
        if let form = activeForm(containing: identifier) {
            reachable = app.revealFullyVisible(identifier, in: form, maxMoves: 8, avoidingKeyboard: true)
        }
        if !reachable {
            reachable = app.scrollToHittableElementIfNeeded(identifier, maxSwipes: 8, timeoutPerCheck: 0.5)
                || app.scrollToHittableElementIfNeeded(identifier, maxSwipes: 8, direction: .down, timeoutPerCheck: 0.5)
        }
        if !reachable {
            captureMeal("meal-reveal-\(identifier)-failure")
            XCTFail("\(identifier) must be reachable")
        }
        return target
    }

    /// Native SwiftUI Form toggles expose the whole row as a Switch. Their
    /// actionable track is at the trailing end, outside the row center.
    private func setMealSwitch(_ identifier: String, to expected: Bool) {
        let row = reveal(identifier)
        if let form = activeForm(containing: identifier),
           !app.revealFullyVisible(identifier, in: form, maxMoves: 6, avoidingKeyboard: true) {
            captureMeal("meal-switch-\(identifier)-not-visible")
            XCTFail("\(identifier) switch row should be fully visible")
            return
        }
        let expectedValue = expected ? "1" : "0"
        let native = row.switches.firstMatch
        let control = native.exists && native.isHittable ? native : row
        if (row.value as? String) != expectedValue {
            let offset: CGFloat = control.frame.width > 100 ? 0.92 : 0.5
            control.coordinate(withNormalizedOffset: CGVector(dx: offset, dy: 0.5)).tap()
        }
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", expectedValue), object: row)
        if XCTWaiter.wait(for: [changed], timeout: 4) != .completed {
            captureMeal("meal-switch-\(identifier)-failure")
            XCTFail("\(identifier) should read back \(expectedValue), got \(String(describing: row.value))")
        }
    }

    private func tap(_ identifier: String) {
        reveal(identifier).tap()
    }

    private func finishInput() {
        guard app.keyboards.firstMatch.exists else { return }
        let done = app.buttons["meal-item-keyboard-done"].firstMatch
        if done.exists {
            // The keyboard toolbar can be visible before XCTest resolves its activation point.
            let window = app.windows.firstMatch
            let frame = done.frame
            if !frame.isEmpty, window.frame.contains(frame) {
                window.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: frame.midX - window.frame.minX,
                                         dy: frame.midY - window.frame.minY)).tap()
                return
            }
        }
        _ = app.dismissKeyboardIfPresent()
    }

    private func enter(_ identifier: String, _ value: String) {
        let field = reveal(identifier)
        let existingValue = field.value as? String ?? ""
        let clearExisting = !existingValue.isEmpty && existingValue != field.placeholderValue
        XCTAssertTrue(app.fillTextInput(identifier, with: value, clearExisting: clearExisting),
                      "\(identifier) should accept \(value)")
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

    func testMealHistoryRangesAndMetrics() {
        navigateToLife()
        XCTAssertTrue(reveal("life-meal-history").exists)
        let yesterday = element("life-meal-day-1")
        XCTAssertTrue(waitForLabel(yesterday, containing: "300"))
        XCTAssertTrue(waitForLabel(element("life-meal-average"), containing: "300"))
        captureMeal("meal-history-week-empty")

        tap("life-meal-span-30")
        XCTAssertTrue(element("life-meal-day-29").waitForExistence(timeout: 5))
        let slider = app.sliders["life-meal-day-slider"]
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        let selected = element("life-meal-selected-date")
        let initialDate = selected.label
        XCTAssertTrue(element("life-meal-record").exists)
        // A full drag across the track avoids the thumb covering the adjacent day.
        slider.adjust(toNormalizedSliderPosition: 0.5)
        XCTAssertTrue(element("life-meal-empty").waitForExistence(timeout: 5))
        XCTAssertNotEqual(selected.label, initialDate)
        XCTAssertFalse(element("life-meal-record").exists)
        tap("life-meal-day-1")
        XCTAssertTrue(waitForLabel(element("life-meal-record"), containing: "History oats"))
        captureMeal("meal-history-month")
        tap("life-meal-span-7")
        XCTAssertTrue(element("life-meal-day-29").waitForNonExistence(timeout: 5))
        for (metric, amount) in [(1, "45"), (2, "9"), (3, "7.5"), (0, "300")] {
            tap("life-meal-metric-\(metric)")
            XCTAssertTrue(waitForLabel(yesterday, containing: amount))
            XCTAssertTrue(waitForLabel(element("life-meal-average"), containing: amount))
        }
    }

    func testMealHistoryDayNavigation() {
        navigateToLife()
        tap("life-meal-day-0")
        let selectedDate = reveal("life-meal-selected-date")
        let today = selectedDate.label
        tap("life-meal-day-1")
        XCTAssertTrue(waitForLabel(element("life-meal-record"), containing: "History oats"))
        let yesterday = selectedDate.label
        XCTAssertNotEqual(yesterday, today)
        captureMeal("meal-history-yesterday")
        tap("life-meal-day-0")
        XCTAssertTrue(element("life-meal-empty").waitForExistence(timeout: 5))
        XCTAssertFalse(element("life-meal-record").exists)
        XCTAssertEqual(selectedDate.label, today)

        tap("life-meal-previous")
        XCTAssertTrue(waitForLabel(element("life-meal-record"), containing: "History oats"))
        XCTAssertEqual(selectedDate.label, yesterday)
        tap("life-meal-next")
        XCTAssertTrue(element("life-meal-empty").waitForExistence(timeout: 5))
        XCTAssertEqual(selectedDate.label, today)
        XCTAssertFalse(element("life-meal-next").isEnabled)
    }

    func testMealHistoryCalendar() {
        navigateToLife()
        tap("life-meal-history")
        tap("life-meal-archive-0")
        XCTAssertTrue(element("life-meal-empty").waitForExistence(timeout: 5))
        tap("life-meal-calendar")
        let picker = app.datePickers.matching(NSPredicate(format: "label == 'Meal date'")).firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now)!
        let day = yesterday.formatted(.dateTime.weekday(.wide).month(.wide).day().locale(Locale(identifier: "en_US")))
        picker.buttons[day].tap()
        captureMeal("meal-history-calendar")
        app.navigationBars.buttons["Done"].tap()
        XCTAssertTrue(picker.waitForNonExistence(timeout: 5))
        XCTAssertTrue(waitForLabel(element("life-meal-record"), containing: "History oats"))
    }

    func testMealHistoryRepeatAndReadBack() {
        navigateToLife()
        tap("life-meal-day-0")
        let today = reveal("life-meal-selected-date").label
        tap("life-meal-day-1")
        tap("life-meal-repeat")
        XCTAssertTrue(app.navigationBars["Add meal"].waitForExistence(timeout: 5))
        XCTAssertTrue(reveal("meal-editor-item").label.contains("History oats"))
        captureMeal("meal-history-repeat-editor")
        saveMeal()
        XCTAssertTrue(waitForLabel(element("life-meal-day-0"), containing: "300"))
        tap("life-meal-day-0")
        XCTAssertTrue(waitForLabel(element("life-meal-record"), containing: "History oats"))
        XCTAssertEqual(element("life-meal-selected-date").label, today)
        assertMeal("History oats", energy: "300 kcal")
        captureMeal("meal-history-repeat-saved")
        tap("life-meal-record")
        tap("meal-editor-item")
        XCTAssertEqual(element("meal-item-name").value as? String, "History oats")
        tap("meal-item-cancel")
        tap("meal-editor-cancel")
        tap("life-meal-day-1")
        assertMeal("History oats", energy: "300 kcal")
    }

    func testManualMealCreateEditDelete() {
        addMeal()
        XCTAssertFalse(element("meal-editor-save").isEnabled)
        captureMeal("meal-life-editor-empty")
        enterManualFood()
        captureMeal("meal-life-manual-nutrition")
        tap("meal-item-confirm")
        saveMeal()
        assertMeal("Synthetic oats", energy: "300 kcal")
        captureMeal("meal-life-saved")

        tap("life-meal-record")
        tap("meal-editor-item")
        XCTAssertEqual(element("meal-item-name").value as? String, "Synthetic oats")
        XCTAssertEqual(element("meal-item-amount").value as? String, "150")
        enter("meal-item-amount", "200")
        tap("meal-item-confirm")
        saveMeal()
        assertMeal("Synthetic oats", energy: "400 kcal")
        captureMeal("meal-life-edited")

        tap("life-meal-record")
        tap("meal-editor-delete")
        let confirm = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", "Delete meal", "meal-editor-delete")).allElementsBoundByIndex.first
        XCTAssertTrue(confirm?.exists == true)
        confirm?.tap()
        XCTAssertTrue(element("life-meal-empty").waitForExistence(timeout: 5))
        XCTAssertFalse(element("life-meal-record").exists)
        captureMeal("meal-life-deleted")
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
        captureMeal("meal-life-discarded")
    }

    private func searchSaltBread() {
        tap("meal-editor-search")
        let search = app.searchFields.firstMatch
        if !search.waitForExistence(timeout: 2) {
            let collapsed = app.buttons["검색"].firstMatch
            XCTAssertTrue(collapsed.waitForExistence(timeout: 5))
            collapsed.tap()
        }
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("소금빵")
        XCTAssertEqual(search.value as? String, "소금빵")
    }

    private var ediyaSaltBread: XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@ AND label CONTAINS %@",
                                         "meal-search-result", "소금빵", "이디야")).firstMatch
    }

    private func portionControl(_ identifier: String) -> XCUIElement {
        // The presenting meal has its own stepper behind the active portion sheet.
        let form = activeForm(containing: "meal-item-piece-energy") ?? activeForm(containing: "meal-item-piece-weight")
        let control = form?.buttons[identifier].firstMatch ?? app.buttons[identifier].firstMatch
        XCTAssertTrue(control.waitForExistence(timeout: 5))
        let top = app.navigationBars["음식과 분량"].frame.maxY
        if let form, control.frame.minY < top {
            let start = form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.44))
            let end = form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.68))
            start.press(forDuration: 0.1, thenDragTo: end)
        }
        XCTAssertTrue(control.isHittable)
        XCTAssertGreaterThanOrEqual(control.frame.minY, top)
        return control
    }

    private func addSaltBreadPiece() {
        addMeal()
        searchSaltBread()
        let bread = ediyaSaltBread
        XCTAssertTrue(bread.waitForExistence(timeout: 30))
        XCTAssertTrue(bread.label.contains("100 g"))
        XCTAssertTrue(bread.label.contains("318 kcal"))
        XCTAssertFalse(bread.label.contains("소금빵 소금빵"))
        captureMeal("meal-L28-ediya-search")
        bread.tap()
        XCTAssertTrue(element("meal-item-name").waitForExistence(timeout: 5))
        XCTAssertTrue(reveal("meal-item-use-pieces").label.contains("65 g"))
        tap("meal-item-use-pieces")
        XCTAssertEqual(reveal("meal-item-piece-weight").value as? String, "65")
        XCTAssertEqual(reveal("meal-item-pieces").value as? String, "1")
        let energy = reveal("meal-item-piece-energy")
        captureMeal("meal-L29-ediya-one-piece")
        XCTAssertTrue(waitForLabel(energy, containing: "206.7 kcal"))
    }

    private func assertBreadPortion(_ grams: String, energy: String) {
        let row = reveal("meal-editor-item")
        XCTAssertTrue(row.label.contains("소금빵"))
        XCTAssertTrue(row.label.contains("이디야"))
        XCTAssertTrue(row.label.contains(grams + " g"))
        XCTAssertTrue(row.label.contains(energy + " kcal"))
        XCTAssertEqual(element("meal-summary-energy").label, energy)
    }

    func testKoreanSaltBreadInvalidPortion() {
        addSaltBreadPiece()
        enter("meal-item-pieces", "1.2")
        XCTAssertFalse(element("meal-item-confirm").isEnabled)
        XCTAssertFalse(reveal("meal-item-catalog").isEnabled)
        XCTAssertEqual(reveal("meal-item-pieces").value as? String, "1.2")
        captureMeal("meal-L29-invalid-count")
        enter("meal-item-pieces", "2")
        XCTAssertTrue(element("meal-item-confirm").isEnabled)
        XCTAssertTrue(reveal("meal-item-catalog").isEnabled)
        tap("meal-item-catalog")
        XCTAssertTrue(element("meal-search-packs").waitForExistence(timeout: 5))
        app.buttons["취소"].firstMatch.tap()
        XCTAssertEqual(reveal("meal-item-pieces").value as? String, "2")
        XCTAssertEqual(reveal("meal-item-piece-weight").value as? String, "65")
        tap("meal-item-confirm")
        assertBreadPortion("130", energy: "413.4")
    }

    func testKoreanSaltBreadLegacy() {
        navigateToLife()
        tap("life-meal-record")
        XCTAssertTrue(element("meal-editor-combine").waitForExistence(timeout: 5))
        let rows = app.buttons.matching(identifier: "meal-editor-item")
        XCTAssertEqual(rows.count, 4)
        captureMeal("meal-L27-legacy-before")
        tap("meal-editor-combine")
        XCTAssertEqual(rows.count, 1)
        assertBreadPortion("260", energy: "826.8")
        XCTAssertTrue(element("meal-piece-count").label.contains("4"))
        captureMeal("meal-L27-legacy-four")
        tap("meal-piece-minus")
        assertBreadPortion("195", energy: "620.1")
        XCTAssertTrue(element("meal-piece-count").label.contains("3"))
        captureMeal("meal-L27-legacy-three")
        saveMeal()
        assertMeal("소금빵", energy: "620.1 kcal")
        tap("life-meal-record")
        assertBreadPortion("195", energy: "620.1")
        XCTAssertEqual(rows.count, 1)
        XCTAssertTrue(element("meal-piece-count").label.contains("3"))
    }

    func testKoreanSaltBreadPiecesReadback() {
        // Compact Duo sheets can require several scrolls to reveal the confirmation toolbar.
        executionTimeAllowance = 480
        addSaltBreadPiece()
        portionControl("meal-piece-plus").tap()
        XCTAssertTrue(waitForLabel(element("meal-piece-count"), containing: "2"))
        XCTAssertEqual(reveal("meal-item-pieces").value as? String, "2")
        XCTAssertTrue(waitForLabel(reveal("meal-item-piece-energy"), containing: "413.4 kcal"))
        portionControl("meal-piece-minus").tap()
        XCTAssertEqual(reveal("meal-item-pieces").value as? String, "1")
        tap("meal-item-confirm")
        assertBreadPortion("65", energy: "206.7")
        tap("meal-piece-plus")
        XCTAssertTrue(element("meal-piece-count").label.contains("2"))
        assertBreadPortion("130", energy: "413.4")
        XCTAssertTrue(app.staticTexts["12 g"].exists)
        captureMeal("meal-L27-ediya-two-pieces")
        tap("meal-piece-minus")
        assertBreadPortion("65", energy: "206.7")
        tap("meal-editor-piece-weight")
        enter("meal-item-piece-weight", "80")
        XCTAssertTrue(waitForLabel(reveal("meal-item-piece-energy"), containing: "254.4 kcal"))
        let decrease = portionControl("meal-piece-minus")
        decrease.tap()
        XCTAssertEqual(reveal("meal-item-pieces").value as? String, "0.5")
        XCTAssertFalse(decrease.isEnabled)
        XCTAssertTrue(waitForLabel(reveal("meal-item-piece-energy"), containing: "127.2 kcal"))
        captureMeal("meal-L29-ediya-half-piece")
        tap("meal-item-confirm")
        assertBreadPortion("40", energy: "127.2")
        saveMeal()
        assertMeal("소금빵", energy: "127.2 kcal")
        captureMeal("meal-L01-ediya-saved")
        tap("life-meal-record")
        assertBreadPortion("40", energy: "127.2")
        tap("meal-editor-item")
        XCTAssertEqual(reveal("meal-item-piece-weight").value as? String, "80")
        XCTAssertEqual(reveal("meal-item-pieces").value as? String, "0.5")
        tap("meal-item-use-weight")
        XCTAssertEqual(reveal("meal-item-amount").value as? String, "40")
        XCTAssertFalse(element("meal-item-pieces").exists)
        tap("meal-item-confirm")
        XCTAssertFalse(element("meal-piece-count").exists)
        saveMeal()
        assertMeal("소금빵", energy: "127.2 kcal")
        tap("life-meal-record")
        assertBreadPortion("40", energy: "127.2")
        XCTAssertFalse(element("meal-editor-piece-weight").exists)
        tap("meal-editor-item")
        XCTAssertEqual(reveal("meal-item-amount").value as? String, "40")
        captureMeal("meal-L29-ediya-grams-readback")
    }

    func testKoreanSaltBreadRecentSearch() {
        addSaltBreadPiece()
        tap("meal-item-confirm")
        tap("meal-piece-plus")
        saveMeal()
        assertMeal("소금빵", energy: "413.4 kcal")

        addMeal()
        searchSaltBread()
        let recent = element("meal-search-recent")
        XCTAssertTrue(waitForLabel(recent, containing: "130 g"))
        XCTAssertTrue(recent.label.contains("이디야"))
        XCTAssertTrue(recent.label.contains("413.4 kcal"))
        XCTAssertTrue(element("meal-search-loading").waitForNonExistence(timeout: 30))
        XCTAssertFalse(ediyaSaltBread.exists)
        captureMeal("meal-L28-ediya-recent-search")
        recent.tap()
        XCTAssertEqual(reveal("meal-item-piece-weight").value as? String, "65")
        XCTAssertEqual(reveal("meal-item-pieces").value as? String, "2")
        tap("meal-item-confirm")
        assertBreadPortion("130", energy: "413.4")
    }

    func testExpandedRecentFoods() {
        addMeal()
        let foods = ["Oats", "Yogurt", "Banana", "Almonds"]
        for food in foods {
            tap("meal-editor-manual")
            enter("meal-item-name", food)
            tap("meal-item-confirm")
        }
        saveMeal()
        addMeal()
        tap("meal-editor-search")
        let more = element("meal-search-more")
        XCTAssertTrue(waitForLabel(more, containing: "More"))
        let recents = app.buttons.matching(identifier: "meal-search-recent")
        XCTAssertEqual(recents.count, 3)
        more.tap()
        XCTAssertTrue(waitForLabel(more, containing: "Less"))
        XCTAssertEqual(recents.count, 4)
        XCTAssertTrue(recents.element(boundBy: 3).label.contains("Almonds"))
        captureMeal("meal-L28-recent-expanded")
        more.tap()
        XCTAssertTrue(waitForLabel(more, containing: "More"))
        XCTAssertEqual(recents.count, 3)
    }

    func testCatalogFoodFavoriteAndRecent() {
        addMeal()
        tap("meal-editor-search")
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("nonsensezz")
        XCTAssertTrue(element("meal-search-empty").waitForExistence(timeout: 8))
        captureMeal("meal-search-empty")
        if let clear = app.buttons.matching(NSPredicate(format: "label == %@", "Clear text")).allElementsBoundByIndex.first,
           clear.isHittable {
            clear.tap()
        } else {
            search.typeKey("a", modifierFlags: .command)
            search.typeText(XCUIKeyboardKey.delete.rawValue)
        }
        let match = element("meal-search-result")
        XCTAssertTrue(match.waitForExistence(timeout: 30))
        captureMeal("meal-search-catalog")
        match.tap()
        XCTAssertTrue(element("meal-item-name").waitForExistence(timeout: 5))
        let selectedName = element("meal-item-name").value as? String ?? ""
        XCTAssertFalse(selectedName.isEmpty)
        enter("meal-item-amount", "100")
        tap("meal-item-favorite")
        XCTAssertTrue(element("meal-item-favorite").label.contains("Remove favorite"))
        captureMeal("meal-item-catalog-favorite")
        tap("meal-item-confirm")
        saveMeal()
        assertMeal(selectedName)
        captureMeal("meal-life-catalog-saved")

        addMeal()
        tap("meal-editor-search")
        XCTAssertTrue(element("meal-search-favorite").waitForExistence(timeout: 5))
        XCTAssertTrue(element("meal-search-favorite").label.contains(selectedName))
        XCTAssertTrue(element("meal-search-recent").waitForExistence(timeout: 5))
        XCTAssertTrue(element("meal-search-recent").label.contains(selectedName))
        captureMeal("meal-search-favorite-recents")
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
        captureMeal("\(attachment)-available")
        pack.tap()
        XCTAssertTrue(waitForLabel(pack, containing: "Remove", timeout: 90))
        captureMeal("\(attachment)-installed")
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
        let summary = reveal("wellness-meal-summary")
        captureMeal("meal-wellness-summary")
        summary.tap()
        XCTAssertTrue(element("meal-nutrition-score-pending").waitForExistence(timeout: 5))
        XCTAssertEqual(element("meal-summary-energy").label, "300")
        captureMeal("meal-wellness-day")
        XCTAssertTrue(waitForLabel(element("meal-nutrition-recorded-days"), containing: "1/1"))
        app.buttons["7 days"].tap()
        XCTAssertTrue(waitForLabel(element("meal-nutrition-recorded-days"), containing: "1/7"))
        XCTAssertEqual(element("meal-summary-energy").label, "300")
        captureMeal("meal-wellness-seven-days")
        app.buttons["Day"].tap()
        XCTAssertTrue(waitForLabel(element("meal-nutrition-recorded-days"), containing: "1/1"))
        XCTAssertTrue(element("meal-nutrition-score-pending").exists)
        tap("meal-nutrition-done")
        XCTAssertTrue(element("wellness-meal-summary").waitForExistence(timeout: 5))
    }

    private func waitForMealControl(_ control: XCUIElement) -> Bool {
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            control.exists && control.isHittable && control.isEnabled
        }, object: nil)
        return XCTWaiter.wait(for: [ready], timeout: 10) == .completed
    }

    private func assertCaptureSource(_ expectedTitle: String) {
        let title = element("meal-capture-source-title")
        let photo = app.buttons["meal-capture-photo"]
        let camera = app.buttons["meal-capture-camera"]
        let cancel = app.buttons["meal-capture-cancel"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, expectedTitle)
        // On the unfolded Duo, controls use the rotated window's coordinates.
        let viewport = app.windows.firstMatch.frame
        for control in [photo, camera, cancel] {
            XCTAssertTrue(waitForMealControl(control), control.identifier)
            XCTAssertTrue(viewport.contains(control.frame), "\(control.identifier) \(control.frame) outside \(viewport)")
            XCTAssertFalse(control.label.isEmpty)
        }
        XCTAssertFalse(element("meal-capture-fixture").exists)
        XCTAssertLessThanOrEqual(title.frame.maxY, photo.frame.minY)
        XCTAssertLessThanOrEqual(photo.frame.maxX, camera.frame.minX)
        XCTAssertEqual(photo.frame.midY, camera.frame.midY, accuracy: 1)
        XCTAssertEqual(photo.frame.width, camera.frame.width, accuracy: 1)
        XCTAssertEqual(photo.frame.height, camera.frame.height, accuracy: 1)
        XCTAssertGreaterThanOrEqual(photo.frame.height, 44)
        XCTAssertLessThan(photo.frame.maxY - title.frame.minY, viewport.height / 2)
    }

    private func assertReturnedToMealEditor(_ entry: String) {
        XCTAssertTrue(element("meal-capture-source-title").waitForNonExistence(timeout: 5))
        XCTAssertTrue(waitForMealControl(element(entry)))
        XCTAssertFalse(element("meal-editor-item").exists)
        XCTAssertFalse(element("meal-capture-review").exists)
    }

    private func verifyKoreanCaptureSource(_ mode: String, title: String) {
        addMeal()
        let entry = "meal-editor-" + mode
        tap(entry)
        assertCaptureSource(title)
        XCTAssertEqual(app.buttons["meal-capture-photo"].label, "사진 선택")
        XCTAssertEqual(app.buttons["meal-capture-camera"].label, "사진 촬영")
        captureMeal("meal-ko-dark-source-" + mode)
        tap("meal-capture-cancel")
        assertReturnedToMealEditor(entry)
        tap(entry)
        assertCaptureSource(title)
        tap("meal-capture-cancel")
        assertReturnedToMealEditor(entry)
    }

    func testKoreanDarkMealSourcePhoto() {
        verifyKoreanCaptureSource("photo", title: "식사 사진")
    }

    func testKoreanDarkMealSourceLabel() {
        verifyKoreanCaptureSource("label", title: "영양표")
    }

    func testKoreanDarkMealSourceBarcode() {
        verifyKoreanCaptureSource("barcode", title: "바코드")
    }

    func testKoreanDarkMealSourceCameraFallback() {
        addMeal()
        tap("meal-editor-photo")
        assertCaptureSource("식사 사진")
        tap("meal-capture-camera")
        let error = element("meal-capture-error")
        XCTAssertTrue(error.waitForExistence(timeout: 10))
        XCTAssertEqual(error.label, "카메라를 사용할 수 없어요. 사진을 선택해 주세요.")
        assertCaptureSource("식사 사진")
        captureMeal("meal-ko-dark-source-camera-unavailable")
        tap("meal-capture-cancel")
        assertReturnedToMealEditor("meal-editor-photo")
    }

    func testCaptureSourceInteractiveDismissal() {
        addMeal()
        tap("meal-editor-photo")
        assertCaptureSource("Meal Photo")
        let handle = app.buttons["SheetGrabber"].firstMatch
        XCTAssertTrue(handle.waitForExistence(timeout: 5))
        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
        assertReturnedToMealEditor("meal-editor-photo")
        tap("meal-editor-photo")
        assertCaptureSource("Meal Photo")
        tap("meal-capture-cancel")
        assertReturnedToMealEditor("meal-editor-photo")
    }

    func testCaptureUnavailableAndCameraFallback() {
        addMeal()
        tap("meal-editor-photo")
        XCTAssertTrue(element("meal-capture-photo").waitForExistence(timeout: 5))
        tap("meal-capture-camera")
        let error = element("meal-capture-error")
        XCTAssertTrue(error.waitForExistence(timeout: 10))
        XCTAssertEqual(error.label, "Camera is unavailable. Choose a photo instead.")
        XCTAssertTrue(waitForMealControl(element("meal-capture-fixture")))
        captureMeal("meal-capture-camera-unavailable")
        tap("meal-capture-fixture")
        XCTAssertTrue(waitForLabel(error, containing: "unavailable on this device"))
        captureMeal("meal-capture-model-unavailable")
        tap("meal-capture-return-search")
        XCTAssertTrue(error.waitForNonExistence(timeout: 5))
        XCTAssertTrue(waitForMealControl(element("meal-editor-cancel")))
        XCTAssertTrue(reveal("meal-editor-search").isHittable)
    }

    func testCaptureLibraryImageReview() throws {
        addMeal()
        tap("meal-editor-photo")
        selectLibraryImage(at: 0)
        let preview = app.images["Selected photo"].firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        let original = try XCTUnwrap(preview.screenshot().image.cgImage?.dataProvider?.data) as Data
        selectLibraryImage(at: 1)
        // Multiple foods stay on the review screen. Verify the native picker replaced the photo.
        let replacement = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard preview.exists, !preview.frame.isEmpty,
                  let pixels = preview.screenshot().image.cgImage?.dataProvider?.data else { return false }
            return (pixels as Data) != original
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [replacement], timeout: 10), .completed)
        XCTAssertTrue(waitForMealControl(element("meal-capture-review")))
        XCTAssertTrue(element("meal-photo-item-0").exists)
        XCTAssertTrue(element("meal-photo-item-1").exists)
        tap("meal-capture-cancel")
        assertReturnedToMealEditor("meal-editor-photo")
    }

    private func selectLibraryImage(at index: Int) {
        tap("meal-capture-photo")
        let photos = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@",
            ["Photos", "Photo Library", "사진", "사진 보관함", "写真"])).firstMatch
        XCTAssertTrue(photos.waitForExistence(timeout: 15))
        XCTAssertTrue(element("meal-capture-source-title").waitForNonExistence(timeout: 5))
        // The privacy banner above the grid is optional. Anchor the tap to the actual asset.
        let asset = app.images.matching(identifier: "PXGGridLayout-Info").element(boundBy: index)
        guard asset.waitForExistence(timeout: 10), !asset.frame.isEmpty, app.frame.contains(asset.frame) else {
            XCTFail("Expected a selectable photo in the simulator library")
            return
        }
        asset.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(photos.waitForNonExistence(timeout: 10))
        XCTAssertTrue(element("meal-capture-review").waitForExistence(timeout: 20))
        XCTAssertTrue(element("meal-photo-item-0").exists)
        XCTAssertTrue(element("meal-photo-item-1").exists)
    }

    func testKoreanDarkMealSourceLargeText() {
        addMeal()
        tap("meal-editor-photo")
        let title = element("meal-capture-source-title")
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "식사 사진")
        for id in ["meal-capture-cancel", "meal-capture-photo", "meal-capture-camera"] {
            let button = app.buttons[id]
            XCTAssertTrue(waitForMealControl(button), id)
            XCTAssertTrue(app.frame.contains(button.frame), id)
        }
        captureMeal("meal-ko-dark-source-large-text")
        tap("meal-capture-cancel")
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
    }

    func testCaptureEntryAndCancel() {
        addMeal()
        tap("meal-editor-photo")
        assertCaptureSource("Meal Photo")
        captureMeal("meal-capture-source")
        tap("meal-capture-photo")
        XCTAssertTrue(element("meal-capture-source-title").waitForNonExistence(timeout: 5))
        let photos = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@",
            ["Photos", "Photo Library", "사진", "사진 보관함"])).firstMatch
        XCTAssertTrue(photos.waitForExistence(timeout: 15))
        captureMeal("meal-capture-native-picker")
        let cancel = app.buttons.matching(NSPredicate(format: "label IN %@ AND NOT (identifier IN %@)",
            ["Cancel", "취소", "キャンセル"], ["meal-editor-cancel", "meal-capture-cancel"])).firstMatch
        guard waitForMealControl(cancel), !element("meal-editor-cancel").isHittable else {
            XCTFail("The native photo picker must expose a hittable cancel button")
            return
        }
        cancel.tap()
        XCTAssertTrue(photos.waitForNonExistence(timeout: 10))
        assertReturnedToMealEditor("meal-editor-photo")
        tap("meal-editor-photo")
        assertCaptureSource("Meal Photo")
        tap("meal-capture-cancel")
        assertReturnedToMealEditor("meal-editor-photo")
    }

    func testKoreanReceiptCatalogReadback() {
        addMeal()
        tap("meal-editor-photo")
        tap("meal-capture-fixture")
        XCTAssertTrue(element("meal-receipt-options-0").waitForExistence(timeout: 30))
        tap("meal-receipt-item-2")
        tap("meal-receipt-item-1")
        tap("meal-receipt-options-0")
        let option = reveal("meal-receipt-option-0-0")
        XCTAssertTrue(option.label.replacingOccurrences(of: " ", with: "").contains("치즈버거"))
        option.tap()
        XCTAssertTrue(option.isSelected)
        captureMeal("meal-receipt-suggestion")
        tap("meal-capture-review")
        let row = reveal("meal-editor-item")
        XCTAssertTrue(row.label.contains("더 치즈버거 200g 세트"))
        XCTAssertTrue(row.label.contains("분량 미확인"))
        row.tap()
        let name = (reveal("meal-item-name").value as? String) ?? ""
        XCTAssertEqual(name, "더 치즈버거 200g 세트")
        XCTAssertEqual(reveal("meal-item-review-evidence").label, "더 치즈버거 200g 세트")
        tap("meal-item-confirm")
        saveMeal()
        assertMeal(name)
        tap("life-meal-record")
        let saved = reveal("meal-editor-item")
        XCTAssertTrue(saved.label.contains(name))
        XCTAssertTrue(saved.label.contains("분량 미확인"))
        captureMeal("meal-receipt-catalog")
    }

    func testKoreanReceiptSelectionReadback() {
        addMeal()
        tap("meal-editor-photo")
        tap("meal-capture-fixture")
        let review = element("meal-capture-review")
        XCTAssertTrue(review.waitForExistence(timeout: 30))
        let foods = ["더 치즈버거 200g 세트", "닥터페퍼 제로 355ml", "체다 치즈"]
        for (index, food) in foods.enumerated() {
            let item = reveal("meal-receipt-item-\(index)")
            XCTAssertTrue(item.isSelected)
            XCTAssertTrue(item.label.contains(food))
        }
        let burger = reveal("meal-receipt-item-0")
        XCTAssertTrue(burger.label.contains("더 치즈버거 200g 세트"))
        XCTAssertTrue(burger.label.contains("분량 미확인"))
        captureMeal("meal-receipt-items")

        for index in foods.indices {
            let item = reveal("meal-receipt-item-\(index)")
            item.tap()
            XCTAssertFalse(item.isSelected)
        }
        XCTAssertFalse(review.isEnabled)
        let beverage = reveal("meal-receipt-item-1")
        beverage.tap()
        XCTAssertTrue(beverage.isSelected)
        XCTAssertTrue(review.isEnabled)
        captureMeal("meal-receipt-beverage")
        tap("meal-capture-review")
        XCTAssertTrue(review.waitForNonExistence(timeout: 5))

        let rows = app.buttons.matching(identifier: "meal-editor-item")
        func assertOnlyBeverage() {
            let row = reveal("meal-editor-item")
            XCTAssertEqual(rows.count, 1)
            XCTAssertTrue(row.label.contains(foods[1]))
            XCTAssertTrue(row.label.contains("355 mL"))
        }
        assertOnlyBeverage()
        captureMeal("meal-receipt-editor")
        XCTAssertFalse(element("meal-editor-save").isEnabled)
        tap("meal-editor-item")
        XCTAssertTrue(element("meal-item-confirm").waitForExistence(timeout: 5))
        XCTAssertEqual(reveal("meal-item-name").value as? String, foods[1])
        XCTAssertEqual(reveal("meal-item-review-evidence").label, foods[1])
        captureMeal("meal-receipt-confirm")
        tap("meal-item-confirm")
        XCTAssertTrue(element("meal-item-confirm").waitForNonExistence(timeout: 5))
        saveMeal()
        assertMeal(foods[1])
        tap("life-meal-record")
        assertOnlyBeverage()
        captureMeal("meal-receipt-readback")
    }

    private let singleMenu = "누룽지 토종닭백숙 (넉넉한누룽지죽)"

    private func openSingleCandidate(_ expectedName: String) {
        addMeal()
        tap("meal-editor-photo")
        tap("meal-capture-fixture")
        let field = element("meal-item-name")
        XCTAssertTrue(field.waitForExistence(timeout: 30))
        XCTAssertEqual(field.value as? String, expectedName)
        XCTAssertFalse(element("meal-capture-review").exists)
        XCTAssertFalse(element("meal-editor-item").exists)
        XCTAssertFalse(element("meal-item-reference").exists)
    }

    private func assertReference(_ reference: String, name: String) {
        let label = app.staticTexts["meal-item-reference"].firstMatch
        XCTAssertTrue(label.waitForExistence(timeout: 5))
        XCTAssertTrue(waitForLabel(label, containing: reference))
        XCTAssertEqual(label.label, reference)
        XCTAssertEqual(element("meal-item-name").value as? String, name)
        XCTAssertFalse(element("meal-item-suggestion-0").exists)
    }

    private func linkChickenSoup() {
        openSingleCandidate(singleMenu)
        let suggestion = element("meal-item-suggestion-0")
        XCTAssertTrue(suggestion.waitForExistence(timeout: 30))
        XCTAssertTrue(suggestion.label.contains("닭백숙"))
        XCTAssertTrue(suggestion.label.contains("식품의약품안전처"))
        captureMeal("meal-single-suggestions")
        tap("meal-item-suggestion-0")
        assertReference("닭백숙", name: singleMenu)
        XCTAssertFalse(element("meal-editor-item").exists)
    }

    private func reopenSingleMenu() {
        assertMeal(singleMenu)
        tap("life-meal-record")
        XCTAssertTrue(reveal("meal-editor-item").label.contains(singleMenu))
        tap("meal-editor-item")
        XCTAssertTrue(element("meal-item-name").waitForExistence(timeout: 5))
        XCTAssertEqual(element("meal-item-name").value as? String, singleMenu)
    }

    func testKoreanSingleReceiptReferenceReadback() {
        executionTimeAllowance = 480
        linkChickenSoup()
        for (portion, amount) in [("quarter", "152.5"), ("full", "610"), ("half", "305")] {
            tap("meal-item-portion-\(portion)")
            XCTAssertEqual(reveal("meal-item-amount").value as? String, amount)
        }
        captureMeal("meal-single-half")
        tap("meal-item-confirm")
        XCTAssertTrue(element("meal-item-confirm").waitForNonExistence(timeout: 5))
        let row = reveal("meal-editor-item")
        XCTAssertTrue(row.label.contains(singleMenu))
        XCTAssertTrue(row.label.contains("305 mL"))
        captureMeal("meal-single-editor")
        saveMeal()
        reopenSingleMenu()
        assertReference("닭백숙", name: singleMenu)
        XCTAssertEqual(reveal("meal-item-amount").value as? String, "305")
        captureMeal("meal-single-readback")

        tap("meal-item-change-reference")
        let alternative = element("meal-item-suggestion-1")
        XCTAssertTrue(alternative.waitForExistence(timeout: 30))
        XCTAssertTrue(alternative.label.contains("누룽지"))
        captureMeal("meal-single-change")
        tap("meal-item-suggestion-1")
        let changed = element("meal-item-reference")
        assertReference("누룽지", name: singleMenu)
        captureMeal("meal-single-changed")
        tap("meal-item-unlink")
        XCTAssertTrue(changed.waitForNonExistence(timeout: 5))
        XCTAssertEqual(element("meal-item-name").value as? String, singleMenu)
        XCTAssertEqual(reveal("meal-item-amount").value as? String, "305")
        captureMeal("meal-single-unlinked")
        setMealSwitch("meal-item-unknown", to: true)
        tap("meal-item-confirm")
        saveMeal()
        reopenSingleMenu()
        XCTAssertFalse(element("meal-item-reference").exists)
        XCTAssertTrue(element("meal-item-suggestion-0").waitForExistence(timeout: 30))
        captureMeal("meal-single-name-only")
    }

    func testKoreanSingleReceiptSearchAndCancel() {
        linkChickenSoup()
        tap("meal-item-portion-half")
        tap("meal-item-confirm")
        saveMeal()
        reopenSingleMenu()
        tap("meal-item-catalog")
        XCTAssertTrue(element("meal-search-packs").waitForExistence(timeout: 5))
        app.navigationBars["음식 찾기"].buttons["취소"].tap()
        XCTAssertTrue(element("meal-search-packs").waitForNonExistence(timeout: 5))
        assertReference("닭백숙", name: singleMenu)
        tap("meal-item-catalog")
        let search = app.searchFields.firstMatch
        if !search.waitForExistence(timeout: 2) {
            app.buttons["검색"].firstMatch.tap()
        }
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        if let query = search.value as? String, !query.isEmpty, query != search.placeholderValue {
            search.typeKey("a", modifierFlags: .command)
            search.typeText(XCUIKeyboardKey.delete.rawValue)
        }
        search.typeText("현미밥")
        let rice = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@",
                                                    "meal-search-result", "현미밥")).firstMatch
        XCTAssertTrue(rice.waitForExistence(timeout: 30))
        captureMeal("meal-single-search")
        rice.tap()
        XCTAssertTrue(element("meal-search-packs").waitForNonExistence(timeout: 5))
        assertReference("현미밥", name: singleMenu)
        captureMeal("meal-single-search-linked")
        tap("meal-item-cancel")
        XCTAssertTrue(element("meal-item-name").waitForNonExistence(timeout: 5))
        XCTAssertTrue(reveal("meal-editor-item").label.contains("305 mL"))
        tap("meal-editor-item")
        assertReference("닭백숙", name: singleMenu)
        XCTAssertEqual(reveal("meal-item-amount").value as? String, "305")
        captureMeal("meal-single-search-cancelled")
    }

    func testKoreanSingleReceiptRenameWithoutSuggestions() {
        openSingleCandidate(singleMenu)
        XCTAssertTrue(element("meal-item-suggestion-0").waitForExistence(timeout: 30))
        let renamed = "Zzzqvx987"
        tap("meal-item-name")
        let clear = reveal("meal-item-name-clear")
        XCTAssertEqual(clear.label, "음식 이름 지우기")
        captureMeal("meal-single-clear-name")
        clear.tap()
        XCTAssertTrue(app.fillTextInput("meal-item-name", with: renamed, clearExisting: false))
        finishInput()
        XCTAssertTrue(element("meal-item-no-suggestions").waitForExistence(timeout: 30))
        XCTAssertFalse(element("meal-item-suggestion-0").exists)
        XCTAssertTrue(reveal("meal-item-catalog").isEnabled)
        captureMeal("meal-single-no-suggestions")
        tap("meal-item-confirm")
        saveMeal()
        assertMeal(renamed)
        tap("life-meal-record")
        tap("meal-editor-item")
        XCTAssertTrue(element("meal-item-name").waitForExistence(timeout: 5))
        XCTAssertEqual(element("meal-item-name").value as? String, renamed)
        XCTAssertFalse(element("meal-item-reference").exists)
        captureMeal("meal-single-renamed")
    }

    func testKoreanPhotoMultipleFoods() {
        addMeal()
        tap("meal-editor-photo")
        tap("meal-capture-fixture")
        XCTAssertTrue(element("meal-photo-options-1").waitForExistence(timeout: 30))
        XCTAssertTrue(element("meal-photo-options-0").exists)
        tap("meal-photo-options-1")
        let second = reveal("meal-photo-option-1-0")
        XCTAssertTrue(second.label.contains("닭백숙"))
        second.tap()
        XCTAssertTrue(second.isSelected)
        tap("meal-photo-options-1")
        tap("meal-photo-item-1")
        XCTAssertFalse(element("meal-photo-item-1").isSelected)
        tap("meal-photo-options-0")
        let first = reveal("meal-photo-option-0-0")
        XCTAssertFalse(first.isSelected)
        XCTAssertTrue(first.label.contains("에그타르트"))
        first.tap()
        XCTAssertTrue(first.isSelected)
        captureMeal("meal-photo-multiple")
        tap("meal-capture-review")
        let row = reveal("meal-editor-item")
        XCTAssertEqual(app.buttons.matching(identifier: "meal-editor-item").count, 1)
        XCTAssertTrue(row.label.contains("타르트"))
        XCTAssertFalse(row.label.contains("닭백숙"))
        row.tap()
        assertReference("타르트 에그타르트", name: "타르트")
    }

    func testKoreanPhotoSuggestionsAndPieces() {
        openSingleCandidate("타르트")
        let first = element("meal-item-suggestion-0")
        XCTAssertTrue(first.waitForExistence(timeout: 30))
        XCTAssertTrue(first.label.contains("에그타르트"))
        captureMeal("meal-photo-suggestions")
        tap("meal-item-suggestion-0")
        assertReference("타르트 에그타르트", name: "타르트")
        captureMeal("meal-photo-chosen")
        tap("meal-item-use-pieces")
        XCTAssertEqual(reveal("meal-item-pieces").value as? String, "2")
        enter("meal-item-piece-weight", "50")
        XCTAssertEqual(reveal("meal-item-review-evidence").label, "노란색 필링")
        captureMeal("meal-photo-before-confirm")
        tap("meal-item-confirm")
        saveMeal()
        // A short landscape viewport can expose only the edge of this row after a swipe.
        let record = element("life-meal-record")
        XCTAssertTrue(record.waitForExistence(timeout: 5))
        XCTAssertTrue(app.revealFullyVisible("life-meal-record", in: app.scrollViews.firstMatch))
        XCTAssertTrue(record.label.contains("타르트"))
        captureMeal("meal-photo-life-record")
        record.tap()
        XCTAssertTrue(element("meal-editor-item").waitForExistence(timeout: 5))
        XCTAssertTrue(reveal("meal-editor-item").label.contains("100 g"))
        captureMeal("meal-photo-readback")
        tap("meal-editor-item")
        assertReference("타르트 에그타르트", name: "타르트")
    }

    func testSyntheticPhotoCandidateReview() {
        openSingleCandidate("Synthetic rice")
        captureMeal("meal-photo-candidate-review")
        enter("meal-item-amount", "120")
        XCTAssertEqual(reveal("meal-item-review-evidence").label, "Synthetic grain photo")
        tap("meal-item-review-photo")
        XCTAssertTrue(element("meal-item-review-photo-done").waitForExistence(timeout: 5))
        captureMeal("meal-photo-correction-source")
        tap("meal-item-review-photo-done")
        tap("meal-item-confirm")
        saveMeal()
        assertMeal("Synthetic rice")
        captureMeal("meal-photo-saved-partial")
    }

    func testSyntheticNutritionLabelReview() {
        addMeal()
        tap("meal-editor-label")
        tap("meal-capture-fixture")
        XCTAssertTrue(element("meal-capture-review").waitForExistence(timeout: 5))
        captureMeal("meal-label-photo-review")
        tap("meal-capture-review")
        XCTAssertTrue(element("meal-item-name").waitForExistence(timeout: 5))
        XCTAssertEqual(element("meal-item-name").value as? String, "Sample yogurt")
        tap("meal-item-review-label-toggle")
        XCTAssertTrue(reveal("meal-item-review-label-text").label.contains("Calories 120 kcal"))
        captureMeal("meal-label-correction-source")
        tap("meal-item-review-label-toggle")
        XCTAssertTrue(element("meal-item-review-label-text").waitForNonExistence(timeout: 5))
        tap("meal-item-serving")
        XCTAssertEqual(reveal("meal-item-amount").value as? String, "150")
        tap("meal-item-review-photo")
        XCTAssertTrue(element("meal-item-review-photo-done").waitForExistence(timeout: 5))
        captureMeal("meal-label-photo-after-serving")
        tap("meal-item-review-photo-done")
        let confirmBasis = app.switches["meal-item-confirm-basis"].firstMatch
        if confirmBasis.exists && confirmBasis.value as? String == "0" {
            setMealSwitch("meal-item-confirm-basis", to: true)
        }
        _ = reveal("meal-item-energy")
        XCTAssertEqual(element("meal-item-energy").value as? String, "120")
        captureMeal("meal-label-transcription")
        tap("meal-item-confirm")
        saveMeal()
        assertMeal("Sample yogurt", energy: "120 kcal")
        captureMeal("meal-label-saved")
    }

    func testSyntheticBarcodeUnknownProduct() {
        addMeal()
        tap("meal-editor-barcode")
        tap("meal-capture-fixture")
        XCTAssertTrue(element("meal-capture-review").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["8801234567893"].exists)
        captureMeal("meal-barcode-photo-review")
        tap("meal-capture-review")
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        let seededQuery = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "8801234567893"), object: search)
        if XCTWaiter.wait(for: [seededQuery], timeout: 5) != .completed {
            captureMeal("meal-barcode-query-failure")
            XCTFail("The captured GTIN should initialize the search query")
        }
        XCTAssertTrue(element("meal-search-empty").waitForExistence(timeout: 30))
        XCTAssertEqual(search.value as? String, "8801234567893")
        captureMeal("meal-barcode-unregistered")
    }

    func testGlucoseFixtureReadback() {
        navigateToWellness()
        tap("wellness-meal-summary")
        tap("meal-glucose-load")
        XCTAssertTrue(element("meal-glucose-reading").waitForExistence(timeout: 5))
        captureMeal("meal-glucose-measurements")
        tap("meal-glucose-reading")
        XCTAssertTrue(app.scrollToElementIfNeeded("meal-glucose-source", maxSwipes: 8))
        XCTAssertTrue(app.staticTexts["Synthetic glucose sensor"].firstMatch.exists)
        XCTAssertTrue(app.staticTexts["Test sensor"].firstMatch.exists)
        captureMeal("meal-glucose-source")
    }


    func testHealthImportDuplicate() {
        navigateToLife()
        tap("life-meal-import")
        tap("meal-health-load")
        XCTAssertTrue(element("meal-health-duplicate").waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Fixture Kitchen"].exists)
        XCTAssertTrue(app.staticTexts["Fixture Diary"].exists)
        captureMeal("meal-health-import-duplicates")

        tap("meal-health-duplicate")
        XCTAssertTrue(app.buttons["Import as separate meal"].waitForExistence(timeout: 5))
        captureMeal("meal-health-import-duplicate-review")
        let separate = app.buttons["Import as separate meal"].firstMatch
        let cancel = app.buttons["Cancel"].firstMatch
        if cancel.exists && cancel.isHittable {
            cancel.tap()
        } else {
            // The compact confirmation exposes an outside-dismiss region.
            let region = app.descendants(matching: .any)["PopoverDismissRegion"].firstMatch
            let popover = app.popovers.firstMatch
            XCTAssertTrue(region.exists && popover.exists)
            let title = app.navigationBars["Health nutrition"].firstMatch
            let outside = CGPoint(x: title.frame.midX, y: title.frame.midY)
            XCTAssertTrue(region.frame.contains(outside) && !popover.frame.contains(outside))
            region.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: outside.x - region.frame.minX, dy: outside.y - region.frame.minY)).tap()
        }
        XCTAssertTrue(separate.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Health nutrition"].exists)
        XCTAssertFalse(app.staticTexts["Already imported"].exists)
        XCTAssertEqual(app.buttons.matching(identifier: "meal-health-duplicate").count, 2)
        captureMeal("meal-health-import-duplicate-cancelled")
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
        captureMeal("meal-health-imported-both")
        app.buttons["Done"].tap()
        let records = app.buttons.matching(identifier: "life-meal-record")
        XCTAssertTrue(reveal("life-meal-record").label.contains("Fixture Oats"))
        XCTAssertEqual(records.count, 2)
        XCTAssertTrue(records.allElementsBoundByIndex.allSatisfy { $0.label.contains("180 kcal") })
        captureMeal("meal-health-import-life-readback")
    }

    func testHealthExportSuccessful() {
        addMeal()
        enterManualFood()
        tap("meal-item-confirm")
        setMealSwitch("meal-editor-health-export", to: true)
        XCTAssertEqual(element("meal-editor-health-export").value as? String, "1")
        captureMeal("meal-health-export-option")
        saveMeal()
        assertMeal("Synthetic oats", energy: "300 kcal")
        XCTAssertFalse(element("life-meal-pending").exists)
        captureMeal("meal-health-export-saved")
    }

    func testHealthExportAndPending() {
        addMeal()
        enterManualFood()
        tap("meal-item-confirm")
        setMealSwitch("meal-editor-health-export", to: true)
        XCTAssertEqual(element("meal-editor-health-export").value as? String, "1")
        saveMeal()
        assertMeal("Synthetic oats", energy: "300 kcal")
        tap("life-meal-pending")
        XCTAssertTrue(element("meal-health-sync").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Synthetic oats"].exists)
        captureMeal("meal-health-sync-pending")
        tap("meal-health-sync")
        XCTAssertTrue(app.staticTexts["Health sync is incomplete. Check permissions and retry."].waitForExistence(timeout: 5))
        XCTAssertTrue(element("meal-health-sync").isEnabled)
        XCTAssertTrue(app.staticTexts["Synthetic oats"].exists)
        captureMeal("meal-health-sync-failed")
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
        setMealSwitch("meal-item-unknown", to: false)
        XCTAssertEqual(unknown.value as? String, "0")
        XCTAssertEqual(element("meal-item-amount").value as? String, "100")
        tap("meal-item-unit")
        XCTAssertTrue(app.buttons["mL"].waitForExistence(timeout: 5))
        app.buttons["mL"].tap()
        XCTAssertTrue(element("meal-item-unit").label.contains("mL")
                      || (element("meal-item-unit").value as? String)?.contains("mL") == true)
        setMealSwitch("meal-item-unknown", to: true)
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
        captureMeal("meal-unknown-portion-readback")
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
        captureMeal("meal-label-unknown-reference")
        setMealSwitch("meal-item-confirm-basis", to: true)
        XCTAssertEqual(basis.value as? String, "1")
        XCTAssertTrue(element("meal-item-confirm").isEnabled)
        tap("meal-item-confirm")
        saveMeal()
        assertMeal("Sample yogurt", energy: "120 kcal")
    }


    func testFoodSearchCancellationPreservesConfirmedItem() {
        addMeal()
        enterManualFood()
        tap("meal-item-confirm")
        saveMeal()
        assertMeal("Synthetic oats", energy: "300 kcal")

        tap("life-meal-record")
        tap("meal-editor-item")
        tap("meal-item-catalog")
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        if let clear = app.buttons.matching(NSPredicate(format: "label == %@", "Clear text")).allElementsBoundByIndex.first,
           clear.isHittable {
            clear.tap()
        } else {
            search.typeKey("a", modifierFlags: .command)
            search.typeText(XCUIKeyboardKey.delete.rawValue)
        }
        let match = element("meal-search-result")
        XCTAssertTrue(match.waitForExistence(timeout: 30))
        match.tap()
        XCTAssertTrue(element("meal-item-name").waitForExistence(timeout: 5))
        XCTAssertNotEqual(element("meal-item-name").value as? String, "Synthetic oats")
        captureMeal("meal-replacement-unconfirmed")
        tap("meal-item-cancel")

        let originalRow = reveal("meal-editor-item")
        XCTAssertTrue(originalRow.label.contains("Synthetic oats"))
        XCTAssertTrue(originalRow.label.contains("300 kcal"))
        XCTAssertEqual(app.buttons.matching(identifier: "meal-editor-item").count, 1)
        captureMeal("meal-replacement-cancelled")
        saveMeal()
        assertMeal("Synthetic oats", energy: "300 kcal")
    }

    func testCatalogPackageAmountReadback() {
        addMeal()
        tap("meal-editor-search")
        let rice = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@",
                                                    "meal-search-result", "현미밥")).firstMatch
        XCTAssertTrue(rice.waitForExistence(timeout: 30))
        rice.tap()
        XCTAssertTrue(element("meal-item-name").waitForExistence(timeout: 5))
        XCTAssertEqual(element("meal-item-name").value as? String, "현미밥")
        tap("meal-item-package")
        XCTAssertEqual(reveal("meal-item-amount").value as? String, "230")
        captureMeal("meal-catalog-package-amount")
        tap("meal-item-confirm")
        saveMeal()
        assertMeal("현미밥", energy: "395.6 kcal")
    }

    func testKnownBarcodeLookupFromSearch() {
        addMeal()
        tap("meal-editor-search")
        tap("meal-search-packs")
        let pack = reveal("meal-pack-food-us")
        let originallyInstalled = pack.label.contains("Remove")
        if !originallyInstalled {
            pack.tap()
            XCTAssertTrue(waitForLabel(pack, containing: "Remove", timeout: 90))
        }
        app.buttons["Done"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("0852375003021")
        let match = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@",
                                                     "meal-search-result", "Sinto Gourmet")).firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: 30))
        XCTAssertTrue(match.label.contains("USDA FoodData Central"))
        captureMeal("meal-barcode-registered-lookup")
        match.tap()
        XCTAssertTrue(element("meal-item-name").waitForExistence(timeout: 5))
        let productName = element("meal-item-name").value as? String ?? ""
        XCTAssertFalse(productName.isEmpty)
        tap("meal-item-serving")
        XCTAssertEqual(reveal("meal-item-amount").value as? String, "103")
        let source = "USDA FoodData Central · Sinto Gourmet"
        _ = reveal("meal-item-name")
        captureMeal("meal-barcode-registered-product")
        XCTAssertTrue(app.staticTexts[source].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["2019-04-01"].exists)
        tap("meal-item-confirm")
        XCTAssertTrue(reveal("meal-editor-item").label.contains(source))
        saveMeal()
        assertMeal(productName)
        tap("life-meal-record")
        XCTAssertTrue(reveal("meal-editor-item").label.contains(source))
        tap("meal-editor-item")
        XCTAssertTrue(app.staticTexts[source].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["2019-04-01"].exists)
        tap("meal-item-cancel")
        tap("meal-editor-cancel")

        if !originallyInstalled {
            addMeal()
            tap("meal-editor-search")
            tap("meal-search-packs")
            let installed = reveal("meal-pack-food-us")
            XCTAssertTrue(waitForLabel(installed, containing: "Remove", timeout: 5))
            installed.tap()
            XCTAssertTrue(waitForLabel(installed, containing: "Install", timeout: 90))
            app.buttons["Done"].tap()
            XCTAssertTrue(element("meal-search-packs").waitForExistence(timeout: 5))
            app.navigationBars["Find food"].buttons["Cancel"].tap()
            tap("meal-editor-cancel")
            assertMeal(productName)
        }
    }

    func testRemoveFoodPreservesOtherItems() {
        addMeal()
        enterManualFood()
        tap("meal-item-confirm")
        tap("meal-editor-manual")
        enter("meal-item-name", "Temporary food")
        tap("meal-item-confirm")
        let temporary = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@",
                                                         "meal-editor-item", "Temporary food")).firstMatch
        XCTAssertTrue(temporary.waitForExistence(timeout: 5))
        temporary.tap()
        tap("meal-item-remove")
        XCTAssertTrue(temporary.waitForNonExistence(timeout: 5))
        XCTAssertTrue(reveal("meal-editor-item").label.contains("Synthetic oats"))
        saveMeal()
        assertMeal("Synthetic oats", energy: "300 kcal")
        XCTAssertFalse(reveal("life-meal-record").label.contains("Temporary food"))
        captureMeal("meal-food-removed")
    }


    func testKoreanDarkMealAndWellness() {
        navigateToLife()
        let add = reveal("life-meal-add")
        XCTAssertTrue(add.label.contains("식사 추가"))
        XCTAssertTrue(element("life-meal-empty").label.contains("아직 식사 기록이 없어요."))
        captureMeal("meal-ko-dark-life-root-empty")
        add.tap()
        XCTAssertTrue(element("meal-editor-save").waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["식사 추가"].exists)
        captureMeal("meal-ko-dark-editor")

        tap("meal-editor-search")
        XCTAssertTrue(app.navigationBars["음식 찾기"].waitForExistence(timeout: 5))
        XCTAssertTrue(element("meal-search-result").waitForExistence(timeout: 30))
        captureMeal("meal-ko-dark-food-search")
        app.navigationBars["음식 찾기"].buttons["취소"].tap()
        XCTAssertTrue(element("meal-editor-manual").waitForExistence(timeout: 5))

        // The Korean catalog above supplies native Korean food names; use
        // ASCII for deterministic text entry regardless of the simulator IME.
        enterManualFood()
        XCTAssertTrue(app.navigationBars["음식과 분량"].exists)
        captureMeal("meal-ko-dark-food-and-amount")
        tap("meal-item-confirm")
        saveMeal()
        assertMeal("Synthetic oats", energy: "300 kcal")
        captureMeal("meal-ko-dark-life-root-saved")

        navigateToWellness()
        let summary = reveal("wellness-meal-summary")
        XCTAssertTrue(summary.label.contains("오늘 영양"))
        captureMeal("meal-ko-dark-wellness-root")
        summary.tap()
        XCTAssertTrue(element("meal-nutrition-score-pending").waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["영양"].exists)
        XCTAssertEqual(element("meal-nutrition-score-pending").label, "산출 대기")
        XCTAssertEqual(element("meal-summary-energy").label, "300")
        captureMeal("meal-ko-dark-wellness-detail")
        tap("meal-nutrition-done")
        XCTAssertTrue(element("wellness-meal-summary").waitForExistence(timeout: 5))
    }

    private func captureMeal(_ name: String) {
        addScreenshotAttachment(named: name)
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = name + "-ax"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
    }

    private func waitForLabel(_ element: XCUIElement, containing text: String, timeout: TimeInterval = 5) -> Bool {
        XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", text), object: element)],
                       timeout: timeout) == .completed
    }
}
