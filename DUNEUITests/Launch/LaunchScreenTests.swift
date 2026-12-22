@preconcurrency import XCTest

@MainActor
final class DailveUITestsLaunchTests: XCTestCase {
    private var app: XCUIApplication!

    override class var runsForEachTargetApplicationUIConfiguration: Bool {
        false
    }

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        // Terminate any lingering instance before launch (CI resilience)
        app.terminate()
    }

    @MainActor
    override func tearDown() async throws {
        if let app {
            app.terminate()
            _ = app.wait(for: .notRunning, timeout: 2)
        }
        app = nil
        try await super.tearDown()
    }

    @MainActor
    func testLaunch() throws {
        app.launch()

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Launch Screen"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

/// System Spotlight verification on a worktree-owned Korean iPhone simulator.
@MainActor
final class InstalledAppSearchUITests: XCTestCase {
    func testKoreanAppNameOpensDUNEFromSpotlight() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["DUNE_VISUAL_AUDIT"] == "1",
                          "Requires an isolated Korean-language system search capture")
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting", "--ui-reset", "--seed-mock"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))

        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let searchButton = springboard.descendants(matching: .any)["spotlight-pill"].firstMatch
        XCTAssertTrue(searchButton.waitForExistence(timeout: 8), "Home Screen search control must be present")
        XCTAssertTrue(searchButton.isHittable)
        searchButton.tap()

        // Spotlight owns the search field outside SpringBoard's accessibility hierarchy.
        let spotlight = XCUIApplication(bundleIdentifier: "com.apple.Spotlight")
        let namedField = spotlight.textFields["SpotlightSearchField"]
        let field = namedField.waitForExistence(timeout: 8) ? namedField : spotlight.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 8), "Spotlight search field must be visible")
        field.tap()
        // Spotlight preserves its most recent query across launches of the test.
        let clearButton = spotlight.buttons["텍스트 지우기"].firstMatch
        if clearButton.exists && clearButton.isHittable {
            clearButton.tap()
            field.tap()
        }
        field.typeText("듄")
        XCTAssertEqual(field.value as? String, "듄")

        // The top hit exposes an icon with the installed app name. Other static
        // text with the same name is only a section header, so select the icon.
        let result = spotlight.descendants(matching: .icon)["DUNE 듄"].firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 30), "Installed Korean DUNE name must be found")
        XCTAssertTrue(result.isHittable)
        let capture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        capture.name = "Spotlight-search-듄-installed-DUNE"
        capture.lifetime = .keepAlways
        add(capture)
        let hierarchy = XCTAttachment(string: spotlight.debugDescription)
        hierarchy.name = "Spotlight-search-듄-hierarchy"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)

        result.tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15),
                      "Selecting the Spotlight result must open installed DUNE")
        let opened = XCTAttachment(screenshot: app.screenshot())
        opened.name = "Spotlight-듄-opened-DUNE"
        opened.lifetime = .keepAlways
        add(opened)
        app.terminate()
    }
}
