@preconcurrency import XCTest

@MainActor
final class WellnessRecordCoverageUITests: SeededUITestBaseCase {
    override var initialTabSelectionArgument: String? { "wellness" }

    override var additionalLaunchArguments: [String] {
        ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    override var additionalLaunchEnvironment: [String: String] {
        ["DUNE_UI_VITAL_SOURCE": "forming"]
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func row(_ metric: String) -> XCUIElement {
        element("wellness-record-coverage-metric-\(metric)")
    }

    private func coverageLink(_ identifier: String) -> XCUIElement {
        navigateToWellness()
        let link = element(identifier)
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(identifier, maxSwipes: 10))
        XCTAssertTrue(link.isHittable)
        return link
    }

    private func enterCoverage(from link: XCUIElement) {
        link.tap()
        XCTAssertTrue(element("wellness-record-coverage-scroll").waitForExistence(timeout: 10))
    }

    private func openCoverage() {
        let link = coverageLink("wellness-measurement-record-coverage-link")
        VisualAudit.capture("H01 wellness measurement record coverage entry")
        enterCoverage(from: link)
    }

    private func day(_ index: Int) -> XCUIElement {
        element("wellness-record-coverage-day-\(index)")
    }

    private func selectDay(_ index: Int) {
        let identifier = "wellness-record-coverage-day-\(index)"
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(identifier, maxSwipes: 8))
        day(index).tap()
        XCTAssertTrue(day(index).isSelected, "Day \(index) should expose its selection to accessibility")
    }

    private func assertDayState(_ index: Int, contains state: String) {
        let target = day(index)
        XCTAssertTrue(target.waitForExistence(timeout: 10))
        let value = target.value as? String ?? ""
        XCTAssertTrue(value.localizedCaseInsensitiveContains(state),
                      "Day \(index) should announce \(state), got \(value)")
    }

    private func launchBodyAgeFixture(_ scenario: String) {
        var configuration = launchConfiguration
        configuration.additionalEnvironment["DUNE_UI_BODY_AGE"] = scenario
        launchApp(with: configuration)
    }

    private func revealBodyAgeCard(_ link: XCUIElement) {
        let visibleBottom = app.frame.maxY - 84
        for _ in 0..<3 where link.frame.maxY > visibleBottom {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.52))
            start.press(forDuration: 0.08, thenDragTo: end)
        }
        XCTAssertTrue(link.isHittable)
        XCTAssertLessThanOrEqual(link.frame.maxY, visibleBottom)
    }

    private func assertAgeLabel(
        _ identifier: String,
        contains text: String,
        within link: XCUIElement? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let target = element(identifier)
        if let link, !target.exists {
            // A NavigationLink can expose its label's children on a single accessibility element.
            let combinedLabel = [link.label, link.value as? String].compactMap { $0 }.joined(separator: " ")
            XCTAssertTrue(combinedLabel.localizedCaseInsensitiveContains(text),
                          "\(identifier) should be announced in the entry, got \(combinedLabel)", file: file, line: line)
            return
        }
        XCTAssertTrue(target.waitForExistence(timeout: 5), "Missing \(identifier)", file: file, line: line)
        XCTAssertTrue(target.label.localizedCaseInsensitiveContains(text),
                      "\(identifier) should show \(text), got \(target.label)", file: file, line: line)
    }

    private func assertRow(_ metric: String, contains text: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = row(metric)
        XCTAssertTrue(target.waitForExistence(timeout: 10), "Missing \(metric) row", file: file, line: line)
        XCTAssertTrue(target.label.localizedCaseInsensitiveContains(text),
                      "\(metric) should show \(text), got \(target.label)", file: file, line: line)
    }

    private func assertRecordedRow(_ metric: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = row(metric)
        XCTAssertTrue(target.waitForExistence(timeout: 10), "Missing \(metric) row", file: file, line: line)
        XCTAssertNotNil(target.label.range(of: #"[1-9][0-9]* of 28 days"#, options: .regularExpression),
                        "\(metric) should report recorded days, got \(target.label)", file: file, line: line)
    }

    private func goBack() {
        let back = app.buttons["BackButton"].firstMatch
        if back.exists && back.isHittable {
            back.tap()
        } else {
            let nativeBack = app.navigationBars.firstMatch.buttons.firstMatch
            XCTAssertTrue(nativeBack.waitForExistence(timeout: 5))
            nativeBack.tap()
        }
    }

    func testFormingCoverageShowsSparseRecordsAndSleepSource() {
        openCoverage()

        let observedDays = element("wellness-record-coverage-observed-days")
        XCTAssertTrue(observedDays.waitForExistence(timeout: 10))
        XCTAssertTrue(observedDays.label.contains("3"), "Three seeded days should be observed")
        assertRecordedRow("sleep")
        assertRecordedRow("rhr")
        assertRecordedRow("steps")
        assertRecordedRow("vo2max")
        VisualAudit.capture("H15 wellness record coverage forming")

        XCTAssertTrue(app.scrollToHittableElementIfNeeded("wellness-record-coverage-metric-sleep", maxSwipes: 8))
        row("sleep").tap()
        selectDay(27)
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("wellness-record-coverage-selected-detail", maxSwipes: 8))
        element("wellness-record-coverage-selected-detail").tap()
        XCTAssertTrue(element("wellness-record-coverage-detail").waitForExistence(timeout: 10))
        let source = element("wellness-record-coverage-record-source")
        XCTAssertTrue(source.waitForExistence(timeout: 10))
        XCTAssertTrue(source.label.contains("Apple Watch") && source.label.contains("Apple Health"), "Sleep record should name its device and source")
        let date = element("wellness-record-coverage-record-date")
        XCTAssertTrue(date.waitForExistence(timeout: 10))
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now)!
        let expectedDate = yesterday.formatted(.dateTime.year().month(.abbreviated).day().locale(Locale(identifier: "en_US")))
        XCTAssertEqual(date.label, expectedDate,
                       "The latest completed seeded sleep record should show yesterday's absolute date")
        VisualAudit.capture("H16 wellness record coverage sleep detail")

        let sourcesLink = element("wellness-record-coverage-sources-link")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("wellness-record-coverage-sources-link", maxSwipes: 8))
        sourcesLink.tap()
        XCTAssertTrue(element("wellness-record-coverage-sources").waitForExistence(timeout: 10))
        VisualAudit.capture("H16 wellness record coverage sources")
        goBack()
        XCTAssertTrue(element("wellness-record-coverage-detail").waitForExistence(timeout: 8))

        goBack()
        XCTAssertTrue(element("wellness-record-coverage-scroll").waitForExistence(timeout: 8))
        XCTAssertTrue(day(27).isSelected, "Returning from H16 should preserve the selected day")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("wellness-record-coverage-metric-vo2max", maxSwipes: 8))
        row("vo2max").tap()
        XCTAssertTrue(day(27).isSelected, "Changing metric should preserve the selected day")
        XCTAssertTrue(element("wellness-record-coverage-selected-detail").waitForExistence(timeout: 10))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("wellness-record-coverage-selected-detail", maxSwipes: 8))
        element("wellness-record-coverage-selected-detail").tap()
        XCTAssertTrue(element("wellness-record-coverage-sources-link").waitForExistence(timeout: 10))
        element("wellness-record-coverage-sources-link").tap()
        XCTAssertTrue(element("wellness-record-coverage-sources").waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "38.5")).firstMatch.waitForExistence(timeout: 5))
        VisualAudit.capture("H16 wellness VO2 max measurement source")
    }

    func testLimitedHistoryDistinguishesExcludedPartialAndCompleteDays() {
        var configuration = launchConfiguration
        configuration.additionalEnvironment["DUNE_UI_VITAL_SOURCE"] = "coverage-limited"
        launchApp(with: configuration)
        openCoverage()

        row("sleep").tap()
        assertDayState(24, contains: "Outside readable history")
        assertDayState(25, contains: "Part of this day is readable")
        assertDayState(27, contains: "Has a record")
        VisualAudit.capture("H15 wellness sleep history boundary")
        selectDay(24)
        XCTAssertFalse(element("wellness-record-coverage-selected-detail").exists)
        XCTAssertTrue(element("wellness-record-coverage-record-list").waitForExistence(timeout: 5))
        VisualAudit.capture("H15 wellness excluded day")
        selectDay(25)
        XCTAssertFalse(element("wellness-record-coverage-selected-detail").exists)
        VisualAudit.capture("H15 wellness partial day")
        element("wellness-record-coverage-record-list").tap()
        XCTAssertTrue(element("wellness-record-coverage-detail").waitForExistence(timeout: 10))
        VisualAudit.capture("H16 wellness record list from partial day")
        goBack()
        XCTAssertTrue(day(25).isSelected)

        row("steps").tap()
        assertDayState(25, contains: "Part of this day is readable")
        assertDayState(26, contains: "Has a record")
        VisualAudit.capture("H15 wellness steps history boundary")
    }

    func testPartialCoverageDistinguishesFailedAndAbsentMetrics() {
        var configuration = launchConfiguration
        configuration.additionalEnvironment["DUNE_UI_VITAL_SOURCE"] = "coverage-partial"
        launchApp(with: configuration)
        openCoverage()

        assertRecordedRow("sleep")
        assertRecordedRow("steps")
        assertRow("rhr", contains: "Could not load")
        assertRow("vo2max", contains: "No readings")
        XCTAssertFalse(row("rhr").label.localizedCaseInsensitiveContains("No readings"),
                       "A query failure must not look like an absent record")
        XCTAssertFalse(row("vo2max").label.localizedCaseInsensitiveContains("Could not load"),
                       "An absent record must not look like a query failure")
        VisualAudit.capture("H15 wellness record coverage partial")
    }

    private func checkBodyAgeMethod(sparse: Bool) {
        let button = "wellness-body-age-method"
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(button, maxSwipes: 5))
        element(button).tap()
        let scroll = element("wellness-body-age-method-scroll")
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        assertAgeLabel("wellness-body-age-rule-restingHeartRate", contains: "60 bpm")
        VisualAudit.capture(sparse ? "H15 wellness body age beta method-sparse" : "H15 wellness body age beta method-ready")

        let strength = element("wellness-body-age-rule-strength")
        for _ in 0..<5 where !strength.isHittable {
            scroll.swipeUp()
        }
        assertAgeLabel("wellness-body-age-rule-strength", contains: "1.4 years")
        let lastSource = element("wellness-body-age-source-cadence")
        for _ in 0..<5 where !lastSource.isHittable {
            scroll.swipeUp()
        }
        for source in ["health", "strength", "zones", "cadence"] {
            XCTAssertTrue(element("wellness-body-age-source-\(source)").exists)
        }
        XCTAssertTrue(lastSource.isHittable)
        if !sparse { VisualAudit.capture("H15 wellness body age beta sources-ready") }
        // A folded Duo hides the sheet toolbar while scrolling toward the references.
        let done = element("wellness-body-age-method-done")
        for _ in 0..<5 where !done.exists || !done.isHittable {
            scroll.swipeDown()
        }
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        XCTAssertTrue(scroll.waitForNonExistence(timeout: 5))
        XCTAssertTrue(element(button).exists)
    }

    func testBodyAgeBetaShowsBothAgesInEntryAndDetail() {
        launchBodyAgeFixture("ready")
        let link = coverageLink("wellness-record-coverage-link")
        revealBodyAgeCard(link)
        assertAgeLabel("wellness-body-age-entry-beta", contains: "Beta", within: link)
        assertAgeLabel("wellness-body-age-entry-estimate", contains: "39", within: link)
        assertAgeLabel("wellness-body-age-entry-estimate", contains: "Estimate", within: link)
        assertAgeLabel("wellness-body-age-entry-chronological", contains: "43", within: link)
        XCTAssertFalse(element("wellness-body-age-evidence").exists,
                       "H01 should keep the Beta entry compact; calculation evidence belongs in its detail")
        VisualAudit.capture("H01 wellness body age beta ready")

        enterCoverage(from: link)
        assertAgeLabel("wellness-body-age-detail-beta", contains: "Beta")
        assertAgeLabel("wellness-body-age-detail-estimate", contains: "39")
        assertAgeLabel("wellness-body-age-detail-chronological", contains: "43")
        XCTAssertTrue(element("wellness-body-age-observation-window").waitForExistence(timeout: 5))
        VisualAudit.capture("H15 wellness body age beta ready")
        assertAgeLabel("wellness-body-age-factor-strength", contains: "1.4")
        checkBodyAgeMethod(sparse: false)
        XCTAssertFalse(element("wellness-body-age-factor-steps").exists)
        assertAgeLabel("wellness-body-age-factor-zones", contains: "2.7")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("wellness-body-age-evidence", maxSwipes: 6))
        element("wellness-body-age-evidence").tap()
        assertAgeLabel("wellness-body-age-evidence-row-0", contains: "Used for Estimate")
        VisualAudit.capture("H15 wellness body age beta evidence-ready")

        goBack()
        XCTAssertTrue(link.waitForExistence(timeout: 8))
        assertAgeLabel("wellness-body-age-entry-estimate", contains: "39", within: link)
    }

    func testBodyAgeBetaShowsKnownAgeAndEvidenceWithoutAnEstimate() {
        launchBodyAgeFixture("sparse")
        let link = coverageLink("wellness-record-coverage-link")
        revealBodyAgeCard(link)
        assertAgeLabel("wellness-body-age-entry-beta", contains: "Beta", within: link)
        assertAgeLabel("wellness-body-age-entry-chronological", contains: "43", within: link)
        XCTAssertFalse(element("wellness-body-age-entry-estimate").exists)
        XCTAssertFalse(link.label.contains("39"))
        VisualAudit.capture("H01 wellness body age beta sparse")

        enterCoverage(from: link)
        assertAgeLabel("wellness-body-age-detail-beta", contains: "Beta")
        assertAgeLabel("wellness-body-age-detail-chronological", contains: "43")
        XCTAssertTrue(element("wellness-body-age-detail-pending").waitForExistence(timeout: 5))
        XCTAssertFalse(element("wellness-body-age-detail-estimate").exists)
        VisualAudit.capture("H15 wellness body age beta sparse")

        checkBodyAgeMethod(sparse: true)
        let evidence = element("wellness-body-age-evidence")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("wellness-body-age-evidence", maxSwipes: 6))
        evidence.tap()
        XCTAssertTrue(element("wellness-body-age-evidence-row-0").waitForExistence(timeout: 5))
        assertAgeLabel("wellness-body-age-evidence-row-1", contains: "No eligible records")
        VisualAudit.capture("H15 wellness body age beta evidence-sparse")
    }

    func testBodyAgePartialEvidenceIdentifiesLimitedHistoryAndFallbackMinutes() {
        launchBodyAgeFixture("partial")
        let link = coverageLink("wellness-record-coverage-link")
        revealBodyAgeCard(link)
        assertAgeLabel("wellness-body-age-entry-estimate", contains: "Partial DUNE Estimate", within: link)
        VisualAudit.capture("H01 wellness body age beta partial")

        enterCoverage(from: link)
        assertAgeLabel("wellness-body-age-observation-window", contains: "14 completed days")
        assertAgeLabel("wellness-body-age-factor-restingHeartRate", contains: "5 days")
        VisualAudit.capture("H15 wellness body age beta partial")
        let method = "wellness-body-age-method"
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(method, maxSwipes: 8))
        element(method).tap()
        let scroll = element("wellness-body-age-method-scroll")
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        VisualAudit.capture("H15 wellness body age beta method-partial")
        let limited = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "History available from")).firstMatch
        let fallback = app.staticTexts["5 min estimated without heart rate"].firstMatch
        for _ in 0..<6 where !limited.isHittable { scroll.swipeUp() }
        XCTAssertTrue(limited.isHittable)
        VisualAudit.capture("H15 wellness body age beta history-limited")
        for _ in 0..<6 where !fallback.isHittable { scroll.swipeUp() }
        XCTAssertTrue(fallback.isHittable)
        VisualAudit.capture("H15 wellness body age beta fallback")
    }

    func testBodyAgeFailedReadRemainsDistinctFromMissingRecords() {
        launchBodyAgeFixture("failed")
        let link = coverageLink("wellness-record-coverage-link")
        revealBodyAgeCard(link)
        assertAgeLabel("wellness-body-age-entry-pending", contains: "Could not check all records", within: link)
        VisualAudit.capture("H01 wellness body age beta failed")

        enterCoverage(from: link)
        assertAgeLabel("wellness-body-age-detail-pending", contains: "Could not check all records")
        XCTAssertFalse(element("wellness-body-age-detail-estimate").exists)
        VisualAudit.capture("H15 wellness body age beta failed")
        let method = "wellness-body-age-method"
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(method, maxSwipes: 8))
        element(method).tap()
        let scroll = element("wellness-body-age-method-scroll")
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        let failure = app.staticTexts["Could not check all records"].firstMatch
        for _ in 0..<6 where !failure.isHittable { scroll.swipeUp() }
        XCTAssertTrue(failure.isHittable)
        VisualAudit.capture("H15 wellness body age beta method-failed")
    }
}
