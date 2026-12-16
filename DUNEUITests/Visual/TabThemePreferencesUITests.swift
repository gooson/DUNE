@preconcurrency import XCTest

/// Device-local tab layout and theme preview flows. Each test starts from the reset UI fixture.
@MainActor
final class TabThemePreferencesUITests: SeededUITestBaseCase {
    private func control(_ id: String) -> XCUIElement {
        let button = app.buttons[id].firstMatch
        return button.exists ? button : app.descendants(matching: .any)[id].firstMatch
    }

    private func tap(_ id: String, direction: ScrollDirection = .up) {
        let element = control(id)
        if !element.exists || !element.isHittable {
            let preview = app.scrollViews["settings-theme-preview-scroll"].firstMatch
            if preview.exists {
                XCTAssertTrue(app.revealFullyVisible(id, in: preview, maxMoves: 8), "Not visible in preview: \(id)")
            } else {
                _ = app.scrollToHittableElementIfNeeded(id, maxSwipes: 5, direction: direction)
            }
        }
        XCTAssertTrue(element.waitForExistence(timeout: 5), "Missing \(id)")
        XCTAssertTrue(element.isHittable, "Cannot tap \(id)")
        element.auditTap()
    }

    private func nativeTab(_ title: String) -> XCUIElement {
        let tabBar = app.tabBars.firstMatch
        return tabBar.exists ? tabBar.buttons[title].firstMatch : app.buttons[title].firstMatch
    }

    private func assertLifePrecedesWellness(_ expected: Bool) {
        let life = nativeTab("Life")
        let wellness = nativeTab("Wellness")
        XCTAssertTrue(life.waitForExistence(timeout: 5) && wellness.exists)
        let dx = life.frame.midX - wellness.frame.midX
        let dy = life.frame.midY - wellness.frame.midY
        let lifeComesFirst = abs(dx) > abs(dy) ? dx < 0 : dy < 0
        XCTAssertEqual(lifeComesFirst, expected)
    }

    private func dismissThemeIconConfirmations() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = springboard.alerts.firstMatch
        // An existing icon confirmation can be replaced by a late theme update.
        for _ in 0..<3 {
            guard alert.waitForExistence(timeout: 2), alert.buttons.count == 1 else { return }
            let confirmation = alert.buttons.firstMatch
            guard ["OK", "확인"].contains(confirmation.label), confirmation.isHittable else { return }
            confirmation.tap()
            if alert.waitForNonExistence(timeout: 2) { return }
        }
    }

    private func capturePreferences(_ name: String) {
        if VisualAudit.isEnabled {
            VisualAudit.capture(name)
        } else {
            addScreenshotAttachment(named: name)
        }
    }

    private func openLayout() {
        navigateToSettings()
        tap("settings-tab-layout")
        XCTAssertTrue(control("settings-tab-layout-save").waitForExistence(timeout: 5))
    }

    func testTabLayoutDraftCancelResetSaveAndUndo() {
        navigateToActivity()
        _ = waitForElement(AXID.activityHeroReadiness)
        tap("app-tab-toolbar-settings")
        tap("settings-tab-layout")
        tap("settings-tab-layout-up-life")
        tap("settings-tab-layout-hide-train")
        capturePreferences("S01-tab-layout-draft")
        tap("settings-tab-layout-cancel")

        tap("settings-tab-layout")
        XCTAssertTrue(control("settings-tab-layout-hide-train").waitForExistence(timeout: 5), "Cancel should discard hidden Activity")
        tap("settings-tab-layout-up-life")
        tap("settings-tab-layout-hide-train")
        tap("settings-tab-layout-save")
        _ = waitForElement(AXID.dashboardHeroCondition)
        XCTAssertFalse(nativeTab("Activity").exists, "Saving a hidden active tab should return to Today")
        assertLifePrecedesWellness(true)
        capturePreferences("T03-tab-layout-saved-today")
        tap("settings-tab-layout-undo")
        XCTAssertTrue(nativeTab("Activity").waitForExistence(timeout: 5), "Undo restores visibility")
        _ = waitForElement(AXID.activityHeroReadiness)
        assertLifePrecedesWellness(false)
        capturePreferences("A01-tab-layout-undo-activity")
    }

    func testAllOptionalTabsHiddenRemainReachableFromSettings() {
        openLayout()
        for section in ["train", "wellness", "life"] { tap("settings-tab-layout-hide-\(section)") }
        capturePreferences("S01-tab-layout-today-only-draft")
        tap("settings-tab-layout-save")
        _ = waitForElement(AXID.dashboardHeroCondition)
        XCTAssertFalse(nativeTab("Activity").exists)
        // Opening a URL relaunches through LaunchServices. Keep the saved layout.
        app.launchArguments = launchConfiguration.launchArguments.filter { $0 != "--ui-reset" && $0 != "--seed-mock" }
        for (url, screen) in [
            ("dune://widget/plan", "weekly-workout-plan"),
            ("dune://widget/score/wellness?period=week", "wellness-score-detail-screen"),
            ("dune://widget/today", "dashboard-root-scroll")
        ] {
            app.open(URL(string: url)!)
            _ = waitForElement(screen, timeout: 30)
        }
        navigateToSettings()
        for (section, root, phase) in [
            ("train", AXID.activityHeroReadiness, "A01"),
            ("wellness", AXID.wellnessHeroScore, "H01"),
            ("life", AXID.lifeHeroProgress, "L01")
        ] {
            tap("settings-hidden-tab-\(section)")
            _ = waitForElement(root)
            capturePreferences("\(phase)-hidden-route-\(section)")
            if section == "train" {
                tap("app-hidden-tab-return")
                _ = waitForElement(AXID.dashboardHeroCondition)
                navigateToSettings()
            } else {
                tap("app-tab-toolbar-settings")
            }
        }
        tap("settings-tab-layout")
        tap("settings-tab-layout-reset")
        tap("settings-tab-layout-cancel")
        XCTAssertTrue(control("settings-hidden-tab-train").waitForExistence(timeout: 5), "Reset must not change saved shortcuts before Save")
        tap("settings-tab-layout")
        tap("settings-tab-layout-reset")
        tap("settings-tab-layout-save")
        XCTAssertTrue(nativeTab("Activity").waitForExistence(timeout: 5), "Saving Reset restores optional shortcuts")
    }

    func testThemePreviewCancelAndApplyContourAtlas() {
        navigateToSettings()
        openSettingsCategory(AXID.settingsSectionAppearance)
        let gallery = app.scrollViews[AXID.settingsThemeGallery].firstMatch
        let candidate = "settings-theme-contourAtlas"
        XCTAssertTrue(app.revealFullyVisible(candidate, in: gallery, maxMoves: 20))
        let theme = app.buttons[candidate].firstMatch
        XCTAssertFalse(theme.isSelected)
        theme.auditTap()
        tap(AXID.settingsPreviewLight)
        _ = waitForElement("settings-theme-sample")
        capturePreferences("S01-contour-preview-light")
        for (section, phase) in [
            ("today", "T03"), ("activity", "A01"),
            ("wellness", "H01"), ("life", "L01")
        ] {
            tap("settings-preview-tab-\(section)")
            _ = waitForElement("settings-theme-sample")
            capturePreferences("\(phase)-contour-preview-light")
            tap("settings-preview-detail-open")
            _ = waitForElement("settings-preview-detail")
            capturePreferences("\(phase)-contour-preview-detail-light")
            tap("settings-preview-detail-back", direction: .down)
        }
        tap(AXID.settingsPreviewDark, direction: .down)
        capturePreferences("S01-contour-preview-dark")
        tap("settings-preview-tab-life", direction: .down)
        tap("settings-preview-detail-open")
        _ = waitForElement("settings-preview-detail")
        capturePreferences("L01-contour-preview-detail-dark")
        settingsBackButton.auditTap()
        XCTAssertFalse(theme.isSelected, "Preview cancellation must preserve the current theme")
        theme.auditTap()
        tap(AXID.settingsThemeApply)
        dismissThemeIconConfirmations()
        _ = waitForElement(AXID.dashboardHeroCondition)
        capturePreferences("T03-contour-applied-today")
        tap(AXID.dashboardHeroCondition)
        _ = waitForElement(AXID.conditionScoreDetailScreen)
        capturePreferences("T04-contour-applied-condition-detail")
        settingsBackButton.auditTap()
        navigateToActivity()
        _ = waitForElement(AXID.activityHeroReadiness)
        capturePreferences("A01-contour-applied-root")
        navigateToWellness()
        _ = waitForElement(AXID.wellnessHeroScore)
        capturePreferences("H01-contour-applied-root")
        navigateToLife()
        _ = waitForElement(AXID.lifeHeroProgress)
        capturePreferences("L01-contour-applied-root")
        navigateToSettings()
        openSettingsCategory(AXID.settingsSectionAppearance)
        XCTAssertTrue(app.revealFullyVisible(candidate, in: app.scrollViews[AXID.settingsThemeGallery].firstMatch, maxMoves: 20))
        XCTAssertTrue(app.buttons[candidate].firstMatch.isSelected)
    }
}
