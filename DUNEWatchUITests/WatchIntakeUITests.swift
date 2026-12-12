import XCTest

@MainActor
final class WatchIntakeUITests: WatchUITestBaseCase {
    override var shouldSeedMockData: Bool { false }

    override var additionalLaunchArguments: [String] {
        ["--ui-test-intake", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    func testHomeRecordsWaterAndUndoesIt() throws {
        ensureHomeVisible()
        let open = app.buttons["watch-intake-open"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 8), "Intake entry should be on the idle home")
        XCTAssertTrue(open.isHittable, "Intake entry should be usable without scrolling")
        addScreenshotAttachment(named: "watch-design-map-H01-intake-entry")
        open.tap()

        let summary = app.descendants(matching: .any)["watch-intake-summary"].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 5), "Today’s intake summary should open")
        let water = app.buttons["watch-intake-water-250"].firstMatch
        XCTAssertTrue(water.waitForExistence(timeout: 5))
        XCTAssertTrue(water.isHittable)
        XCTAssertTrue(app.buttons["watch-intake-caffeine-50"].firstMatch.isHittable,
                      "Caffeine should also be in reach without scrolling")
        addScreenshotAttachment(named: "watch-design-map-intake-quick-entry")
        water.tap()

        let confirmation = app.descendants(matching: .any)["watch-intake-confirmation"].firstMatch
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5), "Local save should show a confirmation")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "250 mL")).firstMatch.exists,
                      "Confirmation should identify the recorded amount")
        addScreenshotAttachment(named: "watch-design-map-intake-250-confirmation")

        let undo = app.buttons["watch-intake-undo"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "A fresh entry should be reversible")
        undo.tap()
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        XCTAssertFalse(undo.exists, "Undo should no longer be offered for an undone entry")
        addScreenshotAttachment(named: "watch-design-map-intake-undone")
    }
}
