import Foundation
import HealthKit
import OSLog

struct CardioWorkoutDetailQuery: Sendable {
    private let manager: HealthKitManager = .shared

    func fetch(workoutID: String, sport: CardioDetailSport) async throws -> CardioWorkoutDetail {
        guard let id = UUID(uuidString: workoutID), manager.isAvailable else {
            return CardioWorkoutDetail()
        }

        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(HKQuery.predicateForObject(with: id))], sortDescriptors: [], limit: 1
        )
        guard let workout = try await manager.execute(descriptor).first else {
            return CardioWorkoutDetail()
        }
        return try await fetch(workout: workout, sport: sport)
    }

    /// Reuses a batched workout lookup for historical badge recovery.
    func fetch(workout: HKWorkout, sport: CardioDetailSport) async throws -> CardioWorkoutDetail {
        let bounds = DateInterval(start: workout.startDate, end: max(workout.startDate, workout.endDate))
        let events = (workout.workoutEvents ?? []).sorted { $0.dateInterval.start < $1.dateInterval.start }
        var distanceUnavailable = false
        let distances: [CardioWorkoutDetail.DistanceSample]
        do {
            distances = try await fetchDistances(for: workout, sport: sport, bounds: bounds)
        } catch {
            try Task.checkCancellation()
            distances = []
            distanceUnavailable = true
            AppLogger.healthKit.debug("Workout distance series unavailable: \(error.localizedDescription, privacy: .private)")
        }
        return CardioWorkoutDetail(
            workoutInterval: bounds,
            distanceSamples: distances,
            distanceUnavailable: distanceUnavailable,
            pauses: Self.pauseIntervals(events, in: bounds),
            laps: Self.lapIntervals(events, in: bounds),
            intervals: events.filter { $0.type == .segment }.compactMap { event in
                guard let interval = event.dateInterval.intersection(with: bounds), interval.duration > 0 else { return nil }
                return interval
            },
            sourceName: workout.sourceRevision.source.name
        )
    }

    private func fetchDistances(
        for workout: HKWorkout, sport: CardioDetailSport, bounds: DateInterval
    ) async throws -> [CardioWorkoutDetail.DistanceSample] {
        try await distanceSamples(for: workout, sport: sport).compactMap { sample in
            guard sample.endDate > sample.startDate,
                  sample.startDate >= bounds.start, sample.endDate <= bounds.end else { return nil }
            return CardioWorkoutDetail.DistanceSample(
                interval: DateInterval(start: sample.startDate, end: sample.endDate),
                meters: sample.quantity.doubleValue(for: .meter())
            )
        }
    }

    /// Keep sample metadata available until competition provenance checks have run.
    func distanceSamples(for workout: HKWorkout, sport: CardioDetailSport) async throws -> [HKQuantitySample] {
        guard sport != .stairs else { return [] }
        let type = HKQuantityType(sport == .cycling ? .distanceCycling : .distanceWalkingRunning)
        let query = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: type, predicate: HKQuery.predicateForObjects(from: workout))],
            sortDescriptors: [SortDescriptor(\HKQuantitySample.startDate)]
        )
        return try await manager.execute(query)
    }

    static func pauseIntervals(_ events: [HKWorkoutEvent], in bounds: DateInterval) -> [DateInterval] {
        var pausedAt: Date?
        var result: [DateInterval] = []
        for event in events {
            let timestamp = event.dateInterval.start
            guard bounds.contains(timestamp) else { continue }
            switch event.type {
            case .pause, .motionPaused:
                if pausedAt == nil { pausedAt = timestamp }
            case .resume, .motionResumed:
                if let start = pausedAt, timestamp > start {
                    result.append(DateInterval(start: start, end: timestamp))
                }
                pausedAt = nil
            default:
                break
            }
        }
        if let pausedAt, bounds.end > pausedAt {
            result.append(DateInterval(start: pausedAt, end: bounds.end))
        }
        return result
    }

    static func lapIntervals(_ events: [HKWorkoutEvent], in bounds: DateInterval) -> [DateInterval] {
        var previousLapEnd = bounds.start
        return events.filter { $0.type == .lap }.compactMap { event in
            let lap = event.dateInterval
            let start = lap.duration > 0 ? max(lap.start, bounds.start) : previousLapEnd
            let end = min(lap.end, bounds.end)
            guard end > start else { return nil }
            previousLapEnd = max(previousLapEnd, end)
            return DateInterval(start: start, end: end)
        }
    }
}
