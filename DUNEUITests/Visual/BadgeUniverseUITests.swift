@preconcurrency import XCTest

/// Production routes with an isolated, completed-record badge fixture.
@MainActor
final class BadgeUniverseUITests: ActivityExerciseSeededUITestBaseCase {
    override var initialTabSelectionArgument: String? {
        name.contains("testBadgeSearchAndFilterRedesign") ? "train" : "life"
    }
    override var additionalLaunchArguments: [String] {
        if name.contains("testBadgeSearchAndFilterRedesign") {
            return ["--ui-test-badge-universe", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR",
                    "-morningBriefingDisabled", "YES", "--ui-test-theme", "redBreath", "--ui-test-style", "dark"]
        }
        var arguments = ["--ui-test-badge-universe", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                         "-morningBriefingDisabled", "YES"]
        if name.contains("testLegacy") { arguments.append("--ui-unified-badges") }
        return arguments
    }

    private func item(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func tap(_ id: String, maxSwipes: Int = 22) {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(id, maxSwipes: maxSwipes), id)
        let button = app.buttons[id].firstMatch
        let target = button.exists ? button : item(id)
        XCTAssertTrue(target.isHittable, id)
        target.tap()
    }

    private func back() {
        let native = app.navigationBars.buttons.firstMatch
        let button = native.exists && native.isHittable ? native : app.buttons["BackButton"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
    }

    private func openCollection(from entry: String) {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(entry, maxSwipes: 25), entry)
        tap(entry, maxSwipes: 25)
        XCTAssertTrue(item("seasonal-mission-hub").waitForExistence(timeout: 10))
        tap("badge-collection-scope-universe")
        XCTAssertTrue(item("badge-universe-collection").waitForExistence(timeout: 10))
    }

    private func search(_ series: String) {
        let field = app.textFields["badge-universe-search"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(series)
        XCTAssertTrue(item("badge-universe-series-\(series)").waitForExistence(timeout: 10), series)
        // Dismiss the keyboard before opening a card on compact devices.
        field.typeText("\n")
        tap("badge-universe-series-\(series)")
        XCTAssertTrue(item("badge-universe-series").waitForExistence(timeout: 8))
    }

    private func openTier(_ id: String) {
        tap("badge-universe-tier-\(id)")
        XCTAssertTrue(item("badge-universe-detail-\(id)").waitForExistence(timeout: 8), id)
    }

    private func recordText(_ id: String) -> String {
        let element = item(id)
        return [element.label, element.value as? String ?? ""].joined(separator: " ")
    }

    private func assertRecord(first: String, best: String) {
        XCTAssertTrue(item("badge-universe-first-date").waitForExistence(timeout: 8))
        XCTAssertTrue(item("badge-universe-first-value").exists)
        XCTAssertTrue(recordText("badge-universe-first-value").contains(first),
                      "First earned value: \(first)")
        XCTAssertTrue(item("badge-universe-best-value").exists)
        XCTAssertTrue(recordText("badge-universe-best-value").contains(best),
                      "Current best: \(best)")
        XCTAssertTrue(item("badge-universe-best-date").exists)
        XCTAssertNotEqual(recordText("badge-universe-first-date").replacingOccurrences(of: "First Earned", with: "").trimmingCharacters(in: .whitespacesAndNewlines),
                          recordText("badge-universe-best-date").replacingOccurrences(of: "Record Date", with: "").trimmingCharacters(in: .whitespacesAndNewlines))
    }

    func testLifeRunningFirstAndCurrentRecordAndLockedTier() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        search("sport.running.distance")
        openTier("sport.running.distance.15")
        assertRecord(first: "15.24", best: "17.32")
        addScreenshotAttachment(named: "badge-universe-running-15-detail")
        back()
        openTier("sport.running.distance.20")
        XCTAssertTrue(app.staticTexts["Not earned yet"].waitForExistence(timeout: 5))
        XCTAssertFalse(item("badge-universe-share").exists)
        addScreenshotAttachment(named: "badge-universe-running-20-locked")
    }

    func testStairAndBenchEvidence() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        search("sport.stairClimbing.floors")
        openTier("sport.stairClimbing.floors.100")
        assertRecord(first: "108", best: "118")
        addScreenshotAttachment(named: "badge-universe-stair-100-detail")
        launchApp()
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        search("exercise.barbell-bench-press.load-reps.5")
        openTier("exercise.barbell-bench-press.load-reps.5.80")
        XCTAssertTrue(item("badge-universe-first-date").waitForExistence(timeout: 8))
        XCTAssertTrue(recordText("badge-universe-first-value").contains("80"))
        addScreenshotAttachment(named: "badge-universe-bench-same-set")
    }

    func testSleepAndDailyScoresWithPrivateShare() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        search("sleep.score")
        openTier("sleep.score.80")
        XCTAssertTrue(item("badge-universe-first-date").waitForExistence(timeout: 8))
        XCTAssertTrue(item("badge-universe-share").exists)
        let values = app.switches["badge-universe-share-values"].firstMatch
        XCTAssertTrue(values.exists)
        XCTAssertEqual(values.value as? String, "0", "Values default to private")
        tap("badge-universe-share")
        XCTAssertTrue(item("share-image-preview").waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["share-image-close"].exists)
        app.buttons["share-image-close"].tap()
        XCTAssertTrue(item("share-image-sheet").waitForNonExistence(timeout: 5))
    }

    func testConditionReadinessAndWellnessRecords() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        for (series, tier, value) in [
            ("condition.score", "condition.score.80", "84"),
            ("readiness.score", "readiness.score.80", "91"),
            ("wellness.score", "wellness.score.80", "90")
        ] {
            search(series)
            openTier(tier)
            XCTAssertTrue(item("badge-universe-first-date").waitForExistence(timeout: 8), tier)
            XCTAssertTrue(item("badge-universe-first-value").label.contains(value), tier)
            XCTAssertTrue(item("badge-universe-share").exists, tier)
            addScreenshotAttachment(named: "badge-universe-\(series)-detail")
            if series != "wellness.score" {
                launchApp()
                navigateToLife()
                openCollection(from: "life-seasonal-missions")
            }
        }
    }

    func testShareFeedStoryThemeDateAndValues() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        search("sport.running.distance")
        openTier("sport.running.distance.15")
        let values = app.switches["badge-universe-share-values"].firstMatch
        XCTAssertEqual(values.value as? String, "0")
        values.tap()
        XCTAssertEqual(values.value as? String, "1")
        tap("badge-universe-share")
        XCTAssertTrue(item("share-image-preview").waitForExistence(timeout: 15))
        XCTAssertTrue(item("share-image-format").exists)
        XCTAssertTrue(item("share-image-theme").exists)
        XCTAssertTrue(item("share-image-date").exists)
        XCTAssertTrue(item("share-image-send").exists)
        addScreenshotAttachment(named: "badge-universe-share-feed")
        tapSegment(in: "share-image-format", index: 1)
        XCTAssertTrue(item("share-image-preview").waitForExistence(timeout: 15))
        addScreenshotAttachment(named: "badge-universe-share-story")
        app.switches["share-image-date"].tap()
        XCTAssertTrue(item("share-image-preview").waitForExistence(timeout: 15))
        tap("share-image-theme")
        XCTAssertTrue(app.staticTexts.firstMatch.waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "badge-universe-share-theme-options")
        let ocean = app.buttons["Ocean Cool"].firstMatch
        XCTAssertTrue(ocean.waitForExistence(timeout: 5))
        ocean.tap()
        tapSegment(in: "share-image-appearance", index: 1)
        XCTAssertTrue(item("share-image-preview").waitForExistence(timeout: 15))
        let qr = app.switches["share-image-qr"].firstMatch
        let scroll = app.scrollViews["share-image-sheet"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("share-image-qr", in: scroll))
        XCTAssertEqual(qr.value as? String, "1")
        qr.tap()
        XCTAssertEqual(qr.value as? String, "0")
        XCTAssertTrue(item("share-image-preview").waitForExistence(timeout: 15))
        addScreenshotAttachment(named: "badge-universe-share-ocean-dark-qr-off")
        tap("share-image-send", maxSwipes: 6)
        let systemShare = item("ActivityListView")
        XCTAssertTrue(systemShare.waitForExistence(timeout: 20))
        addScreenshotAttachment(named: "badge-universe-system-share")
        let close = app.buttons["header.closeButton"].firstMatch
        if close.exists && close.isHittable {
            close.tap()
        } else {
            let window = app.windows.firstMatch.frame
            let popover = systemShare.frame
            let candidates = [CGPoint(x: window.midX, y: popover.minY - 24),
                              CGPoint(x: popover.minX - 24, y: popover.midY),
                              CGPoint(x: popover.maxX + 24, y: popover.midY)]
            guard let point = candidates.first(where: { window.insetBy(dx: 12, dy: 12).contains($0) && !popover.contains($0) }) else {
                XCTFail("Missing share popover dismissal point")
                return
            }
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x - window.minX, dy: point.y - window.minY)).tap()
        }
        XCTAssertTrue(systemShare.waitForNonExistence(timeout: 8))
    }

    func testAnnualEditionAndReadBackAfterRevisit() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        tap("badge-universe-filter", maxSwipes: 5)
        tap("badge-universe-filter-year-2025", maxSwipes: 5)
        tap("badge-universe-filter-apply", maxSwipes: 5)
        XCTAssertTrue(item("badge-universe-active-year").waitForExistence(timeout: 5))
        search("annual.workouts")
        openTier("annual.workouts.25")
        XCTAssertTrue(item("badge-universe-first-date").waitForExistence(timeout: 8))
        addScreenshotAttachment(named: "badge-universe-annual-2025")
        back()
        back()
        back()
        openCollection(from: "life-seasonal-missions")
        search("sport.running.distance")
        openTier("sport.running.distance.15")
        assertRecord(first: "15.24", best: "17.32")
    }

    func testBadgeSearchAndFilterRedesign() {
        navigateToActivity()
        tap("activity-seasonal-missions", maxSwipes: 25)
        XCTAssertTrue(item("seasonal-mission-hub").waitForExistence(timeout: 10))
        tap("badge-collection-scope-all")
        XCTAssertTrue(item("badge-universe-collection").waitForExistence(timeout: 10))

        let field = app.textFields["badge-universe-search"].firstMatch
        let running = item("badge-universe-series-sport.running.distance")
        let areaChip = app.buttons["badge-universe-active-area"].firstMatch
        let statusChip = app.buttons["badge-universe-active-status"].firstMatch
        let yearChip = app.buttons["badge-universe-active-year"].firstMatch
        let apply = app.buttons["badge-universe-filter-apply"].firstMatch
        let query = "sport.running.distance"

        XCTAssertTrue(app.scrollToHittableElementIfNeeded("badge-universe-search", maxSwipes: 5))
        XCTAssertTrue(field.exists)
        XCTAssertTrue(app.buttons["badge-universe-filter"].exists)
        addScreenshotAttachment(named: "badge-universe-redesign-initial")

        field.tap()
        field.typeText(query)
        XCTAssertEqual(field.value as? String, query)
        field.typeText("\n")
        XCTAssertTrue(running.waitForExistence(timeout: 5))

        tap("badge-universe-filter", maxSwipes: 5)
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        tap("badge-universe-filter-area-운동 · 거리·구간", maxSwipes: 5)
        tap("badge-universe-filter-status-earned", maxSwipes: 5)
        addScreenshotAttachment(named: "badge-universe-redesign-filter-sheet")
        tap("badge-universe-filter-apply", maxSwipes: 5)
        XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
        XCTAssertTrue(areaChip.waitForExistence(timeout: 5))
        XCTAssertTrue(statusChip.exists)
        XCTAssertTrue(running.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, query)
        addScreenshotAttachment(named: "badge-universe-redesign-applied")

        // Closing the sheet discards draft changes, including a different edition.
        tap("badge-universe-filter", maxSwipes: 5)
        tap("badge-universe-filter-year-2025", maxSwipes: 5)
        tap("badge-universe-filter-close", maxSwipes: 5)
        XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
        XCTAssertTrue(areaChip.exists)
        XCTAssertTrue(statusChip.exists)
        XCTAssertFalse(yearChip.exists)
        XCTAssertTrue(running.waitForExistence(timeout: 5))

        tap("badge-universe-active-area", maxSwipes: 5)
        XCTAssertTrue(areaChip.waitForNonExistence(timeout: 5))
        XCTAssertTrue(statusChip.exists)
        tap("badge-universe-active-reset", maxSwipes: 5)
        XCTAssertTrue(statusChip.waitForNonExistence(timeout: 5))
        XCTAssertTrue(running.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, query)

        tap("badge-universe-filter", maxSwipes: 5)
        tap("badge-universe-filter-status-earned", maxSwipes: 5)
        tap("badge-universe-filter-reset", maxSwipes: 5)
        tap("badge-universe-filter-apply", maxSwipes: 5)
        XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
        XCTAssertFalse(statusChip.exists)

        let clear = app.buttons["badge-universe-search-clear"].firstMatch
        tap("badge-universe-search-clear", maxSwipes: 5)
        XCTAssertTrue(clear.waitForNonExistence(timeout: 5))
        XCTAssertNotEqual(field.value as? String, query)
    }

    func testLegacyShareAndEvidencePendingAfterRefresh() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        app.scrollViews.firstMatch.swipeDown(velocity: .slow)
        search("all.zone2")
        openTier("all.zone2.10")
        XCTAssertTrue(item("badge-universe-detail-status").label.contains("Awaiting Evidence"))
        XCTAssertFalse(item("badge-universe-share").exists)
        back()
        back()
        back()
        openCollection(from: "life-seasonal-missions")
        search("legacy.badge-first-pr")
        openTier("legacy.badge-first-pr.1")
        XCTAssertTrue(app.switches["badge-universe-share-values"].exists)
        tap("badge-universe-share")
        XCTAssertTrue(item("share-image-preview").waitForExistence(timeout: 15))
        addScreenshotAttachment(named: "badge-universe-legacy-share")
    }

    func testWellnessProductionEntrance() {
        navigateToWellness()
        openCollection(from: "wellness-badge-universe-entry")
        XCTAssertTrue(item("badge-universe-search").exists)
        addScreenshotAttachment(named: "badge-universe-wellness-entry")
    }

    func testTodayAndActivityProductionEntrances() {
        navigateToDashboard()
        openCollection(from: "today-seasonal-missions")
        XCTAssertTrue(item("badge-universe-search").exists)
        back()
        navigateToActivity()
        openCollection(from: "activity-seasonal-missions")
        XCTAssertTrue(item("badge-universe-search").exists)
        addScreenshotAttachment(named: "badge-universe-activity-entry")
    }
}
