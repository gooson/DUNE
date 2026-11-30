import Foundation
import Observation

// MARK: - Draft Persistence

/// Codable snapshot of a compound workout session for background/crash recovery
struct CompoundWorkoutDraft: Codable {
    let exerciseIDs: [String]
    let exerciseSets: [[DraftSet]]
    let currentExerciseIndex: Int
    let currentRound: Int
    let sessionStartTime: Date
    let savedAt: Date
    var exerciseClocks: [WorkoutExerciseClock?]? = nil
    var wasTransitioning: Bool? = nil

    struct DraftSet: Codable {
        let setNumber: Int
        let weight: String
        let reps: String
        let duration: String
        let distance: String
        let level: String?
        let isCompleted: Bool
        let setTypeRaw: String
        let restDuration: TimeInterval?
        var actualRestSeconds: TimeInterval? = nil
        var plannedReps: Int? = nil
        var rpe: Double? = nil
        var rpeSourceRaw: String? = nil
    }

    private static let userDefaultsKey = "com.raftel.dailve.compound_workout_draft"

    /// Encode failure preserves previous draft (if any) to avoid data loss.
    static func save(_ draft: CompoundWorkoutDraft) {
        guard let data = try? JSONEncoder().encode(draft) else {
            AppLogger.exercise.error("Failed to encode compound workout draft")
            return
        }
        UserDefaults.standard.set(data, forKey: userDefaultsKey)
    }

    static func load() -> CompoundWorkoutDraft? {
        guard let data = UserDefaults.standard.data(forKey: userDefaultsKey) else { return nil }
        guard let draft = try? JSONDecoder().decode(CompoundWorkoutDraft.self, from: data) else {
            AppLogger.exercise.error("Failed to decode compound workout draft")
            return nil
        }
        return draft
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: userDefaultsKey)
    }
}

/// Orchestrates a multi-exercise compound workout (superset or circuit)
@Observable
@MainActor
final class CompoundWorkoutViewModel {
    let config: CompoundWorkoutConfig

    /// One WorkoutSessionViewModel per exercise
    private(set) var exerciseViewModels: [WorkoutSessionViewModel]

    /// Current exercise index within a round
    private(set) var currentExerciseIndex: Int = 0

    /// Current round (1-based)
    private(set) var currentRound: Int = 1

    /// Whether the inter-exercise rest timer should be shown
    private(set) var isTransitioning: Bool = false

    /// Session start time
    private(set) var sessionStartTime: Date

    var isSaving: Bool = false
    var validationError: String?

    var currentExercise: ExerciseDefinition {
        config.exercises[currentExerciseIndex]
    }

    var currentViewModel: WorkoutSessionViewModel {
        exerciseViewModels[currentExerciseIndex]
    }

    var isLastExerciseInRound: Bool {
        currentExerciseIndex == config.exercises.count - 1
    }

    var isLastRound: Bool {
        currentRound >= config.totalRounds
    }

    var isComplete: Bool {
        isLastExerciseInRound && isLastRound
    }

    /// Total completed sets across all exercises
    var totalCompletedSets: Int {
        exerciseViewModels.reduce(0) { $0 + $1.completedSetCount }
    }

    /// Progress through rounds (0.0 - 1.0)
    var roundProgress: Double {
        guard config.totalRounds > 0 else { return 0 }
        let exercisesPerRound = config.exercises.count
        let totalSteps = config.totalRounds * exercisesPerRound
        guard totalSteps > 0 else { return 0 }
        let completedSteps = (currentRound - 1) * exercisesPerRound + currentExerciseIndex
        return Double(completedSteps) / Double(totalSteps)
    }

    init(config: CompoundWorkoutConfig, at date: Date = .now) {
        sessionStartTime = date
        self.config = config
        self.exerciseViewModels = config.exercises.map { exercise in
            let viewModel = WorkoutSessionViewModel(exercise: exercise)
            viewModel.exerciseClock = WorkoutExerciseClock()
            return viewModel
        }
        exerciseViewModels.first?.exerciseClock?.start(at: date)
    }

    // MARK: - Navigation

    /// Advance to the next exercise in the circuit/superset
    func advanceToNextExercise(at date: Date = .now) {
        guard !isTransitioning else { return }
        if currentExerciseIndex < config.exercises.count - 1 {
            // Move to next exercise in this round
            currentViewModel.exerciseClock?.stop(at: date)
            currentExerciseIndex += 1
            isTransitioning = true
        } else if currentRound < config.totalRounds {
            // Start next round
            currentViewModel.exerciseClock?.stop(at: date)
            currentRound += 1
            currentExerciseIndex = 0
            isTransitioning = true
            // Add a new set for each exercise for the new round
            for vm in exerciseViewModels {
                vm.addSet()
            }
        }
        // If we're at the last exercise of the last round, do nothing (user should save)
    }

    /// Called when the transition rest timer completes
    func finishTransition(at date: Date = .now) {
        guard isTransitioning else { return }
        isTransitioning = false
        currentViewModel.exerciseClock?.start(at: date)
    }

    /// Go to a specific exercise by index
    func goToExercise(at index: Int, date: Date = .now) {
        guard config.exercises.indices.contains(index) else { return }
        currentViewModel.exerciseClock?.stop(at: date)
        currentExerciseIndex = index
        isTransitioning = false
        currentViewModel.exerciseClock?.start(at: date)
    }

    // MARK: - Record Creation

    /// Creates all ExerciseRecords for the completed workout.
    /// Returns records only for exercises that have completed sets.
    func createAllRecords(weightUnit: WeightUnit = .kg, at date: Date = .now) -> [ExerciseRecord] {
        guard !isSaving else { return [] }
        isSaving = true

        validationError = nil
        var records: [ExerciseRecord] = []
        var nextStart = sessionStartTime
        for vm in exerciseViewModels where vm.hasCompletedSet {
            guard let record = vm.createValidatedRecord(weightUnit: weightUnit, at: date) else {
                validationError = vm.validationError
                for session in exerciseViewModels { session.didFinishSaving() }
                isSaving = false
                return []
            }
            // A circuit revisits exercises. Give the aggregated HealthKit records non-overlapping windows.
            record.date = nextStart
            nextStart = nextStart.addingTimeInterval(record.duration)
            records.append(record)
        }

        if records.isEmpty {
            validationError = String(localized: "Complete at least one set in any exercise")
            isSaving = false
        }
        // When records exist, caller (View) must reset isSaving after insert
        return records
    }

    /// Call from View after successfully inserting records into ModelContext
    func didFinishSaving() {
        isSaving = false
    }

    // MARK: - Load Previous Data

    func loadPreviousSets(from records: [ExerciseRecord]) {
        for vm in exerciseViewModels {
            vm.loadPreviousSets(from: records)
        }
    }

    // MARK: - Draft Persistence

    func saveDraft(at date: Date = .now) {
        let exerciseSets = exerciseViewModels.map { vm in
            vm.sets.map { set in
                CompoundWorkoutDraft.DraftSet(
                    setNumber: set.setNumber,
                    weight: set.weight,
                    reps: set.reps,
                    duration: set.duration,
                    distance: set.distance,
                    level: set.level,
                    isCompleted: set.isCompleted,
                    setTypeRaw: set.setType.rawValue,
                    restDuration: set.restDuration,
                    actualRestSeconds: set.actualRestSeconds,
                    plannedReps: set.plannedReps,
                    rpe: set.rpe,
                    rpeSourceRaw: set.rpeSourceRaw
                )
            }
        }
        let draft = CompoundWorkoutDraft(
            exerciseIDs: config.exercises.map(\.id),
            exerciseSets: exerciseSets,
            currentExerciseIndex: currentExerciseIndex,
            currentRound: currentRound,
            sessionStartTime: sessionStartTime,
            savedAt: date,
            exerciseClocks: exerciseViewModels.map { $0.exerciseClock?.snapshot(at: date) },
            wasTransitioning: isTransitioning
        )
        CompoundWorkoutDraft.save(draft)
    }

    @discardableResult
    func restoreFromDraft(_ draft: CompoundWorkoutDraft, at date: Date = .now) -> Bool {
        let configIDs = config.exercises.map(\.id)
        guard draft.exerciseIDs == configIDs else { return false }
        guard draft.exerciseSets.count == exerciseViewModels.count else { return false }

        sessionStartTime = draft.sessionStartTime
        currentExerciseIndex = max(0, min(draft.currentExerciseIndex, config.exercises.count - 1))
        currentRound = draft.currentRound
        isTransitioning = draft.wasTransitioning ?? false

        let clocks = draft.exerciseClocks.flatMap { $0.count == exerciseViewModels.count ? $0 : nil }
            ?? WorkoutExerciseClock.restoreLegacy(
                startedAt: draft.sessionStartTime,
                savedAt: draft.savedAt,
                completedSets: draft.exerciseSets.map { $0.filter(\.isCompleted).count }
            ).map(Optional.some)
        for (vmIndex, draftSets) in draft.exerciseSets.enumerated() {
            let vm = exerciseViewModels[vmIndex]
            vm.sets = draftSets.map { draftSet in
                var editable = EditableSet(setNumber: draftSet.setNumber)
                editable.weight = draftSet.weight
                editable.reps = draftSet.reps
                editable.duration = draftSet.duration
                editable.distance = draftSet.distance
                editable.level = draftSet.level ?? ""
                editable.isCompleted = draftSet.isCompleted
                editable.setType = SetType(rawValue: draftSet.setTypeRaw) ?? .working
                editable.restDuration = draftSet.restDuration
                editable.actualRestSeconds = draftSet.actualRestSeconds
                editable.plannedReps = draftSet.plannedReps
                editable.rpe = draftSet.rpe.flatMap(RPELevel.validate)
                editable.rpeSourceRaw = draftSet.rpeSourceRaw
                return editable
            }
            vm.exerciseClock = clocks[vmIndex] ?? WorkoutExerciseClock()
            vm.markDraftRestored()
        }
        if !isTransitioning, exerciseViewModels.indices.contains(currentExerciseIndex) {
            currentViewModel.exerciseClock?.start(at: date)
        }
        return true
    }

    static func clearDraft() {
        CompoundWorkoutDraft.clear()
    }
}
