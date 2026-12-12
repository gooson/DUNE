@preconcurrency import XCTest

/// Opt-in synthetic fixtures exercise Activity's workout-load summary and its native detail routes.
@MainActor
final class DailyWorkoutLoadUITests: SeededUITestBaseCase {
    override var initialTabSelectionArgument: String? { "train" }

    override var additionalLaunchArguments: [String] {
        let fixture = switch name {
        case let test where test.contains("testShortHistory"):
            "short"
        case let test where test.contains("testMissingHeartRate"):
            "nohr"
        case let test where test.contains("testObservedEmpty"):
            "zero"
        case let test where test.contains("testPartialCoverage"):
            "partial"
        case let test where test.contains("testFailedQuery"):
            "failed"
        default:
            "ready"
        }
        let maximumText = name.contains("testMaximumAccessibility")
        let defaults = ["-AppleLanguages", maximumText ? "(ko)" : "(en)",
                        "-AppleLocale", maximumText ? "ko_KR" : "en_US",
                        "-morningBriefingDisabled", "YES", "--ui-disable-animations",
                        "--uitest-daily-workout-load", fixture]
        if maximumText {
            return defaults + ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
                               "--ui-test-theme", "crimsonWake", "--ui-test-style", "dark"]
        }
        return defaults
    }

    private enum ID {
        static let card = "activity-workout-load-card"
        static let value = "activity-workout-load-value"
        static let status = "activity-workout-load-status"
        static let range = "activity-workout-load-range"
        static let evidenceLink = "activity-workout-load-evidence-link"
        static let evidenceContributionsLink = "activity-workout-load-evidence-contributions-link"
        static let contributionsLink = "activity-workout-load-contributions-link"
        static let evidenceTitle = "activity-workout-load-evidence-title"
        static let contributionsTitle = "activity-workout-load-contributions-title"
        static let baseline = "activity-workout-load-baseline"
        static func contribution(_ id: String) -> String { "activity-workout-load-contribution-\(id)" }
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func showSummary() {
        navigateToActivity()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(ID.card, maxSwipes: 10),
                      "Workout load must be reachable below readiness")
        XCTAssertTrue(element(ID.value).waitForExistence(timeout: 10))
        XCTAssertTrue(element(ID.status).waitForExistence(timeout: 10))
        XCTAssertFalse(element(ID.value).label.isEmpty)
        XCTAssertFalse(element(ID.status).label.isEmpty)
        let activityScroll = app.scrollViews["activity-root-scroll"].firstMatch
        XCTAssertTrue(app.revealFullyVisible(ID.status, in: activityScroll),
                      "Workout load status must clear the tab bar")
    }

    private func open(_ linkID: String, expecting titleID: String) {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(linkID, maxSwipes: 8),
                      "\(linkID) must be reachable")
        let link = app.buttons[linkID].firstMatch
        XCTAssertTrue(link.exists && link.isHittable, "\(linkID) must be an accessible button")
        link.tap()
        XCTAssertTrue(element(titleID).waitForExistence(timeout: 10),
                      "Native detail must expose \(titleID)")
    }

    private func goBack(from titleID: String, to destinationID: String = ID.card) {
        let railBack = app.buttons["BackButton"].firstMatch
        let navigationBack = app.navigationBars.buttons.firstMatch
        let back = railBack.exists && railBack.isHittable ? railBack : navigationBack
        XCTAssertTrue(back.waitForExistence(timeout: 5) && back.isHittable,
                      "Native Back must remain available on \(titleID)")
        back.tap()
        XCTAssertTrue(element(titleID).waitForNonExistence(timeout: 5))
        XCTAssertTrue(element(destinationID).waitForExistence(timeout: 8),
                      "Back must return to the previous Activity screen")
    }

    private func capture(_ name: String) {
        VisualAudit.capture(name)
        addScreenshotAttachment(named: name)
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = name + " hierarchy"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
    }

    func testReadySummaryEvidenceAndContributions() {
        showSummary()
        XCTAssertTrue(element(ID.range).waitForExistence(timeout: 5),
                      "A calibrated fixture must expose its comparison range")
        XCTAssertEqual(element(ID.value).label, "42")
        XCTAssertEqual(element(ID.range).label, "40.6–42.8")
        XCTAssertEqual(element(ID.status).label, "In the suggested range")
        capture("A01 Today workout load ready summary")

        open(ID.evidenceLink, expecting: ID.evidenceTitle)
        XCTAssertTrue(element(ID.baseline).waitForExistence(timeout: 5),
                      "Evidence must explain the historical baseline")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(ID.baseline, maxSwipes: 6))
        capture("A22 Today workout load range evidence")

        open(ID.evidenceContributionsLink, expecting: ID.contributionsTitle)
        XCTAssertTrue(element(ID.contribution("walk")).waitForExistence(timeout: 5))
        XCTAssertTrue(element(ID.contribution("stairs")).waitForExistence(timeout: 5))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(ID.contribution("stairs"), maxSwipes: 6))
        XCTAssertTrue(element(ID.contribution("walk")).label.contains("18 load points"))
        XCTAssertTrue(element(ID.contribution("stairs")).label.contains("24 load points"))
        capture("A23 Today workout load contributions")
        goBack(from: ID.contributionsTitle, to: ID.evidenceTitle)
        goBack(from: ID.evidenceTitle)
    }

    func testMaximumAccessibilityKeepsEvidenceAndContributionsReachable() {
        showSummary()
        open(ID.evidenceLink, expecting: ID.evidenceTitle)
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(ID.baseline, maxSwipes: 10))
        capture("A22 Workout load maximum accessibility")
        goBack(from: ID.evidenceTitle)
        open(ID.contributionsLink, expecting: ID.contributionsTitle)
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(ID.contribution("stairs"), maxSwipes: 10))
        capture("A23 Workout contributions maximum accessibility")
    }

    func testShortHistoryExplainsMissingBaseline() {
        showSummary()
        XCTAssertEqual(element(ID.range).label, "Suggested range pending")
        open(ID.evidenceLink, expecting: ID.evidenceTitle)
        let baseline = element(ID.baseline)
        XCTAssertTrue(baseline.waitForExistence(timeout: 5),
                      "Short history must explain progress toward the seven-day minimum")
        XCTAssertTrue(baseline.label.contains("More workout days needed"))
        capture("A22 Workout load waiting for baseline")
    }

    func testMissingHeartRateDisclosesUnavailableContributions() {
        showSummary()
        XCTAssertEqual(element(ID.status).label, "Intensity data is missing")
        open(ID.contributionsLink, expecting: ID.contributionsTitle)
        XCTAssertTrue(element(ID.contribution("walk")).waitForExistence(timeout: 5),
                      "A workout without heart rate must remain visible in the breakdown")
        XCTAssertTrue(element(ID.contribution("stairs")).waitForExistence(timeout: 5))
        capture("A23 Workout load missing heart rate")
    }

    func testObservedEmptyShowsZero() {
        showSummary()
        XCTAssertEqual(element(ID.value).label, "0",
                      "Observed empty workout visibility may display zero")
        XCTAssertEqual(element(ID.status).label, "No workouts recorded today")
        capture("A01 Workout load observed zero")
    }

    func testPartialCoverageKeepsKnownWorkout() {
        showSummary()
        XCTAssertEqual(element(ID.status).label, "Some workout load is missing")
        capture("A01 Workout load partial")
        open(ID.contributionsLink, expecting: ID.contributionsTitle)
        XCTAssertTrue(element(ID.contribution("walk")).waitForExistence(timeout: 5),
                      "The known workout must remain visible in a partial sum")
        XCTAssertTrue(element(ID.contribution("stairs")).waitForExistence(timeout: 5),
                      "The workout missing a contribution must be disclosed")
    }

    func testFailedQueryDoesNotClaimObservedZero() {
        showSummary()
        XCTAssertEqual(element(ID.status).label, "Couldn't load workout records")
        XCTAssertEqual(element(ID.value).label, "—",
                       "A failed HealthKit query cannot claim an observed zero")
        capture("A01 Workout load query error")
        open(ID.evidenceLink, expecting: ID.evidenceTitle)
    }
}
