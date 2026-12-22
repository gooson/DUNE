@preconcurrency import XCTest

/// Manual permission test. HealthKit access is requested from the contextual
/// readiness action after the app has opened, not during launch.
///
/// Usage:
///   xcodebuild test -project Dailve/Dailve.xcodeproj -scheme DailveUITests \
///     -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max,OS=26.2' \
///     -only-testing DailveUITests/HealthKitPermissionUITests
@MainActor
final class HealthKitPermissionUITests: XCTestCase {

    var app: XCUIApplication!
    private static let manualRunEnvKey = "RUN_HEALTHKIT_PERMISSION_UI_TEST"

    private static var shouldRunManualPermissionFlow: Bool {
        let env = ProcessInfo.processInfo.environment[manualRunEnvKey] == "1"
        let args = ProcessInfo.processInfo.arguments
        return env || args.contains("--run-healthkit-permission-uitest")
    }

    @MainActor
    override func setUp() async throws {
        try await super.setUp()
        guard Self.shouldRunManualPermissionFlow else {
            throw XCTSkip("Manual-only test. Set \(Self.manualRunEnvKey)=1 to run.")
        }
        continueAfterFailure = true
        app = XCUIApplication()
        // Keep UI test mode explicit while still allowing real HealthKit authorization flow.
        app.launchArguments = name.contains("testGrantIsolatedWorkoutFixture")
            ? ["--healthkit-workout-fixture-permission"]
            : ["--healthkit-permission-uitest"]
        app.launch()
    }

    /// Verifies the native authorization status, including when the user previously made a choice.
    func testGrantIsolatedWorkoutFixture() throws {
        let granted = app.staticTexts["fixture-workout-granted"]
        if granted.waitForExistence(timeout: 2) { return }
        let request = app.buttons["fixture-request-workout-access"]
        XCTAssertTrue(request.waitForExistence(timeout: 8))
        request.tap()
        let all = app.cells["UIA.Health.AuthSheet.AllCategoryButton"]
        XCTAssertTrue(all.waitForExistence(timeout: 8))
        all.tap()
        app.swipeUp()
        let next = app.buttons["UIA.Health.Allow.Button"]
        let visible = NSPredicate(format: "exists == true AND hittable == true AND enabled == true AND label IN %@", ["계속", "Continue", "Allow", "허용"])
        let ready = XCTNSPredicateExpectation(predicate: visible, object: next)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 6), .completed)
        next.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        if !granted.waitForExistence(timeout: 2) {
            let history = app.staticTexts.matching(NSPredicate(format: "label IN %@", [
                "기록된 모든 데이터 및 향후 데이터", "All Recorded Data and Future Data", "All Past and Future Data"
            ])).firstMatch
            if history.waitForExistence(timeout: 3) { history.tap() }
            let confirm = app.buttons.matching(NSPredicate(format: "label IN %@", ["허용", "Allow", "완료", "Done", "계속", "Continue"])).firstMatch
            if confirm.exists && confirm.isHittable && confirm.isEnabled { confirm.tap() }
        }
        XCTAssertTrue(granted.waitForExistence(timeout: 12), "HealthKit did not grant workout write permission.")
    }

    /// Requests Apple Health from Readiness and handles the system permission sheet.
    /// The interruption monitor intercepts system alerts (HealthKit auth sheet,
    /// notification permission, etc.) and taps the appropriate accept button.
    func testGrantHealthKitPermission() throws {
        // Register interruption monitor for system alerts
        addUIInterruptionMonitor(withDescription: "System Permission Alert") { alert in
            // HealthKit authorization sheet has "Allow" button
            let allowButton = alert.buttons["Allow"]
            if allowButton.exists {
                allowButton.tap()
                return true
            }

            // Some permission dialogs use "OK"
            let okButton = alert.buttons["OK"]
            if okButton.exists {
                okButton.tap()
                return true
            }

            // Notification permission
            let dontAllowButton = alert.buttons["Don't Allow"]
            if dontAllowButton.exists {
                dontAllowButton.tap()
                return true
            }

            return false
        }

        handleCloudSyncConsentIfNeeded()
        handleAutomaticWhatsNewIfNeeded()
        waitForDashboardSurface()
        let activity = app.descendants(matching: .any)["tab-activity"].firstMatch
        XCTAssertTrue(activity.waitForExistence(timeout: 5))
        activity.tap()
        let connect = app.buttons["health-data-connect"].firstMatch
        XCTAssertTrue(connect.waitForExistence(timeout: 15),
                      "Readiness should offer the explicit Apple Health action")
        connect.tap()
        handleHealthKitSheetIfNeeded()
        dismissNotificationAlertIfNeeded()

        // Verify app is still running
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
    }

    private func handleCloudSyncConsentIfNeeded() {
        let keepLocalOnlyButton = app.descendants(matching: .any)["cloud-sync-consent-local-button"].firstMatch
        if keepLocalOnlyButton.waitForExistence(timeout: 5) {
            keepLocalOnlyButton.tap()
        }
    }

    private func handleHealthKitSheetIfNeeded() {
        app.tap() // Trigger interruption monitor delivery.

        let healthKitSheet = app.navigationBars["Health Access"]
        guard healthKitSheet.waitForExistence(timeout: 5) else { return }

        let turnOnAll = app.switches["Turn On All"]
        if turnOnAll.exists {
            turnOnAll.tap()
        }

        let allow = app.buttons["Allow"]
        if allow.waitForExistence(timeout: 3) {
            allow.tap()
        }
    }

    private func dismissNotificationAlertIfNeeded() {
        app.tap() // Trigger interruption monitor delivery.

        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for label in ["Allow", "Don't Allow", "OK"] {
            let button = springboard.buttons[label]
            if button.waitForExistence(timeout: 2) {
                button.tap()
                return
            }
        }
    }

    private func handleAutomaticWhatsNewIfNeeded() {
        let whatsNewScreen = app.descendants(matching: .any)["whatsnew-screen"].firstMatch
        guard whatsNewScreen.waitForExistence(timeout: 5) else { return }

        let featureRowIDs = [
            "whatsnew-row-conditionScore",
            "whatsnew-row-widgets",
            "whatsnew-row-exerciseLogging",
        ]
        let hasFeatureRow = featureRowIDs.contains { identifier in
            app.descendants(matching: .any)[identifier].firstMatch.waitForExistence(timeout: 1)
        }
        XCTAssertTrue(hasFeatureRow, "Automatic What's New sheet should render at least one feature row")

        let closeButton = app.buttons["whatsnew-close-button"].firstMatch
        if closeButton.waitForExistence(timeout: 3) {
            closeButton.tap()
        }
    }

    private func waitForDashboardSurface() {
        let todayTab = app.descendants(matching: .any)["tab-today"].firstMatch
        XCTAssertTrue(todayTab.waitForExistence(timeout: 5), "App content should appear before deferred permission prompts")
    }
}
