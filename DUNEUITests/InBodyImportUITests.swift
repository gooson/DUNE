@preconcurrency import XCTest

/// Exercises the actual source controls as well as the synthetic multi-record flow.
@MainActor
final class InBodyImportUITests: UITestBaseCase {
    override var initialTabSelectionArgument: String? { "wellness" }
    override var additionalLaunchArguments: [String] {
        if name.contains("testKoreanExamDate") {
            return ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "--ui-test-theme", "redBreath",
                    "--ui-test-style", "dark", "--uitest-inbody-import", "--uitest-inbody-exam-date"]
        }
        if name.contains("testKoreanReviewCorrection") {
            return ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "--ui-test-theme", "redBreath",
                    "--ui-test-style", "dark", "--uitest-inbody-import", "--uitest-inbody-correction"]
        }
        if name.contains("testKorean") {
            return ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "--ui-test-theme", "redBreath", "--ui-test-style", "dark"]
        }
        var arguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if name.contains("testFixtureImportReviewSaveDetailAndHistory") || name.contains("testSameReportReimportFillsMissingAssessment") {
            arguments.append("--uitest-inbody-import")
        }
        if name.contains("testSameReportReimportFillsMissingAssessment") {
            arguments.append("--uitest-inbody-reimport")
        }
        return arguments
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func openSourceChoices() {
        navigateToWellness()
        waitForElement("wellness-toolbar-add", timeout: 15).tap()
        waitForElement("wellness-menu-inbody-import").tap()
        XCTAssertTrue(waitForElement("inbody-import-screen").exists)
        XCTAssertFalse(element("inbody-review-continue").exists, "Source choices open their destinations directly")
        for identifier in ["camera", "photo", "pdf", "csv", "manual"] {
            let control = waitForElement("inbody-import-\(identifier)")
            XCTAssertTrue(control.isEnabled)
            XCTAssertGreaterThanOrEqual(control.frame.height, 44)
        }
    }

    func testKoreanNavigationAndManualButtons() {
        openSourceChoices()
        addScreenshotAttachment(named: "inbody-korean-input-choices")
        waitForElement("inbody-import-manual").tap()
        XCTAssertTrue(waitForElement("inbody-review-screen").exists)
        let back = waitForElement("inbody-import-back")
        XCTAssertEqual(back.label, "돌아가기")
        XCTAssertLessThan(back.frame.midY, app.frame.height * 0.25)
        addScreenshotAttachment(named: "inbody-korean-review-back")
        back.tap()
        XCTAssertTrue(waitForElement("inbody-import-screen").exists)
        waitForElement("inbody-import-back").tap()
        XCTAssertTrue(element("inbody-import-screen").waitForNonExistence(timeout: 10))

        waitForElement("wellness-toolbar-add").tap()
        waitForElement(AXID.wellnessMenuBodyRecord).tap()
        XCTAssertTrue(waitForElement(AXID.bodyFormScreen).exists)
        let cancel = waitForElement(AXID.bodyFormCancel)
        let save = waitForElement(AXID.bodyFormSave)
        XCTAssertEqual(cancel.label, "취소")
        XCTAssertLessThan(cancel.frame.midY, app.frame.height * 0.25)
        XCTAssertGreaterThan(save.frame.width, app.frame.width * 0.80)
        XCTAssertGreaterThan(save.frame.midY, app.frame.height * 0.75)
        XCTAssertFalse(save.isEnabled)
        addScreenshotAttachment(named: "body-korean-manual-empty")
        XCTAssertTrue(app.fillTextInput(AXID.bodyFormWeight, with: "72.5"))
        let done = element("body-form-keyboard-done")
        if done.isHittable { done.tap() }
        XCTAssertTrue(save.isEnabled)
        addScreenshotAttachment(named: "body-korean-manual-save-enabled")
        save.tap()
        XCTAssertTrue(element(AXID.bodyFormScreen).waitForNonExistence(timeout: 10))
        waitForElement("wellness-toolbar-add").tap()
        waitForElement(AXID.wellnessMenuBodyRecord).tap()
        waitForElement(AXID.bodyFormCancel).tap()
        XCTAssertTrue(element(AXID.bodyFormScreen).waitForNonExistence(timeout: 10))
    }

    private func chooseCSV(_ name: String) throws {
        waitForElement("inbody-import-csv").tap()
        let pickerTitle = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", ["Browse", "Recents", "둘러보기", "최근 항목", "찾아보기", "파일"])).firstMatch
        XCTAssertTrue(pickerTitle.waitForExistence(timeout: 10), "The native Files picker must open")
        let file = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH[c] %@", name)).firstMatch
        if !file.waitForExistence(timeout: 4) {
            let browse = app.buttons.matching(NSPredicate(format: "label IN %@", ["Browse", "둘러보기", "찾아보기"])).firstMatch
            if browse.isHittable { browse.tap() }
            let local = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", ["On My iPhone", "On My iPad", "나의 iPhone", "나의 iPad"])).firstMatch
            if local.isHittable { local.tap() }
        }
        guard file.waitForExistence(timeout: 8) else {
            throw XCTSkip("Seed scripts/fixtures/inbody-csv into the dedicated simulator's Files provider before running this workflow")
        }
        addScreenshotAttachment(named: "inbody-native-csv-picker-\(name.suffix(1))")
        file.tap()
        XCTAssertTrue(waitForElement("inbody-csv-review-screen", timeout: 15).exists)
    }

    private func assertCount(_ identifier: String, equals count: Int) {
        let control = waitForElement(identifier)
        let text = String(count)
        XCTAssertTrue(control.label.contains(text) || (control.value as? String) == text || control.staticTexts[text].exists,
                      "\(identifier) should contain \(count)")
    }

    func testKoreanCSVImportAndOverwrite() throws {
        openSourceChoices()
        try chooseCSV("DUNE InBody CSV A")
        assertCount("inbody-csv-total", equals: 2)
        assertCount("inbody-csv-selected", equals: 2)
        waitForElement("inbody-csv-row-1").tap()
        assertCount("inbody-csv-selected", equals: 1)
        waitForElement("inbody-csv-row-1").tap()
        assertCount("inbody-csv-selected", equals: 2)
        addScreenshotAttachment(named: "inbody-csv-review-multiple")
        waitForElement("inbody-review-continue").tap()
        waitForElement("inbody-review-save").tap()
        XCTAssertTrue(element("inbody-csv-review-screen").waitForNonExistence(timeout: 10))
        XCTAssertTrue(revealFully("wellness-inbody-latest").exists)
        revealFully("wellness-import-inbody").tap()
        try chooseCSV("DUNE InBody CSV B")
        XCTAssertTrue(waitForElement("inbody-csv-row-0").label.contains("기존 기록 덮어쓰기"))
        addScreenshotAttachment(named: "inbody-csv-review-overwrite")
        waitForElement("inbody-review-continue").tap()
        assertCount("inbody-csv-overwrite-count", equals: 1)
        assertCount("inbody-save-count", equals: 1)
        addScreenshotAttachment(named: "inbody-csv-overwrite-destination")
        waitForElement("inbody-review-save").tap()
        XCTAssertTrue(revealFully("wellness-inbody-latest").exists)
        XCTAssertTrue(waitForElement("wellness-inbody-receipt").label.contains("인바디 기록 1건 갱신"))
        revealFully("wellness-link-bodyhistory").tap()
        XCTAssertTrue(waitForElement("body-history-detail-screen").exists)
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "body-history-inbody-row").count, 3)
        addScreenshotAttachment(named: "inbody-csv-unified-history")
        waitForElement("body-history-inbody-row").tap()
        XCTAssertTrue(waitForElement("inbody-detail-screen").exists)
        XCTAssertTrue(app.staticTexts["72.3 kg"].exists)
        addScreenshotAttachment(named: "inbody-csv-updated-detail")
    }

    func testKoreanExamDate() {
        openSourceChoices()
        waitForElement("inbody-import-fixture").tap()
        let confirm = waitForElement("inbody-confirm-date")
        XCTAssertTrue(confirm.isEnabled)
        XCTAssertTrue(app.datePickers.firstMatch.exists)
        addScreenshotAttachment(named: "inbody-exam-review")
        waitForElement("inbody-review-continue").tap()
        XCTAssertTrue(waitForElement("inbody-import-feedback").exists)
        XCTAssertFalse(element("inbody-review-save").exists)
        confirm.tap()
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 5))
        XCTAssertTrue(element("inbody-import-feedback").waitForNonExistence(timeout: 5))
        XCTAssertEqual(revealFully("inbody-metric-bodyFatMass").value as? String, "16.4")
        XCTAssertEqual(revealFully("inbody-metric-protein").value as? String, "10.8")
        addScreenshotAttachment(named: "inbody-exam-composition")
        waitForElement("inbody-review-continue").tap()
        waitForElement("inbody-review-save").tap()
        XCTAssertTrue(element("inbody-review-screen").waitForNonExistence(timeout: 10))
        revealFully("wellness-link-bodyhistory").tap()
        waitForElement("body-history-inbody-row").tap()
        XCTAssertTrue(waitForElement("inbody-detail-screen").exists)
        let stamp = NSPredicate(format: "label CONTAINS '2024' AND label CONTAINS '12월 25일' AND (label CONTAINS '15:44' OR label CONTAINS '오후 3:44')")
        XCTAssertTrue(app.staticTexts.matching(stamp).firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(revealFully("inbody-composition-card").exists)
        XCTAssertTrue(app.staticTexts["16.4 kg"].exists)
        XCTAssertTrue(app.staticTexts["10.8 kg"].exists)
        addScreenshotAttachment(named: "inbody-exam-saved")
    }

    func testKoreanReviewCorrection() {
        openSourceChoices()
        waitForElement("inbody-import-fixture").tap()
        let bmi = waitForElement("inbody-review-bodyMassIndex")
        XCTAssertEqual(bmi.value as? String, "10")
        addScreenshotAttachment(named: "inbody-review-uncertain")
        waitForElement("inbody-compare-thumbnail").tap()
        XCTAssertTrue(waitForElement("inbody-report-comparison").exists)
        addScreenshotAttachment(named: "inbody-review-compare")
        waitForElement("inbody-compare-report").tap()
        XCTAssertTrue(element("inbody-report-comparison").waitForNonExistence(timeout: 5))
        bmi.tap()
        bmi.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2))
        XCTAssertTrue(bmi.value as? String == "—" || bmi.value as? String == "")
        bmi.typeText("24.7")
        XCTAssertEqual(bmi.value as? String, "24.7")
        addScreenshotAttachment(named: "inbody-review-edit")
        waitForElement("inbody-confirm-bodyMassIndex").tap()
        XCTAssertTrue(bmi.waitForNonExistence(timeout: 5))
        waitForElement("inbody-exclude-score").tap()
        XCTAssertTrue(element("inbody-review-score").waitForNonExistence(timeout: 5))
        XCTAssertEqual(revealFully("inbody-metric-bodyMassIndex").value as? String, "24.7")
        addScreenshotAttachment(named: "inbody-review-confirmed")
        for id in ["inbody-grade-bodyMassIndex", "inbody-grade-muscle-leftArm"] {
            let grade = revealFully(id)
            XCTAssertEqual(grade.value as? String, "미기록")
            grade.tap()
            let standard = app.buttons["표준"].firstMatch
            XCTAssertTrue(standard.waitForExistence(timeout: 5))
            standard.tap()
            let updated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "표준"), object: grade)
            XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 5), .completed)
        }
        _ = revealFully("inbody-grade-fat-rightLeg")
        addScreenshotAttachment(named: "inbody-review-grades")
        waitForElement("inbody-review-continue").tap()
        waitForElement("inbody-review-save").tap()
        XCTAssertTrue(element("inbody-review-screen").waitForNonExistence(timeout: 10))
        revealFully("wellness-link-bodyhistory").tap()
        waitForElement("body-history-inbody-row").tap()
        XCTAssertTrue(revealFully("inbody-obesity-card").exists)
        XCTAssertTrue(app.staticTexts["24.7 kg/m²"].exists)
        XCTAssertTrue(app.staticTexts["표준"].exists)
        XCTAssertTrue(app.staticTexts["표준 이상"].exists)
        XCTAssertFalse(element("inbody-score-banner").exists)
        addScreenshotAttachment(named: "inbody-review-saved")
    }

    func testSourceChooserManualEntryAndVisibleValidation() {
        openSourceChoices()
        addScreenshotAttachment(named: "inbody-source-choices-active")
        let camera = waitForElement("inbody-import-camera")
        XCTAssertTrue(camera.isEnabled)
        camera.tap()
        XCTAssertTrue(waitForElement("inbody-import-feedback").exists)
        addScreenshotAttachment(named: "inbody-camera-unavailable-feedback")

        let manual = waitForElement("inbody-import-manual")
        XCTAssertTrue(manual.isEnabled)
        manual.tap()
        XCTAssertTrue(waitForElement("inbody-review-screen").exists)
        let next = waitForElement("inbody-review-continue")
        XCTAssertGreaterThanOrEqual(next.frame.height, 44)
        next.tap()
        let error = waitForElement("inbody-import-feedback")
        XCTAssertTrue(error.label.contains("Enter at least one measurement"))
        XCTAssertTrue(error.isHittable)
        addScreenshotAttachment(named: "inbody-validation-visible-near-continue")

        let weight = app.textFields["inbody-metric-weight"].firstMatch
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        weight.tap()
        weight.typeText("70.2")
        next.tap()
        let save = waitForElement("inbody-review-save")
        XCTAssertGreaterThanOrEqual(save.frame.height, 44)
        addScreenshotAttachment(named: "inbody-manual-save-destination")
        save.tap()
        XCTAssertTrue(element("inbody-review-screen").waitForNonExistence(timeout: 10))
        XCTAssertTrue(revealFully("wellness-link-bodyhistory").exists)
        XCTAssertTrue(element("wellness-inbody-latest").exists)
    }

    func testSourceChooserOpensNativePhotoPicker() throws {
        openSourceChoices()
        let photo = waitForElement("inbody-import-photo")
        XCTAssertTrue(photo.isEnabled)
        photo.tap()
        let photosTitle = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", ["Photos", "사진", "Photo Library", "사진 보관함"])).firstMatch
        XCTAssertTrue(photosTitle.waitForExistence(timeout: 10), "Native photo picker should open")
        addScreenshotAttachment(named: "inbody-native-photo-picker")
        // The Photos extension refreshes its remote accessibility tree while
        // loading thumbnails. Use the stable header and the phone's three-column
        // grid geometry for the first asset's actual touch.
        let screen = app.frame
        guard screen.width < 600 else { throw XCTSkip("The wide photo picker needs its own thumbnail geometry") }
        let tile = screen.width / 3
        let point = CGPoint(x: tile / 2, y: photosTitle.frame.maxY + tile / 2)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
            .withOffset(CGVector(dx: point.x, dy: point.y)).tap()
        let review = element("inbody-review-screen")
        let feedback = element("inbody-import-feedback")
        let finished = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in review.exists || feedback.exists },
            object: nil
        )
        XCTAssertEqual(XCTWaiter.wait(for: [finished], timeout: 30), .completed)
        if review.exists {
            XCTAssertEqual(app.textFields["inbody-metric-weight"].firstMatch.value as? String, "70.2")
        }
        addScreenshotAttachment(named: "inbody-native-photo-selection-result")
    }

    func testSourceChooserOpensNativePDFPicker() {
        openSourceChoices()
        let pdf = waitForElement("inbody-import-pdf")
        XCTAssertTrue(pdf.isEnabled)
        pdf.tap()
        let filesTitle = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", ["Browse", "둘러보기", "Recents", "최근 항목", "파일"])).firstMatch
        XCTAssertTrue(filesTitle.waitForExistence(timeout: 10), "Native Files picker should open")
        addScreenshotAttachment(named: "inbody-native-pdf-picker")
        // The dedicated simulator can be seeded with a synthetic PDF through
        // the Files provider. Its presence enables an end-to-end assertion.
        let report = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH[c] %@", "DUNE InBody Test")).firstMatch
        if !report.exists {
            let browse = app.buttons["Browse"].firstMatch
            if browse.isHittable { browse.tap() }
            let local = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label IN %@", ["On My iPhone", "On My iPad"])).firstMatch
            if local.isHittable { local.tap() }
        }
        if report.waitForExistence(timeout: 3) {
            report.tap()
            XCTAssertTrue(element("inbody-review-screen").waitForExistence(timeout: 30))
            XCTAssertEqual(app.textFields["inbody-metric-weight"].firstMatch.value as? String, "70.2")
            addScreenshotAttachment(named: "inbody-native-pdf-recognized")
        }
    }

    /// Scroll until an element clears the translucent navigation and tab bars.
    /// XCUI may report a clipped row as hittable even when tapping its center hits the bar.
    private func revealFully(_ identifier: String, maxSwipes: Int = 16) -> XCUIElement {
        let target = element(identifier)
        let screen = app.windows.firstMatch.frame
        if screen.width > screen.height {
            let scroll = app.scrollViews.firstMatch
            for _ in 0..<maxSwipes {
                let viewport = scroll.frame.intersection(screen).insetBy(dx: 10, dy: 24)
                if target.exists, target.isHittable, viewport.contains(target.frame) { return target }
                // Expanded Duo uses a side rail and a native content scroll view.
                // Gesture directly within that scroll view to avoid the system rail.
                if target.exists, target.frame.midY < viewport.midY {
                    scroll.swipeDown(velocity: .slow)
                } else {
                    scroll.swipeUp(velocity: .slow)
                }
            }
            XCTFail("Could not reveal \(identifier) in expanded viewport: \(scroll.frame); target: \(target.frame)")
            return target
        }
        for _ in 0..<maxSwipes {
            let window = app.frame
            let navigation = app.navigationBars.firstMatch
            let tabBar = app.tabBars.firstMatch
            let top = navigation.exists ? navigation.frame.maxY + 12 : window.minY + 110
            let bottom = tabBar.exists ? tabBar.frame.minY - 12 : window.maxY - 85
            if target.exists, target.isHittable, target.frame.minY >= top, target.frame.maxY <= bottom {
                return target
            }
            let down = target.exists && target.frame.minY < top
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: down ? 0.38 : 0.64))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: down ? 0.65 : 0.37))
            from.press(forDuration: 0.12, thenDragTo: to)
        }
        XCTFail("Could not reveal \(identifier) clear of navigation and tab bars")
        return target
    }

    func testBalancedBodyGridOpensMetricAndKeepsInputActionsReachable() {
        var configuration = launchConfiguration
        configuration.shouldSeedMockData = true
        configuration.scenario = .defaultSeeded
        launchApp(with: configuration)
        navigateToWellness()

        let categories = ["weight", "bodyFat", "leanBodyMass", "bmi"]
        let cards = categories.map { revealFully("wellness-card-\($0)") }
        for card in cards {
            XCTAssertTrue(card.exists && card.isHittable)
            XCTAssertGreaterThan(card.frame.width, 0)
            XCTAssertGreaterThan(card.frame.height, 0)
        }
        XCTAssertEqual(cards[0].frame.minY, cards[1].frame.minY, accuracy: 2)
        XCTAssertEqual(cards[2].frame.minY, cards[3].frame.minY, accuracy: 2)
        XCTAssertEqual(cards[0].frame.width, cards[1].frame.width, accuracy: 2)
        XCTAssertEqual(cards[2].frame.width, cards[3].frame.width, accuracy: 2)
        XCTAssertEqual(cards[0].frame.height, cards[1].frame.height, accuracy: 2)
        XCTAssertEqual(cards[2].frame.height, cards[3].frame.height, accuracy: 2)
        XCTAssertGreaterThan(cards[2].frame.minY, cards[0].frame.minY)
        addScreenshotAttachment(named: "inbody-balanced-body-grid")

        let add = revealFully("wellness-add-body-record")
        let importButton = revealFully("wellness-import-inbody")
        XCTAssertTrue(add.isHittable && importButton.isHittable)
        XCTAssertEqual(add.frame.minY, importButton.frame.minY, accuracy: 2)
        XCTAssertEqual(add.frame.width, importButton.frame.width, accuracy: 2)
        addScreenshotAttachment(named: "inbody-balanced-input-actions")

        add.tap()
        XCTAssertTrue(waitForElement(AXID.bodyFormScreen).exists)
        addScreenshotAttachment(named: "inbody-balanced-manual-entry")
        waitForElement(AXID.bodyFormCancel).tap()
        XCTAssertTrue(element(AXID.bodyFormScreen).waitForNonExistence(timeout: 10))
        revealFully("wellness-import-inbody").tap()
        XCTAssertTrue(waitForElement("inbody-import-screen").exists)
        addScreenshotAttachment(named: "inbody-balanced-import-entry")
        waitForElement("inbody-import-back").tap()
        XCTAssertTrue(element("inbody-import-screen").waitForNonExistence(timeout: 10))

        revealFully("wellness-card-weight").tap()
        XCTAssertTrue(waitForElement(AXID.metricDetailScreen("weight"), timeout: 10).exists)
        addScreenshotAttachment(named: "inbody-balanced-weight-navigation")
    }

    func testBodyCardHeaderOpensHistory() {
        navigateToWellness()
        revealFully("wellness-link-bodyhistory").tap()
        XCTAssertTrue(waitForElement("body-history-detail-screen", timeout: 10).exists)
        addScreenshotAttachment(named: "inbody-balanced-history-navigation")
    }

    func testSameReportReimportFillsMissingAssessment() {
        openSourceChoices()
        waitForElement("inbody-import-fixture").tap()
        XCTAssertTrue(waitForElement("inbody-review-screen").exists)
        XCTAssertFalse(element("inbody-import-supplement").exists)
        waitForElement("inbody-review-continue").tap()
        XCTAssertTrue(waitForElement("inbody-review-save").exists)
        waitForElement("inbody-review-save").tap()
        XCTAssertTrue(element("inbody-import-screen").waitForNonExistence(timeout: 10))
        XCTAssertTrue(revealFully("wellness-inbody-latest").exists)
        XCTAssertTrue(waitForElement("wellness-inbody-receipt").label.contains("Saved InBody records (1)"))
        addScreenshotAttachment(named: "inbody-initial-report-without-assessment")

        revealFully("wellness-import-inbody").tap()
        XCTAssertTrue(waitForElement("inbody-import-screen").exists)
        waitForElement("inbody-import-fixture").tap()
        XCTAssertTrue(waitForElement("inbody-review-screen").exists)
        XCTAssertTrue(waitForElement("inbody-import-supplement").exists,
                      "The same report must explain that only missing assessments will be filled")
        addScreenshotAttachment(named: "inbody-reimport-supplement-disclosure")
        waitForElement("inbody-review-continue").tap()
        XCTAssertTrue(waitForElement("inbody-review-save").exists)
        waitForElement("inbody-review-save").tap()
        XCTAssertTrue(element("inbody-import-screen").waitForNonExistence(timeout: 10),
                      "A successful supplement must dismiss the import sheet")
        XCTAssertTrue(revealFully("wellness-inbody-latest").exists)
        let receipt = waitForElement("wellness-inbody-receipt")
        XCTAssertTrue(receipt.label.contains("Missing grades added (1)"),
                      "The receipt must report a repaired record")
        XCTAssertFalse(receipt.label.contains("Saved InBody records"),
                       "The repair must not claim a new record")

        revealFully("wellness-link-bodyhistory").tap()
        XCTAssertTrue(waitForElement("body-history-detail-screen").exists)
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "body-history-inbody-row").count, 1,
                       "Supplementing assessments must not create a second body record")
        waitForElement("body-history-inbody-row").tap()
        XCTAssertTrue(waitForElement("inbody-detail-screen").exists)
        XCTAssertTrue(app.staticTexts["70.2 kg"].exists, "Existing measurement must remain unchanged")
        XCTAssertTrue(revealFully("inbody-region-muscle", maxSwipes: 6).exists)
        XCTAssertTrue(app.staticTexts["Below"].exists)
        XCTAssertTrue(app.staticTexts["Above"].exists)
        addScreenshotAttachment(named: "inbody-reimport-saved-muscle-assessment")
        app.segmentedControls["inbody-region-muscle"].firstMatch.buttons["Body Fat"].tap()
        XCTAssertTrue(waitForElement("inbody-region-fat").exists)
        XCTAssertTrue(app.staticTexts["Below"].exists)
        XCTAssertTrue(app.staticTexts["Above"].exists)
        addScreenshotAttachment(named: "inbody-reimport-saved-fat-assessment")
    }

    func testFixtureImportReviewSaveDetailAndHistory() {
        openSourceChoices()
        addScreenshotAttachment(named: "inbody-import-choices")

        waitForElement("inbody-import-fixture").tap()
        XCTAssertTrue(waitForElement("inbody-review-screen").exists)
        addScreenshotAttachment(named: "inbody-review-measurements")
        let next = waitForElement("inbody-review-continue")
        XCTAssertTrue(next.isEnabled)
        next.tap()
        XCTAssertTrue(app.staticTexts["Past records include only the measurement date, weight, skeletal muscle mass, and body fat percentage."].waitForExistence(timeout: 5))
        let history = waitForElement("inbody-history-toggle-1")
        history.tap()
        addScreenshotAttachment(named: "inbody-past-selection")
        waitForElement("inbody-review-continue").tap()
        XCTAssertTrue(waitForElement("inbody-review-save").exists)
        let count = waitForElement("inbody-save-count")
        XCTAssertTrue(count.label.contains("2") || count.value as? String == "2" || app.staticTexts["2"].exists)
        addScreenshotAttachment(named: "inbody-save-destination")
        waitForElement("inbody-review-save").tap()
        XCTAssertTrue(element("inbody-import-screen").waitForNonExistence(timeout: 10))

        // The saved result is reachable from the Wellness body card.
        let historyLink = revealFully("wellness-link-bodyhistory")
        XCTAssertTrue(element("wellness-inbody-latest").exists)
        addScreenshotAttachment(named: "inbody-saved-wellness")
        historyLink.tap()
        XCTAssertTrue(waitForElement("body-history-detail-screen").exists)
        XCTAssertTrue(waitForElement("body-history-inbody-row").exists)
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "body-history-inbody-row").count, 2)
        addScreenshotAttachment(named: "inbody-unified-body-history")
        waitForElement("body-history-inbody-row").tap()
        XCTAssertTrue(waitForElement("inbody-detail-screen").exists)
        XCTAssertTrue(revealFully("inbody-region-muscle", maxSwipes: 6).exists)
        XCTAssertTrue(app.staticTexts["Below"].exists)
        XCTAssertTrue(app.staticTexts["Above"].exists)
        addScreenshotAttachment(named: "inbody-detail-muscle")

        let regionPicker = app.segmentedControls["inbody-region-muscle"].firstMatch
        XCTAssertTrue(regionPicker.waitForExistence(timeout: 5))
        regionPicker.buttons["Body Fat"].tap()
        XCTAssertTrue(waitForElement("inbody-region-fat").exists)
        addScreenshotAttachment(named: "inbody-detail-fat")

        revealFully("inbody-view-trends", maxSwipes: 6).tap()
        XCTAssertTrue(waitForElement("inbody-trend-screen").exists)
        XCTAssertFalse(app.staticTexts["Two measurements are needed to show a trend."].exists)
        XCTAssertTrue(app.staticTexts["70.2 kg"].exists)
        addScreenshotAttachment(named: "inbody-two-record-trend")
    }
}

#if !targetEnvironment(simulator)
/// Launch normally with the installed store and settings; cancel every path
/// without saving. Independent cases allow a single source to be retested.
@MainActor
final class InBodyDeviceReadOnlyUITests: XCTestCase {
    private var app: XCUIApplication!

    private func openSourceChoices() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.hasPrimaryNavigation(timeout: 30))
        app.navigateToTab("Wellness")
        tap("wellness-toolbar-add")
        tap("wellness-menu-inbody-import")
        XCTAssertTrue(element("inbody-import-screen").waitForExistence(timeout: 15))
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func tap(_ id: String) {
        let control = element(id)
        XCTAssertTrue(control.waitForExistence(timeout: 15))
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in control.isHittable }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 20), .completed,
                       "The visible control should accept a tap: \(id)")
        control.tap()
    }

    private func closePicker() {
        // The iPad Photos picker exposes Cancel separately from the
        // privacy-notice Close button.
        for identifier in ["Cancel", "Close"] {
            let native = app.buttons.matching(identifier: identifier).firstMatch
            if native.isHittable {
                native.tap()
                return
            }
        }
        let buttons = app.buttons.matching(NSPredicate(format: "label IN %@",
            ["Close", "Cancel", "닫기", "취소", "完了", "キャンセル", "閉じる"]))
            .allElementsBoundByIndex.filter { $0.isHittable && $0.identifier != "inbody-import-back" }
        let top = buttons.min { $0.frame.minY < $1.frame.minY }
        XCTAssertNotNil(top, "The presented picker should expose a close or cancel control")
        top?.tap()
    }

    private func verifyManualIsReachableAndDismiss() {
        tap("inbody-import-manual")
        XCTAssertTrue(element("inbody-review-screen").waitForExistence(timeout: 10))
        tap("inbody-import-back")
        tap("inbody-import-back")
        XCTAssertTrue(element("inbody-import-screen").waitForNonExistence(timeout: 10))
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testManualValidationAndBack() {
        openSourceChoices()
        for _ in 0..<3 {
            tap("inbody-import-manual")
            XCTAssertTrue(element("inbody-review-screen").waitForExistence(timeout: 10))
            XCTAssertGreaterThanOrEqual(element("inbody-review-continue").frame.height, 44)
            tap("inbody-review-continue")
            XCTAssertTrue(element("inbody-import-feedback").waitForExistence(timeout: 5))
            tap("inbody-import-back")
        }
        tap("inbody-import-back")
        XCTAssertTrue(element("inbody-import-screen").waitForNonExistence(timeout: 10))
    }

    func testPhotoPickerReturnsToSource() {
        openSourceChoices()
        tap("inbody-import-photo")
        let photos = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@",
            ["Photos", "Photo Library", "사진", "사진 보관함", "写真"])).firstMatch
        XCTAssertTrue(photos.waitForExistence(timeout: 15))
        closePicker()
        XCTAssertTrue(photos.waitForNonExistence(timeout: 10))
        verifyManualIsReachableAndDismiss()
    }

    func testPDFPickerReturnsToSource() {
        openSourceChoices()
        tap("inbody-import-pdf")
        let files = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@",
            ["Browse", "Recents", "둘러보기", "최근 항목", "파일", "ブラウズ", "最近使った項目"])).firstMatch
        XCTAssertTrue(files.waitForExistence(timeout: 15))
        if app.frame.width >= 1000 && app.frame.width > app.frame.height {
            // The observed landscape iPad Files sheet renders its X button
            // at the upper-left of the modal but omits it from the app's AX tree.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.22, dy: 0.244)).tap()
        } else {
            closePicker()
        }
        XCTAssertTrue(files.waitForNonExistence(timeout: 10))
        verifyManualIsReachableAndDismiss()
    }

    func testCameraReturnsToSource() {
        openSourceChoices()
        tap("inbody-import-camera")
        // The native iOS 27 scanner labels its mode control "Shutter"
        // ("셔터" in Korean) and displays an instruction to position the document.
        let scanner = app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS[c] %@ OR label CONTAINS[c] %@ OR label CONTAINS[c] %@ OR label CONTAINS[c] %@",
            "Shutter", "셔터", "문서가 보이게", "シャッター"
        )).firstMatch
        XCTAssertTrue(scanner.waitForExistence(timeout: 15), "The real document scanner should present its capture controls")
        closePicker()
        verifyManualIsReachableAndDismiss()
    }
}
#endif

/// Uses the dedicated InBody in-memory fixture. On a physical iPad this
/// launches without resetting preferences or opening the user's data store.
@MainActor
final class InBodyVisualHistoryUITests: UITestBaseCase {
    override var shouldResetState: Bool { false }
    override var initialTabSelectionArgument: String? { "wellness" }
    override var additionalLaunchArguments: [String] {
        let fixture = ["--uitest-inbody-history-fixture", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
#if targetEnvironment(simulator)
        return fixture + ["--ui-test-theme", "redBreath", "--ui-test-style", "dark"]
#else
        return fixture
#endif
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @discardableResult
    private func tap(_ id: String) -> XCUIElement {
        let control = element(id)
        if !control.isHittable && (id.hasPrefix("inbody-") || id == "wellness-link-bodyhistory") {
            _ = app.scrollToHittableElementIfNeeded(id, maxSwipes: 12)
        }
        XCTAssertTrue(control.waitForExistence(timeout: 12), id)
        XCTAssertTrue(control.isHittable, id)
        control.tap()
        return control
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func openHistory() {
        navigateToWellness()
        tap("wellness-link-bodyhistory")
        XCTAssertTrue(element("body-history-detail-screen").waitForExistence(timeout: 15))
    }

    private func assertCount(_ identifier: String, equals count: Int) {
        let control = element(identifier)
        let predicate = NSPredicate { _, _ in
            guard control.exists else { return false }
            let label = control.label
            let value = control.value as? String
            if let value, Int(value) == count { return true }
            guard let digits = label.range(of: #"[0-9]+"#, options: .regularExpression) else { return false }
            return Int(label[digits]) == count
        }
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 12), .completed, "\(identifier) expected \(count), actual label: \(control.label), value: \(String(describing: control.value))")
    }

    func testFullReportHistoryAndMetricTrends() {
        openHistory()
        tap("body-history-source-inbody")
        assertCount("body-history-count", equals: 119)
        XCTAssertTrue(element("body-history-inbody-row").exists)
        capture("inbody-history-119-reports")
        tap("body-history-source-manual")
        assertCount("body-history-count", equals: 1)
        XCTAssertFalse(element("body-history-inbody-row").exists)
        capture("inbody-history-manual-source")
        tap("body-history-source-all")
        tap("body-history-mode-metrics")
        XCTAssertTrue(element("body-history-metric-weight").exists)
        XCTAssertTrue(element("body-history-metric-bodyMassIndex").exists)
        capture("inbody-history-metric-grid")
        tap("body-history-metric-bodyMassIndex")
        XCTAssertTrue(element("body-history-metric-detail").waitForExistence(timeout: 10))
        tap("body-history-metric-period-all")
        tap("body-history-metric-source-inbody")
        assertCount("body-history-metric-count", equals: 119)
        XCTAssertTrue(element("body-history-metric-chart").exists)
        XCTAssertTrue(element("body-history-point-list").exists)
        capture("inbody-history-bmi-all-inbody")
        tap("body-history-metric-source-healthkit")
        assertCount("body-history-metric-count", equals: 1)
        XCTAssertTrue(app.staticTexts["Synthetic Scale"].exists)
        capture("inbody-history-bmi-healthkit-source")
        tap("body-history-metric-source-all")
        assertCount("body-history-metric-count", equals: 120)
        capture("inbody-history-bmi-merged-no-duplicates")
    }

    func testMeasurementEventSourceDetails() {
        openHistory()
        tap("body-history-source-healthkit")
        let healthRecord = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "body-history-row-healthkit-")).firstMatch
        XCTAssertTrue(healthRecord.waitForExistence(timeout: 10))
        XCTAssertTrue(healthRecord.isHittable)
        healthRecord.tap()
        XCTAssertTrue(element("body-history-event-detail").waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label == %@", "Synthetic Scale")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label IN %@", ["건강 앱에서 가져온 읽기 전용 기록이에요.", "This Health App record is read-only."])).firstMatch.exists)
        capture("inbody-history-healthkit-event-detail")
        let back = app.navigationBars["Measurement Details"].buttons.firstMatch
        XCTAssertTrue(back.exists)
        back.tap()
        XCTAssertTrue(element("body-history-detail-screen").waitForExistence(timeout: 10))
        tap("body-history-source-manual")
        tap("body-history-row-manual-0")
        XCTAssertTrue(element("body-history-event-detail").waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "71.9")).firstMatch.exists)
        capture("inbody-history-manual-event-detail")
    }

    func testInBodyDetailedAnalysisControls() {
        openHistory()
        tap("body-history-source-inbody")
        tap("body-history-inbody-row")
        XCTAssertTrue(element("inbody-detail-screen").waitForExistence(timeout: 15))
        capture("inbody-visual-result-hero")
        tap("inbody-reference-range")
        let reference = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "59–80")).firstMatch
        XCTAssertTrue(reference.waitForExistence(timeout: 5))
        capture("inbody-visual-reference-range")
        let muscle = element("inbody-region-muscle")
        if !muscle.isHittable { _ = app.scrollToHittableElementIfNeeded("inbody-region-muscle", maxSwipes: 14) }
        XCTAssertTrue(muscle.exists)
        let leftArm = element("inbody-region-leftArm")
        if !leftArm.isHittable { _ = app.scrollToHittableElementIfNeeded("inbody-region-leftArm", maxSwipes: 6) }
        XCTAssertTrue(leftArm.isHittable)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label IN %@", ["정면", "Front"])).firstMatch.exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label IN %@", ["뒷면", "Back View"])).firstMatch.exists)
        capture("inbody-visual-muscle")
        tap("inbody-region-leftArm")
        XCTAssertTrue(element("inbody-region-leftArm").isSelected)
        if !muscle.isHittable { _ = app.scrollToHittableElementIfNeeded("inbody-region-muscle", maxSwipes: 5, direction: .down) }
        let fat = app.segmentedControls["inbody-region-muscle"].firstMatch.buttons.matching(NSPredicate(format: "label IN %@", ["체지방", "Body Fat"])).firstMatch
        XCTAssertTrue(fat.waitForExistence(timeout: 5))
        fat.tap()
        XCTAssertTrue(element("inbody-region-fat").waitForExistence(timeout: 10))
        capture("inbody-visual-fat")
        tap("inbody-impedance-frequency-100")
        tap("inbody-impedance-100-rightArm")
        XCTAssertTrue((element("inbody-impedance-100-rightArm").value as? String)?.contains("246") == true)
        XCTAssertTrue(element("inbody-impedance-card").exists)
        capture("inbody-visual-impedance")
        let exerciseToggleBefore = element("inbody-exercises-expand").label
        tap("inbody-exercises-expand")
        XCTAssertTrue(element("inbody-exercise-card").exists)
        XCTAssertNotEqual(element("inbody-exercises-expand").label, exerciseToggleBefore)
        capture("inbody-visual-exercises")
        tap("inbody-regional-water-expand")
        XCTAssertTrue(element("inbody-water-card").exists)
        capture("inbody-visual-water")
        XCTAssertTrue(app.scrollToElementIfNeeded("inbody-source-card", maxSwipes: 12))
        let device = app.staticTexts["InBody270"]
        if !device.isHittable { _ = app.scrollToHittableElementIfNeeded("InBody270", maxSwipes: 5) }
        XCTAssertTrue(device.isHittable)
        capture("inbody-visual-source")
    }

    func testReportTrendRouteShowsFullHistory() {
        openHistory()
        tap("body-history-source-inbody")
        tap("body-history-inbody-row")
        tap("inbody-view-trends")
        XCTAssertTrue(element("inbody-trend-screen").waitForExistence(timeout: 10))
        XCTAssertTrue(element("inbody-trend-metric").exists)
        XCTAssertTrue(element("inbody-trend-chart").exists)
        XCTAssertTrue(element("inbody-trend-record").exists)
        capture("inbody-report-weight-trend")
    }
}

#if !targetEnvironment(simulator)
/// Normal installed data, no fixture, no reset, no save or deletion.
@MainActor
final class InBodyPhysicalHistoryReadOnlyUITests: XCTestCase {
    func testRealDeviceSourceNavigation() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting", "--uitest-initial-tab", "wellness"]
        app.launch()
        XCTAssertTrue(app.hasPrimaryNavigation(timeout: 30))
        app.navigateToTab("Wellness")
        func tap(_ identifier: String) {
            let element = app.descendants(matching: .any)[identifier].firstMatch
            if !element.isHittable { _ = app.scrollToHittableElementIfNeeded(identifier, maxSwipes: 12) }
            XCTAssertTrue(element.waitForExistence(timeout: 15), identifier)
            XCTAssertTrue(element.isHittable, identifier)
            element.tap()
        }
        tap("wellness-link-bodyhistory")
        XCTAssertTrue(app.descendants(matching: .any)["body-history-detail-screen"].firstMatch.waitForExistence(timeout: 15))
        tap("body-history-source-healthkit")
        let count = app.descendants(matching: .any)["body-history-count"].firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 15))
        // The iPad's actual store may have any number of samples. Do not print
        // values or alter permissions. A source filter must hide InBody reports.
        XCTAssertFalse(app.descendants(matching: .any)["body-history-inbody-row"].firstMatch.exists)
        tap("body-history-source-inbody")
        XCTAssertTrue(count.exists)
        tap("body-history-source-all")
        tap("body-history-mode-metrics")
        XCTAssertTrue(app.descendants(matching: .any)["body-history-mode-metrics"].firstMatch.exists)
    }
}
#endif
