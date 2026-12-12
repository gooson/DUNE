import XCTest

@MainActor
final class WatchIntakeUITests: WatchUITestBaseCase {
    override var shouldSeedMockData: Bool { false }

    override var additionalLaunchArguments: [String] {
        ["--ui-test-intake", "-workoutBackupIncomplete", "YES",
         "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    func testHomeRecordsWaterAndUndoesIt() throws {
        ensureHomeVisible()
        let open = app.buttons["watch-intake-open"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 8), "Intake entry should be on the idle home")
        XCTAssertTrue(open.isHittable, "Intake entry should be usable without scrolling")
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
        for amount in [50, 100] {
            let caffeine = app.buttons["watch-intake-caffeine-\(amount)"].firstMatch
            XCTAssertTrue(caffeine.isHittable, "Caffeine should also be in reach without scrolling")
            XCTAssertGreaterThanOrEqual(caffeine.frame.height, 44)
            XCTAssertFalse(caffeine.frame.intersects(backup.frame))
        }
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
}
