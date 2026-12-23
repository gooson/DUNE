@preconcurrency import XCTest

@MainActor
final class DailyDigestPreviewSettingsUITests: UITestBaseCase {
    private let digestID = "settings-row-daily-digest"
    private let valuesID = "settings-row-daily-digest-values"
    private let otherAlertsID = "settings-link-otherAlerts"

    override var additionalLaunchArguments: [String] {
        ["-AppleLanguages", "(en)", "-AppleLocale", "en_US",
         "--ui-disable-animations", "-morningBriefingDisabled", "YES"]
    }

    func testDailyDigestPreviewValuesPersistAndDisableWithDigest() throws {
        navigateToSettings()
        openSettingsCategory(AXID.settingsHubAlerts)
        openSettingsCategory(otherAlertsID)

        let digest = app.switches[digestID].firstMatch
        let values = app.switches[valuesID].firstMatch
        XCTAssertTrue(digest.waitForExistence(timeout: 8))
        XCTAssertTrue(values.waitForExistence(timeout: 8))
        let initialDigest = try XCTUnwrap(digest.value as? String)
        XCTAssertTrue(["0", "1"].contains(initialDigest))
        XCTAssertEqual(values.value as? String, "0", "Preview values must be private by default")

        if initialDigest == "0" {
            changeSwitch(digestID, to: true)
        }
        XCTAssertTrue(values.isEnabled, "Preview settings should be available when Daily Digest is on")
        capture("S01-daily-digest-preview-default-off")

        changeSwitch(valuesID, to: true)
        XCTAssertEqual(digest.value as? String, "1")
        reopenOtherAlerts()
        XCTAssertEqual(values.value as? String, "1", "Enabled preview values must survive settings re-entry")
        XCTAssertTrue(values.isEnabled)
        capture("S01-daily-digest-preview-on-persisted")

        changeSwitch(valuesID, to: false)
        reopenOtherAlerts()
        XCTAssertEqual(values.value as? String, "0", "Disabled preview values must survive settings re-entry")
        XCTAssertEqual(digest.value as? String, "1")
        capture("S01-daily-digest-preview-off-persisted")

        changeSwitch(digestID, to: false)
        reopenOtherAlerts()
        XCTAssertEqual(digest.value as? String, "0")
        XCTAssertFalse(values.isEnabled, "Daily Digest off must disable its values control")
        XCTAssertEqual(values.value as? String, "0")
        capture("S01-daily-digest-preview-disabled")

        if initialDigest == "1" {
            changeSwitch(digestID, to: true)
        }
        reopenOtherAlerts()
        XCTAssertEqual(digest.value as? String, initialDigest, "Restore the original Daily Digest setting")
        XCTAssertEqual(values.value as? String, "0")
        XCTAssertEqual(values.isEnabled, initialDigest == "1")
    }

    private func changeSwitch(_ identifier: String, to isOn: Bool) {
        let control = app.switches[identifier].firstMatch
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(identifier))
        XCTAssertTrue(control.waitForExistence(timeout: 5) && control.isEnabled)
        XCTAssertTrue(app.setSwitch(identifier, to: isOn), "The setting should respond to the switch tap")
        XCTAssertEqual(control.value as? String, isOn ? "1" : "0")
    }

    private func reopenOtherAlerts() {
        let back = settingsBackButton
        XCTAssertTrue(back.waitForExistence(timeout: 5) && back.isHittable)
        back.auditTap()
        XCTAssertTrue(app.descendants(matching: .any)[otherAlertsID].firstMatch.waitForExistence(timeout: 5),
                      "Back should return to Notifications & Briefing")
        openSettingsCategory(otherAlertsID)
        XCTAssertTrue(app.switches[valuesID].firstMatch.waitForExistence(timeout: 8))
    }

    private func capture(_ name: String) {
        addScreenshotAttachment(named: name)
        VisualAudit.capture(name)
    }
}
