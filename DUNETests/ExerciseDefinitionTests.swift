import Foundation
import Testing
@testable import DUNE

@Suite("ExerciseLibraryService")
struct ExerciseDefinitionTests {
    let library = ExerciseLibraryService()

    @Test("Bodyweight, external-load and hold exercises expose the appropriate fields")
    func recordingInputSemantics() {
        for id in ["crunch", "push-up", "pull-up", "stability-ball-crunch"] {
            #expect(library.exercise(byID: id)?.inputType == .setsReps)
        }
        for id in ["cable-crunch", "medicine-ball-russian-twist", "medicine-ball-slam"] {
            #expect(library.exercise(byID: id)?.inputType == .setsRepsWeight)
        }
        for id in ["plank", "pull-up-bar-isometric-hold", "dip-station-support-hold"] {
            #expect(library.exercise(byID: id)?.inputType == .durationIntensity)
        }
    }

    @Test("Library exposes consolidated base exercises")
    func loadsConsolidatedExercises() {
        let all = library.allExercises()
        #expect(all.count >= 100)
        #expect(all.count < 200)
        #expect(all.contains { $0.id == "running" })
        #expect(!all.contains { $0.id == "running-intervals" })
        #expect(!all.contains { $0.id == "running-endurance" })
        #expect(!all.contains { $0.id == "running-recovery" })
        #expect(all.contains { $0.id == "yoga" })
        #expect(!all.contains { $0.id == "yoga-recovery-flow" })
    }

    @Test("Each exercise has a non-empty name")
    func allHaveNames() {
        for exercise in library.allExercises() {
            #expect(!exercise.name.isEmpty, "Exercise \(exercise.id) has empty name")
        }
    }

    @Test("Each exercise has a non-empty localizedName")
    func allHaveLocalizedNames() {
        for exercise in library.allExercises() {
            #expect(!exercise.localizedName.isEmpty, "Exercise \(exercise.id) has empty localizedName")
        }
    }

    @Test("Each exercise has valid MET value (0.9...30.0)")
    func allHaveValidMET() {
        for exercise in library.allExercises() {
            #expect((0.9...30.0).contains(exercise.metValue), "Exercise \(exercise.name) has invalid MET: \(exercise.metValue)")
        }
    }

    @Test("Each exercise has at least one primary muscle")
    func allHavePrimaryMuscles() {
        for exercise in library.allExercises() {
            #expect(!exercise.primaryMuscles.isEmpty, "Exercise \(exercise.name) has no primary muscles")
        }
    }

    @Test("Exercise lookup by ID works")
    func lookupByID() {
        let all = library.allExercises()
        guard let first = all.first else {
            Issue.record("No exercises found")
            return
        }

        let found = library.exercise(byID: first.id)
        #expect(found != nil)
        #expect(found?.name == first.name)
    }

    @Test("Exercise lookup returns nil for unknown ID")
    func lookupUnknownID() {
        let found = library.exercise(byID: "nonexistent-id")
        #expect(found == nil)
    }

    @Test("Removed variant ID resolves to base exercise via fallback")
    func variantLookupResolvesToBase() {
        let found = library.exercise(byID: "running-recovery")
        #expect(found != nil, "Variant ID should resolve via fallback")
        #expect(found?.id == "running", "Variant should resolve to base exercise")
    }

    @Test("Representative lookup resolves variants to canonical visible exercise")
    func representativeLookupUsesCanonicalExercise() {
        let running = library.representativeExercise(byID: "running-recovery")
        #expect(running?.id == "running")

        let yoga = library.representativeExercise(byID: "yoga-recovery-flow")
        #expect(yoga?.id == "yoga")
    }

    @Test("Search normalizes separators, initials and word order across names and aliases")
    func searchNormalization() throws {
        let bench = try #require(library.exercise(byID: "barbell-bench-press"))
        for query in ["플랫벤치", "ㅍㄹㅂㅊ", "bench barbell", "barbell-bench", "  BaRbEll_Bench ", "바벨벤치프레스"] {
            #expect(library.search(query: query).contains { $0.id == bench.id })
            #expect(QuickStartSupport.matchesSearchQuery(query, in: bench))
        }
        #expect(library.search(query: " - ").isEmpty)
        #expect(library.search(query: "  ").count == library.allExercises().count)
        #expect(!QuickStartSupport.matchesSearchQuery("암 컬", in: bench))
    }

    @Test("Machine filters include specific stations without leaking unrelated equipment")
    func pickerEquipment() {
        #expect(Equipment.machine.pickerEquipment.isSuperset(of: [.machine, .legPressMachine, .pecDeckMachine]))
        #expect(Equipment.legPressMachine.pickerEquipment == [.legPressMachine])
        #expect(Equipment.cableMachine.pickerEquipment == [.cableMachine, .cable])
    }

    @Test("Search finds exercises by name")
    func searchByName() {
        let results = library.search(query: "bench")
        #expect(!results.isEmpty)
        for result in results {
            let nameContains = result.name.localizedCaseInsensitiveContains("bench")
            let localizedContains = result.localizedName.localizedCaseInsensitiveContains("bench")
            let aliasContains = (result.aliases ?? []).contains { $0.localizedCaseInsensitiveContains("bench") }
            #expect(nameContains || localizedContains || aliasContains)
        }
    }

    @Test("Search finds exercises by alias")
    func searchByAlias() {
        let results = library.search(query: "플랫 벤치")
        #expect(!results.isEmpty)
        #expect(results.contains { $0.id == "barbell-bench-press" })
    }

    @Test("Exercises with aliases have non-empty alias arrays")
    func aliasesAreValid() {
        let withAliases = library.allExercises().filter { $0.aliases != nil }
        #expect(!withAliases.isEmpty)
        for exercise in withAliases {
            #expect(!(exercise.aliases ?? []).isEmpty, "\(exercise.id) has empty aliases array")
        }
    }

    @Test("Search is case insensitive")
    func searchCaseInsensitive() {
        let upper = library.search(query: "SQUAT")
        let lower = library.search(query: "squat")
        #expect(upper.count == lower.count)
    }

    @Test("Search returns empty for no match")
    func searchNoMatch() {
        let results = library.search(query: "zzzznonexistent")
        #expect(results.isEmpty)
    }

    @Test("Search collapses interval and recovery variants to canonical results")
    func searchCollapsesVariants() {
        let intervalResults = library.search(query: "interval")
        #expect(intervalResults.contains { $0.id == "running" })
        #expect(intervalResults.contains { $0.id == "cycling" })
        #expect(!intervalResults.contains { $0.id == "running-intervals" })

        let recoveryResults = library.search(query: "회복")
        #expect(recoveryResults.contains { $0.id == "running" })
        #expect(recoveryResults.contains { $0.id == "yoga" })
        #expect(!recoveryResults.contains { $0.id == "running-recovery" })
        #expect(!recoveryResults.contains { $0.id == "yoga-recovery-flow" })
    }

    @Test("Filter by muscle group returns results")
    func filterByMuscle() {
        let chestExercises = library.exercises(forMuscle: .chest)
        #expect(!chestExercises.isEmpty)
        for exercise in chestExercises {
            let hasChest = exercise.primaryMuscles.contains(.chest)
                || exercise.secondaryMuscles.contains(.chest)
            #expect(hasChest, "\(exercise.name) doesn't target chest")
        }
    }

    @Test("Filter by category returns results")
    func filterByCategory() {
        let strengthExercises = library.exercises(forCategory: .strength)
        #expect(!strengthExercises.isEmpty)
        for exercise in strengthExercises {
            #expect(exercise.category == .strength)
        }
    }

    @Test("Filter by equipment returns results")
    func filterByEquipment() {
        let barbellExercises = library.exercises(forEquipment: .barbell)
        #expect(!barbellExercises.isEmpty)
        for exercise in barbellExercises {
            #expect(exercise.equipment == .barbell)
        }
    }

    @Test("New equipment types have exercises")
    func newEquipmentHasExercises() {
        let newTypes: [Equipment] = [.smithMachine, .ezBar, .trapBar, .trx]
        for equip in newTypes {
            let exercises = library.exercises(forEquipment: equip)
            #expect(!exercises.isEmpty, "No exercises for \(equip)")
        }
    }

    @Test("All exercise IDs are unique")
    func uniqueIDs() {
        let all = library.allExercises()
        let ids = all.map(\.id)
        let uniqueIDs = Set(ids)
        #expect(ids.count == uniqueIDs.count, "Duplicate IDs found")
    }
}
