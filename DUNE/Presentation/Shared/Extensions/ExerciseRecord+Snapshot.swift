import Foundation

extension ExerciseRecord {
    /// Captures the fields required for badge date replay before leaving the SwiftData context.
    func badgeHistorySession(library: ExerciseLibraryQuerying) -> WorkoutBadgeHistoryRecovery.Session? {
        let definition = exerciseDefinitionID.flatMap { library.exercise(byID: $0) }
        let activity = definition?.resolvedActivityType ?? WorkoutActivityType.infer(from: exerciseType) ?? .other
        let completed = completedSets
        let sets = completed.compactMap { set -> SetSnapshot? in
            guard let weight = set.weight, let reps = set.reps else { return nil }
            return SetSnapshot.validated(weight: weight, reps: reps)
        }
        let setDuration = completed.compactMap(\.duration).reduce(0, +)
        let seconds = duration > 0 && duration.isFinite && duration < 86_400 ? duration : setDuration
        let setDistance = completed.compactMap(\.distance).reduce(0, +) * 1_000
        let legacyDistance = distance.map { $0 <= 500 ? $0 * 1_000 : $0 }
        let meters = (setDistance > 0 ? setDistance : legacyDistance).flatMap {
            $0 > 0 && $0.isFinite && $0 < 500_000 ? $0 : nil
        }
        let hasStairData = (activity == .stairClimbing || activity == .stairStepper)
            && (floorsAscended != nil || stairFloorEstimate != nil || stairFloorCorrection != nil)
        guard hasMeaningfulContent || meters != nil || hasStairData, seconds.isFinite else { return nil }
        let pace = averagePaceSecondsPerKm ?? meters.flatMap { seconds > 0 ? seconds / ($0 / 1_000) : nil }
        let summary = WorkoutSummary(id: healthKitWorkoutID ?? "record-\(id.uuidString)",
            type: exerciseType, activityType: activity, duration: seconds,
            calories: bestCalories, distance: meters, date: date, averagePace: pace,
            elevationAscended: elevationGainMeters, stepCount: stepCount.map(Double.init),
            flightsClimbed: floorsAscended)
        let liftName = sets.isEmpty ? nil : (exerciseDefinitionID ?? exerciseType)
        var stairs: WorkoutBadgeStairMetrics?
        if activity == .stairClimbing || activity == .stairStepper {
            let floorCount = StairMachineFloorCount.resolve(
                measured: floorsAscended, estimate: stairFloorEstimate,
                levelEstimate: StairMachineFloorCount.estimate(levelChanges: cardioMachineLevelChanges, duration: seconds),
                correction: stairFloorCorrection)
            stairs = WorkoutBadgeStairMetrics(floors: floorCount,
                averageLevel: cardioMachineLevelAverage, maximumLevel: cardioMachineLevelMax)
        }
        return .init(workout: summary, localRecordID: id, liftName: liftName,
                     sets: sets, volume: completed.trainingVolume() ?? 0, stairMetrics: stairs)
    }

    func snapshot(library: ExerciseLibraryQuerying) -> ExerciseRecordSnapshot {
        var primary = primaryMuscles
        var secondary = secondaryMuscles

        let definition: ExerciseDefinition?
        if primary.isEmpty,
           let exerciseDefinitionID,
           let resolved = library.exercise(byID: exerciseDefinitionID) {
            primary = resolved.primaryMuscles
            secondary = resolved.secondaryMuscles
            definition = resolved
        } else if let exerciseDefinitionID {
            definition = library.exercise(byID: exerciseDefinitionID)
        } else {
            definition = nil
        }

        let completedSets = self.completedSets
        let totalWeight = completedSets.trainingVolume()
        let totalReps = completedSets.compactMap(\.reps).reduce(0, +)
        let durationMinutes = duration > 0 ? min(duration / 60.0, 480) : nil
        let distanceKm = distance.flatMap { $0 > 0 ? min($0 / 1000.0, 500) : nil }

        // Per-set snapshots for 1RM / rep-max / volume calculation
        let setSnapshots: [SetSnapshot] = completedSets.compactMap { set in
            guard let weight = set.weight, weight > 0,
                  let reps = set.reps, reps > 0 else { return nil }
            return SetSnapshot(weight: weight, reps: reps)
        }

        return ExerciseRecordSnapshot(
            date: date,
            exerciseDefinitionID: exerciseDefinitionID,
            exerciseName: definition?.localizedName ?? definition?.name ?? exerciseType,
            primaryMuscles: primary,
            secondaryMuscles: secondary,
            completedSetCount: completedSets.count,
            totalWeight: totalWeight,
            totalReps: totalReps > 0 ? totalReps : nil,
            durationMinutes: durationMinutes,
            distanceKm: distanceKm,
            completedSetSnapshots: setSnapshots
        )
    }
}
