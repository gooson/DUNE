import Foundation
import HealthKit
import SwiftData

/// Uses the app's active store (including synced Watch exercise records). Never opens a second store.
@MainActor
final class CompetitionStrengthRecordStore {
    static let shared = CompetitionStrengthRecordStore()
    private var container: ModelContainer?

    func configure(container: ModelContainer) {
        self.container = container
    }

    static func containsWorkoutChanges(_ notification: Notification) -> Bool {
        let entities = Set([Schema.entityName(for: ExerciseRecord.self), Schema.entityName(for: WorkoutSet.self)])
        let keys: [ModelContext.NotificationKey] = [.insertedIdentifiers, .updatedIdentifiers, .deletedIdentifiers]
        return keys.contains { key in
            let identifiers = notification.userInfo?[key.rawValue] as? Set<PersistentIdentifier>
            return identifiers?.contains { entities.contains($0.entityName) } == true
        }
    }

    func records(week: CompetitionWeek, now: Date) throws -> [CompetitionStrengthScore.Contribution] {
        guard let container else { throw CompetitionError.unavailable }
        let start = week.start
        let end = min(week.end, now)
        let context = ModelContext(container)
        var descriptor = FetchDescriptor<ExerciseRecord>(predicate: #Predicate {
            $0.date >= start && $0.date <= end
        })
        descriptor.relationshipKeyPathsForPrefetching = [\ExerciseRecord.sets]
        let deleted = DeletedWorkoutTombstoneStore.shared.tombstonedIDs
        return try context.fetch(descriptor).compactMap { record in
            guard !deleted.contains("record-\(record.id.uuidString)"),
                  !(record.healthKitWorkoutID.map(deleted.contains) ?? false) else { return nil }
            let sets = record.completedSets.compactMap { set -> CompetitionStrengthScore.WeightedSet? in
                guard let weight = set.weight, let reps = set.reps else { return nil }
                return .init(id: set.id, weightKg: weight, reps: reps)
            }
            guard !sets.isEmpty else { return nil }
            let name = record.exerciseDefinitionID.flatMap { ExerciseLibraryService.shared.exercise(byID: $0)?.localizedName }
                ?? record.exerciseType
            return .init(id: record.id, date: record.date, exerciseName: name, sets: sets)
        }
    }
}

struct CompetitionEvidenceService: CompetitionEvidenceFetching {
    private typealias Workout = CompetitionScoreCalculator.Workout
    private let manager = HealthKitManager.shared
    private let strengthRecords: @MainActor @Sendable (CompetitionWeek, Date) throws -> [CompetitionStrengthScore.Contribution]

    init(strengthRecords: @escaping @MainActor @Sendable (CompetitionWeek, Date) throws -> [CompetitionStrengthScore.Contribution] = {
        try CompetitionStrengthRecordStore.shared.records(week: $0, now: $1)
    }) {
        self.strengthRecords = strengthRecords
    }

    func fetchScores(week: CompetitionWeek, now: Date) async throws -> CompetitionScores {
        try await fetchScores(week: week, now: now, events: Set(CompetitionEvent.allCases))
    }

    func fetchScores(week: CompetitionWeek, now: Date, events: Set<CompetitionEvent>) async throws -> CompetitionScores {
        try Task.checkCancellation()
        guard !events.isEmpty, week.start < now, week == .containing(week.start) else {
            return CompetitionScoreCalculator.scores(week: week, now: now, workouts: [])
        }
        var strength: CompetitionStrengthScore?
        if events.contains(.ironTotal) {
            do {
                let records = try await strengthRecords(week, now)
                strength = CompetitionScoreCalculator.strengthScore(week: week, now: now, records: records)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                // Do not publish a partial or zero total when the local store cannot be read.
                strength = nil
            }
        }
        let healthEvents = events.subtracting([.ironTotal])
        var scores: CompetitionScores
        do {
            scores = try await fetchHealthKitScores(week: week, now: now, events: healthEvents)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            guard strength != nil else { throw error }
            scores = CompetitionScoreCalculator.scores(week: week, now: now, workouts: [], events: [])
        }
        scores.strength = strength
        if strength != nil { scores.previewedEvents?.insert(.ironTotal) }
        try Task.checkCancellation()
        return scores
    }

    private func fetchHealthKitScores(week: CompetitionWeek, now: Date, events: Set<CompetitionEvent>) async throws -> CompetitionScores {
        guard !events.isEmpty, manager.isAvailable else {
            return CompetitionScoreCalculator.scores(week: week, now: now, workouts: [], events: [])
        }

        // Write authorization does not establish read access. Suppress partial
        // weeks when HealthKit advertises a limited read window for a metric.
        let workoutType = HKObjectType.workoutType()
        let distanceType = HKQuantityType(.distanceWalkingRunning)
        let store = await manager.healthStore
        var types: Set<HKObjectType> = [workoutType]
        if events.contains(.fiveK) { types.insert(distanceType) }
        let limits = try await store.earliestAuthorizedSampleDate(for: types)
        guard Self.hasCoverage(from: limits[workoutType], week: week) else {
            return CompetitionScoreCalculator.scores(week: week, now: now, workouts: [], events: [])
        }
        let includeRuns = events.contains(.fiveK) && Self.hasCoverage(from: limits[distanceType], week: week)
        // Include workouts that span Monday midnight. Clip only after reconstructing pauses.
        let predicate = HKQuery.predicateForSamples(withStart: week.start, end: min(week.end, now), options: [])
        let query = HKSampleQueryDescriptor(predicates: [.workout(predicate)], sortDescriptors: [])
        let workouts = try await manager.execute(query)
        let evidence = try await withThrowingTaskGroup(of: Workout.self) { group in
            var result: [Workout] = []
            var pending = 0
            for workout in workouts {
                try Task.checkCancellation()
                guard workout.startDate < workout.endDate, workout.endDate <= now,
                      workout.endDate.timeIntervalSince(workout.startDate) <= 86_400,
                      workout.duration > 0, workout.duration <= workout.endDate.timeIntervalSince(workout.startDate),
                      let source = Source(workout) else { continue }
                let interval = DateInterval(start: workout.startDate, end: workout.endDate)
                let pauses = (workout.workoutEvents ?? []).sorted { $0.dateInterval.start < $1.dateInterval.start }
                let id = workout.metadata?[HKMetadataKeyExternalUUID] as? String
                let entry = Workout(
                    id: workout.uuid, externalID: id.flatMap(UUID.init(uuidString:)),
                    interval: interval, activeSeconds: workout.duration,
                    pauses: CardioWorkoutDetailQuery.pauseIntervals(pauses, in: interval)
                )
                guard includeRuns, Self.isEligibleRun(workout.workoutActivityType) else {
                    result.append(entry)
                    continue
                }
                if pending >= 4, let completed = try await group.next() {
                    result.append(completed)
                    pending -= 1
                }
                group.addTask {
                    try await Self.addingDistances(to: entry) {
                        try await Self.runningDistances(for: workout, source: source, store: store)
                    }
                }
                pending += 1
            }
            for try await entry in group { result.append(entry) }
            return result
        }
        try Task.checkCancellation()
        let observedEvents = includeRuns ? events : events.subtracting([.fiveK])
        return CompetitionScoreCalculator.scores(week: week, now: now, workouts: evidence, events: observedEvents)
    }

    private static func runningDistances(
        for workout: HKWorkout, source: Source, store: HKHealthStore
    ) async throws -> [CardioWorkoutDetail.DistanceSample] {
        let samples = try await CardioWorkoutDetailQuery().distanceSamples(for: workout, sport: .running)
        var result: [CardioWorkoutDetail.DistanceSample] = []
        var seriesIDs: Set<UUID> = []
        for sample in samples where source.acceptsLinkedDistance(sample) {
            if sample.count > 1 {
                // HealthKit can replace older workout samples with a condensed series.
                seriesIDs.insert(sample.uuid)
            } else if sample.startDate < sample.endDate {
                result.append(.init(
                    interval: DateInterval(start: sample.startDate, end: sample.endDate),
                    meters: sample.quantity.doubleValue(for: .meter())
                ))
            }
        }
        guard !seriesIDs.isEmpty else { return result }
        let predicate = HKQuery.predicateForObjects(with: seriesIDs)
        let query = HKQuantitySeriesSampleQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(.distanceWalkingRunning), predicate: predicate)
        )
        for try await value in query.results(for: store) {
            try Task.checkCancellation()
            result.append(.init(interval: value.dateInterval, meters: value.quantity.doubleValue(for: .meter())))
        }
        return result
    }

    static func addingDistances(
        to entry: CompetitionScoreCalculator.Workout,
        fetch: () async throws -> [CardioWorkoutDetail.DistanceSample]
    ) async throws -> CompetitionScoreCalculator.Workout {
        var result = entry
        do {
            try Task.checkCancellation()
            result.runningDistances = try await fetch()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // A failed query could hide the fastest run, but its activity is still verified.
            result.distanceUnavailable = true
        }
        try Task.checkCancellation()
        return result
    }

    static func hasCoverage(from limit: Date?, week: CompetitionWeek) -> Bool {
        limit.map { $0 <= week.start } ?? true
    }

    static func isEligibleRun(_ activity: HKWorkoutActivityType) -> Bool {
        // Both indoor and outdoor runs require the same device-recorded distance evidence.
        activity == .running
    }

    /// Kept in memory only, to compare the recording source of each linked sample.
    struct Source: Equatable {
        private let bundleID: String
        private let productType: String?
        private let device: HKDevice

        init?(_ sample: HKSample) {
            self.init(
                bundleID: sample.sourceRevision.source.bundleIdentifier,
                productType: sample.sourceRevision.productType,
                device: sample.device, metadata: sample.metadata
            )
        }

        init?(
            bundleID: String, productType: String?, device: HKDevice?, metadata: [String: Any]?,
            appBundleID: String = Bundle.main.bundleIdentifier ?? ""
        ) {
            guard !bundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let device, device.manufacturer?.isEmpty == false, device.model?.isEmpty == false else { return nil }
            if let manual = metadata?[HKMetadataKeyWasUserEntered], manual as? Bool != false { return nil }

            // DUNE phone writes include manual sessions with no identifying flag.
            // Watch sessions can share the parent app's bundle identifier.
            if WorkoutSourceClassifier.isFromAppFamily(
                sourceBundleIdentifier: bundleID, appBundleIdentifier: appBundleID
            ), productType?.hasPrefix("Watch") != true { return nil }

            self.bundleID = bundleID
            self.productType = productType
            self.device = device
        }

        func acceptsLinkedDistance(_ sample: HKSample) -> Bool {
            acceptsLinkedDistance(
                bundleID: sample.sourceRevision.source.bundleIdentifier,
                productType: sample.sourceRevision.productType,
                device: sample.device, metadata: sample.metadata
            )
        }

        func acceptsLinkedDistance(
            bundleID: String, productType: String?, device: HKDevice?, metadata: [String: Any]?
        ) -> Bool {
            if let manual = metadata?[HKMetadataKeyWasUserEntered], manual as? Bool != false { return false }
            // An explicitly associated sample can omit device or product metadata.
            // Reject conflicting metadata when present, and require an identical device
            // for Apple sensor samples associated with a third-party Watch workout.
            if let productType, let expected = self.productType, productType != expected { return false }
            if let device, device != self.device { return false }
            if bundleID == self.bundleID { return true }
            return bundleID.hasPrefix("com.apple.health.")
                && self.productType?.hasPrefix("Watch") == true
                && productType == self.productType && device == self.device
        }
    }
}
