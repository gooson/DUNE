@preconcurrency import XCTest
import UIKit

/// Smoke tests for the Settings screen.
/// Verifies key UI elements exist and the screen renders without crashing.
@MainActor
final class SettingsSmokeTests: UITestBaseCase {
    @MainActor
    override func setUp() async throws {
        try await super.setUp()
        navigateToSettings()
    }

    // MARK: - Elements

    func testSettingsLoads() throws {
        let navBar = app.navigationBars["Settings"]
        XCTAssertTrue(navBar.waitForExistence(timeout: 8), "Settings navigation title should appear")
    }

    func testWorkoutDefaultsSectionExists() throws {
        openSettingsCategory(AXID.settingsHubWorkout)
        XCTAssertTrue(
            elementExists(AXID.settingsRowRestTime, timeout: 5),
            "Rest Time setting row should exist"
        )
    }

    func testBedtimeReminderSettingsExist() throws {
        openSettingsCategory(AXID.settingsHubAlerts)
        openSettingsCategory(AXID.settingsLinkBedtime)
        _ = app.scrollToElementIfNeeded(AXID.settingsRowBedtimeReminder)

        XCTAssertTrue(
            elementExists(AXID.settingsRowBedtimeReminder, timeout: 5),
            "General bedtime reminder row should exist"
        )
        XCTAssertTrue(
            elementExists(AXID.settingsRowBedtimeReminderLeadTime, timeout: 5),
            "General bedtime lead time row should exist"
        )
        XCTAssertTrue(
            elementExists(AXID.settingsRowAppleWatchBedtimeReminder, timeout: 5),
            "Apple Watch bedtime reminder row should exist"
        )
        XCTAssertTrue(
            elementExists(AXID.settingsRowAppleWatchBedtimeReminderLeadTime, timeout: 5),
            "Apple Watch bedtime lead time row should exist"
        )
        _ = app.scrollToHittableElementIfNeeded(AXID.settingsRowAppleWatchBedtimeReminderLeadTime)
        addScreenshotAttachment(named: defaultArtifactName(suffix: "bedtime-settings"))
    }

    func testPostureReminderExists() throws {
        openSettingsCategory(AXID.settingsHubAlerts)
        openSettingsCategory("settings-link-otherAlerts")
        XCTAssertTrue(elementExists(AXID.settingsRowPostureReminder, timeout: 5))
    }

    func testExerciseDefaultsLinkExists() throws {
        openSettingsCategory(AXID.settingsHubWorkout)
        XCTAssertTrue(
            elementExists(AXID.settingsRowExerciseDefaults, timeout: 5),
            "Exercise Defaults navigation link should exist"
        )
    }

    func testPreferredExercisesLinkExists() throws {
        openSettingsCategory(AXID.settingsHubWorkout)
        XCTAssertTrue(
            elementExists(AXID.settingsRowPreferredExercises, timeout: 5),
            "Preferred Exercises navigation link should exist"
        )
    }

    func testNavigateToExerciseDefaults() throws {
        openSettingsCategory(AXID.settingsHubWorkout)
        let link = app.descendants(matching: .any)[AXID.settingsRowExerciseDefaults].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 5), "Exercise Defaults link should exist")
        link.tap()

        XCTAssertTrue(elementExists(AXID.exerciseDefaultsScreen, timeout: 5),
                      "Exercise Defaults screen should open")
    }

    func testNavigateToPreferredExercises() throws {
        openSettingsCategory(AXID.settingsHubWorkout)
        let link = app.descendants(matching: .any)[AXID.settingsRowPreferredExercises].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 5), "Preferred Exercises link should exist")
        link.tap()

        XCTAssertTrue(elementExists(AXID.preferredExercisesScreen, timeout: 5),
                      "Preferred Exercises screen should open")
    }

    func testAppearanceSectionExists() throws {
        XCTAssertTrue(
            elementExists(AXID.settingsSectionAppearance, timeout: 5),
            "Appearance gallery entry should exist"
        )
    }

    func testThemePreviewCancelAndApply() throws {
        let gallery = AXID.settingsSectionAppearance
        XCTAssertTrue(elementExists(gallery, timeout: 5))
        addScreenshotAttachment(named: "S01-settings-home")
        openSettingsCategory(gallery)
        let themeID = "settings-theme-patisserie"
        XCTAssertTrue(app.revealFullyVisible(
            themeID, in: app.scrollViews[AXID.settingsThemeGallery].firstMatch, maxMoves: 20
        ))
        addScreenshotAttachment(named: "S01-theme-gallery")
        app.buttons[themeID].auditTap()
        XCTAssertTrue(elementExists(AXID.settingsThemeApply, timeout: 5))
        XCTAssertTrue(elementExists(AXID.settingsPreviewLight, timeout: 5))
        addScreenshotAttachment(named: "S01-theme-preview-light")
        app.descendants(matching: .any)[AXID.settingsPreviewDark].firstMatch.auditTap()
        addScreenshotAttachment(named: "S01-theme-preview-dark")

        let back = settingsBackButton
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.auditTap()
        XCTAssertTrue(app.buttons[themeID].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons[themeID].isSelected, "Preview cancellation must not save the candidate")

        app.buttons[themeID].auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.settingsThemeApply].firstMatch.waitForExistence(timeout: 5))
        app.descendants(matching: .any)[AXID.settingsThemeApply].firstMatch.auditTap()
        dismissIconConfirmation()
        navigateToSettings()
        openSettingsCategory(AXID.settingsSectionAppearance)
        XCTAssertTrue(app.buttons[themeID].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons[themeID].isSelected, "Apply should save the chosen theme")

        openSettingsCategory(AXID.settingsRowAppIcon)
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("settings-app-icon-palette"))
        let palette = app.staticTexts["settings-app-icon-palette"]
        XCTAssertTrue(palette.waitForExistence(timeout: 5))
        XCTAssertTrue(["로즈 × 크림", "Rose × Cream", "ローズ × クリーム"].contains(palette.label),
                      "Expected the selected Patisserie palette, got \(palette.label)")
    }

    func testSearchBedtimeEmptyResultsAndReturn() throws {
        openSettingsCategory(AXID.settingsHubSearch)
        let field = app.textFields[AXID.settingsSearchField].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.auditTap()
        field.typeText("bedtime")
        let bedtime = app.descendants(matching: .any)[AXID.settingsSearchResult("bedtime")].firstMatch
        XCTAssertTrue(bedtime.waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "S01-settings-search-bedtime")
        bedtime.auditTap()
        XCTAssertTrue(elementExists(AXID.settingsRowBedtimeReminder, timeout: 5))
        addScreenshotAttachment(named: "S01-settings-bedtime-detail")

        let back = settingsBackButton
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.auditTap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "bedtime", "Back should retain the search query")
        field.auditTap()
        field.typeKey("a", modifierFlags: .command)
        field.typeText("zz-no-matching-setting")
        XCTAssertFalse(bedtime.exists)
        addScreenshotAttachment(named: "S01-settings-search-empty")
    }

    func testSearchThemeApplyReturnsToGallery() throws {
        openSettingsCategory(AXID.settingsHubSearch)
        let field = app.textFields[AXID.settingsSearchField].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.auditTap()
        field.typeText("patisserie")
        let result = app.buttons[AXID.settingsSearchResult("theme-patisserie")].firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        result.auditTap()
        let apply = app.buttons[AXID.settingsThemeApply].firstMatch
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        apply.auditTap()
        dismissIconConfirmation()
        let gallery = app.scrollViews[AXID.settingsThemeGallery].firstMatch
        XCTAssertTrue(gallery.waitForExistence(timeout: 5), "Apply should open the gallery")
        let themeID = "settings-theme-patisserie"
        XCTAssertTrue(app.revealFullyVisible(themeID, in: gallery, maxMoves: 20))
        XCTAssertTrue(app.buttons[themeID].firstMatch.isSelected)
    }

    func testCategoryDetailsOpenFromHub() throws {
        openSettingsCategory(AXID.settingsHubWorkout)
        XCTAssertTrue(elementExists(AXID.settingsRowRestTime, timeout: 5))
        addScreenshotAttachment(named: "S01-settings-workout")
        openSettingsCategory(AXID.settingsHubPrivacy)
        XCTAssertTrue(elementExists("settings-row-privacy-policy", timeout: 5))
        XCTAssertTrue(elementExists(AXID.settingsRowICloudSync, timeout: 5))
        VisualAudit.capture("S01 privacy policy")
        addScreenshotAttachment(named: "S01-settings-privacy")
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCTAssertTrue(elementExists(AXID.settingsHubHome, timeout: 5), "Split layout keeps the hub visible")
        }
    }

    func testEncryptedBackupFileShowsSeparateKeyBeforeExport() throws {
        openSettingsCategory(AXID.settingsHubPrivacy)
        let entry = app.descendants(matching: .any)["settings-row-encrypted-backup"].firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        entry.tap()
        let create = app.buttons["backup-file-create"]
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["backup-file-choose"].exists)
        addScreenshotAttachment(named: "S01-encrypted-backup-file")
        create.tap()
        let reveal = app.buttons["backup-file-show-key"]
        XCTAssertTrue(reveal.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["backup-file-export"].isEnabled)
        XCTAssertTrue(app.buttons["backup-file-external"].exists)
        XCTAssertFalse(app.buttons["backup-file-export-settings"].exists)
        addScreenshotAttachment(named: "S01-backup-key-hidden")
        let cancel = app.buttons.matching(NSPredicate(format: "label IN %@", ["Cancel", "취소", "キャンセル"])).firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 3))
        cancel.tap()
        app.buttons["backup-file-create-settings"].tap()
        XCTAssertTrue(app.buttons["backup-file-export-settings"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["backup-file-export-settings"].isEnabled)
        XCTAssertFalse(app.buttons["backup-file-external"].exists)
    }

    func testLifeUsesExistingCloudSync() throws {
        openSettingsCategory(AXID.settingsHubPrivacy)
        let cloud = app.switches[AXID.settingsRowICloudSync].firstMatch
        func tapCloudSwitch() {
            // On Duo the navigation rail occupies the trailing inset in both postures.
            let thumb = cloud.switches.firstMatch
            if thumb.exists && thumb.isHittable {
                thumb.tap()
            } else {
                cloud.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
                    .withOffset(CGVector(dx: -22, dy: 0)).tap()
            }
        }
        XCTAssertTrue(cloud.waitForExistence(timeout: 5))
        XCTAssertEqual(cloud.value as? String, "1")
        let scope = app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS[c] %@ OR label CONTAINS %@ OR label CONTAINS %@",
            "caffeine", "카페인", "カフェイン"
        )).firstMatch
        XCTAssertTrue(scope.waitForExistence(timeout: 3), "The iCloud row should describe Life records")
        let force = app.buttons["settings-row-force-sync"].firstMatch
        XCTAssertTrue(force.waitForExistence(timeout: 5))
        XCTAssertTrue(force.isEnabled)
        addScreenshotAttachment(named: "S01-life-cloud")
        force.auditTap()
        XCTAssertTrue(cloud.isHittable)
        tapCloudSwitch()
        expectation(for: NSPredicate(format: "enabled == false"), evaluatedWith: force)
        waitForExpectations(timeout: 5)
        launchApp(with: LaunchConfiguration(resetState: false))
        navigateToSettings()
        openSettingsCategory(AXID.settingsHubPrivacy)
        XCTAssertTrue(cloud.waitForExistence(timeout: 5))
        XCTAssertEqual(cloud.value as? String, "0")
        XCTAssertFalse(force.isEnabled)
        tapCloudSwitch()
        expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: force)
        waitForExpectations(timeout: 5)
        XCTAssertEqual(cloud.value as? String, "1")
    }

    func testDataPrivacySectionExists() throws {
        openSettingsCategory(AXID.settingsHubPrivacy)
        _ = app.scrollToElementIfNeeded(AXID.settingsRowICloudSync)
        XCTAssertTrue(
            elementExists(AXID.settingsRowICloudSync, timeout: 5),
            "iCloud Sync row should exist"
        )
        let cloud = app.switches[AXID.settingsRowICloudSync].firstMatch
        let nearby = app.switches["settings-row-nearby-workouts"].firstMatch
        XCTAssertEqual(cloud.value as? String, "1")
        XCTAssertEqual(nearby.value as? String, "1")
        XCTAssertTrue(elementExists("settings-row-restore-legacy-workouts", timeout: 3))
        addScreenshotAttachment(named: "S01-workout-restore-privacy")
        // The accessibility element spans the full row on iPad. Tap the switch at its trailing edge.
        nearby.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
            .withOffset(CGVector(dx: -22, dy: 0)).tap()
        expectation(for: NSPredicate(format: "value == %@", "0"), evaluatedWith: nearby)
        waitForExpectations(timeout: 5)
        XCTAssertEqual(cloud.value as? String, "1")

        launchApp(with: LaunchConfiguration(resetState: false))
        navigateToSettings()
        openSettingsCategory(AXID.settingsHubPrivacy)
        let restoredNearby = app.switches["settings-row-nearby-workouts"].firstMatch
        XCTAssertTrue(restoredNearby.waitForExistence(timeout: 5))
        XCTAssertEqual(restoredNearby.value as? String, "0")
        XCTAssertEqual(app.switches[AXID.settingsRowICloudSync].firstMatch.value as? String, "1")
        _ = app.scrollToElementIfNeeded(AXID.settingsRowLocationAccess, maxSwipes: 8)
        XCTAssertTrue(
            elementExists(AXID.settingsRowLocationAccess, timeout: 5),
            "Location Access row should exist"
        )
    }

    func testSimulatorMockDataControlsExist() throws {
        openSettingsCategory(AXID.settingsHubMockData)
        _ = app.scrollToElementIfNeeded(AXID.settingsButtonSeedAdvancedMockData, maxSwipes: 8)
        XCTAssertTrue(
            elementExists(AXID.settingsButtonSeedAdvancedMockData, timeout: 5),
            "Seed Advanced Mock Data button should exist on simulator"
        )
        XCTAssertTrue(
            elementExists(AXID.settingsButtonResetMockData, timeout: 5),
            "Reset Mock Data button should exist on simulator"
        )
    }

    func testAboutSectionExists() throws {
        openSettingsCategory(AXID.settingsHubAbout)
        _ = app.scrollToElementIfNeeded(AXID.settingsRowVersion)
        XCTAssertTrue(
            elementExists(AXID.settingsRowVersion, timeout: 5),
            "Version row should exist"
        )
    }

    func testWhatsNewLinkExists() throws {
        openSettingsCategory(AXID.settingsHubAbout)
        _ = app.scrollToElementIfNeeded(AXID.settingsRowWhatsNew)
        XCTAssertTrue(
            elementExists(AXID.settingsRowWhatsNew, timeout: 5),
            "What's New navigation link should exist"
        )
    }

    func testNavigateToWhatsNew() throws {
        openReleaseFromSettings()
        let back = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(back.waitForExistence(timeout: 5), "Manual release detail should have a back button")
        back.tap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.notificationHubScreen].firstMatch.waitForExistence(timeout: 5),
                      "Back should return to the News filter in Notifications")
        let release = app.buttons[AXID.notificationsNewsRelease].firstMatch
        XCTAssertTrue(release.waitForExistence(timeout: 5))
        XCTAssertTrue(["Read", "읽음", "既読"].contains(release.value as? String ?? ""),
                      "The release is marked read after the detail appears")
    }

    func testWhatsNewNotificationsDetailShowsArtwork() throws {
        openReleaseFromSettings()
        openHistoricalRelease("1.1.0")

        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.whatsNewRow("notifications"), maxSwipes: 18))
        let notificationsRow = app.descendants(matching: .any)[AXID.whatsNewRow("notifications")].firstMatch
        XCTAssertTrue(
            notificationsRow.waitForExistence(timeout: 5),
            "Notifications row should exist in What's New"
        )
        addScreenshotAttachment(named: "S05 Today visual cards")
        notificationsRow.tap()

        let notificationsDetail = app.descendants(matching: .any)["whatsnew-detail-notifications"].firstMatch
        XCTAssertTrue(
            notificationsDetail.waitForExistence(timeout: 5),
            "Notifications detail should open from What's New"
        )

        let artwork = app.descendants(matching: .any)[AXID.whatsNewArtwork("notifications", style: "hero")].firstMatch
        XCTAssertTrue(
            artwork.waitForExistence(timeout: 5),
            "Notifications detail should show hero artwork"
        )
        addScreenshotAttachment(named: "S06 Notifications screenshot")
    }

    func testWhatsNewSleepDebtDetailExists() throws {
        openReleaseFromSettings()
        openHistoricalRelease("1.0.0")

        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.whatsNewRow("sleepDebt"), maxSwipes: 18))
        let sleepDebtRow = app.descendants(matching: .any)[AXID.whatsNewRow("sleepDebt")].firstMatch
        XCTAssertTrue(
            sleepDebtRow.waitForExistence(timeout: 5),
            "Sleep Debt row should exist in What's New"
        )
        sleepDebtRow.tap()

        let sleepDebtDetail = app.descendants(matching: .any)["whatsnew-detail-sleepDebt"].firstMatch
        XCTAssertTrue(
            sleepDebtDetail.waitForExistence(timeout: 5),
            "Sleep Debt detail should open from What's New"
        )

        let artwork = app.descendants(matching: .any)[AXID.whatsNewArtwork("sleepDebt", style: "hero")].firstMatch
        XCTAssertTrue(
            artwork.waitForExistence(timeout: 5),
            "Sleep Debt detail should show hero artwork"
        )
    }

    func testWhatsNewWidgetDetailExists() throws {
        openReleaseFromSettings()
        openHistoricalRelease("1.1.0")

        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.whatsNewRow("widgets"), maxSwipes: 18))
        let widgetsRow = app.descendants(matching: .any)[AXID.whatsNewRow("widgets")].firstMatch
        XCTAssertTrue(
            widgetsRow.waitForExistence(timeout: 5),
            "Widgets row should exist in What's New"
        )
        widgetsRow.tap()

        let widgetsDetail = app.descendants(matching: .any)["whatsnew-detail-widgets"].firstMatch
        XCTAssertTrue(
            widgetsDetail.waitForExistence(timeout: 5),
            "Widgets detail should open from What's New"
        )

        let artwork = app.descendants(matching: .any)[AXID.whatsNewArtwork("widgets", style: "hero")].firstMatch
        XCTAssertTrue(
            artwork.waitForExistence(timeout: 5),
            "Widgets detail should show hero artwork"
        )
    }

    func testWhatsNewMuscleMapDetailExists() throws {
        openReleaseFromSettings()
        openHistoricalRelease("1.2.0")

        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.whatsNewRow("muscleMap"), maxSwipes: 18))
        let muscleMapRow = app.descendants(matching: .any)[AXID.whatsNewRow("muscleMap")].firstMatch
        XCTAssertTrue(
            muscleMapRow.waitForExistence(timeout: 5),
            "Muscle Map row should exist in What's New"
        )
        muscleMapRow.tap()

        let muscleMapDetail = app.descendants(matching: .any)["whatsnew-detail-muscleMap"].firstMatch
        XCTAssertTrue(
            muscleMapDetail.waitForExistence(timeout: 5),
            "Muscle Map detail should open from What's New"
        )

        let artwork = app.descendants(matching: .any)[AXID.whatsNewArtwork("muscleMap", style: "hero")].firstMatch
        XCTAssertTrue(
            artwork.waitForExistence(timeout: 5),
            "Muscle Map detail should show hero artwork"
        )
    }

    private func openReleaseFromSettings() {
        openSettingsCategory(AXID.settingsHubAbout)
        XCTAssertTrue(app.scrollToElementIfNeeded(AXID.settingsRowWhatsNew),
                      "What's New entry should remain reachable in Settings")
        let link = app.descendants(matching: .any)[AXID.settingsRowWhatsNew].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        link.tap()

        let hub = app.descendants(matching: .any)[AXID.notificationHubScreen].firstMatch
        XCTAssertTrue(hub.waitForExistence(timeout: 5), "Settings should open the notification hub")
        let filter = app.segmentedControls[AXID.notificationsFilter].firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 5))
        // Picker order is All, Health, News across localizations.
        let news = filter.buttons.element(boundBy: 2)
        XCTAssertTrue(news.waitForExistence(timeout: 5))
        XCTAssertTrue(news.isSelected, "Settings should enter with the News filter selected")

        let release = app.buttons[AXID.notificationsNewsRelease].firstMatch
        XCTAssertTrue(release.waitForExistence(timeout: 5), "Current release should be available")
        release.tap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.whatsNewScreen].firstMatch.waitForExistence(timeout: 5),
                      "Manual release detail should open from News")
    }

    private func openHistoricalRelease(_ version: String) {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("whatsnew-history-link", maxSwipes: 12))
        app.buttons["whatsnew-history-link"].firstMatch.tap()
        XCTAssertTrue(app.scrollViews["whatsnew-history-screen"].firstMatch.waitForExistence(timeout: 5))
        let releaseID = "whatsnew-history-release-\(version)"
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(releaseID, maxSwipes: 8))
        app.buttons[releaseID].firstMatch.tap()
    }
}


@MainActor
final class SettingsHubKoreanCaptureTests: UITestBaseCase {
    override var additionalLaunchArguments: [String] {
        ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "--ui-test-style", "light"]
    }

    private func capture(_ name: String) {
        if VisualAudit.isEnabled {
            VisualAudit.capture(name)
        } else {
            addScreenshotAttachment(named: name)
        }
    }

    func testKoreanHubGalleryPreviewAndDetails() {
        navigateToSettings()
        XCTAssertTrue(elementExists(AXID.settingsHubHome, timeout: 5))
        capture("S01-ko-settings-home")

        openSettingsCategory(AXID.settingsSectionAppearance)
        let gallery = app.scrollViews[AXID.settingsThemeGallery].firstMatch
        XCTAssertTrue(gallery.waitForExistence(timeout: 5))
        capture("S01-ko-theme-gallery")
        XCTAssertTrue(app.revealFullyVisible(
            "settings-theme-patisserie", in: gallery, maxMoves: 20
        ))
        app.buttons["settings-theme-patisserie"].auditTap()
        XCTAssertTrue(elementExists(AXID.settingsThemeApply, timeout: 5))
        capture("S01-ko-theme-preview-light")
        app.descendants(matching: .any)[AXID.settingsPreviewDark].firstMatch.auditTap()
        capture("S01-ko-theme-preview-dark")

        openSettingsCategory(AXID.settingsHubWorkout)
        XCTAssertTrue(elementExists(AXID.settingsRowRestTime, timeout: 5))
        capture("S01-ko-workout-detail")
        openSettingsCategory(AXID.settingsHubPrivacy)
        XCTAssertTrue(elementExists(AXID.settingsRowICloudSync, timeout: 5))
        capture("S01-ko-privacy-detail")
    }
}


/// Focused visual audit for the current release list and feature detail.
/// Kept separate from SettingsSmokeTests so its launch and navigation cannot
/// change the setup of the existing smoke cases.
@MainActor
final class WhatsNewVisualAuditTests: UITestBaseCase {
    override var additionalLaunchArguments: [String] {
        ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    func testCaptureFinalRunningVoiceChooser() throws {
        openSettingsForAudit()
        openSettingsCategory(AXID.settingsHubWorkout)
        let rowID = "settings-row-running-voice"
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(rowID, maxSwipes: 10))
        app.buttons[rowID].firstMatch.auditTap()
        XCTAssertTrue(app.navigationBars["Running Voice"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Running split"].firstMatch.exists)
        let voices = [("F5", "Arin"), ("F1", "Seoha"), ("M1", "Ian"), ("M5", "Taeo")]
        for (voiceID, name) in voices {
            let option = app.buttons["settings-running-voice-style-\(voiceID)"].firstMatch
            let preview = app.buttons["settings-running-voice-preview-\(voiceID)"].firstMatch
            XCTAssertTrue(option.waitForExistence(timeout: 5))
            XCTAssertEqual(option.label, name)
            XCTAssertTrue(option.isEnabled)
            XCTAssertTrue(preview.waitForExistence(timeout: 5) && preview.isEnabled)
        }
        let disclosure = app.staticTexts["settings-running-voice-disclosure"].firstMatch
        XCTAssertTrue(disclosure.waitForExistence(timeout: 5))
        XCTAssertEqual(disclosure.label, "Korean AI-generated voice")
        VisualAudit.capture("Running Voice final chooser")
        addScreenshotAttachment(named: "Running Voice final chooser")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("settings-running-voice-disclosure"))
        VisualAudit.capture("Running Voice chooser with disclosure")
        addScreenshotAttachment(named: "Running Voice chooser with disclosure")
    }

    func testBundledAnnouncementArtworkOpensEveryStep() throws {
        assertAnnouncement("badgeUniverse", version: "1.3.0", mediaCount: 3)
    }

    func testWorkoutMedalSharingAnnouncement() throws {
        assertAnnouncement("workoutMedalSharing", version: "1.3.0", mediaCount: 2)
    }

    func testSeasonalMissionsAnnouncement() throws {
        assertAnnouncement("seasonalMissions", version: "1.3.0", mediaCount: 3)
    }

    func testInbodyImportAnnouncement() throws {
        assertAnnouncement("inbodyImport", version: "1.3.0", mediaCount: 2)
    }

    func testBodyMetricHistoryAnnouncement() throws {
        assertAnnouncement("bodyMetricHistory", version: "1.3.0", mediaCount: 3)
    }

    func testExerciseFormCoachAnnouncement() throws {
        assertAnnouncement("exerciseFormCoach", version: "1.3.0", mediaCount: 2)
    }

    func testKoreanRunningGuidanceVoiceAnnouncement() throws {
        assertAnnouncement("koreanRunningGuidanceVoice", version: "1.3.0", mediaCount: 1)
    }

    func testMealNutritionAnnouncement() throws {
        assertAnnouncement("mealNutrition", version: "1.4.0", mediaCount: 3)
    }

    func testDailyCheckInAnnouncement() throws {
        assertAnnouncement("dailyCheckIn", version: "1.4.0", mediaCount: 2)
    }

    func testBriefingArchiveAnnouncement() throws {
        assertAnnouncement("briefingArchive", version: "1.4.0", mediaCount: 2)
    }

    func testIntakeTrendsAnnouncement() throws {
        assertAnnouncement("intakeTrends", version: "1.4.0", mediaCount: 2)
    }

    func testRepeatDrinkIntakeAnnouncement() throws {
        assertAnnouncement("repeatDrinkIntake", version: "1.4.0", mediaCount: 3)
    }

    func testHabitQuickPinsAnnouncement() throws {
        assertAnnouncement("habitQuickPins", version: "1.4.0", mediaCount: 2)
    }

    func testBadgeCollectionPostersAnnouncement() throws {
        assertAnnouncement("badgeCollectionPosters", version: "1.4.0", mediaCount: 2)
    }

    func testLeagueRankingUpdatesAnnouncement() throws {
        assertAnnouncement("leagueRankingUpdates", version: "1.4.0", mediaCount: 2)
    }

    func testWeeklyIronTotalAnnouncement() throws {
        assertAnnouncement("weeklyIronTotal", version: "1.4.0", mediaCount: 2)
    }

    func testAllRunningHistoryAnnouncement() throws {
        assertAnnouncement("allRunningHistory", version: "1.4.0", mediaCount: 2)
    }

    func testAdaptiveNotificationDetailsAnnouncement() throws {
        assertAnnouncement("adaptiveNotificationDetails", version: "1.4.0", mediaCount: 3)
    }

    func testActivityRingsAnnouncement() throws {
        assertAnnouncement("activityRings", mediaCount: 3)
    }

    func testRecoverySleepAnnouncement() throws {
        assertAnnouncement("recoverySleep", mediaCount: 2)
    }

    func testNextSetCoachAnnouncement() throws {
        assertAnnouncement("nextSetCoach", mediaCount: 3)
    }

    func testCardioEnvironmentAnnouncement() throws {
        assertAnnouncement("cardioEnvironment", mediaCount: 3)
    }

    func testPeriodHistoryShareAnnouncement() throws {
        assertAnnouncement("periodHistoryShare", mediaCount: 3)
    }

    func testWorkoutSharePreviewAnnouncement() throws {
        assertAnnouncement("workoutSharePreview", mediaCount: 2)
    }

    func testInBodyReviewAnnouncement() throws {
        assertAnnouncement("inBodyReview", mediaCount: 2)
    }

    func testNacreThemeAnnouncement() throws {
        assertAnnouncement("nacreTheme", mediaCount: 2)
    }

    private func assertAnnouncement(_ featureID: String, version: String = "1.5.0", mediaCount: Int) {
        openSettingsForAudit()
        openManualReleaseFromSettings()
        let current = app.scrollViews[AXID.whatsNewScreen].firstMatch
        XCTAssertTrue(current.staticTexts["1.5.0"].firstMatch.waitForExistence(timeout: 5))
        let list: XCUIElement
        if version == "1.5.0" {
            list = current
        } else {
            openHistoricalReleaseForAudit(version)
            list = app.scrollViews["whatsnew-history-screen"].firstMatch
        }
        let rowID = AXID.whatsNewRow(featureID)
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(rowID, maxSwipes: 12))
        let row = app.buttons[rowID].firstMatch
        XCTAssertTrue(row.isEnabled)
        VisualAudit.capture("S05 \(version) \(featureID) card")
        addScreenshotAttachment(named: "S05 \(version) \(featureID) card")
        row.auditTap()

        let detail = app.scrollViews["whatsnew-detail-\(featureID)"].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 8))
        XCTAssertTrue(detail.staticTexts[version].firstMatch.waitForExistence(timeout: 5))
        VisualAudit.capture("S06 \(version) \(featureID) detail")
        if !VisualAudit.isEnabled { addScreenshotAttachment(named: "S06 \(version) \(featureID) detail") }
        for index in 1...mediaCount {
            let step = index == 1 ? "hero" : "step-\(index)"
            let artworkID = AXID.whatsNewArtwork(featureID, style: step)
            XCTAssertTrue(app.scrollToHittableElementIfNeeded(artworkID, maxSwipes: 12))
            let artwork = app.buttons[artworkID].firstMatch
            XCTAssertTrue(artwork.isEnabled)
            let altText = artwork.label
            XCTAssertFalse(altText.isEmpty)
            VisualAudit.capture("S06 \(version) \(featureID) \(step)")
            artwork.auditTap()

            let done = app.buttons["whatsnew-image-done"].firstMatch
            XCTAssertTrue(done.waitForExistence(timeout: 5) && done.isHittable)
            XCTAssertTrue(app.images.matching(NSPredicate(format: "label == %@", altText)).firstMatch.waitForExistence(timeout: 5),
                          "Full-screen artwork retains its accessibility description")
            VisualAudit.capture("S06 \(version) \(featureID) full resolution \(step)")
            addScreenshotAttachment(named: "S06 \(version) \(featureID) full resolution \(step)")
            done.auditTap()
            XCTAssertTrue(done.waitForNonExistence(timeout: 5))
            XCTAssertTrue(detail.waitForExistence(timeout: 5))
        }

        XCTAssertTrue(app.scrollToHittableElementIfNeeded("whatsnew-feature-path", maxSwipes: 8))
        XCTAssertTrue(detail.staticTexts["Where to find it"].firstMatch.waitForExistence(timeout: 5))
        let route = detail.staticTexts.matching(NSPredicate(
            format: "identifier == %@ AND label != %@", "whatsnew-feature-path", "Where to find it"
        )).firstMatch
        XCTAssertTrue(route.waitForExistence(timeout: 5))
        XCTAssertFalse(route.label.isEmpty)
        for _ in 0..<3 where !route.isHittable { detail.swipeUp() }
        XCTAssertTrue(route.isHittable, "The feature's starting path is visible")
        VisualAudit.capture("S06 \(version) \(featureID) path")
        addScreenshotAttachment(named: "S06 \(version) \(featureID) path")
        app.buttons["BackButton"].firstMatch.auditTap()
        XCTAssertTrue(list.waitForExistence(timeout: 5))
    }

    func testBodyAgeAnnouncementShowsFourteenDayEstimateAndRecords() throws {
        openSettingsForAudit()
        openManualReleaseFromSettings()
        openHistoricalReleaseForAudit("1.2.0")
        let featureID = "bodyAgeBeta"
        let row = AXID.whatsNewRow(featureID)
        let fold = ProcessInfo.processInfo.environment["DUNE_VISUAL_AUDIT_FOLD"] == "1"
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(row))
        if fold {
            VisualAudit.capture("FOLD:closed S05 Body Age")
            VisualAudit.capture("FOLD:openFlat S05 Body Age")
            reassertDuoOpenLandscapeIfNeeded()
            XCTAssertTrue(app.scrollToHittableElementIfNeeded(row))
            // The upper part of the card can sit behind the toolbar after reflow.
            let card = app.buttons[row].firstMatch
            let visible = card.frame.intersection(app.windows.firstMatch.frame)
            XCTAssertGreaterThan(visible.height, 0)
            VisualAudit.capture("S05 Body Age after reflow")
            card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65)).tap()
        } else {
            addScreenshotAttachment(named: "S05 Body Age")
            app.descendants(matching: .any)[row].firstMatch.tap()
        }
        let detail = app.scrollViews["whatsnew-detail-\(featureID)"].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        let period = NSPredicate(format: "label CONTAINS %@", "14 full days")
        XCTAssertTrue(detail.staticTexts.matching(period).firstMatch.waitForExistence(timeout: 5))
        if fold {
            VisualAudit.capture("S06 Body Age")
            VisualAudit.capture("FOLD:closed S06 Body Age")
        } else {
            addScreenshotAttachment(named: "S06 Body Age")
        }
        for step in ["hero", "step-2"] {
            let artwork = AXID.whatsNewArtwork(featureID, style: step)
            XCTAssertTrue(app.scrollToHittableElementIfNeeded(artwork))
            app.buttons[artwork].firstMatch.tap()
            let done = app.buttons["whatsnew-image-done"].firstMatch
            XCTAssertTrue(done.waitForExistence(timeout: 5))
            addScreenshotAttachment(named: "S06 Body Age full resolution \(step)")
            done.tap()
            XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        }
    }

    func testManualReleaseListOpensFeatureAndReturns() throws {
        openSettingsForAudit()
        let captureDuo = ProcessInfo.processInfo.environment["DUNE_VISUAL_AUDIT_FOLD"] == "1"
        openManualReleaseFromSettings(captureFoldedNews: captureDuo)
        let release = app.scrollViews[AXID.whatsNewScreen].firstMatch
        XCTAssertTrue(release.staticTexts["1.5.0"].firstMatch.waitForExistence(timeout: 5),
                      "Current manual release retains its catalog version")
        let feature = app.descendants(matching: .any)[AXID.whatsNewRow("activityRings")].firstMatch
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.whatsNewRow("activityRings"), maxSwipes: 8),
                      "Current release feature stays reachable")
        XCTAssertTrue(feature.label.contains("Activity rings and badges"), "Feature keeps its supplied title")
        if captureDuo {
            VisualAudit.capture("FOLD:closed S05 release list")
            VisualAudit.capture("FOLD:openFlat S05 release list")
            reassertDuoOpenLandscapeIfNeeded()
        }
        VisualAudit.capture("S05 manual release list")
        feature.auditTap()

        let detail = app.scrollViews["whatsnew-detail-activityRings"].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 5), "Manual release opens its feature detail")
        XCTAssertTrue(app.descendants(matching: .any)[AXID.whatsNewArtwork("activityRings", style: "hero")]
            .firstMatch.waitForExistence(timeout: 5), "The activity rings capture is bundled")
        XCTAssertFalse(app.buttons["whatsnew-close-button"].exists,
                       "Manual release uses native Back instead of Done")
        VisualAudit.capture("S06 manual feature detail")
        if captureDuo {
            VisualAudit.capture("FOLD:closed S06 feature detail")
        }

        let detailBack = captureDuo
            ? app.buttons["BackButton"].firstMatch
            : app.navigationBars["Activity rings and badges"].buttons["BackButton"].firstMatch
        XCTAssertTrue(detailBack.waitForExistence(timeout: 5) && detailBack.isHittable,
                      "Feature detail keeps native Back")
        detailBack.auditTap()
        XCTAssertTrue(release.waitForExistence(timeout: 5), "Back returns to the release list")
        let releaseBack = captureDuo
            ? app.buttons["BackButton"].firstMatch
            : app.navigationBars["What's New"].buttons["BackButton"].firstMatch
        XCTAssertTrue(releaseBack.waitForExistence(timeout: 5) && releaseBack.isHittable,
                      "Release list keeps native Back")
        releaseBack.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[AXID.notificationHubScreen].firstMatch.waitForExistence(timeout: 5),
                      "Back returns to News in Notifications")
        if captureDuo {
            VisualAudit.capture("FOLD:openFlat T11 current release after Back")
            XCTAssertTrue(app.buttons[AXID.notificationsNewsRelease].firstMatch.waitForExistence(timeout: 5),
                          "News keeps the 1.5.0 release after unfolding")
        }
    }

    func testManualFeaturedReleaseArtworkAndVideo() throws {
        openSettingsForAudit()
        openManualReleaseFromSettings()
        openHistoricalReleaseForAudit("1.1.0")

        let featureID = "redBreathTheme"
        let featureRowID = AXID.whatsNewRow(featureID)
        let feature = app.descendants(matching: .any)[featureRowID].firstMatch
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(featureRowID, maxSwipes: 30),
                      "S05 featured release card stays reachable")
        XCTAssertTrue(feature.isHittable, "S05 featured release card can be opened")
        let captureDuo = ProcessInfo.processInfo.environment["DUNE_VISUAL_AUDIT_FOLD"] == "1"
        if captureDuo {
            VisualAudit.capture("FOLD:closed S05 featured release card")
            VisualAudit.capture("FOLD:openFlat S05 featured release card")
            // Audit the native display transition without a separate orientation change.
        }
        VisualAudit.capture("S05 featured release card")
        feature.auditTap()

        let detail = app.scrollViews["whatsnew-detail-\(featureID)"].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 5), "S06 featured detail opens")
        let heroID = AXID.whatsNewArtwork(featureID, style: "hero")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(heroID, maxSwipes: 8),
                      "S06 first feature artwork remains reachable")
        VisualAudit.capture("S06 featured artwork hero")
        if captureDuo {
            VisualAudit.capture("FOLD:closed S06 featured artwork hero")
            guard detail.exists, app.buttons[heroID].firstMatch.isHittable else {
                VisualAudit.capture("S06 refolded artwork not hittable")
                XCTFail("The detail and artwork must remain visible and tappable when the cover display takes over")
                return
            }
        }

        app.buttons[heroID].firstMatch.auditTap()
        let imageDone = app.buttons["whatsnew-image-done"].firstMatch
        XCTAssertTrue(imageDone.waitForExistence(timeout: 5), "The original capture opens at full size")
        imageDone.auditTap()
        XCTAssertTrue(imageDone.waitForNonExistence(timeout: 5), "Done returns to the feature detail")

        let stepTwoID = AXID.whatsNewArtwork(featureID, style: "step-2")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(stepTwoID, maxSwipes: 12),
                      "S06 subsequent feature artwork stays reachable")
        VisualAudit.capture("S06 featured artwork step 2")

        let videoID = "whatsnew-video-\(featureID)"
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(videoID, maxSwipes: 12),
                      "S06 video action stays reachable")
        let video = app.buttons[videoID].firstMatch
        XCTAssertTrue(video.isHittable, "S06 video action can be opened")
        video.auditTap()

        let done = app.buttons["whatsnew-video-done"].firstMatch
        XCTAssertTrue(app.navigationBars["Feature video"].firstMatch.waitForExistence(timeout: 5),
                      "S06 video opens in a native player")
        XCTAssertTrue(done.waitForExistence(timeout: 5) && done.isHittable,
                      "S06 native player keeps Done reachable")
        VisualAudit.capture("S06 featured video player")
        done.auditTap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5),
                      "Done dismisses the native player")
        XCTAssertTrue(detail.waitForExistence(timeout: 5),
                      "Dismissing the video returns to the feature detail")
    }

    private func tapHistoryItem(_ item: XCUIElement, in history: XCUIElement) {
        // On Duo a hittable row can still have its center behind the floating navigation bar.
        let bar = app.navigationBars["Previous Versions"].firstMatch
        let list = history.frame
        let visible = list.divided(atDistance: max(0, bar.frame.maxY - list.minY), from: .minYEdge).remainder
        let origin = history.coordinate(withNormalizedOffset: .zero)
        if item.frame.intersection(visible).height < 32 {
            // Move a short distance without momentum so the first row stays onscreen.
            let delta = visible.height * (item.frame.midY < visible.midY ? 0.3 : -0.3)
            let start = history.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: delta)),
                        withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        let target = item.frame.intersection(visible)
        guard item.isHittable, target.height >= 32, target.width >= 32 else {
            XCTFail("History item outside the visible list: \(item.identifier) at \(item.frame)")
            return
        }
        origin.withOffset(CGVector(dx: target.midX - list.minX, dy: target.midY - list.minY)).auditTap()
    }

    func testReleaseHistorySeparatesVersions() throws {
        openSettingsForAudit()
        openManualReleaseFromSettings()

        let current = app.scrollViews[AXID.whatsNewScreen].firstMatch
        XCTAssertTrue(current.staticTexts["1.5.0"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)[AXID.whatsNewRow("activityRings")]
            .firstMatch.waitForExistence(timeout: 5), "The current release shows its representative feature")
        let count = app.descendants(matching: .any)["whatsnew-current-count"].firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 5))
        XCTAssertEqual(count.label, "8 features", "The current release contains 8 features")
        VisualAudit.capture("S05 Current release")
        XCTAssertFalse(app.descendants(matching: .any)[AXID.whatsNewRow("mealNutrition")].firstMatch.exists)
        XCTAssertFalse(app.descendants(matching: .any)[AXID.whatsNewRow("badgeUniverse")].firstMatch.exists)
        XCTAssertFalse(app.descendants(matching: .any)[AXID.whatsNewRow("todayDailyBrief")].firstMatch.exists)
        XCTAssertFalse(app.descendants(matching: .any)[AXID.whatsNewRow("sleepDebt")].firstMatch.exists,
                       "An older feature is absent from the current screen")

        XCTAssertTrue(app.scrollToHittableElementIfNeeded("whatsnew-history-link", maxSwipes: 12))
        app.buttons["whatsnew-history-link"].firstMatch.auditTap()
        let history = app.scrollViews["whatsnew-history-screen"].firstMatch
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Previous Versions"].firstMatch.waitForExistence(timeout: 5))
        let release140 = app.buttons["whatsnew-history-release-1.4.0"].firstMatch
        let release130 = app.buttons["whatsnew-history-release-1.3.0"].firstMatch
        let release120 = app.buttons["whatsnew-history-release-1.2.0"].firstMatch
        let release110 = app.buttons["whatsnew-history-release-1.1.0"].firstMatch
        let release100 = app.buttons["whatsnew-history-release-1.0.0"].firstMatch
        VisualAudit.capture("S10 Release history 1.5.0")
        if !VisualAudit.isEnabled { addScreenshotAttachment(named: "S10 Release history 1.5.0") }
        XCTAssertTrue(release140.waitForExistence(timeout: 5))
        XCTAssertEqual(release140.label, "1.4.0, 11 release notes")
        XCTAssertTrue(app.scrollToElementIfNeeded("whatsnew-history-release-1.3.0"))
        XCTAssertTrue(release130.waitForExistence(timeout: 5))
        XCTAssertEqual(release130.label, "1.3.0, 7 release notes")
        XCTAssertTrue(app.scrollToElementIfNeeded("whatsnew-history-release-1.2.0"))
        XCTAssertEqual(release120.label, "1.2.0, 17 release notes")
        XCTAssertTrue(app.scrollToElementIfNeeded("whatsnew-history-release-1.1.0"))
        XCTAssertEqual(release110.label, "1.1.0, 32 release notes")
        XCTAssertTrue(app.scrollToElementIfNeeded("whatsnew-history-release-1.0.0"))
        XCTAssertEqual(release100.label, "1.0.0, 21 release notes")
        XCTAssertFalse(app.buttons["whatsnew-history-release-1.0.1"].exists,
                       "The 1.0.1 patch is consolidated into 1.1.0")
        XCTAssertFalse(app.buttons["whatsnew-history-release-1.5.0"].exists)
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("whatsnew-history-release-1.4.0", maxSwipes: 8, direction: .down))
        XCTAssertEqual(release140.value as? String, "Collapsed")
        release140.auditTap()
        XCTAssertEqual(release140.value as? String, "Expanded")
        let meal = AXID.whatsNewRow("mealNutrition")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(meal, maxSwipes: 8))
        VisualAudit.capture("S10 Expanded release 1.4.0")
        app.buttons[meal].firstMatch.auditTap()
        let detail140 = app.scrollViews["whatsnew-detail-mealNutrition"].firstMatch
        XCTAssertTrue(detail140.waitForExistence(timeout: 5))
        XCTAssertTrue(detail140.staticTexts["1.4.0"].firstMatch.waitForExistence(timeout: 5))
        VisualAudit.capture("S06 Historical 1.4.0 feature detail")
        app.buttons["BackButton"].firstMatch.auditTap()
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("whatsnew-history-release-1.4.0", maxSwipes: 8, direction: .down))
        XCTAssertEqual(release140.value as? String, "Expanded")
        release140.auditTap()
        XCTAssertEqual(release140.value as? String, "Collapsed")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("whatsnew-history-release-1.3.0", maxSwipes: 8))
        XCTAssertEqual(release130.value as? String, "Collapsed")
        release130.auditTap()
        VisualAudit.capture("S10 Expanded release 1.3.0")
        let badgeFeature = AXID.whatsNewRow("badgeUniverse")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(badgeFeature, maxSwipes: 8))
        app.buttons[badgeFeature].firstMatch.auditTap()
        let detail130 = app.scrollViews["whatsnew-detail-badgeUniverse"].firstMatch
        XCTAssertTrue(detail130.waitForExistence(timeout: 5))
        XCTAssertTrue(detail130.staticTexts["1.3.0"].firstMatch.waitForExistence(timeout: 5))
        VisualAudit.capture("S06 Historical 1.3.0 feature detail")
        app.buttons["BackButton"].firstMatch.auditTap()
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("whatsnew-history-release-1.3.0", maxSwipes: 8, direction: .down))
        XCTAssertEqual(release130.value as? String, "Expanded")
        if !VisualAudit.isEnabled { addScreenshotAttachment(named: "S10 Expanded release 1.3.0") }
        release130.auditTap()
        XCTAssertEqual(release130.value as? String, "Collapsed")

        XCTAssertTrue(app.scrollToHittableElementIfNeeded("whatsnew-history-release-1.2.0", maxSwipes: 8))
        release120.auditTap()
        VisualAudit.capture("S10 Expanded release 1.2.0")
        let previousFeature = AXID.whatsNewRow("todayDailyBrief")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(previousFeature, maxSwipes: 8))
        app.descendants(matching: .any)[previousFeature].firstMatch.auditTap()
        let detail120 = app.scrollViews["whatsnew-detail-todayDailyBrief"].firstMatch
        XCTAssertTrue(detail120.waitForExistence(timeout: 5))
        XCTAssertTrue(detail120.staticTexts["1.2.0"].firstMatch.waitForExistence(timeout: 5))
        VisualAudit.capture("S06 Historical 1.2.0 feature detail")
        app.buttons["BackButton"].firstMatch.auditTap()
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("whatsnew-history-release-1.2.0", maxSwipes: 8, direction: .down))
        XCTAssertEqual(release120.value as? String, "Expanded")
        release120.auditTap()
        XCTAssertEqual(release120.value as? String, "Collapsed")

        XCTAssertTrue(app.scrollToHittableElementIfNeeded("whatsnew-history-release-1.1.0", maxSwipes: 8))
        release110.auditTap()
        VisualAudit.capture("S10 Expanded release 1.1.0")
        let patchFeature = AXID.whatsNewRow("bodyAgeBeta")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(patchFeature, maxSwipes: 20),
                      "The 1.1.0 group includes a feature covered by the 1.0.1 patch")
        app.descendants(matching: .any)[patchFeature].firstMatch.auditTap()
        let detail110 = app.scrollViews["whatsnew-detail-bodyAgeBeta"].firstMatch
        XCTAssertTrue(detail110.waitForExistence(timeout: 5))
        XCTAssertTrue(detail110.staticTexts["1.1.0"].firstMatch.waitForExistence(timeout: 5),
                      "Historical detail shows the selected release version")
        VisualAudit.capture("S06 Historical feature detail")
        let detailBack = app.buttons["BackButton"].firstMatch
        XCTAssertTrue(detailBack.waitForExistence(timeout: 5))
        detailBack.auditTap()
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("whatsnew-history-release-1.1.0", maxSwipes: 20,
                                                          direction: .down))
        XCTAssertEqual(release110.value as? String, "Expanded",
                       "Returning from detail preserves the expanded group")
        // Both versions contain Red Breath. Check the collapse before selecting that shared row.
        tapHistoryItem(release110, in: history)
        XCTAssertEqual(release110.value as? String, "Collapsed")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("whatsnew-history-release-1.0.0", maxSwipes: 20))
        tapHistoryItem(release100, in: history)
        XCTAssertEqual(release100.value as? String, "Expanded")
        VisualAudit.capture("S10 Expanded release 1.0.0")
        let initialFeature = AXID.whatsNewRow("redBreathTheme")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(initialFeature, maxSwipes: 20),
                      "The initial 1.0.0 release contains its feature list")
        tapHistoryItem(history.buttons[initialFeature].firstMatch, in: history)
        let detail100 = app.scrollViews["whatsnew-detail-redBreathTheme"].firstMatch
        XCTAssertTrue(detail100.waitForExistence(timeout: 5))
        XCTAssertTrue(detail100.staticTexts["1.0.0"].firstMatch.waitForExistence(timeout: 5),
                      "The initial feature detail shows 1.0.0")
        VisualAudit.capture("S06 Historical 1.0.0 feature detail")
        app.buttons["BackButton"].firstMatch.auditTap()
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("whatsnew-history-release-1.0.0", maxSwipes: 20,
                                                          direction: .down))
        XCTAssertEqual(release100.value as? String, "Expanded")
        tapHistoryItem(release100, in: history)
        XCTAssertEqual(release100.value as? String, "Collapsed")
        VisualAudit.capture("S10 Collapsed release 1.0.0")
        // Duo exposes its floating back button outside the navigation bar.
        let historyBack = app.buttons["BackButton"].firstMatch
        XCTAssertTrue(historyBack.waitForExistence(timeout: 5))
        historyBack.auditTap()
        XCTAssertTrue(current.waitForExistence(timeout: 5), "Back returns to the current release")
        XCTAssertTrue(app.descendants(matching: .any)["whatsnew-current-count"].firstMatch.waitForExistence(timeout: 5))
    }

    func testLatestReleaseAnnouncements() throws {
        openSettingsForAudit()
        openManualReleaseFromSettings()
        let current = app.scrollViews[AXID.whatsNewScreen].firstMatch
        XCTAssertTrue(current.staticTexts["1.5.0"].firstMatch.waitForExistence(timeout: 5))
        let count = app.descendants(matching: .any)["whatsnew-current-count"].firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 5))
        XCTAssertEqual(count.label, "8 features")
        VisualAudit.capture("S05 Latest 1.5.0 release count")

        for featureID in ["activityRings", "recoverySleep", "nextSetCoach", "cardioEnvironment",
                          "periodHistoryShare", "workoutSharePreview", "inBodyReview", "nacreTheme"] {
            let rowID = AXID.whatsNewRow(featureID)
            XCTAssertTrue(app.scrollToHittableElementIfNeeded(rowID, maxSwipes: 12)
                          || app.scrollToHittableElementIfNeeded(rowID, maxSwipes: 12, direction: .down),
                          "The latest announcement is reachable: \(featureID)")
        }
    }

    func testPriorReleaseAnnouncements() throws {
        openSettingsForAudit()
        openManualReleaseFromSettings()
        openHistoricalReleaseForAudit("1.2.0")

        let current = app.scrollViews["whatsnew-history-screen"].firstMatch

        for featureID in ["healthTrendChanges", "watchCelebrationNotifications", "summaryCardSharing"] {
            let rowID = AXID.whatsNewRow(featureID)
            XCTAssertTrue(app.scrollToHittableElementIfNeeded(rowID, maxSwipes: 20),
                          "The prior announcement is reachable: \(featureID)")
            VisualAudit.capture("S10 Prior \(featureID)")
            app.descendants(matching: .any)[rowID].firstMatch.auditTap()
            let detail = app.scrollViews["whatsnew-detail-\(featureID)"].firstMatch
            XCTAssertTrue(detail.waitForExistence(timeout: 5))
            XCTAssertTrue(detail.staticTexts["1.2.0"].firstMatch.waitForExistence(timeout: 5))
            let artworkID = AXID.whatsNewArtwork(featureID, style: "hero")
            XCTAssertTrue(app.scrollToHittableElementIfNeeded(artworkID, maxSwipes: 8))
            VisualAudit.capture("S06 Prior \(featureID)")
            app.buttons["BackButton"].firstMatch.auditTap()
            XCTAssertTrue(current.waitForExistence(timeout: 5))
        }
    }

    private func openHistoricalReleaseForAudit(_ version: String) {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("whatsnew-history-link", maxSwipes: 12))
        app.buttons["whatsnew-history-link"].firstMatch.auditTap()
        XCTAssertTrue(app.scrollViews["whatsnew-history-screen"].firstMatch.waitForExistence(timeout: 5))
        let releaseID = "whatsnew-history-release-\(version)"
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(releaseID, maxSwipes: 8))
        app.buttons[releaseID].firstMatch.auditTap()
    }



    func testAutomaticReleaseDoneAtMaximumAccessibilitySize() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "--force-automatic-whatsnew",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        launchApp(with: configuration)
        let release = app.scrollViews[AXID.whatsNewScreen].firstMatch
        XCTAssertTrue(release.waitForExistence(timeout: 8), "Automatic release opens")
        XCTAssertTrue(release.staticTexts["1.5.0"].firstMatch.waitForExistence(timeout: 5))
        let done = app.buttons["whatsnew-close-button"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5) && done.isHittable,
                      "S05 MAX automatic release keeps Done reachable")
        VisualAudit.capture("S05 MAX automatic release and Done")
        done.auditTap()
        XCTAssertTrue(release.waitForNonExistence(timeout: 5), "Done dismisses the automatic release")
    }



    func testManualReleaseListAndDetailAtMaximumAccessibilitySize() throws {
        relaunchAtMaximumTextSize()
        openSettingsForAudit()
        openManualReleaseFromSettings()
        let window = app.windows.firstMatch.frame
        let release = app.scrollViews[AXID.whatsNewScreen].firstMatch
        let version = release.staticTexts["1.5.0"].firstMatch
        XCTAssertTrue(version.waitForExistence(timeout: 5), "S05 MAX shows the catalog version")
        XCTAssertGreaterThan(version.frame.width, 0)
        XCTAssertLessThanOrEqual(version.frame.maxX, window.maxX - 4,
                                 "S05 MAX version stays inside the window")
        VisualAudit.capture("S05 MAX version header")

        let feature = app.descendants(matching: .any)[AXID.whatsNewRow("activityRings")].firstMatch
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.whatsNewRow("activityRings"), maxSwipes: 8),
                      "S05 MAX feature row remains reachable")
        XCTAssertTrue(feature.label.contains("Activity rings and badges"), "S05 MAX keeps the full feature title")
        XCTAssertLessThanOrEqual(feature.frame.maxX, window.maxX - 4)
        addScreenshotAttachment(named: "S05 MAX feature row")
        VisualAudit.capture("S05 MAX feature row")
        feature.auditTap()

        let detail = app.scrollViews["whatsnew-detail-activityRings"].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 5), "S06 MAX feature detail opens")
        let title = detail.staticTexts["Activity rings and badges"].firstMatch
        let summaryText = "See which days you closed all three rings and collect six DUNE badges along the way."
        let summary = detail.staticTexts.matching(NSPredicate(format: "label == %@", summaryText)).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5) && summary.waitForExistence(timeout: 5),
                      "S06 MAX retains its supplied title and summary")
        XCTAssertLessThanOrEqual(title.frame.maxX, window.maxX - 4)
        XCTAssertLessThanOrEqual(summary.frame.maxX, window.maxX - 4)
        XCTAssertTrue(detail.staticTexts["1.5.0"].firstMatch.exists,
                      "S06 MAX retains the supplied version badge")
        VisualAudit.capture("S06 MAX feature header")
        for _ in 0..<4 where !summary.isHittable { detail.swipeUp() }
        XCTAssertTrue(summary.isHittable, "S06 MAX summary remains readable by scrolling")
        addScreenshotAttachment(named: "S06 MAX readable summary")
        VisualAudit.capture("S06 MAX readable summary")
        let back = app.navigationBars["Activity rings and badges"].buttons["BackButton"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5) && back.isHittable,
                      "S06 MAX native Back stays reachable")
        back.auditTap()
        XCTAssertTrue(release.waitForExistence(timeout: 5))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("whatsnew-history-link", maxSwipes: 12, direction: .down))
        let historyLink = app.buttons["whatsnew-history-link"].firstMatch
        XCTAssertLessThanOrEqual(historyLink.frame.maxX, window.maxX)
        historyLink.auditTap()
        let history = app.scrollViews["whatsnew-history-screen"].firstMatch
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        let previous = app.buttons["whatsnew-history-release-1.4.0"].firstMatch
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("whatsnew-history-release-1.4.0", maxSwipes: 8))
        XCTAssertLessThanOrEqual(previous.frame.maxX, window.maxX)
        VisualAudit.capture("S10 MAX history")
        previous.auditTap()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.whatsNewRow("mealNutrition"), maxSwipes: 8),
                      "S10 MAX expanded feature stays reachable")
        VisualAudit.capture("S10 MAX expanded history")
    }

    private func relaunchAtMaximumTextSize() {
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        launchApp(with: configuration)
    }

    private func openSettingsForAudit() {
        navigateToDashboard()
        let settings = app.descendants(matching: .any)[AXID.dashboardToolbarSettings].firstMatch
        if settings.waitForExistence(timeout: 3) && settings.isHittable {
            settings.auditTap()
        } else {
            XCTAssertTrue(app.waitAndTapToolbarAction("Settings"),
                          "Settings should be available through native More")
        }
        XCTAssertTrue(app.navigationBars["Settings"].firstMatch.waitForExistence(timeout: 8),
                      "Settings opens from Today")
    }

    private func openManualReleaseFromSettings(captureFoldedNews: Bool = false) {
        openSettingsCategory(AXID.settingsHubAbout)
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.settingsRowWhatsNew, maxSwipes: 12),
                      "What's New stays reachable in Settings")
        app.descendants(matching: .any)[AXID.settingsRowWhatsNew].firstMatch.auditTap()
        let hub = app.descendants(matching: .any)[AXID.notificationHubScreen].firstMatch
        XCTAssertTrue(hub.waitForExistence(timeout: 5), "Settings opens the notification hub")
        let filter = app.segmentedControls[AXID.notificationsFilter].firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 5))
        let news = filter.buttons.element(boundBy: 2)
        XCTAssertTrue(news.waitForExistence(timeout: 5) && news.isSelected,
                      "Settings opens the News filter")
        let release = app.buttons[AXID.notificationsNewsRelease].firstMatch
        XCTAssertTrue(release.waitForExistence(timeout: 5), "Current release is available")
        XCTAssertTrue(release.label.contains("1.5.0") || app.staticTexts["1.5.0"].firstMatch.exists)
        VisualAudit.capture(captureFoldedNews ? "FOLD:closed T11 current release in News" : "T11 current release in News")
        release.auditTap()
        XCTAssertTrue(app.scrollViews[AXID.whatsNewScreen].firstMatch.waitForExistence(timeout: 5),
                      "Manual release opens from News")
    }
}
