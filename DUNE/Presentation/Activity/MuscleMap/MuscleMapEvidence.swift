import Foundation

/// Original exercise evidence, kept separate from estimated fatigue and engagement volume.
struct MuscleMapEvidence {
    enum Availability: Equatable { case available, partial, unavailable }
    enum Origin: Equatable { case local, healthKit }

    struct Set: Identifiable {
        let id: String
        let number: Int
        let type: SetType
        let isCompleted: Bool
        let weightKg: Double?
        let reps: Int?

        var volumeKg: Double? {
            guard isCompleted, let weightKg, weightKg > 0, weightKg.isFinite,
                  let reps, reps > 0 else { return nil }
            let value = weightKg * Double(reps)
            return value.isFinite ? value : nil
        }
    }

    struct Record: Identifiable {
        let sourceID: String
        var id: String { sourceID }
        let date: Date
        let exerciseName: String
        let primaryMuscles: [MuscleGroup]
        let secondaryMuscles: [MuscleGroup]
        let sets: [Set]
        let origin: Origin
        let hasOriginalSets: Bool
        let durationMinutes: Double?
        var storedVolumeKg: Double? = nil
        var isBodyweightExercise = false
        var activityType: WorkoutActivityType? = nil

        var recordedDurationSeconds: Double? {
            guard let durationMinutes else { return nil }
            let seconds = durationMinutes * 60
            guard seconds.isFinite, seconds > 0, seconds < Double(Int64.max) else { return nil }
            return seconds
        }

        var completedSetCount: Int { sets.filter(\.isCompleted).count }
        var reps: Int { sets.filter(\.isCompleted).compactMap(\.reps).filter { $0 > 0 }.reduce(0, +) }
        var volumeKg: Double? {
            if let storedVolumeKg, storedVolumeKg.isFinite, storedVolumeKg > 0 { return storedVolumeKg }
            let values = sets.compactMap(\.volumeKg)
            guard !values.isEmpty else { return nil }
            let total = values.reduce(0, +)
            return total.isFinite ? min(total, 999_999) : nil
        }
        var isBodyweight: Bool {
            isBodyweightExercise && hasOriginalSets && completedSetCount > 0 && volumeKg == nil &&
                sets.contains { $0.isCompleted && ($0.reps ?? 0) > 0 && $0.weightKg == nil }
        }
    }

    struct Day: Identifiable {
        let date: Date
        let volumeKg: Double
        let reps: Int
        var id: Date { date }
    }

    struct Summary {
        let volumeKg: Double
        let completedSetCount: Int
        let reps: Int
        let daily: [Day]
        let records: [Record]
        let unmappedRecords: [Record]
        let availability: Availability

        var workoutDuration: WorkoutDuration? {
            let durations = records.compactMap(\.recordedDurationSeconds)
            let seconds = durations.reduce(0, +)
            guard seconds > 0, seconds < Double(Int64.max) else { return nil }
            return WorkoutDuration(seconds: seconds, isPartial: durations.count < records.count)
        }
    }

    struct WorkoutDuration {
        let seconds: Double
        let isPartial: Bool
    }

    let records: [Record]
    let availability: Availability
    let recoveryCalculatedAt: Date?
    /// Earliest day confirmed by a successful HealthKit query and read coverage evidence.
    var authorizedCoverageStart: Date? = nil
    var coverageQueriedAt: Date? = nil

    func availability(for days: Int, referenceDate: Date = Date(), calendar: Calendar = .current) -> Availability {
        guard availability != .unavailable else { return .unavailable }
        let count = [7, 14, 28].contains(days) ? days : 7
        let today = calendar.startOfDay(for: referenceDate)
        let start = calendar.date(byAdding: .day, value: 1 - count, to: today) ?? today
        guard let authorizedCoverageStart, let coverageQueriedAt,
              calendar.isDate(coverageQueriedAt, inSameDayAs: referenceDate),
              authorizedCoverageStart <= start else { return .partial }
        return .available
    }

    func summary(for muscle: MuscleGroup, days: Int, referenceDate: Date = Date(), calendar: Calendar = .current) -> Summary {
        let count = [7, 14, 28].contains(days) ? days : 7
        let today = calendar.startOfDay(for: referenceDate)
        let start = calendar.date(byAdding: .day, value: 1 - count, to: today) ?? today
        let period = records.filter { $0.date >= start && $0.date <= referenceDate }
        let selected = period.filter { $0.primaryMuscles.contains(muscle) || $0.secondaryMuscles.contains(muscle) }
        let unmapped = period.filter { $0.primaryMuscles.isEmpty && $0.secondaryMuscles.isEmpty }
        var totals: [Date: (volume: Double, reps: Int)] = [:]
        for record in selected {
            let day = calendar.startOfDay(for: record.date)
            let current = totals[day] ?? (0, 0)
            totals[day] = (current.volume + (record.volumeKg ?? 0), current.reps + record.reps)
        }
        let buckets = (0..<count).compactMap { index -> Day? in
            guard let date = calendar.date(byAdding: .day, value: index, to: start) else { return nil }
            let total = totals[date] ?? (0, 0)
            return Day(date: date, volumeKg: total.volume, reps: total.reps)
        }
        return Summary(volumeKg: selected.compactMap(\.volumeKg).reduce(0, +),
                       completedSetCount: selected.reduce(0) { $0 + $1.completedSetCount },
                       reps: selected.reduce(0) { $0 + $1.reps }, daily: buckets,
                       records: selected.sorted { $0.date > $1.date },
                       unmappedRecords: unmapped.sorted { $0.date > $1.date },
                       availability: availability(for: count, referenceDate: referenceDate, calendar: calendar))
    }
}
