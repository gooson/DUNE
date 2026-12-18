@preconcurrency import XCTest

/// Opt-in synthetic fixtures exercise Activity's workout-load card and one native detail route.
@MainActor
final class DailyWorkoutLoadUITests: SeededUITestBaseCase {
    override var initialTabSelectionArgument: String? { "train" }

    override var additionalLaunchArguments: [String] {
        let fixture = switch name {
        case let test where test.contains("testShortHistory"): "short"
        case let test where test.contains("testMissingHeartRate"): "nohr"
        case let test where test.contains("testObservedEmpty"): "zero"
        case let test where test.contains("testPartialCoverage"): "partial"
        case let test where test.contains("testFailedQuery"): "failed"
        case let test where test.contains("testAboveSuggestedRange"): "above"
        case let test where test.contains("testBelowSuggestedRange"): "below"
        default: "ready"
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
        static let detailTitle = "activity-workout-load-detail-title"
        static let detailScroll = "activity-workout-load-detail-scroll"
        static let evidenceTitle = "activity-workout-load-evidence-title"
        static let contributionsTitle = "activity-workout-load-contributions-title"
        static let baseline = "activity-workout-load-baseline"
        static func contribution(_ id: String) -> String { "activity-workout-load-contribution-\(id)" }
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    @discardableResult
    private func showSummary() -> XCUIElement {
        navigateToActivity()
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(ID.card, maxSwipes: 10),
                      "Workout load card must be reachable below readiness")
        let card = app.buttons[ID.card].firstMatch
        XCTAssertTrue(card.exists && card.isHittable, "The whole card must be one accessible button")
        let scroll = app.scrollViews["activity-root-scroll"].firstMatch
        XCTAssertTrue(app.revealFullyVisible(ID.card, in: scroll),
                      "The card including the gauge labels must clear the floating tab bar")
        XCTAssertFalse(card.label.isEmpty, "The card must describe its summary to VoiceOver")
        XCTAssertTrue(card.label.localizedCaseInsensitiveContains("workout load") || card.label.contains("오늘 운동량"),
                      "The combined card label must include its title: \(card.label)")
        return card
    }

    private func assertCardContains(_ fragments: String...) {
        let label = showSummary().label
        for fragment in fragments {
            XCTAssertTrue(label.contains(fragment), "Card summary must include '\(fragment)': \(label)")
        }
    }

    @discardableResult
    private func openDetail() -> XCUIElement {
        let existingCard = app.buttons[ID.card].firstMatch
        let card = existingCard.exists && existingCard.isHittable ? existingCard : showSummary()
        card.tap()
        XCTAssertTrue(element(ID.detailTitle).waitForExistence(timeout: 10),
                      "Card tap must open the single workout-load detail")
        let scroll = app.scrollViews[ID.detailScroll].firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 5),
                      "Both explanation sections must live in one detail scroll")
        return scroll
    }

    private func reveal(_ id: String, in scroll: XCUIElement, maxSwipes: Int = 10) {
        XCTAssertTrue(element(id).waitForExistence(timeout: 5), "Missing detail element \(id)")
        for _ in 0..<maxSwipes where !element(id).isHittable { scroll.swipeUp() }
        for _ in 0..<maxSwipes where !element(id).isHittable { scroll.swipeDown() }
        XCTAssertTrue(element(id).isHittable, "\(id) must be reachable in the detail scroll")
    }

    private func goBack() {
        let railBack = app.buttons["BackButton"].firstMatch
        let navigationBack = app.navigationBars.buttons.firstMatch
        let back = railBack.exists && railBack.isHittable ? railBack : navigationBack
        XCTAssertTrue(back.waitForExistence(timeout: 5) && back.isHittable)
        back.tap()
        XCTAssertTrue(element(ID.detailTitle).waitForNonExistence(timeout: 5))
        XCTAssertTrue(element(ID.card).waitForExistence(timeout: 8))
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
        assertCardContains("42", "40.6–42.8", "In the suggested range")
        capture("A01 Today workout load whole card")
        let scroll = openDetail()
        reveal(ID.contributionsTitle, in: scroll)
        XCTAssertTrue(element(ID.contribution("walk")).waitForExistence(timeout: 5))
        XCTAssertTrue(element(ID.contribution("stairs")).waitForExistence(timeout: 5))
        reveal(ID.contribution("stairs"), in: scroll)
        XCTAssertTrue(element(ID.contribution("walk")).label.contains("18 load points"))
        XCTAssertTrue(element(ID.contribution("stairs")).label.contains("24 load points"))
        capture("A23 Today workout load contributions checkpoint")
        reveal(ID.evidenceTitle, in: scroll)
        XCTAssertTrue(app.revealFullyVisible(ID.baseline, in: scroll),
                      "The personal baseline must be fully visible in the detail scroll")
        XCTAssertTrue(app.revealFullyVisible("Sleep used for readiness", in: scroll),
                      "The last readiness input must be visible before the evidence capture")
        capture("A22 Today workout load evidence checkpoint")
        goBack()
    }

    func testMaximumAccessibilityKeepsBothSectionsReachable() {
        assertCardContains("42", "40.6–42.8")
        capture("A01 Workout load Korean maximum text whole card")
        let scroll = openDetail()
        reveal(ID.contributionsTitle, in: scroll, maxSwipes: 18)
        reveal(ID.contribution("stairs"), in: scroll, maxSwipes: 18)
        capture("A23 Workout load Korean maximum text contributions")
        reveal(ID.evidenceTitle, in: scroll, maxSwipes: 18)
        reveal(ID.baseline, in: scroll, maxSwipes: 18)
        capture("A22 Workout load Korean maximum text evidence")
        goBack()
    }

    func testAboveSuggestedRangeShowsUpperLimitDifference() {
        assertCardContains("60", "40.6–42.8", "17.2 points above the suggested upper limit")
        capture("A01 Workout load above suggested range")
        let scroll = openDetail()
        reveal(ID.contributionsTitle, in: scroll)
        reveal(ID.evidenceTitle, in: scroll)
    }

    func testBelowSuggestedRangeShowsLowerLimitDifference() {
        assertCardContains("12", "40.6–42.8", "28.6 points below the suggested lower limit")
        capture("A01 Workout load below suggested range")
        let scroll = openDetail()
        reveal(ID.contributionsTitle, in: scroll)
        reveal(ID.evidenceTitle, in: scroll)
    }

    func testAboveSuggestedRangeKoreanDark() {
        assertCardContains("60", "40.6–42.8", "권장 상한보다 17.2점 높아요")
        capture("A01 Workout load Korean dark above range")
        let scroll = openDetail()
        reveal(ID.contributionsTitle, in: scroll)
        capture("A23 Workout load Korean dark contributions")
        reveal(ID.evidenceTitle, in: scroll)
        capture("A22 Workout load Korean dark evidence")
        goBack()
    }

    func testShortHistoryExplainsMissingBaseline() {
        assertCardContains("Suggested range pending")
        capture("A01 Workout load waiting for range")
        let scroll = openDetail()
        reveal(ID.baseline, in: scroll)
        XCTAssertTrue(element(ID.baseline).label.contains("More workout days needed"))
        capture("A22 Workout load waiting for baseline")
    }

    func testMissingHeartRateDisclosesUnavailableContributions() {
        assertCardContains("Intensity data is missing")
        capture("A01 Workout load missing intensity")
        let scroll = openDetail()
        reveal(ID.contribution("walk"), in: scroll)
        reveal(ID.contribution("stairs"), in: scroll)
        capture("A23 Workout load missing heart rate")
    }

    func testObservedEmptyShowsZero() {
        assertCardContains("0", "No workouts recorded today")
        capture("A01 Workout load observed zero")
        let scroll = openDetail()
        reveal(ID.contributionsTitle, in: scroll)
        reveal(ID.evidenceTitle, in: scroll)
    }

    func testPartialCoverageKeepsKnownWorkout() {
        assertCardContains("Some workout load is missing")
        capture("A01 Workout load partial")
        let scroll = openDetail()
        reveal(ID.contribution("walk"), in: scroll)
        reveal(ID.contribution("stairs"), in: scroll)
        reveal(ID.evidenceTitle, in: scroll)
    }

    func testFailedQueryDoesNotClaimObservedZero() {
        assertCardContains("—", "Couldn't load workout records")
        capture("A01 Workout load query error")
        let scroll = openDetail()
        reveal(ID.evidenceTitle, in: scroll)
        reveal(ID.contributionsTitle, in: scroll)
    }
}
