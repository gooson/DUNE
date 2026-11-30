import Foundation
import Testing
@testable import DUNE

@Suite("CompoundWorkoutViewModel")
@MainActor
struct CompoundWorkoutViewModelTests {

    private func makeExercise(id: String = "test-1", name: String = "Bench Press") -> ExerciseDefinition {
        ExerciseDefinition(
            id: id,
            name: name,
            localizedName: name,
            category: .strength,
            inputType: .setsRepsWeight,
            primaryMuscles: [.chest],
            secondaryMuscles: [.triceps],
            equipment: .barbell,
            metValue: 6.0
        )
    }

    private func makeConfig(
        exerciseCount: Int = 2,
        rounds: Int = 3,
        rest: Int = 30
    ) -> CompoundWorkoutConfig {
        let exercises = (0..<exerciseCount).map { i in
            makeExercise(id: "ex-\(i)", name: "Exercise \(i)")
        }
        return CompoundWorkoutConfig(
            exercises: exercises,
            mode: exerciseCount >= 3 ? .circuit : .superset,
            totalRounds: rounds,
            restBetweenExercises: rest
        )
    }

    @Test("Draft save and restore preserve target and RPE source independently of actual reps")
    func draftMetadataRoundTrip() throws {
        defer { CompoundWorkoutDraft.clear() }
        let config = makeConfig()
        let vm = CompoundWorkoutViewModel(config: config)
        vm.exerciseViewModels[0].sets[0].reps = "7"
        vm.exerciseViewModels[0].sets[0].plannedReps = 10
        vm.exerciseViewModels[0].sets[0].rpe = 8.5
        vm.exerciseViewModels[0].sets[0].rpeSourceRaw = "user"
        vm.saveDraft()

        let draft = try #require(CompoundWorkoutDraft.load())
        let restored = CompoundWorkoutViewModel(config: config)
        #expect(restored.restoreFromDraft(draft))
        let set = restored.exerciseViewModels[0].sets[0]
        #expect(set.reps == "7")
        #expect(set.plannedReps == 10)
        #expect(set.rpe == 8.5)
        #expect(set.rpeSourceRaw == "user")
    }

    @Test("Legacy draft decodes absent target and RPE metadata as unknown")
    func legacyDraftMetadataUnknown() throws {
        let config = makeConfig()
        let draft = CompoundWorkoutDraft(
            exerciseIDs: config.exercises.map(\.id),
            exerciseSets: config.exercises.map { _ in
                [CompoundWorkoutDraft.DraftSet(
                    setNumber: 1, weight: "", reps: "7", duration: "", distance: "",
                    level: "", isCompleted: false, setTypeRaw: SetType.working.rawValue,
                    restDuration: nil
                )]
            },
            currentExerciseIndex: 0,
            currentRound: 1,
            sessionStartTime: Date(),
            savedAt: Date()
        )
        var payload = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(draft)) as? [String: Any])
        var exerciseSets = try #require(payload["exerciseSets"] as? [[[String: Any]]])
        exerciseSets[0][0].removeValue(forKey: "plannedReps")
        exerciseSets[0][0].removeValue(forKey: "rpe")
        exerciseSets[0][0].removeValue(forKey: "rpeSourceRaw")
        payload["exerciseSets"] = exerciseSets

        let decoded = try JSONDecoder().decode(
            CompoundWorkoutDraft.self, from: JSONSerialization.data(withJSONObject: payload)
        )
        let restored = CompoundWorkoutViewModel(config: config)
        #expect(restored.restoreFromDraft(decoded))
        #expect(restored.exerciseViewModels[0].sets[0].reps == "7")
        #expect(restored.exerciseViewModels[0].sets[0].plannedReps == nil)
        #expect(restored.exerciseViewModels[0].sets[0].rpe == nil)
        #expect(restored.exerciseViewModels[0].sets[0].rpeSourceRaw == nil)
    }

    @Test("Alternating circuit clocks exclude transitions and create disjoint records")
    func circuitExerciseClocks() throws {
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        let vm = CompoundWorkoutViewModel(config: makeConfig(rounds: 2), at: start)
        for exercise in vm.exerciseViewModels {
            exercise.sets[0].reps = "10"
            exercise.sets[0].isCompleted = true
            exercise.bodyWeightKg = 70
        }
        vm.advanceToNextExercise(at: start.addingTimeInterval(60))
        vm.finishTransition(at: start.addingTimeInterval(90))
        vm.advanceToNextExercise(at: start.addingTimeInterval(210))
        vm.finishTransition(at: start.addingTimeInterval(240))
        let records = vm.createAllRecords(at: start.addingTimeInterval(270))

        #expect(records.map(\.duration) == [90, 120])
        let first = try #require(records.first)
        let last = try #require(records.last)
        #expect(first.date.addingTimeInterval(first.duration) == last.date)
        #expect(abs((first.estimatedCalories ?? 0) - 8.75) < 0.0001)
        #expect(abs((last.estimatedCalories ?? 0) - 350.0 / 30) < 0.0001)
    }

    @Test("Legacy compound drafts restore completed exercise timing without counting downtime")
    func legacyCompoundTiming() throws {
        let config = makeConfig()
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        let completed = CompoundWorkoutDraft.DraftSet(
            setNumber: 1, weight: "60", reps: "10", duration: "", distance: "",
            level: nil, isCompleted: true, setTypeRaw: SetType.working.rawValue, restDuration: nil
        )
        let draft = CompoundWorkoutDraft(
            exerciseIDs: config.exercises.map(\.id), exerciseSets: [[completed], [completed]],
            currentExerciseIndex: 1, currentRound: 1,
            sessionStartTime: start, savedAt: start.addingTimeInterval(120)
        )
        let resumedAt = start.addingTimeInterval(1000)
        let vm = CompoundWorkoutViewModel(config: config, at: resumedAt)
        #expect(vm.restoreFromDraft(draft, at: resumedAt))
        let records = vm.createAllRecords(at: resumedAt.addingTimeInterval(60))
        #expect(records.map(\.duration) == [60, 120])
        let first = try #require(records.first)
        let last = try #require(records.last)
        #expect(first.date.addingTimeInterval(first.duration) == last.date)
    }

    // MARK: - Initialization

    @Test("Init creates one ViewModel per exercise")
    func initCreatesViewModels() {
        let config = makeConfig(exerciseCount: 3)
        let vm = CompoundWorkoutViewModel(config: config)
        #expect(vm.exerciseViewModels.count == 3)
    }

    @Test("Init starts at first exercise, round 1")
    func initStartsAtBeginning() {
        let vm = CompoundWorkoutViewModel(config: makeConfig())
        #expect(vm.currentExerciseIndex == 0)
        #expect(vm.currentRound == 1)
    }

    @Test("Each ViewModel has correct exercise")
    func viewModelExerciseAssignment() {
        let config = makeConfig(exerciseCount: 3)
        let vm = CompoundWorkoutViewModel(config: config)
        for i in config.exercises.indices {
            #expect(vm.exerciseViewModels[i].exercise.id == config.exercises[i].id)
        }
    }

    // MARK: - Navigation

    @Test("advanceToNextExercise moves to next exercise")
    func advanceWithinRound() {
        let vm = CompoundWorkoutViewModel(config: makeConfig(exerciseCount: 3))
        vm.advanceToNextExercise()
        #expect(vm.currentExerciseIndex == 1)
        #expect(vm.currentRound == 1)
        #expect(vm.isTransitioning == true)
    }

    @Test("advanceToNextExercise wraps to next round")
    func advanceToNextRound() {
        let vm = CompoundWorkoutViewModel(config: makeConfig(exerciseCount: 2, rounds: 3))
        // Move to second exercise
        vm.advanceToNextExercise()
        vm.finishTransition()
        // Move to next round
        vm.advanceToNextExercise()
        #expect(vm.currentExerciseIndex == 0)
        #expect(vm.currentRound == 2)
    }

    @Test("advanceToNextExercise does nothing at end")
    func advanceAtEnd() {
        let vm = CompoundWorkoutViewModel(config: makeConfig(exerciseCount: 2, rounds: 1))
        vm.advanceToNextExercise() // Move to exercise 2
        vm.finishTransition()
        // At last exercise of last round — should not change
        vm.advanceToNextExercise()
        #expect(vm.currentExerciseIndex == 1)
        #expect(vm.currentRound == 1)
    }

    @Test("goToExercise navigates correctly")
    func goToExercise() {
        let vm = CompoundWorkoutViewModel(config: makeConfig(exerciseCount: 3))
        vm.goToExercise(at: 2)
        #expect(vm.currentExerciseIndex == 2)
        #expect(vm.isTransitioning == false)
    }

    @Test("goToExercise ignores invalid index")
    func goToExerciseInvalid() {
        let vm = CompoundWorkoutViewModel(config: makeConfig(exerciseCount: 2))
        vm.goToExercise(at: 5)
        #expect(vm.currentExerciseIndex == 0)
    }

    @Test("finishTransition clears transitioning state")
    func finishTransition() {
        let vm = CompoundWorkoutViewModel(config: makeConfig())
        vm.advanceToNextExercise()
        #expect(vm.isTransitioning == true)
        vm.finishTransition()
        #expect(vm.isTransitioning == false)
    }

    // MARK: - State Queries

    @Test("isLastExerciseInRound correct")
    func isLastExercise() {
        let vm = CompoundWorkoutViewModel(config: makeConfig(exerciseCount: 2))
        #expect(vm.isLastExerciseInRound == false)
        vm.advanceToNextExercise()
        #expect(vm.isLastExerciseInRound == true)
    }

    @Test("isComplete at last exercise of last round")
    func isComplete() {
        let vm = CompoundWorkoutViewModel(config: makeConfig(exerciseCount: 2, rounds: 1))
        #expect(vm.isComplete == false)
        vm.advanceToNextExercise()
        #expect(vm.isComplete == true)
    }

    @Test("roundProgress increases with advancement")
    func roundProgress() {
        let vm = CompoundWorkoutViewModel(config: makeConfig(exerciseCount: 2, rounds: 2))
        let p0 = vm.roundProgress
        vm.advanceToNextExercise()
        vm.finishTransition()
        let p1 = vm.roundProgress
        #expect(p1 > p0)
    }

    @Test("totalCompletedSets counts across all exercises")
    func totalCompletedSets() {
        let vm = CompoundWorkoutViewModel(config: makeConfig(exerciseCount: 2))
        #expect(vm.totalCompletedSets == 0)
        // Complete a set in exercise 0
        vm.exerciseViewModels[0].sets[0].reps = "10"
        vm.exerciseViewModels[0].sets[0].weight = "100"
        _ = vm.exerciseViewModels[0].toggleSetCompletion(at: 0)
        #expect(vm.totalCompletedSets == 1)
    }

    // MARK: - Record Creation

    @Test("createAllRecords returns empty when no completed sets")
    func createAllRecordsEmpty() {
        let vm = CompoundWorkoutViewModel(config: makeConfig())
        let records = vm.createAllRecords()
        #expect(records.isEmpty)
        #expect(vm.validationError != nil)
    }

    @Test("createAllRecords returns records for completed exercises")
    func createAllRecordsWithData() {
        let vm = CompoundWorkoutViewModel(config: makeConfig(exerciseCount: 2))
        // Complete a set in first exercise
        vm.exerciseViewModels[0].sets[0].reps = "10"
        vm.exerciseViewModels[0].sets[0].weight = "100"
        _ = vm.exerciseViewModels[0].toggleSetCompletion(at: 0)

        let records = vm.createAllRecords()
        #expect(records.count == 1)
    }

    @Test("isSaving prevents duplicate record creation")
    func isSavingGuard() {
        let vm = CompoundWorkoutViewModel(config: makeConfig())
        vm.isSaving = true
        let records = vm.createAllRecords()
        #expect(records.isEmpty)
    }

    // MARK: - Round Advancement Adds Sets

    @Test("Advancing to next round adds a set to each exercise")
    func nextRoundAddsSets() {
        let vm = CompoundWorkoutViewModel(config: makeConfig(exerciseCount: 2, rounds: 2))
        let initialSetCount = vm.exerciseViewModels[0].sets.count
        // Advance through all exercises in round 1
        vm.advanceToNextExercise() // move to ex 1
        vm.finishTransition()
        vm.advanceToNextExercise() // move to round 2, ex 0
        #expect(vm.exerciseViewModels[0].sets.count == initialSetCount + 1)
        #expect(vm.exerciseViewModels[1].sets.count == initialSetCount + 1)
    }
    @Test("Invalid completed exercise prevents partial save and allows retry")
    func invalidExercisePreventsPartialSave() {
        let vm = CompoundWorkoutViewModel(config: makeConfig())
        for session in vm.exerciseViewModels {
            session.sets[0].weight = "50"
            session.sets[0].reps = "10"
            session.sets[0].isCompleted = true
        }
        vm.exerciseViewModels[1].sets[0].weight = "-1"
        #expect(vm.createAllRecords().isEmpty)
        #expect(vm.validationError != nil)
        #expect(!vm.isSaving)
        #expect(vm.exerciseViewModels.allSatisfy { !$0.isSaving })
        vm.exerciseViewModels[1].sets[0].weight = "40"
        #expect(vm.createAllRecords().count == 2)
    }

}
