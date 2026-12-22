@preconcurrency import XCTest

/// Exercises the production entry points and the real development-mode StoreKit dialog.
/// Each fixture provides only the preceding qualifying days; the UI contributes the final day.
@MainActor
final class AppStoreRatingUITests: SeededUITestBaseCase {
    @MainActor
    override func setUp() async throws {
        // The isolated fixture for each route is supplied before its first launch.
        continueAfterFailure = false
    }

    func testNativeRatingAfterTodayCondition() throws {
        try launchRatingScenario(tab: "today", arguments: [
            "--ui-test-rating-today-ready", "--ui-visual-condition-components-fixture"
        ])
        openConditionAndReturn()
        assertNativeReviewAndDismiss(from: "Today-condition")
        XCTAssertTrue(waitForElement(AXID.dashboardHeroCondition).isHittable)
    }

    func testNativeRatingAfterLifeQuickJournal() throws {
        try launchRatingScenario(tab: "life", arguments: [
            "--ui-test-rating-life-ready", "--ui-hero-rhythm-fixtures"
        ])
        let quickID = try pinMorningStretch()
        tapReachable(quickID)
        let record = waitForElement("life-quick-record-hero")
        let result = revealQuickRecordResult()
        let didNotDo = result.buttons["Did not do"].firstMatch
        XCTAssertTrue(didNotDo.isHittable)
        didNotDo.tap()
        XCTAssertTrue(didNotDo.isSelected)
        XCTAssertFalse(nativeReviewDismissButton().exists)

        let save = app.buttons["life-quick-record-save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5) && save.isEnabled && save.isHittable)
        save.tap()
        XCTAssertTrue(record.waitForNonExistence(timeout: 8))
        assertNativeReviewAndDismiss(from: "Life-quick-journal")

        let receipt = waitForElement("life-quick-record-receipt")
        XCTAssertTrue(receipt.label.contains("Morning Stretch"))
        XCTAssertTrue(receipt.label.contains("Did not do"))
        tapReachable(quickID, direction: .up)
        XCTAssertTrue(revealQuickRecordResult().buttons["Did not do"].firstMatch.isSelected,
                      "Not Now must preserve the saved manual record when reopened")
        app.buttons["life-quick-record-cancel"].firstMatch.tap()
        XCTAssertTrue(record.waitForNonExistence(timeout: 5))
    }

    func testNativeRatingAfterWellnessLastNight() throws {
        try launchRatingScenario(tab: "wellness", arguments: [
            "--ui-test-rating-wellness-ready", "--uitest-night-sleep-scenario", "full",
            "--ui-disable-animations"
        ])
        openLastNightAndReturn()
        assertNativeReviewAndDismiss(from: "Wellness-last-night")
        XCTAssertTrue(waitForElement("wellness-night-sleep-link").isHittable)
    }

    func testExistingVersionSuppressesOtherRatingSource() throws {
        // The fixture claims the existing shared version using the legacy workout key.
        // The newly eligible Today route must respect it.
        try launchRatingScenario(tab: "today", arguments: [
            "--ui-test-rating-version-requested", "--ui-test-rating-today-ready",
            "--ui-visual-condition-components-fixture"
        ])
        openConditionAndReturn()
        assertReviewDoesNotAppear("Today must respect the existing version claim")
        XCTAssertTrue(waitForElement(AXID.dashboardHeroCondition).isHittable)
    }

    func testSettingsRateDUNE() throws {
        try launchRatingScenario(tab: "today", arguments: [
            "--ui-test-rating-version-requested", "--ui-test-rate-dune-url"
        ])
        navigateToSettings()
        openSettingsCategory(AXID.settingsHubAbout)
        let rate = waitForElement("settings-row-rate-dune")
        let whatsNew = waitForElement(AXID.settingsRowWhatsNew)
        let version = waitForElement(AXID.settingsRowVersion)
        XCTAssertTrue(rate.isEnabled && rate.isHittable)
        XCTAssertEqual(rate.label, "Rate DUNE")
        XCTAssertLessThan(whatsNew.frame.minY, rate.frame.minY)
        XCTAssertLessThan(rate.frame.minY, version.frame.minY)
        captureScreens(named: "Settings-About-Rate-DUNE", hierarchy: app)

        rate.tap()
        // Exercise the production action. The DEBUG OpenURLAction records the exact
        // outgoing URL at the host boundary since the simulator may lack App Store.
        let opened = waitForElement("settings-rate-dune-opened-url")
        XCTAssertEqual(opened.label, "https://apps.apple.com/app/id6759668686?action=write-review")
        captureScreens(named: "Settings-Rate-DUNE-openURL", hierarchy: app)
    }

    private func launchRatingScenario(tab: String, arguments: [String]) throws {
        var configuration = launchConfiguration
        configuration.initialTabSelectionArgument = tab
        configuration.additionalArguments = [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-morningBriefingDisabled", "YES"
        ] + arguments
        launchApp(with: configuration)
        try waitForInitialScreenReady()
    }

    private func tapReachable(_ identifier: String, direction: ScrollDirection = .up) {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(identifier, maxSwipes: 6, direction: direction),
                      "\(identifier) should be reachable")
        waitForElement(identifier).tap()
    }

    private func openConditionAndReturn() {
        navigateToDashboard()
        tapReachable(AXID.dashboardHeroCondition)
        let detail = waitForElement(AXID.conditionScoreDetailScreen, timeout: 10)
        assertReviewDoesNotAppear("Review must wait until returning from Condition Score")
        tapNativeBack()
        XCTAssertTrue(detail.waitForNonExistence(timeout: 8))
        XCTAssertTrue(waitForElement(AXID.dashboardHeroCondition).exists)
    }

    private func openLastNightAndReturn() {
        navigateToWellness()
        tapReachable("wellness-night-sleep-link")
        let detail = waitForElement("night-sleep-screen", timeout: 8)
        _ = waitForElement("night-sleep-stage-chart", timeout: 8)
        assertReviewDoesNotAppear("Review must wait until returning from Last Night's Sleep")
        tapNativeBack()
        XCTAssertTrue(detail.waitForNonExistence(timeout: 8))
        XCTAssertTrue(waitForElement("wellness-night-sleep-link").exists)
    }

    private func tapNativeBack() {
        // Duo exposes the native back button in a separate rail.
        let railBack = app.buttons["BackButton"].firstMatch
        let back = railBack.exists && railBack.isHittable
            ? railBack : app.navigationBars.buttons.firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5) && back.isHittable)
        back.tap()
    }

    private func pinMorningStretch() throws -> String {
        navigateToLife()
        tapReachable("life-journal-pins")
        let pins = app.switches.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "life-journal-pin-", "Morning Stretch"
        ))
        let pin = pins.firstMatch
        XCTAssertTrue(pin.waitForExistence(timeout: 5))
        XCTAssertEqual(pins.count, 1)
        let quickID = pin.identifier.replacingOccurrences(of: "life-journal-pin-", with: "life-journal-quick-")
        if pin.value as? String != "1" {
            let control = pin.switches.firstMatch
            XCTAssertTrue(control.exists && control.isHittable)
            control.tap()
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "1"), object: pin)
            XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed)
        }
        app.buttons["life-journal-pins-save"].firstMatch.tap()
        return quickID
    }

    private func revealQuickRecordResult() -> XCUIElement {
        let form = app.collectionViews.firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 5))
        let picker = app.segmentedControls["life-quick-record-result"].firstMatch
        for _ in 0..<5 where !picker.exists { form.swipeUp(velocity: .slow) }
        XCTAssertTrue(app.revealFullyVisible("life-quick-record-result", in: form, maxMoves: 6))
        return picker
    }

    private func nativeReviewHost() -> XCUIApplication {
        if app.buttons.matching(identifier: "star").firstMatch.exists { return app }
        return XCUIApplication(bundleIdentifier: "com.apple.springboard")
    }

    private func nativeReviewDismissButton() -> XCUIElement {
        // StoreKit may use the system language independently of the fixture's app language.
        nativeReviewHost().buttons.matching(NSPredicate(
            format: "label IN %@", ["Not Now", "지금 안 함", "今はしない"]
        )).firstMatch
    }

    private func assertReviewDoesNotAppear(_ message: String) {
        let appeared = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.nativeReviewDismissButton().exists
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [appeared], timeout: 4), .timedOut, message)
    }

    private func assertNativeReviewAndDismiss(from source: String) {
        let appeared = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.nativeReviewDismissButton().exists
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [appeared], timeout: 12), .completed,
                       "Real StoreKit review should appear from \(source).\n\(app.debugDescription)")
        let host = nativeReviewHost()
        XCTAssertTrue(host.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "Dune")).firstMatch.exists,
                      "Native dialog should name DUNE.\n\(host.debugDescription)")
        XCTAssertEqual(host.buttons.matching(identifier: "star").count, 5,
                       "Native StoreKit dialog should expose five star controls")
        captureScreens(named: "StoreKit-review-\(source)", hierarchy: host)
        let dismiss = nativeReviewDismissButton()
        XCTAssertTrue(dismiss.isHittable)
        dismiss.tap()
        XCTAssertTrue(dismiss.waitForNonExistence(timeout: 8))
    }

    private func captureScreens(named name: String, hierarchy: XCUIApplication) {
        // Duo has an inactive display whose screenshot API can fail. The main
        // display captures the entire active viewport, including system dialogs.
        let shot = XCUIScreen.main.screenshot()
        let image = shot.image
        let width = image.cgImage?.width ?? Int(image.size.width * image.scale)
        let height = image.cgImage?.height ?? Int(image.size.height * image.scale)
        let screenshot = XCTAttachment(screenshot: shot)
        screenshot.name = "\(name)-screen-main-\(width)x\(height)"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let accessibility = XCTAttachment(string: hierarchy.debugDescription)
        accessibility.name = "\(name)-AX"
        accessibility.lifetime = .keepAlways
        add(accessibility)
    }
}
