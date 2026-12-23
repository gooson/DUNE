@preconcurrency import XCTest
import ImageIO
import Vision

@MainActor
final class UnifiedBadgeCollectionUITests: ActivityExerciseSeededUITestBaseCase {
    override var additionalLaunchArguments: [String] {
        var arguments = ["--ui-unified-badges", "--ui-seasonal-missions", "-AppleLanguages", "(en)",
                         "-AppleLocale", "en_US", "-morningBriefingDisabled", "YES"]
        if name.contains("testCurrentWorkoutBadgeRecordsFromHistory") ||
            name.contains("testCurrentRunningRecordSharePreview") ||
            name.contains("testWorkoutBadgeGridStaysStableDuringRestore") {
            arguments.append("--ui-current-badge-records")
        }
        if name.contains("testWorkoutBadgeGridStaysStableDuringRestore") {
            arguments += ["--competition-fixture", "--competition-connected", "--ui-delay-workout-badge-restore",
                          "--ui-test-theme", "redBreath", "--ui-test-style", "dark"]
        }
        if name.contains("testGrandCollectionSingleImage") {
            arguments.append("--ui-grand-badge-single-image")
        }
        return arguments
    }

    private func item(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func tap(_ id: String, maxSwipes: Int = 16, direction: ScrollDirection = .up) {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(id, maxSwipes: maxSwipes, direction: direction), id)
        let target = item(id)
        XCTAssertTrue(target.isHittable, id)
        target.tap()
    }

    private func tapBack() {
        let native = app.navigationBars.buttons.firstMatch
        let back = native.exists && native.isHittable ? native : app.buttons["BackButton"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertTrue(back.isHittable)
        back.tap()
    }

    private func openCollection(from entry: String) {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(entry, maxSwipes: 25), entry)
        let scroll = switch entry {
        case "today-seasonal-missions": app.scrollViews["dashboard-root-scroll"].firstMatch
        case "activity-seasonal-missions": app.scrollViews["activity-root-scroll"].firstMatch
        default: app.scrollViews.firstMatch
        }
        XCTAssertTrue(app.revealFullyVisible(entry, in: scroll), entry)
        addScreenshotAttachment(named: "badge-collection-entry-\(entry)")
        tap(entry, maxSwipes: 25)
        XCTAssertTrue(item("seasonal-mission-hub").waitForExistence(timeout: 10))
        XCTAssertTrue(item("badge-collection-scope-all").isSelected)
    }

    private func assertSharePreview(named name: String) {
        XCTAssertTrue(item("share-image-sheet").waitForExistence(timeout: 10))
        XCTAssertTrue(item("share-image-preview").waitForExistence(timeout: 15))
        XCTAssertTrue(item("share-image-send").waitForExistence(timeout: 5))
        if !item("share-image-preview").isHittable {
            _ = app.scrollToHittableElementIfNeeded("share-image-preview", maxSwipes: 6, direction: .down)
        }
        addScreenshotAttachment(named: name)
    }

    private func closeSharePreview() {
        let close = app.buttons["share-image-close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5) && close.isHittable,
                      "Share close action remains visible while scrolling options")
        close.tap()
        XCTAssertTrue(item("share-image-sheet").waitForNonExistence(timeout: 5))
    }

    private func openGrandCollectionShare() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        tap("badge-collection-share")
        XCTAssertTrue(item("share-image-preview").waitForExistence(timeout: 15))
        XCTAssertTrue(item("share-image-badge-style").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Celestial Crown"].firstMatch.isSelected)
        XCTAssertTrue(app.buttons["Feed 4:5"].firstMatch.isSelected)
        XCTAssertEqual(app.switches["share-image-date"].firstMatch.value as? String, "1")
        XCTAssertEqual(app.switches["share-image-qr"].firstMatch.value as? String, "1")
    }

    private func selectGrandShareSegment(_ label: String, in identifier: String) {
        let scroll = app.scrollViews["share-image-sheet"].firstMatch
        XCTAssertTrue(app.revealFullyVisible(identifier, in: scroll), identifier)
        let segment = app.buttons[label].firstMatch
        XCTAssertTrue(segment.waitForExistence(timeout: 5) && segment.isHittable, label)
        segment.tap()
        XCTAssertTrue(segment.isSelected, label)
        XCTAssertTrue(item("share-image-preview").waitForExistence(timeout: 15))
    }

    private func selectGrandShareTheme(_ label: String) {
        let scroll = app.scrollViews["share-image-sheet"].firstMatch
        let picker = item("share-image-theme")
        XCTAssertTrue(app.revealFullyVisible("share-image-theme", in: scroll))
        picker.tap()
        let theme = app.buttons[label].firstMatch
        XCTAssertTrue(theme.waitForExistence(timeout: 5) && theme.isHittable, label)
        theme.tap()
        XCTAssertTrue(item("share-image-preview").waitForExistence(timeout: 15))
        assertGrandShareTheme(label)
    }

    private func assertGrandShareTheme(_ label: String) {
        let picker = item("share-image-theme")
        XCTAssertTrue(picker.label.contains(label) || (picker.value as? String)?.contains(label) == true, label)
    }

    private func setGrandShareSwitch(_ identifier: String, to value: String) {
        let toggle = app.switches[identifier].firstMatch
        let scroll = app.scrollViews["share-image-sheet"].firstMatch
        XCTAssertTrue(app.revealFullyVisible(identifier, in: scroll), identifier)
        XCTAssertNotEqual(toggle.value as? String, value)
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, value)
        XCTAssertTrue(item("share-image-preview").waitForExistence(timeout: 15))
    }

    private func captureGrandPoster(named name: String, enlarged: Bool = false, originalSize: Bool = false) -> Data {
        let preview = item("share-image-preview")
        let scroll = app.scrollViews["share-image-sheet"].firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 15))
        XCTAssertTrue(app.revealFullyVisible("share-image-preview", in: scroll))
        XCTAssertTrue(item("share-image-send").waitForExistence(timeout: 5))
        addScreenshotAttachment(named: name)
        let renderedPreview = preview.screenshot().pngRepresentation
        guard enlarged else { return renderedPreview }

        preview.tap()
        let image = item("share-poster-enlarged-image")
        let close = app.buttons["share-poster-enlarged-close"].firstMatch
        XCTAssertTrue(image.waitForExistence(timeout: 5))
        XCTAssertTrue(close.waitForExistence(timeout: 5) && close.isHittable)
        addScreenshotAttachment(named: "\(name)-enlarged")
        if originalSize {
            let sizeButton = app.buttons["share-poster-original-size"].firstMatch
            XCTAssertTrue(sizeButton.waitForExistence(timeout: 5) && sizeButton.isHittable)
            XCTAssertEqual(sizeButton.label, "Original size")
            sizeButton.tap()
            XCTAssertEqual(sizeButton.label, "Fit to screen")
            XCTAssertTrue(image.waitForExistence(timeout: 5))
            addScreenshotAttachment(named: "\(name)-original-size")
            sizeButton.tap()
            XCTAssertEqual(sizeButton.label, "Original size")
            XCTAssertTrue(image.waitForExistence(timeout: 5))
        }
        close.tap()
        XCTAssertTrue(image.waitForNonExistence(timeout: 5))
        XCTAssertTrue(item("share-image-preview").waitForExistence(timeout: 5))
        return renderedPreview
    }

    private func openAndCancelSystemShare(named name: String) {
        tap("share-image-send", maxSwipes: 6)
        let shareSheet = item("ActivityListView")
        XCTAssertTrue(shareSheet.waitForExistence(timeout: 20))
        addScreenshotAttachment(named: name)
        let dismiss = app.buttons["header.closeButton"].firstMatch
        if dismiss.exists && dismiss.isHittable {
            dismiss.tap()
        } else {
            let window = app.windows.firstMatch.frame
            let popover = shareSheet.frame
            let candidates = [CGPoint(x: window.midX, y: popover.minY - 24),
                              CGPoint(x: popover.minX - 24, y: popover.midY),
                              CGPoint(x: popover.maxX + 24, y: popover.midY)]
            guard let point = candidates.first(where: {
                window.insetBy(dx: 12, dy: 12).contains($0) && !popover.contains($0)
            }) else { XCTFail("No safe cancellation point outside the share popover"); return }
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: point.x - window.minX, dy: point.y - window.minY)).tap()
        }
        XCTAssertTrue(shareSheet.waitForNonExistence(timeout: 8))
        XCTAssertTrue(item("share-image-preview").waitForExistence(timeout: 5))
    }

    func testLifeCollectionDefaultWorkoutFiltersAndDetail() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        addScreenshotAttachment(named: "badge-collection-life-all")

        tap("badge-collection-scope-workout")
        XCTAssertTrue(item("badge-collection-workout-filter-all").waitForExistence(timeout: 8))
        addScreenshotAttachment(named: "badge-collection-workout-all")
        tap("badge-collection-workout-filter-earned")
        XCTAssertTrue(item("badge-collection-workout-filter-earned").isSelected)
        addScreenshotAttachment(named: "badge-collection-workout-earned")
        tap("badge-collection-workout-item-milestone-running-distanceMeters-tier-1")
        XCTAssertTrue(item("badge-collection-workout-detail").waitForExistence(timeout: 8))
        addScreenshotAttachment(named: "badge-collection-workout-dated-detail")
        tapBack()
        tap("badge-collection-workout-item-badge-first-pr")
        XCTAssertTrue(item("badge-collection-workout-detail").waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Workout History Date"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.staticTexts["Date Unknown"].exists)
        addScreenshotAttachment(named: "badge-collection-workout-restored-detail")
        tapBack()
        tap("badge-collection-workout-filter-locked", direction: .down)
        XCTAssertTrue(item("badge-collection-workout-filter-locked").isSelected)
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("badge-collection-workout-item-badge-50-prs", maxSwipes: 16))
        addScreenshotAttachment(named: "badge-collection-workout-locked")
    }

    func testCurrentWorkoutBadgeRecordsFromHistory() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        tap("badge-collection-scope-workout")
        tap("badge-collection-workout-filter-earned")

        let runningID = "badge-collection-workout-item-pr-running-longestDistance"
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(runningID, maxSwipes: 16))
        let runningTile = item(runningID)
        XCTAssertTrue(runningTile.isHittable)
        addScreenshotAttachment(named: "badge-current-records-collection")
        runningTile.tap()
        let current = item("badge-current-record-value")
        XCTAssertTrue(current.waitForExistence(timeout: 20))
        XCTAssertEqual(current.label, "15.0 km")
        XCTAssertTrue(app.staticTexts["Record Date"].exists)
        XCTAssertTrue(app.staticTexts["Duration"].exists)
        XCTAssertTrue(app.staticTexts["1:15:00"].exists)
        XCTAssertTrue(app.staticTexts["Value at First Unlock"].exists)
        XCTAssertTrue(app.staticTexts["4.46 km"].exists)
        addScreenshotAttachment(named: "badge-current-running-distance")
        tapBack()

        tap("badge-collection-workout-item-pr-stairClimbing-longestDuration")
        XCTAssertTrue(current.waitForExistence(timeout: 20))
        XCTAssertEqual(current.label, "42:18")
        XCTAssertTrue(app.staticTexts["Floors Climbed"].exists)
        XCTAssertTrue(app.staticTexts["128"].exists)
        XCTAssertTrue(app.staticTexts["Avg Level"].exists)
        XCTAssertTrue(app.staticTexts["7.2"].exists)
        XCTAssertTrue(app.staticTexts["Max Level"].exists)
        addScreenshotAttachment(named: "badge-current-stair-record")
        tapBack()

        tap("badge-collection-workout-item-pr-stairClimbing-longestDistance")
        XCTAssertTrue(app.staticTexts["Recent Stair Workout"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["128"].exists)
        XCTAssertTrue(app.staticTexts["42:18"].exists)
        XCTAssertFalse(current.exists)
        addScreenshotAttachment(named: "badge-current-stair-context-fallback")
        tapBack()

        tap("badge-collection-workout-item-badge-first-pr")
        XCTAssertTrue(app.staticTexts["Goal Progress"].waitForExistence(timeout: 15))
        addScreenshotAttachment(named: "badge-current-cumulative-progress")
    }

    func testWorkoutBadgeGridStaysStableDuringRestore() throws {
        navigateToActivity()
        tap("activity-competition-entry", maxSwipes: 25)
        XCTAssertTrue(item("competition-event-weekly").waitForExistence(timeout: 12))
        tap("competition-badges")
        XCTAssertTrue(item("badge-collection-scope-workout").waitForExistence(timeout: 10))
        XCTAssertTrue(item("badge-collection-scope-workout").isSelected)

        let running = item("badge-collection-workout-item-milestone-running-distanceMeters-tier-1")
        XCTAssertTrue(running.waitForExistence(timeout: 5))
        XCTAssertFalse(running.label.contains("15.0 km"), "The first render must precede history recovery")
        let initialFrame = running.frame
        XCTAssertFalse(initialFrame.isEmpty)
        let stairs = item("badge-collection-workout-item-milestone-stairClimbing-durationSeconds-tier-1")
        XCTAssertTrue(stairs.exists)
        XCTAssertEqual(stairs.frame.minY, initialFrame.minY, accuracy: 1, "Medal artwork must align across a row")
        let visibleTiles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "badge-collection-workout-item-"))
            .allElementsBoundByIndex.filter { $0.isHittable }
        let initialFrames = Dictionary(visibleTiles.map { ($0.identifier, $0.frame) }, uniquingKeysWith: { first, _ in first })
        XCTAssertGreaterThan(initialFrames.count, 1)
        addScreenshotAttachment(named: "L24-workout-badge-grid-before-restore")

        let recordReady = NSPredicate(format: "label CONTAINS %@", "15.0 km")
        expectation(for: recordReady, evaluatedWith: running)
        waitForExpectations(timeout: 25)
        XCTAssertEqual(running.frame.height, initialFrame.height, accuracy: 1)
        for (id, frame) in initialFrames {
            XCTAssertEqual(item(id).frame.minY, frame.minY, accuracy: 1, "Badge moved after recovery: \(id)")
        }
        addScreenshotAttachment(named: "L24-workout-badge-grid-after-restore")
        XCTAssertTrue(stairs.label.contains("42:18"))
        try assertRenderedValuesAligned(running: running, stairs: stairs)

        tapBack()
        XCTAssertTrue(item("competition-badges").waitForExistence(timeout: 8))
        tap("competition-badges")
        XCTAssertTrue(running.waitForExistence(timeout: 5))
        XCTAssertTrue(running.label.contains("15.0 km"), "Re-entry must keep the already recovered value")
        XCTAssertEqual(running.frame.minY, initialFrame.minY, accuracy: 1)
        XCTAssertEqual(running.frame.height, initialFrame.height, accuracy: 1)
        addScreenshotAttachment(named: "L24-workout-badge-grid-reentry")
    }

    private func assertRenderedValuesAligned(running: XCUIElement, stairs: XCUIElement) throws {
        let image = try XCTUnwrap(app.screenshot().image.cgImage)
        let window = app.windows.firstMatch.frame
        // Duo's inner panel can store its landscape screenshot in portrait raster orientation.
        let orientation: CGImagePropertyOrientation = window.width > window.height && image.width < image.height
            ? .right : .up
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image, orientation: orientation).perform([request])

        func valueTop(_ value: String, in tile: XCUIElement) throws -> CGFloat {
            let frame = tile.frame
            let observation = try XCTUnwrap(request.results?.first { result in
                let box = result.boundingBox
                let center = CGPoint(x: window.minX + box.midX * window.width,
                                     y: window.minY + (1 - box.midY) * window.height)
                return frame.contains(center) && result.topCandidates(1).first?.string.contains(value) == true
            }, "Missing visible record value: \(value)")
            return window.minY + (1 - observation.boundingBox.maxY) * window.height
        }

        XCTAssertEqual(try valueTop("15.0 km", in: running), try valueTop("42:18", in: stairs), accuracy: 2,
                       "A hidden stair context label must not push the current value down")
    }

    func testCurrentRunningRecordSharePreview() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        tap("badge-collection-scope-workout")
        tap("badge-collection-workout-filter-earned")
        tap("badge-collection-workout-item-pr-running-longestDistance")

        let current = item("badge-current-record-value")
        XCTAssertTrue(current.waitForExistence(timeout: 20))
        XCTAssertEqual(current.label, "15.0 km")
        XCTAssertTrue(app.staticTexts["Record Date"].exists)
        XCTAssertTrue(app.staticTexts["Value at First Unlock"].exists)
        XCTAssertTrue(app.staticTexts["4.46 km"].exists)
        addScreenshotAttachment(named: "badge-current-running-share-source")

        tap("badge-detail-share")
        assertSharePreview(named: "badge-current-running-share-feed")

        XCTAssertTrue(app.scrollToHittableElementIfNeeded("share-image-format", maxSwipes: 6))
        let story = app.buttons["Story 9:16"].firstMatch
        XCTAssertTrue(story.waitForExistence(timeout: 5))
        story.tap()
        assertSharePreview(named: "badge-current-running-share-story")

        let date = app.switches["share-image-date"].firstMatch
        XCTAssertTrue(date.waitForExistence(timeout: 5))
        let previousDateValue = date.value as? String
        XCTAssertEqual(previousDateValue, "1")
        tap("share-image-date", maxSwipes: 6)
        XCTAssertNotEqual(date.value as? String, previousDateValue)
        assertSharePreview(named: "badge-current-running-share-story-date")

        XCTAssertTrue(app.scrollToHittableElementIfNeeded("share-image-appearance", maxSwipes: 6))
        let dark = app.buttons["Dark appearance"].firstMatch
        XCTAssertTrue(dark.waitForExistence(timeout: 5))
        dark.tap()
        assertSharePreview(named: "badge-current-running-share-story-dark")
        tap("share-image-theme", maxSwipes: 6)
        let ocean = app.buttons["Ocean Cool"].firstMatch
        XCTAssertTrue(ocean.waitForExistence(timeout: 5))
        ocean.tap()
        assertSharePreview(named: "badge-current-running-share-story-ocean")

        let qr = app.switches["share-image-qr"].firstMatch
        XCTAssertTrue(qr.waitForExistence(timeout: 5))
        XCTAssertEqual(qr.value as? String, "1")
        let scroll = app.scrollViews["share-image-sheet"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("share-image-qr", in: scroll))
        qr.tap()
        XCTAssertEqual(qr.value as? String, "0")
        assertSharePreview(named: "badge-current-running-share-story-qr-off")
        XCTAssertTrue(app.revealFullyVisible("share-image-qr", in: scroll))
        qr.tap()
        XCTAssertEqual(qr.value as? String, "1")
        assertSharePreview(named: "badge-current-running-share-story-qr")
        XCTAssertTrue(app.revealFullyVisible("share-image-format", in: scroll))
        app.buttons["Feed 4:5"].firstMatch.tap()
        assertSharePreview(named: "badge-current-running-share-feed-qr")

        openAndCancelSystemShare(named: "badge-current-running-system-share")
        closeSharePreview()
    }

    func testLockedWorkoutGoalDetailShowsProgressWithoutShare() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        tap("badge-collection-scope-workout")
        tap("badge-collection-workout-filter-locked")
        tap("badge-collection-workout-item-badge-50-prs")

        XCTAssertTrue(item("badge-collection-workout-detail").waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Locked"].exists)
        XCTAssertTrue(app.staticTexts["Goal Progress"].exists)
        XCTAssertTrue(item("badge-goal-progress-value").exists)
        XCTAssertFalse(item("badge-detail-share").exists)
        addScreenshotAttachment(named: "badge-workout-locked-goal-detail")
    }

    func testTodayAndActivityCollectionRoutes() {
        navigateToDashboard()
        openCollection(from: "today-seasonal-missions")
        addScreenshotAttachment(named: "badge-collection-today-all")

        var configuration = launchConfiguration
        configuration.initialTabSelectionArgument = "train"
        launchApp(with: configuration)
        navigateToActivity()
        openCollection(from: "activity-seasonal-missions")
        addScreenshotAttachment(named: "badge-collection-activity-all")
    }

    func testLifeActiveMissionRouteOpensMissionDetail() {
        navigateToLife()
        tap("seasonal-mission-active-entry", maxSwipes: 25)
        XCTAssertTrue(item("seasonal-mission-detail").waitForExistence(timeout: 10))
        addScreenshotAttachment(named: "badge-collection-life-active-mission-detail")
    }

    func testPersonalRecordsTrophyCaseAndSeasonalYearCountry() {
        navigateToActivity()
        tap("activity-section-pr")
        XCTAssertTrue(item("activity-personal-records-detail-screen").waitForExistence(timeout: 10))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("activity-personal-records-badges-scroll", maxSwipes: 25))
        XCTAssertTrue(item("activity-personal-records-reward-progress").exists)
        addScreenshotAttachment(named: "badge-activity-reward-gallery")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("badge-collection-personal-records-entry", maxSwipes: 25))
        addScreenshotAttachment(named: "badge-collection-personal-records-entry")
        tap("badge-collection-personal-records-entry")
        XCTAssertTrue(item("seasonal-mission-hub").waitForExistence(timeout: 10))
        XCTAssertTrue(item("badge-collection-scope-workout").isSelected)
        addScreenshotAttachment(named: "badge-collection-personal-records-workout")

        tap("badge-collection-scope-seasonal")
        XCTAssertTrue(item("seasonal-year-picker").waitForExistence(timeout: 8))
        XCTAssertTrue(item("seasonal-scope-world").isSelected)
        addScreenshotAttachment(named: "badge-collection-seasonal-world-2027")
        tap("seasonal-year-picker")
        let year = app.buttons["2028"].firstMatch
        XCTAssertTrue(year.waitForExistence(timeout: 5))
        year.tap()
        addScreenshotAttachment(named: "badge-collection-seasonal-world-2028")
        tap("seasonal-scope-countries")
        XCTAssertTrue(item("seasonal-region-search").waitForExistence(timeout: 8))
        addScreenshotAttachment(named: "badge-collection-seasonal-countries")
    }

    func testCollectionShareFormatAndDatePreview() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        addScreenshotAttachment(named: "badge-collection-share-source")
        tap("badge-collection-share")
        assertSharePreview(named: "badge-collection-share-feed-preview")

        XCTAssertTrue(item("share-image-format").exists)
        let story = app.buttons["Story 9:16"].firstMatch
        XCTAssertTrue(story.waitForExistence(timeout: 5))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("share-image-format", maxSwipes: 6))
        story.tap()
        XCTAssertTrue(item("share-image-preview").waitForExistence(timeout: 15))
        XCTAssertTrue(item("share-image-send").waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "badge-collection-share-story-preview")

        let date = app.switches["share-image-date"].firstMatch
        XCTAssertTrue(date.waitForExistence(timeout: 5))
        let previousDateValue = date.value as? String
        XCTAssertEqual(previousDateValue, "1")
        let scroll = app.scrollViews["share-image-sheet"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("share-image-date", in: scroll))
        date.tap()
        XCTAssertNotEqual(date.value as? String, previousDateValue)
        assertSharePreview(named: "badge-collection-share-story-date-preview")

        let feed = app.buttons["Feed 4:5"].firstMatch
        XCTAssertTrue(feed.waitForExistence(timeout: 5))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("share-image-format", maxSwipes: 6, direction: .down))
        feed.tap()
        assertSharePreview(named: "badge-collection-share-feed-date-preview")
        closeSharePreview()
    }

    func testCollectionShareQRCodeChoice() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        tap("badge-collection-share")
        assertSharePreview(named: "badge-collection-qr-on")
        let qr = app.switches["share-image-qr"].firstMatch
        XCTAssertTrue(qr.waitForExistence(timeout: 5))
        XCTAssertEqual(qr.value as? String, "1")
        XCTAssertEqual(app.switches["share-image-date"].firstMatch.value as? String, "1")
        let scroll = app.scrollViews["share-image-sheet"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("share-image-qr", in: scroll))
        qr.tap()
        XCTAssertEqual(qr.value as? String, "0")
        assertSharePreview(named: "badge-collection-qr-off")
        closeSharePreview()
    }

    func testGrandCollectionCrownShareFormatsAndDate() {
        openGrandCollectionShare()

        selectGrandShareSegment("Light appearance", in: "share-image-appearance")
        selectGrandShareSegment("Classic", in: "share-image-badge-style")
        let classic = captureGrandPoster(named: "L26-grand-classic-feed")
        selectGrandShareSegment("Celestial Crown", in: "share-image-badge-style")
        let crownFeed = captureGrandPoster(named: "L26-grand-crown-feed", enlarged: true)
        XCTAssertNotEqual(crownFeed, classic, "Changing the collection style must refresh the poster")

        selectGrandShareSegment("Story 9:16", in: "share-image-format")
        let crownStory = captureGrandPoster(named: "L26-grand-crown-story", enlarged: true, originalSize: true)
        XCTAssertNotEqual(crownStory, crownFeed, "Story must render a different poster from Feed")

        setGrandShareSwitch("share-image-date", to: "0")
        addScreenshotAttachment(named: "L26-grand-crown-date-off-controls")
        let crownWithoutDate = captureGrandPoster(named: "L26-grand-crown-story-date-off")
        XCTAssertNotEqual(crownWithoutDate, crownStory, "Removing the date must refresh the poster")
        setGrandShareSwitch("share-image-date", to: "1")
        addScreenshotAttachment(named: "L26-grand-crown-date-on-controls")
        let crownWithDate = captureGrandPoster(named: "L26-grand-crown-story-date-on")
        XCTAssertNotEqual(crownWithDate, crownWithoutDate, "Restoring the date must refresh the poster")
        XCTAssertTrue(app.buttons["Celestial Crown"].firstMatch.isSelected)
        XCTAssertTrue(app.buttons["Story 9:16"].firstMatch.isSelected)
        XCTAssertEqual(app.switches["share-image-qr"].firstMatch.value as? String, "1")

        selectGrandShareSegment("Feed 4:5", in: "share-image-format")
        openAndCancelSystemShare(named: "L26-grand-crown-system-share")
        closeSharePreview()
        XCTAssertTrue(item("badge-collection-scope-all").isSelected)
    }

    func testGrandCollectionHallShareAppearanceAndQRCode() {
        openGrandCollectionShare()

        selectGrandShareSegment("Hall of Honor", in: "share-image-badge-style")
        selectGrandShareSegment("Light appearance", in: "share-image-appearance")
        let hallFeed = captureGrandPoster(named: "L26-grand-hall-feed", enlarged: true)

        selectGrandShareSegment("Story 9:16", in: "share-image-format")
        let hallStory = captureGrandPoster(named: "L26-grand-hall-story", enlarged: true)
        XCTAssertNotEqual(hallStory, hallFeed, "Story must render a different poster from Feed")
        selectGrandShareSegment("Dark appearance", in: "share-image-appearance")
        let hallDark = captureGrandPoster(named: "L26-grand-hall-story-dark")
        XCTAssertNotEqual(hallDark, hallStory, "Dark appearance must refresh the poster")

        let scroll = app.scrollViews["share-image-sheet"].firstMatch
        XCTAssertTrue(app.revealFullyVisible("share-image-theme", in: scroll))
        item("share-image-theme").tap()
        let ocean = app.buttons["Ocean Cool"].firstMatch
        XCTAssertTrue(ocean.waitForExistence(timeout: 5) && ocean.isHittable)
        ocean.tap()
        let oceanDark = captureGrandPoster(named: "L26-grand-hall-story-ocean-dark")
        XCTAssertNotEqual(oceanDark, hallDark, "Changing the theme must refresh the poster")

        setGrandShareSwitch("share-image-qr", to: "0")
        addScreenshotAttachment(named: "L26-grand-hall-qr-off-controls")
        let hallWithoutQR = captureGrandPoster(named: "L26-grand-hall-story-qr-off")
        XCTAssertNotEqual(hallWithoutQR, oceanDark, "Removing the QR must refresh the poster")
        setGrandShareSwitch("share-image-qr", to: "1")
        addScreenshotAttachment(named: "L26-grand-hall-qr-on-controls")
        let hallWithQR = captureGrandPoster(named: "L26-grand-hall-story-qr-on")
        XCTAssertNotEqual(hallWithQR, hallWithoutQR, "Restoring the QR must refresh the poster")
        XCTAssertTrue(app.buttons["Hall of Honor"].firstMatch.isSelected)
        XCTAssertTrue(app.buttons["Story 9:16"].firstMatch.isSelected)
        XCTAssertTrue(app.buttons["Dark appearance"].firstMatch.isSelected)
        XCTAssertEqual(app.switches["share-image-date"].firstMatch.value as? String, "1")

        openAndCancelSystemShare(named: "L26-grand-hall-system-share")
        closeSharePreview()
        XCTAssertTrue(item("badge-collection-scope-all").isSelected)
    }

    func testGrandCollectionThemeChanges() {
        openGrandCollectionShare()
        selectGrandShareSegment("Light appearance", in: "share-image-appearance")
        selectGrandShareTheme("Desert Warm")
        let desertCrown = captureGrandPoster(named: "L26-theme-crown-desert-light", enlarged: true)
        selectGrandShareTheme("Ocean Cool")
        let oceanCrown = captureGrandPoster(named: "L26-theme-crown-ocean-light", enlarged: true)
        XCTAssertNotEqual(desertCrown, oceanCrown)
        selectGrandShareTheme("Sakura Calm")
        let sakuraCrown = captureGrandPoster(named: "L26-theme-crown-sakura-light", enlarged: true)
        XCTAssertNotEqual(oceanCrown, sakuraCrown)
        assertGrandShareTheme("Sakura Calm")
        openAndCancelSystemShare(named: "L26-theme-crown-sakura-share")
        assertGrandShareTheme("Sakura Calm")

        selectGrandShareSegment("Hall of Honor", in: "share-image-badge-style")
        selectGrandShareSegment("Story 9:16", in: "share-image-format")
        selectGrandShareSegment("Dark appearance", in: "share-image-appearance")
        selectGrandShareTheme("Desert Warm")
        let desertHall = captureGrandPoster(named: "L26-theme-hall-desert-dark", enlarged: true)
        selectGrandShareTheme("Forest Green")
        let forestHall = captureGrandPoster(named: "L26-theme-hall-forest-dark", enlarged: true)
        XCTAssertNotEqual(desertHall, forestHall)
        selectGrandShareTheme("Red Breath")
        let redHall = captureGrandPoster(named: "L26-theme-hall-red-dark", enlarged: true)
        XCTAssertNotEqual(forestHall, redHall)
        assertGrandShareTheme("Red Breath")
        XCTAssertEqual(app.switches["share-image-date"].firstMatch.value as? String, "1")
        XCTAssertEqual(app.switches["share-image-qr"].firstMatch.value as? String, "1")
        openAndCancelSystemShare(named: "L26-theme-hall-red-share")
        assertGrandShareTheme("Red Breath")
        selectGrandShareTheme("Desert Warm")
        let restoredHall = captureGrandPoster(named: "L26-theme-hall-desert-restored")
        XCTAssertNotEqual(redHall, restoredHall)
        closeSharePreview()
    }

    func testGrandCollectionSingleImage() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        let largeCollection = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9][0-9,]* earned")).firstMatch
        XCTAssertTrue(largeCollection.waitForExistence(timeout: 25))
        let earnedCount = Int(largeCollection.label.filter(\.isNumber)) ?? 0
        XCTAssertGreaterThanOrEqual(earnedCount, 915, "Synthetic earned collection exceeds the artwork capacity")
        tap("badge-collection-share")
        XCTAssertTrue(item("share-image-preview").waitForExistence(timeout: 25))
        XCTAssertFalse(item("share-image-page").exists)
        XCTAssertFalse(item("share-image-next-page").exists)
        XCTAssertFalse(item("share-image-previous-page").exists)
        selectGrandShareSegment("Dark appearance", in: "share-image-appearance")
        let crown = captureGrandPoster(named: "L26-grand-single-crown-feed", enlarged: true)
        XCTAssertEqual(item("share-image-send").label, "Share Image")
        openAndCancelSystemShare(named: "L26-grand-single-crown-system-share")

        selectGrandShareSegment("Hall of Honor", in: "share-image-badge-style")
        selectGrandShareSegment("Light appearance", in: "share-image-appearance")
        let hall = captureGrandPoster(named: "L26-grand-single-hall-feed", enlarged: true)
        XCTAssertNotEqual(crown, hall)
        selectGrandShareSegment("Story 9:16", in: "share-image-format")
        _ = captureGrandPoster(named: "L26-grand-single-hall-story", enlarged: true)
        XCTAssertFalse(item("share-image-page").exists)
        XCTAssertEqual(item("share-image-send").label, "Share Image")
        XCTAssertEqual(app.switches["share-image-date"].firstMatch.value as? String, "1")
        XCTAssertEqual(app.switches["share-image-qr"].firstMatch.value as? String, "1")
        openAndCancelSystemShare(named: "L26-grand-single-hall-system-share")
        closeSharePreview()
    }

    func testEarnedWorkoutBadgeDetailSharePreview() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        tap("badge-collection-scope-workout")
        tap("badge-collection-workout-filter-earned")
        XCTAssertTrue(item("badge-collection-workout-filter-earned").isSelected)
        tap("badge-collection-workout-item-milestone-running-distanceMeters-tier-1")
        XCTAssertTrue(item("badge-collection-workout-detail").waitForExistence(timeout: 8))
        addScreenshotAttachment(named: "badge-workout-earned-share-detail")
        tap("badge-detail-share")
        assertSharePreview(named: "badge-workout-earned-share-preview")
        closeSharePreview()
    }

    func testEarnedSeasonalBadgeDetailSharePreview() {
        navigateToLife()
        openCollection(from: "life-seasonal-missions")
        tap("badge-collection-scope-seasonal")
        tap("seasonal-filter-earned")
        tap("seasonal-badge-running-day")
        XCTAssertTrue(item("seasonal-mission-detail").waitForExistence(timeout: 8))
        addScreenshotAttachment(named: "badge-seasonal-earned-share-detail")
        tap("badge-detail-share")
        assertSharePreview(named: "badge-seasonal-earned-share-preview")
        closeSharePreview()
    }
}
