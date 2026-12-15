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
