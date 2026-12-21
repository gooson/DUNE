import Foundation
import Testing
@testable import DUNE

@Suite("WorkoutBadgeCollection")
struct WorkoutBadgeCollectionTests {
    private var key: String { (Bundle.main.bundleIdentifier ?? "com.dailve") + ".workoutRewards.state" }
    private let date = Date(timeIntervalSince1970: 1_700_000_000)

    private func workout(_ id: String, distance: Double = 6_000) -> WorkoutSummary {
        WorkoutSummary(id: id, type: WorkoutActivityType.running.typeName, activityType: .running,
                       duration: 1_000, calories: 300, distance: distance, date: date)
    }

    private func withStore(_ body: (PersonalRecordStore, UserDefaults) throws -> Void) throws {
        let suite = "WorkoutBadgeCollectionTests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(PersonalRecordStore(defaults: defaults), defaults)
    }

    private func revise(_ defaults: UserDefaults, _ change: (inout [String: Any]) -> Void) throws {
        let bytes = try #require(defaults.data(forKey: key))
        var object = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        change(&object)
        defaults.set(try JSONSerialization.data(withJSONObject: object), forKey: key)
    }

    @Test func emptyIncludesSixteenLockedDefinitions() throws {
        try withStore { store, _ in
            #expect(store.collectionBadges().count == 16)
            #expect(store.collectionBadges().allSatisfy { !$0.isUnlocked && $0.earnedAt == nil })
        }
    }

    @Test func firstAwardSurvivesRepeatPRRestartAndRemovedHistory() throws {
        try withStore { store, defaults in
            let first = store.evaluateReward(for: workout("first"), newPRTypes: [.longestDistance])
            let expected = try #require(store.collectionBadges().first { $0.id == "pr-running-longestDistance" })
            #expect(expected.earnedAt == date)
            #expect(expected.award == first.unlockedBadges.last)
            let repeatResult = store.evaluateReward(for: workout("later", distance: 8_000), newPRTypes: [.longestDistance])
            #expect(repeatResult.unlockedBadges.isEmpty)
            try revise(defaults) { $0["history"] = []; $0["processedWorkoutSignatures"] = [:] }
            let reopened = PersonalRecordStore(defaults: defaults)
            #expect(reopened.collectionBadges().first { $0.id == expected.id } == expected)
            #expect(reopened.evaluateReward(for: workout("replay"), newPRTypes: [.longestDistance]).unlockedBadges.isEmpty)
        }
    }

    @Test func highestTierDoesNotFabricateCrossedTierBadges() throws {
        try withStore { store, _ in
            _ = store.evaluateReward(for: workout("tier3", distance: 16_000), newPRTypes: [])
            let earned = store.collectionBadges().filter(\.isUnlocked)
            #expect(earned.map(\.id) == ["milestone-running-distanceMeters-tier-3"])
            guard case .milestone(let milestone) = earned.first?.award?.kind else {
                Issue.record("Missing original milestone award"); return
            }
            #expect(milestone.achievedValue == 16_000)
        }
    }

    @Test func legacyGroupedPRIsUndatedAndCurrentBestIsNeverFirstAward() throws {
        try withStore { store, defaults in
            _ = store.evaluateReward(for: workout("group"), newPRTypes: [.longestDistance, .highestCalories])
            _ = store.updateIfNewRecords(workout("new-best", distance: 9_000))
            try revise(defaults) { $0.removeValue(forKey: "badgeReceipts") }
            let entries = store.collectionBadges()
            let prs = entries.filter { $0.id.hasPrefix("pr-") }
            #expect(prs.count == 2)
            #expect(prs.allSatisfy { $0.earnedAt == nil && $0.workoutID == nil })
            for entry in prs {
                guard case .personalRecord(_, let value) = entry.award?.kind else {
                    Issue.record("Missing legacy PR type"); continue
                }
                #expect(value == nil)
            }
            let milestone = try #require(entries.first { $0.id.hasPrefix("milestone-") })
            #expect(milestone.earnedAt == date)
            #expect(milestone.workoutID == "group")
            #expect(milestone.award == nil)
            #expect(milestone.definition?.description == "5K")
        }
    }

    @Test func exactLegacyEvidenceIsPromotedBeforeHistoryIsDiscarded() throws {
        try withStore { store, defaults in
            _ = store.evaluateReward(for: workout("single"), newPRTypes: [.longestDistance])
            try revise(defaults) { $0.removeValue(forKey: "badgeReceipts") }
            let legacy = try #require(store.collectionBadges().first { $0.id == "pr-running-longestDistance" })
            #expect(legacy.earnedAt == date)
            _ = store.evaluateReward(for: workout("new-callback"), newPRTypes: [])
            try revise(defaults) { $0["history"] = [] }
            #expect(store.collectionBadges().first { $0.id == legacy.id } == legacy)
        }
    }

    @Test func unknownMalformedAndLegacyCumulativeKeysStayVisibleWithoutDates() throws {
        try withStore { store, defaults in
            let keys = ["unknown-future", "pr-unknown-type", "milestone-running-distanceMeters-tier-99", "badge-first-pr"]
            let object: [String: Any] = ["milestoneTierByActivity": [:], "unlockedBadges": keys + keys,
                "totalPoints": 0, "level": 1, "history": [], "processedWorkoutSignatures": [:]]
            defaults.set(try JSONSerialization.data(withJSONObject: object), forKey: key)
            let entries = store.collectionBadges()
            #expect(entries.count == 19)
            #expect(Set(entries.filter(\.isUnlocked).map(\.id)) == Set(keys))
            #expect(entries.allSatisfy { $0.earnedAt == nil && $0.award == nil })
            #expect(store.evaluateBadges(stats: .empty) == Set(keys))
        }
    }

    @Test func cumulativeFirstUnlockDateIsImmutableAndPortable() throws {
        try withStore { store, defaults in
            let stats = BadgeEvaluationStats(totalPRCount: 1, distinctPRKindCount: 1, totalVolumeKg: 0,
                bestStreakDays: 0, totalWorkoutCount: 1, daysSinceFirstWorkout: 0, bestImprovementPercent: 0, bestPacePerKm: 0)
            store.evaluateBadges(stats: stats, earnedAt: date)
            store.evaluateBadges(stats: stats, earnedAt: date.addingTimeInterval(999))
            let entries = PersonalRecordStore(defaults: defaults).collectionBadges().filter(\.isUnlocked)
            #expect(entries.count == 2)
            #expect(entries.allSatisfy { $0.earnedAt == date && $0.award == nil })
        }
    }

    @Test func recoveryUsesOldestQualifyingWorkoutAndKeepsConfirmedDates() throws {
        try withStore { store, defaults in
            let latest = workout("latest", distance: 12_000)
            _ = store.updateIfNewRecords(latest)
            _ = store.evaluateReward(for: latest, newPRTypes: [.longestDistance, .highestCalories])
            let confirmed = try #require(store.collectionBadges().first { $0.id == "pr-running-highestCalories" })
            try revise(defaults) { state in
                var receipts = state["badgeReceipts"] as? [String: Any] ?? [:]
                receipts.removeValue(forKey: "pr-running-longestDistance")
                state["badgeReceipts"] = receipts
                state["history"] = []
            }
            let firstDate = date.addingTimeInterval(-86_400 * 100)
            let earlier = WorkoutSummary(id: "earliest", type: "Running", activityType: .running,
                duration: 900, calories: 100, distance: 2_000, date: firstDate)
            let before = store.rewardSummary()
            let keys = store.unlockedBadgeKeySet()
            let sessions = WorkoutBadgeHistoryRecovery.sessions(workouts: [latest, earlier], local: [], excluding: [])
            #expect(store.restoreBadgeDates(sessions: sessions, now: date) == 1)
            let restored = try #require(PersonalRecordStore(defaults: defaults).collectionBadges()
                .first { $0.id == "pr-running-longestDistance" })
            #expect(restored.earnedAt == firstDate)
            #expect(restored.workoutID == "earliest")
            #expect(restored.isReconstructed)
            let after = try #require(store.collectionBadges().first { $0.id == confirmed.id })
            #expect(after.earnedAt == confirmed.earnedAt)
            #expect(after.workoutID == confirmed.workoutID)
            #expect(after.award == confirmed.award)
            #expect(after.currentRecord?.value == confirmed.currentRecord?.value)
            #expect(after.currentRecord?.workoutContext?.distance == latest.distance)
            #expect(store.rewardSummary() == before)
            #expect(store.unlockedBadgeKeySet() == keys)
            #expect(store.rewardHistory().isEmpty)
            #expect(store.restoreBadgeDates(sessions: sessions, now: date) == 0)
        }
    }

    @Test func collectionDisplaysFifteenKilometerCurrentBestWithoutChangingFirstAwardOrRewards() throws {
        try withStore { store, _ in
            let firstDate = date.addingTimeInterval(-86_400 * 10)
            let first = WorkoutSummary(id: "first-446", type: "Running", activityType: .running,
                duration: 1_500, calories: 260, distance: 4_460, date: firstDate)
            let newest = WorkoutSummary(id: "today-15k", type: "Running", activityType: .running,
                duration: 4_500, calories: 850, distance: 15_000, date: date,
                heartRateAvg: 151, averagePace: 300, elevationAscended: 81, stepCount: 18_000)
            _ = store.updateIfNewRecords(first)
            _ = store.evaluateReward(for: first, newPRTypes: [.longestDistance])
            let before = store.rewardSummary()
            let keys = store.unlockedBadgeKeySet()
            _ = store.restoreBadgeDates(sessions: [.init(workout: newest), .init(workout: first)], now: date)
            let badge = try #require(store.collectionBadges().first { $0.id == "pr-running-longestDistance" })
            #expect(badge.currentRecord?.value == 15_000)
            #expect(badge.currentRecord?.date == date)
            #expect(badge.currentRecord?.workoutID == newest.id)
            #expect(badge.currentRecord?.workoutContext == .init(duration: 4_500, distance: 15_000,
                calories: 850, averagePace: 300, averageHeartRate: 151, elevationAscended: 81, stepCount: 18_000))
            #expect(badge.earnedAt == firstDate)
            #expect(badge.award?.kind == .personalRecord(.longestDistance, value: 4_460))
            #expect(store.records(for: .running)[.longestDistance]?.value == 4_460)
            #expect(store.rewardSummary() == before)
            #expect(store.unlockedBadgeKeySet() == keys)
            // A subsequent actual workout callback can still award the new PR normally.
            #expect(store.updateIfNewRecords(newest).contains(.longestDistance))
        }
    }

    @Test func currentWinnerDoesNotBorrowMeasurementsFromAnotherWorkout() throws {
        let best = WorkoutSummary(id: "best", type: "Running", activityType: .running,
            duration: 0, calories: nil, distance: 15_000, date: date.addingTimeInterval(-100))
        let rich = WorkoutSummary(id: "other", type: "Running", activityType: .running,
            duration: 1_800, calories: 400, distance: 5_000, date: date, heartRateAvg: 140,
            averagePace: 360, elevationAscended: 35, stepCount: 6_000)
        let result = WorkoutBadgeHistoryRecovery.analyze(unlocked: ["pr-running-longestDistance"],
            sessions: [.init(workout: rich), .init(workout: best)], history: [], records: [:],
            now: date, calendar: .current)
        let current = try #require(result.currentRecords["pr-running-longestDistance"])
        #expect(current.workoutID == best.id)
        #expect(current.workoutContext == .init(distance: 15_000))
    }

    @Test func changedSampleCannotEnrichADifferentRetainedWinningValue() throws {
        let key = "pr-running-longestDistance"
        let cached = PersonalRecord(type: .longestDistance, value: 15_000, date: date, workoutID: "changed")
        let changed = WorkoutSummary(id: "changed", type: "Running", activityType: .running,
            duration: 1_500, calories: 200, distance: 5_000, date: date, heartRateAvg: 140)
        let result = WorkoutBadgeHistoryRecovery.analyze(unlocked: [key], sessions: [.init(workout: changed)],
            history: [], records: [.running: [.longestDistance: cached]], now: date, calendar: .current)
        let current = try #require(result.currentRecords[key])
        #expect(current.value == 15_000)
        #expect(current.workoutContext == .init(distance: 15_000))
    }

    @Test func missingPrimaryReadingDoesNotReplaceCachedWinnerContext() throws {
        let key = "pr-running-longestDistance"
        let cached = PersonalRecord(type: .longestDistance, value: 15_000, date: date,
                                    workoutID: "partial", heartRateAvg: 150)
        let partial = WorkoutSummary(id: "partial", type: "Running", activityType: .running,
            duration: 1_500, calories: 200, distance: nil, date: date, heartRateAvg: 140)
        let result = WorkoutBadgeHistoryRecovery.analyze(unlocked: [key], sessions: [.init(workout: partial)],
            history: [], records: [.running: [.longestDistance: cached]], now: date, calendar: .current)
        let current = try #require(result.currentRecords[key])
        #expect(current.value == 15_000)
        #expect(current.workoutContext == .init(distance: 15_000, averageHeartRate: 150))
    }

    @Test func workoutContextRejectsInvalidReadingsWithoutDerivingPace() {
        let invalid = WorkoutBadgeWorkoutContext(duration: .infinity, distance: -.infinity, calories: -1,
            averagePace: .nan, averageHeartRate: 0, elevationAscended: -1, stepCount: .nan)
        #expect(invalid == .init())
        let actual = WorkoutBadgeWorkoutContext(workout: workout("no-pace"))
        #expect(actual.averagePace == nil)
        #expect(actual.averageHeartRate == nil)
        #expect(WorkoutBadgeWorkoutContext(elevationAscended: 0).elevationAscended == 0)
    }

    @Test func mergedHealthAndLocalHistoryPreservesAvailableHeartRate() throws {
        let remote = WorkoutSummary(id: "linked", type: "Running", activityType: .running,
            duration: 1_800, calories: nil, distance: 6_000, date: date, heartRateAvg: 145)
        let local = WorkoutSummary(id: "linked", type: "Running", activityType: .running,
            duration: 1_700, calories: 310, distance: nil, date: date,
            heartRateAvg: 150, averagePace: 300, elevationAscended: 20, stepCount: 7_000)
        let sessions = WorkoutBadgeHistoryRecovery.sessions(workouts: [remote], local: [.init(workout: local)], excluding: [])
        let result = WorkoutBadgeHistoryRecovery.analyze(unlocked: ["pr-running-longestDistance"],
            sessions: sessions, history: [], records: [:], now: date, calendar: .current)
        #expect(result.currentRecords["pr-running-longestDistance"]?.workoutContext == .init(
            duration: 1_800, distance: 6_000, calories: 310, averagePace: 300,
            averageHeartRate: 145, elevationAscended: 20, stepCount: 7_000))
    }

    @Test func cachedWinnerContextSurvivesTiesAndUsesOnlyMatchingWorkout() throws {
        let key = "pr-running-fastestPace"
        let cached = PersonalRecord(type: .fastestPace, value: 300, date: date, workoutID: "cached", heartRateAvg: 155)
        let other = WorkoutSummary(id: "other", type: "Running", activityType: .running,
            duration: 1_500, calories: 200, distance: 5_000, date: date, averagePace: 300)
        let matching = WorkoutSummary(id: "cached", type: "Running", activityType: .running,
            duration: 3_000, calories: 500, distance: 10_000, date: date, averagePace: 300)
        let result = WorkoutBadgeHistoryRecovery.analyze(unlocked: [key],
            sessions: [.init(workout: other), .init(workout: matching)], history: [],
            records: [.running: [.fastestPace: cached]], now: date, calendar: .current)
        let current = try #require(result.currentRecords[key])
        #expect(current.workoutID == "cached")
        #expect(current.workoutContext?.distance == 10_000)
        #expect(current.workoutContext?.averageHeartRate == 155)
        let bare = WorkoutBadgeCurrentRecord(value: 300, date: date, workoutID: "cached",
            workoutContext: .init(record: cached))
        #expect(bare.preferred(to: current, lowerIsBetter: true).workoutContext == current.workoutContext)
        let faster = WorkoutBadgeCurrentRecord(value: 299, date: date, workoutID: "faster")
        #expect(faster.preferred(to: current, lowerIsBetter: true) == faster)
    }

    @Test func stairsWithMissingFirstAwardValueDisplaysActualDurationAndMachineRecords() throws {
        try withStore { store, defaults in
            let first = WorkoutSummary(id: "old-stairs", type: "Stair Climbing", activityType: .stairClimbing,
                duration: 1_800, calories: nil, distance: nil, date: date.addingTimeInterval(-86_400))
            _ = store.evaluateReward(for: first, newPRTypes: [.longestDuration])
            let key = "pr-stairClimbing-longestDuration"
            try revise(defaults) { state in
                var receipts = state["badgeReceipts"] as? [String: Any] ?? [:]
                var receipt = receipts[key] as? [String: Any] ?? [:]
                receipt.removeValue(forKey: "award")
                receipts[key] = receipt
                state["badgeReceipts"] = receipts
            }
            let actual = WorkoutSummary(id: "today-stairs", type: "Stair Climbing", activityType: .stairClimbing,
                duration: 2_538, calories: 386, distance: nil, date: date, stepCount: 2_048, flightsClimbed: 128)
            _ = store.restoreBadgeDates(sessions: [.init(workout: first), .init(workout: actual,
                stairMetrics: .init(averageLevel: 7.2, maximumLevel: 10))], now: date)
            let badge = try #require(store.collectionBadges().first { $0.id == key })
            #expect(badge.award?.kind == .personalRecord(.longestDuration, value: nil))
            #expect(badge.earnedAt == first.date)
            #expect(badge.currentRecord?.value == 2_538)
            #expect(badge.currentRecord?.stairs?.floors == .measured(128))
            #expect(badge.currentRecord?.stairs?.averageLevel == 7.2)
            #expect(badge.currentRecord?.stairs?.maximumLevel == 10)
            #expect(badge.currentRecord?.stairs?.calories == 386)
        }
    }

    @Test func cumulativeProgressAndMilestoneRecordReflectWorkoutEvidence() throws {
        try withStore { store, _ in
            let old = workout("old-5k")
            _ = store.evaluateReward(for: old, newPRTypes: [])
            _ = store.evaluateBadges(stats: .init(totalPRCount: 0, distinctPRKindCount: 0,
                totalVolumeKg: 1_000, bestStreakDays: 0, totalWorkoutCount: 1,
                daysSinceFirstWorkout: 0, bestImprovementPercent: 0, bestPacePerKm: 0), earnedAt: date)
            let newest = workout("next-15k", distance: 15_000)
            let lift = WorkoutSummary(id: "weights", type: "Strength", activityType: .traditionalStrengthTraining,
                duration: 1_200, calories: nil, distance: nil, date: date)
            _ = store.restoreBadgeDates(sessions: [.init(workout: old), .init(workout: newest),
                .init(workout: lift, liftName: "squat", sets: [.init(weight: 100, reps: 10)], volume: 1_500)], now: date)
            let badges = store.collectionBadges()
            #expect(badges.first { $0.id == "milestone-running-distanceMeters-tier-1" }?.currentRecord?.value == 15_000)
            #expect(badges.first { $0.id == "badge-1k-volume" }?.goalProgress?.value == 1_500)
            #expect(badges.first { $0.id == "badge-10k-volume" }?.goalProgress?.target == 10_000)
            #expect(badges.first { $0.id == "badge-10k-volume" }?.isUnlocked == false)
        }
    }

    @Test func aLegacyStairBadgeWithNoMatchingMetricStillShowsTheRecentActualWorkout() throws {
        try withStore { store, _ in
            let old = WorkoutSummary(id: "legacy-stair-distance", type: "Stair Climbing", activityType: .stairClimbing,
                duration: 1_200, calories: nil, distance: nil, date: date.addingTimeInterval(-86_400))
            _ = store.evaluateReward(for: old, newPRTypes: [.longestDistance])
            let current = WorkoutSummary(id: "new-stairs", type: "Stair Climbing", activityType: .stairClimbing,
                duration: 2_538, calories: 386, distance: nil, date: date, flightsClimbed: 128)
            _ = store.restoreBadgeDates(sessions: [.init(workout: current)], now: date)
            let badge = try #require(store.collectionBadges().first { $0.id == "pr-stairClimbing-longestDistance" })
            #expect(badge.currentRecord == nil)
            #expect(badge.latestStairWorkout?.workoutID == current.id)
            #expect(badge.latestStairWorkout?.metrics.duration == 2_538)
            #expect(badge.latestStairWorkout?.metrics.floors == .measured(128))
        }
    }

    @Test func liveCumulativeProgressRefreshesWithoutANewBadgeAndPreservesBroaderHistory() throws {
        try withStore { store, _ in
            func stats(volume: Double) -> BadgeEvaluationStats {
                .init(totalPRCount: 0, distinctPRKindCount: 0, totalVolumeKg: volume,
                    bestStreakDays: 0, totalWorkoutCount: 1, daysSinceFirstWorkout: 0,
                    bestImprovementPercent: 0, bestPacePerKm: 0)
            }
            _ = store.evaluateBadges(stats: stats(volume: 500), earnedAt: date)
            _ = store.evaluateBadges(stats: stats(volume: 900), earnedAt: date)
            #expect(store.collectionBadges().first { $0.id == "badge-1k-volume" }?.goalProgress?.value == 900)
            let lift = WorkoutSummary(id: "weights", type: "Strength", activityType: .traditionalStrengthTraining,
                duration: 1_200, calories: nil, distance: nil, date: date)
            _ = store.restoreBadgeDates(sessions: [.init(workout: lift, volume: 1_500)], now: date)
            _ = store.evaluateBadges(stats: stats(volume: 1_100), earnedAt: date)
            #expect(store.collectionBadges().first { $0.id == "badge-1k-volume" }?.goalProgress?.value == 1_500)
            _ = store.evaluateBadges(stats: stats(volume: 1_600), earnedAt: date)
            #expect(store.collectionBadges().first { $0.id == "badge-1k-volume" }?.goalProgress?.value == 1_600)
        }
    }

    @Test func recoveryRefinesRecordFallbackWhenEarlierHistorySyncs() throws {
        try withStore { store, defaults in
            let latest = workout("latest")
            _ = store.updateIfNewRecords(latest)
            _ = store.evaluateReward(for: latest, newPRTypes: [.longestDistance])
            try revise(defaults) { state in
                state["badgeReceipts"] = [:]
                state["history"] = []
            }
            _ = store.restoreBadgeDates(sessions: [], now: date)
            let key = "pr-running-longestDistance"
            #expect(store.collectionBadges().first { $0.id == key }?.earnedAt == date)
            let oldDate = date.addingTimeInterval(-86_400)
            let old = WorkoutSummary(id: "old", type: "Running", activityType: .running,
                duration: 500, calories: nil, distance: 2_000, date: oldDate)
            _ = store.restoreBadgeDates(sessions: [.init(workout: old)], now: date)
            #expect(store.collectionBadges().first { $0.id == key }?.earnedAt == oldDate)
            // Losing access temporarily must not discard a date already recovered.
            _ = store.restoreBadgeDates(sessions: [], now: date)
            #expect(store.collectionBadges().first { $0.id == key }?.earnedAt == oldDate)
        }
    }

    @Test func replayRecoversEveryCumulativeBadgeAndExistingMilestone() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let firstDate = date.addingTimeInterval(-400 * 86_400)
        var sessions: [WorkoutBadgeHistoryRecovery.Session] = []
        for index in 0..<101 {
            let day = firstDate.addingTimeInterval(Double(index) * 86_400)
            let running = WorkoutSummary(id: "run-\(index)", type: "Running", activityType: .running,
                duration: 1_000 + Double(index), calories: 200 + Double(index),
                distance: 5_000 + Double(index) * 100, date: day,
                averagePace: 290, elevationAscended: 50)
            sessions.append(.init(workout: running))
            let strength = WorkoutSummary(id: "lift-\(index)", type: "Squat", activityType: .traditionalStrengthTraining,
                duration: 2_000, calories: nil, distance: nil, date: day.addingTimeInterval(3_600))
            let weight = index == 0 ? 50.0 : 100.0
            sessions.append(.init(workout: strength, liftName: "squat",
                sets: [.init(weight: weight, reps: 5)], volume: 1_000 * (index == 0 ? 1 : 2)))
        }
        let catalog = Set(WorkoutBadgeDefinition.allDefinitions(unlockedKeys: []).map(\.id))
        let milestone = "milestone-running-distanceMeters-tier-2"
        let keySet = catalog.union([milestone, "pr-running-longestDistance", "unrecognized-key"])
        let recovered = WorkoutBadgeHistoryRecovery.recover(unlocked: keySet,
            sessions: sessions.reversed(), history: [], records: [:], now: date, calendar: calendar)
        #expect(Set(recovered.keys) == keySet.subtracting(["unrecognized-key"]))
        #expect(recovered["badge-first-workout"]?.earnedAt == firstDate)
        #expect(recovered["badge-7-streak"]?.earnedAt == firstDate.addingTimeInterval(6 * 86_400 + 3_600))
        #expect(recovered["badge-100-workouts"]?.earnedAt == firstDate.addingTimeInterval(99 * 86_400))
        #expect(recovered["badge-double-lift"]?.earnedAt == firstDate.addingTimeInterval(86_400 + 3_600))
        #expect(recovered["badge-365-days"]?.earnedAt == calendar.date(byAdding: .day, value: 365, to: firstDate))
        #expect(recovered[milestone]?.earnedAt == firstDate.addingTimeInterval(50 * 86_400))
        #expect(recovered["pr-running-longestDistance"]?.earnedAt == firstDate)
        #expect(recovered.values.allSatisfy { $0.reconstructed == true })
    }

    @Test func linkedWorkoutsAreDeduplicatedAndDeletedRecordsExcluded() throws {
        let linkedID = UUID()
        let summary = workout("linked")
        let local = WorkoutBadgeHistoryRecovery.Session(workout: summary, localRecordID: linkedID,
            liftName: "lift", sets: [.init(weight: 50, reps: 10)], volume: 500)
        let sessions = WorkoutBadgeHistoryRecovery.sessions(workouts: [summary, summary], local: [local], excluding: [])
        #expect(sessions.count == 1)
        #expect(sessions.first?.volume == 500)
        let recovered = WorkoutBadgeHistoryRecovery.recover(unlocked: ["badge-1k-volume"],
            sessions: sessions, history: [], records: [:], now: date, calendar: .current)
        #expect(recovered.isEmpty)
        #expect(WorkoutBadgeHistoryRecovery.sessions(workouts: [], local: [local],
            excluding: ["record-\(linkedID.uuidString)"]).isEmpty)
    }

    @Test func originalReceiptOverridesReconstructedDateEvenWhenDifferent() {
        let inferred = WorkoutBadgeReceipt(award: nil, earnedAt: date, workoutID: "old", reconstructed: true)
        let original = WorkoutBadgeReceipt(award: nil, earnedAt: date.addingTimeInterval(100), workoutID: "exact")
        #expect(inferred.supplementing(original) == original)
        #expect(original.supplementing(inferred) == original)
    }

    @Test func retainedSignatureRecoversDateWhenWorkoutMetricsAreUnavailable() throws {
        try withStore { store, defaults in
            _ = store.evaluateReward(for: workout("original"), newPRTypes: [.longestDistance])
            try revise(defaults) { state in
                state["badgeReceipts"] = [:]
                state["history"] = []
            }
            let missingMetrics = WorkoutSummary(id: "original", type: "Running", activityType: .running,
                duration: 0, calories: nil, distance: nil, date: date)
            #expect(store.restoreBadgeDates(sessions: [.init(workout: missingMetrics)], now: date) == 2)
            let restored = store.collectionBadges().filter(\.isUnlocked)
            #expect(restored.count == 2)
            #expect(restored.allSatisfy { $0.earnedAt == date && $0.isReconstructed })
        }
    }

    @Test func shortWorkoutsCountTowardWorkoutGoalsButNotStreaks() throws {
        let sessions: [WorkoutBadgeHistoryRecovery.Session] = (0..<7).map { index in
            let summary = WorkoutSummary(id: "short-\(index)", type: "Walking", activityType: .walking,
                duration: 60, calories: nil, distance: 100,
                date: date.addingTimeInterval(Double(index - 7) * 86_400))
            return .init(workout: summary)
        }
        let result = WorkoutBadgeHistoryRecovery.recover(unlocked: ["badge-first-workout", "badge-7-streak"],
            sessions: sessions, history: [], records: [:], now: date, calendar: .current)
        #expect(result["badge-first-workout"] != nil)
        #expect(result["badge-7-streak"] == nil)
    }

    @Test func actualHistoryCapRetainsOriginalAward() throws {
        try withStore { store, defaults in
            _ = store.evaluateReward(for: workout("first"), newPRTypes: [.longestDistance])
            let first = store.collectionBadges().first { $0.id == "pr-running-longestDistance" }
            // Fill the existing ledger rather than doing hundreds of unrelated evaluations.
            let events = (0..<500).map { index in
                WorkoutRewardEvent(id: "filler-\(index)", workoutID: "filler-\(index)",
                    activityTypeRawValue: "running", date: date.addingTimeInterval(Double(index + 1)),
                    kind: .personalRecord, title: "", detail: "", pointsAwarded: 0, levelAfterEvent: nil)
            }
            let encoded = try JSONEncoder().encode(events)
            let json = try JSONSerialization.jsonObject(with: encoded)
            try revise(defaults) { $0["history"] = json }
            _ = store.evaluateReward(for: workout("next"), newPRTypes: [.highestCalories])
            #expect(store.rewardHistory(limit: 0).count == 500)
            #expect(store.collectionBadges().first { $0.id == "pr-running-longestDistance" } == first)
        }
    }

    @Test func notificationObserversCanReadCollectionWithoutReenteringLock() throws {
        try withStore { store, _ in
            let observer = NotificationCenter.default.addObserver(forName: .workoutBadgeCollectionDidChange,
                                                                  object: nil, queue: nil) { _ in
                _ = store.collectionBadges()
            }
            defer { NotificationCenter.default.removeObserver(observer) }
            _ = store.evaluateReward(for: workout("notify"), newPRTypes: [.longestDistance])
            #expect(store.collectionBadges().contains { $0.id == "pr-running-longestDistance" && $0.isUnlocked })
        }
    }

    @Test func milestoneReceiptKeyRejectsMismatchedMetricAndTier() {
        let valid = WorkoutMilestoneAchievement(metric: .distanceMeters, tier: 1, threshold: 5_000, achievedValue: 6_000)
        let wrongMetric = WorkoutMilestoneAchievement(metric: .stepCount, tier: 1, threshold: 5_000, achievedValue: 6_000)
        let wrongTier = WorkoutMilestoneAchievement(metric: .distanceMeters, tier: 2, threshold: 5_000, achievedValue: 6_000)
        let key = "milestone-running-distanceMeters-tier-1"
        for (milestone, expected) in [(valid, true), (wrongMetric, false), (wrongTier, false)] {
            let receipt = WorkoutBadgeReceipt(award: .init(activityType: .running, kind: .milestone(milestone)), earnedAt: date, workoutID: "workout")
            #expect(receipt.isValid(for: key) == expected)
        }
    }

    @Test func receiptValidationAndCompatibleEnrichment() {
        let award = WorkoutBadgeAward(activityType: .running, kind: .personalRecord(.longestDistance, value: 6_000))
        let full = WorkoutBadgeReceipt(award: award, earnedAt: date, workoutID: "one")
        let partial = WorkoutBadgeReceipt(award: nil, earnedAt: date, workoutID: "one")
        #expect(full.isValid(for: "pr-running-longestDistance"))
        #expect(!full.isValid(for: "pr-walking-longestDistance"))
        #expect(partial.supplementing(full) == full)
        #expect(full.supplementing(.init(award: award, earnedAt: date.addingTimeInterval(1), workoutID: "one")) == nil)
        #expect(!WorkoutBadgeReceipt(award: award, earnedAt: date, workoutID: nil).isValid(for: "pr-running-longestDistance"))
        #expect(!WorkoutBadgeReceipt(award: .init(activityType: .running, kind: .personalRecord(.longestDistance, value: -1)),
            earnedAt: date, workoutID: "one").isValid(for: "pr-running-longestDistance"))
    }
}
