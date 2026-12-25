@preconcurrency import XCTest

@MainActor
final class ActivityRingUITests: ActivityExerciseSeededUITestBaseCase {
    override var initialTabSelectionArgument: String? { "today" }

    override var additionalLaunchArguments: [String] {
        let ocean = name.contains("OceanLight")
        return [
            name.contains("EmptyHistory") ? "--ui-activity-rings-empty" : "--ui-activity-rings",
            "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR",
            "-morningBriefingDisabled", "YES",
            "--ui-test-theme", ocean ? "oceanCool" : "desertWarm",
            "--ui-test-style", ocean ? "light" : "dark"
        ]
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func tap(_ id: String) {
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
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("activity-rings-today", maxSwipes: 16))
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

    func testEmptyHistory() {
        openActivity()
        XCTAssertTrue(element("activity-rings-empty").waitForExistence(timeout: 8))
        assertLabel("기록 없음")
        addScreenshotAttachment(named: "activity-rings-empty")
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
