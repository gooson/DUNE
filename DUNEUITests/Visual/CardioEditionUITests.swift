@preconcurrency import XCTest

/// The two completed cardio details share the same image edition flow.
/// Each route is seeded afresh so a previous choice cannot affect the other test.
@MainActor
final class CardioEditionUITests: ActivityExerciseSeededUITestBaseCase {
    override var additionalLaunchArguments: [String] {
        ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "--ui-edition-location",
         "--ui-cardio-atlas-fixture", "--ui-cardio-detail-fixture",
         "-morningBriefingDisabled", "YES"]
    }

    func testRecordedWorkoutEditionGallery() {
        openWorkout(row: "exercise-row-running", detail: "exercise-session-detail-scroll")
        verifyEdition(route: "W27")
    }

    func testImportedWorkoutEditionGallery() {
        openWorkout(row: AXID.exerciseRow("mock-workout-running-tempo"),
                    detail: "healthkit-workout-detail-screen")
        verifyEdition(route: "W28")
    }

    func testShareAndSaveDestinations() {
        openWorkout(row: "exercise-row-running", detail: "exercise-session-detail-scroll")
        tapWhenVisible("edition-open")
        tapWhenVisible("edition-preview")
        XCTAssertTrue(item("edition-image").waitForExistence(timeout: 12))
        tapWhenVisible("edition-share")
        XCTAssertTrue(item("ActivityListView").waitForExistence(timeout: 20))
        let dismiss = app.buttons["header.closeButton"].firstMatch
        if dismiss.exists && dismiss.isHittable {
            dismiss.tap()
        } else {
            let sheet = item("ActivityListView").frame
            let frame = app.frame
            let point = CGPoint(x: frame.midX, y: sheet.minY - 32)
            guard item("PopoverDismissRegion").exists, frame.contains(point), !sheet.contains(point) else {
                XCTFail("No safe area outside the share popover")
                return
            }
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: point.x - frame.minX, dy: point.y - frame.minY)).tap()
        }
        XCTAssertTrue(item("ActivityListView").waitForNonExistence(timeout: 8))
        tapWhenVisible("edition-save")
        // Never select a provider, write a file or send anything from the simulator.
        let cancel = app.buttons.matching(NSPredicate(format: "label IN %@", ["Cancel", "취소", "キャンセル"])).firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 15))
        cancel.tap()
        XCTAssertTrue(item("edition-image").waitForExistence(timeout: 8))
    }

    private func openWorkout(row: String, detail: String) {
        navigateToActivity()
        tapWhenVisible(AXID.activityRecentSeeAll, maxSwipes: 20)
        XCTAssertTrue(item(AXID.exerciseViewScreen).waitForExistence(timeout: 10))
        tapWhenVisible(row, maxSwipes: 20)
        XCTAssertTrue(item(detail).waitForExistence(timeout: 10), detail)
        XCTAssertTrue(item("cardio-atlas-map").waitForExistence(timeout: 10))
    }

    private func verifyEdition(route: String) {
        addScreenshotAttachment(named: route)
        let open = app.buttons["edition-open"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 8) && open.isHittable)
        open.tap()

        let location = item("edition-location")
        let heart = item("edition-heart")
        let weather = item("edition-weather")
        let pace = item("edition-pace")
        for toggle in [location, heart, weather, pace] {
            XCTAssertTrue(toggle.waitForExistence(timeout: 8), toggle.identifier)
        }
        let locationReady = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "enabled == true"), object: location
        )
        XCTAssertEqual(XCTWaiter.wait(for: [locationReady], timeout: 10), .completed,
                       "The seeded route should be available before checking privacy choices")
        XCTAssertEqual(location.value as? String, "0", "Location must be private by default")
        XCTAssertEqual(heart.value as? String, "0", "Heart rate must be private by default")
        XCTAssertEqual(weather.isEnabled, route == "W28", "Only the imported fixture has recorded weather")
        XCTAssertEqual(heart.isEnabled, route == "W28", "Only the imported fixture has heart-rate samples")
        if weather.isEnabled {
            XCTAssertEqual(weather.value as? String, "1", "Available weather should start enabled")
        }
        XCTAssertEqual(pace.value as? String, "1", "Available pace should start enabled")
        XCTAssertTrue(item("edition-record").exists)
        XCTAssertTrue(item("edition-poster").exists)
        XCTAssertTrue(item("edition-dune").exists)
        XCTAssertTrue(item("edition-contour").exists)
        assertFitsViewport("edition-record")
        addScreenshotAttachment(named: "\(route)S")

        tapWhenVisible("edition-preview")
        let image = item("edition-image")
        XCTAssertTrue(image.waitForExistence(timeout: 15))
        assertFitsViewport("edition-image")
        XCTAssertTrue(item("edition-save").exists)
        XCTAssertTrue(item("edition-share").exists)
        addScreenshotAttachment(named: "\(route)P")

        goBackToSettings()
        XCTAssertEqual(location.value as? String, "0")
        tapWhenVisible("edition-pace")
        XCTAssertEqual(pace.value as? String, "0")
        tapWhenVisible("edition-pace")
        XCTAssertEqual(pace.value as? String, "1")
        if weather.isEnabled {
            tapWhenVisible("edition-weather")
            XCTAssertEqual(weather.value as? String, "0")
            tapWhenVisible("edition-weather")
            XCTAssertEqual(weather.value as? String, "1")
        }
        if route == "W28" {
            tapWhenVisible("edition-poster")
            tapWhenVisible("edition-contour")
            XCTAssertTrue(item("edition-poster").isSelected)
            XCTAssertTrue(item("edition-contour").isSelected)
        }
        tapWhenVisible("edition-location")
        XCTAssertEqual(location.value as? String, "1")
        let edition = route == "W28" ? "poster" : "record"
        addScreenshotAttachment(named: "\(route)S-\(edition)-location")
        tapWhenVisible("edition-preview")
        XCTAssertTrue(image.waitForExistence(timeout: 15))
        assertFitsViewport("edition-image")
        addScreenshotAttachment(named: "\(route)P-\(edition)-location")

        goBackToSettings()
        tapWhenVisible("edition-location")
        XCTAssertEqual(location.value as? String, "0", "Turning location off must restore privacy")
        if heart.isEnabled {
            tapWhenVisible("edition-heart")
            XCTAssertEqual(heart.value as? String, "1")
        }
        tapWhenVisible("edition-dune")
        tapWhenVisible("edition-record")
        XCTAssertTrue(item("edition-dune").isSelected)
        XCTAssertTrue(item("edition-record").isSelected)
        addScreenshotAttachment(named: "\(route)S-record-heart-private")
        tapWhenVisible("edition-preview")
        XCTAssertTrue(image.waitForExistence(timeout: 15))
        addScreenshotAttachment(named: "\(route)P-record-heart-private")
        goBackToSettings()

        let close = app.buttons["cardio-atlas-destination-close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5) && close.isHittable)
        close.tap()
        XCTAssertTrue(open.waitForExistence(timeout: 8), "Close should return to the same workout")
    }

    private func item(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func tapWhenVisible(_ identifier: String, maxSwipes: Int = 8) {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(identifier, maxSwipes: maxSwipes,
                                                         timeoutPerCheck: 0.25), identifier)
        let target = item(identifier)
        XCTAssertTrue(target.isHittable, identifier)
        target.tap()
    }

    private func goBackToSettings() {
        let back = app.buttons.matching(identifier: "BackButton").allElementsBoundByIndex
            .last(where: { $0.isHittable }) ?? app.navigationBars.buttons.firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5) && back.isHittable)
        back.tap()
        XCTAssertTrue(item("edition-preview").waitForExistence(timeout: 8))
    }

    private func assertFitsViewport(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        let frame = item(identifier).frame
        let viewport = app.windows.firstMatch.frame
        XCTAssertGreaterThan(frame.width, 0, identifier, file: file, line: line)
        XCTAssertGreaterThanOrEqual(frame.minX, viewport.minX - 1, identifier, file: file, line: line)
        XCTAssertLessThanOrEqual(frame.maxX, viewport.maxX + 1, identifier, file: file, line: line)
    }
}
