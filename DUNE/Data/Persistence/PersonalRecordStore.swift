import Foundation

extension Notification.Name {
    static let workoutBadgeCollectionDidChange = Notification.Name("workoutBadgeCollectionDidChange")
}

/// Persists personal records and reward progression in UserDefaults.
/// Key prefix uses bundle identifier for test/production isolation (correction #76).
final class PersonalRecordStore: @unchecked Sendable {
    static let shared = PersonalRecordStore()

    private let defaults: UserDefaults
    private let recordKeyPrefix: String
    private let rewardStateKey: String
    // Derived display only; refreshing a collection never consumes a new PR reward.
    private var collectionRecords: [String: WorkoutBadgeCurrentRecord] = [:]
    private var collectionStats: BadgeEvaluationStats?
    private var historyBadgeStats: BadgeEvaluationStats?
    private var liveBadgeStats: BadgeEvaluationStats?
    private var collectionExcludedWorkoutIDs: Set<String> = []
    private var collectionStairWorkouts: [WorkoutActivityType: WorkoutBadgeStairWorkout] = [:]

    private static let maxRewardHistoryEntries = 500
    private static let maxProcessedWorkoutEntries = 2_000

    private enum RewardPoints {
        static let milestonePerTier = 40
        static let personalRecordPerType = WorkoutRewardEvent.personalRecordPointsPerType
        static let pointsPerLevel = 200
    }

    private struct RewardState: Codable {
        var milestoneTierByActivity: [String: Int] = [:]
        var unlockedBadges: [String] = []
        var totalPoints: Int = 0
        var level: Int = 1
        var history: [WorkoutRewardEvent] = []
        var processedWorkoutSignatures: [String: String] = [:]
        var badgeReceipts: [String: WorkoutBadgeReceipt]?
    }

    private static let mutationLock = NSLock()

    /// Scoped and synchronous so a native callback and archive commit cannot interleave preferences writes.
    static func withMutationLock<Result>(_ operation: () throws -> Result) rethrows -> Result {
        mutationLock.lock()
        defer { mutationLock.unlock() }
        return try operation()
    }

    struct RewardSignature {
        let activity: String
        let milestone: String
        let credited: Set<PersonalRecordType>

        init?(_ value: String) {
            let parts = value.split(separator: "|", omittingEmptySubsequences: false)
            guard parts.count == 3, WorkoutActivityType(rawValue: String(parts[0])) != nil, !parts[1].isEmpty else { return nil }
            let names = parts[2].isEmpty ? [] : parts[2].split(separator: ",", omittingEmptySubsequences: false)
            let types = names.compactMap { PersonalRecordType(rawValue: String($0)) }
            guard types.count == names.count, Set(types).count == types.count else { return nil }
            activity = String(parts[0])
            milestone = String(parts[1])
            credited = Set(types)
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let bundlePrefix = Bundle.main.bundleIdentifier ?? "com.dailve"
        self.recordKeyPrefix = bundlePrefix + ".personalRecords."
        self.rewardStateKey = bundlePrefix + ".workoutRewards.state"
    }

    /// Returns current records for the given activity type.
    func records(for activityType: WorkoutActivityType) -> [PersonalRecordType: PersonalRecord] {
        Self.withMutationLock { readRecords(for: activityType) }
    }

    // Decode failure removes corrupt persisted data, so even this read requires the mutation lock.
    private func readRecords(for activityType: WorkoutActivityType) -> [PersonalRecordType: PersonalRecord] {
        let key = recordKeyPrefix + activityType.rawValue
        guard let data = defaults.data(forKey: key) else { return [:] }
        do {
            return try JSONDecoder().decode([PersonalRecordType: PersonalRecord].self, from: data)
        } catch {
            // Corrupted data — reset
            defaults.removeObject(forKey: key)
            return [:]
        }
    }

    /// Checks a workout against existing records and updates if any new PRs.
    /// Returns the list of newly achieved PR types.
    @discardableResult
    func updateIfNewRecords(_ workout: WorkoutSummary) -> [PersonalRecordType] {
        updateIfNewRecordsWithPrevious(workout).newTypes
    }

    /// Returns the exact previous winners observed by this mutation, even during concurrent sync.
    func updateIfNewRecordsWithPrevious(
        _ workout: WorkoutSummary
    ) -> (newTypes: [PersonalRecordType], previous: [PersonalRecordType: PersonalRecord]) {
        Self.mutationLock.lock()
        var notifyCollection = false
        defer {
            Self.mutationLock.unlock()
            if notifyCollection {
                NotificationCenter.default.post(name: .workoutBadgeCollectionDidChange, object: nil)
            }
        }
        let existing = readRecords(for: workout.activityType)
        let newTypes = PersonalRecordService.detectNewRecords(workout: workout, existingRecords: existing)
        let previousWinners = existing.compactMap { $0.value.workoutID == workout.id ? $0.key : nil }
        guard !newTypes.isEmpty || !previousWinners.isEmpty else { return ([], existing) }
        let observed = PersonalRecordService.buildRecords(from: workout, types: Array(Set(newTypes + previousWinners)))
        var updated = existing
        for (type, record) in observed {
            if newTypes.contains(type) { updated[type] = record }
            else if let combined = existing[type]?.supplementingContext(from: record, preserveExistingOnConflict: true) {
                updated[type] = combined
            }
        }
        if updated != existing { saveRecords(updated, for: workout.activityType) }
        if !newTypes.isEmpty {
            let unlocked = Set(loadRewardState().unlockedBadges)
            notifyCollection = newTypes.contains {
                unlocked.contains("pr-\(workout.activityType.rawValue)-\($0.rawValue)")
            }
        }
        return (newTypes, existing)
    }

    /// Returns all records across all activity types.
    func allRecords() -> [WorkoutActivityType: [PersonalRecordType: PersonalRecord]] {
        var result: [WorkoutActivityType: [PersonalRecordType: PersonalRecord]] = [:]
        for activityType in WorkoutActivityType.allCases {
            let records = records(for: activityType)
            if !records.isEmpty {
                result[activityType] = records
            }
        }
        return result
    }

    /// Returns current reward summary (level, points, badges).
    func rewardSummary() -> WorkoutRewardSummary {
        summary(from: loadRewardState())
    }

    /// Returns whether any reward badge has been unlocked for the given activity type.
    func hasUnlockedBadge(for activityTypeRawValue: String) -> Bool {
        guard !activityTypeRawValue.isEmpty else { return false }

        let state = loadRewardState()
        let milestonePrefix = "milestone-\(activityTypeRawValue)-"
        let prPrefix = "pr-\(activityTypeRawValue)-"

        return state.unlockedBadges.contains(where: {
            $0.hasPrefix(milestonePrefix) || $0.hasPrefix(prPrefix)
        })
    }

    /// Returns current set of unlocked badge keys (both legacy and new definition-based).
    func unlockedBadgeKeySet() -> Set<String> {
        Set(loadRewardState().unlockedBadges)
    }

    /// Evaluates all 16 badge definitions against cumulative stats.
    /// Unlocks any newly qualifying badges and persists them.
    /// Returns the set of all unlocked badge keys after evaluation.
    @discardableResult
    func evaluateBadges(stats: BadgeEvaluationStats, earnedAt: Date = .now) -> Set<String> {
        Self.mutationLock.lock()
        var didChange = false
        defer {
            Self.mutationLock.unlock()
            if didChange { NotificationCenter.default.post(name: .workoutBadgeCollectionDidChange, object: nil) }
        }
        var state = loadRewardState()
        liveBadgeStats = stats
        let updatedStats = historyBadgeStats?.mergingKnownEvidence(stats) ?? stats
        didChange = collectionStats != updatedStats
        collectionStats = updatedStats
        Self.promoteLegacyReceipts(in: &state)
        let currentUnlocked = Set(state.unlockedBadges)
        let newlyUnlocked = WorkoutBadgeDefinition.evaluateUnlocks(
            stats: stats,
            currentUnlocked: currentUnlocked
        )

        if !newlyUnlocked.isEmpty {
            state.unlockedBadges.append(contentsOf: newlyUnlocked)
            for key in newlyUnlocked where earnedAt.timeIntervalSinceReferenceDate.isFinite {
                if state.badgeReceipts == nil { state.badgeReceipts = [:] }
                state.badgeReceipts?[key] = WorkoutBadgeReceipt(award: nil, earnedAt: earnedAt, workoutID: nil)
            }
            saveRewardState(state)
            didChange = true
        }

        return Set(state.unlockedBadges)
    }

    /// Includes the catalog and every persisted unlocked identity without manufacturing crossed tiers.
    func collectionBadges() -> [WorkoutCollectionBadge] {
        Self.withMutationLock {
            var state = loadRewardState()
            Self.promoteLegacyReceipts(in: &state)
            let unlocked = Set(state.unlockedBadges)
            let receipts = state.badgeReceipts ?? [:]
            let definitions = WorkoutBadgeDefinition.allDefinitions(unlockedKeys: unlocked,
                eventDates: receipts.filter { $0.value.isValid(for: $0.key) }.mapValues(\.earnedAt))
            let catalog = Dictionary(uniqueKeysWithValues: definitions.map { ($0.id, $0) })
            let currentGoals = collectionStats.map(WorkoutBadgeDefinition.progressByID(stats:)) ?? [:]
            var cachedRecords: [WorkoutActivityType: [PersonalRecordType: PersonalRecord]] = [:]
            return unlocked.union(catalog.keys).sorted().map { key in
                let receipt = receipts[key].flatMap { $0.isValid(for: key) ? $0 : nil }
                var award = receipt?.award
                var definition = catalog[key]
                var currentRecord = collectionRecords[key]
                var latestStairWorkout: WorkoutBadgeStairWorkout?
                for activity in WorkoutActivityType.allCases {
                    let prPrefix = "pr-\(activity.rawValue)-"
                    let milestonePrefix = "milestone-\(activity.rawValue)-"
                    if key.hasPrefix(prPrefix), let type = PersonalRecordType(rawValue: String(key.dropFirst(prPrefix.count))) {
                        if award == nil { award = .init(activityType: activity, kind: .personalRecord(type, value: nil)) }
                        latestStairWorkout = collectionStairWorkouts[activity]
                        if cachedRecords[activity] == nil { cachedRecords[activity] = readRecords(for: activity) }
                        if let record = cachedRecords[activity]?[type], record.value.isFinite, record.value > 0,
                           record.date.timeIntervalSinceReferenceDate.isFinite, !collectionExcludedWorkoutIDs.contains(record.workoutID) {
                            let cached = WorkoutBadgeCurrentRecord(value: record.value, date: record.date, workoutID: record.workoutID,
                                                                  workoutContext: .init(record: record))
                            currentRecord = cached.preferred(to: currentRecord, lowerIsBetter: type == .fastestPace)
                        }
                    } else if key.hasPrefix(milestonePrefix),
                              let condition = WorkoutActivityType.milestoneThreshold(forKey: String(key.dropFirst(milestonePrefix.count))) {
                        // This value formats the condition only, never the original achieved amount.
                        let threshold = WorkoutMilestoneAchievement(metric: condition.metric, tier: condition.tier,
                            threshold: condition.threshold, achievedValue: condition.threshold)
                        definition = WorkoutBadgeDefinition(id: key, category: .milestone, name: activity.typeName,
                            description: threshold.thresholdLabel, iconName: "medal.fill", isUnlocked: true,
                            unlockedDate: receipt?.earnedAt)
                        latestStairWorkout = collectionStairWorkouts[activity]
                    }
                }
                return WorkoutCollectionBadge(id: key, award: award, definition: definition,
                    earnedAt: receipt?.earnedAt, isUnlocked: unlocked.contains(key),
                    workoutID: receipt?.workoutID, isReconstructed: receipt?.reconstructed == true,
                    currentRecord: currentRecord, goalProgress: currentGoals[key], latestStairWorkout: latestStairWorkout)
            }
        }
    }

    /// A reconstructed date can be improved if older workout data arrives on a later sync.
    func needsBadgeDateRecovery() -> Bool {
        collectionBadges().contains {
            $0.isUnlocked && ($0.award != nil || $0.definition != nil) && ($0.earnedAt == nil || $0.isReconstructed)
        }
    }

    /// Replay historical conditions outside the mutation lock and publish current record evidence.
    /// The award ledger, unlocked keys, PR winners and points are unchanged.
    @discardableResult
    func restoreBadgeDates(
        sessions: [WorkoutBadgeHistoryRecovery.Session], now: Date = .now, calendar: Calendar = .current,
        excluding tombstones: Set<String> = []
    ) -> Int {
        let snapshot = Self.withMutationLock {
            let state = loadRewardState()
            let records = Dictionary(uniqueKeysWithValues: WorkoutActivityType.allCases.map {
                ($0, readRecords(for: $0).filter { !tombstones.contains($0.value.workoutID) })
            })
            let processed = state.processedWorkoutSignatures.compactMapValues { raw -> Set<String>? in
                guard let signature = RewardSignature(raw) else { return nil }
                var keys = Set(signature.credited.map { "pr-\(signature.activity)-\($0.rawValue)" })
                if WorkoutActivityType.milestoneThreshold(forKey: signature.milestone) != nil {
                    keys.insert("milestone-\(signature.activity)-\(signature.milestone)")
                }
                return keys.isEmpty ? nil : keys
            }
            return (Set(state.unlockedBadges), state.history, records, processed)
        }
        let analysis = WorkoutBadgeHistoryRecovery.analyze(
            unlocked: snapshot.0, sessions: sessions, history: snapshot.1,
            records: snapshot.2, processedBadgeKeys: snapshot.3, now: now, calendar: calendar)
        let (count, displayChanged) = Self.withMutationLock {
            var state = loadRewardState()
            let original = state.badgeReceipts ?? [:]
            Self.promoteLegacyReceipts(in: &state)
            var receipts = state.badgeReceipts ?? [:]
            for key in Set(state.unlockedBadges) {
                guard let candidate = analysis.receipts[key] else { continue }
                receipts[key] = receipts[key]?.supplementing(candidate) ?? candidate
            }
            let changed = receipts.filter { original[$0.key] != $0.value }.count
            if changed > 0 {
                state.badgeReceipts = receipts
                saveRewardState(state)
            }
            let records = analysis.currentRecords.filter { state.unlockedBadges.contains($0.key) }
            if collectionExcludedWorkoutIDs != tombstones { liveBadgeStats = nil }
            historyBadgeStats = analysis.stats
            let updatedStats = liveBadgeStats.map(analysis.stats.mergingKnownEvidence) ?? analysis.stats
            let displayChanged = collectionRecords != records || collectionStats != updatedStats
                || collectionStairWorkouts != analysis.latestStairWorkouts
            collectionRecords = records
            collectionStats = updatedStats
            collectionExcludedWorkoutIDs = tombstones
            collectionStairWorkouts = analysis.latestStairWorkouts
            return (changed, displayChanged)
        }
        if count > 0 || displayChanged {
            NotificationCenter.default.post(name: .workoutBadgeCollectionDidChange, object: nil)
        }
        return count
    }

    /// Returns latest reward history events.
    func rewardHistory(limit: Int = 50) -> [WorkoutRewardEvent] {
        let state = loadRewardState()
        guard limit > 0 else {
            return state.history.sorted { $0.date > $1.date }
        }
        return Array(state.history.sorted { $0.date > $1.date }.prefix(limit))
    }

    /// Evaluates milestone + PR reward outcomes for a workout and persists history/level progression.
    /// Idempotent per workout signature to guard duplicate sync callbacks.
    @discardableResult
    func evaluateReward(
        for workout: WorkoutSummary,
        newPRTypes: [PersonalRecordType],
        previousRecords: [PersonalRecordType: PersonalRecord] = [:]
    ) -> WorkoutRewardOutcome {
        Self.mutationLock.lock()
        var didChange = false
        defer {
            Self.mutationLock.unlock()
            if didChange { NotificationCenter.default.post(name: .workoutBadgeCollectionDidChange, object: nil) }
        }
        var state = loadRewardState()
        Self.promoteLegacyReceipts(in: &state)
        let previousSummary = summary(from: state)
        func unchanged() -> WorkoutRewardOutcome {
            WorkoutRewardOutcome(events: [], representativeEvent: nil, unlockedBadges: [], summary: summary(from: state))
        }
        let milestone = workout.activityType.milestoneAchievement(
            distanceMeters: workout.distance,
            stepCount: workout.stepCount,
            durationSeconds: workout.duration
        )
        let previousRaw = state.processedWorkoutSignatures[workout.id]
        let previous = previousRaw.flatMap(RewardSignature.init)
        if previousRaw != nil, previous?.activity != workout.activityType.rawValue { return unchanged() }

        let requested = Set(newPRTypes)
        var credited = previous?.credited ?? []
        if previous?.milestone == (milestone?.key ?? "none"), requested.isSubset(of: credited) { return unchanged() }
        for event in state.history where event.workoutID == workout.id && event.activityTypeRawValue == workout.activityType.rawValue {
            credited.formUnion(event.creditedRecordTypes)
        }
        let newlyCredited = requested.subtracting(credited)
        let signature = rewardSignature(activityType: workout.activityType, milestone: milestone,
                                        newPRTypes: Array(credited.union(requested)))

        var newEvents: [WorkoutRewardEvent] = []
        var unlockedBadges: [WorkoutBadgeAward] = []
        var sessionPoints = 0
        let eventDate = workout.date

        if let milestone {
            let activityKey = workout.activityType.rawValue
            let previousTier = state.milestoneTierByActivity[activityKey] ?? 0
            if milestone.tier > previousTier {
                state.milestoneTierByActivity[activityKey] = milestone.tier

                let crossedTierCount = milestone.tier - previousTier
                let milestonePoints = RewardPoints.milestonePerTier * crossedTierCount
                sessionPoints += milestonePoints

                newEvents.append(
                    WorkoutRewardEvent(
                        id: "milestone-\(workout.id)-\(milestone.key)",
                        workoutID: workout.id,
                        activityTypeRawValue: activityKey,
                        date: eventDate,
                        kind: .milestone,
                        title: String(localized: "Milestone Reached"),
                        detail: milestone.thresholdLabel,
                        pointsAwarded: milestonePoints,
                        levelAfterEvent: nil
                    )
                )

                let badgeKey = "milestone-\(activityKey)-\(milestone.key)"
                if !state.unlockedBadges.contains(badgeKey) {
                    state.unlockedBadges.append(badgeKey)
                    unlockedBadges.append(.init(activityType: workout.activityType, kind: .milestone(milestone)))
                    newEvents.append(
                        WorkoutRewardEvent(
                            id: "badge-\(workout.id)-\(badgeKey)",
                            workoutID: workout.id,
                            activityTypeRawValue: activityKey,
                            date: eventDate,
                            kind: .badgeUnlocked,
                            title: String(localized: "New Badge Unlocked"),
                            detail: milestone.thresholdLabel,
                            pointsAwarded: 0,
                            levelAfterEvent: nil
                        )
                    )
                }
            }
        }

        let uniquePRTypes = newlyCredited.sorted { $0.rawValue < $1.rawValue }
        if !uniquePRTypes.isEmpty {
            let prPoints = RewardPoints.personalRecordPerType * uniquePRTypes.count
            sessionPoints += prPoints

            let prTypeNames = uniquePRTypes.map { prDisplayName(for: $0) }.joined(separator: ", ")
            let prTypeSignature = uniquePRTypes.map(\.rawValue).joined(separator: "-")

            newEvents.append(
                WorkoutRewardEvent(
                    id: "pr-\(workout.id)-\(prTypeSignature)",
                    workoutID: workout.id,
                    activityTypeRawValue: workout.activityType.rawValue,
                    date: eventDate,
                    kind: .personalRecord,
                    title: String(localized: "Personal Record Updated"),
                    detail: prTypeNames,
                    pointsAwarded: prPoints,
                    levelAfterEvent: nil
                )
            )

            var unlockedPRBadgeCount = 0
            for type in uniquePRTypes {
                let badgeKey = "pr-\(workout.activityType.rawValue)-\(type.rawValue)"
                if !state.unlockedBadges.contains(badgeKey) {
                    state.unlockedBadges.append(badgeKey)
                    unlockedPRBadgeCount += 1
                    let recordValue = PersonalRecordService.recordValue(for: type, from: workout)
                    let validValue = recordValue.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
                    unlockedBadges.append(.init(
                        activityType: workout.activityType,
                        kind: .personalRecord(type, value: validValue)
                    ))
                }
            }

            if unlockedPRBadgeCount > 0 {
                let detail: String = unlockedPRBadgeCount == 1
                    ? String(localized: "1 new PR badge unlocked")
                    : String.localizedStringWithFormat(
                        String(localized: "%lld new PR badges unlocked"),
                        unlockedPRBadgeCount
                    )
                newEvents.append(
                    WorkoutRewardEvent(
                        id: "badge-pr-\(workout.id)-\(prTypeSignature)",
                        workoutID: workout.id,
                        activityTypeRawValue: workout.activityType.rawValue,
                        date: eventDate,
                        kind: .badgeUnlocked,
                        title: String(localized: "New Badge Unlocked"),
                        detail: detail,
                        pointsAwarded: 0,
                        levelAfterEvent: nil
                    )
                )
            }
        }

        if sessionPoints > 0 {
            state.totalPoints += sessionPoints
            let previousLevel = max(state.level, 1)
            let calculatedLevel = max(1, (state.totalPoints / RewardPoints.pointsPerLevel) + 1)
            state.level = calculatedLevel

            if calculatedLevel > previousLevel {
                newEvents.append(
                    WorkoutRewardEvent(
                        id: "level-\(workout.id)-\(calculatedLevel)",
                        workoutID: workout.id,
                        activityTypeRawValue: workout.activityType.rawValue,
                        date: eventDate,
                        kind: .levelUp,
                        title: String(localized: "Level Up!"),
                        detail: String.localizedStringWithFormat(
                            String(localized: "Reached Level %lld"),
                            calculatedLevel
                        ),
                        pointsAwarded: 0,
                        levelAfterEvent: calculatedLevel
                    )
                )
            }
        }

        if !newEvents.isEmpty {
            var existingIDs = Set(state.history.map(\.id))
            for event in newEvents where existingIDs.insert(event.id).inserted {
                state.history.append(event)
            }
            state.history.sort { $0.date > $1.date }
            if state.history.count > Self.maxRewardHistoryEntries {
                state.history = Array(state.history.prefix(Self.maxRewardHistoryEntries))
            }
        }

        for award in unlockedBadges {
            let key: String
            switch award.kind {
            case .personalRecord(let type, _): key = "pr-\(award.activityType.rawValue)-\(type.rawValue)"
            case .milestone(let milestone): key = "milestone-\(award.activityType.rawValue)-\(milestone.key)"
            }
            let receipt = WorkoutBadgeReceipt(award: award, earnedAt: eventDate, workoutID: workout.id)
            if receipt.isValid(for: key) {
                if state.badgeReceipts == nil { state.badgeReceipts = [:] }
                if state.badgeReceipts?[key] == nil { state.badgeReceipts?[key] = receipt }
            }
        }
        didChange = !unlockedBadges.isEmpty
        state.processedWorkoutSignatures[workout.id] = signature
        trimProcessedWorkoutSignatures(&state)
        saveRewardState(state)

        let representative = selectRepresentativeEvent(from: newEvents)
        let currentSummary = summary(from: state)
        return WorkoutRewardOutcome(
            events: newEvents,
            representativeEvent: representative,
            unlockedBadges: unlockedBadges,
            summary: currentSummary,
            celebration: representative.flatMap {
                celebrationSnapshot(event: $0, workout: workout, prTypes: uniquePRTypes,
                                    previousRecords: previousRecords, milestone: milestone,
                                    badges: unlockedBadges, previousSummary: previousSummary,
                                    currentSummary: currentSummary)
            }
        )
    }

    /// Uses awarded values directly; event copy is never parsed to reconstruct facts.
    private func celebrationSnapshot(
        event: WorkoutRewardEvent, workout: WorkoutSummary, prTypes: [PersonalRecordType],
        previousRecords: [PersonalRecordType: PersonalRecord], milestone: WorkoutMilestoneAchievement?,
        badges: [WorkoutBadgeAward], previousSummary: WorkoutRewardSummary,
        currentSummary: WorkoutRewardSummary
    ) -> CelebrationSnapshot? {
        func recordMetric(_ type: PersonalRecordType, value: Double, previous: Double? = nil) -> CelebrationSnapshot.Metric? {
            let unit: CelebrationSnapshot.Unit
            let divisor: Double
            switch type {
            case .fastestPace: unit = .secondsPerKilometer; divisor = 1
            case .longestDistance: unit = .kilometers; divisor = 1_000
            case .highestElevation: unit = .meters; divisor = 1
            case .highestCalories: unit = .kilocalories; divisor = 1
            case .longestDuration: unit = .minutes; divisor = 60
            }
            let reference = previous.flatMap { $0.isFinite && $0 > 0 ? $0 / divisor : nil }
            let metric = CelebrationSnapshot.Metric(label: type.localizedSubtitle, value: value / divisor, unit: unit,
                                                    reference: reference, referenceKind: reference == nil ? nil : .previous)
            return metric.isValid ? metric : nil
        }
        func milestoneMetric(_ value: WorkoutMilestoneAchievement) -> CelebrationSnapshot.Metric {
            let unit: CelebrationSnapshot.Unit
            let label: String
            let divisor: Double
            switch value.metric {
            case .distanceMeters: unit = .kilometers; label = String(localized: "Distance"); divisor = 1_000
            case .stepCount: unit = .steps; label = String(localized: "Steps"); divisor = 1
            case .durationSeconds: unit = .minutes; label = String(localized: "Duration"); divisor = 60
            }
            return .init(label: label, value: value.achievedValue / divisor, unit: unit,
                         reference: value.threshold / divisor, referenceKind: .goal)
        }
        let kind: CelebrationSnapshot.Kind
        let metrics: [CelebrationSnapshot.Metric]
        switch event.kind {
        case .personalRecord:
            kind = .personalRecord
            metrics = prTypes.compactMap { type in
                guard let value = PersonalRecordService.recordValue(for: type, from: workout) else { return nil }
                let previous = previousRecords[type].flatMap { $0.workoutID != workout.id ? $0.value : nil }
                return recordMetric(type, value: value, previous: previous)
            }
        case .milestone:
            kind = .milestone
            metrics = milestone.map { [milestoneMetric($0)] } ?? []
        case .badgeUnlocked:
            kind = .badge
            metrics = badges.compactMap { award in
                switch award.kind {
                case .personalRecord(let type, let value):
                    return value.flatMap { recordMetric(type, value: $0) }
                case .milestone(let milestone): return milestoneMetric(milestone)
                }
            }
        case .levelUp:
            kind = .level
            guard let level = event.levelAfterEvent else { return nil }
            metrics = [
                .init(label: String(localized: "Level"), value: Double(level), unit: .level,
                      reference: Double(previousSummary.level), referenceKind: .previous),
                .init(label: String(localized: "Total Points"), value: Double(currentSummary.totalPoints), unit: .points)
            ]
        }
        let subtitle = metrics.isEmpty ? event.detail : workout.activityType.typeName
        let snapshot = CelebrationSnapshot(id: event.id, occurredAt: event.date, kind: kind,
                                           title: event.title, subtitle: subtitle,
                                           workoutID: workout.id, metrics: Array(metrics.prefix(6)))
        return snapshot.encoded() != nil ? snapshot : nil
    }

    // MARK: - Private (Records)

    private func saveRecords(_ records: [PersonalRecordType: PersonalRecord], for activityType: WorkoutActivityType) {
        let key = recordKeyPrefix + activityType.rawValue
        guard let data = try? JSONEncoder().encode(records) else { return }
        defaults.set(data, forKey: key)
    }

    // MARK: - Private (Rewards)

    private func loadRewardState() -> RewardState {
        guard let data = defaults.data(forKey: rewardStateKey),
              let decoded = try? JSONDecoder().decode(RewardState.self, from: data) else {
            return RewardState()
        }
        return decoded
    }

    private static func promoteLegacyReceipts(in decoded: inout RewardState) {
        // Promote exact legacy evidence before any subsequent history trimming.
        for key in decoded.unlockedBadges where decoded.badgeReceipts?[key] == nil || decoded.badgeReceipts?[key]?.reconstructed == true {
            if let receipt = Self.legacyReceipt(for: key, history: decoded.history) {
                if decoded.badgeReceipts == nil { decoded.badgeReceipts = [:] }
                decoded.badgeReceipts?[key] = receipt
            }
        }
    }

    static func legacyReceipt(for key: String, history: [WorkoutRewardEvent]) -> WorkoutBadgeReceipt? {
        for activity in WorkoutActivityType.allCases {
            let prPrefix = "pr-\(activity.rawValue)-"
            let milestonePrefix = "milestone-\(activity.rawValue)-"
            let matching: [WorkoutRewardEvent]
            if key.hasPrefix(prPrefix), let type = PersonalRecordType(rawValue: String(key.dropFirst(prPrefix.count))) {
                matching = history.filter {
                    $0.kind == .badgeUnlocked && $0.activityTypeRawValue == activity.rawValue
                        && $0.id == "badge-pr-\($0.workoutID)-\(type.rawValue)"
                }
            } else if key.hasPrefix(milestonePrefix),
                      WorkoutActivityType.milestoneThreshold(forKey: String(key.dropFirst(milestonePrefix.count))) != nil {
                matching = history.filter {
                    $0.kind == .badgeUnlocked && $0.activityTypeRawValue == activity.rawValue
                        && $0.id == "badge-\($0.workoutID)-\(key)"
                }
            } else { continue }
            guard let event = matching.min(by: { $0.date < $1.date }) else { return nil }
            let receipt = WorkoutBadgeReceipt(award: nil, earnedAt: event.date, workoutID: event.workoutID)
            return receipt.isValid(for: key) ? receipt : nil
        }
        return nil
    }

    private func saveRewardState(_ state: RewardState) {
        guard let data = try? JSONEncoder().encode(state) else { return }
        defaults.set(data, forKey: rewardStateKey)
    }

    private func summary(from state: RewardState) -> WorkoutRewardSummary {
        WorkoutRewardSummary(
            level: max(state.level, 1),
            totalPoints: max(state.totalPoints, 0),
            badgeCount: state.unlockedBadges.count
        )
    }

    private func rewardSignature(
        activityType: WorkoutActivityType,
        milestone: WorkoutMilestoneAchievement?,
        newPRTypes: [PersonalRecordType]
    ) -> String {
        let milestonePart = milestone?.key ?? "none"
        let prPart = Array(Set(newPRTypes))
            .map(\.rawValue)
            .sorted()
            .joined(separator: ",")
        return "\(activityType.rawValue)|\(milestonePart)|\(prPart)"
    }

    private func selectRepresentativeEvent(from events: [WorkoutRewardEvent]) -> WorkoutRewardEvent? {
        events.max { lhs, rhs in
            if lhs.kind.priority != rhs.kind.priority {
                return lhs.kind.priority < rhs.kind.priority
            }
            if lhs.pointsAwarded != rhs.pointsAwarded {
                return lhs.pointsAwarded < rhs.pointsAwarded
            }
            return lhs.id < rhs.id
        }
    }

    private func prDisplayName(for type: PersonalRecordType) -> String {
        switch type {
        case .fastestPace: String(localized: "Fastest Pace")
        case .longestDistance: String(localized: "Longest Distance")
        case .highestCalories: String(localized: "Highest Calories")
        case .longestDuration: String(localized: "Longest Duration")
        case .highestElevation: String(localized: "Highest Elevation")
        }
    }

    private func trimProcessedWorkoutSignatures(_ state: inout RewardState) {
        guard state.processedWorkoutSignatures.count > Self.maxProcessedWorkoutEntries else { return }

        let overflow = state.processedWorkoutSignatures.count - Self.maxProcessedWorkoutEntries
        let keysToRemove = state.processedWorkoutSignatures.keys.sorted().prefix(overflow)
        for key in keysToRemove {
            state.processedWorkoutSignatures.removeValue(forKey: key)
        }
    }
}
