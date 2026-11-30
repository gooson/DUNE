import Foundation

protocol CalorieEstimating: Sendable {
    /// Estimate active calories above the resting baseline using a gross MET.
    /// - Parameters:
    ///   - metValue: Metabolic Equivalent of Task for the exercise
    ///   - bodyWeightKg: User's body weight in kilograms
    ///   - durationSeconds: Total exercise duration in seconds
    ///   - restSeconds: Total rest time in seconds (subtracted from active time)
    /// - Returns: Estimated calories, or nil if inputs are invalid
    func estimate(
        metValue: Double,
        bodyWeightKg: Double,
        durationSeconds: TimeInterval,
        restSeconds: TimeInterval
    ) -> Double?
}

struct CalorieEstimationService: CalorieEstimating {
    static let defaultBodyWeightKg: Double = 70.0
    static let bodyWeightRange: ClosedRange<Double> = 20...500

    func estimate(
        metValue: Double,
        bodyWeightKg: Double,
        durationSeconds: TimeInterval,
        restSeconds: TimeInterval
    ) -> Double? {
        guard (0..<30).contains(metValue), metValue > 0,
              Self.bodyWeightRange.contains(bodyWeightKg),
              (0..<28_800).contains(durationSeconds), durationSeconds > 0,
              restSeconds.isFinite, (0..<durationSeconds).contains(restSeconds)
        else { return nil }

        let activeHours = (durationSeconds - restSeconds) / 3600
        return max(metValue - 1, 0) * bodyWeightKg * activeHours
    }

    /// 2024 Adult Compendium level-ground walking and running pace bands.
    /// Very low or implausible speeds leave the exercise's configured MET in use.
    static func outdoorPaceMET(distanceMeters: Double, activeSeconds: TimeInterval, isWalking: Bool) -> Double? {
        guard distanceMeters.isFinite, distanceMeters >= 100,
              activeSeconds.isFinite, activeSeconds >= 60 else { return nil }
        let mph = distanceMeters / activeSeconds * (3600 / 1609.344)
        if isWalking {
            switch mph {
            case 1.0..<2.0: return 2.3
            case 2.0..<2.5: return 2.8
            case 2.5..<2.8: return 3.0
            case 2.8..<3.5: return 3.8
            case 3.5..<4.0: return 4.8
            case 4.0..<4.5: return 5.5
            case 4.5..<5.0: return 7.0
            default: return nil
            }
        }

        switch mph {
        case 4.0..<4.3: return 6.5
        case 4.3..<5.0: return 7.8
        case 5.0..<5.5: return 8.5
        case 5.5..<6.0: return 9.0
        case 6.0..<6.7: return 9.3
        case 6.7..<7.0: return 10.5
        case 7.0..<7.5: return 11.0
        case 7.5..<8.0: return 11.8
        case 8.0..<8.6: return 12.0
        case 8.6..<9.0: return 12.5
        case 9.0..<9.3: return 13.0
        case 9.3..<11.0: return 14.8
        case 11.0..<12.0: return 16.8
        case 12.0..<13.0: return 18.5
        default: return nil
        }
    }
}

struct StrengthExerciseEnergy {
    let duration: TimeInterval
    let timedWork: TimeInterval?
    let recordedRest: TimeInterval
    let metValue: Double?

    struct Allocation {
        let duration: TimeInterval
        let calories: Double?
    }

    static func allocate(
        _ exercises: [Self],
        sessionDuration: TimeInterval,
        sensorCalories: Double?,
        bodyWeightKg: Double
    ) -> [Allocation] {
        guard !exercises.isEmpty, sessionDuration.isFinite, sessionDuration > 0 else { return [] }
        let measured = exercises.map(\.duration)
        let hasMeasuredDurations = measured.allSatisfy { $0.isFinite && $0 > 0 }
        let measuredTotal = measured.reduce(0, +)
        let durations: [TimeInterval]
        if hasMeasuredDurations, measuredTotal.isFinite {
            let scale = min(1, sessionDuration / measuredTotal)
            durations = measured.map { $0 * scale }
        } else {
            // Older recovery records have no per-exercise timing.
            durations = Array(repeating: sessionDuration / Double(exercises.count), count: exercises.count)
        }
        let totalDuration = durations.reduce(0, +)
        let estimator = CalorieEstimationService()
        return zip(exercises, durations).map { exercise, duration in
            let calories: Double?
            if let sensorCalories, sensorCalories > 0, sensorCalories < 10_000 {
                calories = sensorCalories * (duration / totalDuration)
            } else if let metValue = exercise.metValue {
                let timedWork = exercise.timedWork.flatMap { $0.isFinite && $0 > 0 ? min($0, duration) : nil }
                calories = estimator.estimate(
                    metValue: metValue,
                    bodyWeightKg: bodyWeightKg,
                    durationSeconds: timedWork ?? duration,
                    restSeconds: timedWork == nil ? exercise.recordedRest : 0
                )
            } else {
                calories = nil
            }
            return Allocation(duration: duration, calories: calories)
        }
    }
}
