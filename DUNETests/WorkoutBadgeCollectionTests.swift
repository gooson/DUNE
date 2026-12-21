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
