@preconcurrency import XCTest

/// Base class for all UI tests providing shared setup, interruption handling,
/// and convenience navigation helpers.
@MainActor
class UITestBaseCase: XCTestCase {
    enum LaunchScenario: String {
        case empty = "empty"
        case defaultSeeded = "default-seeded"
        case activityExerciseSeeded = "activity-exercise-seeded"
        case notificationRoutingSeeded = "notification-routing-seeded"
        case fatigueRegression = "fatigue-regression"
    }

    struct LaunchConfiguration {
        var resetState = true
        var shouldSeedMockData = false
        var scenario: LaunchScenario?
        var initialTabSelectionArgument: String?
        var additionalArguments: [String] = []
        var additionalEnvironment: [String: String] = [:]
        var capturesMotion = false

        var launchArguments: [String] {
            var args = ["--uitesting"]
            if !capturesMotion && ProcessInfo.processInfo.environment["DUNE_VISUAL_AUDIT_STATIC"] == "1" {
                args.append("--ui-disable-animations")
            }
            if resetState {
                args.append("--ui-reset")
            }
            if shouldSeedMockData {
                args.append("--seed-mock")
            }
            if let scenario {
                args.append(contentsOf: ["--ui-scenario", scenario.rawValue])
            }
            if let initialTabSelectionArgument {
                args.append(contentsOf: ["--uitest-initial-tab", initialTabSelectionArgument])
            }
            args.append(contentsOf: additionalArguments)
            return args
        }
    }

    var app: XCUIApplication!

    /// Override in subclass to opt into an isolated in-memory launch.
    var shouldResetState: Bool { true }

    /// Override in subclass to use "--seed-mock" for data-seeded tests.
    var shouldSeedMockData: Bool { false }
    var initialTabSelectionArgument: String? { nil }

    /// Override in subclass for scenario-specific seeded states.
    var uiScenario: LaunchScenario? {
        shouldSeedMockData ? .defaultSeeded : .empty
    }

    /// Override in subclass for extra launch arguments.
    var additionalLaunchArguments: [String] { [] }

    /// Override in subclass for extra launch environment.
    var additionalLaunchEnvironment: [String: String] { [:] }

    var launchConfiguration: LaunchConfiguration {
        LaunchConfiguration(
            resetState: shouldResetState,
            shouldSeedMockData: shouldSeedMockData,
            scenario: uiScenario,
            initialTabSelectionArgument: initialTabSelectionArgument,
            additionalArguments: additionalLaunchArguments,
            additionalEnvironment: additionalLaunchEnvironment
        )
    }

    private func isApplicationRunning(_ application: XCUIApplication) -> Bool {
        switch application.state {
        case .runningForeground, .runningBackground, .runningBackgroundSuspended:
            return true
        default:
            return false
        }
    }

    private static let appBundleID = "com.raftel.dailve"

    @discardableResult
    private func terminateIfRunning(_ application: XCUIApplication, timeout: TimeInterval = 10) -> Bool {
        guard isApplicationRunning(application) else { return true }
        application.terminate()
        if application.wait(for: .notRunning, timeout: timeout) {
            return true
        }
        // Graceful terminate failed — force-kill via simctl
        Self.forceTerminateAppProcess()
        return application.wait(for: .notRunning, timeout: 5)
    }

    /// Force-terminate the AUT via `xcrun simctl terminate`.
    /// Uses `posix_spawn` because Foundation `Process` is unavailable in the iOS Simulator SDK.
    private static func forceTerminateAppProcess() {
        guard let simulatorID = ProcessInfo.processInfo.environment["SIMULATOR_UDID"],
              UUID(uuidString: simulatorID) != nil else { return }
        var pid = pid_t()
        var args: [UnsafeMutablePointer<CChar>?] = [
            strdup("/usr/bin/xcrun"),
            strdup("simctl"),
            strdup("terminate"),
            strdup(simulatorID),
            strdup(appBundleID),
            nil
        ]
        defer { for arg in args where arg != nil { free(arg) } }
        guard posix_spawn(&pid, "/usr/bin/xcrun", nil, nil, &args, nil) == 0 else { return }
        var status: Int32 = 0
        waitpid(pid, &status, 0)
    }

    @MainActor
    override func tearDown() async throws {
        if let app {
            VisualAudit.capture("before teardown \(name)")
            if let failureCount = testRun?.failureCount, failureCount > 0 {
                addScreenshotAttachment(named: defaultArtifactName(suffix: "failure"))
            }
            // Suppress terminate failures so a single stuck test doesn't cascade
            // into launch-timeout failures for all subsequent tests in this class.
            let savedContinueAfterFailure = continueAfterFailure
            continueAfterFailure = true
            _ = terminateIfRunning(app)
            continueAfterFailure = savedContinueAfterFailure
        }
        app = nil
        try await super.tearDown()
    }

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false

        launchApp()
        if VisualAudit.isEnabled,
           ProcessInfo.processInfo.environment["DUNE_VISUAL_AUDIT_ORIENTATION"] == "landscapeLeft" {
            XCUIDevice.shared.orientation = .landscapeLeft
        }

        try waitForInitialScreenReady()
        VisualAudit.capture("root after setup \(name)")
    }

    /// Standalone launch routes may override readiness with their exact screen identity.
    func waitForInitialScreenReady() throws {
        if !app.hasPrimaryNavigation(timeout: 8) {
            throw VisualAudit.unavailable("Primary navigation (tab bar/sidebar) not found")
        }
    }

    func launchApp(with configuration: LaunchConfiguration? = nil) {
        app = XCUIApplication()
        let resolvedConfiguration = configuration ?? launchConfiguration
        app.launchArguments = resolvedConfiguration.launchArguments
        app.launchEnvironment.merge(resolvedConfiguration.additionalEnvironment) { _, new in new }

        addSystemPermissionMonitor()

        // Ensure the previous AUT instance is fully terminated before launching.
        // terminateIfRunning already includes force-kill fallback via simctl.
        _ = terminateIfRunning(app)
        app.launch()
        // A separately opened Insights scene can be restored in front of the
        // reset fixture. Close it through its UI before checking primary navigation.
        let restoredInsightsClose = app.buttons["workout-insights-close"].firstMatch
        if restoredInsightsClose.exists && restoredInsightsClose.isHittable {
            restoredInsightsClose.auditTap()
            // The secondary scene can remain in the accessibility tree after
            // its main window has returned to the foreground. setUp verifies
            // primary navigation instead of requiring that scene to vanish.
        }
    }

    /// Reassert the inner landscape only for a host-audited 951pt open Duo.
    /// The ORIENT checkpoint lets the host set physical orientation and
    /// refresh AX before any viewport assertion.
    func reassertDuoOpenLandscapeIfNeeded() {
        guard VisualAudit.isEnabled,
              ProcessInfo.processInfo.environment["DUNE_VISUAL_AUDIT_FOLD"] == "1",
              app.windows.firstMatch.waitForExistence(timeout: 10) else { return }
        let bounds = app.windows.firstMatch.frame
        guard abs(max(bounds.width, bounds.height) - 951) < 2 else { return }
        // The inner display is counter-rotated: physical portrait produces
        // the landscape app viewport. Avoid a conflicting legacy XCTest setter.
        VisualAudit.capture("ORIENT:portrait theme expanded landscape")
        let landscape = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                let window = self.app.windows.firstMatch.frame
                return window.width > window.height
            },
            object: nil
        )
        XCTAssertEqual(XCTWaiter.wait(for: [landscape], timeout: 5), .completed,
                       "Open Duo must render its inner landscape viewport")
    }

    // MARK: - Navigation Helpers

    func navigateToDashboard() {
        let root = app.descendants(matching: .any)[AXID.dashboardHeroCondition].firstMatch
        if root.exists && root.isHittable { return }
        app.navigateToTab("Today")
    }

    func navigateToActivity() {
        let root = app.descendants(matching: .any)[AXID.activityHeroReadiness].firstMatch
        if root.exists && root.isHittable { return }
        app.navigateToTab("Activity")
    }

    func navigateToWellness() {
        let root = app.descendants(matching: .any)[AXID.wellnessHeroScore].firstMatch
        if root.exists && root.isHittable { return }
        app.navigateToTab("Wellness")
    }

    func navigateToLife() {
        let root = app.descendants(matching: .any)[AXID.lifeHeroProgress].firstMatch
        if root.exists && root.isHittable { return }
        app.navigateToTab("Life")
    }

    func navigateToSettings() {
        navigateToDashboard()
        _ = app.waitAndTap(AXID.dashboardToolbarSettings)
    }

    var settingsBackButton: XCUIElement {
        let detail = app.buttons[AXID.settingsDetailBack].firstMatch
        if detail.exists && detail.isHittable { return detail }
        // Duo presents the native BackButton outside its navigation bar.
        let back = app.buttons["BackButton"].firstMatch
        if back.exists && back.isHittable { return back }
        return app.navigationBars.buttons.element(boundBy: 0)
    }

    /// Opens a destination from the Settings hub on compact and split layouts.
    /// A compact detail hides the hub, so unwind nested details before changing categories.
    func openSettingsCategory(_ identifier: String) {
        let destination = app.descendants(matching: .any)[identifier].firstMatch
        for _ in 0..<3 where !destination.exists {
            let back = settingsBackButton
            guard back.exists && back.isHittable else { break }
            back.auditTap()
        }
        XCTAssertTrue(destination.waitForExistence(timeout: 5), "Settings category '\(identifier)' should exist")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(identifier, maxSwipes: 8))
        destination.auditTap()
    }

    @MainActor
    func selectSettingsTheme(_ rawValue: String) {
        openSettingsCategory(AXID.settingsSectionAppearance)
        let themeID = "settings-theme-\(rawValue)"
        let gallery = app.scrollViews[AXID.settingsThemeGallery].firstMatch
        XCTAssertTrue(app.revealFullyVisible(themeID, in: gallery, maxMoves: 20))
        app.buttons[themeID].firstMatch.auditTap()
        let apply = app.descendants(matching: .any)[AXID.settingsThemeApply].firstMatch
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        apply.auditTap()
        dismissIconConfirmation()
    }

    /// Wait for an element with a given accessibility identifier
    @discardableResult
    func waitForElement(_ identifier: String, timeout: TimeInterval = 5) -> XCUIElement {
        let element = app.descendants(matching: .any)[identifier].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "Element '\(identifier)' should exist")
        return element
    }

    /// Assert an element exists without failing the test (for optional sections)
    func elementExists(_ identifier: String, timeout: TimeInterval = 3) -> Bool {
        app.descendants(matching: .any)[identifier].firstMatch.waitForExistence(timeout: timeout)
    }

    @discardableResult
    func tapSegment(in identifier: String, index: Int, timeout: TimeInterval = 5) -> XCUIElement {
        let segmentedControl = app.segmentedControls[identifier].firstMatch
        let fallbackControl = app.descendants(matching: .any)[identifier].firstMatch
        let control = segmentedControl.exists ? segmentedControl : fallbackControl

        XCTAssertTrue(control.waitForExistence(timeout: timeout), "Segmented control '\(identifier)' should exist")

        let segment = control.buttons.element(boundBy: index)
        XCTAssertTrue(segment.waitForExistence(timeout: timeout), "Segment \(index) should exist in '\(identifier)'")
        segment.auditTap()
        return segment
    }

    func defaultArtifactName(suffix: String) -> String {
        let rawTestName = name.split(separator: " ").last.map(String.init) ?? "UITest"
        let sanitizedTestName = rawTestName.replacingOccurrences(of: "[^A-Za-z0-9_-]", with: "-", options: .regularExpression)
        return "\(type(of: self))-\(sanitizedTestName)-\(suffix)"
    }

    func addScreenshotAttachment(named name: String, lifetime: XCTAttachment.Lifetime = .keepAlways) {
        guard let app else { return }
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = lifetime
        add(attachment)
    }
}

// MARK: - Seeded Base (with mock data)

/// Base class for tests that require mock data to be seeded
class SeededUITestBaseCase: UITestBaseCase {
    override var shouldSeedMockData: Bool { true }
}

class ActivityExerciseSeededUITestBaseCase: SeededUITestBaseCase {
    override var uiScenario: LaunchScenario? { .activityExerciseSeeded }
    override var initialTabSelectionArgument: String? { "train" }
}
