@preconcurrency import XCTest
import Vision

@MainActor
final class WatchWorkoutLiveActivityUITests: UITestBaseCase {
    // These tests inspect SpringBoard, so the app-navigation setup in the base
    // class is deliberately skipped. The base teardown still ends the app.
    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testRunningNotificationCenterPresentation() {
        captureNotificationCenter(
            phase: "running", expectedStatuses: ["Workout", "운동", "ワークアウト"],
            activityType: "running"
        )
    }

    func testCyclingNotificationCenterPresentation() {
        captureNotificationCenter(
            phase: "running", expectedStatuses: ["Workout", "운동", "ワークアウト"],
            activityType: "cycling",
            exerciseName: "Outdoor Cycle", evidenceName: "cycling"
        )
    }

    func testPausedNotificationCenterPresentation() {
        captureNotificationCenter(
            phase: "paused", expectedStatuses: ["Paused", "일시 정지", "一時停止"],
            activityType: "running"
        )
    }

    func testStaleNotificationCenterHidesOutdatedMetrics() {
        captureNotificationCenter(
            phase: "stale", expectedStatuses: ["Waiting for Watch", "Watch 연결 대기", "Watchとの接続待ち"],
            activityType: "running"
        )
    }

    func testLongStrengthNameNotificationCenterPresentation() {
        captureNotificationCenter(
            phase: "running",
            expectedStatuses: ["Workout", "운동", "ワークアウト"],
            activityType: "traditionalStrengthTraining",
            exerciseName: "체스트 프레스 머신 · 플레이트 로드",
            evidenceName: "strength-long-name"
        )
    }

    func testGoldCardioDistancePresentation() {
        captureNotificationCenter(
            phase: "running", expectedStatuses: ["Workout", "운동", "ワークアウト"],
            activityType: "running", evidenceName: "gold-cardio-distance",
            metric: "distance", style: "goldImpact", theme: "evergreen", expectedPrimaryFragments: ["1.2", "km"]
        )
    }

    func testZeroDistanceIsPresentedAsARealValue() {
        captureNotificationCenter(
            phase: "running", expectedStatuses: ["Workout", "운동", "ワークアウト"],
            activityType: "running", evidenceName: "gold-cardio-zero-distance",
            metric: "distance", style: "goldImpact",
            fixtureArguments: ["--ui-watch-live-activity-zero-distance"],
            expectedPrimaryFragments: ["0"]
        )
    }

    func testUnsupportedDistanceFallsBackToElapsedTime() {
        captureNotificationCenter(
            phase: "running", expectedStatuses: ["Workout", "운동", "ワークアウト"],
            activityType: "running", evidenceName: "gold-cardio-no-distance",
            metric: "distance", style: "goldImpact",
            fixtureArguments: ["--ui-watch-live-activity-no-distance"],
            expectedPrimaryFragments: [":"], absentMetricIdentifier: "watch-workout-distance"
        )
    }

    func testGoldStrengthCurrentWeightPresentation() {
        captureNotificationCenter(
            phase: "running", expectedStatuses: ["Workout", "운동", "ワークアウト"],
            activityType: "traditionalStrengthTraining", exerciseName: "Strength Training",
            evidenceName: "gold-strength-weight", metric: "weight", style: "goldImpact",
            expectedPrimaryFragments: ["60", "kg"], expectsWeight: true
        )
    }

    func testMissingCurrentWeightFallsBackToElapsedTime() {
        captureNotificationCenter(
            phase: "running", expectedStatuses: ["Workout", "운동", "ワークアウト"],
            activityType: "traditionalStrengthTraining", exerciseName: "Strength Training",
            evidenceName: "gold-strength-no-weight", metric: "weight", style: "goldImpact",
            fixtureArguments: ["--ui-watch-live-activity-missing-weight"],
            expectedPrimaryFragments: [":"], expectsWeight: false
        )
    }

    func testZeroCurrentWeightIsPresentedAsARealValue() {
        captureNotificationCenter(
            phase: "running", expectedStatuses: ["Workout", "운동", "ワークアウト"],
            activityType: "traditionalStrengthTraining", exerciseName: "Strength Training",
            evidenceName: "gold-strength-zero-weight", metric: "weight", style: "goldImpact",
            fixtureArguments: ["--ui-watch-live-activity-zero-weight"],
            expectedPrimaryFragments: ["0", "kg"], expectsWeight: true
        )
    }

    func testStandardHeartRatePresentation() {
        captureNotificationCenter(
            phase: "running", expectedStatuses: ["Workout", "운동", "ワークアウト"],
            activityType: "running", evidenceName: "standard-heart-rate",
            metric: "heartRate", style: "standard", expectedPrimaryFragments: ["142", "bpm"]
        )
    }

    func testPausedGoldStrengthKeepsSelectedWeight() {
        captureNotificationCenter(
            phase: "paused", expectedStatuses: ["Paused", "일시 정지", "一時停止"],
            activityType: "traditionalStrengthTraining", exerciseName: "Strength Training",
            evidenceName: "paused-gold-strength-weight", metric: "weight", style: "goldImpact",
            expectedPrimaryFragments: ["60", "kg"], expectsWeight: true
        )
    }

    func testStaleGoldDistanceHidesSelectedAndSecondaryMetrics() {
        captureNotificationCenter(
            phase: "stale", expectedStatuses: ["Waiting for Watch", "Watch 연결 대기", "Watchとの接続待ち"],
            activityType: "running", evidenceName: "stale-gold-cardio-distance",
            metric: "distance", style: "goldImpact"
        )
    }

    private func captureNotificationCenter(
        phase: String,
        expectedStatuses: [String],
        activityType: String,
        exerciseName: String = "Outdoor Run",
        evidenceName: String? = nil,
        metric: String = "elapsedTime",
        style: String = "goldImpact",
        theme: String = "desertWarm",
        fixtureArguments: [String] = [],
        expectedPrimaryFragments: [String] = [],
        expectsWeight: Bool? = nil,
        absentMetricIdentifier: String? = nil
    ) {
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "--ui-watch-live-activity", phase,
            "--ui-watch-live-activity-name", exerciseName,
            "--ui-watch-live-activity-type", activityType,
            "--ui-watch-live-activity-metric", metric,
            "--ui-watch-live-activity-style", style,
            "--ui-test-theme", theme,
            "--ui-test-style", "dark",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        configuration.additionalArguments += fixtureArguments
        launchApp(with: configuration)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))

        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        // Pull from the left side of the status bar, away from Dynamic Island.
        let top = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.01))
        let bottom = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.72))
        top.press(forDuration: 0.05, thenDragTo: bottom)

        let title = springboard.staticTexts["watch-workout-title"].firstMatch
        let didFindTitle = title.waitForExistence(timeout: 15)
        // Extensions use SpringBoard's language, independent of the app launch locale.
        let allow = springboard.buttons.matching(NSPredicate(format: "label IN %@", ["Allow", "허용", "許可"])).firstMatch
        if allow.waitForExistence(timeout: 2) { allow.tap() }

        // SpringBoard's list cell can also contain its permission prompt.
        // Measure and capture the actual ActivityKit surface inside that cell.
        let activity = springboard.otherElements.matching(identifier: "activity-content-view").allElementsBoundByIndex
            .filter { $0.frame.contains(title.frame) }
            .min { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
        if phase == "stale", let activity {
            let waiting = activity.descendants(matching: .any)
                .matching(NSPredicate(format: "label IN %@", expectedStatuses)).firstMatch
            XCTAssertTrue(waiting.waitForExistence(timeout: 25), "The system should transition to its stale presentation")
        }
        let hierarchy = springboard.debugDescription
        attachEvidence(phase: evidenceName ?? phase, hierarchy: hierarchy, activity: activity)

        XCTAssertTrue(didFindTitle, "SpringBoard should display the seeded workout")
        XCTAssertTrue(hierarchy.contains(exerciseName), "Workout title should appear in system UI")
        XCTAssertTrue(expectedStatuses.contains(where: hierarchy.contains), "Localized workout status should appear in system UI")
        if let activity {
            XCTAssertTrue(springboard.windows.firstMatch.frame.contains(activity.frame),
                          "The complete Live Activity must fit in the system viewport")
            XCTAssertGreaterThanOrEqual(title.frame.minY - activity.frame.minY, 14,
                                        "The header needs breathing room above it")
            // The header icon is decorative for VoiceOver. Verify its glyph visually
            // in the attachment; snapshot unit tests cover symbol selection.
            let brand = activity.staticTexts["watch-workout-brand"].firstMatch
            XCTAssertTrue(brand.exists, "The Live Activity should identify DUNE")
            if brand.exists {
                XCTAssertEqual(brand.label, "DUNE")
                XCTAssertTrue(activity.frame.contains(brand.frame), "The DUNE wordmark must fit inside the activity")
            }
            let activityHierarchy = activity.debugDescription
            if phase == "stale" {
                for identifier in ["watch-workout-primary-metric", "watch-workout-weight", "watch-workout-elapsed", "watch-workout-heart-rate", "watch-workout-calories", "watch-workout-distance"] {
                    XCTAssertFalse(activity.descendants(matching: .any)[identifier].firstMatch.exists,
                                   "Outdated \(identifier) must be hidden")
                }
            } else {
                XCTAssertTrue(activityHierarchy.contains("142"), "Heart rate should appear in system UI")
                XCTAssertTrue(activityHierarchy.contains("86"), "Active calories should appear in system UI")
                for identifier in ["watch-workout-elapsed", "watch-workout-heart-rate", "watch-workout-calories"] {
                    let element = activity.descendants(matching: .any)[identifier].firstMatch
                    XCTAssertTrue(element.exists, "The system should expose \(identifier)")
                    if element.exists {
                        XCTAssertTrue(activity.frame.contains(element.frame), "\(identifier) must fit inside the activity")
                        if identifier != "watch-workout-elapsed" {
                            XCTAssertGreaterThanOrEqual(activity.frame.maxY - element.frame.maxY, 14,
                                                        "The bottom metrics need breathing room below them")
                        }
                    }
                }
                let primary = activity.descendants(matching: .any)["watch-workout-primary-metric"].firstMatch
                XCTAssertTrue(primary.exists, "The system should expose the selected primary metric")
                if primary.exists {
                    XCTAssertTrue(activity.frame.contains(primary.frame), "The selected metric must fit inside the activity")
                    let accessibleText = ([primary] + primary.descendants(matching: .any).allElementsBoundByIndex)
                        .map { "\($0.label) \($0.value ?? "")" }.joined(separator: " ")
                    for fragment in expectedPrimaryFragments {
                        XCTAssertTrue(accessibleText.contains(fragment), "Primary metric should expose \(fragment): \(accessibleText)")
                    }
                }
                if let expectsWeight {
                    let weight = activity.descendants(matching: .any)["watch-workout-weight"].firstMatch
                    XCTAssertEqual(weight.exists, expectsWeight, "Only a current set weight should be exposed")
                }
                if let absentMetricIdentifier {
                    XCTAssertFalse(activity.descendants(matching: .any)[absentMetricIdentifier].firstMatch.exists,
                                   "Unavailable metric \(absentMetricIdentifier) must be hidden")
                }
            }
        }
    }

    private func attachEvidence(phase: String, hierarchy: String, activity: XCUIElement?) {
        let hierarchyAttachment = XCTAttachment(string: hierarchy)
        hierarchyAttachment.name = "WLA01-\(phase)-springboard-hierarchy"
        hierarchyAttachment.lifetime = .keepAlways
        add(hierarchyAttachment)

        // Capture only our Live Activity; unrelated notifications may exist on the simulator.
        XCTAssertNotNil(activity, "The system should expose the workout activity container")
        if let activity {
            let screenshot = XCTAttachment(screenshot: activity.screenshot())
            screenshot.name = "WLA01-\(phase)-notification-center"
            screenshot.lifetime = .keepAlways
            add(screenshot)
        }

    }
}

@MainActor
final class SystemWidgetDesignTests: UITestBaseCase {
    override var shouldSeedMockData: Bool { true }
    override var additionalLaunchArguments: [String] {
        Self.widgetLaunchArguments(theme: "desertWarm")
    }

    nonisolated private static func widgetLaunchArguments(theme: String) -> [String] {
        [
            "--ui-test-theme", theme, "--ui-test-style", "light",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
    }

    func testSystemDUNETodayWidgetFamilies() throws {
        try captureSystemWidgets()
    }

    func testRedBreathSystemWidgetFamilies() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments = Self.widgetLaunchArguments(theme: "redBreath")
        launchApp(with: configuration)
        try captureSystemWidgets()
    }

    func testNacreSystemWidgetFamilies() throws {
        var configuration = launchConfiguration
        configuration.additionalArguments = Self.widgetLaunchArguments(theme: "nacre")
        launchApp(with: configuration)
        try captureSystemWidgets()
    }

    private func captureSystemWidgets() throws {
        // WidgetKit gallery uses its own preview snapshot. Score calculation in
        // unrelated tabs is not a prerequisite for inspecting that native host.
        XCTAssertTrue(app.hasPrimaryNavigation(timeout: 8))
        dismissIconConfirmation()

        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        func attachHierarchy(_ stage: String) {
            let attachment = XCTAttachment(string: springboard.debugDescription)
            attachment.name = "DUNE widget system hierarchy - \(stage)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        func visible(_ labels: [String]) -> XCUIElement? {
            let predicate = NSPredicate(format: "label IN %@", labels + labels.map { " " + $0 })
            let element = springboard.descendants(matching: .any).matching(predicate).firstMatch
            return element.exists && element.isHittable ? element : nil
        }
        func advanceGallery() {
            // The regular-width gallery uses its page control for size selection.
            // The left-side Home Screen page control belongs to SpringBoard itself.
            if springboard.frame.width >= 700,
               let pages = springboard.pageIndicators.allElementsBoundByIndex.first(where: {
                   $0.isHittable && $0.identifier != "Page control" && $0.frame.width > 100
               }),
               let value = pages.value as? String {
                let numbers = value.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
                if numbers.count == 2 {
                    let current = min(numbers[0], numbers[1])
                    let count = max(numbers[0], numbers[1])
                    // UIKit's gallery page indicators use an 18-point center-to-center pitch.
                    let offset = (CGFloat(current) - CGFloat(count - 1) / 2) * 18
                    pages.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                        .withOffset(CGVector(dx: offset, dy: 0)).tap()
                    return
                }
            }
            let widget = springboard.buttons.matching(
                NSPredicate(format: "label CONTAINS %@ AND (value CONTAINS[c] %@ OR value CONTAINS %@ OR value CONTAINS %@)",
                            "DUNE", "widget", "위젯", "ウィジェット")
            ).allElementsBoundByIndex.first(where: { $0.isHittable })
            guard let widget else { return }
            let host = widget.frame
            let scroller = springboard.scrollViews.allElementsBoundByIndex
                .filter { $0.frame.contains(host) && $0.frame.width >= host.width }
                .min { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
            guard let scroller else { return }
            let start = scroller.coordinate(withNormalizedOffset: CGVector(dx: 0.80, dy: 0.52))
            let end = scroller.coordinate(withNormalizedOffset: CGVector(dx: 0.20, dy: 0.52))
            start.press(forDuration: 0.05, thenDragTo: end)
        }

        // A newly installed app can live only in App Library. Editing the Home
        // Screen is a system action shared by every placed app icon.
        if springboard.searchFields["dewey-search-field"].firstMatch.exists {
            XCUIDevice.shared.press(.home)
        }
        let homeIcons = springboard.descendants(matching: .icon)
        let preferred = homeIcons.matching(NSPredicate(format: "label IN %@", ["Settings", "설정", "設定", "Calendar", "캘린더", "カレンダー"])).allElementsBoundByIndex
        if let icon = (preferred + homeIcons.allElementsBoundByIndex).first(where: { $0.isHittable }) {
            icon.press(forDuration: 1.3)
        } else {
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.78)).press(forDuration: 1.5)
        }
        if let editHome = visible(["Edit Home Screen", "홈 화면 편집", "ホーム画面を編集"]) {
            editHome.tap()
        } else if visible(["Edit", "편집", "編集", "Add Widget", "위젯 추가", "ウィジェットを追加"]) == nil {
            attachHierarchy("icon-context-menu")
            XCTFail("Edit Home Screen action unavailable")
            return
        }
        if visible(["Add Widget", "Add Widgets", "위젯 추가", "ウィジェットを追加"]) == nil,
           let edit = visible(["Edit", "편집", "編集"]) { edit.tap() }
        guard let addWidget = visible(["Add Widget", "Add Widgets", "위젯 추가", "ウィジェットを追加"]) else {
            attachHierarchy("home-edit-mode")
            XCTFail("Add Widget control unavailable")
            return
        }
        addWidget.tap()

        // Search only the system gallery. DUNE Today is the StaticConfiguration
        // display name; DUNE is the app/category name. Do not select the separate
        // configurable Single Metric widget.
        let search = springboard.searchFields.firstMatch
        if search.waitForExistence(timeout: 3) && search.isHittable { search.tap(); search.typeText("DUNE") }
        let category = springboard.cells.matching(NSPredicate(format: "label IN %@", ["DUNE", "DUNE 듄"])).firstMatch
        if category.waitForExistence(timeout: 5) && category.isHittable {
            category.tap()
        } else if let today = visible(["DUNE Today", "오늘의 DUNE", "今日のDUNE"]) {
            today.tap()
        } else {
            attachHierarchy("widget-gallery-search")
            XCTFail("DUNE widget gallery entry unavailable")
            return
        }
        guard visible(["DUNE Today", "오늘의 DUNE", "今日のDUNE"]) != nil ||
              springboard.descendants(matching: .any)["widget-small-root"].firstMatch.exists else {
            attachHierarchy("dune-gallery")
            XCTFail("DUNE Today gallery not identifiable; inspect system hierarchy")
            return
        }

        // SpringBoard exposes the real widget as a native host button. WidgetKit
        // does not expose the extension's internal IDs in this OS gallery.
        let todayTitles = ["DUNE Today", "오늘의 DUNE", "今日のDUNE"]
        let sizes = ["small": ["Small", "작게", "小"],
                     "medium": ["Medium", "중간", "中"],
                     "large": ["Large", "크게", "大"]]
        func widget(_ family: String, titles: [String]) -> XCUIElement? {
            let title = NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@ OR label CONTAINS %@",
                                    titles[0], titles[1], titles[2])
            let values = sizes[family] ?? []
            let size = NSPredicate(format: "value CONTAINS[c] %@ OR value CONTAINS[c] %@ OR value CONTAINS[c] %@",
                                   values[0], values[1], values[2])
            let query = springboard.descendants(matching: .any)
                .matching(NSCompoundPredicate(andPredicateWithSubpredicates: [title, size])).firstMatch
            if query.exists && query.isHittable { return query }
            return nil
        }
        func galleryScoreIsVisible(_ host: XCUIElement) -> Bool {
            guard let cgImage = host.screenshot().image.cgImage else { return false }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false
            request.recognitionLanguages = ["en-US", "ko-KR"]
            guard (try? VNImageRequestHandler(cgImage: cgImage).perform([request])) != nil else { return false }
            return request.results?.contains { observation in
                observation.topCandidates(1).first?.string.contains("54") == true
            } == true
        }
        // Gallery snapshots render the production provider's standard placeholder.
        for family in ["small", "medium", "large"] {
            for _ in 0..<3 where widget(family, titles: todayTitles) == nil { advanceGallery() }
            let root = try XCTUnwrap(widget(family, titles: todayTitles), "The native Today \(family) widget host should be visible")
            XCTAssertTrue(springboard.windows.firstMatch.frame.contains(root.frame),
                          "The entire \(family) widget must fit in the gallery viewport")
            if family == "small" { XCTAssertEqual(root.frame.width, root.frame.height, accuracy: 5) }
            if family == "medium" { XCTAssertGreaterThan(root.frame.width, root.frame.height * 1.5) }
            if family == "large" { XCTAssertGreaterThan(root.frame.height, 250) }
            let shot = XCTAttachment(screenshot: root.screenshot())
            shot.name = "DUNE Today system widget \(family) gallery"
            shot.lifetime = .keepAlways
            add(shot)
            attachHierarchy("gallery-\(family)")
        }

        // Other DUNE kinds live in the same app gallery. Scroll its native
        // collection, then inspect each actual extension host by title and size.
        let kinds: [(name: String, titles: [String], families: [String])] = [
            ("Score", ["DUNE Score", "DUNE 점수", "DUNEスコア"], ["small", "medium"]),
            ("Plan", ["DUNE Workout Plan", "DUNE 운동표", "DUNE ワークアウト計画"], ["small", "medium"])
        ]
        for kind in kinds {
            for family in kind.families {
                for _ in 0..<9 where widget(family, titles: kind.titles) == nil { advanceGallery() }
                guard let root = widget(family, titles: kind.titles) else {
                    attachHierarchy("gallery-\(kind.name.lowercased())-\(family)-missing")
                    XCTFail("The native DUNE \(kind.name) \(family) widget host should be visible")
                    return
                }
                XCTAssertTrue(springboard.windows.firstMatch.frame.contains(root.frame),
                              "DUNE \(kind.name) \(family) must fit in the gallery viewport")
                if family == "small" { XCTAssertEqual(root.frame.width, root.frame.height, accuracy: 5) }
                if family == "medium" { XCTAssertGreaterThan(root.frame.width, root.frame.height * 1.5) }
                if kind.name == "Score" {
                    // The host becomes hittable before an AppIntent gallery snapshot finishes rendering.
                    let deadline = Date.now.addingTimeInterval(12)
                    var rendered = galleryScoreIsVisible(root)
                    while !rendered && Date.now < deadline {
                        RunLoop.current.run(until: Date.now.addingTimeInterval(0.5))
                        rendered = galleryScoreIsVisible(root)
                    }
                    if !rendered {
                        let placeholder = XCTAttachment(screenshot: root.screenshot())
                        placeholder.name = "Score gallery without visible sample"
                        placeholder.lifetime = .keepAlways
                        add(placeholder)
                        XCTFail("The system gallery should render its fixed sample score")
                        return
                    }
                }
                let shot = XCTAttachment(screenshot: root.screenshot())
                shot.name = "DUNE \(kind.name) system widget \(family) gallery"
                shot.lifetime = .keepAlways
                add(shot)
                attachHierarchy("gallery-\(kind.name.lowercased())-\(family)")
            }
        }

        // The gallery renders all three real extension families above. Home
        // placement uses a different SpringBoard AX contract and is tracked as
        // unverified rather than expanding this family-layout regression.
        XCUIDevice.shared.press(.home)
    }
}
