import Foundation
import Testing
@testable import DUNE

@Suite("WorkoutSessionViewModel")
@MainActor
struct WorkoutSessionViewModelTests {
    // Helper to create a test exercise definition
    private func makeExercise(
        inputType: ExerciseInputType = .setsRepsWeight,
        metValue: Double = 6.0,
        cardioSecondaryUnit: CardioSecondaryUnit? = nil,
        equipment: Equipment = .barbell
    ) -> ExerciseDefinition {
        ExerciseDefinition(
            id: "test-bench-press",
            name: "Bench Press",
            localizedName: "벤치프레스",
            category: .strength,
            inputType: inputType,
            primaryMuscles: [.chest],
            secondaryMuscles: [.triceps, .shoulders],
            equipment: equipment,
            metValue: metValue,
            cardioSecondaryUnit: cardioSecondaryUnit
        )
    }

    @Test("Rest draft fields survive encoding and older drafts remain readable")
    func restDraftCompatibility() throws {
        let started = Date(timeIntervalSince1970: 1000)
        let draft = WorkoutSessionDraft(
            exerciseDefinition: makeExercise(), sets: [], sessionStartTime: started,
            memo: "draft", savedAt: started, restEndDate: started.addingTimeInterval(90),
            restTotalDuration: 90, restingSetIndex: 0
        )
        let encoded = try JSONEncoder().encode(draft)
        let restored = try JSONDecoder().decode(WorkoutSessionDraft.self, from: encoded)
        #expect(restored.restEndDate == draft.restEndDate)
        #expect(restored.restingSetIndex == 0)
        var legacy = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        for key in ["restEndDate", "restTotalDuration", "restingSetIndex"] { legacy.removeValue(forKey: key) }
        let oldDraft = try JSONDecoder().decode(WorkoutSessionDraft.self, from: JSONSerialization.data(withJSONObject: legacy))
        #expect(oldDraft.restEndDate == nil)
        #expect(oldDraft.memo == "draft")
    }

    @Test("Initial state has default number of empty sets")
    func initialState() {
        let exercise = makeExercise()
        let vm = WorkoutSessionViewModel(exercise: exercise)

        #expect(vm.sets.count == WorkoutDefaults.setCount)
        #expect(vm.sets[0].setNumber == 1)
        #expect(vm.sets[0].weight.isEmpty)
        #expect(vm.sets[0].reps == "\(WorkoutDefaults.defaultReps)")
        #expect(vm.sets.last?.setNumber == WorkoutDefaults.setCount)
    }

    @Test("Initial state keeps reps empty for non-reps inputs")
    func initialStateForDurationInput() {
        let exercise = makeExercise(inputType: .durationDistance)
        let vm = WorkoutSessionViewModel(exercise: exercise)

        #expect(vm.sets.count == WorkoutDefaults.setCount)
        #expect(vm.sets[0].reps.isEmpty)
    }

    @Test("applyTemplateDefaults pre-fills reps, weight, and rest for strength templates")
    func applyTemplateDefaultsForStrength() {
        let exercise = makeExercise()
        let vm = WorkoutSessionViewModel(exercise: exercise, defaultSetCount: 2)
        let entry = TemplateEntry(
            exerciseDefinitionID: exercise.id,
            exerciseName: exercise.localizedName,
            defaultSets: 2,
            defaultReps: 8,
            defaultWeightKg: 80,
            restDuration: 120,
            equipment: exercise.equipment.rawValue
        )

        vm.applyTemplateDefaults(entry, weightUnit: .kg)

        #expect(vm.templateRestDuration == 120)
        #expect(vm.sets.count == 2)
        #expect(vm.sets[0].reps == "8")
        #expect(vm.sets[1].reps == "8")
        #expect(vm.sets[0].weight == "80")
        #expect(vm.sets[1].weight == "80")
    }

    @Test("applyTemplateDefaults ignores strength defaults for cardio templates")
    func applyTemplateDefaultsForCardio() {
        let exercise = ExerciseDefinition(
            id: "stair-climber",
            name: "Stair Climber",
            localizedName: "천국의 계단",
            category: .cardio,
            inputType: .durationDistance,
            primaryMuscles: [.quadriceps],
            secondaryMuscles: [.glutes],
            equipment: .machine,
            metValue: 9.0,
            cardioSecondaryUnit: .floors
        )
        let vm = WorkoutSessionViewModel(exercise: exercise, defaultSetCount: 1)
        let entry = TemplateEntry(
            exerciseDefinitionID: exercise.id,
            exerciseName: exercise.localizedName,
            defaultSets: 1,
            defaultReps: 30,
            defaultWeightKg: 50,
            restDuration: 90,
            equipment: exercise.equipment.rawValue
        )

        vm.applyTemplateDefaults(entry, weightUnit: .kg)

        #expect(vm.templateRestDuration == nil)
        #expect(vm.sets[0].reps.isEmpty)
        #expect(vm.sets[0].weight.isEmpty)
    }

    @Test("addSet increments set number")
    func addSet() {
        let exercise = makeExercise()
        let vm = WorkoutSessionViewModel(exercise: exercise)
        let initialCount = vm.sets.count

        vm.addSet()
        #expect(vm.sets.count == initialCount + 1)
        #expect(vm.sets.last?.setNumber == initialCount + 1)
    }

    @Test("removeSet at valid index")
    func removeSet() {
        let exercise = makeExercise()
        let vm = WorkoutSessionViewModel(exercise: exercise)
        let initialCount = vm.sets.count

        vm.removeSet(at: 1)
        #expect(vm.sets.count == initialCount - 1)
        // Set numbers should be renumbered
        for (i, set) in vm.sets.enumerated() {
            #expect(set.setNumber == i + 1)
        }
    }

    @Test("removeSet ignores invalid index")
    func removeSetInvalidIndex() {
        let exercise = makeExercise()
        let vm = WorkoutSessionViewModel(exercise: exercise)
        let initialCount = vm.sets.count

        vm.removeSet(at: 100)
        #expect(vm.sets.count == initialCount)
    }

    @Test("toggleSetCompletion changes isCompleted")
    func toggleCompletion() {
        let exercise = makeExercise()
        let vm = WorkoutSessionViewModel(exercise: exercise)

        #expect(!vm.sets[0].isCompleted)
        let first = vm.toggleSetCompletion(at: 0)
        #expect(first == true)
        #expect(vm.sets[0].isCompleted)
        let second = vm.toggleSetCompletion(at: 0)
        #expect(second == false)
        #expect(!vm.sets[0].isCompleted)
    }

    @Test("fillSetFromPrevious copies weight and reps")
    func fillFromPreviousCopiesCoreValues() {
        let exercise = makeExercise()
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.previousSets = [
            PreviousSetInfo(
                weight: 60,
                reps: 10,
                duration: nil,
                distance: nil,
                restDuration: nil
            )
        ]

        vm.fillSetFromPrevious(at: 0)
        #expect(vm.sets[0].weight == "60")
        #expect(vm.sets[0].reps == "10")
        #expect(vm.sets[0].plannedReps == 10)
    }

    @Test("History uses its saved target to plan a new set")
    func historyUsesSavedTarget() {
        let vm = WorkoutSessionViewModel(exercise: makeExercise(), defaultSetCount: 1)
        vm.previousSets = [PreviousSetInfo(
            weight: 60, reps: 7, duration: nil, distance: nil, restDuration: nil,
            plannedReps: 10, rpe: 9, rpeSourceRaw: "user"
        )]
        vm.fillSetFromPrevious(at: 0)
        #expect(vm.sets[0].plannedReps == 10)
        #expect(vm.sets[0].reps == "7")
        #expect(vm.sets[0].rpe == nil)
        #expect(vm.sets[0].rpeSourceRaw == nil)
    }

    @Test("fillSetFromPrevious copies duration and distance")
    func fillFromPreviousCopiesDurationDistance() {
        let exercise = makeExercise()
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.previousSets = [
            PreviousSetInfo(
                weight: nil,
                reps: nil,
                duration: 1800,
                distance: 5.5,
                restDuration: nil
            )
        ]

        vm.fillSetFromPrevious(at: 0)
        #expect(vm.sets[0].duration == "30")
        #expect(vm.sets[0].distance == "5.5")
    }

    @Test("Editing actual reps leaves the planned target and persisted target unchanged")
    func actualRepsDoNotChangeTarget() throws {
        let vm = WorkoutSessionViewModel(exercise: makeExercise(), defaultSetCount: 1)
        #expect(vm.sets[0].plannedReps == WorkoutDefaults.defaultReps)
        vm.sets[0].reps = "7"
        vm.sets[0].weight = "60"
        vm.sets[0].isCompleted = true
        let record = try #require(vm.createValidatedRecord())
        #expect(vm.sets[0].plannedReps == WorkoutDefaults.defaultReps)
        #expect(record.plannedSetCount == 1)
        #expect(record.completedSets[0].reps == 7)
        #expect(record.completedSets[0].plannedReps == WorkoutDefaults.defaultReps)
    }

    @Test("Missed target offers a reduction but never edits the next entered weight")
    func nextSetRecommendationIsExplicit() {
        let vm = WorkoutSessionViewModel(exercise: makeExercise(), defaultSetCount: 2)
        vm.sets[0].weight = "60"
        vm.sets[0].reps = "7"
        vm.sets[0].rpe = 9
        vm.sets[0].rpeSourceRaw = "user"
        vm.sets[0].isCompleted = true
        vm.sets[1].weight = "57.5"

        vm.prepareNextSetRecommendation(afterCompletingSetAt: 0)

        #expect(vm.pendingWeightRecommendation?.reason == .highEffort)
        #expect(vm.recommendationSetIndex == 1)
        #expect(vm.sets[1].weight == "57.5")
        #expect(vm.applyWeightRecommendation())
        #expect(vm.sets[1].weight == "55")
        #expect(vm.pendingWeightRecommendation == nil)
    }

    @Test("AI suggestion is applied only to the intended unchanged next set")
    func coachAppliesOnlyToUnchangedTarget() throws {
        let vm = WorkoutSessionViewModel(exercise: makeExercise(), defaultSetCount: 3)
        vm.sets[0].weight = "60"
        vm.sets[0].reps = "8"
        vm.sets[0].plannedReps = 10
        vm.sets[0].isCompleted = true
        vm.sets[0].rpe = 9
        vm.sets[0].rpeSourceRaw = "user"
        vm.sets[1].weight = "60"
        vm.sets[1].plannedReps = 10
        let request = try #require(vm.coachRequest(after: 0, unit: .kg, id: UUID()))
        let reply = NextSetReply(id: request.id, target: .init(kg: 57.5, reps: 8), previous: nil)
        vm.sets[1].weight = "55"
        #expect(!vm.applyCoach(reply, request: request, unit: .kg))
        #expect(vm.sets[1].weight == "55")
        vm.sets[1].weight = "60"
        let originalReps = vm.sets[1].reps
        vm.sets[1].reps = "6"
        #expect(!vm.applyCoach(reply, request: request, unit: .kg))
        let keep = NextSetReply(id: request.id, target: request.plan, previous: nil)
        #expect(!vm.applyCoach(keep, request: request, unit: .kg))
        #expect(vm.sets[1].reps == "6")
        vm.sets[1].reps = originalReps
        #expect(vm.applyCoach(reply, request: request, unit: .kg))
        #expect(vm.sets[1].weight == "57.5")
        #expect(vm.sets[1].reps == "8")
        #expect(vm.sets[1].plannedReps == 8)
        #expect(vm.sets[0].plannedReps == 10)
        #expect(vm.sets[2].weight.isEmpty)
    }

    @Test("Keeping the plan restores the planned count even when performed reps differ")
    func keepPlanUsesPlannedTarget() throws {
        let vm = WorkoutSessionViewModel(exercise: makeExercise(), defaultSetCount: 2)
        vm.sets[0].weight = "60"
        vm.sets[0].reps = "8"
        vm.sets[0].isCompleted = true
        vm.sets[1].weight = "60"
        vm.sets[1].plannedReps = 10
        vm.sets[1].reps = "8"
        let request = try #require(vm.coachRequest(after: 0, unit: .kg, id: UUID()))
        let keep = NextSetReply(id: request.id, target: request.plan, previous: nil)
        #expect(!vm.applyCoach(keep, request: request, unit: .lb))
        #expect(vm.applyCoach(keep, request: request, unit: .kg))
        #expect(vm.sets[1].reps == "10")
    }

    @Test("A weight entered after recommendation invalidates explicit apply")
    func manuallyEditedNextWeightIsProtected() {
        let vm = WorkoutSessionViewModel(exercise: makeExercise(), defaultSetCount: 2)
        vm.sets[0].weight = "60"
        vm.sets[0].reps = "7"
        vm.sets[0].isCompleted = true
        vm.prepareNextSetRecommendation(afterCompletingSetAt: 0)
        vm.sets[1].weight = "52.5"
        #expect(!vm.applyWeightRecommendation())
        #expect(vm.sets[1].weight == "52.5")
        #expect(vm.pendingWeightRecommendation == nil)
    }

    @Test("Changing the destination target invalidates a pending recommendation")
    func changedTargetInvalidatesRecommendation() {
        let vm = WorkoutSessionViewModel(exercise: makeExercise(), defaultSetCount: 2)
        vm.sets[0].weight = "60"
        vm.sets[0].reps = "7"
        vm.sets[0].isCompleted = true
        vm.sets[1].weight = "60"
        vm.prepareNextSetRecommendation(afterCompletingSetAt: 0)
        vm.sets[1].plannedReps = 8
        #expect(!vm.applyWeightRecommendation())
        #expect(vm.sets[1].weight == "60")
        #expect(vm.pendingWeightRecommendation == nil)
    }

    @Test("Unknown RPE source does not qualify a completed session for level up")
    func missingSourceBlocksLevelUp() {
        let vm = WorkoutSessionViewModel(exercise: makeExercise(), defaultSetCount: 1)
        vm.sets[0].weight = "60"
        vm.sets[0].rpe = 7
        vm.sets[0].isCompleted = true
        #expect(!vm.shouldSuggestLevelUp)
        vm.sets[0].rpeSourceRaw = "estimated"
        #expect(!vm.shouldSuggestLevelUp)
        vm.sets[0].rpeSourceRaw = "user"
        #expect(vm.shouldSuggestLevelUp)
        vm.sets[0].reps = "7"
        #expect(!vm.shouldSuggestLevelUp)
    }

    @Test("Draft roundtrip preserves targets and RPE provenance")
    func draftMetadataRoundtrip() throws {
        defer { WorkoutSessionDraft.clear() }
        let vm = WorkoutSessionViewModel(exercise: makeExercise(), defaultSetCount: 1)
        vm.sets[0].plannedReps = 8
        vm.sets[0].reps = "6"
        vm.sets[0].rpe = 9
        vm.sets[0].rpeSourceRaw = "user"
        vm.saveDraft()

        let draft = try #require(WorkoutSessionDraft.load())
        let restored = WorkoutSessionViewModel(exercise: makeExercise(), defaultSetCount: 1)
        restored.restoreFromDraft(draft)
        #expect(restored.sets[0].plannedReps == 8)
        #expect(restored.sets[0].reps == "6")
        #expect(restored.sets[0].rpe == 9)
        #expect(restored.sets[0].rpeSourceRaw == "user")
    }

    @Test("History and template initialization preserve restored draft entries")
    func restoredDraftSurvivesInitialization() throws {
        let exercise = makeExercise()
        let original = WorkoutSessionViewModel(exercise: exercise, defaultSetCount: 1)
        original.sets[0].weight = "47.5"
        original.sets[0].reps = "6"
        original.sets[0].plannedReps = 8
        original.sets[0].rpe = 9
        original.sets[0].rpeSourceRaw = "user"
        original.templateRestDuration = 75
        original.saveDraft()
        defer { WorkoutSessionDraft.clear() }
        let draft = try #require(WorkoutSessionDraft.load())

        let restored = WorkoutSessionViewModel(exercise: exercise, defaultSetCount: 1)
        restored.restoreFromDraft(draft)
        let previous = ExerciseRecord(
            date: Date(), exerciseType: exercise.name,
            exerciseDefinitionID: exercise.id, plannedSetCount: 1
        )
        previous.sets = [WorkoutSet(
            setNumber: 1, weight: 60, reps: 10, isCompleted: true,
            rpe: 7, plannedReps: 10, rpeSourceRaw: "user"
        )]
        let entry = TemplateEntry(
            exerciseDefinitionID: exercise.id, exerciseName: exercise.localizedName,
            defaultSets: 1, defaultReps: 12, defaultWeightKg: 80,
            restDuration: 120, equipment: exercise.equipment.rawValue
        )

        restored.loadPreviousSets(from: [previous])
        restored.applyTemplateDefaults(entry)
        #expect(restored.previousSets.count == 1)
        #expect(restored.sets.count == 1)
        #expect(restored.sets[0].weight == "47.5")
        #expect(restored.sets[0].reps == "6")
        #expect(restored.sets[0].plannedReps == 8)
        #expect(restored.sets[0].rpe == 9)
        #expect(restored.sets[0].rpeSourceRaw == "user")
        #expect(restored.templateRestDuration == 75)
        #expect(restored.pendingWeightRecommendation == nil)

        restored.fillSetFromPrevious(at: 0)
        #expect(restored.sets[0].weight == "60")
        #expect(restored.sets[0].plannedReps == 10)
    }

    @Test("Legacy draft does not infer a target from performed reps")
    func legacyDraftTargetStaysUnknown() throws {
        let original = WorkoutSessionDraft(
            exerciseDefinition: makeExercise(),
            sets: [.init(
                setNumber: 1, weight: "60", reps: "7", duration: "", distance: "",
                level: nil, isCompleted: true, setTypeRaw: SetType.working.rawValue,
                restDuration: nil
            )],
            sessionStartTime: Date(), memo: "", savedAt: Date()
        )
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        var rows = try #require(json["sets"] as? [[String: Any]])
        rows[0].removeValue(forKey: "plannedReps")
        rows[0].removeValue(forKey: "rpeSourceRaw")
        rows[0].removeValue(forKey: "rpe")
        json["sets"] = rows
        let legacy = try JSONDecoder().decode(
            WorkoutSessionDraft.self,
            from: JSONSerialization.data(withJSONObject: json)
        )
        let vm = WorkoutSessionViewModel(exercise: makeExercise(), defaultSetCount: 1)
        vm.restoreFromDraft(legacy)
        #expect(vm.sets[0].plannedReps == nil)
        #expect(vm.sets[0].reps == "7")
        #expect(vm.sets[0].rpeSourceRaw == nil)
    }

    @Test("Previous completed workout offers progression without changing first set weight")
    func previousWorkoutRecommendation() {
        let vm = WorkoutSessionViewModel(exercise: makeExercise(), defaultSetCount: 1)
        let record = ExerciseRecord(
            date: Date(), exerciseType: "Bench Press",
            exerciseDefinitionID: "test-bench-press", plannedSetCount: 1
        )
        record.sets = [WorkoutSet(
            setNumber: 1, weight: 60, reps: 10, isCompleted: true,
            rpe: 7, plannedReps: 10, rpeSourceRaw: "user"
        )]
        vm.loadPreviousSets(from: [record])
        #expect(vm.sets[0].weight == "60")
        #expect(vm.sets[0].plannedReps == 10)
        #expect(vm.pendingWeightRecommendation?.reason == .readyToProgress)
        #expect(vm.applyWeightRecommendation())
        #expect(vm.sets[0].weight == "62.5")
    }

    @Test("Template defaults clear a prior history recommendation when replacing the plan")
    func templateClearsHistoryRecommendation() {
        let exercise = makeExercise()
        let vm = WorkoutSessionViewModel(exercise: exercise, defaultSetCount: 1)
        let previous = ExerciseRecord(
            date: Date(), exerciseType: exercise.name,
            exerciseDefinitionID: exercise.id, plannedSetCount: 1
        )
        previous.sets = [WorkoutSet(
            setNumber: 1, weight: 60, reps: 10, isCompleted: true,
            rpe: 7, plannedReps: 10, rpeSourceRaw: "user"
        )]
        vm.loadPreviousSets(from: [previous])
        #expect(vm.pendingWeightRecommendation?.reason == .readyToProgress)

        let entry = TemplateEntry(
            exerciseDefinitionID: exercise.id, exerciseName: exercise.localizedName,
            defaultSets: 1, defaultReps: 8, defaultWeightKg: 80,
            restDuration: 120, equipment: exercise.equipment.rawValue
        )
        vm.applyTemplateDefaults(entry)

        #expect(vm.sets[0].weight == "80")
        #expect(vm.sets[0].plannedReps == 8)
        #expect(vm.pendingWeightRecommendation == nil)
        #expect(vm.recommendationSetIndex == nil)
        #expect(!vm.applyWeightRecommendation())
        #expect(vm.sets[0].weight == "80")
    }

    @Test("Direct draft restore marker protects manually restored sets")
    func directDraftRestoreMarker() {
        let exercise = makeExercise()
        let vm = WorkoutSessionViewModel(exercise: exercise, defaultSetCount: 1)
        vm.sets[0].weight = "45"
        vm.sets[0].reps = "6"
        vm.sets[0].plannedReps = 8
        vm.markDraftRestored()

        let previous = ExerciseRecord(
            date: Date(), exerciseType: exercise.name,
            exerciseDefinitionID: exercise.id, plannedSetCount: 1
        )
        previous.sets = [WorkoutSet(
            setNumber: 1, weight: 60, reps: 10, isCompleted: true,
            rpe: 7, plannedReps: 10, rpeSourceRaw: "user"
        )]
        vm.loadPreviousSets(from: [previous])
        vm.applyTemplateDefaults(TemplateEntry(
            exerciseDefinitionID: exercise.id, exerciseName: exercise.localizedName,
            defaultSets: 1, defaultReps: 12, defaultWeightKg: 80,
            restDuration: 120, equipment: exercise.equipment.rawValue
        ))
        #expect(vm.sets[0].weight == "45")
        #expect(vm.sets[0].reps == "6")
        #expect(vm.sets[0].plannedReps == 8)
        #expect(vm.pendingWeightRecommendation == nil)
    }

    @Test("Partial and legacy workouts do not offer an intersession increase")
    func incompleteOrUnknownPreviousWorkout() {
        let vm = WorkoutSessionViewModel(exercise: makeExercise(), defaultSetCount: 1)
        let record = ExerciseRecord(
            date: Date(), exerciseType: "Bench Press",
            exerciseDefinitionID: "test-bench-press", plannedSetCount: 2
        )
        record.sets = [WorkoutSet(
            setNumber: 1, weight: 60, reps: 10, isCompleted: true,
            rpe: 7, plannedReps: 10, rpeSourceRaw: "user"
        )]
        vm.loadPreviousSets(from: [record])
        #expect(vm.pendingWeightRecommendation?.reason == .insufficientData)
        #expect(vm.sets[0].weight == "60")
        record.plannedSetCount = 1
        record.sets?[0].rpeSourceRaw = nil
        vm.loadPreviousSets(from: [record])
        #expect(vm.pendingWeightRecommendation?.reason == .insufficientData)
        #expect(vm.sets[0].weight == "60")
    }

    @Test("Pound recommendation converts kilograms only when explicitly applied")
    func poundRecommendation() throws {
        let vm = WorkoutSessionViewModel(exercise: makeExercise(), defaultSetCount: 2)
        vm.convertWeightUnit(from: .kg, to: .lb)
        vm.sets[0].weight = "132.2774"
        vm.sets[0].reps = "7"
        vm.sets[0].isCompleted = true
        vm.sets[1].weight = "130"
        vm.prepareNextSetRecommendation(afterCompletingSetAt: 0, weightUnit: .lb)
        #expect(vm.sets[1].weight == "130")
        let targetKg = try #require(vm.pendingWeightRecommendation?.weight)
        #expect(abs(targetKg - 55) < 0.01)
        #expect(vm.applyWeightRecommendation(weightUnit: .lb))
        let appliedLb = try #require(Double(vm.sets[1].weight))
        #expect(abs(WeightUnit.lb.toKg(appliedLb) - 55) < 0.05)
    }

    @Test("createValidatedRecord returns nil with no completed sets")
    func noCompletedSets() {
        let exercise = makeExercise()
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].weight = "60"
        vm.sets[0].reps = "10"
        // Not completed

        let record = vm.createValidatedRecord()
        #expect(record == nil)
        #expect(vm.validationError != nil)
    }

    @Test("createValidatedRecord succeeds with valid completed set")
    func validRecord() {
        let exercise = makeExercise()
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].weight = "60"
        vm.sets[0].reps = "10"
        vm.sets[0].isCompleted = true

        let record = vm.createValidatedRecord()
        #expect(record != nil)
        #expect(record?.exerciseType == "Bench Press")
        #expect(record?.exerciseDefinitionID == "test-bench-press")
        #expect(record?.completedSets.count == 1)
    }

    @Test("createValidatedRecord rejects reps > 1000")
    func repsOverLimit() {
        let exercise = makeExercise()
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].reps = "1500"
        vm.sets[0].isCompleted = true

        let record = vm.createValidatedRecord()
        #expect(record == nil)
        #expect(vm.validationError != nil)
    }

    @Test("createValidatedRecord rejects weight > 500")
    func weightOverLimit() {
        let exercise = makeExercise()
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].weight = "600"
        vm.sets[0].reps = "10"
        vm.sets[0].isCompleted = true

        let record = vm.createValidatedRecord()
        #expect(record == nil)
        #expect(vm.validationError != nil)
    }

    @Test("isSaving prevents duplicate record creation")
    func isSavingGuard() {
        let exercise = makeExercise()
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].weight = "60"
        vm.sets[0].reps = "10"
        vm.sets[0].isCompleted = true
        vm.isSaving = true

        let record = vm.createValidatedRecord()
        #expect(record == nil)
    }

    @Test("Calorie estimation uses injected service")
    func calorieEstimation() {
        struct MockCalorieService: CalorieEstimating {
            func estimate(metValue: Double, bodyWeightKg: Double, durationSeconds: TimeInterval, restSeconds: TimeInterval) -> Double? {
                return 250.0
            }
        }

        let exercise = makeExercise()
        let vm = WorkoutSessionViewModel(exercise: exercise, calorieService: MockCalorieService())
        vm.sets[0].weight = "60"
        vm.sets[0].reps = "10"
        vm.sets[0].isCompleted = true

        let record = vm.createValidatedRecord()
        #expect(record != nil)
        #expect(record?.estimatedCalories == 250.0)
    }

    @Test("Stair level persists as intensity and calories use entered time with baseline MET")
    func stairLevelPreservesIntensityAndUsesEnteredTime() {
        final class LockedDoubleBox: @unchecked Sendable {
            private let lock = NSLock()
            private var storage: Double = 0

            func set(_ value: Double) {
                lock.withLock {
                    storage = value
                }
            }

            func get() -> Double {
                lock.withLock { storage }
            }
        }

        struct CapturingCalorieService: CalorieEstimating {
            let onEstimate: @Sendable (Double) -> Void

            func estimate(metValue: Double, bodyWeightKg: Double, durationSeconds: TimeInterval, restSeconds: TimeInterval) -> Double? {
                onEstimate(metValue)
                return 111
            }
        }

        let capturedMET = LockedDoubleBox()
        let exercise = ExerciseDefinition(
            id: "stair-climber",
            name: "Stair Climber",
            localizedName: "천국의 계단",
            category: .cardio,
            inputType: .durationDistance,
            primaryMuscles: [.quadriceps],
            secondaryMuscles: [.glutes],
            equipment: .machine,
            metValue: 9.0,
            cardioSecondaryUnit: .floors
        )

        let vm = WorkoutSessionViewModel(
            exercise: exercise,
            calorieService: CapturingCalorieService { met in
                capturedMET.set(met)
            }
        )

        vm.sets[0].duration = "20"
        vm.sets[0].reps = "60"
        vm.sets[0].level = "8"
        vm.sets[0].isCompleted = true

        let record = vm.createValidatedRecord()
        #expect(record != nil)
        #expect(record?.completedSets.first?.intensity == 8)
        #expect(record?.duration == 1200)
        #expect(capturedMET.get() == 9.0)
        let actualEstimator = WorkoutSessionViewModel(exercise: exercise)
        actualEstimator.bodyWeightKg = 70
        actualEstimator.sets = vm.sets
        #expect(abs((actualEstimator.estimatedCalories ?? 0) - 186.6667) < 0.001)
    }

    @Test("Active calories use actual skipped timer time alongside the planned rest")
    func measuredRestInRecord() throws {
        let vm = WorkoutSessionViewModel(exercise: makeExercise(), defaultSetCount: 2)
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        vm.sessionStartTime = start
        vm.bodyWeightKg = 70
        for index in 0..<2 {
            vm.sets[index].reps = "10"
            vm.sets[index].isCompleted = true
        }
        vm.sets[0].restDuration = 90
        vm.recordActualRest(after: vm.sets[0].id, seconds: 15)
        let record = try #require(vm.createValidatedRecord(at: start.addingTimeInterval(60)))
        let expected = (vm.exercise.metValue - 1) * 70 * 45 / 3600
        #expect(record.duration == 60)
        #expect(abs((record.estimatedCalories ?? 0) - expected) < 0.0001)
        #expect(record.completedSets.first?.restDuration == 90)
    }

    @Test("A live template caps typed work time at the actual workout window")
    func liveTimedExerciseDoesNotBackdate() throws {
        let exercise = makeExercise(inputType: .durationIntensity)
        let vm = WorkoutSessionViewModel(exercise: exercise)
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        let end = start.addingTimeInterval(10)
        vm.sessionStartTime = start
        vm.bodyWeightKg = 70
        vm.sets[0].duration = "600"
        vm.sets[0].isCompleted = true
        let record = try #require(vm.createValidatedRecord(at: end, usesLiveDuration: true))
        #expect(record.date == start)
        #expect(record.duration == 10)
        #expect(record.completedSets.first?.duration == 600)
        #expect(abs((record.estimatedCalories ?? 0) - (exercise.metValue - 1) * 70 * 10 / 3600) < 0.0001)
    }

    @Test("Exercise input type is passed through")
    func inputType() {
        let exercise = makeExercise(inputType: .setsReps)
        let vm = WorkoutSessionViewModel(exercise: exercise)

        #expect(vm.exercise.inputType == .setsReps)
    }

    @Test("Memo is included in record")
    func memoIncluded() {
        let exercise = makeExercise()
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].weight = "60"
        vm.sets[0].reps = "10"
        vm.sets[0].isCompleted = true
        vm.memo = "Good session"

        let record = vm.createValidatedRecord()
        #expect(record?.memo == "Good session")
    }

    @Test("createValidatedRecord rejects duration > 500 for durationDistance")
    func durationOverLimit() {
        let exercise = makeExercise(inputType: .durationDistance)
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].duration = "600"
        vm.sets[0].isCompleted = true

        let record = vm.createValidatedRecord()
        #expect(record == nil)
        #expect(vm.validationError != nil)
    }

    @Test("createValidatedRecord rejects distance > 500 for durationDistance")
    func distanceOverLimit() {
        let exercise = makeExercise(inputType: .durationDistance)
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].duration = "30"
        vm.sets[0].distance = "600"
        vm.sets[0].isCompleted = true

        let record = vm.createValidatedRecord()
        #expect(record == nil)
        #expect(vm.validationError != nil)
    }

    @Test("createValidatedRecord succeeds with valid durationDistance set")
    func validDurationDistance() {
        let exercise = makeExercise(inputType: .durationDistance)
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].duration = "30"
        vm.sets[0].distance = "5.0"
        vm.sets[0].isCompleted = true

        let record = vm.createValidatedRecord()
        #expect(record != nil)
        // Duration stored in seconds: 30 min * 60 = 1800
        let setDuration = record?.completedSets.first?.duration
        #expect(setDuration == 1800.0)
    }

    @Test("createValidatedRecord validates duration for durationIntensity")
    func durationIntensityValidation() {
        let exercise = makeExercise(inputType: .durationIntensity)
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].duration = "0"
        vm.sets[0].isCompleted = true

        let record = vm.createValidatedRecord()
        #expect(record == nil)
        #expect(vm.validationError != nil)
    }

    @Test("createValidatedRecord stores roundsBased without per-set intensity")
    func roundsBasedSetStoresNoIntensity() {
        let exercise = makeExercise(inputType: .roundsBased)
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].reps = "8"
        vm.sets[0].duration = "45"
        vm.sets[0].isCompleted = true

        let record = vm.createValidatedRecord()
        #expect(record != nil)
        #expect(record?.completedSets.first?.intensity == nil)
    }

    @Test("createValidatedRecord validates roundsBased input")
    func roundsBasedValidation() {
        let exercise = makeExercise(inputType: .roundsBased)
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].reps = "0"
        vm.sets[0].isCompleted = true

        let record = vm.createValidatedRecord()
        #expect(record == nil)
        #expect(vm.validationError != nil)
    }

    @Test("validateSetForCompletion rejects zero reps for reps-based input")
    func validateSetForCompletionRejectsZeroReps() {
        let exercise = makeExercise(inputType: .setsRepsWeight)
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].reps = "0"

        let valid = vm.validateSetForCompletion(at: 0)
        #expect(!valid)
        #expect(vm.validationError != nil)
    }

    @Test("validateSetForCompletion accepts valid reps for reps-based input")
    func validateSetForCompletionAcceptsPositiveReps() {
        let exercise = makeExercise(inputType: .setsRepsWeight)
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].reps = "10"

        let valid = vm.validateSetForCompletion(at: 0)
        #expect(valid)
        #expect(vm.validationError == nil)
    }

    // MARK: - Cardio Secondary Unit Tests

    @Test("durationDistance with meters unit converts to km in WorkoutSet")
    func metersConvertedToKm() {
        let exercise = makeExercise(inputType: .durationDistance, cardioSecondaryUnit: .meters)
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].duration = "30"
        vm.sets[0].distance = "1500"  // 1500 meters
        vm.sets[0].isCompleted = true

        let record = vm.createValidatedRecord()
        #expect(record != nil)
        let setDistance = record?.completedSets.first?.distance
        #expect(setDistance == 1.5)  // 1500m = 1.5km
    }

    @Test("durationDistance with km unit stores distance as-is")
    func kmStoredDirectly() {
        let exercise = makeExercise(inputType: .durationDistance, cardioSecondaryUnit: .km)
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].duration = "30"
        vm.sets[0].distance = "5.0"
        vm.sets[0].isCompleted = true

        let record = vm.createValidatedRecord()
        #expect(record != nil)
        #expect(record?.completedSets.first?.distance == 5.0)
    }

    @Test("durationDistance with floors unit stores in reps field")
    func floorsStoredInReps() {
        let exercise = makeExercise(inputType: .durationDistance, cardioSecondaryUnit: .floors)
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].duration = "20"
        vm.sets[0].reps = "50"  // 50 floors
        vm.sets[0].isCompleted = true

        let record = vm.createValidatedRecord()
        #expect(record != nil)
        #expect(record?.completedSets.first?.reps == 50)
        #expect(record?.completedSets.first?.distance == nil)
    }

    @Test("durationDistance with count unit stores in reps field")
    func countStoredInReps() {
        let exercise = makeExercise(inputType: .durationDistance, cardioSecondaryUnit: .count)
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].duration = "10"
        vm.sets[0].reps = "500"  // 500 jumps
        vm.sets[0].isCompleted = true

        let record = vm.createValidatedRecord()
        #expect(record != nil)
        #expect(record?.completedSets.first?.reps == 500)
        #expect(record?.completedSets.first?.distance == nil)
    }

    @Test("durationDistance with timeOnly unit stores only duration")
    func timeOnlyUnitDurationOnly() {
        let exercise = makeExercise(inputType: .durationDistance, cardioSecondaryUnit: .timeOnly)
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].duration = "45"
        vm.sets[0].isCompleted = true

        let record = vm.createValidatedRecord()
        #expect(record != nil)
        #expect(record?.completedSets.first?.duration == 2700.0)  // 45 * 60
        #expect(record?.completedSets.first?.distance == nil)
        #expect(record?.completedSets.first?.reps == nil)
    }

    @Test("durationDistance with meters rejects values over 50000")
    func metersOverLimit() {
        let exercise = makeExercise(inputType: .durationDistance, cardioSecondaryUnit: .meters)
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].duration = "30"
        vm.sets[0].distance = "60000"  // Over 50000m limit
        vm.sets[0].isCompleted = true

        let record = vm.createValidatedRecord()
        #expect(record == nil)
        #expect(vm.validationError != nil)
    }

    @Test("durationDistance with floors rejects values over 500")
    func floorsOverLimit() {
        let exercise = makeExercise(inputType: .durationDistance, cardioSecondaryUnit: .floors)
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].duration = "30"
        vm.sets[0].reps = "600"  // Over 500 floors limit
        vm.sets[0].isCompleted = true

        let record = vm.createValidatedRecord()
        #expect(record == nil)
        #expect(vm.validationError != nil)
    }

    @Test("durationDistance nil cardioSecondaryUnit defaults to km behavior")
    func nilUnitDefaultsToKm() {
        let exercise = makeExercise(inputType: .durationDistance, cardioSecondaryUnit: nil)
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].duration = "30"
        vm.sets[0].distance = "5.0"
        vm.sets[0].isCompleted = true

        let record = vm.createValidatedRecord()
        #expect(record != nil)
        #expect(record?.completedSets.first?.distance == 5.0)
    }

    // MARK: - Rest Duration Prefill Tests

    @Test("resolveRestDuration returns previous session rest when available")
    func resolveRestFromPreviousSession() {
        let exercise = makeExercise()
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.previousSets = [
            PreviousSetInfo(weight: 60, reps: 10, duration: nil, distance: nil, restDuration: 90)
        ]

        let resolved = vm.resolveRestDuration(forSetAt: 0)
        #expect(resolved == 90)
    }

    @Test("resolveRestDuration falls back to template when no previous rest")
    func resolveRestFromTemplate() {
        let exercise = makeExercise()
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.templateRestDuration = 120
        vm.previousSets = [
            PreviousSetInfo(weight: 60, reps: 10, duration: nil, distance: nil, restDuration: nil)
        ]

        let resolved = vm.resolveRestDuration(forSetAt: 0)
        #expect(resolved == 120)
    }

    @Test("resolveRestDuration falls back to global default when no previous or template")
    func resolveRestFromGlobalDefault() {
        let exercise = makeExercise()
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.previousSets = [
            PreviousSetInfo(weight: 60, reps: 10, duration: nil, distance: nil, restDuration: nil)
        ]

        let resolved = vm.resolveRestDuration(forSetAt: 0)
        #expect(resolved == WorkoutDefaults.restSeconds)
    }

    @Test("resolveRestDuration previous rest takes priority over template")
    func resolveRestPreviousOverTemplate() {
        let exercise = makeExercise()
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.templateRestDuration = 120
        vm.previousSets = [
            PreviousSetInfo(weight: 60, reps: 10, duration: nil, distance: nil, restDuration: 45)
        ]

        let resolved = vm.resolveRestDuration(forSetAt: 0)
        #expect(resolved == 45)
    }

    @Test("createValidatedRecord stores restDuration from editable set")
    func restDurationStoredInRecord() {
        let exercise = makeExercise()
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].weight = "60"
        vm.sets[0].reps = "10"
        vm.sets[0].isCompleted = true
        vm.sets[0].restDuration = 90

        let record = vm.createValidatedRecord()
        #expect(record != nil)
        #expect(record?.completedSets.first?.restDuration == 90)
    }

    @Test("createValidatedRecord preserves nil restDuration")
    func nilRestDurationPreserved() {
        let exercise = makeExercise()
        let vm = WorkoutSessionViewModel(exercise: exercise)
        vm.sets[0].weight = "60"
        vm.sets[0].reps = "10"
        vm.sets[0].isCompleted = true
        // restDuration not set (nil)

        let record = vm.createValidatedRecord()
        #expect(record != nil)
        #expect(record?.completedSets.first?.restDuration == nil)
    }
    @Test("Editing a completed set persists the latest weight, reps, and RPE")
    func completedSetEditsAreSaved() throws {
        let vm = WorkoutSessionViewModel(exercise: makeExercise(), defaultSetCount: 1)
        vm.sets[0].weight = "50"
        vm.sets[0].reps = "8"
        vm.sets[0].isCompleted = true
        #expect(vm.completedSetCount == 1)
        vm.sets[0].weight = "55"
        vm.sets[0].reps = "10"
        vm.sets[0].rpe = 8
        let record = try #require(vm.createValidatedRecord())
        #expect(record.completedSets.first?.weight == 55)
        #expect(record.completedSets.first?.reps == 10)
        #expect(record.completedSets.first?.rpe == 8)
    }

    @Test("Bodyweight sets accept optional load and reject invalid load", arguments: ["", "0", "12.5", "-1", "501", "nan"])
    func optionalBodyweightLoad(weight: String) throws {
        let vm = WorkoutSessionViewModel(exercise: makeExercise(inputType: .setsReps), defaultSetCount: 1)
        vm.sets[0].weight = weight
        vm.sets[0].isCompleted = true
        let valid = ["", "0", "12.5"].contains(weight)
        #expect(vm.validateSetForCompletion(at: 0) == valid)
        let record = vm.createValidatedRecord()
        #expect((record != nil) == valid)
        if valid {
            #expect(record?.completedSets.first?.weight == (weight == "0" ? nil : Double(weight)))
        }
    }

    @Test("Unsupported hidden weight is never saved")
    func cardioDropsHiddenWeight() throws {
        let vm = WorkoutSessionViewModel(exercise: makeExercise(inputType: .durationDistance), defaultSetCount: 1)
        vm.sets[0].weight = "100"
        vm.sets[0].duration = "10"
        vm.sets[0].isCompleted = true
        let record = try #require(vm.createValidatedRecord())
        #expect(record.completedSets.first?.weight == nil)
    }

    @Test("Changing weight units preserves all entered physical weights")
    func weightUnitConversion() throws {
        let vm = WorkoutSessionViewModel(exercise: makeExercise(), defaultSetCount: 3)
        vm.sets[0].weight = "100"
        vm.sets[0].isCompleted = true
        vm.sets[1].weight = "12.5"
        vm.convertWeightUnit(from: .kg, to: .lb)
        #expect(abs(WeightUnit.lb.toKg(try #require(Double(vm.sets[0].weight))) - 100) < 0.001)
        #expect(abs(WeightUnit.lb.toKg(try #require(Double(vm.sets[1].weight))) - 12.5) < 0.001)
        #expect(vm.sets[2].weight.isEmpty)
        let record = try #require(vm.createValidatedRecord(weightUnit: .lb))
        #expect(abs(try #require(record.completedSets.first?.weight) - 100) < 0.001)
    }

    @Test("Large pound prefills remain valid editable numbers")
    func poundPrefillDoesNotContainGrouping() {
        let vm = WorkoutSessionViewModel(exercise: makeExercise(), defaultSetCount: 1)
        vm.previousSets = [PreviousSetInfo(weight: 500, reps: 10, duration: nil, distance: nil, restDuration: nil)]
        vm.fillSetFromPrevious(at: 0, weightUnit: .lb)
        #expect(!vm.sets[0].weight.contains(","))
        #expect(Double(vm.sets[0].weight) != nil)
        #expect(vm.validateSetForCompletion(at: 0, weightUnit: .lb))
    }

    @Test("Timed sets preserve seconds through previous-session fill and save", arguments: [ExerciseInputType.durationIntensity, .roundsBased])
    func timedSetSecondsRoundtrip(inputType: ExerciseInputType) throws {
        let vm = WorkoutSessionViewModel(exercise: makeExercise(inputType: inputType), defaultSetCount: 1)
        vm.previousSets = [PreviousSetInfo(weight: nil, reps: 3, duration: 90, distance: nil, restDuration: nil)]
        vm.fillSetFromPrevious(at: 0)
        #expect(vm.sets[0].duration == "90")
        vm.sets[0].isCompleted = true
        let record = try #require(vm.createValidatedRecord())
        #expect(record.completedSets.first?.duration == 90)
    }

    @Test("Previous bodyweight sets clear an existing added load")
    func bodyweightHistoryClearsLoad() {
        let vm = WorkoutSessionViewModel(exercise: makeExercise(inputType: .setsReps), defaultSetCount: 1)
        vm.sets[0].weight = "20"
        vm.previousSets = [PreviousSetInfo(weight: nil, reps: 10, duration: nil, distance: nil, restDuration: nil)]
        vm.fillSetFromPrevious(at: 0)
        #expect(vm.sets[0].weight.isEmpty)
    }

    @Test("Unweighted and unsupported inputs never suggest adding more weight", arguments: [ExerciseInputType.setsReps, .roundsBased])
    func noUnweightedLevelUp(inputType: ExerciseInputType) {
        let vm = WorkoutSessionViewModel(exercise: makeExercise(inputType: inputType), defaultSetCount: 1)
        vm.sets[0].reps = "10"
        vm.sets[0].isCompleted = true
        #expect(!vm.shouldSuggestLevelUp)
        if inputType == .roundsBased {
            vm.sets[0].weight = "50"
            #expect(!vm.shouldSuggestLevelUp)
        }
    }

    @Test("Timed completion rejects invalid seconds", arguments: [ExerciseInputType.durationIntensity, .roundsBased])
    func invalidTimedCompletion(inputType: ExerciseInputType) {
        let vm = WorkoutSessionViewModel(exercise: makeExercise(inputType: inputType), defaultSetCount: 1)
        vm.sets[0].reps = "3"
        vm.sets[0].duration = "0"
        #expect(!vm.validateSetForCompletion(at: 0))
        vm.sets[0].duration = "90"
        #expect(vm.validateSetForCompletion(at: 0))
    }

}
