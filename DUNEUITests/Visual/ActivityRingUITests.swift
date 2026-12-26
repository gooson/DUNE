@preconcurrency import XCTest

@MainActor
final class ActivityRingUITests: ActivityExerciseSeededUITestBaseCase {
    override var initialTabSelectionArgument: String? { "today" }

    override var additionalLaunchArguments: [String] {
        let ocean = name.contains("OceanLight")
        let fixture: String
        switch name {
        case let test where test.contains("Preview") || test.contains("Defer"):
            fixture = "--ui-activity-rings-offer"
        case let test where test.contains("EmptyHistory"):
            fixture = "--ui-activity-rings-empty"
        case let test where test.contains("MissingToday"):
            fixture = "--ui-activity-rings-past"
        case let test where test.contains("Retry"):
            fixture = "--ui-activity-rings-failure"
        default:
            fixture = "--ui-activity-rings"
        }
        return [
            fixture,
            "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR",
            "-morningBriefingDisabled", "YES",
            "--ui-test-theme", ocean ? "oceanCool" : "desertWarm",
            "--ui-test-style", ocean ? "light" : "dark"
        ]
    }

    override func setUp() async throws {
        guard name.contains("testNativeActivitySummaryPermission") else {
            try await super.setUp()
            return
        }
        let process = ProcessInfo.processInfo
        guard process.environment["RUN_HEALTHKIT_PERMISSION_UI_TEST"] == "1"
                || process.arguments.contains("--run-healthkit-permission-uitest") else {
            throw XCTSkip("Use a fresh dedicated simulator and set RUN_HEALTHKIT_PERMISSION_UI_TEST=1.")
        }
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "--uitesting", "--healthkit-permission-uitest", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR",
            "-morningBriefingDisabled", "YES"
        ]
        app.launch()
        let consent = element(AXID.cloudSyncConsentEnable)
        if consent.waitForExistence(timeout: 8) {
            consent.tap()
            XCTAssertTrue(consent.waitForNonExistence(timeout: 5))
        }
        try waitForInitialScreenReady()
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func tap(_ id: String) {
        let target = element(id)
        let scroll = app.scrollViews["activity-root-scroll"]
        // Collapsing the card can move its next action above the viewport.
        if scroll.exists, target.exists, !target.isHittable, target.frame.midY < scroll.frame.midY {
            scroll.swipeDown()
        }
        guard app.scrollToHittableElementIfNeeded(id, maxSwipes: 16) else {
            XCTFail("Cannot reach \(id)")
            return
        }
        let button = app.buttons[id].firstMatch
        (button.exists ? button : element(id)).tap()
    }

    private func assertLabel(_ text: String) {
        let label = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(label.waitForExistence(timeout: 5), text)
        XCTAssertTrue(label.frame.intersects(app.windows.firstMatch.frame), text)
    }

    private func openActivity() {
        app.navigateToTab("Activity")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("activity-rings-title", maxSwipes: 16))
    }

    private func assertDay(_ date: String, status: String) {
        XCTAssertTrue(element("activity-rings-detail").waitForExistence(timeout: 8))
        assertLabel(date)
        assertLabel(status)
    }

    private func openGallery() {
        openActivity()
        tap("activity-rings-gallery")
        XCTAssertTrue(element("activity-rings-filter-all").waitForExistence(timeout: 8))
    }

    private func assertAwardDateButton() {
        let button = app.buttons["activity-rings-award-date"]
        XCTAssertTrue(button.waitForExistence(timeout: 8))
        XCTAssertEqual(button.label, "획득일 기록 보기")
        XCTAssertTrue(button.isHittable)
    }

    private func captureFlow(_ theme: String) {
        openActivity()
        assertLabel("활동 링")
        addScreenshotAttachment(named: "activity-rings-\(theme)-activity")
        tap("activity-rings-today")
        XCTAssertTrue(element("activity-rings-month").waitForExistence(timeout: 8))
        assertDay("12월 25일", status: "세 링 달성")
        addScreenshotAttachment(named: "activity-rings-\(theme)-calendar")
        tap("activity-rings-prize")
        assertLabel("황금 사구")
        assertAwardDateButton()
        addScreenshotAttachment(named: "activity-rings-\(theme)-prize")
        tap("activity-rings-award-date")
        assertDay("12월 25일", status: "세 링 달성")
    }

    func testActivityCalendarPrize() {
        captureFlow("dune-dark")
    }

    func testOceanLightActivityCalendarPrize() {
        captureFlow("ocean-light")
    }

    func testMonthNavigation() {
        openActivity()
        tap("activity-rings-today")
        tap("activity-rings-prev")
        assertLabel("11월")
        addScreenshotAttachment(named: "activity-rings-november")
        tap("activity-rings-next")
        assertLabel("12월")
        XCTAssertTrue(element("activity-rings-day-25").waitForExistence(timeout: 5))
    }

    func testWeekMissingDay() {
        openActivity()
        tap("activity-rings-week-22")
        assertDay("12월 22일", status: "기록 없음")
        XCTAssertFalse(element("activity-rings-prize").exists)
        addScreenshotAttachment(named: "activity-rings-missing-22")
    }

    func testCalendarPartialDay() {
        openActivity()
        tap("activity-rings-today")
        tap("activity-rings-day-23")
        assertDay("12월 23일", status: "일부 기록")
        assertLabel("582")
        assertLabel("36")
        XCTAssertFalse(element("activity-rings-prize").exists)
        addScreenshotAttachment(named: "activity-rings-partial-23")
    }

    private func assertPreview() {
        waitForElement("activity-rings-preview")
        XCTAssertFalse(element("activity-rings-today").exists)
        XCTAssertEqual(waitForElement("activity-rings-access").label, "건강 앱 연결하기")
        XCTAssertEqual(waitForElement("activity-rings-later").label, "나중에")
        XCTAssertFalse(element("activity-rings-readings").exists)
    }

    func testPreview() {
        openActivity()
        assertPreview()
        addScreenshotAttachment(named: "activity-rings-preview")
    }

    func testPreviewConnect() {
        openActivity()
        assertPreview()
        tap("activity-rings-access")
        assertEmptyHistory()
        XCTAssertFalse(element("activity-rings-preview").exists)
        addScreenshotAttachment(named: "activity-rings-connected-empty")
    }

    func testDeferAndReopen() {
        openActivity()
        assertPreview()
        tap("activity-rings-later")
        waitForElement("activity-rings-resume")
        XCTAssertFalse(element("activity-rings-preview").exists)
        XCTAssertFalse(element("activity-rings-access").exists)
        addScreenshotAttachment(named: "activity-rings-deferred")
        tap("activity-rings-resume")
        assertPreview()
        XCTAssertFalse(element("activity-rings-resume").exists)
        addScreenshotAttachment(named: "activity-rings-reopened")
    }

    private func assertEmptyHistory() {
        waitForElement("activity-rings-empty", timeout: 12)
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("activity-rings-empty", maxSwipes: 3))
        XCTAssertFalse(element("activity-rings-today").exists)
        assertLabel("활동 링 기록이 없어요")
        assertLabel("건강 앱 → 프로필 → 앱 및 서비스 → DUNE")
        XCTAssertEqual(waitForElement("activity-rings-recheck").label, "기록 다시 확인")
        XCTAssertFalse(element("activity-rings-readings").exists)
        XCTAssertFalse(element("activity-rings-access").exists)
    }

    func testEmptyHistory() {
        openActivity()
        assertEmptyHistory()
        addScreenshotAttachment(named: "activity-rings-empty")
        tap("activity-rings-later")
        waitForElement("activity-rings-resume")
        tap("activity-rings-resume")
        assertEmptyHistory()
        tap("activity-rings-recheck")
        assertRecoveredReadings()
        addScreenshotAttachment(named: "activity-rings-rechecked")
    }

    private func assertRecoveredReadings() {
        waitForElement("activity-rings-readings", timeout: 8)
        waitForElement("activity-rings-week-25")
        XCTAssertFalse(element("activity-rings-empty").exists)
        XCTAssertFalse(element("activity-rings-missing-today").exists)
        XCTAssertFalse(element("activity-rings-retry").exists)
    }

    func testMissingToday() {
        openActivity()
        waitForElement("activity-rings-missing-today")
        assertLabel("오늘은 아직 기록이 없어요")
        XCTAssertFalse(element("activity-rings-empty").exists)
        XCTAssertFalse(element("activity-rings-access").exists)
        addScreenshotAttachment(named: "activity-rings-missing-today")
        tap("activity-rings-settings")
        waitForElement("activity-rings-recheck")
        tap("activity-rings-back")
        waitForElement("activity-rings-settings")
        tap("activity-rings-settings")
        tap("activity-rings-recheck")
        assertRecoveredReadings()
    }

    func testRetry() {
        openActivity()
        waitForElement("activity-rings-retry")
        XCTAssertFalse(element("activity-rings-today").exists)
        addScreenshotAttachment(named: "activity-rings-failure")
        tap("activity-rings-retry")
        assertRecoveredReadings()
        addScreenshotAttachment(named: "activity-rings-retry-success")
    }

    private func nativeHistoryState() -> String {
        let history = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier IN %@", [
                "activity-rings-empty", "activity-rings-readings", "activity-rings-missing-today"
            ]
        )).firstMatch
        XCTAssertTrue(history.waitForExistence(timeout: 15))
        XCTAssertFalse(element("activity-rings-access").exists)
        XCTAssertFalse(element("activity-rings-preview").exists)
        let state = history.identifier
        if state == "activity-rings-empty" {
            assertEmptyHistory()
        } else if state == "activity-rings-missing-today" {
            assertLabel("오늘은 아직 기록이 없어요")
        } else {
            waitForElement("activity-rings-readings")
        }
        return state
    }

    func testNativeActivitySummaryPermission() throws {
        openActivity()
        assertPreview()
        addScreenshotAttachment(named: "activity-rings-native-before")
        tap("activity-rings-access")

        let allow = app.buttons["UIA.Health.Allow.Button"]
        XCTAssertTrue(allow.waitForExistence(timeout: 10))
        let sheet = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        sheet.name = "activity-rings-native-system"
        sheet.lifetime = .keepAlways
        add(sheet)
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "activity-rings-native-system-ax"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        let summary = app.switches.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label IN %@", "UIA.Health.Read.", ["Activity", "활동"]
        )).firstMatch
        guard summary.waitForExistence(timeout: 5), app.switches.count == 1,
              summary.value as? String == "0" else {
            XCTFail("Expected one disabled Activity Summary switch on a fresh simulator.")
            return
        }
        summary.tap()
        if !allow.isHittable { app.swipeUp() }
        let enabled = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "enabled == true AND hittable == true"),
            object: allow
        )
        guard XCTWaiter.wait(for: [enabled], timeout: 5) == .completed,
              summary.value as? String == "1", ["Allow", "허용", "Continue", "계속"].contains(allow.label) else {
            XCTFail("Expected Activity Summary enabled and the native Allow button ready.")
            return
        }
        let selected = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        selected.name = "activity-rings-native-selected"
        selected.lifetime = .keepAlways
        add(selected)
        let needsHistory = ["Continue", "계속"].contains(allow.label)
        allow.tap()
        if needsHistory {
            let allHistory = app.staticTexts.matching(NSPredicate(format: "label IN %@", [
                "기록된 모든 데이터 및 향후 데이터", "All Recorded Data and Future Data", "All Past and Future Data"
            ])).firstMatch
            XCTAssertTrue(allHistory.waitForExistence(timeout: 8))
            let historySheet = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            historySheet.name = "activity-rings-native-history"
            historySheet.lifetime = .keepAlways
            add(historySheet)
            allHistory.tap()
            let confirm = app.buttons.matching(NSPredicate(format: "label IN %@", [
                "허용", "Allow", "완료", "Done", "계속", "Continue"
            ])).firstMatch
            XCTAssertTrue(confirm.waitForExistence(timeout: 5))
            if !confirm.isHittable { app.swipeUp() }
            XCTAssertTrue(confirm.isEnabled && confirm.isHittable)
            confirm.tap()
        }
        XCTAssertTrue(allow.waitForNonExistence(timeout: 10))
        let state = nativeHistoryState()
        addScreenshotAttachment(named: "activity-rings-native-after")

        app.terminate()
        app.launch()
        try waitForInitialScreenReady()
        openActivity()
        XCTAssertEqual(nativeHistoryState(), state)
        XCTAssertFalse(allow.exists)
        addScreenshotAttachment(named: "activity-rings-native-relaunch")
    }

    func testGalleryFilters() {
        openGallery()
        addScreenshotAttachment(named: "activity-rings-gallery-all")
        tap("activity-rings-filter-earned")
        XCTAssertTrue(element("activity-rings-badge-activity.rings.30").waitForNonExistence(timeout: 5))
        XCTAssertTrue(element("activity-rings-badge-activity.rings.1").exists)
        addScreenshotAttachment(named: "activity-rings-gallery-earned")
        tap("activity-rings-filter-locked")
        XCTAssertTrue(element("activity-rings-badge-activity.rings.1").waitForNonExistence(timeout: 5))
        XCTAssertTrue(element("activity-rings-badge-activity.rings.30").waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "activity-rings-gallery-locked")
        tap("activity-rings-filter-all")
        XCTAssertTrue(element("activity-rings-badge-activity.rings.1").waitForExistence(timeout: 5))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("activity-rings-badge-activity.rings.30", maxSwipes: 3))
        assertLabel("달의 길")
        addScreenshotAttachment(named: "activity-rings-gallery-bottom")
    }

    private func verifyBadge(_ id: String, title: String, earnedOn: String? = nil) {
        openGallery()
        tap("activity-rings-badge-\(id)")
        assertLabel(title)
        if earnedOn == nil { assertLabel("미획득") } else { assertAwardDateButton() }
        addScreenshotAttachment(named: "activity-rings-badge-\(id.replacingOccurrences(of: ".", with: "-"))")
        guard let earnedOn else {
            XCTAssertFalse(element("activity-rings-award-date").exists)
            tap("activity-rings-calendar")
            assertDay("12월 25일", status: "세 링 달성")
            return
        }
        tap("activity-rings-award-date")
        assertDay(earnedOn, status: "세 링 달성")
        XCTAssertTrue(element("activity-rings-detail-badge").waitForExistence(timeout: 5))
        assertLabel(title)
        addScreenshotAttachment(named: "activity-rings-date-\(id.replacingOccurrences(of: ".", with: "-"))")
    }

    func testBadgeDawn() {
        verifyBadge("activity.rings.1", title: "첫 햇살", earnedOn: "11월 18일")
    }

    func testBadgePrism() {
        verifyBadge("activity.rings.7", title: "일곱 빛", earnedOn: "12월 4일")
    }

    func testBadgeStreak() {
        verifyBadge("activity.rings.streak.7", title: "긴 낮", earnedOn: "12월 14일")
    }

    func testBadgeDunes() {
        verifyBadge("activity.rings.20", title: "황금 사구", earnedOn: "12월 25일")
    }

    func testBadgeLunar() {
        verifyBadge("activity.rings.30", title: "달의 길")
    }

    func testBadgeNova() {
        verifyBadge("activity.rings.50", title: "별의 바다")
    }

    func testOriginalActivityBadgeEntry() {
        openActivity()
        tap("activity-seasonal-missions")
        XCTAssertTrue(element("seasonal-mission-hub").waitForExistence(timeout: 10))
        tap("badge-collection-scope-universe")
        XCTAssertTrue(element("badge-universe-collection").waitForExistence(timeout: 10))
        addScreenshotAttachment(named: "activity-rings-original-collection")
    }
}
