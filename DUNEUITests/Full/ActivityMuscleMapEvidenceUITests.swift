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
        reveal(recoveryEvidence)
        recoveryEvidence.tap()
        let contribution = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "a03-recovery-workout-"
        )).firstMatch
        XCTAssertTrue(contribution.waitForExistence(timeout: 5),
                      "Recovery evidence should list the recorded workout that contributed")
        let description = app.staticTexts["a03-recovery-evidence-description"].firstMatch
        XCTAssertTrue(description.waitForExistence(timeout: 5))
        XCTAssertTrue(description.label.contains("40%"), "The shared fatigue factor should use the current locale")
        reveal(description)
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

    private func openMuscleMap() {
        XCTAssertTrue(element(AXID.activityHeroReadiness).waitForExistence(timeout: 15))
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(AXID.activityMuscleMapDetailLink, maxSwipes: 5))
        element(AXID.activityMuscleMapDetailLink).tap()
        XCTAssertTrue(element(AXID.activityMuscleMapDetailScreen).waitForExistence(timeout: 10))
    }

    private func selectMuscle(_ rawValue: String) {
        let picker = app.buttons["a03-muscle-picker"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        reveal(picker, inMapPane: true)
        picker.tap()
        let labels = ["chest": "Chest", "shoulders": "Shoulders", "calves": "Calves"]
        let option = app.buttons.matching(NSPredicate(
            format: "identifier == %@ OR label == %@", "a03-muscle-option-\(rawValue)", labels[rawValue] ?? rawValue
        )).firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5), "Missing muscle menu option: \(rawValue)")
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
