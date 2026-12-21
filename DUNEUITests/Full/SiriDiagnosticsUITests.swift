@preconcurrency import XCTest

@MainActor
final class SiriDiagnosticsUITests: SeededUITestBaseCase {
    override var additionalLaunchArguments: [String] {
        ["--uitesting-siri-diagnostics", "--ui-disable-animations",
         "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    func testOrdinaryDebugLaunchShowsDiagnostics() {
        var configuration = launchConfiguration
        configuration.additionalArguments.removeAll { $0 == "--uitesting-siri-diagnostics" }
        launchApp(with: configuration)
        navigateToSettings()
        XCTAssertTrue(app.descendants(matching: .any)["settings-hub-home"].firstMatch.waitForExistence(timeout: 8))
        let entry = element("settings-hub-diagnostics")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("settings-hub-diagnostics", maxSwipes: 8))
        XCTAssertTrue(entry.exists, "A Debug build must expose diagnostics without a fixture launch argument")
        addScreenshotAttachment(named: "S01 development diagnostics entry")
        entry.auditTap()
        XCTAssertTrue(element("diagnostics-target").waitForExistence(timeout: 8))
        XCTAssertTrue(element("diagnostics-status").exists)
    }

    func testFixtureOpensDiagnosticsAndCapturesSettingsAndDetail() {
        navigateToSettings()
        let entry = element("settings-hub-diagnostics")
        XCTAssertTrue(entry.waitForExistence(timeout: 8))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("settings-hub-diagnostics", maxSwipes: 8))
        addScreenshotAttachment(named: "S01 diagnostics entry")
        VisualAudit.capture("S01 diagnostics entry")
        entry.auditTap()

        XCTAssertTrue(element("diagnostics-target").waitForExistence(timeout: 8))
        XCTAssertTrue(element("diagnostics-status").exists)
        addScreenshotAttachment(named: "S01 diagnostics top")
        VisualAudit.capture("S01 diagnostics top")
        for identifier in ["diagnostics-level", "diagnostics-sound", "diagnostics-delay",
                           "diagnostics-foreground", "diagnostics-schedule"] {
            XCTAssertTrue(app.scrollToHittableElementIfNeeded(identifier, maxSwipes: 10),
                          "Missing or offscreen \(identifier)")
        }
        addScreenshotAttachment(named: "S01 diagnostics configuration")
        VisualAudit.capture("S01 diagnostics configuration")

        XCTAssertTrue(app.scrollToHittableElementIfNeeded("diagnostics-receipt", maxSwipes: 10))
        XCTAssertTrue(element("diagnostics-receipt").exists)
        addScreenshotAttachment(named: "S01 diagnostics receipt and observations")
        VisualAudit.capture("S01 diagnostics receipt and observations")
    }

    func testFixtureControlsAndResultFlow() {
        navigateToSettings()
        openSettingsCategory("settings-hub-diagnostics")

        XCTAssertTrue(element("diagnostics-target").waitForExistence(timeout: 8))
        XCTAssertTrue(element("diagnostics-status").exists)
        choosePicker("diagnostics-level", option: "Time Sensitive")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("diagnostics-sound", maxSwipes: 8))
        let sound = element("diagnostics-sound")
        guard let originalSound = sound.value as? String else {
            return XCTFail("The sound switch must expose its current value")
        }
        // The AX Switch frame spans the Form row; tap the visible thumb at its trailing edge.
        let viewport = app.windows.firstMatch.frame
        let isDuo = (viewport.width == 466 && viewport.height == 678) ||
            (viewport.width > 900 && viewport.height < 700)
        let inset: CGFloat = isDuo ? 118 : sound.frame.width * 0.1
        sound.coordinate(withNormalizedOffset: CGVector(dx: 1 - inset / sound.frame.width, dy: 0.5)).tap()
        let changed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value != %@", originalSound), object: sound
        )
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 3), .completed,
                       "The visible sound switch must change value")
        choosePicker("diagnostics-delay", option: "20 seconds")
        choosePicker("diagnostics-foreground", option: "Sound only")

        // The simulator fixture must resolve scheduling locally without a system
        // permission prompt or a real notification, so this remains deterministic.
        let schedule = element("diagnostics-schedule")
        XCTAssertTrue(schedule.isEnabled)
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("diagnostics-schedule", maxSwipes: 8))
        schedule.auditTap()
        XCTAssertTrue(element("diagnostics-cancel").waitForExistence(timeout: 8),
                      "The fixture must acknowledge a scheduled request without posting an alert")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("diagnostics-receipt", maxSwipes: 8))
        let receipt = element("diagnostics-receipt")
        XCTAssertTrue(receipt.exists)
        XCTAssertTrue(receipt.label.contains("Time Sensitive") || app.staticTexts["Time Sensitive"].exists)
        XCTAssertTrue(receipt.label.contains("Sound off") || app.staticTexts["Sound off"].exists)
        XCTAssertTrue(receipt.label.contains("Sound only") || app.staticTexts["Sound only"].exists)
        for (identifier, answer) in [
            ("diagnostics-result-speech", "Yes"),
            ("diagnostics-result-visual", "No"),
            ("diagnostics-result-list", "No"),
            ("diagnostics-result-haptic", "No"),
            ("diagnostics-result-chime", "No")
        ] {
            chooseSegment(identifier, option: answer)
        }
        for identifier in ["diagnostics-save", "diagnostics-copy", "diagnostics-clear"] {
            XCTAssertTrue(app.scrollToHittableElementIfNeeded(identifier, maxSwipes: 10), "Missing \(identifier)")
            XCTAssertTrue(element(identifier).exists)
        }
        addScreenshotAttachment(named: "S01 diagnostics fixture result")
        VisualAudit.capture("S01 diagnostics fixture result")
        let savedCount = savedTestCount()
        let save = element("diagnostics-save")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("diagnostics-save", maxSwipes: 8, direction: .down))
        save.auditTap()
        XCTAssertEqual(savedTestCount(), min(savedCount + 1, 20))
    }

    func testFixtureWatchTargetCanBeSelectedAndPendingTestCancelled() {
        navigateToSettings()
        openSettingsCategory("settings-hub-diagnostics")
        let watch = app.buttons["Apple Watch"].firstMatch
        XCTAssertTrue(watch.waitForExistence(timeout: 5))
        watch.auditTap()
        choosePicker("diagnostics-delay", option: "20 seconds")
        let schedule = element("diagnostics-schedule")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("diagnostics-schedule", maxSwipes: 8))
        XCTAssertTrue(schedule.isEnabled, "The fixture must allow the Watch route without a paired device")
        schedule.auditTap()
        let cancel = element("diagnostics-cancel")
        XCTAssertTrue(cancel.waitForExistence(timeout: 8))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("diagnostics-cancel", maxSwipes: 8))
        cancel.auditTap()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 8))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("diagnostics-receipt", maxSwipes: 8))
        let receipt = element("diagnostics-receipt")
        XCTAssertTrue(receipt.label.contains("Test cancelled") || app.staticTexts["Test cancelled"].exists)
    }

    func testKoreanDiagnosticsCapture() {
        var configuration = launchConfiguration
        configuration.additionalArguments = ["--uitesting-siri-diagnostics", "--ui-disable-animations",
                                             "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        launchApp(with: configuration)
        navigateToSettings()
        let entry = element("settings-hub-diagnostics")
        let wide = app.windows.firstMatch.frame.width >= 700
        if wide {
            let home = app.descendants(matching: .any)["settings-hub-home"].firstMatch
            XCTAssertTrue(app.revealFullyVisible("settings-hub-diagnostics", in: home))
        } else {
            XCTAssertTrue(entry.waitForExistence(timeout: 8))
            XCTAssertTrue(app.scrollToHittableElementIfNeeded("settings-hub-diagnostics", maxSwipes: 8))
        }
        addScreenshotAttachment(named: "S01 Korean diagnostics entry")
        VisualAudit.capture("S01 Korean diagnostics entry")
        entry.auditTap()

        XCTAssertTrue(element("diagnostics-target").waitForExistence(timeout: 8))
        XCTAssertTrue(element("diagnostics-status").exists)
        addScreenshotAttachment(named: "S01 Korean diagnostics top")
        VisualAudit.capture("S01 Korean diagnostics top")

        XCTAssertTrue(revealCaptureControl("diagnostics-schedule", wide: wide))
        addScreenshotAttachment(named: "S01 Korean diagnostics options")
        VisualAudit.capture("S01 Korean diagnostics options")
        element("diagnostics-schedule").auditTap()
        // A short viewport may not materialize the receipt until its Form scrolls.
        XCTAssertTrue(revealCaptureControl("diagnostics-receipt", wide: wide))
        XCTAssertTrue(revealCaptureControl("diagnostics-result-speech", wide: wide))
        XCTAssertTrue(revealCaptureControl("diagnostics-result-chime", wide: wide))
        addScreenshotAttachment(named: "S01 Korean diagnostics receipt and observations")
        VisualAudit.capture("S01 Korean diagnostics receipt and observations")
    }

    private func revealCaptureControl(_ identifier: String, wide: Bool) -> Bool {
        if wide {
            // In a split Settings hub, scroll the diagnostics Form, not its sidebar.
            let form = app.collectionViews.firstMatch
            return app.revealFullyVisible(identifier, in: form)
        }
        return app.scrollToHittableElementIfNeeded(identifier, maxSwipes: 10)
    }

    private func choosePicker(_ identifier: String, option: String) {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(identifier, maxSwipes: 8))
        element(identifier).auditTap()
        let choice = app.buttons[option].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 5), "Missing \(option) in \(identifier)")
        choice.auditTap()
    }

    private func chooseSegment(_ identifier: String, option: String) {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(identifier, maxSwipes: 8))
        let segment = element(identifier).buttons[option].firstMatch
        XCTAssertTrue(segment.waitForExistence(timeout: 5), "Missing \(option) in \(identifier)")
        segment.auditTap()
        XCTAssertTrue(segment.isSelected)
    }

    private func savedTestCount() -> Int {
        let saved = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Saved tests:")).firstMatch
        for _ in 0..<6 where !saved.exists || !saved.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        return Int(saved.label.dropFirst("Saved tests: ".count)) ?? -1
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }
}
