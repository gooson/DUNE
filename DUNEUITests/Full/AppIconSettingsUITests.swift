@preconcurrency import XCTest

@MainActor
final class AppIconSettingsUITests: SeededUITestBaseCase {
    override var additionalLaunchArguments: [String] {
        ["--ui-test-theme", "desertWarm", "-morningBriefingDisabled", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    func testIconPreviewsAndLaunchBrandRender() throws {
        navigateToSettings()
        openIconPicker()
        XCTAssertTrue(app.buttons["settings-app-icon-interleave"].exists)
        XCTAssertTrue(app.buttons["settings-app-icon-ocean"].exists)
        reveal("settings-app-icon-flow")
        XCTAssertTrue(app.buttons["settings-app-icon-flow"].exists)
        addScreenshotAttachment(named: "S08 app icon previews")
        VisualAudit.capture("S08 app icon previews")
        reveal("launch-brand-interleave-desertWarm")
        XCTAssertTrue(app.images["launch-brand-interleave-desertWarm"].exists)
        addScreenshotAttachment(named: "S08 launch brand preview")
        VisualAudit.capture("S08 launch brand preview")
    }

    func testThreeComposerIconsAppearOnHomeScreen() throws {
        navigateToSettings()
        openIconPicker()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        var configuration = launchConfiguration
        configuration.resetState = false
        configuration.shouldSeedMockData = false

        var previousStyle: String?
        for style in ["interleave", "ocean", "flow"] {
            if let previousStyle {
                // iPad may return to Today when its settings sheet closes on backgrounding.
                // Relaunch with the stored selection before opening the next icon.
                launchApp(with: configuration)
                navigateToSettings()
                openIconPicker()
                XCTAssertTrue(app.buttons["settings-app-icon-\(previousStyle)"].isSelected)
            }
            let identifier = "settings-app-icon-\(style)"
            let choice = app.buttons[identifier]
            if !choice.isHittable { reveal(identifier) }
            XCTAssertTrue(choice.exists && choice.isHittable)
            if !choice.isSelected {
                choice.tap()
                dismissIconConfirmation()
            }
            let applied = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "value == %@", "App icon updated"), object: choice
            )
            XCTAssertEqual(XCTWaiter.wait(for: [applied], timeout: 90), .completed)

            XCUIDevice.shared.press(.home)
            let icon = springboard.icons.matching(NSPredicate(
                format: "label IN %@", ["DUNE", "DUNE 듄", "DUNE デューン"]
            )).firstMatch
            // SpringBoard can temporarily disable hit testing while replacing its icon.
            // Wait for that transition before navigating away from the current page.
            if !waitForVisibleIcon(icon, timeout: 6) {
                XCUIDevice.shared.press(.home)
                for _ in 0..<5 {
                    if waitForVisibleIcon(icon, timeout: 2) { break }
                    springboard.swipeLeft()
                }
            }
            XCTAssertTrue(icon.waitForExistence(timeout: 5) && icon.isHittable, "DUNE must be visible on Home Screen")
            let capture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            capture.name = "Home Screen Icon Composer \(style)"
            capture.lifetime = .keepAlways
            add(capture)
            icon.tap()
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
            previousStyle = style
        }
        launchApp(with: configuration)
        navigateToSettings()
        openIconPicker()
        XCTAssertTrue(app.buttons["settings-app-icon-flow"].isSelected)
    }

    private func waitForVisibleIcon(_ icon: XCUIElement, timeout: TimeInterval) -> Bool {
        let visible = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == YES AND hittable == YES"), object: icon
        )
        return XCTWaiter.wait(for: [visible], timeout: timeout) == .completed
    }

    func testSelectionPersistsWhileThemeUpdatesSplash() throws {
        navigateToSettings()
        openIconPicker()
        let defaultButton = app.buttons["settings-app-icon-interleave"]
        XCTAssertTrue(defaultButton.isSelected)
        let flow = app.buttons["settings-app-icon-flow"]
        flow.tap()
        dismissIconConfirmation()
        XCTAssertTrue(flow.isSelected)
        let applied = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "App icon updated"), object: flow)
        // The system icon service can finish after its confirmation is dismissed.
        XCTAssertEqual(
            XCTWaiter.wait(for: [applied], timeout: 90), .completed,
            "System icon completion status: \(String(describing: flow.value))"
        )
        reveal("launch-brand-flow-desertWarm")
        XCTAssertTrue(app.images["launch-brand-flow-desertWarm"].exists)
        reveal("settings-app-icon-palette")
        XCTAssertEqual(app.staticTexts["settings-app-icon-palette"].label, "Coral × Sand")
        addScreenshotAttachment(named: "app-icon-flow-p04")

        var configuration = launchConfiguration
        configuration.resetState = false
        launchApp(with: configuration)
        navigateToSettings()
        openIconPicker()
        XCTAssertTrue(app.buttons["settings-app-icon-flow"].isSelected)
        selectSettingsTheme("forestGreen")
        navigateToSettings()
        openSettingsCategory(AXID.settingsRowAppIcon)
        XCTAssertTrue(app.buttons["settings-app-icon-flow"].isSelected)
        XCTAssertEqual(app.buttons["settings-app-icon-flow"].value as? String, "App icon updated")
        reveal("launch-brand-flow-forestGreen")
        XCTAssertTrue(app.images["launch-brand-flow-forestGreen"].waitForExistence(timeout: 8))
        reveal("settings-app-icon-palette")
        XCTAssertEqual(app.staticTexts["settings-app-icon-palette"].label, "Sage × Cream")
        addScreenshotAttachment(named: "app-icon-flow-forest")
    }

    func testPatisserieSelectionPersistsAndUsesItsIconPalette() {
        navigateToSettings()
        let identifier = "settings-theme-patisserie"
        openSettingsCategory(AXID.settingsSectionAppearance)
        reveal(identifier)
        let theme = app.buttons[identifier].firstMatch
        XCTAssertTrue(theme.exists && theme.isHittable)
        XCTAssertEqual(theme.label, "Pâtisserie")
        theme.tap()
        let apply = app.descendants(matching: .any)[AXID.settingsThemeApply].firstMatch
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        apply.auditTap()
        dismissIconConfirmation()
        navigateToSettings()
        openSettingsCategory(AXID.settingsSectionAppearance)
        reveal(identifier)
        XCTAssertTrue(app.buttons[identifier].firstMatch.isSelected)

        var configuration = launchConfiguration
        configuration.resetState = false
        // The mock seeder clears AppTheme.storageKey even without a state reset.
        configuration.shouldSeedMockData = false
        configuration.additionalArguments = ["-morningBriefingDisabled", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        launchApp(with: configuration)
        dismissIconConfirmation()
        navigateToSettings()
        openSettingsCategory(AXID.settingsSectionAppearance)
        reveal(identifier)
        XCTAssertTrue(app.buttons[identifier].firstMatch.isSelected)
        addScreenshotAttachment(named: "Pâtisserie Settings")

        openSettingsCategory(AXID.settingsRowAppIcon)
        reveal("settings-app-icon-palette")
        XCTAssertEqual(app.staticTexts["settings-app-icon-palette"].label, "Rose × Cream")
        addScreenshotAttachment(named: "Pâtisserie App Icon Palette")
        reveal("launch-brand-interleave-patisserie")
        XCTAssertTrue(app.images["launch-brand-interleave-patisserie"].exists)
    }

    private func openIconPicker() {
        reveal("settings-row-app-icon")
        let row = app.descendants(matching: .any)["settings-row-app-icon"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "settings-app-icon-entry")
        row.tap()
        XCTAssertTrue(app.buttons["settings-app-icon-ocean"].waitForExistence(timeout: 8))
        addScreenshotAttachment(named: "app-icon-choices")
    }

    /// Short drags keep a single row from being skipped by a page-sized swipe.
    private func reveal(_ identifier: String, scrollingDown: Bool = true) {
        if identifier.hasPrefix("settings-theme-") {
            XCTAssertTrue(app.revealFullyVisible(
                identifier, in: app.scrollViews[AXID.settingsThemeGallery].firstMatch, maxMoves: 20
            ))
            return
        }
        let target = app.descendants(matching: .any)[identifier].firstMatch
        for _ in 0..<24 {
            let viewport = app.frame
            if target.exists && target.isHittable,
               target.frame.minY > viewport.minY + 100,
               target.frame.maxY < viewport.maxY - 80 { return }
            let startY = scrollingDown ? 0.72 : 0.42
            let endY = scrollingDown ? 0.42 : 0.72
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.38, dy: startY))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.38, dy: endY)))
        }
    }
}

@MainActor
final class AppIconLaunchUITests: XCTestCase {
    func testSplashUsesAllThreeSelectedDesigns() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        defer { app.terminate() }
        for (style, theme) in [("interleave", "desertWarm"), ("ocean", "oceanCool"), ("flow", "forestGreen")] {
            app.terminate()
            app.launchArguments = ["--uitesting", "--ui-reset", "--ui-test-launch-brand", "--ui-test-icon", style, "--ui-test-theme", theme, "--ui-disable-animations", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
            app.launch()
            dismissIconConfirmation()
            XCTAssertTrue(app.images["launch-brand-\(style)-\(theme)"].waitForExistence(timeout: 15))
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = "app-splash-\(style)-\(theme)"
            attachment.lifetime = .keepAlways
            add(attachment)
            VisualAudit.capture("T01 splash \(style)-\(theme)")
        }
    }
}
