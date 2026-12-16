@preconcurrency import XCTest

/// Seeded A03 evidence. The same methods run on compact and regular layouts.
@MainActor
final class ActivityMuscleMapEvidenceUITests: SeededUITestBaseCase {
    override var uiScenario: LaunchScenario? { .fatigueRegression }
    override var initialTabSelectionArgument: String? { "train" }
    override var additionalLaunchArguments: [String] {
        ["--ui-a03-volume-evidence", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    func testRecordedVolumeDrillsIntoOriginalSetsAndPreservesSelection() {
        openMuscleMap()
        XCTAssertTrue(app.buttons["a03-volume-period-14"].firstMatch.isSelected,
                      "The redesigned map opens on 14 days")
        addScreenshotAttachment(named: "A03 common normal muscle map")
        VisualAudit.capture("A03 common normal muscle map")

        selectMuscle("chest")
        selectFourteenDays()
        let volume = element("a03-recorded-volume")
        XCTAssertTrue(volume.waitForExistence(timeout: 10))
        let workout = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "a03-volume-workout-"))
            .firstMatch
        XCTAssertTrue(workout.waitForExistence(timeout: 10), "The original chest workout should be listed")
        reveal(workout)
        addScreenshotAttachment(named: "A03 common chest recorded volume 14 days")
        VisualAudit.capture("A03 common chest recorded volume 14 days")
        workout.tap()

        XCTAssertTrue(element("a03-set-record").waitForExistence(timeout: 10),
                      "The workout must open its original completed set rows")
        XCTAssertTrue(element("a03-set-totals").waitForExistence(timeout: 5),
                      "The detail must show set totals")
        addScreenshotAttachment(named: "A03 common original chest set record")
        VisualAudit.capture("A03 common original chest set record")

        returnToMuscleMap()
        XCTAssertTrue(element("a03-recorded-volume").waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["a03-volume-period-14"].firstMatch.isSelected,
                      "Returning from a workout must keep the 14-day period")
        XCTAssertEqual(app.buttons["a03-muscle-picker"].firstMatch.label, "Chest",
                       "Returning from a workout must keep the selected muscle")
        XCTAssertTrue(workout.waitForExistence(timeout: 5),
                      "Returning from a workout must keep the chest selection")
        let recoveryEvidence = app.buttons["a03-recovery-evidence"].firstMatch
        XCTAssertTrue(recoveryEvidence.waitForExistence(timeout: 5),
                      "The recovery explanation remains available")
        reveal(recoveryEvidence, inMapPane: true)
        recoveryEvidence.tap()
        let contribution = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "a03-recovery-workout-"
        )).firstMatch
        XCTAssertTrue(contribution.waitForExistence(timeout: 5),
                      "Recovery evidence should list the recorded workout that contributed")
        let description = app.staticTexts["a03-recovery-evidence-description"].firstMatch
        XCTAssertTrue(description.waitForExistence(timeout: 5))
        XCTAssertTrue(description.label.contains("40%"), "The shared fatigue factor should use the current locale")
        reveal(description, inMapPane: true)
        addScreenshotAttachment(named: "A03 expanded recovery evidence")
        VisualAudit.capture("A03 expanded recovery evidence")
    }

    func testRecordedVolumeShowsUnweightedAndNoOriginalStates() {
        openMuscleMap()
        selectMuscle("shoulders")
        selectFourteenDays()
        let workout = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "a03-volume-workout-"))
            .firstMatch
        XCTAssertTrue(workout.waitForExistence(timeout: 10),
                      "A weightless original workout must remain visible")
        reveal(workout)
        addScreenshotAttachment(named: "A03 iPhone unweighted recorded volume")
        VisualAudit.capture("A03 iPhone unweighted recorded volume")
        workout.tap()
        XCTAssertTrue(element("a03-set-record").waitForExistence(timeout: 10))
        XCTAssertTrue(element("a03-set-totals").waitForExistence(timeout: 5))
        addScreenshotAttachment(named: "A03 iPhone original unweighted set record")
        VisualAudit.capture("A03 iPhone original unweighted set record")

        returnToMuscleMap()
        selectMuscle("calves")
        XCTAssertTrue(element("a03-recorded-volume").waitForExistence(timeout: 10))
        XCTAssertTrue(workout.waitForExistence(timeout: 5),
                      "A mapped workout should remain discoverable even when original sets are missing")
        reveal(workout)
        addScreenshotAttachment(named: "A03 iPhone no original workout")
        VisualAudit.capture("A03 iPhone no original workout")
        workout.tap()
        XCTAssertTrue(element("a03-original-unavailable").waitForExistence(timeout: 5),
                      "The detail must explain that the original set records are unavailable")
        addScreenshotAttachment(named: "A03 iPhone original sets unavailable detail")
        VisualAudit.capture("A03 iPhone original sets unavailable detail")
    }

    func testQuadricepsOriginalSetTotalsMatchNormalMapEvidence() {
        openMuscleMap()
        XCTAssertTrue(app.buttons["a03-muscle-picker"].firstMatch.label.contains("Quads"))
        selectFourteenDays()
        let workout = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "a03-volume-workout-"))
            .firstMatch
        XCTAssertTrue(workout.waitForExistence(timeout: 10))
        reveal(workout)
        addScreenshotAttachment(named: "A03 common quadriceps recorded volume")
        VisualAudit.capture("A03 common quadriceps recorded volume")
        workout.tap()
        let totals = element("a03-set-totals")
        XCTAssertTrue(totals.waitForExistence(timeout: 10))
        let totalText = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "2,320")
        ).firstMatch
        XCTAssertTrue(totals.label.contains("2,320") || totalText.waitForExistence(timeout: 5),
                      "80 kg × (10 + 10 + 9) must equal 2,320 kg")
        addScreenshotAttachment(named: "A03 common quadriceps original 2320 kg sets")
        VisualAudit.capture("A03 common quadriceps original 2320 kg sets")
    }

    func testDarkCompactRecordsDiscloseRowsAndAnalysis() {
        var configuration = launchConfiguration
        configuration.additionalArguments += [
            "--ui-a03-compact-records", "--ui-test-theme", "redBreath",
            "--ui-test-style", "dark"
        ]
        launchApp(with: configuration)
        openMuscleMap()
        selectMuscle("calves")

        XCTAssertTrue(app.buttons["a03-volume-period-14"].firstMatch.isSelected)
        let summary = element("a03-workout-summary")
        let duration = element("a03-workout-duration")
        XCTAssertTrue(summary.waitForExistence(timeout: 10))
        XCTAssertTrue(summary.label.contains("4"), "Four mapped calf workouts must count without sets")
        XCTAssertTrue(duration.waitForExistence(timeout: 5))
        XCTAssertTrue(duration.label.contains("35"), "Only valid mapped durations total 35 minutes")
        let noOriginal = element("a03-volume-no-original")
        XCTAssertTrue(noOriginal.waitForExistence(timeout: 5))
        reveal(noOriginal)
        addScreenshotAttachment(named: "A03 dark calf compact three records")
        VisualAudit.capture("A03 dark calf compact three records")

        let workouts = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "a03-volume-workout-"
        ))
        XCTAssertEqual(workouts.count, 3, "The fourth row begins behind More")
        let more = app.buttons["a03-volume-more"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        reveal(more)
        more.tap()
        XCTAssertEqual(workouts.count, 4)
        addScreenshotAttachment(named: "A03 dark calf expanded four records")
        VisualAudit.capture("A03 dark calf expanded four records")

        let lastWorkout = workouts.element(boundBy: 3)
        reveal(lastWorkout)
        lastWorkout.tap()
        XCTAssertTrue(element("a03-original-unavailable").waitForExistence(timeout: 5))
        returnToMuscleMap()
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        XCTAssertEqual(workouts.count, 4, "The disclosure stays expanded when returning from a workout")

        let unmapped = app.buttons["a03-unmapped"].firstMatch
        XCTAssertTrue(unmapped.waitForExistence(timeout: 5))
        XCTAssertEqual(unmapped.value as? String, "Collapsed")
        reveal(unmapped)
        unmapped.tap()
        XCTAssertEqual(unmapped.value as? String, "Expanded")
        addScreenshotAttachment(named: "A03 dark unmapped workout expanded")
        VisualAudit.capture("A03 dark unmapped workout expanded")

        let analysis = app.buttons["a03-analysis"].firstMatch
        XCTAssertTrue(analysis.waitForExistence(timeout: 5))
        XCTAssertEqual(analysis.value as? String, "Collapsed")
        reveal(analysis)
        analysis.tap()
        XCTAssertEqual(analysis.value as? String, "Expanded")
        addScreenshotAttachment(named: "A03 dark full muscle analysis expanded")
        VisualAudit.capture("A03 dark full muscle analysis expanded")
    }

    func testKoreanDarkShowsMapAndCompactVolume() {
        launchKoreanDark()
        addScreenshotAttachment(named: "A03 Korean dark calf muscle map")
        let summary = element("a03-workout-summary")
        XCTAssertTrue(summary.waitForExistence(timeout: 10))
        reveal(summary)
        XCTAssertTrue(summary.label.contains("운동 기록") && summary.label.contains("4"))
        addScreenshotAttachment(named: "A03 Korean dark calf compact volume")
    }

    func testKoreanLargeTextKeepsVolumeAndControlsReachable() {
        launchKoreanDark(largeText: true)
        let retiredEntry = app.buttons["3D 근육맵"].firstMatch
        XCTAssertFalse(retiredEntry.exists)
        let period = app.buttons["a03-volume-period-14"].firstMatch
        XCTAssertTrue(period.waitForExistence(timeout: 10) && period.isSelected)
        reveal(period)
        XCTAssertTrue(app.windows.firstMatch.frame.contains(period.frame))
        addScreenshotAttachment(named: "A03 Korean dark accessibility period controls")
        let more = app.buttons["a03-volume-more"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        reveal(more)
        XCTAssertTrue(more.isHittable && app.windows.firstMatch.frame.contains(more.frame))
        more.tap()
        let workouts = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "a03-volume-workout-"
        ))
        XCTAssertEqual(workouts.count, 4)
        let last = workouts.element(boundBy: 3)
        reveal(last)
        XCTAssertTrue(last.isHittable && app.windows.firstMatch.frame.contains(last.frame))
        addScreenshotAttachment(named: "A03 Korean dark accessibility workout records")
    }

    private func launchKoreanDark(largeText: Bool = false) {
        var configuration = launchConfiguration
        configuration.additionalArguments = [
            "--ui-a03-volume-evidence", "--ui-a03-compact-records", "--ui-test-theme", "redBreath",
            "--ui-test-style", "dark", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"
        ]
        if largeText {
            configuration.additionalArguments += [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
            ]
        }
        launchApp(with: configuration)
        openMuscleMap()
        selectMuscle("calves")
    }

    private func openMuscleMap() {
        XCTAssertTrue(element(AXID.activityHeroReadiness).waitForExistence(timeout: 15))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.activityMuscleMapDetailLink, maxSwipes: 10))
        element(AXID.activityMuscleMapDetailLink).tap()
        XCTAssertTrue(element(AXID.activityMuscleMapDetailScreen).waitForExistence(timeout: 10))
    }

    private func selectMuscle(_ rawValue: String) {
        let picker = app.buttons["a03-muscle-picker"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        reveal(picker, inMapPane: true)
        picker.tap()
        let labels = ["chest": ["Chest", "가슴"], "shoulders": ["Shoulders", "어깨"], "calves": ["Calves", "종아리"]]
        let option = app.buttons.matching(NSPredicate(
            format: "identifier == %@ OR label IN %@", "a03-muscle-option-\(rawValue)", labels[rawValue] ?? [rawValue]
        )).firstMatch
        if !option.isHittable {
            let menu = app.collectionViews.containing(.button, identifier: "a03-muscle-option-chest").firstMatch
            if menu.exists {
                // UIKit replaces offscreen menu rows. Anchor the drag to the app after measuring the menu once.
                let frame = menu.frame
                let start = app.coordinate(withNormalizedOffset: .zero).withOffset(
                    CGVector(dx: frame.midX, dy: frame.minY + min(frame.height / 3, 220))
                )
                let end = start.withOffset(CGVector(dx: 0, dy: -160))
                for _ in 0..<8 where !option.isHittable {
                    start.press(forDuration: 0.05, thenDragTo: end)
                }
            }
        }
        XCTAssertTrue(option.waitForExistence(timeout: 5) && option.isHittable,
                      "Muscle menu option must be reachable: \(rawValue)")
        option.tap()
    }

    private func returnToMuscleMap() {
        let nativeBack = app.navigationBars.buttons.element(boundBy: 0)
        let back = nativeBack.exists ? nativeBack : app.buttons["BackButton"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5) && back.isHittable,
                      "Back to muscle map must be available in the active navigation layout")
        back.tap()
    }

    private func selectFourteenDays() {
        let period = app.buttons["a03-volume-period-14"].firstMatch
        XCTAssertTrue(period.waitForExistence(timeout: 10))
        reveal(period)
        period.tap()
    }

    /// A03's volume controls live in the secondary pane on iPad; the map pane
    /// never moves while revealing a row or control there.
    private func reveal(_ target: XCUIElement, inMapPane: Bool = false) {
        let summary = app.scrollViews["musclemap-detail-summary-scroll"].firstMatch
        let mapPane = app.scrollViews["musclemap-detail-map-scroll"].firstMatch
        let compactMap = app.scrollViews[AXID.activityMuscleMapDetailScreen].firstMatch
        let map = mapPane.exists ? mapPane : compactMap
        let scroll = inMapPane ? map : (summary.exists ? summary : map)
        XCTAssertTrue(app.revealFullyVisible(target.identifier, in: scroll, maxMoves: 12),
                      "A03 control must fit in its own scroll viewport: \(target.identifier)")
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }
}
