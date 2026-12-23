import Foundation
import HealthKit

struct CompetitionEvidenceService: CompetitionEvidenceFetching {
    private typealias Workout = CompetitionScoreCalculator.Workout
    private let manager = HealthKitManager.shared

    func fetchScores(week: CompetitionWeek, now: Date) async throws -> CompetitionScores {
        try await fetchScores(week: week, now: now, events: Set(CompetitionEvent.allCases))
    }

    func fetchScores(week: CompetitionWeek, now: Date, events: Set<CompetitionEvent>) async throws -> CompetitionScores {
        try Task.checkCancellation()
        guard !events.isEmpty, manager.isAvailable, week.start < now, week == .containing(week.start) else {
            return CompetitionScoreCalculator.scores(week: week, now: now, workouts: [])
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
            return CompetitionScoreCalculator.scores(week: week, now: now, workouts: [])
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
        return CompetitionScoreCalculator.scores(week: week, now: now, workouts: evidence, events: events)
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
