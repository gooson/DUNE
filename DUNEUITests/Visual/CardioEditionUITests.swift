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
        openEditor("W27")
        verifyDefaults("W27", enabled: ["pace", "route"], disabled: ["heart", "weather"])
        XCTAssertFalse(item("edition-place").exists)
        toggle("pace", route: "W27")
        toggle("route", route: "W27")
        XCTAssertTrue(item("edition-status").label.contains("경로 양 끝 300m씩 제외"))
        closeEditor()
    }

    func testImportedWorkoutEditionGallery() {
        openEditor("W28")
        verifyDefaults("W28", enabled: ["pace", "heart", "weather", "place", "route"])
        for field in ["pace", "heart", "weather", "place", "route"] {
            toggle(field, route: "W28")
        }
        reveal("edition-place")
        item("edition-place").tap()
        reveal("edition-route")
        item("edition-route").tap()
        waitForImageValue("위치 제외")
        XCTAssertEqual(item("edition-status").label, "위치 제외")
        XCTAssertFalse(item("edition-image").label.contains("서울숲"))
        closeEditor()
    }

    func testPlaceOnly() {
        openEditor("W27-place", record: "elliptical")
        verifyDefaults("W27-place", enabled: ["place"], disabled: ["pace", "heart", "weather"])
        XCTAssertFalse(item("edition-route").exists)
        XCTAssertEqual(item("edition-status").label, "Atlas Indoor Gym (UI Fixture)")
        toggle("place", route: "W27-place")
        closeEditor()
    }

    func testNoOptionalData() {
        openEditor("W27-empty", record: "rowing-machine")
        verifyDefaults("W27-empty", enabled: [], disabled: ["pace", "heart", "weather"])
        XCTAssertFalse(item("edition-route").exists)
        XCTAssertFalse(item("edition-place").exists)
        XCTAssertEqual(item("edition-status").label, "위치 제외")
        closeEditor()
    }

    func testFormatThemeAndAppearance() {
        openEditor("W28", captureEntry: false)
        let feed = app.buttons["피드 4:5"].firstMatch
        let story = app.buttons["스토리 9:16"].firstMatch
        let light = app.buttons["밝게"].firstMatch
        let dark = app.buttons["어둡게"].firstMatch
        XCTAssertTrue(feed.isSelected)
        XCTAssertTrue(light.isSelected)
        let original = poster()
        let feedWidth = item("edition-image").frame.width
        select(story, picker: "edition-format")
        waitForImageValue("스토리 9:16")
        XCTAssertNotEqual(poster(), original)
        XCTAssertLessThan(item("edition-image").frame.width, feedWidth)
        captureEdition("W28-story")

        let beforeTheme = poster()
        tapWhenVisible("edition-theme")
        let contour = app.buttons["컨투어 아틀라스"].firstMatch
        XCTAssertTrue(contour.waitForExistence(timeout: 5) && contour.isHittable)
        contour.tap()
        waitForImageValue("컨투어 아틀라스")
        XCTAssertNotEqual(poster(), beforeTheme)
        captureEdition("W28-story-contour")

        let beforeDark = poster()
        select(dark, picker: "edition-appearance")
        waitForImageValue("어둡게")
        XCTAssertNotEqual(poster(), beforeDark)
        captureEdition("W28-story-contour-dark")
        select(light, picker: "edition-appearance")
        waitForImageValue("밝게")
        select(feed, picker: "edition-format")
        waitForImageValue("피드 4:5")
        XCTAssertEqual(item("edition-image").frame.width, feedWidth, accuracy: 1)
        closeEditor()
    }

    func testDateAndQR() {
        openEditor("W27", captureEntry: false)
        let initial = item("edition-image").label
        toggle("date", route: "W27")
        XCTAssertEqual(item("edition-image").label, initial)
        toggle("qr", route: "W27")
        XCTAssertEqual(item("edition-image").label, initial)
        closeEditor()
    }

    func testShareAndSaveDestinations() {
        openEditor("W27", captureEntry: false)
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
        waitForImage()
        closeEditor()
    }

    private func openEditor(_ route: String, record: String = "running", captureEntry: Bool = true) {
        let imported = route == "W28"
        let row = imported ? AXID.exerciseRow("mock-workout-running-tempo") : "exercise-row-\(record)"
        let detail = imported ? "healthkit-workout-detail-screen" : "exercise-session-detail-scroll"
        navigateToActivity()
        tapWhenVisible(AXID.activityRecentSeeAll, maxSwipes: 20)
        XCTAssertTrue(item(AXID.exerciseViewScreen).waitForExistence(timeout: 10))
        tapWhenVisible(row, maxSwipes: 20)
        XCTAssertTrue(item(detail).waitForExistence(timeout: 10), detail)
        XCTAssertTrue(item("cardio-atlas-map").waitForExistence(timeout: 10))
        if captureEntry { captureEdition(route) }
        let open = app.buttons["edition-open"].firstMatch
        if open.waitForExistence(timeout: 3), open.isHittable {
            open.tap()
        } else {
            // The unfolded Duo moves secondary inspector actions into its rail menu.
            let more = app.buttons["BottomOverflowBarButtonItem"].firstMatch
            XCTAssertTrue(more.waitForExistence(timeout: 5) && more.isHittable)
            more.tap()
            if captureEntry { captureEdition(route + "-overflow") }
            if open.exists && open.isHittable {
                open.tap()
            } else {
                let share = app.descendants(matching: .any).matching(
                    NSPredicate(format: "label IN %@ AND identifier != %@", ["공유", "Share", "共有"], "cardio-atlas-share")
                ).allElementsBoundByIndex.first { $0.isHittable }
                guard let share else { XCTFail("Missing Share in toolbar menu"); return }
                share.tap()
            }
        }

        waitForImage()
        XCTAssertFalse(item("edition-preview").exists)
        XCTAssertFalse(item("edition-pace").exists)
        for id in ["edition-format", "edition-theme", "edition-appearance", "edition-items",
                   "edition-save", "edition-share"] {
            XCTAssertTrue(item(id).exists, id)
        }
        for id in ["edition-date", "edition-qr"] {
            XCTAssertEqual(item(id).value as? String, "1", id)
        }
        if record == "running" {
            XCTAssertTrue(item("edition-status").label.contains("경로 양 끝 300m씩 제외"))
            XCTAssertEqual(item("edition-image").label.contains("서울숲"), imported)
        }
        assertFitsViewport("edition-image")
        if captureEntry { captureEdition(route + "-editor") }
    }

    private func verifyDefaults(_ route: String, enabled: [String], disabled: [String] = []) {
        reveal("edition-items")
        item("edition-items").tap()
        XCTAssertTrue(item("edition-pace").waitForExistence(timeout: 5))
        for field in enabled + disabled {
            let id = "edition-\(field)"
            if enabled.contains(field) { reveal(id) }
            XCTAssertEqual(item(id).isEnabled, enabled.contains(field), id)
            XCTAssertEqual(item(id).value as? String, enabled.contains(field) ? "1" : "0", id)
        }
        captureEdition(route + "-expanded")
        if !enabled.isEmpty {
            reveal("edition-items")
            item("edition-items").tap()
            XCTAssertTrue(item("edition-pace").waitForNonExistence(timeout: 5))
            item("edition-items").tap()
            XCTAssertTrue(item("edition-pace").waitForExistence(timeout: 5))
        }
    }

    private func toggle(_ field: String, route: String) {
        let id = "edition-\(field)"
        let summary = item("edition-image").label
        let status = item("edition-status").label
        let previousValue = item("edition-image").value as? String
        for enabled in [false, true] {
            reveal(id)
            item(id).tap()
            XCTAssertEqual(item(id).value as? String, enabled ? "1" : "0", id)
            if field != "route" && field != "qr" {
                let format = enabled ? "label == %@" : "exists == true AND label != %@"
                let updated = XCTNSPredicateExpectation(predicate: NSPredicate(format: format, summary),
                                                        object: item("edition-image"))
                XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 15), .completed, id)
            }
            if field == "qr" {
                waitForImageValue("앱 QR 코드 표시", present: enabled)
            }
            if field == "route" || field == "place" {
                let place = route == "W28" ? "서울숲" : "Atlas Indoor Gym (UI Fixture)"
                let expected = field == "route" ? (route == "W28" ? place : "위치 제외")
                    : (route == "W28" ? "경로 양 끝 300m씩 제외" : "위치 제외")
                let updated = XCTNSPredicateExpectation(
                    predicate: NSPredicate(format: "label == %@", enabled ? status : expected),
                    object: item("edition-status")
                )
                XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 15), .completed, id)
            }
            waitForImage()
            if field == "route" || field == "qr" || enabled {
                XCTAssertEqual(item("edition-image").label, summary, id)
            } else {
                XCTAssertNotEqual(item("edition-image").label, summary, id)
            }
            if !enabled {
                if field == "qr" || field == "route" {
                    XCTAssertNotEqual(item("edition-image").value as? String, previousValue, id)
                }
                reveal("edition-image")
                captureEdition("\(route)-\(field)-off")
            }
        }
    }

    private func waitForImageValue(_ text: String, present: Bool = true) {
        let format = present ? "value CONTAINS %@" : "value != nil AND NOT (value CONTAINS %@)"
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: format, text),
                                                    object: item("edition-image"))
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 15), .completed, text)
    }

    private func waitForImage() {
        XCTAssertTrue(item("edition-image").waitForExistence(timeout: 15))
        XCTAssertTrue(item("edition-status").waitForExistence(timeout: 5))
    }

    private func poster() -> Data {
        waitForImage()
        reveal("edition-image")
        return item("edition-image").screenshot().pngRepresentation
    }

    private func reveal(_ identifier: String) {
        let scroll = app.scrollViews.containing(.any, identifier: "edition-image").firstMatch
        XCTAssertTrue(app.revealFullyVisible(identifier, in: scroll), identifier)
    }

    private func select(_ button: XCUIElement, picker: String) {
        reveal(picker)
        XCTAssertTrue(button.isHittable)
        button.tap()
        XCTAssertTrue(button.isSelected)
        waitForImage()
    }

    private func closeEditor() {
        let close = app.buttons["cardio-atlas-destination-close"].firstMatch
        // The compact Duo collapses its navigation bar after scrolling down.
        let scroll = app.scrollViews.containing(.any, identifier: "edition-image").firstMatch
        for _ in 0..<3 where !close.exists || !close.isHittable {
            scroll.swipeDown()
        }
        XCTAssertTrue(close.waitForExistence(timeout: 5) && close.isHittable)
        close.tap()
        XCTAssertTrue(item("edition-image").waitForNonExistence(timeout: 8))
        XCTAssertTrue(item("cardio-atlas-section").exists)
    }

    private func captureEdition(_ name: String) {
        if VisualAudit.isEnabled {
            VisualAudit.capture(name)
        } else {
            addScreenshotAttachment(named: name)
        }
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

    private func assertFitsViewport(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        let frame = item(identifier).frame
        let viewport = app.windows.firstMatch.frame
        XCTAssertGreaterThan(frame.width, 0, identifier, file: file, line: line)
        XCTAssertGreaterThanOrEqual(frame.minX, viewport.minX - 1, identifier, file: file, line: line)
        XCTAssertLessThanOrEqual(frame.maxX, viewport.maxX + 1, identifier, file: file, line: line)
    }
}
