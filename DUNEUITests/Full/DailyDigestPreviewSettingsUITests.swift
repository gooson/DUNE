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
        let expectedValue = isOn ? "1" : "0"
        XCTAssertNotEqual(control.value as? String, expectedValue)

        // SwiftUI exposes both the full row and the trailing native switch in AX.
        // The row center is the text label and does not activate the switch.
        let nativeSwitch = control.switches.firstMatch
        if nativeSwitch.exists && nativeSwitch.isHittable {
            nativeSwitch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).auditTap()
        } else {
            // The Duo's inset form can expose only the full row accessibility element.
            let viewport = app.windows.firstMatch.frame
            let isDuo = (viewport.width == 466 && viewport.height == 678)
                || (viewport.width > 900 && viewport.height < 700)
            let inset: CGFloat = isDuo ? 118 : control.frame.width * 0.1
            control.coordinate(withNormalizedOffset: CGVector(dx: 1 - inset / control.frame.width, dy: 0.5)).auditTap()
        }
        let changed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", expectedValue), object: control
        )
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 5), .completed,
                       "The setting should respond to the native switch tap")
        XCTAssertEqual(control.value as? String, expectedValue)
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
