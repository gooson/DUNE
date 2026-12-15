@preconcurrency import XCTest

/// Native share entry points and preview, using the app's isolated seeded records.
@MainActor
final class HeroShareUITests: SeededUITestBaseCase {
    override var initialTabSelectionArgument: String? { "today" }

    override var additionalLaunchArguments: [String] {
        ["--ui-today-timeline-fixture", "--ui-today-energy-fixture",
         "--ui-hero-rhythm-fixtures", "-morningBriefingDisabled", "YES",
         "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func capture(_ name: String) {
        if VisualAudit.isEnabled {
            VisualAudit.capture(name)
            return
        }
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "AX-" + name
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        addScreenshotAttachment(named: name)
    }

    private func openPreview(_ metric: String, root: String) {
        let entry = app.buttons["hero-share-\(metric)"].firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 15), "\(root) must offer a share action for \(metric)")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(entry.identifier, maxSwipes: 10),
                      "\(metric) share action must be reachable")
        capture("hero-share-\(root)-root")
        entry.auditTap()
        XCTAssertTrue(element("hero-share-preview").waitForExistence(timeout: 10))
        XCTAssertTrue(element("hero-share-image").waitForExistence(timeout: 10))
        for id in ["hero-share-format", "hero-share-date", "hero-share-theme",
                   "hero-share-appearance", "hero-share-send", "hero-share-close"] {
            XCTAssertTrue(element(id).waitForExistence(timeout: 5), "Preview is missing \(id)")
        }
        capture("hero-share-\(metric)-preview")
    }

    private func closePreview() {
        let close = app.buttons["hero-share-close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        close.auditTap()
        XCTAssertTrue(element("hero-share-preview").waitForNonExistence(timeout: 5))
    }

    private func waitForImageValue(_ fragment: String) {
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", fragment),
                                               object: element("hero-share-image"))
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
    }

    func testTodayEnergyAndConditionSharePreviews() {
        navigateToDashboard()
        openPreview("energy", root: "today-energy")
        let story = app.buttons["Story 9:16"].firstMatch
        XCTAssertTrue(story.waitForExistence(timeout: 5))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("hero-share-format", maxSwipes: 6))
        story.auditTap()
        waitForImageValue("Story 9:16")

        let date = app.switches["hero-share-date"].firstMatch
        XCTAssertTrue(date.waitForExistence(timeout: 5))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("hero-share-date", maxSwipes: 6))
        let oldDateValue = date.value as? String
        date.auditTap()
        XCTAssertNotEqual(date.value as? String, oldDateValue)
        let dated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value MATCHES %@", ".*20[0-9]{2}.*"),
                                               object: element("hero-share-image"))
        XCTAssertEqual(XCTWaiter.wait(for: [dated], timeout: 10), .completed)

        let dark = app.buttons["Dark appearance"].firstMatch
        XCTAssertTrue(dark.waitForExistence(timeout: 5))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("hero-share-appearance", maxSwipes: 6))
        dark.auditTap()
        waitForImageValue("Dark appearance")

        let theme = element("hero-share-theme")
        XCTAssertTrue(theme.waitForExistence(timeout: 5))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("hero-share-theme", maxSwipes: 6))
        theme.auditTap()
        let ocean = app.buttons["Ocean Cool"].firstMatch
        XCTAssertTrue(ocean.waitForExistence(timeout: 5))
        ocean.auditTap()
        waitForImageValue("Ocean Cool")
        capture("hero-share-energy-story-ocean-dark-date")
        closePreview()
        openPreview("condition", root: "today-condition")
        closePreview()
    }

    func testActivityWellnessAndLifeSharePreviews() {
        navigateToActivity()
        openPreview("readiness", root: "activity")
        closePreview()

        navigateToWellness()
        openPreview("wellness", root: "wellness")
        closePreview()

        navigateToLife()
        openPreview("habits", root: "life")
        closePreview()
    }

    func testPastEnergySharesSelectedDate() throws {
        navigateToDashboard()
        let today = Date()
        let calendar = Calendar.current
        let yesterday = try XCTUnwrap(calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: today)))
        let picker = app.buttons["dashboard-date-picker"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        picker.auditTap()
        if !calendar.isDate(yesterday, equalTo: today, toGranularity: .month) {
            app.buttons["today-date-previous-month"].firstMatch.auditTap()
        }
        var keyFormat = Date.ISO8601FormatStyle().year().month().day()
        keyFormat.timeZone = calendar.timeZone
        let day = app.buttons["today-date-day-" + yesterday.formatted(keyFormat)].firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 5))
        day.auditTap()
        app.buttons["today-date-apply"].firstMatch.auditTap()
        XCTAssertTrue(element("today-date-history").waitForExistence(timeout: 10))

        openPreview("energy", root: "today-history")
        let date = app.switches["hero-share-date"].firstMatch
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("hero-share-date", maxSwipes: 6))
        date.auditTap()
        let label = yesterday.formatted(.dateTime.year().month(.abbreviated).day().locale(Locale(identifier: "en_US")))
        waitForImageValue(label)
        capture("hero-share-energy-past-date")
        closePreview()
        XCTAssertTrue(element("today-date-history").exists)
    }

    func testCalculatedEnergyPosterMatchesToday() {
        var configuration = launchConfiguration
        configuration.additionalArguments.removeAll { $0 == "--ui-today-energy-fixture" }
        configuration.additionalArguments.append("--ui-today-energy-calculated")
        configuration.shouldSeedMockData = false
        configuration.scenario = .empty
        launchApp(with: configuration)

        navigateToDashboard()
        let estimate = element("today-energy-estimate")
        XCTAssertTrue(estimate.waitForExistence(timeout: 12))
        XCTAssertTrue(estimate.label.contains("63%"))
        openPreview("energy", root: "today-calculated")
        waitForImageValue("63%")
        XCTAssertFalse((element("hero-share-image").value as? String ?? "").contains("Example Estimate"))
        capture("hero-share-energy-calculated-preview")
        closePreview()
    }

    func testEnergyShareOpensSystemSheetAndCancels() {
        navigateToDashboard()
        openPreview("energy", root: "today-energy")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("hero-share-send", maxSwipes: 6))
        app.buttons["hero-share-send"].firstMatch.auditTap()

        let shareSheet = element("ActivityListView")
        XCTAssertTrue(shareSheet.waitForExistence(timeout: 20), "Rendered image should open the system share sheet")
        capture("hero-share-system-sheet")

        let dismiss = app.buttons["header.closeButton"].firstMatch
        if dismiss.exists && dismiss.isHittable {
            dismiss.auditTap()
        } else {
            let window = app.windows.firstMatch.frame
            let popover = shareSheet.frame
            let candidates = [
                CGPoint(x: window.midX, y: popover.minY - 24),
                CGPoint(x: popover.minX - 24, y: popover.midY),
                CGPoint(x: popover.maxX + 24, y: popover.midY)
            ]
            let safePoint = candidates.first {
                window.insetBy(dx: 12, dy: 12).contains($0) && !popover.contains($0)
            }
            XCTAssertNotNil(safePoint, "Share popover should leave a safe cancellation point")
            if let safePoint {
                app.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: safePoint.x - window.minX, dy: safePoint.y - window.minY))
                    .tap()
            }
        }
        XCTAssertTrue(shareSheet.waitForNonExistence(timeout: 5))
        XCTAssertTrue(element("hero-share-preview").waitForExistence(timeout: 5))
        closePreview()
    }

    func testMissingEnergyHasNoShareEntry() {
        var configuration = launchConfiguration
        configuration.shouldSeedMockData = false
        configuration.scenario = .empty
        configuration.additionalArguments.removeAll { $0 == "--ui-today-energy-fixture" }
        configuration.additionalArguments.append("--ui-today-energy-missing-sleep")
        launchApp(with: configuration)

        navigateToDashboard()
        XCTAssertTrue(element("today-energy-unavailable").waitForExistence(timeout: 12))
        XCTAssertFalse(element("hero-share-energy").exists,
                       "Missing estimate must not produce a shareable energy image")
        capture("hero-share-today-energy-unavailable")
    }
}
