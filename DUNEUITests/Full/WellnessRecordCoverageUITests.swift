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

    private func openCoverage() {
        navigateToWellness()
        let link = element("wellness-record-coverage-link")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("wellness-record-coverage-link", maxSwipes: 10))
        XCTAssertTrue(link.isHittable)
        VisualAudit.capture("H01 wellness record coverage entry")
        link.tap()
        XCTAssertTrue(element("wellness-record-coverage-scroll").waitForExistence(timeout: 10))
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

        let sleep = row("sleep")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("wellness-record-coverage-metric-sleep", maxSwipes: 8))
        sleep.tap()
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

        goBack()
        XCTAssertTrue(element("wellness-record-coverage-scroll").waitForExistence(timeout: 8))
        XCTAssertTrue(row("sleep").exists)
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("wellness-record-coverage-metric-vo2max", maxSwipes: 8))
        row("vo2max").tap()
        XCTAssertTrue(element("wellness-record-coverage-record-source").waitForExistence(timeout: 10))
        XCTAssertTrue(element("wellness-record-coverage-record-source").label.contains("Apple Watch"))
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
}
