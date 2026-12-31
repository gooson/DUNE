import Foundation
import SwiftData
#if DEBUG
import UIKit
#endif

enum UITestSeedScenario: String {
    case empty = "empty"
    case defaultSeeded = "default-seeded"
    case activityExerciseSeeded = "activity-exercise-seeded"
    case notificationRoutingSeeded = "notification-routing-seeded"
    case fatigueRegression = "fatigue-regression"

    static func current(arguments: [String] = ProcessInfo.processInfo.arguments) -> UITestSeedScenario {
        guard let index = arguments.firstIndex(of: "--ui-scenario"),
              arguments.indices.contains(index + 1) else {
            return arguments.contains("--seed-mock") ? .defaultSeeded : .empty
        }
        return UITestSeedScenario(rawValue: arguments[index + 1])
            ?? (arguments.contains("--seed-mock") ? .defaultSeeded : .empty)
    }
}

#if DEBUG
/// Seeds mock SwiftData records for UI testing when launched with "--seed-mock".
enum TestDataSeeder {
    private static let forceCloudSyncConsentArgument = "--ui-force-cloud-sync-consent"

    /// Called only for the dedicated, in-memory InBody history UI test store.
    /// Unlike the general fixture seeder, this does not change user defaults.
    @MainActor
    static func seedInBodyHistory(into context: ModelContext) throws {
        let calendar = Calendar.current
        guard let latestDate = calendar.date(from: DateComponents(year: 2024, month: 12, day: 3, hour: 10)),
              let manualDate = calendar.date(byAdding: .hour, value: -1, to: latestDate) else {
            throw InBodyImportError.invalidMeasurement
        }
        let newestID = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
        try context.transaction {
            for index in 0..<119 {
                guard let date = calendar.date(byAdding: .day, value: -index, to: latestDate) else { continue }
                let weight = index == 0 ? 72.3 : 72.3 + Double(index % 13) * 0.1
                let fat = index == 0 ? 20.2 : 20.2 + Double(index % 7) * 0.1
                let lean = index == 0 ? 57.7 : weight - (weight * fat / 100)
                var measurement = InBodyMeasurement(date: date, values: [
                    .weight: weight, .bodyFatPercentage: fat, .leanBodyMass: lean,
                    .bodyMassIndex: index == 0 ? 23.8 : 23.1 + Double(index % 9) * 0.1,
                    .skeletalMuscleMass: 32.1 + Double(index % 5) * 0.1,
                    .bodyFatMass: 14.6 + Double(index % 6) * 0.1, .score: Double(82 - index % 7)
                ])
                if index == 0 {
                    measurement.values.merge([.totalBodyWater: 42.1, .protein: 11.6, .minerals: 4,
                                              .basalMetabolicRate: 1623, .recommendedCalorieIntake: 2435,
                                              .height: 175, .targetWeight: 70, .weightControl: -2.3,
                                              .fatControl: -3, .muscleControl: 0.7]) { _, new in new }
                    measurement.ranges[.weight] = InBodyReferenceRange(lower: 59, upper: 80)
                    measurement.ranges[.skeletalMuscleMass] = InBodyReferenceRange(lower: 29, upper: 36)
                    measurement.bmiGrade = .standard
                    measurement.bodyFatGrade = .above
                    measurement.muscleGrades = [.rightArm: .above, .leftArm: .standard, .trunk: .standard, .rightLeg: .standard, .leftLeg: .below]
                    measurement.fatGrades = [.rightArm: .standard, .leftArm: .above, .trunk: .above, .rightLeg: .standard, .leftLeg: .below]
                    measurement.regionalMuscleMass = [.rightArm: 3.4, .leftArm: 3.2, .trunk: 26, .rightLeg: 9.2, .leftLeg: 9.1]
                    measurement.regionalFatMass = [.rightArm: 0.9, .leftArm: 1.0, .trunk: 6.3, .rightLeg: 2.1, .leftLeg: 2.2]
                    measurement.regionalWaterRatio = [.rightArm: 0.38, .leftArm: 0.375, .trunk: 0.376]
                    measurement.csvValues = [.intracellularWater: 26.1, .extracellularWater: 16, .extracellularWaterRatio: 0.38,
                                             .upperLowerBalance: 0, .upperLeftRightBalance: 1, .lowerLeftRightBalance: 0]
                    for region in InBodyRegion.allCases {
                        let value = region == .trunk ? 26.0 : 280.0
                        measurement.impedance[InBodyMeasurement.impedanceKey(frequency: 20, region: region)] = value
                        measurement.impedance[InBodyMeasurement.impedanceKey(frequency: 100, region: region)] = value * 0.88
                    }
                    measurement.exerciseCalories = ["walking": 147, "running": 374, "cycling": 221, "boxing": 342, "yoga": 147, "swimming": 258]
                    measurement.deviceModel = "InBody270"
                }
                let body = BodyCompositionRecord(date: date, weight: weight, bodyFatPercentage: fat, muscleMass: lean)
                context.insert(body)
                let report = try InBodyMeasurementRecord(id: index == 0 ? newestID : UUID(), bodyRecordID: body.id,
                    measurement: measurement, source: .csv, syncState: index == 0 ? .synced : .notRequested, ownsBodyRecord: true)
                context.insert(report)
            }
            context.insert(BodyCompositionRecord(date: manualDate, weight: 71.9, memo: "Synthetic manual measurement"))
        }
    }
    static let activityExerciseMockWorkoutID = "ui-test-activity-workout-running"
    static let activityExerciseMissingWorkoutID = "ui-test-activity-workout-missing"
    static let activityExerciseCategoryID = "11111111-1111-4111-8111-111111111111"
    static let activityExerciseSingleTemplateID = "22222222-2222-4222-8222-222222222222"
    static let activityExerciseMultiTemplateID = "33333333-3333-4333-8333-333333333333"
    static let w15CompletedEntryID = "a1500000-0000-4000-8000-000000000001"
    static let w15PendingEntryID = "a1500000-0000-4000-8000-000000000002"
    static let w15SecondPendingEntryID = "a1500000-0000-4000-8000-000000000003"
    static let w15RestEntryID = "a1500000-0000-4000-8000-000000000004"
    static let w15CompletedRecordID = "a1500000-0000-4000-8000-000000000011"
    static let w15SeparateRecordID = "a1500000-0000-4000-8000-000000000012"
    static let w15RestDayRecordID = "a1500000-0000-4000-8000-000000000013"
    static let timelineMorningRecordID = "d1600000-0000-4000-8000-000000000011"
    static let timelineAfternoonRecordID = "d1600000-0000-4000-8000-000000000012"
    static let timelinePastRecordID = "d1600000-0000-4000-8000-000000000013"
    static let timelineCompletedPlanID = "d1600000-0000-4000-8000-000000000021"
    static let timelinePendingPlanID = "d1600000-0000-4000-8000-000000000022"
    static let timelineNextPlanID = "d1600000-0000-4000-8000-000000000023"
    static let timelineWaterLogID = "d1600000-0000-4000-8000-000000000031"

    private static let watchReflectionRecordID = UUID(uuidString: "CCCCCCCC-CCCC-4CCC-8CCC-CCCCCCCCCCC1")!
    private static let watchReflectionWorkoutID = "CCCCCCCC-CCCC-4CCC-8CCC-CCCCCCCCCCC2"

    private static var usesWatchReflectionFixture: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("--uitesting") && arguments.contains("--seed-mock")
            && arguments.contains("--ui-watch-reflection-fixture")
    }

    @MainActor
    static func seed(into context: ModelContext, scenario: UITestSeedScenario = .defaultSeeded) {
        resetUserDefaults()
        defer {
            FormCoachUITestFixture.seedIfRequested(context: context)
            if ProcessInfo.processInfo.arguments.contains("--ui-test-badge-universe") {
                seedBadgeUniverseHistory(into: context)
            }
        }
        if ProcessInfo.processInfo.arguments.contains("--ui-cardio-detail-reset") {
            for sport in [CardioDetailSport.running, .cycling, .stairs] {
                UserDefaults.standard.removeObject(forKey: sport.preferenceKey)
            }
        }
        if ProcessInfo.processInfo.arguments.contains("--ui-design-map-one-set") {
            WorkoutSettingsStore.shared.setCount = 1
        }
        configureSimulatorAdvancedMockData(for: scenario)
        if ProcessInfo.processInfo.arguments.contains("--ui-workout-name-audit") {
            for (suffix, title) in [
                ("running", "Running"), ("machine", "Stair Climbing"),
                ("stairs", "Stair Stepper"), ("custom", "My Bench Press")
            ] {
                WorkoutTypeCorrectionStore.shared.setCorrectedTitle(title, for: "ui-name-audit-\(suffix)")
            }
        }

        if ProcessInfo.processInfo.arguments.contains("--ui-readiness-record-progress") {
            seedSharedHealthSnapshot(into: context, snapshot: readinessRecordProgressSnapshot())
            do {
                try context.save()
            } catch {
                assertionFailure("Failed to save readiness record-progress fixture: \(error)")
            }
        }

        switch scenario {
        case .empty:
            return
        case .defaultSeeded, .notificationRoutingSeeded:
            seedDefaultRecords(into: context, scenario: scenario)
        case .activityExerciseSeeded:
            seedDefaultRecords(into: context)
            seedActivityExerciseFixtures(into: context)
            if usesWatchReflectionFixture { seedWatchReflectionFixture(into: context) }
            if ProcessInfo.processInfo.arguments.contains("--ui-cardio-detail-fixture") {
                let arguments = ProcessInfo.processInfo.arguments
                let stairFloorFixture = arguments.contains("--ui-cardio-stair-floor-fixture")
                let linkedFixtureID = arguments.firstIndex(of: "--ui-cardio-stair-floor-linked")
                    .flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
                let record = ExerciseRecord(
                    date: Date().addingTimeInterval(-600), exerciseType: "Cardio Detail Stairs",
                    duration: 390, calories: 54, floorsAscended: stairFloorFixture ? nil : 18,
                    cardioMachineLevelAverage: 6.5,
                    cardioMachineLevelMax: 8, cardioMachineLevelChanges: [
                        CardioMachineLevelChange(elapsedSeconds: 0, level: 5),
                        CardioMachineLevelChange(elapsedSeconds: 180, level: 8)
                    ].compactMap { $0 },
                    healthKitWorkoutID: linkedFixtureID, exerciseDefinitionID: "stair-climber"
                )
                if stairFloorFixture { record.stairFloorEstimate = 80 }
                context.insert(record)
                if arguments.contains("--ui-running-history-fixture") {
                    let local = ExerciseRecord(date: Date().addingTimeInterval(-120 * 86_400),
                                               exerciseType: "running", duration: 1_800, distance: 5)
                    local.id = UUID(uuidString: "A2700000-0000-4000-8000-000000000001")!
                    context.insert(local)
                    let duplicate = ExerciseRecord(date: Date().addingTimeInterval(-86_400),
                                                   exerciseType: "running", duration: 2_880, distance: 10.2,
                                                   healthKitWorkoutID: "mock-workout-running-tempo")
                    duplicate.id = UUID(uuidString: "A2700000-0000-4000-8000-000000000002")!
                    if arguments.contains("--ui-running-history-edge-fixture") {
                        let intervals = ExerciseRecord(date: Date().addingTimeInterval(-60 * 86_400),
                                                       exerciseType: "Long Tempo", duration: 0,
                                                       exerciseDefinitionID: "legacy-running")
                        intervals.id = UUID(uuidString: "A2700000-0000-4000-8000-000000000003")!
                        intervals.sets = [WorkoutSet(setNumber: 1, duration: 600, distance: 2, isCompleted: true),
                                          WorkoutSet(setNumber: 2, duration: 900, distance: 3, isCompleted: true)]
                        context.insert(intervals)
                        let olderLinked = ExerciseRecord(date: Date().addingTimeInterval(-90 * 86_400),
                                                         exerciseType: "running", duration: 2_400, distance: 8,
                                                         healthKitWorkoutID: "mock-workout-running-older")
                        context.insert(olderLinked)
                    } else {
                        context.insert(duplicate)
                    }
                }
                do {
                    try context.save()
                } catch {
                    assertionFailure("Failed to seed cardio detail UI fixture: \(error)")
                }
            }
            if ProcessInfo.processInfo.arguments.contains("--ui-cardio-atlas-fixture") {
                seedCardioAtlasFixtures(into: context)
            }
        case .fatigueRegression:
            seedFatigueRegression(into: context)
        }
    }

    @MainActor
    static func resetUserDefaults(defaults: UserDefaults = .standard) {
        let bundleID = Bundle.main.bundleIdentifier ?? "com.dailve"
        let keys = [
            CloudSyncPreferenceStore.consentKey,
            CloudSyncPreferenceStore.storageKey,
            NearbyWorkoutTransfer.preferenceKey,
            "hasRequestedHealthKitAuthorization",
            WorkoutHealthAccessPreference.skippedOfferKey,
            "hasRequestedNotificationAuthorization",
            AppTheme.storageKey,
            TabLayout.storageKey,
            NightlyBedtimePlanPreferences.wakeKey,
            NightlyBedtimePlanPreferences.sleepKey,
            NightlyBedtimePlanPreferences.leadKey,
            DailyDigestScheduler.settingsKey,
            DailyDigestScheduler.showsValuesKey,
            SimulatorAdvancedMockDataModeStore.storageKey,
            SimulatorAdvancedMockDataModeStore.referenceDateStorageKey,
            "\(bundleID).notificationInbox.items",
            "\(bundleID).healthTrend.enabled",
            "\(bundleID).healthTrend.showValues",
            "\(bundleID).workoutRewards.state",
            SeasonalMissionStore.storageKey,
            "competitionInvitationDismissedWeek",
            "\(bundleID).today.pinnedMetricCategories",
            "\(bundleID).whatsNew.lastOpenedBuild"
        ]

        for key in keys {
            defaults.removeObject(forKey: key)
        }
        for metric in HealthTrendMetric.allCases {
            defaults.removeObject(forKey: "\(bundleID).healthTrend.metric.\(metric.rawValue)")
        }
        for activity in WorkoutActivityType.allCases {
            defaults.removeObject(forKey: "\(bundleID).personalRecords.\(activity.rawValue)")
        }
    }

    static func shouldForceCloudSyncConsent(arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        arguments.contains(forceCloudSyncConsentArgument)
    }

    static func configureSimulatorAdvancedMockData(
        for scenario: UITestSeedScenario,
        defaults: UserDefaults = .standard,
        referenceDate: Date = Date()
    ) {
        SimulatorAdvancedMockDataModeStore.setEnabled(false, defaults: defaults)
        SimulatorAdvancedMockDataModeStore.setReferenceDate(nil, defaults: defaults)

        guard scenario != .empty, scenario != .fatigueRegression else { return }

        SimulatorAdvancedMockDataModeStore.setReferenceDate(referenceDate, defaults: defaults)
        SimulatorAdvancedMockDataModeStore.setEnabled(true, defaults: defaults)
    }

    static func weatherSnapshot(for scenario: UITestSeedScenario) -> WeatherSnapshot? {
        switch scenario {
        case .empty, .fatigueRegression:
            return nil
        case .defaultSeeded, .activityExerciseSeeded, .notificationRoutingSeeded:
            let arguments = ProcessInfo.processInfo.arguments
            guard arguments.contains("--uitesting"), arguments.contains("--seed-mock"),
                  let index = arguments.firstIndex(of: "--ui-weather-detail-variant"),
                  arguments.indices.contains(index + 1) else {
                return makeWeatherSnapshot()
            }
            switch arguments[index + 1] {
            case "rain-night": return makeWeatherSnapshot(condition: .rain, isDaytime: false)
            case "snow-day": return makeWeatherSnapshot(condition: .snow)
            case "fog-day": return makeWeatherSnapshot(condition: .fog)
            default: return makeWeatherSnapshot()
            }
        }
    }

    static func sharedHealthSnapshot(
        for scenario: UITestSeedScenario,
        fetchedAt: Date = Date()
    ) -> SharedHealthSnapshot? {
        switch scenario {
        case .empty, .fatigueRegression:
            nil
        case .defaultSeeded, .activityExerciseSeeded, .notificationRoutingSeeded:
            makeSharedHealthSnapshot(fetchedAt: fetchedAt)
        }
    }

    static func mockWorkoutSummary(
        for scenario: UITestSeedScenario,
        workoutID: String
    ) -> WorkoutSummary? {
        guard scenario == .activityExerciseSeeded,
              workoutID == activityExerciseMockWorkoutID else {
            return nil
        }

        let date = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
        if usesWatchReflectionFixture {
            let set = WorkoutStrengthArchive.SetEntry(
                id: UUID(uuidString: "CCCCCCCC-CCCC-4CCC-8CCC-CCCCCCCCCCC3")!,
                number: 1, type: "working", weight: 60, reps: 8, duration: nil, distance: nil,
                intensity: nil, restDuration: 60, rpe: 7, plannedReps: 8, rpeSource: "user"
            )
            return WorkoutSummary(
                id: watchReflectionWorkoutID, type: "Bench Press", activityType: .traditionalStrengthTraining,
                duration: 600, calories: 70, distance: nil, date: date, isFromThisApp: true,
                strengthArchive: WorkoutStrengthArchive(recordID: watchReflectionRecordID,
                                                       exerciseDefinitionID: "barbell-bench-press", sets: [set])
            )
        }
        let isGymKitWorkout = ProcessInfo.processInfo.arguments.contains("--ui-gymkit-workout-fixture")
        return WorkoutSummary(
            id: workoutID,
            type: "running",
            activityType: .running,
            duration: 35 * 60,
            calories: 420,
            distance: 6_200,
            date: date,
            isFromThisApp: false,
            isGymKitWorkout: isGymKitWorkout ? true : nil,
            heartRateAvg: 148,
            heartRateMax: 171,
            heartRateMin: 98,
            averagePace: 338,
            averageSpeed: 2.95,
            elevationAscended: 82,
            weatherTemperature: 18,
            weatherCondition: 1,
            weatherHumidity: 46,
            isIndoor: isGymKitWorkout,
            effortScore: 7.5,
            stepCount: 6_540,
            flightsClimbed: 9,
            milestoneDistance: .fiveK,
            isPersonalRecord: true,
            personalRecordTypes: [.fastestPace]
        )
    }

    static func cardioDetailFixture(workoutID: String?, date: Date) -> CardioWorkoutDetail? {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--uitesting"), arguments.contains("--ui-cardio-detail-fixture"),
              let workoutID else { return nil }
        if workoutID == "mock-workout-cycling-long" {
            return CardioWorkoutDetail(distanceUnavailable: true)
        }
        guard ["mock-workout-running-tempo", "mock-workout-running-pr"].contains(workoutID) else { return nil }

        let samples = (0..<10).map { index in
            CardioWorkoutDetail.DistanceSample(
                interval: DateInterval(start: date.addingTimeInterval(Double(index * 60)), duration: 60),
                meters: 210 + Double(index % 3) * 12
            )
        }
        let route = (0..<20).compactMap { index in
            WorkoutRoutePoint(latitude: 37.5 + Double(index) * 0.0003, longitude: 127,
                              timestamp: date.addingTimeInterval(Double(index * 30)),
                              altitude: 90 + sin(Double(index) / 6) * 30)
        }
        return CardioWorkoutDetail(
            distanceSamples: samples,
            intervals: [DateInterval(start: date.addingTimeInterval(60), duration: 180)],
            route: route,
            sourceName: "Apple Watch"
        )
    }

    /// Opt-in dense Today row fixture. Its title matches a real exercise definition.
    static func todayWorkoutRowFixture() -> [HealthMetric] {
        // A navigation audit must show the same run on Today and in the workout query.
        let run = ProcessInfo.processInfo.arguments.contains("--ui-workout-name-audit")
            ? SimulatorAdvancedMockDataSet.workoutNameAuditFixtures(
                referenceDate: SimulatorAdvancedMockDataModeStore.referenceDate ?? Date()
            ).first { $0.activityType == .running }
            : nil
        return [HealthMetric(
            id: "exercise-compact-row",
            name: String(localized: "Seated Cable Row"),
            value: 34,
            unit: "min",
            change: nil,
            date: Calendar.current.date(byAdding: .day, value: -3, to: Date()) ?? Date(),
            category: .exercise,
            isHistorical: true,
            iconOverride: "dumbbell.fill",
            workoutTypeKey: "Seated Cable Row"
        ), HealthMetric(
            id: "exercise-compact-run", name: String(localized: "Running"),
            value: run?.distance.map { $0 / 1_000 } ?? 10, unit: "km", change: nil,
            date: run?.date ?? Calendar.current.date(byAdding: .day, value: -4, to: Date()) ?? Date(),
            category: .exercise, isHistorical: true,
            iconOverride: "figure.run", workoutTypeKey: "Running"
        ), HealthMetric(
            id: "exercise-compact-cycle", name: String(localized: "Cycling"),
            value: 20, unit: "km", change: nil,
            date: Calendar.current.date(byAdding: .day, value: -5, to: Date()) ?? Date(),
            category: .exercise, isHistorical: true,
            iconOverride: "bicycle", workoutTypeKey: "Cycling"
        )]
    }

    static func mockRecentWorkouts(
        for scenario: UITestSeedScenario,
        referenceDate: Date
    ) -> [WorkoutSummary] {
        guard scenario == .activityExerciseSeeded else { return [] }

        if ProcessInfo.processInfo.arguments.contains("--ui-workout-name-audit") {
            return SimulatorAdvancedMockDataSet.workoutNameAuditFixtures(referenceDate: referenceDate)
        }

        let calendar = Calendar.current
        let referenceMorning = calendar.date(
            bySettingHour: 7,
            minute: 12,
            second: 0,
            of: referenceDate
        ) ?? referenceDate

        return [3, 8, 13, 20].compactMap { daysAgo in
            guard let workoutDate = calendar.date(byAdding: .day, value: -daysAgo, to: referenceMorning) else {
                return nil
            }

            return WorkoutSummary(
                id: "ui-test-recommendation-walking-\(daysAgo)",
                type: "Walking",
                activityType: .walking,
                duration: 4 * 60,
                calories: 34,
                distance: 320,
                date: workoutDate,
                isFromThisApp: false,
                heartRateAvg: 102,
                heartRateMax: 118,
                heartRateMin: 89,
                averagePace: 780,
                averageSpeed: 1.28,
                elevationAscended: nil,
                weatherTemperature: 17,
                weatherCondition: 1,
                weatherHumidity: 42,
                isIndoor: false,
                effortScore: 3.2,
                stepCount: 540,
                flightsClimbed: nil,
                milestoneDistance: nil,
                isPersonalRecord: false,
                personalRecordTypes: []
            )
        }
    }

    static func mockTemplateRecommendations(
        for scenario: UITestSeedScenario,
        referenceDate: Date
    ) -> [WorkoutTemplateRecommendation] {
        guard scenario == .activityExerciseSeeded else { return [] }

        let lastPerformedAt = Calendar.current.date(byAdding: .day, value: -1, to: referenceDate) ?? referenceDate
        return [
            WorkoutTemplateRecommendation(
                id: "walking",
                title: "Morning Walking 4min",
                sequenceTypes: [.walking],
                sequenceLabels: ["Walking"],
                frequency: 4,
                averageDurationMinutes: 4,
                lastPerformedAt: lastPerformedAt,
                score: 1.4
            )
        ]
    }

    @MainActor
    private static func seedDefaultRecords(
        into context: ModelContext,
        scenario: UITestSeedScenario = .defaultSeeded
    ) {
        let recordsOnly = ProcessInfo.processInfo.arguments.contains("--uitesting") &&
            ProcessInfo.processInfo.arguments.contains("--ui-test-wellness-records-only")
        configureTodayDefaults()
        if !recordsOnly { seedSharedHealthSnapshot(into: context) }
        seedExerciseDefaults(into: context)
        seedExerciseRecords(into: context)
        if ProcessInfo.processInfo.arguments.contains("--ui-today-date-history-fixture") {
            seedTodayDateHistory(into: context)
        }
        if ProcessInfo.processInfo.arguments.contains("--ui-today-brief-fixture") {
            seedTodayBrief(into: context)
        }
        if !recordsOnly { seedBodyCompositionRecords(into: context) }
        seedInjuryRecords(into: context)
        let comparisonOlderOnly = ProcessInfo.processInfo.arguments.contains("--ui-habit-comparison-older-only")
        seedHabitDefinitions(into: context, includeTodayLog: !comparisonOlderOnly && !isMidnightInsightFixture)
        if ProcessInfo.processInfo.arguments.contains("--ui-habit-comparison-fixture") {
            seedHabitComparison(into: context, olderOnly: comparisonOlderOnly)
        }
        if ProcessInfo.processInfo.arguments.contains("--uitesting") &&
            ProcessInfo.processInfo.arguments.contains("--seed-mock") &&
            ProcessInfo.processInfo.arguments.contains("--ui-today-timeline-fixture") {
            seedTodayTimelineFixture(into: context)
        }
        if ProcessInfo.processInfo.arguments.contains("--ui-life-journal-fixture") {
            if ProcessInfo.processInfo.arguments.contains("--ui-life-journal-reset-pins") {
                UserDefaults.standard.removeObject(forKey: LifeJournalPins.key)
            }
            seedJournalFixture(into: context)
        }
        seedNotificationInbox(scenario: scenario)
        if ProcessInfo.processInfo.arguments.contains("--ui-hero-rhythm-fixtures") {
            seedHeroRhythmHistory(into: context)
        }
        if ProcessInfo.processInfo.arguments.contains("--ui-visual-cumulative-stress-fixture") {
            seedCumulativeStressHistory(into: context)
        }
        if ProcessInfo.processInfo.arguments.contains("--ui-workout-board-goal-fixture") {
            let goal = HabitDefinition(
                name: "Weekly Move",
                iconCategory: .fitness,
                habitType: .check,
                goalValue: 1,
                goalUnit: nil,
                frequency: .daily,
                sortOrder: 3
            )
            goal.isAutoLinked = true
            goal.autoLinkSourceRaw = "exercise"
            context.insert(goal)
        }
        if ProcessInfo.processInfo.arguments.contains("--ui-hero-rhythm-auto-only") {
            let habits = (try? context.fetch(FetchDescriptor<HabitDefinition>())) ?? []
            for habit in habits {
                habit.isAutoLinked = true
                habit.autoLinkSourceRaw = "exercise"
            }
        }
        if recordsOnly || ProcessInfo.processInfo.arguments.contains("--ui-visual-posture-fixtures") {
            seedVisualPostureFixtures(into: context)
        }
        try? context.save()
    }

    @MainActor
    private static func seedTodayBrief(into context: ModelContext) {
        let calendar = Calendar.current
        let now = Date.now
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now)) else {
            return
        }
        do {
            let store = WeeklyWorkoutPlanStore.shared
            try store.add(.upperBody25, on: yesterday)
            context.insert(HourlyScoreSnapshot(date: yesterday, readinessScore: 41))
            if !ProcessInfo.processInfo.arguments.contains("--ui-today-brief-no-plan") {
                if ProcessInfo.processInfo.arguments.contains("--ui-today-brief-template") {
                    let template = WorkoutTemplate(name: "Brief Test Strength", exerciseEntries: [
                        TemplateEntry(exerciseDefinitionID: "barbell-bench-press", exerciseName: "Template Bench Press",
                                      defaultSets: 2, defaultReps: 8, inputTypeRaw: ExerciseInputType.setsRepsWeight.rawValue)
                    ])
                    context.insert(template)
                    try store.assignTemplate(template.id, on: now)
                } else {
                    try store.add(.lowerBody30, on: now)
                }
                context.insert(HourlyScoreSnapshot(date: HourlyScoreSnapshot.hourTruncated(now), readinessScore: 76))
            }
        } catch {
            AppLogger.data.error("Could not seed Today brief plan: \(error.localizedDescription)")
        }
    }

    /// Opt-in recorded history for Activity/Life hero UI checks. Normal seeded
    /// launches keep their existing sparse-history semantics.
    @MainActor
    private static func seedHeroRhythmHistory(into context: ModelContext) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        for (daysAgo, score) in [(2, 68.0), (5, 82.0)] {
            guard let day = calendar.date(byAdding: .day, value: -daysAgo, to: today),
                  let midday = calendar.date(byAdding: .hour, value: 12, to: day) else { continue }
            context.insert(HourlyScoreSnapshot(date: midday, readinessScore: score))
        }

        let descriptor = FetchDescriptor<HabitDefinition>()
        guard let habits = try? context.fetch(descriptor) else { return }
        let start = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        for habit in habits { habit.createdAt = start }
        for (daysAgo, names) in [(1, ["Morning Stretch", "Read"]), (3, ["Morning Stretch"])] {
            guard let day = calendar.date(byAdding: .day, value: -daysAgo, to: today) else { continue }
            for habit in habits where names.contains(habit.name) {
                let log = HabitLog(date: day, value: habit.goalValue, completedAt: day)
                context.insert(log)
                log.habitDefinition = habit
            }
        }
    }

    /// Calendar fixture: yesterday has a score and workout; the previous day
    /// has a workout only. Three days ago has a measured zero; four days ago
    /// has neither. Snapshot.createdAt stays
    /// at launch time so filtering by it would put the historical score today.
    @MainActor
    private static func seedTodayDateHistory(into context: ModelContext) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: today),
              let noon = calendar.date(byAdding: .hour, value: 12, to: yesterday),
              let zeroDay = calendar.date(byAdding: .day, value: -3, to: today),
              let zeroNoon = calendar.date(byAdding: .hour, value: 12, to: zeroDay) else { return }
        context.insert(HourlyScoreSnapshot(date: noon, conditionScore: 73))
        context.insert(HourlyScoreSnapshot(date: zeroNoon, conditionScore: 0))
    }

    /// Opt-in timeline records. Plans and the water total have a civil date, never a fabricated time.
    @MainActor
    private static func seedTodayTimelineFixture(into context: ModelContext) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: today),
              let tomorrow = calendar.date(byAdding: .day, value: 1, to: today),
              let morning = calendar.date(bySettingHour: 9, minute: 15, second: 0, of: today),
              let afternoon = calendar.date(bySettingHour: 15, minute: 30, second: 0, of: today),
              let past = calendar.date(bySettingHour: 11, minute: 40, second: 0, of: yesterday),
              let morningID = UUID(uuidString: timelineMorningRecordID),
              let afternoonID = UUID(uuidString: timelineAfternoonRecordID),
              let pastID = UUID(uuidString: timelinePastRecordID),
              let completedPlanID = UUID(uuidString: timelineCompletedPlanID),
              let pendingPlanID = UUID(uuidString: timelinePendingPlanID),
              let nextPlanID = UUID(uuidString: timelineNextPlanID),
              let waterID = UUID(uuidString: timelineWaterLogID) else {
            assertionFailure("Invalid Today timeline fixture")
            return
        }

        for (date, id, type, definition) in [
            (morning, morningID, "strength", "barbell-bench-press"),
            (afternoon, afternoonID, "running", "running"),
            (past, pastID, "strength", "barbell-squat")
        ] {
            let record = ExerciseRecord(date: date, exerciseType: type, duration: 1_800,
                                        exerciseDefinitionID: definition)
            record.id = id
            context.insert(record)
        }

        var plan = WeeklyWorkoutPlan()
        var completed = WeeklyWorkoutPlan.Entry(id: completedPlanID,
            dayKey: WeeklyWorkoutPlan.dayKey(today, calendar: calendar), routine: .stair25)
        completed.completedRecordIDs = [morningID]
        plan.put(completed)
        plan.put(.init(id: pendingPlanID,
                       dayKey: WeeklyWorkoutPlan.dayKey(today, calendar: calendar), routine: .walk15))
        plan.put(.init(id: nextPlanID,
                       dayKey: WeeklyWorkoutPlan.dayKey(tomorrow, calendar: calendar), routine: .stair25))
        do {
            try WeeklyWorkoutPlanStore.shared.merge(JSONEncoder().encode(plan))
        } catch {
            assertionFailure("Failed to seed Today timeline plans: \(error)")
        }

        let waterDescriptor = FetchDescriptor<HabitDefinition>(predicate: #Predicate { $0.name == "Water" })
        guard let water = try? context.fetch(waterDescriptor).first else {
            assertionFailure("Missing Today timeline water definition")
            return
        }
        let waterLog = HabitLog(date: today, value: 5, memo: HabitLogResolution.dailyTotalMemo)
        waterLog.id = waterID
        waterLog.habitDefinition = water
        context.insert(waterLog)
        do { try context.save() }
        catch { assertionFailure("Failed to seed Today timeline records: \(error)") }
    }

    @MainActor
    private static func seedHabitComparison(into context: ModelContext, olderOnly: Bool) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        guard let creation = calendar.date(byAdding: .day, value: -45, to: today) else { return }
        let screen = HabitDefinition(
            name: "Bedtime screen use", iconCategory: .health, habitType: .check,
            goalValue: 1, goalUnit: nil, frequency: .daily, sortOrder: -2
        )
        let walk = HabitDefinition(
            name: "Evening walk", iconCategory: .fitness, habitType: .check,
            goalValue: 1, goalUnit: nil, frequency: .daily, sortOrder: -1
        )
        for habit in [screen, walk] {
            habit.createdAt = creation
            context.insert(habit)
        }
        if olderOnly {
            if let day = calendar.date(byAdding: .day, value: -35, to: today) {
                let log = HabitLog(date: day, value: 1, completedAt: day)
                context.insert(log)
                log.habitDefinition = screen
            }
            return
        }
        for offset in 2...11 {
            guard let habitDay = calendar.date(byAdding: .day, value: -offset, to: today),
                  let wakeDay = calendar.date(byAdding: .day, value: 1, to: habitDay),
                  let measured = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: wakeDay) else { continue }
            let done = offset <= 6
            let log = HabitLog(date: habitDay, value: done ? 1 : 0, completedAt: habitDay,
                               memo: done ? HabitLogResolution.dailyTotalMemo : HabitLogResolution.notDoneMemo)
            context.insert(log)
            log.habitDefinition = screen
            context.insert(HourlyScoreSnapshot(date: measured, conditionScore: done ? 85 : 65))
        }
        // A measured not-done day and a done day without a stored condition measurement.
        for (offset, done) in [(3, false), (21, true)] {
            guard let habitDay = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            let log = HabitLog(date: habitDay, value: done ? 1 : 0, completedAt: habitDay,
                               memo: done ? HabitLogResolution.dailyTotalMemo : HabitLogResolution.notDoneMemo)
            context.insert(log)
            log.habitDefinition = walk
        }
    }

    /// Opt-in, nonzero stress history for real Today-to-detail visual and period tests.
    /// Daily averages rise with age, so paging a week must change its summary.
    @MainActor
    private static func seedCumulativeStressHistory(into context: ModelContext) {
        let calendar = Calendar.current
        let now = Date()
        let today = calendar.startOfDay(for: now)
        let currentHour = calendar.component(.hour, from: now)
        for daysAgo in 0..<24 {
            guard let day = calendar.date(byAdding: .day, value: -daysAgo, to: today) else { continue }
            let hours = daysAgo == 0
                ? (currentHour > 1 ? [0, min(currentHour - 1, 18)] : [0])
                : [9, 18]
            for (index, hour) in hours.enumerated() {
                guard let instant = calendar.date(byAdding: .hour, value: hour, to: day) else { continue }
                context.insert(HourlyScoreSnapshot(
                    date: instant,
                    stressScore: 30 + Double(daysAgo) + Double(index * 10)
                ))
            }
        }
    }

    /// Synthetic records for visual inspection only; no camera or health inference.
    @MainActor
    private static func seedVisualPostureFixtures(into context: ModelContext) {
        // A system symbol is deliberately not a real body photo. This fixture
        // exercises image-present routes, not photographic analysis quality.
        let placeholder = UIImage(systemName: "figure.stand")?.pngData()
        let joints = [
            JointPosition3D(name: "leftShoulder", x: -0.2, y: 0.5, z: 0),
            JointPosition3D(name: "rightShoulder", x: 0.2, y: 0.48, z: 0),
            JointPosition3D(name: "leftHip", x: -0.15, y: 0, z: 0),
            JointPosition3D(name: "rightHip", x: 0.15, y: -0.01, z: 0),
            JointPosition3D(name: "leftKnee", x: -0.12, y: -0.45, z: 0),
            JointPosition3D(name: "rightKnee", x: 0.14, y: -0.45, z: 0),
            JointPosition3D(name: "leftAnkle", x: -0.15, y: -0.85, z: 0),
            JointPosition3D(name: "rightAnkle", x: 0.15, y: -0.85, z: 0)
        ]
        for offset in [14, 1] {
            let metrics = PostureMetricType.allCases.enumerated().map { index, type in
                PostureMetricResult(
                    type: type,
                    value: Double(index + offset),
                    unit: .degrees,
                    status: index.isMultiple(of: 2) ? .caution : .normal,
                    score: 90 - offset - index,
                    confidence: 0.9
                )
            }
            context.insert(PostureAssessmentRecord(
                date: Calendar.current.date(byAdding: .day, value: -offset, to: Date()) ?? Date(),
                overallScore: metrics.weightedOverallScore(),
                frontMetrics: metrics.filter { !$0.type.requiresSideView },
                sideMetrics: metrics.filter { $0.type.requiresSideView },
                frontJointPositions: joints,
                frontImageData: placeholder,
                sideImageData: placeholder,
                bodyHeight: 175,
                memo: "Visual audit fixture — synthetic measurements for layout verification. "
                    + String(repeating: "Long memo wrapping and scrolling. ", count: 8)
            ))
        }
    }

    @MainActor
    private static func seedFatigueRegression(into context: ModelContext) {
        let now = Date()
        let weights = [85.0, 90, 85, 85, 80, 75, 70, 70, 65, 65]
        let sessions = [(hours: 149.0, reps: [10, 8, 8, 8, 8, 8, 8, 8, 8, 6]),
                        (hours: 317.1, reps: [10, 8, 8, 6, 8, 6, 6, 6, 8, 6])]
        for session in sessions {
            let record = ExerciseRecord(
                date: now.addingTimeInterval(-session.hours * 3600),
                exerciseType: "strength", duration: 18 * 60,
                exerciseDefinitionID: "chest-press-machine",
                primaryMuscles: [.chest], equipment: .machine
            )
            context.insert(record)
            record.sets = zip(weights, session.reps).enumerated().map { index, values in
                let set = WorkoutSet(setNumber: index + 1, weight: values.0,
                                     reps: values.1, isCompleted: true)
                set.exerciseRecord = record
                context.insert(set)
                return set
            }
        }
        // A03 UI-only evidence adds two source states without changing the
        // existing chest regression's dates, weights, or expected fatigue.
        if ProcessInfo.processInfo.arguments.contains("--ui-a03-volume-evidence") {
            let quadriceps = ExerciseRecord(
                date: now.addingTimeInterval(-86_400), exerciseType: "strength",
                duration: 1_200, exerciseDefinitionID: "leg-press",
                primaryMuscles: [.quadriceps], equipment: .machine
            )
            context.insert(quadriceps)
            quadriceps.sets = [10, 10, 9].enumerated().map { index, reps in
                let set = WorkoutSet(setNumber: index + 1, weight: 80,
                                     reps: reps, isCompleted: true)
                set.exerciseRecord = quadriceps
                context.insert(set)
                return set
            }

            let unweighted = ExerciseRecord(
                date: now.addingTimeInterval(-2 * 86_400), exerciseType: "strength",
                duration: 900, exerciseDefinitionID: "overhead-press",
                primaryMuscles: [.shoulders], equipment: .dumbbell
            )
            context.insert(unweighted)
            unweighted.sets = [8, 10].enumerated().map { index, reps in
                let set = WorkoutSet(setNumber: index + 1, weight: nil,
                                     reps: reps, isCompleted: true)
                set.exerciseRecord = unweighted
                context.insert(set)
                return set
            }

            let missingOriginal = ExerciseRecord(
                date: now.addingTimeInterval(-3 * 86_400), exerciseType: "strength",
                duration: 600, exerciseDefinitionID: "standing-calf-raise",
                primaryMuscles: [.calves], equipment: .machine
            )
            missingOriginal.sets = nil
            context.insert(missingOriginal)

            // The compact A03 audit exercises the three-row disclosure and
            // period summary without changing the established volume fixture.
            if ProcessInfo.processInfo.arguments.contains("--ui-a03-compact-records") {
                for (index, minutes) in [5.0, 8, 12].enumerated() {
                    let record = ExerciseRecord(
                        date: now.addingTimeInterval(-Double(index + 4) * 86_400),
                        exerciseType: "Walking", duration: minutes * 60,
                        exerciseDefinitionID: nil,
                        primaryMuscles: [.calves]
                    )
                    record.sets = nil
                    context.insert(record)
                }
                let unmapped = ExerciseRecord(
                    date: now.addingTimeInterval(-86_400), exerciseType: "walking",
                    duration: 240, exerciseDefinitionID: nil,
                    primaryMuscles: [], equipment: nil
                )
                unmapped.sets = nil
                context.insert(unmapped)
            }
        }
        do {
            try context.save()
        } catch {
            assertionFailure("Failed to seed fatigue regression: \(error)")
        }
    }

    @MainActor
    private static func seedActivityExerciseFixtures(into context: ModelContext) {
        let category = UserCategory(
            name: "Codex Mobility",
            iconName: "figure.cooldown",
            colorHex: "34C759",
            defaultInputType: .durationIntensity,
            sortOrder: 0
        )
        category.id = UUID(uuidString: activityExerciseCategoryID) ?? category.id
        context.insert(category)

        let customExercise = CustomExercise(
            name: "Codex Cable Raise",
            category: .strength,
            inputType: .setsRepsWeight,
            primaryMuscles: [.shoulders],
            secondaryMuscles: [.triceps],
            equipment: .cable,
            metValue: 5.2,
            customCategoryName: category.name
        )
        context.insert(customExercise)

        let singleTemplate = WorkoutTemplate(
            name: "Codex Strength Starter",
            exerciseEntries: [
                TemplateEntry(
                    exerciseDefinitionID: "barbell-bench-press",
                    exerciseName: "Bench Press",
                    defaultSets: 2,
                    defaultReps: 8,
                    defaultWeightKg: 60,
                    restDuration: 45,
                    equipment: Equipment.barbell.rawValue,
                    inputTypeRaw: ExerciseInputType.setsRepsWeight.rawValue
                )
            ]
        )
        singleTemplate.id = UUID(uuidString: activityExerciseSingleTemplateID) ?? singleTemplate.id
        context.insert(singleTemplate)

        let multiTemplate = WorkoutTemplate(
            name: "Codex Circuit Builder",
            exerciseEntries: [
                TemplateEntry(
                    exerciseDefinitionID: "barbell-squat",
                    exerciseName: "Squat",
                    defaultSets: 2,
                    defaultReps: 6,
                    defaultWeightKg: 80,
                    restDuration: 60,
                    equipment: Equipment.barbell.rawValue,
                    inputTypeRaw: ExerciseInputType.setsRepsWeight.rawValue
                ),
                TemplateEntry(
                    exerciseDefinitionID: "barbell-bench-press",
                    exerciseName: "Bench Press",
                    defaultSets: 2,
                    defaultReps: 8,
                    defaultWeightKg: 60,
                    restDuration: 45,
                    equipment: Equipment.barbell.rawValue,
                    inputTypeRaw: ExerciseInputType.setsRepsWeight.rawValue
                )
            ]
        )
        multiTemplate.id = UUID(uuidString: activityExerciseMultiTemplateID) ?? multiTemplate.id
        context.insert(multiTemplate)

        seedNotificationInbox(scenario: .activityExerciseSeeded)
        if ProcessInfo.processInfo.arguments.contains("--ui-w15-calendar-fixture") {
            seedW15CalendarFixture(into: context)
        }
        if let workout = mockWorkoutSummary(
            for: .activityExerciseSeeded,
            workoutID: activityExerciseMockWorkoutID
        ) {
            if ProcessInfo.processInfo.arguments.contains("--ui-visual-personal-records-recent-fixture") ||
                ProcessInfo.processInfo.arguments.contains("--ui-unified-badges") {
                PersonalRecordStore.shared.updateIfNewRecords(workout)
            }
            _ = PersonalRecordStore.shared.evaluateReward(for: workout, newPRTypes: [.fastestPace])
            if ProcessInfo.processInfo.arguments.contains("--ui-unified-badges") {
                // Start with genuine cumulative unlocks, then encode the legacy
                // pre-receipt shape so the collection can show an unknown date.
                _ = PersonalRecordStore.shared.evaluateBadges(stats: BadgeEvaluationStats(
                    totalPRCount: 1, distinctPRKindCount: 1, totalVolumeKg: 0,
                    bestStreakDays: 0, totalWorkoutCount: 1, daysSinceFirstWorkout: 0,
                    bestImprovementPercent: 0, bestPacePerKm: 0
                ))
                seedUndatedLegacyBadgeReceipts()
            }
        }
        if ProcessInfo.processInfo.arguments.contains("--ui-current-badge-records") {
            seedCurrentBadgeRecordFixture(into: context)
        }
        try? context.save()
    }

    /// Explicit UI-only regression fixture: a newer distance PR and a legacy stair badge without an award value.
    private static func seedBadgeUniverseHistory(into context: ModelContext) {
        let calendar = Calendar.current
        let now = Date()
        func date(_ daysAgo: Int) -> Date {
            calendar.date(byAdding: .day, value: -daysAgo, to: calendar.startOfDay(for: now))!
                .addingTimeInterval(36_000)
        }
        let previousYear = calendar.component(.year, from: now) - 1
        if let january = calendar.date(from: DateComponents(year: previousYear, month: 1, day: 1, hour: 10)) {
            for offset in 0..<25 {
                if let day = calendar.date(byAdding: .day, value: offset, to: january) {
                    context.insert(ExerciseRecord(date: day, exerciseType: WorkoutActivityType.walking.rawValue,
                                                  duration: 1_800, distance: 2_000))
                }
            }
        }
        for (daysAgo, distance) in [(25, 5_100.0), (15, 15_240.0), (5, 17_320.0)] {
            context.insert(ExerciseRecord(date: date(daysAgo), exerciseType: WorkoutActivityType.running.rawValue,
                                          duration: 5_000, calories: 600, distance: distance))
        }
        for (daysAgo, floors) in [(15, 108.0), (5, 118.0)] {
            context.insert(ExerciseRecord(date: date(daysAgo), exerciseType: WorkoutActivityType.stairClimbing.rawValue,
                                          duration: 2_500, floorsAscended: floors))
        }
        let bench = ExerciseRecord(date: date(8), exerciseType: "Bench Press", duration: 900,
                                   exerciseDefinitionID: "barbell-bench-press", equipment: .barbell)
        context.insert(bench)
        for (index, weight, reps) in [(1, 60.0, 10), (2, 80.0, 5)] {
            let set = WorkoutSet(setNumber: index, weight: weight, reps: reps, isCompleted: true)
            context.insert(set)
            set.exerciseRecord = bench
            bench.sets?.append(set)
        }
        for index in 1...14 {
            context.insert(HourlyScoreSnapshot(date: date(index), conditionScore: 84, wellnessScore: 90,
                                               readinessScore: 91, hrvValue: 50, rhrValue: 62,
                                               sleepScore: index > 7 ? 82 : 84, stressScore: 30))
        }
        do { try context.save() } catch { assertionFailure("Could not seed badge universe fixture") }
    }

    private static func seedCurrentBadgeRecordFixture(into context: ModelContext) {
        let now = Date()
        let firstDate = now.addingTimeInterval(-86_400 * 20)
        let oldRun = WorkoutSummary(id: "ui-first-run-4460", type: "Running", activityType: .running,
            duration: 1_500, calories: 260, distance: 4_460, date: firstDate)
        let oldStairs = WorkoutSummary(id: "ui-first-stairs", type: "Stair Climbing", activityType: .stairClimbing,
            duration: 1_800, calories: 200, distance: nil, date: firstDate)
        let store = PersonalRecordStore.shared
        _ = store.evaluateReward(for: oldRun, newPRTypes: [.longestDistance])
        _ = store.evaluateReward(for: oldStairs, newPRTypes: [.longestDuration, .longestDistance])
        let running = ExerciseRecord(date: now.addingTimeInterval(-7_200), exerciseType: WorkoutActivityType.running.rawValue,
            duration: 4_500, calories: 850, distance: 15_000)
        context.insert(running)
        let stairs = ExerciseRecord(date: now.addingTimeInterval(-3_600), exerciseType: WorkoutActivityType.stairClimbing.rawValue,
            duration: 2_538, calories: 386, stepCount: 2_048, floorsAscended: 128,
            cardioMachineLevelAverage: 7.2, cardioMachineLevelMax: 10)
        context.insert(stairs)
        let key = "\(Bundle.main.bundleIdentifier ?? "com.dailve").workoutRewards.state"
        let defaults = UserDefaults.standard
        guard let data = defaults.data(forKey: key),
              var state = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              var receipts = state["badgeReceipts"] as? [String: Any],
              var legacy = receipts["pr-stairClimbing-longestDuration"] as? [String: Any] else {
            assertionFailure("Missing stair badge fixture receipt")
            return
        }
        legacy.removeValue(forKey: "award")
        receipts["pr-stairClimbing-longestDuration"] = legacy
        state["badgeReceipts"] = receipts
        do {
            defaults.set(try JSONSerialization.data(withJSONObject: state), forKey: key)
        } catch {
            assertionFailure("Failed to seed stair badge fixture: \(error)")
        }
    }

    private static func seedUndatedLegacyBadgeReceipts() {
        let key = "\(Bundle.main.bundleIdentifier ?? "com.dailve").workoutRewards.state"
        let defaults = UserDefaults.standard
        guard let data = defaults.data(forKey: key),
              var state = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              var receipts = state["badgeReceipts"] as? [String: Any] else {
            assertionFailure("Missing cumulative badge reward state for UI fixture")
            return
        }
        receipts.removeValue(forKey: "badge-first-pr")
        receipts.removeValue(forKey: "badge-first-workout")
        state["badgeReceipts"] = receipts
        do {
            defaults.set(try JSONSerialization.data(withJSONObject: state), forKey: key)
        } catch {
            assertionFailure("Failed to seed legacy badge reward state: \(error)")
        }
    }

    /// Explicit UI-only arrival simulation; real Watch transport is verified separately.
    @MainActor
    private static func seedWatchReflectionFixture(into context: ModelContext) {
        guard usesWatchReflectionFixture else { return }
        let id = watchReflectionRecordID
        do {
            if ProcessInfo.processInfo.arguments.contains("--ui-reset-watch-reflection-fixture") {
                for record in try context.fetch(FetchDescriptor<ExerciseRecord>(predicate: #Predicate { $0.id == id })) {
                    context.delete(record)
                }
                for draft in try context.fetch(FetchDescriptor<PendingWorkoutReflection>(predicate: #Predicate { $0.id == id })) {
                    context.delete(draft)
                }
                try context.save()
            }
            if ProcessInfo.processInfo.arguments.contains("--ui-receive-watch-reflection-fixture") {
                let existing = try context.fetch(FetchDescriptor<ExerciseRecord>(predicate: #Predicate { $0.id == id })).first
                let record = existing ?? ExerciseRecord(
                    exerciseType: "Bench Press", duration: 600, healthKitWorkoutID: watchReflectionWorkoutID,
                    exerciseDefinitionID: "barbell-bench-press"
                )
                if existing == nil {
                    record.id = id
                    context.insert(record)
                    let set = WorkoutSet(setNumber: 1, weight: 60, reps: 8, isCompleted: true)
                    set.exerciseRecord = record
                    record.sets = [set]
                }
                try PendingWorkoutReflection.promote(to: record, in: context)
                try context.save()
            }
        } catch {
            assertionFailure("Could not prepare Watch reflection UI fixture: \(error)")
        }
    }

    /// Explicit W15 evidence: prescription, linked completion, unrelated actual work, and rest.
    /// The normal seeded scenario never receives these records or plan entries.
    @MainActor
    private static func seedW15CalendarFixture(into context: ModelContext) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: today),
              let completedID = UUID(uuidString: w15CompletedRecordID),
              let separateID = UUID(uuidString: w15SeparateRecordID),
              let restDayRecordID = UUID(uuidString: w15RestDayRecordID),
              let completedEntryID = UUID(uuidString: w15CompletedEntryID),
              let pendingEntryID = UUID(uuidString: w15PendingEntryID),
              let secondPendingEntryID = UUID(uuidString: w15SecondPendingEntryID),
              let restEntryID = UUID(uuidString: w15RestEntryID),
              let templateID = UUID(uuidString: activityExerciseSingleTemplateID) else {
            assertionFailure("Invalid W15 calendar fixture identity")
            return
        }

        let completed = ExerciseRecord(
            date: calendar.date(byAdding: .hour, value: 10, to: today) ?? today,
            exerciseType: "strength", duration: 1_800,
            exerciseDefinitionID: "barbell-bench-press", primaryMuscles: [.chest], equipment: .barbell
        )
        completed.id = completedID
        completed.sets = (1...3).map { WorkoutSet(setNumber: $0, reps: 8, isCompleted: true) }
        context.insert(completed)
        let separate = ExerciseRecord(
            date: calendar.date(byAdding: .hour, value: 15, to: today) ?? today,
            exerciseType: "running", duration: 2_400, distance: 6_000,
            exerciseDefinitionID: "running"
        )
        separate.id = separateID
        context.insert(separate)
        let restDayActual = ExerciseRecord(
            date: calendar.date(byAdding: .hour, value: 13, to: yesterday) ?? yesterday,
            exerciseType: "strength", duration: 1_200,
            exerciseDefinitionID: "conventional-deadlift", primaryMuscles: [.back], equipment: .barbell
        )
        restDayActual.id = restDayRecordID
        context.insert(restDayActual)

        var plan = WeeklyWorkoutPlan()
        let todayKey = WeeklyWorkoutPlan.dayKey(today, calendar: calendar)
        let yesterdayKey = WeeklyWorkoutPlan.dayKey(yesterday, calendar: calendar)
        var completedEntry = WeeklyWorkoutPlan.Entry(
            id: completedEntryID, dayKey: todayKey, templateID: templateID
        )
        completedEntry.completedRecordIDs = [completedID]
        plan.put(completedEntry)
        plan.put(.init(id: pendingEntryID, dayKey: todayKey, routine: .stair25))
        plan.put(.init(id: secondPendingEntryID, dayKey: todayKey, routine: .walk15))
        plan.put(.init(id: restEntryID, dayKey: yesterdayKey, isRestDay: true))
        do {
            try WeeklyWorkoutPlanStore.shared.merge(JSONEncoder().encode(plan))
        } catch {
            assertionFailure("Failed to seed W15 calendar plan: \(error)")
        }
    }

    /// Opt-in UI-only locations. The square course is synthetic and never presented as a user's GPS history.
    @MainActor
    private static func seedCardioAtlasFixtures(into context: ModelContext) {
        let now = Date()
        let start = now.addingTimeInterval(-1_800)
        let course: [(Double, Double)] = [
            (37.5465, 127.0415), (37.54875, 127.0415), (37.5510, 127.0415),
            (37.5510, 127.0443), (37.5510, 127.0471),
            (37.54875, 127.0471), (37.5465, 127.0471),
            (37.5465, 127.0443), (37.5465, 127.0415)
        ]
        // Realistic sampling cadence: sparse corner-only points would correctly be split
        // into isolated segments by the production gap filter and could not test a route.
        var route: [WorkoutRoutePoint] = []
        for index in 0...160 {
            let leg = min(index / 20, course.count - 2)
            let fraction = Double(index - leg * 20) / 20
            let from = course[leg]
            let to = course[leg + 1]
            let elapsed = Double(index * 8 + (index >= 81 ? 60 : 0))
            if let point = WorkoutRoutePoint(
                latitude: from.0 + (to.0 - from.0) * fraction,
                longitude: from.1 + (to.1 - from.1) * fraction,
                timestamp: start.addingTimeInterval(elapsed),
                horizontalAccuracy: 8,
                startsNewSegment: index == 0 || index == 81
            ) {
                route.append(point)
            }
        }
        let run = ExerciseRecord(
            date: start, exerciseType: "Atlas Route Run",
            duration: 1_280, calories: 210, distance: 2.0,
            exerciseDefinitionID: "running"
        )
        context.insert(run)
        context.insert(WorkoutLocationRecord(
            localRecordID: run.id,
            payload: WorkoutLocationPayload(isIndoor: false, route: route)
        ))

        // Mock HealthKit IDs are not UUIDs, so route queries cannot resolve them.
        if ProcessInfo.processInfo.arguments.contains("--ui-edition-location") {
            let park = WorkoutPlace(latitude: 37.5465, longitude: 127.0415, name: "서울숲", source: .manual)
            context.insert(WorkoutLocationRecord(
                healthKitWorkoutID: "mock-workout-running-tempo",
                payload: WorkoutLocationPayload(isIndoor: false, route: route, place: park)
            ))
        }

        let elliptical = ExerciseRecord(
            date: now.addingTimeInterval(-3_600), exerciseType: "Atlas Indoor Cardio",
            duration: 1_200, calories: 180, exerciseDefinitionID: "elliptical"
        )
        context.insert(elliptical)
        let autoPlace = ProcessInfo.processInfo.arguments.contains("--ui-cardio-atlas-auto-place")
        let place = WorkoutPlace(
            latitude: 37.5445, longitude: 127.0438,
            name: autoPlace ? "" : "Atlas Indoor Gym (UI Fixture)", source: autoPlace ? .gps : .manual
        )
        context.insert(WorkoutLocationRecord(
            localRecordID: elliptical.id,
            payload: WorkoutLocationPayload(isIndoor: true, place: place)
        ))

        let unlocated = ExerciseRecord(
            date: now.addingTimeInterval(-7_200), exerciseType: "Atlas Unlocated Cardio",
            duration: 900, exerciseDefinitionID: "rowing-machine"
        )
        context.insert(unlocated)

        if ProcessInfo.processInfo.arguments.contains("--ui-cardio-count-milestones") {
            for index in 1...350 {
                context.insert(ExerciseRecord(
                    date: now.addingTimeInterval(-Double(352 - index) * 86_400),
                    exerciseType: "Atlas Count Milestone Fixture",
                    duration: 600, calories: 60, distance: 1.0,
                    exerciseDefinitionID: "running"
                ))
            }
        }

        do {
            try context.save()
        } catch {
            assertionFailure("Failed to seed Cardio Atlas UI fixtures: \(error)")
        }
    }

    @MainActor
    private static func seedExerciseDefaults(into context: ModelContext) {
        let benchPressDefault = ExerciseDefaultRecord(
            exerciseDefinitionID: "barbell-bench-press",
            defaultWeight: 60,
            defaultReps: 8,
            isManualOverride: false,
            isPreferred: false,
            lastUsedDate: Date()
        )
        context.insert(benchPressDefault)
    }

    // MARK: - Exercise Records

    @MainActor
    private static func configureTodayDefaults() {
        TodayPinnedMetricsStore.shared.save([.hrv, .rhr])
    }

    @MainActor
    private static func seedSharedHealthSnapshot(into context: ModelContext, snapshot: SharedHealthSnapshot? = nil) {
        guard let snapshot = snapshot ?? sharedHealthSnapshot(for: .defaultSeeded, fetchedAt: Date()) else { return }
        let payload = HealthSnapshotMirrorMapper.makePayload(from: snapshot)
        guard let payloadJSON = try? HealthSnapshotMirrorMapper.encode(payload) else { return }

        context.insert(
            HealthSnapshotMirrorRecord(
                fetchedAt: snapshot.fetchedAt,
                syncedAt: snapshot.fetchedAt,
                sourceDevice: "UITest",
                payloadVersion: 1,
                payloadJSON: payloadJSON
            )
        )
    }

    private static func seedNotificationInbox(scenario: UITestSeedScenario) {
        let manager = NotificationInboxManager.shared
        manager.deleteAll()
        for insight in makeNotificationInsights(for: scenario) {
            _ = manager.recordSentInsight(insight)
        }
    }

    @MainActor
    private static func seedExerciseRecords(into context: ModelContext) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        let exercises: [(name: String, defID: String, type: String, muscles: [MuscleGroup])] = [
            ("Bench Press", "barbell-bench-press", "strength", [.chest, .triceps]),
            ("Squat", "barbell-squat", "strength", [.quadriceps, .glutes]),
            ("Deadlift", "conventional-deadlift", "strength", [.hamstrings, .back]),
        ]

        for (index, exercise) in exercises.enumerated() {
            if isMidnightInsightFixture && index == 0 { continue }
            let day = calendar.date(byAdding: .day, value: -index, to: today) ?? today
            // The partial historical day has a precise local workout start;
            // its detail must retain that physical time across navigation.
            let date = ProcessInfo.processInfo.arguments.contains("--ui-today-date-history-fixture") && index == 2
                ? (calendar.date(bySettingHour: 14, minute: 35, second: 0, of: day) ?? day)
                : day
            let record = ExerciseRecord(
                date: date,
                exerciseType: exercise.type,
                duration: Double((30 + index * 10) * 60),
                calories: Double(200 + index * 50),
                exerciseDefinitionID: exercise.defID,
                primaryMuscles: exercise.muscles,
                equipment: .barbell,
                rpe: ProcessInfo.processInfo.arguments.contains("--ui-period-share-rpe-fixture") ? 6 + index : nil
            )
            if ProcessInfo.processInfo.arguments.contains("--ui-today-date-history-fixture") {
                switch index {
                case 1: record.id = UUID(uuidString: "7C4E1D17-7E2E-4CE1-8C57-59A1900AB001")!
                case 2: record.id = UUID(uuidString: "8D5F2E28-8F3F-4DF2-9D68-6AB2A11BC002")!
                default: break
                }
            }
            if ProcessInfo.processInfo.arguments.contains("--ui-form-coach-fixture"), exercise.defID == "barbell-squat" {
                record.id = FormCoachUITestFixture.linkedWorkoutID
            }
            context.insert(record)

            var seededSets: [WorkoutSet] = []

            // Add workout sets after record is in context.
            // Set the inverse explicitly so SwiftData treats the record as set-backed
            // during the same seeded launch used by UI tests.
            for setNum in 1...3 {
                let set = WorkoutSet(
                    setNumber: setNum,
                    weight: Double(60 + index * 20),
                    reps: Swift.max(1, 10 - index),
                    isCompleted: true,
                    // Opt-in fold evidence must survive XCTest's idle wait
                    // after a real display transition. Normal fixtures retain
                    // the app's default rest behavior.
                    restDuration: ProcessInfo.processInfo.arguments.contains("--ui-fold-audit-long-rest")
                        && exercise.defID == "barbell-bench-press" ? 600 : nil
                )
                set.exerciseRecord = record
                context.insert(set)
                seededSets.append(set)
            }

            record.sets = seededSets
        }
    }

    // MARK: - Body Composition

    @MainActor
    private static func seedBodyCompositionRecords(into context: ModelContext) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        for i in 0..<3 {
            let date = calendar.date(byAdding: .day, value: -i * 7, to: today) ?? today
            let record = BodyCompositionRecord(
                date: date,
                weight: 75.0 - Double(i) * 0.3,
                bodyFatPercentage: 18.0 + Double(i) * 0.2,
                muscleMass: 32.0 + Double(i) * 0.1
            )
            context.insert(record)
        }
    }

    // MARK: - Injury Records

    @MainActor
    private static func seedInjuryRecords(into context: ModelContext) {
        let record = InjuryRecord(
            bodyPart: .knee,
            bodySide: .left,
            severity: .minor,
            startDate: Calendar.current.date(byAdding: .day, value: -5, to: Date()) ?? Date(),
            memo: "Mild pain during squats"
        )
        context.insert(record)

        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--uitesting") && arguments.contains("--ui-injury-history-fixture") {
            let recovered = InjuryRecord(
                bodyPart: .shoulder,
                bodySide: .right,
                severity: .moderate,
                startDate: Calendar.current.date(byAdding: .day, value: -20, to: Date()) ?? Date(),
                endDate: Calendar.current.date(byAdding: .day, value: -10, to: Date()) ?? Date(),
                memo: "Recovered shoulder strain"
            )
            context.insert(recovered)
        }
    }

    // MARK: - Habits

    @MainActor
    private static func seedHabitDefinitions(into context: ModelContext, includeTodayLog: Bool) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        let habits: [(name: String, icon: HabitIconCategory, type: HabitType, goal: Double, unit: String?)] = [
            ("Morning Stretch", .fitness, .check, 1.0, nil),
            ("Read", .study, .duration, 30.0, "min"),
            ("Water", .hydration, .count, 8.0, "glasses"),
        ]

        for (index, h) in habits.enumerated() {
            let definition = HabitDefinition(
                name: h.name,
                iconCategory: h.icon,
                habitType: h.type,
                goalValue: h.goal,
                goalUnit: h.unit,
                frequency: .daily,
                sortOrder: index
            )
            context.insert(definition)

            // Add a log for today for the first habit
            if index == 0, includeTodayLog {
                let log = HabitLog(date: today, value: 1.0, completedAt: Date())
                context.insert(log)
                log.habitDefinition = definition
            }
        }

    }


    @MainActor
    private static func seedJournalFixture(into context: ModelContext) {
        let today = Calendar.current.startOfDay(for: Date())
        let date = min(Date(), today.addingTimeInterval(13 * 3600 + 12 * 60))
        let walk = ExerciseRecord(date: date, exerciseType: "Walking", duration: 21 * 60,
                                  isFromHealthKit: true, healthKitWorkoutID: "ui-journal-walk")
        context.insert(walk)
        let waterDescriptor = FetchDescriptor<HabitDefinition>(predicate: #Predicate { $0.name == "Water" })
        guard let water = try? context.fetch(waterDescriptor).first,
              let id = UUID(uuidString: "AC080773-7A2E-4689-928A-2B2F58F6BD93") else { return }
        water.id = id
        water.goalUnit = "mL"
        water.goalValue = 2000
        let log = HabitLog(date: today, value: 1250)
        context.insert(log)
        log.habitDefinition = water
    }

    private static func makeNotificationInsights(
        for scenario: UITestSeedScenario,
        referenceDate: Date = Date()
    ) -> [HealthInsight] {
        let calendar = Calendar.current
        let now = calendar.startOfDay(for: referenceDate)
        var insights: [HealthInsight] = [
            HealthInsight(
                type: .sleepDebt,
                title: String(localized: "Sleep Debt Alert"),
                body: String(localized: "You slept 6 h 20 m last night. Prioritize recovery today."),
                severity: .attention,
                date: calendar.date(byAdding: .minute, value: -15, to: now) ?? now
            ),
            HealthInsight(
                type: .stepGoal,
                title: String(localized: "Step Goal Reached"),
                body: String(localized: "You reached 9,800 steps today. Great momentum."),
                severity: .celebration,
                date: calendar.date(byAdding: .minute, value: -45, to: now) ?? now
            )
        ]

        if ProcessInfo.processInfo.arguments.contains("--ui-health-trend-alert-fixture") {
            insights.insert(HealthInsight(
                type: .healthTrend,
                title: "Health Trend Route Fixture",
                body: "Recent sleep average 4h 40m. Previous average 6h 20m.",
                severity: .attention,
                date: referenceDate,
                route: .healthTrend(metric: .sleep, referenceDate: now)
            ), at: 0)
        }

        if scenario == .notificationRoutingSeeded {
            if ProcessInfo.processInfo.arguments.contains("--ui-competition-notification") {
                insights.insert(HealthInsight(
                    type: .stepGoal,
                    title: "Workout League Route Fixture",
                    body: "Open this week's workout league.",
                    severity: .informational,
                    date: referenceDate,
                    route: .competition
                ), at: 0)
            }
            if ProcessInfo.processInfo.arguments.contains("--ui-goal-inbox-fixture") {
                let steps = CelebrationSnapshot.Metric(label: String(localized: "Steps"), value: 12_345,
                    unit: .steps, reference: 10_000, referenceKind: .goal)
                let water = CelebrationSnapshot.Metric(label: String(localized: "Hydration"), value: 2_150,
                    unit: .milliliters, reference: 2_000, referenceKind: .goal)
                let stepTitle = String(localized: "Step Goal Reached")
                let waterTitle = String(localized: "Water Goal Reached")
                let groupTitle = String(localized: "Daily Goals Reached")
                let stepBody = String(localized: "\(12_345) of \(10_000) steps")
                let waterBody = String(localized: "\(2_150) mL of \(2_000) mL")
                let waterDate = calendar.date(byAdding: .day, value: -1, to: now) ?? now
                let stepDate = calendar.date(byAdding: .day, value: -2, to: now) ?? now
                insights.removeAll { $0.type == .stepGoal }
                insights.insert(contentsOf: [
                    HealthInsight(type: .stepGoal, title: groupTitle, body: "\(stepBody) · \(waterBody)",
                        severity: .celebration, date: now, route: .notificationHub,
                        celebration: CelebrationSnapshot(id: "ui-grouped-goals", occurredAt: now, kind: .goals,
                            title: groupTitle, metrics: [steps, water])),
                    HealthInsight(type: .waterGoal, title: waterTitle, body: waterBody,
                        severity: .celebration, date: waterDate, route: .notificationHub,
                        celebration: CelebrationSnapshot(id: "ui-water-goal", occurredAt: waterDate, kind: .water,
                            title: waterTitle, metrics: [water])),
                    HealthInsight(type: .stepGoal, title: stepTitle, body: stepBody,
                        severity: .celebration, date: stepDate,
                        celebration: CelebrationSnapshot(id: "ui-step-goal", occurredAt: stepDate, kind: .steps,
                            title: stepTitle, metrics: [steps]))
                ], at: 0)
            }
            if ProcessInfo.processInfo.arguments.contains("--ui-design-map-nightly-hrv") {
                insights.insert(EvaluateHealthInsightUseCase.nightlyHRVAlert(value: 38, date: now), at: 0)
            }
            if ProcessInfo.processInfo.arguments.contains("--ui-notification-badge-reveal-fixture") {
                // Use the production reward evaluator so the reveal snapshot and the
                // Personal Records destination describe the same running workout.
                let bundleID = Bundle.main.bundleIdentifier ?? "com.dailve"
                UserDefaults.standard.removeObject(forKey: "\(bundleID).personalRecords.\(WorkoutActivityType.running.rawValue)")
                let workout = WorkoutSummary(
                    id: "ui-test-badge-reveal-running",
                    type: "running",
                    activityType: .running,
                    duration: 1_128,
                    calories: nil,
                    distance: 4_000,
                    date: referenceDate,
                    isFromThisApp: false,
                    averagePace: 282
                )
                let update = PersonalRecordStore.shared.updateIfNewRecordsWithPrevious(workout)
                let outcome = PersonalRecordStore.shared.evaluateReward(
                    for: workout, newPRTypes: update.newTypes, previousRecords: update.previous
                )
                if let event = outcome.representativeEvent,
                   let badgeInsight = EvaluateHealthInsightUseCase.evaluateWorkoutReward(
                       activityName: workout.activityType.typeName,
                       representativeEvent: event,
                       unlockedBadges: outcome.unlockedBadges,
                       celebration: outcome.celebration
                   ) {
                    insights.insert(badgeInsight, at: 0)
                }
                insights.append(
                    HealthInsight(
                        type: .workoutPR,
                        title: "Legacy Personal Records Fixture",
                        body: "Open the existing Personal Records destination.",
                        severity: .celebration,
                        date: referenceDate.addingTimeInterval(-1),
                        route: .activityPersonalRecords
                    )
                )
            }
            if ProcessInfo.processInfo.arguments.contains("--ui-adaptive-notification-preview-fixture") {
                // Both thumbnails use the producer's persisted achievement facts.
                var previews = insights.filter { $0.celebration?.kind == .badge }
                if let steps = EvaluateHealthInsightUseCase.evaluateStepGoal(
                    todaySteps: 12_345, now: referenceDate.addingTimeInterval(-2)
                ) {
                    previews.append(steps)
                }
                return previews
            }
            if ProcessInfo.processInfo.arguments.contains("--ui-design-map-notification-details") {
                let showsWeightChange = ProcessInfo.processInfo.arguments.contains("--ui-body-composition-weight-change")
                insights.insert(contentsOf: [
                    HealthInsight(
                        type: .bmiUpdate,
                        title: String(localized: "Body Composition Update"),
                        body: showsWeightChange
                            ? "BMI: 24.7\n체지방: 23.5%\nWeight: 73.1kg (+0.8)"
                            : "BMI: 24.9\nBody fat: 23.5%",
                        severity: .informational,
                        date: Date(timeIntervalSince1970: 1_794_645_780)
                    ),
                    HealthInsight(
                        type: .stepGoal,
                        title: "Message Route Fixture",
                        body: "A notification message that opens its in-app detail.",
                        severity: .informational,
                        route: .notificationHub
                    ),
                    HealthInsight(
                        type: .stepGoal,
                        title: "Unavailable Route Fixture",
                        body: "A notification whose destination is unavailable.",
                        severity: .informational,
                        route: .notificationHub
                    ),
                    HealthInsight(
                        type: .workoutPR,
                        title: "Personal Records Route Fixture",
                        body: "Open personal records from the notification inbox.",
                        severity: .celebration,
                        route: .activityPersonalRecords
                    )
                ], at: 0)
            }
            insights.insert(contentsOf: [
                HealthInsight(
                    type: .sleepComplete,
                    title: "Bedtime Route Fixture",
                    body: "Wear your Apple Watch to bed to track sleep.",
                    severity: .informational,
                    route: .sleepDetail
                ),
                HealthInsight(
                    type: .postureReminder,
                    title: "Posture Route Fixture",
                    body: "Time for a posture check-up.",
                    severity: .informational
                ),
                HealthInsight(
                    type: .dailyDigest,
                    title: "Daily Digest Route Fixture",
                    body: "Review today's summary.",
                    severity: .informational
                ),
                HealthInsight(
                    type: .lifeChecklistReminder,
                    title: "Life Checklist Route Fixture",
                    body: "Review your checklist.",
                    severity: .informational,
                    route: .notificationHub
                )
            ], at: 0)
            return insights
        }

        guard scenario == .activityExerciseSeeded else {
            return insights
        }

        insights.insert(
            HealthInsight(
                type: .workoutPR,
                title: String(localized: "Workout Detail Route"),
                body: String(localized: "Open the seeded running workout detail route."),
                severity: .celebration,
                date: calendar.date(byAdding: .minute, value: -5, to: now) ?? now,
                route: .workoutDetail(workoutID: activityExerciseMockWorkoutID)
            ),
            at: 0
        )
        insights.insert(
            HealthInsight(
                type: .workoutPR,
                title: String(localized: "Missing Workout Route"),
                body: String(localized: "Open the missing workout fallback screen."),
                severity: .attention,
                date: calendar.date(byAdding: .minute, value: -10, to: now) ?? now,
                route: .workoutDetail(workoutID: activityExerciseMissingWorkoutID)
            ),
            at: 1
        )
        return insights
    }

    private static func readinessRecordProgressSnapshot() -> SharedHealthSnapshot {
        let now = Date()
        let calendar = Calendar.current
        let days = (0..<5).compactMap { calendar.date(byAdding: .day, value: -$0, to: now) }
        return SharedHealthSnapshot(
            hrvSamples: days.prefix(3).map { HRVSample(value: 54, date: $0) },
            todayRHR: 60,
            yesterdayRHR: 60,
            latestRHR: nil,
            rhrCollection: days.map { (date: $0, min: 59, max: 61, average: 60) },
            todaySleepStages: [],
            yesterdaySleepStages: [],
            latestSleepStages: nil,
            sleepDailyDurations: [],
            conditionScore: nil,
            baselineStatus: nil,
            recentConditionScores: [],
            failedSources: [],
            fetchedAt: now
        )
    }

    private static var isMidnightInsightFixture: Bool {
        ProcessInfo.processInfo.environment["DUNE_UI_VITAL_SOURCE"] == "today-brief-empty-today"
    }

    private static func makeSharedHealthSnapshot(fetchedAt: Date) -> SharedHealthSnapshot {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: fetchedAt)
        let midnightInsight = isMidnightInsightFixture

        let hourlyConditionHistory = ProcessInfo.processInfo.arguments.contains("--ui-test-condition-hourly-history")
        let hrvSamples: [HRVSample] = (0..<(hourlyConditionHistory ? 22 : 14)).flatMap { offset -> [HRVSample] in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return [] }
            let hours = hourlyConditionHistory ? [7, 8, 9, 10] : [0]
            return hours.compactMap { hour in
                guard let date = calendar.date(byAdding: .hour, value: hour, to: day) else { return nil }
                return HRVSample(value: 66 - Double(offset) + Double(hour) * 0.1, date: date)
            }
        }

        let rhrCollection: [(date: Date, min: Double, max: Double, average: Double)] = (0..<14).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let average = 54 + Double(min(offset, 5))
            return (date: date, min: average - 1, max: average + 1, average: average)
        }

        let sleepDailyDurations: [SharedHealthSnapshot.SleepDailyDuration] = ProcessInfo.processInfo.arguments.contains("--ui-test-no-sleep-trend") ? [] : (0..<14).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return SharedHealthSnapshot.SleepDailyDuration(
                date: date,
                totalMinutes: 430 - Double(offset * 5),
                stageBreakdown: [
                    .deep: 92 - Double(min(offset, 4) * 3),
                    .rem: 108 - Double(min(offset, 4) * 2),
                    .core: 230 - Double(offset),
                    .awake: 18 + Double(min(offset, 4))
                ]
            )
        }

        // Only the opt-in stress audit adds HRV provenance. The normal seed remains unchanged.
        let stressAuditContributions: [ScoreContribution] = ProcessInfo.processInfo.arguments
            .contains("--ui-visual-stress-fixture")
            ? [.init(factor: .hrv, impact: .neutral, detail: "Synthetic visual audit HRV contribution")]
            : []
        let usesPriorRHRFixture = ProcessInfo.processInfo.arguments
            .contains("--ui-visual-condition-prior-rhr-fixture")
        let conditionComponentDetail: ConditionScoreDetail? = ProcessInfo.processInfo.arguments
            .contains("--ui-visual-condition-components-fixture")
            ? ConditionScoreDetail(
                todayHRV: 60, baselineHRV: 40, zScore: 2,
                stdDev: 10, effectiveStdDev: 10, daysInBaseline: 14,
                todayDate: today, rawScore: 100, todayRHR: usesPriorRHRFixture ? nil : 54,
                baselineRHR: 54, rhrDeltaFromBaseline: 0, rhrBaselineDays: 14,
                displayRHR: usesPriorRHRFixture ? 54 : nil,
                displayRHRDate: usesPriorRHRFixture
                    ? calendar.date(byAdding: .day, value: -1, to: today) : nil
            )
            : nil
        // Opt-in visual boundary fixture; never changes the standard seeded snapshot.
        let arguments = ProcessInfo.processInfo.arguments
        let boundaryScore: Int? = arguments.firstIndex(of: "--ui-condition-score-fixture").flatMap { index in
            guard arguments.indices.contains(index + 1),
                  let score = Int(arguments[index + 1]), (0...100).contains(score) else { return nil }
            return score
        }
        let recentScores: [ConditionScore] = (0..<7).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return ConditionScore(
                score: max(55, 84 - offset * 3),
                date: date,
                contributions: stressAuditContributions
            )
        }

        let todaySleepStages = makeSleepStages(
            day: today,
            deepMinutes: 92,
            remMinutes: 108,
            coreMinutes: 230,
            awakeMinutes: 18
        )
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let yesterdaySleepStages = makeSleepStages(
            day: yesterday,
            deepMinutes: 88,
            remMinutes: 102,
            coreMinutes: 224,
            awakeMinutes: 16
        )

        return SharedHealthSnapshot(
            hrvSamples: midnightInsight ? hrvSamples.filter { $0.date < today } : hrvSamples,
            todayRHR: midnightInsight ? nil : 54,
            yesterdayRHR: 56,
            latestRHR: nil,
            rhrCollection: rhrCollection,
            todaySleepStages: midnightInsight ? [] : todaySleepStages,
            yesterdaySleepStages: yesterdaySleepStages,
            latestSleepStages: midnightInsight ? .init(stages: yesterdaySleepStages, date: yesterday) : nil,
            sleepDailyDurations: midnightInsight ? sleepDailyDurations.filter { $0.date < today } : sleepDailyDurations,
            conditionScore: ConditionScore(score: boundaryScore ?? (conditionComponentDetail == nil ? 84 : 100),
                                           date: today, detail: boundaryScore == nil ? conditionComponentDetail : nil),
            baselineStatus: nil,
            recentConditionScores: recentScores,
            failedSources: [],
            fetchedAt: fetchedAt
        )
    }

    private static func makeSleepStages(
        day: Date,
        deepMinutes: Double,
        remMinutes: Double,
        coreMinutes: Double,
        awakeMinutes: Double
    ) -> [SleepStage] {
        let start = day.addingTimeInterval(60 * 60)
        var cursor = start
        var stages: [SleepStage] = []

        func appendStage(_ stage: SleepStage.Stage, minutes: Double) {
            guard minutes > 0 else { return }
            let duration = minutes * 60
            let end = cursor.addingTimeInterval(duration)
            stages.append(
                SleepStage(
                    stage: stage,
                    duration: duration,
                    startDate: cursor,
                    endDate: end
                )
            )
            cursor = end
        }

        appendStage(.deep, minutes: deepMinutes)
        appendStage(.rem, minutes: remMinutes)
        appendStage(.core, minutes: coreMinutes)
        appendStage(.awake, minutes: awakeMinutes)
        return stages
    }

    private static func makeWeatherSnapshot(
        referenceDate: Date = Date(),
        condition: WeatherConditionType = .clear,
        isDaytime: Bool = true
    ) -> WeatherSnapshot {
        let calendar = Calendar.current
        let hourStart = calendar.dateInterval(of: .hour, for: referenceDate)?.start ?? referenceDate

        let hourlyForecast: [WeatherSnapshot.HourlyWeather] = (0..<6).compactMap { offset in
            guard let hour = calendar.date(byAdding: .hour, value: offset, to: hourStart) else { return nil }
            return WeatherSnapshot.HourlyWeather(
                hour: hour,
                temperature: 18 + Double(offset),
                condition: offset < 3 ? condition : .partlyCloudy,
                feelsLike: 17 + Double(offset),
                humidity: 0.55,
                uvIndex: min(6, 2 + offset),
                windSpeed: 10 + Double(offset),
                precipitationProbability: offset == 4 ? 20 : 5
            )
        }

        let dailyForecast: [WeatherSnapshot.DailyForecast] = (0..<4).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: hourStart) else { return nil }
            return WeatherSnapshot.DailyForecast(
                date: date,
                temperatureMax: 23 + Double(offset),
                temperatureMin: 12 + Double(offset),
                condition: offset == 0 ? condition : (offset == 1 ? .partlyCloudy : .clear),
                precipitationProbabilityMax: offset == 2 ? 25 : 10,
                uvIndexMax: 6 + offset
            )
        }

        return WeatherSnapshot(
            temperature: 21,
            feelsLike: 22,
            condition: condition,
            humidity: 0.56,
            uvIndex: 4,
            windSpeed: 12,
            isDaytime: isDaytime,
            fetchedAt: referenceDate,
            hourlyForecast: hourlyForecast,
            dailyForecast: dailyForecast,
            locationName: "Seoul",
            airQuality: nil
        )
    }
}
#endif
