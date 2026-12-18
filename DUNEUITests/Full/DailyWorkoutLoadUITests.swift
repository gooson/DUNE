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
        case let test where test.contains("testAboveSuggestedRange"):
            "above"
        case let test where test.contains("testBelowSuggestedRange"):
            "below"
        default:
            "ready"
        }
        let maximumText = name.contains("testMaximumAccessibility")
        let koreanDark = name.contains("KoreanDark")
        let korean = maximumText || koreanDark
        let defaults = ["-AppleLanguages", korean ? "(ko)" : "(en)",
                        "-AppleLocale", korean ? "ko_KR" : "en_US",
                        "-morningBriefingDisabled", "YES", "--ui-disable-animations",
                        "--uitest-daily-workout-load", fixture]
        if maximumText {
            return defaults + ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
                               "--ui-test-theme", "crimsonWake", "--ui-test-style", "dark"]
        }
        if koreanDark {
            return defaults + ["--ui-test-theme", "desertWarm", "--ui-test-style", "dark"]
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

    private func assertDirectLinksReachable() {
        for id in [ID.evidenceLink, ID.contributionsLink] {
            XCTAssertTrue(app.scrollToHittableElementIfNeeded(id, maxSwipes: 8),
                          "\(id) must be reachable from the summary")
            let link = app.buttons[id].firstMatch
            XCTAssertTrue(link.exists && link.isHittable,
                          "\(id) must expose a direct accessible button")
        }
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
        assertDirectLinksReachable()
        let evidence = app.buttons[ID.evidenceLink].firstMatch
        let contributions = app.buttons[ID.contributionsLink].firstMatch
        // A side rail can leave a narrow card in a wide window (Duo folded).
        // Validate the actual adaptive layout and independent hit areas.
        if abs(contributions.frame.midY - evidence.frame.midY) < 2 {
            XCTAssertLessThan(contributions.frame.minX, app.frame.maxX)
            XCTAssertGreaterThanOrEqual(contributions.frame.minX, evidence.frame.maxX - 1,
                                        "Horizontal links must not overlap")
        } else {
            XCTAssertEqual(contributions.frame.minX, evidence.frame.minX, accuracy: 1)
            XCTAssertGreaterThanOrEqual(contributions.frame.minY, evidence.frame.maxY - 1,
                                        "Narrow content must stack the links without overlap")
        }
        XCTAssertGreaterThanOrEqual(evidence.frame.height, 44)
        XCTAssertGreaterThanOrEqual(contributions.frame.height, 44)
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(ID.card, maxSwipes: 8))
        XCTAssertTrue(element(ID.value).isHittable)
        XCTAssertTrue(element(ID.status).isHittable)
        XCTAssertTrue(evidence.isHittable && contributions.isHittable,
                      "The complete summary and both direct links must fit in the A01 capture")
        capture("A01 Today workout load complete summary and direct links")

        open(ID.evidenceLink, expecting: ID.evidenceTitle)
        XCTAssertTrue(element(ID.baseline).waitForExistence(timeout: 5),
                      "Evidence must explain the historical baseline")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(ID.baseline, maxSwipes: 6))
        capture("A22 Today workout load range evidence")

        goBack(from: ID.evidenceTitle)
        open(ID.contributionsLink, expecting: ID.contributionsTitle)
        XCTAssertTrue(element(ID.contribution("walk")).waitForExistence(timeout: 5))
        XCTAssertTrue(element(ID.contribution("stairs")).waitForExistence(timeout: 5))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(ID.contribution("stairs"), maxSwipes: 6))
        XCTAssertTrue(element(ID.contribution("walk")).label.contains("18 load points"))
        XCTAssertTrue(element(ID.contribution("stairs")).label.contains("24 load points"))
        capture("A23 Today workout load contributions")
        goBack(from: ID.contributionsTitle)
    }

    func testMaximumAccessibilityKeepsEvidenceAndContributionsReachable() {
        showSummary()
        let activityScroll = app.scrollViews["activity-root-scroll"].firstMatch
        XCTAssertTrue(app.revealFullyVisible(ID.value, in: activityScroll))
        capture("A01 Workout load maximum text summary")
        assertDirectLinksReachable()
        let evidence = app.buttons[ID.evidenceLink].firstMatch
        let contributions = app.buttons[ID.contributionsLink].firstMatch
        XCTAssertGreaterThanOrEqual(contributions.frame.minY, evidence.frame.maxY - 1,
                                    "Maximum text must place the two direct links vertically")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(ID.contributionsLink, maxSwipes: 8))
        XCTAssertTrue(evidence.isHittable && contributions.isHittable,
                      "Both stacked links must appear in the maximum text capture")
        capture("A01 Workout load maximum text stacked links")
        open(ID.evidenceLink, expecting: ID.evidenceTitle)
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(ID.baseline, maxSwipes: 10))
        capture("A22 Workout load maximum accessibility")
        goBack(from: ID.evidenceTitle)
        open(ID.contributionsLink, expecting: ID.contributionsTitle)
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(ID.contribution("stairs"), maxSwipes: 10))
        capture("A23 Workout contributions maximum accessibility")
        goBack(from: ID.contributionsTitle)
    }

    func testAboveSuggestedRangeShowsUpperLimitDifference() {
        showSummary()
        XCTAssertEqual(element(ID.value).label, "60")
        XCTAssertEqual(element(ID.range).label, "40.6–42.8")
        let status = element(ID.status).label
        XCTAssertTrue(status.contains("17.2 points above the suggested upper limit"),
                      "Two zone 5 workouts total 60, which exceeds the 42.8 upper limit by 17.2: \(status)")
        capture("A01 Workout load above suggested range")
    }

    func testBelowSuggestedRangeShowsLowerLimitDifference() {
        showSummary()
        XCTAssertEqual(element(ID.value).label, "12")
        XCTAssertEqual(element(ID.range).label, "40.6–42.8")
        let status = element(ID.status).label
        XCTAssertTrue(status.contains("28.6 points below the suggested lower limit"),
                      "Two zone 1 workouts total 12, which is below the 40.6 lower limit by 28.6: \(status)")
        capture("A01 Workout load below suggested range")
    }

    func testAboveSuggestedRangeKoreanDark() {
        showSummary()
        XCTAssertEqual(element(ID.value).label, "60")
        XCTAssertEqual(element(ID.range).label, "40.6–42.8")
        XCTAssertEqual(element(ID.status).label, "권장 상한보다 17.2점 높아요")
        assertDirectLinksReachable()
        let evidence = app.buttons[ID.evidenceLink].firstMatch
        let contributions = app.buttons[ID.contributionsLink].firstMatch
        XCTAssertEqual(evidence.label, "권장 범위 근거")
        XCTAssertEqual(contributions.label, "운동별 기여")
        XCTAssertLessThan(abs(contributions.frame.midY - evidence.frame.midY), 2)
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(ID.card, maxSwipes: 8))
        XCTAssertTrue(element(ID.value).isHittable)
        XCTAssertTrue(evidence.isHittable && contributions.isHittable)
        capture("A01 Workout load Korean dark above range")
    }

    func testShortHistoryExplainsMissingBaseline() {
        showSummary()
        XCTAssertEqual(element(ID.range).label, "Suggested range pending")
        assertDirectLinksReachable()
        capture("A01 Workout load waiting for range")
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
        assertDirectLinksReachable()
        capture("A01 Workout load missing intensity")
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
