import Foundation

/// Replays badge conditions over the available workout history without awarding points or unlocking badges.
enum WorkoutBadgeHistoryRecovery {
    struct Session: Sendable {
        let workout: WorkoutSummary
        var localRecordID: UUID? = nil
        var liftName: String? = nil
        var sets: [SetSnapshot] = []
        var volume: Double = 0
        var stairMetrics: WorkoutBadgeStairMetrics? = nil

        var resolvedStairMetrics: WorkoutBadgeStairMetrics? {
            guard workout.activityType == .stairClimbing || workout.activityType == .stairStepper else { return nil }
            var result = stairMetrics ?? WorkoutBadgeStairMetrics()
            result.duration = workout.duration.isFinite && workout.duration > 0 ? workout.duration : nil
            result.calories = workout.calories.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
            result.steps = workout.stepCount.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
            if case .console? = result.floors {
                return result
            }
            if let measured = StairMachineFloorCount.validMeasurement(workout.flightsClimbed) {
                result.floors = .measured(measured)
            } else if result.floors == nil, let steps = result.steps, steps < 200_000,
                      let estimate = StairMachineFloorCount.estimate(steps: Int(steps)) {
                result.floors = .estimated(estimate)
            }
            return result
        }
    }

    struct Analysis: Sendable {
        let receipts: [String: WorkoutBadgeReceipt]
        let currentRecords: [String: WorkoutBadgeCurrentRecord]
        let stats: BadgeEvaluationStats
        let latestStairWorkouts: [WorkoutActivityType: WorkoutBadgeStairWorkout]
    }

    static func sessions(workouts: [WorkoutSummary], local: [Session], excluding tombstones: Set<String>) -> [Session] {
        var byID: [String: Session] = [:]
        var archiveIDs: [UUID: String] = [:]
        for workout in workouts where !tombstones.contains(workout.id) && !workout.id.isEmpty {
            let archive = workout.strengthArchive
            if let archive, tombstones.contains("record-\(archive.recordID.uuidString)") { continue }
            if let archive, let earlier = archiveIDs[archive.recordID], earlier != workout.id { continue }
            let sets = archive?.sets.compactMap { set -> SetSnapshot? in
                guard let weight = set.weight, let reps = set.reps else { return nil }
                return SetSnapshot.validated(weight: weight, reps: reps)
            } ?? []
            let volume = sets.reduce(0.0) { $0 + $1.weight * Double($1.reps) }
            byID[workout.id] = Session(workout: workout, localRecordID: archive?.recordID,
                liftName: archive?.exerciseDefinitionID ?? (sets.isEmpty ? nil : workout.type),
                sets: sets, volume: volume)
            if let archive { archiveIDs[archive.recordID] = workout.id }
        }
        for entry in local {
            let workout = entry.workout
            guard !tombstones.contains(workout.id),
                  !(entry.localRecordID.map { tombstones.contains("record-\($0.uuidString)") } ?? false)
            else { continue }
            let id = entry.localRecordID.flatMap { archiveIDs[$0] } ?? workout.id
            if let remote = byID[id] {
                let source = remote.workout
                let combined = WorkoutSummary(id: source.id, type: source.type,
                    activityType: source.activityType == .other ? workout.activityType : source.activityType,
                    duration: source.duration > 0 ? source.duration : workout.duration,
                    calories: source.calories ?? workout.calories, distance: source.distance ?? workout.distance,
                    date: source.date, heartRateAvg: source.heartRateAvg ?? workout.heartRateAvg,
                    averagePace: source.averagePace ?? workout.averagePace,
                    elevationAscended: source.elevationAscended ?? workout.elevationAscended,
                    stepCount: source.stepCount ?? workout.stepCount,
                    flightsClimbed: source.flightsClimbed ?? workout.flightsClimbed)
                byID[id] = Session(workout: combined, localRecordID: entry.localRecordID,
                    liftName: entry.liftName ?? remote.liftName,
                    sets: entry.sets.isEmpty ? remote.sets : entry.sets,
                    volume: entry.volume > 0 ? entry.volume : remote.volume,
                    stairMetrics: entry.stairMetrics ?? remote.stairMetrics)
            } else {
                byID[id] = entry
            }
        }
        return byID.values.sorted {
            $0.workout.date == $1.workout.date ? $0.workout.id < $1.workout.id : $0.workout.date < $1.workout.date
        }
    }

    static func recover(
        unlocked: Set<String>, sessions: [Session], history: [WorkoutRewardEvent],
        records: [WorkoutActivityType: [PersonalRecordType: PersonalRecord]],
        processedBadgeKeys: [String: Set<String>] = [:],
        now: Date, calendar: Calendar
    ) -> [String: WorkoutBadgeReceipt] {
        analyze(unlocked: unlocked, sessions: sessions, history: history, records: records,
                processedBadgeKeys: processedBadgeKeys, now: now, calendar: calendar).receipts
    }

    static func analyze(
        unlocked: Set<String>, sessions: [Session], history: [WorkoutRewardEvent],
        records: [WorkoutActivityType: [PersonalRecordType: PersonalRecord]],
        processedBadgeKeys: [String: Set<String>] = [:],
        now: Date, calendar: Calendar
    ) -> Analysis {
        var candidates: [String: WorkoutBadgeReceipt] = [:]
        var currentRecords: [String: WorkoutBadgeCurrentRecord] = [:]
        var latestStairWorkouts: [WorkoutActivityType: WorkoutBadgeStairWorkout] = [:]
        func considerBest(_ key: String, value: Double, date: Date, workoutID: String,
                          lowerIsBetter: Bool = false, stairs: WorkoutBadgeStairMetrics? = nil,
                          context: WorkoutBadgeWorkoutContext? = nil) {
            guard unlocked.contains(key), date <= now, date.timeIntervalSinceReferenceDate.isFinite,
                  value.isFinite, value > 0, !workoutID.isEmpty else { return }
            let candidate = WorkoutBadgeCurrentRecord(value: value, date: date, workoutID: workoutID, stairs: stairs,
                                                      workoutContext: context)
            currentRecords[key] = candidate.preferred(to: currentRecords[key], lowerIsBetter: lowerIsBetter)
        }
        let milestoneKeys = Dictionary(grouping: unlocked.compactMap { key -> (WorkoutActivityType, String, WorkoutMilestoneMetric)? in
            guard key.hasPrefix("milestone-") else { return nil }
            let suffix = key.dropFirst("milestone-".count)
            guard let separator = suffix.firstIndex(of: "-"),
                  let activity = WorkoutActivityType(rawValue: String(suffix[..<separator])),
                  let condition = WorkoutActivityType.milestoneThreshold(forKey: String(suffix[suffix.index(after: separator)...]))
            else { return nil }
            return (activity, key, condition.metric)
        }, by: { $0.0 })
        func record(_ key: String, date: Date, workoutID: String? = nil, award: WorkoutBadgeAward? = nil) {
            guard unlocked.contains(key), date <= now, date.timeIntervalSinceReferenceDate.isFinite else { return }
            let receipt = WorkoutBadgeReceipt(award: award, earnedAt: date, workoutID: workoutID, reconstructed: true)
            guard receipt.isValid(for: key) else { return }
            candidates[key] = candidates[key]?.supplementing(receipt) ?? receipt
        }

        // Retained PR events and the best-record cache are useful even if the original workout has been removed.
        var prDates: [String: Date] = [:]
        var firstKindDates: [ActivityPersonalRecord.Kind: Date] = [:]
        var streakDates: [Date] = []
        let minimumStreakDuration = WorkoutStreakService.minimumWorkoutMinutes * 60
        func recordKind(_ type: PersonalRecordType, activity: WorkoutActivityType, date: Date) {
            guard activity.isDistanceBased || activity.category == .cardio,
                  let kind = ActivityPersonalRecord.Kind(personalRecordType: type) else { return }
            firstKindDates[kind] = min(firstKindDates[kind] ?? date, date)
        }
        for event in history where event.date <= now {
            guard let activity = WorkoutActivityType(rawValue: event.activityTypeRawValue) else { continue }
            var types = event.creditedRecordTypes
            if !types.isEmpty {
                prDates[event.workoutID] = min(prDates[event.workoutID] ?? event.date, event.date)
            }
            let groupPrefix = "badge-pr-\(event.workoutID)-"
            if event.kind == .badgeUnlocked, event.id.hasPrefix(groupPrefix) {
                let group = event.id.dropFirst(groupPrefix.count).split(separator: "-")
                let groupedTypes = group.compactMap { PersonalRecordType(rawValue: String($0)) }
                if groupedTypes.count == group.count {
                    types.formUnion(groupedTypes)
                    if !groupedTypes.isEmpty {
                        prDates[event.workoutID] = min(prDates[event.workoutID] ?? event.date, event.date)
                    }
                }
            }
            let milestonePrefix = "milestone-\(event.workoutID)-"
            if event.kind == .milestone, event.id.hasPrefix(milestonePrefix) {
                let suffix = String(event.id.dropFirst(milestonePrefix.count))
                if let condition = WorkoutActivityType.milestoneThreshold(forKey: suffix) {
                    record("milestone-\(activity.rawValue)-\(suffix)", date: event.date, workoutID: event.workoutID)
                    if condition.metric == .durationSeconds && condition.threshold >= minimumStreakDuration {
                        streakDates.append(event.date)
                    }
                }
            }
            for type in types {
                record("pr-\(activity.rawValue)-\(type.rawValue)", date: event.date, workoutID: event.workoutID)
                recordKind(type, activity: activity, date: event.date)
            }
        }
        for (activity, values) in records {
            for (type, value) in values where value.value > 0 && value.value.isFinite && value.date <= now {
                let key = "pr-\(activity.rawValue)-\(type.rawValue)"
                record(key, date: value.date, workoutID: value.workoutID,
                    award: .init(activityType: activity, kind: .personalRecord(type, value: value.value)))
                considerBest(key, value: value.value, date: value.date, workoutID: value.workoutID,
                             lowerIsBetter: type == .fastestPace, context: .init(record: value))
                for (_, milestoneKey, metric) in milestoneKeys[activity, default: []] {
                    let metricValue: Double?
                    switch metric {
                    case .distanceMeters: metricValue = type == .longestDistance ? value.value : nil
                    case .durationSeconds: metricValue = type == .longestDuration ? value.value : nil
                    case .stepCount: metricValue = value.stepCount
                    }
                    if let metricValue {
                        considerBest(milestoneKey, value: metricValue, date: value.date, workoutID: value.workoutID,
                                     context: .init(record: value))
                    }
                }
                prDates[value.workoutID] = min(prDates[value.workoutID] ?? value.date, value.date)
                recordKind(type, activity: activity, date: value.date)
                if type == .longestDuration && value.value >= minimumStreakDuration { streakDates.append(value.date) }
            }
        }

        let validSessions = sessions.filter { entry in
            let workout = entry.workout
            let measurements = [workout.duration, workout.distance, workout.calories, workout.averagePace,
                                workout.stepCount, workout.elevationAscended, entry.volume, workout.flightsClimbed]
            return workout.date <= now && workout.date.timeIntervalSinceReferenceDate.isFinite
                && (measurements.contains { $0.map { $0.isFinite && $0 > 0 } == true }
                    || !entry.sets.isEmpty || entry.stairMetrics?.floors != nil || processedBadgeKeys[workout.id] != nil)
        }.sorted {
            $0.workout.date == $1.workout.date ? $0.workout.id < $1.workout.id : $0.workout.date < $1.workout.date
        }
        var bestByActivity: [WorkoutActivityType: [PersonalRecordType: PersonalRecord]] = [:]
        var volume = 0.0
        var bestPace = 0.0
        var bestLiftByName: [String: Double] = [:]
        var improvement = 0.0

        // The cumulative PR badges count sessions with at least one new PR, as the reward ledger does.
        for entry in validSessions {
            let workout = entry.workout
            let activity = workout.activityType
            let stairs = entry.resolvedStairMetrics
            if let stairs, stairs.duration != nil || stairs.calories != nil || stairs.steps != nil
                || stairs.floors != nil || stairs.averageLevel != nil || stairs.maximumLevel != nil {
                latestStairWorkouts[activity] = .init(date: workout.date, workoutID: workout.id, metrics: stairs)
            }
            if workout.duration >= minimumStreakDuration && workout.duration.isFinite { streakDates.append(workout.date) }
            // Old signatures preserve the condition even if a HealthKit query now omits its original measurement.
            for key in processedBadgeKeys[workout.id, default: []]
                where key.hasPrefix("pr-\(activity.rawValue)-") || key.hasPrefix("milestone-\(activity.rawValue)-") {
                record(key, date: workout.date, workoutID: workout.id)
                if key.hasPrefix("pr-") {
                    prDates[workout.id] = min(prDates[workout.id] ?? workout.date, workout.date)
                    let prefix = "pr-\(activity.rawValue)-"
                    if let type = PersonalRecordType(rawValue: String(key.dropFirst(prefix.count))) {
                        recordKind(type, activity: activity, date: workout.date)
                    }
                } else {
                    let prefix = "milestone-\(activity.rawValue)-"
                    if let condition = WorkoutActivityType.milestoneThreshold(forKey: String(key.dropFirst(prefix.count))),
                       condition.metric == .durationSeconds && condition.threshold >= minimumStreakDuration {
                        streakDates.append(workout.date)
                    }
                }
            }
            let best = bestByActivity[activity] ?? [:]
            let types = PersonalRecordService.detectNewRecords(workout: workout, existingRecords: best)
            let eligible = activity.isDistanceBased || activity.category == .cardio
            if eligible && !types.isEmpty { prDates[workout.id] = min(prDates[workout.id] ?? workout.date, workout.date) }
            let observed = PersonalRecordService.buildRecords(from: workout, types: types)
            for (type, value) in observed {
                let key = "pr-\(activity.rawValue)-\(type.rawValue)"
                considerBest(key, value: value.value, date: workout.date, workoutID: workout.id,
                             lowerIsBetter: type == .fastestPace, stairs: stairs)
                record(key, date: workout.date, workoutID: workout.id,
                    award: .init(activityType: activity, kind: .personalRecord(type, value: value.value)))
                recordKind(type, activity: activity, date: workout.date)
                if type == .fastestPace && eligible {
                    bestPace = bestPace == 0 ? value.value : min(bestPace, value.value)
                }
            }
            bestByActivity[activity] = best.merging(observed) { _, new in new }
            for (_, key, metric) in milestoneKeys[activity, default: []] {
                let value: Double?
                switch metric {
                case .distanceMeters: value = workout.distance
                case .stepCount: value = workout.stepCount
                case .durationSeconds: value = workout.duration
                }
                if let value {
                    considerBest(key, value: value, date: workout.date, workoutID: workout.id, stairs: stairs)
                }
            }
            if let milestone = activity.milestoneAchievement(distanceMeters: workout.distance,
                stepCount: workout.stepCount, durationSeconds: workout.duration) {
                let key = "milestone-\(activity.rawValue)-\(milestone.key)"
                record(key, date: workout.date, workoutID: workout.id,
                    award: .init(activityType: activity, kind: .milestone(milestone)))
                // If the exact tier is missing, a higher recorded tier still proves the existing lower condition was met.
                for tier in 1..<milestone.tier {
                    let suffix = "\(milestone.metric.rawValue)-tier-\(tier)"
                    let lowerKey = "milestone-\(activity.rawValue)-\(suffix)"
                    if let condition = WorkoutActivityType.milestoneThreshold(forKey: suffix), candidates[lowerKey] == nil {
                        record(lowerKey, date: workout.date, workoutID: workout.id,
                            award: .init(activityType: activity, kind: .milestone(.init(metric: condition.metric,
                                tier: tier, threshold: condition.threshold, achievedValue: milestone.achievedValue))))
                    }
                }
            }

            if entry.volume.isFinite && entry.volume > 0 { volume += entry.volume }
            if let lift = entry.liftName, let maxWeight = entry.sets.map(\.weight).max(), maxWeight > 0 {
                firstKindDates[.strengthWeight] = firstKindDates[.strengthWeight] ?? workout.date
                firstKindDates[.sessionVolume] = firstKindDates[.sessionVolume] ?? workout.date
                if entry.sets.contains(where: { $0.reps <= 10 }) {
                    firstKindDates[.estimated1RM] = firstKindDates[.estimated1RM] ?? workout.date
                }
                if entry.sets.contains(where: { StrengthPRService.trackedRepCounts.contains($0.reps) }) {
                    firstKindDates[.repMax] = firstKindDates[.repMax] ?? workout.date
                }
                if let previous = bestLiftByName[lift], maxWeight > previous {
                    improvement = max(improvement, (maxWeight - previous) / previous * 100)
                }
                bestLiftByName[lift] = max(bestLiftByName[lift] ?? 0, maxWeight)
            }
            let stats = BadgeEvaluationStats(totalPRCount: 0, distinctPRKindCount: 0, totalVolumeKg: volume,
                bestStreakDays: 0, totalWorkoutCount: 0, daysSinceFirstWorkout: 0,
                bestImprovementPercent: improvement, bestPacePerKm: bestPace)
            for key in WorkoutBadgeDefinition.evaluateUnlocks(stats: stats, currentUnlocked: Set(candidates.keys)) {
                record(key, date: workout.date)
            }
        }

        let chronologicalPRDates = prDates.values.sorted()
        for (key, count) in [("badge-first-pr", 1), ("badge-10-prs", 10), ("badge-50-prs", 50)]
            where chronologicalPRDates.count >= count {
            record(key, date: chronologicalPRDates[count - 1])
        }
        for (activity, values) in records where activity.isDistanceBased || activity.category == .cardio {
            for (type, value) in values where value.value > 0 && value.value.isFinite && value.date <= now {
                if type == .fastestPace {
                    bestPace = bestPace == 0 ? value.value : min(bestPace, value.value)
                    if value.value <= 300 { record("badge-sub5-pace", date: value.date) }
                }
            }
        }
        let kindDates = firstKindDates.values.sorted()
        if kindDates.count >= 5 { record("badge-all-kinds", date: kindDates[4]) }

        // A retained workout reward or personal record also proves exercise on that day, even
        // when the original HealthKit sample is no longer readable. Count each calendar day once.
        let workoutDates = validSessions.map { $0.workout.date }
            + history.filter { !$0.workoutID.isEmpty }.map(\.date)
            + records.values.flatMap { $0.values.map(\.date) }
        let availableDates = workoutDates.filter { $0 <= now && $0.timeIntervalSinceReferenceDate.isFinite }.sorted()
        var days = 0
        var previousDay: Date?
        for date in availableDates {
            let day = calendar.startOfDay(for: date)
            guard previousDay != day else { continue }
            days += 1
            previousDay = day
            let stats = BadgeEvaluationStats(totalPRCount: 0, distinctPRKindCount: 0, totalVolumeKg: 0,
                bestStreakDays: 0, totalWorkoutCount: days, daysSinceFirstWorkout: 0,
                bestImprovementPercent: 0, bestPacePerKm: 0)
            for key in WorkoutBadgeDefinition.evaluateUnlocks(stats: stats, currentUnlocked: Set(candidates.keys)) {
                record(key, date: date)
            }
        }
        // Streaks require the same minimum workout duration as Activity, not merely an exercise date.
        var streak = 0
        var bestStreak = 0
        previousDay = nil
        for date in streakDates.filter({ $0 <= now && $0.timeIntervalSinceReferenceDate.isFinite }).sorted() {
            let day = calendar.startOfDay(for: date)
            guard previousDay != day else { continue }
            streak = previousDay.flatMap { calendar.date(byAdding: .day, value: 1, to: $0) } == day ? streak + 1 : 1
            bestStreak = max(bestStreak, streak)
            previousDay = day
            let stats = BadgeEvaluationStats(totalPRCount: 0, distinctPRKindCount: 0, totalVolumeKg: 0,
                bestStreakDays: bestStreak, totalWorkoutCount: 0, daysSinceFirstWorkout: 0,
                bestImprovementPercent: 0, bestPacePerKm: 0)
            for key in WorkoutBadgeDefinition.evaluateUnlocks(stats: stats, currentUnlocked: Set(candidates.keys)) {
                record(key, date: date)
            }
        }
        if let firstWorkout = availableDates.first,
           let anniversary = calendar.date(byAdding: .day, value: 365, to: firstWorkout) {
            record("badge-365-days", date: anniversary)
        }
        let elapsedDays = availableDates.first.map { max(0, calendar.dateComponents([.day], from: $0, to: now).day ?? 0) } ?? 0
        let stats = BadgeEvaluationStats(totalPRCount: chronologicalPRDates.count,
            distinctPRKindCount: firstKindDates.count, totalVolumeKg: volume,
            bestStreakDays: bestStreak, totalWorkoutCount: days, daysSinceFirstWorkout: elapsedDays,
            bestImprovementPercent: improvement, bestPacePerKm: bestPace)
        // Enrich only the selected winner, even when it was not a new PR during replay (a tie).
        // Matching activity and date prevents unrelated or stale cache entries borrowing measurements.
        let winningWorkoutIDs = Set(currentRecords.values.map(\.workoutID))
        let sessionsByID = winningWorkoutIDs.isEmpty ? [:]
            : Dictionary(grouping: validSessions.filter { winningWorkoutIDs.contains($0.workout.id) },
                         by: { $0.workout.id })
        for (key, current) in currentRecords {
            guard let entry = sessionsByID[current.workoutID]?.first(where: {
                $0.workout.date == current.date
                    && (key.hasPrefix("pr-\($0.workout.activityType.rawValue)-")
                        || key.hasPrefix("milestone-\($0.workout.activityType.rawValue)-"))
            }) else { continue }
            let workout = entry.workout
            let prPrefix = "pr-\(workout.activityType.rawValue)-"
            let milestonePrefix = "milestone-\(workout.activityType.rawValue)-"
            let measuredValue: Double?
            if key.hasPrefix(prPrefix),
               let type = PersonalRecordType(rawValue: String(key.dropFirst(prPrefix.count))) {
                switch type {
                case .longestDuration: measuredValue = workout.duration > 0 ? workout.duration : nil
                case .longestDistance: measuredValue = workout.distance
                case .highestCalories: measuredValue = workout.calories
                case .fastestPace: measuredValue = workout.averagePace
                case .highestElevation: measuredValue = workout.elevationAscended
                }
            } else if let condition = WorkoutActivityType.milestoneThreshold(forKey: String(key.dropFirst(milestonePrefix.count))) {
                switch condition.metric {
                case .durationSeconds: measuredValue = workout.duration > 0 ? workout.duration : nil
                case .distanceMeters: measuredValue = workout.distance
                case .stepCount: measuredValue = workout.stepCount
                }
            } else {
                continue
            }
            // A changed sample must not combine its context with a retained, different winning value.
            guard measuredValue == current.value else { continue }
            var enriched = current
            enriched.workoutContext = WorkoutBadgeWorkoutContext(workout: workout)
                .supplementing(current.workoutContext)
            currentRecords[key] = enriched
        }
        return Analysis(receipts: candidates, currentRecords: currentRecords, stats: stats,
                        latestStairWorkouts: latestStairWorkouts)
    }
}
