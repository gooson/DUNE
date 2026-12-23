import Foundation

extension Array where Element == WorkoutSummary {
    /// Local rows to display beside visible HealthKit summaries.
    /// A set-free cardio record is a fallback only when its richer HealthKit row is unavailable.
    func localRecordsForDisplay(
        against records: [ExerciseRecord],
        tombstonedIDs: Set<String> = [],
        knownActivityType: WorkoutActivityType? = nil
    ) -> [ExerciseRecord] {
        let visibleWorkouts = filter { !tombstonedIDs.contains($0.id) }
        let visibleIDs = Set(visibleWorkouts.map(\.id))
        let appWorkouts = WorkoutTimeIndex(visibleWorkouts.filter(\.isFromThisApp), date: \.date)

        return records.filter { record in
            if record.hasSetData { return true }
            guard record.duration.isFinite, record.duration > 0, record.duration <= 31_622_400,
                  record.date.timeIntervalSinceReferenceDate.isFinite else { return false }
            let activityType = knownActivityType ?? WorkoutActivityType(rawValue: record.exerciseType)
                ?? record.exerciseDefinitionID.flatMap { WorkoutActivityType(rawValue: $0) }
                ?? record.exerciseDefinitionID.flatMap { WorkoutActivityType.infer(from: $0) }
                ?? WorkoutActivityType.infer(from: record.exerciseType)
            guard let activityType else { return false }
            switch activityType.category {
            case .cardio, .dance, .water, .winter, .outdoor, .multiSport, .sports, .combat: break
            default: return false
            }

            if let linkedID = record.healthKitWorkoutID, !linkedID.isEmpty {
                // A known foreign ID is authoritative even when that workout is outside this page.
                return !visibleIDs.contains(linkedID)
            }
            return !appWorkouts.candidates(near: record.date).contains { workout in
                probableWorkoutDuplicate(workout, record: record, knownActivityType: knownActivityType)
            }
        }
    }

    /// Filters out HealthKit workouts that duplicate app-created SwiftData records.
    ///
    /// Strategy:
    /// - **Primary**: Match by `healthKitWorkoutID` (links SwiftData → HealthKit record)
    /// - **Fallback**: If `isFromThisApp` AND a type+date-proximate record exists, assume duplicate
    ///   (handles HealthKit write failures where `healthKitWorkoutID` was never populated)
    ///
    /// Watch workouts share the parent iOS app's bundle ID, so `isFromThisApp` alone
    /// cannot distinguish Watch vs iOS workouts. Without type+date-proximity check,
    /// Watch workouts without ExerciseRecords are incorrectly hidden.
    func filteringAppDuplicates(
        against records: [ExerciseRecord],
        tombstonedIDs: Set<String> = [],
        knownActivityType: WorkoutActivityType? = nil
    ) -> [WorkoutSummary] {
        let appLinkedHKIDs: Set<String> = Set(
            records.compactMap { id in
                guard let id = id.healthKitWorkoutID, !id.isEmpty else { return nil }
                return id
            }
        )

        let unlinkedRecords = records.filter { $0.healthKitWorkoutID?.isEmpty != false }
        let recordIndex = WorkoutTimeIndex(unlinkedRecords, date: \.date)

        return filter { workout in
            // Tombstone: user explicitly deleted this workout — never show again
            if tombstonedIDs.contains(workout.id) { return false }
            // Primary: exact HK ID match → ExerciseRecord covers this workout
            if appLinkedHKIDs.contains(workout.id) { return false }
            // Fallback: from this app AND a type+date matching record exists (±2 min)
            // Without type+date check, Watch workouts with no ExerciseRecord are lost.
            if workout.isFromThisApp {
                let hasProbableMatch = recordIndex.candidates(near: workout.date).contains { record in
                    probableWorkoutDuplicate(workout, record: record, knownActivityType: knownActivityType)
                }
                if hasProbableMatch { return false }
            }
            return true
        }
    }
}

/// Two-minute buckets limit legacy proximity matching to nearby candidates.
private struct WorkoutTimeIndex<Value> {
    private let buckets: [Double: [Value]]

    init(_ values: [Value], date: KeyPath<Value, Date>) {
        var buckets: [Double: [Value]] = [:]
        for value in values {
            if let bucket = Self.bucket(for: value[keyPath: date]) {
                buckets[bucket, default: []].append(value)
            }
        }
        self.buckets = buckets
    }

    func candidates(near date: Date) -> [Value] {
        guard let bucket = Self.bucket(for: date) else { return [] }
        return [bucket - 1, bucket, bucket + 1].flatMap { buckets[$0] ?? [] }
    }

    private static func bucket(for date: Date) -> Double? {
        let seconds = date.timeIntervalSinceReferenceDate
        return seconds.isFinite ? floor(seconds / 120) : nil
    }
}

/// Exact linked IDs are handled by the caller; a different linked ID cannot
/// erase a separate session through the legacy proximity fallback.
private func probableWorkoutDuplicate(
    _ workout: WorkoutSummary, record: ExerciseRecord, knownActivityType: WorkoutActivityType?
) -> Bool {
    guard record.healthKitWorkoutID?.isEmpty != false,
          abs(record.date.timeIntervalSince(workout.date)) < 120 else { return false }
    if knownActivityType == workout.activityType { return true }
    if record.exerciseType == workout.activityType.rawValue { return true }
    if WorkoutActivityType.infer(from: record.exerciseType) == workout.activityType { return true }
    if let definitionID = record.exerciseDefinitionID,
       (WorkoutActivityType(rawValue: definitionID) ?? WorkoutActivityType.infer(from: definitionID)) == workout.activityType {
        return true
    }
    return workout.activityType.category == .strength && record.hasSetData
}
