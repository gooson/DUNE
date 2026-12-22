import XCTest

@MainActor
final class WatchIntakeUITests: WatchUITestBaseCase {
    override var shouldSeedMockData: Bool { false }

    override var additionalLaunchArguments: [String] {
        if name.contains("testCoffeeEditsBothAmountsAndUndoesOneEntry") {
            return ["--ui-test-intake", "-workoutBackupIncomplete", "NO",
                    "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        }
        return ["--ui-test-intake", "-workoutBackupIncomplete", "YES",
         "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    func testHomeRecordsWaterAndUndoesIt() throws {
        ensureHomeVisible()
        let open = app.buttons["watch-intake-open"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 8), "Intake entry should be on the idle home")
        XCTAssertTrue(open.isHittable, "Intake entry should be usable without scrolling")
        let menu = app.buttons["watch-workout-menu-open"].firstMatch
        let settings = app.buttons["watch-home-posture-settings"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "Workout menu should remain in the home toolbar")
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "Settings should remain in the home toolbar")
        XCTAssertTrue(menu.isHittable)
        XCTAssertTrue(settings.isHittable)
        XCTAssertFalse(open.frame.intersects(menu.frame))
        XCTAssertFalse(open.frame.intersects(settings.frame))
        let backup = app.buttons["workout-backup-incomplete"].firstMatch
        XCTAssertTrue(backup.waitForExistence(timeout: 5), "The backup warning fixture should be visible")
        XCTAssertFalse(open.frame.intersects(backup.frame), "Backup warning must leave the intake entry usable")
        addScreenshotAttachment(named: "watch-design-map-H01-intake-entry")
        open.tap()

        let summary = app.descendants(matching: .any)["watch-intake-summary"].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 5), "Today’s intake summary should open")
        let water = app.buttons["watch-intake-water-250"].firstMatch
        let water500 = app.buttons["watch-intake-water-500"].firstMatch
        XCTAssertTrue(water.waitForExistence(timeout: 5))
        XCTAssertTrue(water500.waitForExistence(timeout: 5))
        XCTAssertTrue(water.isHittable)
        XCTAssertTrue(water500.isHittable)
        XCTAssertGreaterThanOrEqual(water.frame.height, 52)
        XCTAssertGreaterThanOrEqual(water500.frame.height, 52)
        XCTAssertGreaterThanOrEqual(water500.frame.minX - water.frame.maxX, 7,
                                    "The two water presets need separate touch targets")
        XCTAssertFalse(water.frame.intersects(backup.frame))
        XCTAssertFalse(water500.frame.intersects(backup.frame))
        let coffee = app.buttons["watch-intake-coffee-open"].firstMatch
        XCTAssertTrue(coffee.isHittable, "Coffee should be in reach without scrolling")
        XCTAssertGreaterThanOrEqual(coffee.frame.height, 44)
        XCTAssertFalse(coffee.frame.intersects(backup.frame))
        addScreenshotAttachment(named: "watch-design-map-intake-quick-entry")
        water.tap()

        let confirmation = app.descendants(matching: .any)["watch-intake-confirmation"].firstMatch
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5), "Local save should show a confirmation")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "250 mL")).firstMatch.exists,
                      "Confirmation should identify the recorded amount")
        let delivery = app.descendants(matching: .any)["watch-intake-delivery"].firstMatch
        XCTAssertTrue(delivery.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(delivery.frame.maxY, backup.frame.minY)
        addScreenshotAttachment(named: "watch-design-map-intake-250-confirmation")

        let undo = app.buttons["watch-intake-undo"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "A fresh entry should be reversible")
        XCTAssertGreaterThanOrEqual(undo.frame.height, 52)
        XCTAssertFalse(undo.frame.intersects(backup.frame),
                       "Undo must stay clear of the persistent backup warning")
        undo.tap()
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        XCTAssertFalse(undo.exists, "Undo should no longer be offered for an undone entry")
        let options = app.buttons["watch-intake-quick-options"].firstMatch
        XCTAssertTrue(options.waitForExistence(timeout: 5))
        XCTAssertTrue(options.isHittable)
        XCTAssertLessThanOrEqual(delivery.frame.maxY, backup.frame.minY)
        XCTAssertLessThanOrEqual(options.frame.maxY, backup.frame.minY)
        addScreenshotAttachment(named: "watch-design-map-intake-undone")
        options.tap()
        XCTAssertTrue(water.waitForExistence(timeout: 5))
    }

    func testCoffeeEditsBothAmountsAndUndoesOneEntry() throws {
        ensureHomeVisible()
        app.buttons["watch-intake-open"].firstMatch.tap()
        let coffee = app.buttons["watch-intake-coffee-open"].firstMatch
        XCTAssertTrue(coffee.waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "watch-design-map-H06-coffee-start")
        coffee.tap()

        let mg = app.buttons["watch-intake-coffee-mg"].firstMatch
        XCTAssertTrue(mg.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["watch-intake-coffee-cups"].firstMatch.exists)
        addScreenshotAttachment(named: "watch-design-map-H06-coffee-editor")
        if !mg.isHittable { app.swipeUp() }
        mg.tap()
        app.buttons["watch-intake-value-more"].firstMatch.tap()
        let done = app.buttons["watch-intake-value-done"].firstMatch
        let input = app.descendants(matching: .any)["watch-intake-value-input"].firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(input.frame.width, 70, "The editor needs space for four digits and padding")
        addScreenshotAttachment(named: "watch-design-map-H06-coffee-caffeine")
        if !done.isHittable || done.frame.maxY > app.frame.maxY { app.swipeUp() }
        done.tap()

        let ml = app.buttons["watch-intake-coffee-ml"].firstMatch
        XCTAssertTrue(ml.waitForExistence(timeout: 5))
        if !ml.isHittable { app.swipeUp() }
        ml.tap()
        let water = app.switches["watch-intake-coffee-water"].firstMatch
        XCTAssertTrue(water.waitForExistence(timeout: 5))
        if !water.isHittable { app.swipeUp() }
        water.tap()
        addScreenshotAttachment(named: "watch-design-map-H06-coffee-volume")
        if !done.isHittable || done.frame.maxY > app.frame.maxY { app.swipeUp() }
        done.tap()
        let less = app.buttons["watch-intake-coffee-less"].firstMatch
        if !less.isHittable { app.swipeDown() }
        less.tap()
        XCTAssertTrue(app.descendants(matching: .any)["watch-intake-coffee-cups"].firstMatch.label.contains("반 잔"))
        XCTAssertTrue(mg.label.contains("53"), "Half a cup should round the edited caffeine once")
        XCTAssertTrue(ml.label.contains("125"), "Half a cup should scale the drink volume")
        addScreenshotAttachment(named: "watch-design-map-H06-coffee-half-cup")

        let save = app.buttons["watch-intake-coffee-save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        if !save.isHittable || save.frame.maxY > app.frame.maxY { app.swipeUp() }
        XCTAssertTrue(save.isHittable)
        addScreenshotAttachment(named: "watch-design-map-H06-coffee-save")
        save.tap()
        XCTAssertTrue(app.descendants(matching: .any)["watch-intake-confirmation"].firstMatch.waitForExistence(timeout: 5))
        let volume = app.staticTexts["watch-intake-coffee-volume-confirmation"].firstMatch
        XCTAssertTrue(volume.waitForExistence(timeout: 5), "Saved coffee should show its drink and water amount")
        XCTAssertTrue(volume.label.contains("125"))
        addScreenshotAttachment(named: "watch-design-map-H07-coffee-confirmation")
        let undo = app.buttons["watch-intake-undo"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        if !undo.isHittable { app.swipeUp() }
        undo.tap()
        XCTAssertFalse(undo.exists, "Undo should remove the combined coffee entry")
    }
}

@MainActor
final class WatchIntakeRecentUITests: WatchUITestBaseCase {
    private let persistenceID = UUID().uuidString
    override var shouldSeedMockData: Bool { false }
    override var additionalLaunchArguments: [String] {
        var arguments = ["--ui-test-intake", "-workoutBackupIncomplete", "NO",
                         "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if !name.contains("testNoRecentRecordKeepsManualAndPresetEntry") {
            arguments.append("--ui-test-intake-recent")
        }
        if name.contains("testRepeatedIntakeQueuePersistsAcrossRelaunchAndUndo") {
            arguments += ["--ui-test-intake-persistent-id", persistenceID]
        }
        return arguments
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func reveal(_ id: String) -> XCUIElement {
        let target = element(id)
        XCTAssertTrue(target.waitForExistence(timeout: 5), "Missing \(id)")
        let viewport = app.frame.insetBy(dx: 0, dy: 18)
        func isVisible() -> Bool {
            target.isHittable && viewport.contains(CGPoint(x: target.frame.midX, y: target.frame.midY))
        }
        if isVisible() { return target }

        // A full swipe can pass a small Watch control entirely. Scan in both
        // directions in short, settled steps without relying on stale AX frames.
        let towardBottomFirst = target.frame.midY >= viewport.midY
            || id == "watch-intake-summary" || id == "watch-intake-more"
        let upper = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
        let lower = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
        for towardBottom in [towardBottomFirst, !towardBottomFirst] {
            let start = towardBottom ? lower : upper
            let end = towardBottom ? upper : lower
            for _ in 0..<10 {
                start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow,
                            thenHoldForDuration: 0.1)
                if isVisible() { return target }
            }
        }
        XCTAssertTrue(isVisible(), "\(id) should be reachable")
        return target
    }

    private func tap(_ id: String) {
        let button = reveal(id)
        XCTAssertTrue(button.isEnabled)
        button.tap()
    }

    private func assertLabel(_ id: String, contains expected: String) {
        let target = element(id)
        XCTAssertTrue(target.waitForExistence(timeout: 5))
        let condition = NSPredicate(format: "label CONTAINS %@", expected)
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: condition, object: target)],
                                     timeout: 5), .completed,
                       "\(id) should display \(expected), found \(target.label)")
    }

    private func openIntake() {
        ensureHomeVisible()
        tap("watch-intake-open")
    }

    private func assertLocalSave() {
        assertLabel("watch-intake-confirmation", contains: "Saved on Watch")
        let delivery = element("watch-intake-delivery")
        XCTAssertTrue(delivery.waitForExistence(timeout: 5))
        XCTAssertTrue(delivery.label.contains("Waiting for iPhone") || delivery.label.contains("transfer failed"),
                      "The isolated test must show local queued delivery or a transfer failure")
    }

    private func undoAndReturnToQuickOptions() {
        tap("watch-intake-undo")
        assertLabel("watch-intake-confirmation", contains: "Intake removed")
        XCTAssertFalse(element("watch-intake-undo").exists)
        tap("watch-intake-quick-options")
    }

    func testRepeatWaterLocallyAndUndo() {
        openIntake()
        let water = reveal("watch-intake-repeat-water")
        XCTAssertTrue(water.label.contains("325 mL"))
        XCTAssertGreaterThanOrEqual(water.frame.height, 52)
        let coffee = element("watch-intake-repeat-caffeine")
        XCTAssertTrue(coffee.waitForExistence(timeout: 5))
        XCTAssertTrue(coffee.label.contains("85 mg"))
        XCTAssertFalse(water.frame.intersects(coffee.frame))
        addScreenshotAttachment(named: "watch-design-map-intake-recent-options")
        water.tap()
        assertLocalSave()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "325 mL")).firstMatch.exists)
        addScreenshotAttachment(named: "watch-design-map-intake-repeat-water-saved")
        tap("watch-intake-quick-options")
        assertLabel("watch-intake-summary", contains: "325 mL")
        tap("watch-intake-repeat-water")
        assertLocalSave()
        assertLabel("watch-intake-summary", contains: "650 mL")
        undoAndReturnToQuickOptions()
        assertLabel("watch-intake-summary", contains: "325 mL")
        XCTAssertFalse(element("watch-intake-summary").label.contains("650 mL"))
        assertLabel("watch-intake-repeat-water", contains: "325 mL")
        _ = reveal("watch-intake-summary")
        addScreenshotAttachment(named: "watch-design-map-intake-repeat-water-undone")
    }

    func testRepeatCoffeeWithIncludedWaterAndUndo() {
        openIntake()
        let coffee = reveal("watch-intake-repeat-caffeine")
        XCTAssertTrue(coffee.label.contains("Test latte"))
        XCTAssertTrue(coffee.label.contains("85 mg"))
        XCTAssertTrue(coffee.label.contains("275 mL"))
        XCTAssertGreaterThanOrEqual(coffee.frame.height, 52)
        addScreenshotAttachment(named: "watch-design-map-intake-recent-coffee")
        coffee.tap()
        assertLocalSave()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "85 mg")).firstMatch.exists)
        assertLabel("watch-intake-coffee-volume-confirmation", contains: "275 mL counted toward water")
        addScreenshotAttachment(named: "watch-design-map-intake-repeat-coffee-saved")
        assertLabel("watch-intake-summary", contains: "85 mg")
        assertLabel("watch-intake-summary", contains: "275 mL")
        undoAndReturnToQuickOptions()
        assertLabel("watch-intake-summary", contains: "No intake recorded today")
        assertLabel("watch-intake-repeat-caffeine", contains: "85 mg")
        _ = reveal("watch-intake-summary")
        addScreenshotAttachment(named: "watch-design-map-intake-repeat-coffee-undone")
    }

    func testRepeatedIntakeQueuePersistsAcrossRelaunchAndUndo() {
        openIntake()
        tap("watch-intake-repeat-water")
        assertLocalSave()
        tap("watch-intake-quick-options")
        tap("watch-intake-repeat-caffeine")
        assertLocalSave()
        assertLabel("watch-intake-coffee-volume-confirmation", contains: "275 mL counted toward water")
        assertLabel("watch-intake-summary", contains: "600 mL")
        assertLabel("watch-intake-summary", contains: "85 mg")
        tap("watch-intake-quick-options")

        // The same isolated snapshot and queued local commands must be loaded from disk.
        launchApp()
        openIntake()
        assertLabel("watch-intake-repeat-water", contains: "325 mL")
        assertLabel("watch-intake-repeat-caffeine", contains: "85 mg")
        assertLabel("watch-intake-repeat-caffeine", contains: "275 mL")
        assertLabel("watch-intake-summary", contains: "600 mL")
        assertLabel("watch-intake-summary", contains: "85 mg")
        XCTAssertTrue(app.staticTexts["Waiting for iPhone"].firstMatch.waitForExistence(timeout: 5))
        _ = reveal("watch-intake-summary")
        addScreenshotAttachment(named: "watch-design-map-intake-persistent-first-relaunch")

        // The summary is below the repeat controls. Offscreen Watch AX frames can
        // be stale, so return toward the top of the intake scroll explicitly.
        let recentCoffee = element("watch-intake-repeat-caffeine")
        for _ in 0..<6 {
            if recentCoffee.isHittable && app.frame.contains(recentCoffee.frame) { break }
            app.swipeDown()
        }
        tap("watch-intake-repeat-caffeine")
        assertLocalSave()
        assertLabel("watch-intake-summary", contains: "875 mL")
        assertLabel("watch-intake-summary", contains: "170 mg")
        undoAndReturnToQuickOptions()
        assertLabel("watch-intake-summary", contains: "600 mL")
        assertLabel("watch-intake-summary", contains: "85 mg")

        launchApp()
        openIntake()
        assertLabel("watch-intake-summary", contains: "600 mL")
        assertLabel("watch-intake-summary", contains: "85 mg")
        XCTAssertTrue(app.staticTexts["Waiting for iPhone"].firstMatch.waitForExistence(timeout: 5))
        _ = reveal("watch-intake-summary")
        addScreenshotAttachment(named: "watch-design-map-intake-persistent-undo-relaunch")
    }

    func testRecentOptionsOpenPresetsCustomEntryAndFavorites() {
        openIntake()
        tap("watch-intake-more")
        XCTAssertTrue(reveal("watch-intake-water-250").isEnabled)
        XCTAssertTrue(reveal("watch-intake-water-500").isEnabled)
        XCTAssertTrue(reveal("watch-intake-coffee-open").isEnabled)
        XCTAssertTrue(reveal("watch-intake-custom").isEnabled)
        addScreenshotAttachment(named: "watch-design-map-intake-other-options")
        tap("watch-intake-more-back")
        XCTAssertTrue(reveal("watch-intake-repeat-water").exists)
        XCTAssertTrue(reveal("watch-intake-repeat-caffeine").exists)

        tap("watch-intake-more")
        tap("watch-intake-coffee-open")
        tap("watch-intake-favorites")
        let favorites = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "watch-intake-favorite-"))
        let black = favorites.matching(NSPredicate(format: "label CONTAINS %@", "Fixture black")).firstMatch
        let decaf = favorites.matching(NSPredicate(format: "label CONTAINS %@", "Fixture decaf")).firstMatch
        XCTAssertTrue(black.waitForExistence(timeout: 5))
        XCTAssertTrue(black.label.contains("90"))
        XCTAssertTrue(decaf.waitForExistence(timeout: 5))
        XCTAssertTrue(decaf.label.contains("15"))
        tap(decaf.identifier)
        assertLabel("watch-intake-coffee-mg", contains: "15 mg")
        assertLabel("watch-intake-coffee-ml", contains: "150 mL")
        addScreenshotAttachment(named: "watch-design-map-intake-other-options-favorite")
        tap("watch-intake-coffee-save")
        assertLocalSave()
        assertLabel("watch-intake-coffee-volume-confirmation", contains: "150 mL drink")
        undoAndReturnToQuickOptions()
        assertLabel("watch-intake-summary", contains: "No intake recorded today")
        assertLabel("watch-intake-repeat-caffeine", contains: "85 mg")
    }

    func testNoRecentRecordKeepsManualAndPresetEntry() {
        openIntake()
        XCTAssertFalse(element("watch-intake-repeat-water").exists)
        XCTAssertFalse(element("watch-intake-repeat-caffeine").exists)
        XCTAssertFalse(element("watch-intake-more").exists)
        _ = reveal("watch-intake-water-250")
        XCTAssertTrue(element("watch-intake-water-500").isHittable)
        addScreenshotAttachment(named: "watch-design-map-intake-no-recent-options")
        tap("watch-intake-water-500")
        assertLocalSave()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "500 mL")).firstMatch.exists)
        undoAndReturnToQuickOptions()
        XCTAssertFalse(element("watch-intake-repeat-water").exists, "An unconfirmed record must not become a repeat suggestion")
        tap("watch-intake-custom")
        XCTAssertTrue(element("watch-intake-custom-water").waitForExistence(timeout: 5))
        tap("watch-intake-custom-caffeine")
        XCTAssertTrue(reveal("watch-intake-amount").exists)
        addScreenshotAttachment(named: "watch-design-map-intake-fallback-custom")
        tap("watch-intake-save")
        assertLocalSave()
        undoAndReturnToQuickOptions()
        tap("watch-intake-coffee-open")
        XCTAssertTrue(element("watch-intake-coffee-mg").waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "watch-design-map-intake-fallback-coffee")
        tap("watch-intake-favorites")
        let favoriteSave = element("watch-intake-coffee-favorite-save")
        XCTAssertTrue(favoriteSave.waitForExistence(timeout: 5))
        XCTAssertFalse(favoriteSave.isEnabled, "A coffee needs a dose before it becomes a favorite")
    }
}
