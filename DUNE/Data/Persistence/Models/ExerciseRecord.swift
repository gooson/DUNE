import Foundation
import SwiftData

@Model
final class ExerciseRecord {
    var id: UUID = UUID()
    var date: Date = Date()
    var exerciseType: String = ""
    var duration: TimeInterval = 0
    var calories: Double?
    var distance: Double?
    var stepCount: Int?
    /// Average pace for cardio sessions (seconds per kilometer).
    var averagePaceSecondsPerKm: Double?
    /// Average cadence for cardio sessions (steps per minute).
    var averageCadenceStepsPerMinute: Double?
    /// Elevation gain for cardio sessions (meters).
    var elevationGainMeters: Double?
    /// Floors ascended reported by motion sensors.
    var floorsAscended: Double?
    /// Session estimate is independent of reported or manually confirmed floors.
    var stairFloorEstimate: Int?
    var stairFloorCorrectionData: Data?
    /// Average machine level for non-distance machine cardio sessions.
    var cardioMachineLevelAverage: Double?
    /// Max machine level reached during non-distance machine cardio sessions.
    var cardioMachineLevelMax: Int?
    /// Encoded machine level, treadmill incline or mixed-environment history. The persisted name predates incline tracking.
    var cardioMachineLevelChangesData: Data?
    var memo: String = ""
    var isFromHealthKit: Bool = false
    var healthKitWorkoutID: String?
    var createdAt: Date = Date()

    // V2 fields
    @Relationship(deleteRule: .cascade, inverse: \WorkoutSet.exerciseRecord)
    var sets: [WorkoutSet]? = []
    var exerciseDefinitionID: String?
    var primaryMusclesRaw: [String] = []
    var secondaryMusclesRaw: [String] = []
    var equipmentRaw: String?
    var estimatedCalories: Double?
    var calorieSourceRaw: String = CalorieSource.manual.rawValue
    /// User-rated perceived exertion (1-10). nil means user skipped.
    var rpe: Int?
    /// Auto-calculated workout intensity (0.0–1.0). nil means not computed.
    var autoIntensityRaw: Double?
    /// VO2 Max (cardio fitness) captured at workout time (ml/kg/min). nil if unavailable.
    var cardioFitnessVO2Max: Double?
    /// Number of sets planned when this workout began. nil for legacy records.
    var plannedSetCount: Int?
    /// `user` or `setAverage`. nil means the source is unknown.
    var effortSourceRaw: String?

    init(
        date: Date = Date(),
        exerciseType: String = "",
        duration: TimeInterval = 0,
        calories: Double? = nil,
        distance: Double? = nil,
        stepCount: Int? = nil,
        averagePaceSecondsPerKm: Double? = nil,
        averageCadenceStepsPerMinute: Double? = nil,
        elevationGainMeters: Double? = nil,
        floorsAscended: Double? = nil,
        cardioMachineLevelAverage: Double? = nil,
        cardioMachineLevelMax: Int? = nil,
        cardioMachineLevelChanges: [CardioMachineLevelChange] = [],
        treadmillIncline: TreadmillIncline? = nil,
        memo: String = "",
        isFromHealthKit: Bool = false,
        healthKitWorkoutID: String? = nil,
        exerciseDefinitionID: String? = nil,
        primaryMuscles: [MuscleGroup] = [],
        secondaryMuscles: [MuscleGroup] = [],
        equipment: Equipment? = nil,
        estimatedCalories: Double? = nil,
        calorieSource: CalorieSource = .manual,
        rpe: Int? = nil,
        autoIntensityRaw: Double? = nil,
        cardioFitnessVO2Max: Double? = nil,
        plannedSetCount: Int? = nil,
        effortSourceRaw: String? = nil
    ) {
        self.id = UUID()
        self.date = date
        self.exerciseType = exerciseType
        self.duration = duration
        self.calories = calories
        self.distance = distance
        self.stepCount = stepCount
        self.averagePaceSecondsPerKm = averagePaceSecondsPerKm
        self.averageCadenceStepsPerMinute = averageCadenceStepsPerMinute
        self.elevationGainMeters = elevationGainMeters
        self.floorsAscended = floorsAscended
        self.cardioMachineLevelAverage = cardioMachineLevelAverage
        self.cardioMachineLevelMax = cardioMachineLevelMax.flatMap { (1...99).contains($0) ? $0 : nil }
        if let treadmillIncline {
            self.cardioMachineLevelChangesData = try? JSONEncoder().encode(treadmillIncline)
        } else if !cardioMachineLevelChanges.isEmpty {
            self.cardioMachineLevelChangesData = try? JSONEncoder().encode(cardioMachineLevelChanges)
        }
        self.memo = memo
        self.isFromHealthKit = isFromHealthKit
        self.healthKitWorkoutID = healthKitWorkoutID
        self.createdAt = Date()
        self.exerciseDefinitionID = exerciseDefinitionID
        self.primaryMusclesRaw = primaryMuscles.map(\.rawValue)
        self.secondaryMusclesRaw = secondaryMuscles.map(\.rawValue)
        self.equipmentRaw = equipment?.rawValue
        self.estimatedCalories = estimatedCalories
        self.calorieSourceRaw = calorieSource.rawValue
        self.rpe = rpe
        self.autoIntensityRaw = autoIntensityRaw
        self.cardioFitnessVO2Max = cardioFitnessVO2Max
        self.plannedSetCount = plannedSetCount
        self.effortSourceRaw = effortSourceRaw
    }

    // MARK: - Computed Accessors

    var stairFloorCorrection: StairMachineFloorCorrection? {
        get {
            guard let stairFloorCorrectionData else { return nil }
            return try? JSONDecoder().decode(StairMachineFloorCorrection.self, from: stairFloorCorrectionData)
        }
        set {
            stairFloorCorrectionData = newValue.flatMap { try? JSONEncoder().encode($0) }
        }
    }

    var cardioMachineLevelChanges: [CardioMachineLevelChange] {
        guard let cardioMachineLevelChangesData,
              let changes = try? JSONDecoder().decode([CardioMachineLevelChange].self, from: cardioMachineLevelChangesData) else {
            return []
        }
        return changes.filter { (0...604_800).contains($0.elapsedSeconds) && (1...20).contains($0.level) }
    }

    var environmentSegments: [CardioEnvironmentSegment] {
        get {
            guard let data = cardioMachineLevelChangesData,
                  let history = try? JSONDecoder().decode(CardioEnvironmentHistory.self, from: data),
                  let valid = CardioEnvironmentHistory.validated(history.segments) else { return [] }
            return valid.segments
        }
        set {
            // A single environment continues to use its original incline or machine profile.
            guard let history = CardioEnvironmentHistory.validated(newValue),
                  abs(newValue.reduce(0) { $0 + $1.duration } - duration) < 0.01,
                  abs(newValue.reduce(0) { $0 + $1.distanceMeters } - (distance ?? 0) * 1_000) < 0.01,
                  let data = try? JSONEncoder().encode(history) else { return }
            cardioMachineLevelChangesData = data
        }
    }

    var treadmillIncline: TreadmillIncline? {
        guard let cardioMachineLevelChangesData else { return nil }
        return try? JSONDecoder().decode(TreadmillIncline.self, from: cardioMachineLevelChangesData)
    }

    var primaryMuscles: [MuscleGroup] {
        primaryMusclesRaw.compactMap { MuscleGroup(rawValue: $0) }
    }

    var secondaryMuscles: [MuscleGroup] {
        secondaryMusclesRaw.compactMap { MuscleGroup(rawValue: $0) }
    }

    var equipment: Equipment? {
        equipmentRaw.flatMap { Equipment(rawValue: $0) }
    }

    var calorieSource: CalorieSource {
        CalorieSource(rawValue: calorieSourceRaw) ?? .manual
    }

    /// Best available calorie value: HealthKit > MET estimation > manual input
    var bestCalories: Double? {
        switch calorieSource {
        case .healthKit: calories
        case .met: estimatedCalories
        case .manual: calories
        }
    }

    /// Whether this record has structured set data (vs legacy flat record)
    var hasSetData: Bool {
        !(sets ?? []).isEmpty
    }

    /// Whether this record carries user-visible content beyond a bare stub.
    /// Empty stubs (0 duration, no calories, no sets) linked to HealthKit
    /// should defer to the richer HealthKit WorkoutSummary.
    var hasMeaningfulContent: Bool {
        hasSetData || duration > 0 || bestCalories != nil
    }

    /// Completed sets sorted by setNumber
    var completedSets: [WorkoutSet] {
        (sets ?? []).filter(\.isCompleted).sorted { $0.setNumber < $1.setNumber }
    }
}
