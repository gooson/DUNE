import Foundation
import Testing
@testable import DUNE

@Suite("WatchExerciseLibraryPayloadBuilder")
struct WatchExerciseLibraryPayloadBuilderTests {
    @Test("Watch library preserves English names and machine aliases after encoding")
    func machineSnapshot() throws {
        let library = ExerciseLibraryService.shared
        let definitions = library.allExercises()
        let payload = WatchExerciseLibraryPayloadBuilder.makePayload(
            definitions: definitions, defaultRecords: [], exerciseRecords: [], library: library
        )
        let decoded = try JSONDecoder().decode([WatchExerciseInfo].self, from: JSONEncoder().encode(payload))
        #expect(decoded.count == definitions.count)
        #expect(decoded.map(\.id) == definitions.map(\.id))
        // Watch receives only the canonical rows. Names from hidden variants must survive, too.
        let url = try #require(Bundle.main.url(forResource: "exercises", withExtension: "json"))
        let bundled = try JSONDecoder().decode([ExerciseDefinition].self, from: Data(contentsOf: url))
        for exercise in bundled {
            let representative = try #require(library.representativeExercise(byID: exercise.id))
            let item = try #require(decoded.first { $0.id == representative.id })
            let names = Set([item.name] + (item.aliases ?? []))
            #expect(names.contains(exercise.localizedName))
            #expect(names.contains(exercise.name))
            #expect(names.isSuperset(of: exercise.aliases ?? []))
        }
    }

    @Test("Large exercise snapshot file preserves notes and has an owned cleanup path")
    func largeSnapshotFileRoundTrip() throws {
        let exercises = (0..<100).map { index in WatchExerciseInfo(
            id: "exercise-\(index)", name: "Exercise \(index)", inputType: "setsRepsWeight",
            defaultSets: 3, defaultReps: 8, defaultWeightKg: 60,
            equipment: "barbell", cardioSecondaryUnit: nil,
            exerciseNote: String(repeating: "Brace and pause. ", count: 27)
        ) }
        let data = try JSONEncoder().encode(exercises)
        #expect(data.count > 40_000)
        let digest = WatchExerciseLibraryTransferFile.digest(data)
        let file = try WatchExerciseLibraryTransferFile.prepare(data, digest: digest)
        defer { WatchExerciseLibraryTransferFile.cleanup(file) }
        let delivered = try Data(contentsOf: file)
        #expect(WatchExerciseLibraryTransferFile.digest(delivered) == digest)
        #expect(try JSONDecoder().decode([WatchExerciseInfo].self, from: delivered).first?.exerciseNote == exercises.first?.exerciseNote)

        let compatible = try JSONEncoder().encode(exercises.map(\.withoutExerciseNote))
        #expect(compatible.count < 40_000)
        #expect(try JSONDecoder().decode([WatchExerciseInfo].self, from: compatible).first?.exerciseNote == nil)
    }

    @Test("Watch cache restores only the matching bounded snapshot after relaunch")
    func protectedSnapshotCache() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "watch-library-cache-test-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let data = Data("[{\"id\":\"squat\",\"exerciseNote\":\"Brace\"}]".utf8)
        let digest = WatchExerciseLibraryTransferFile.digest(data)
        try WatchExerciseLibraryTransferCache.save(data, digest: digest, in: directory)
        #expect(WatchExerciseLibraryTransferCache.load(digest: digest, from: directory) == data)
        #expect(WatchExerciseLibraryTransferCache.load(digest: String(repeating: "0", count: 64), from: directory) == nil)

        let oversized = Data(repeating: 65, count: WatchExerciseLibraryTransferCache.maximumBytes + 1)
        try WatchExerciseLibraryTransferCache.save(
            oversized, digest: WatchExerciseLibraryTransferFile.digest(oversized), in: directory
        )
        #expect(WatchExerciseLibraryTransferCache.load(digest: digest, from: directory) == data)

        try Data("tampered".utf8).write(to: directory.appending(path: "dune-exercise-library-cache.json"))
        #expect(WatchExerciseLibraryTransferCache.load(digest: digest, from: directory) == nil)
    }

    @Test("Newest exercise note is sent to Watch and an empty newest note clears older text")
    func exerciseNoteUsesNewestRecord() throws {
        let squat = definition(id: "barbell-squat", name: "Squat")
        let library = MockLibrary(definitions: [squat])
        let older = ExerciseNoteRecord(exerciseDefinitionID: squat.id, text: "Keep knees aligned")
        older.updatedAt = Date(timeIntervalSince1970: 100)
        let newest = ExerciseNoteRecord(exerciseDefinitionID: squat.id, text: "Pause at the bottom")
        newest.updatedAt = Date(timeIntervalSince1970: 200)

        let payload = WatchExerciseLibraryPayloadBuilder.makePayload(
            definitions: [squat], defaultRecords: [], exerciseRecords: [],
            noteRecords: [newest, older], library: library
        )
        #expect(payload.first?.exerciseNote == "Pause at the bottom")

        newest.text = ""
        let cleared = WatchExerciseLibraryPayloadBuilder.makePayload(
            definitions: [squat], defaultRecords: [], exerciseRecords: [],
            noteRecords: [older, newest], library: library
        )
        #expect(cleared.first?.exerciseNote == nil)

        newest.text = "New direction"
        newest.updatedAt = older.updatedAt
        older.id = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        newest.id = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
        let tied = WatchExerciseLibraryPayloadBuilder.makePayload(
            definitions: [squat], defaultRecords: [], exerciseRecords: [],
            noteRecords: [newest, older], library: library
        )
        #expect(tied.first?.exerciseNote == "New direction")
    }

    @Test("Defaults-only refresh preserves a cached exercise note")
    func defaultsOnlyRefreshPreservesExerciseNote() throws {
        let squat = definition(id: "barbell-squat", name: "Squat")
        let library = MockLibrary(definitions: [squat])
        let original = WatchExerciseInfo(
            id: squat.id, name: squat.localizedName, inputType: squat.inputType.rawValue,
            defaultSets: 3, defaultReps: 8, defaultWeightKg: 60,
            equipment: squat.equipment.rawValue, cardioSecondaryUnit: nil,
            exerciseNote: "Keep knees aligned"
        )
        let refreshed = WatchExerciseLibraryPayloadBuilder.makePayload(
            definitions: [squat], defaultRecords: [], retaining: [original], library: library
        )
        #expect(refreshed.first?.exerciseNote == original.exerciseNote)
    }

    private struct MockLibrary: ExerciseLibraryQuerying {
        let definitions: [ExerciseDefinition]

        func allExercises() -> [ExerciseDefinition] { definitions }

        func exercise(byID id: String) -> ExerciseDefinition? {
            definitions.first { $0.id == id }
        }

        func search(query: String) -> [ExerciseDefinition] { [] }

        func exercises(forMuscle muscle: MuscleGroup) -> [ExerciseDefinition] { [] }

        func exercises(forCategory category: ExerciseCategory) -> [ExerciseDefinition] { [] }

        func exercises(forEquipment equipment: Equipment) -> [ExerciseDefinition] { [] }
    }

    private func definition(
        id: String,
        name: String,
        category: ExerciseCategory = .strength,
        inputType: ExerciseInputType = .setsRepsWeight,
        equipment: Equipment = .barbell,
        primaryMuscles: [MuscleGroup] = [],
        cardioSecondaryUnit: CardioSecondaryUnit? = nil
    ) -> ExerciseDefinition {
        ExerciseDefinition(
            id: id,
            name: name,
            localizedName: name,
            category: category,
            inputType: inputType,
            primaryMuscles: primaryMuscles,
            secondaryMuscles: [],
            equipment: equipment,
            metValue: 5.0,
            cardioSecondaryUnit: cardioSecondaryUnit
        )
    }

    @Test("payload mirrors persisted recent history and defaults across canonical variants")
    func payloadMirrorsPersistedHistory() throws {
        let bench = definition(id: "bench-press", name: "Bench Press")
        let tempoBench = definition(id: "tempo-bench-press", name: "Tempo Bench Press")
        let running = definition(
            id: "running",
            name: "Running",
            category: .cardio,
            inputType: .durationDistance,
            equipment: .bodyweight,
            cardioSecondaryUnit: .km
        )
        let library = MockLibrary(definitions: [bench, tempoBench, running])

        let defaultUpdatedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let mostRecentWorkout = defaultUpdatedAt.addingTimeInterval(1_800)
        let defaultRecords = [
            ExerciseDefaultRecord(
                exerciseDefinitionID: "tempo-bench-press",
                defaultWeight: 92.5,
                defaultReps: 5,
                isManualOverride: true,
                isPreferred: true,
                lastUsedDate: defaultUpdatedAt
            )
        ]
        let benchRecord = ExerciseRecord(
            date: defaultUpdatedAt.addingTimeInterval(300),
            exerciseType: "Bench Press",
            duration: 600,
            exerciseDefinitionID: "bench-press"
        )
        benchRecord.sets = [
            WorkoutSet(setNumber: 1, weight: 80, reps: 10, isCompleted: true),
            WorkoutSet(setNumber: 2, weight: 82.5, reps: 8, isCompleted: true),
        ]
        let tempoRecord = ExerciseRecord(
            date: mostRecentWorkout,
            exerciseType: "Tempo Bench Press",
            duration: 720,
            exerciseDefinitionID: "tempo-bench-press"
        )
        tempoRecord.sets = [
            WorkoutSet(setNumber: 1, weight: 85, reps: 6, isCompleted: true),
            WorkoutSet(setNumber: 2, weight: 87.5, reps: 5, isCompleted: true),
            WorkoutSet(setNumber: 3, weight: 90, reps: 4, isCompleted: true),
        ]
        let exerciseRecords = [benchRecord, tempoRecord]

        let payload = WatchExerciseLibraryPayloadBuilder.makePayload(
            definitions: library.definitions,
            defaultRecords: defaultRecords,
            exerciseRecords: exerciseRecords,
            library: library
        )

        let benchPayload = try #require(payload.first { $0.id == "bench-press" })
        #expect(benchPayload.defaultReps == 5)
        #expect(benchPayload.defaultWeightKg == 92.5)
        #expect(benchPayload.isPreferred)
        #expect(benchPayload.lastUsedAt == mostRecentWorkout)
        #expect(benchPayload.usageCount == 2)
        #expect(benchPayload.procedureSets?.count == 2)
        #expect(benchPayload.procedureSets?.first?.weight == 80)
        #expect(benchPayload.procedureUpdatedAt == benchRecord.date)
        #expect(benchPayload.progressionIncrementKg == 2.5)

        let tempoPayload = try #require(payload.first { $0.id == "tempo-bench-press" })
        #expect(tempoPayload.defaultReps == 5)
        #expect(tempoPayload.defaultWeightKg == 92.5)
        #expect(tempoPayload.isPreferred)
        #expect(tempoPayload.lastUsedAt == mostRecentWorkout)
        #expect(tempoPayload.usageCount == 2)
        #expect(tempoPayload.procedureSets?.count == 3)
        #expect(tempoPayload.procedureSets?.first?.weight == 85)
        #expect(tempoPayload.procedureUpdatedAt == tempoRecord.date)
        #expect(tempoPayload.progressionIncrementKg == 2.5)

        let runningPayload = try #require(payload.first { $0.id == "running" })
        #expect(runningPayload.defaultReps == nil)
        #expect(runningPayload.defaultWeightKg == nil)
        #expect(!runningPayload.isPreferred)
        #expect(runningPayload.lastUsedAt == nil)
        #expect(runningPayload.usageCount == 0)
        #expect(runningPayload.procedureSets == nil)
        #expect(runningPayload.procedureUpdatedAt == nil)
        #expect(runningPayload.progressionIncrementKg == nil)
    }

    @Test("payload falls back to standard strength defaults when persisted defaults are absent")
    func payloadFallsBackToStandardStrengthDefaults() throws {
        let squat = definition(
            id: "barbell-squat",
            name: "Squat",
            primaryMuscles: [.quadriceps, .glutes]
        )
        let library = MockLibrary(definitions: [squat])

        let payload = WatchExerciseLibraryPayloadBuilder.makePayload(
            definitions: library.definitions,
            defaultRecords: [],
            exerciseRecords: [],
            library: library
        )

        let squatPayload = try #require(payload.first)
        #expect(squatPayload.defaultSets == WorkoutDefaults.setCount)
        #expect(squatPayload.defaultReps == WorkoutDefaults.defaultReps)
        #expect(squatPayload.defaultWeightKg == nil)
        #expect(squatPayload.lastUsedAt == nil)
        #expect(squatPayload.usageCount == 0)
        #expect(squatPayload.procedureSets == nil)
        #expect(squatPayload.progressionIncrementKg == 5.0)
    }

    @Test("defaults-only payload update preserves usage metadata from cached snapshot")
    func defaultsOnlyUpdatePreservesUsageMetadata() throws {
        let bench = definition(id: "bench-press", name: "Bench Press")
        let tempoBench = definition(id: "tempo-bench-press", name: "Tempo Bench Press")
        let library = MockLibrary(definitions: [bench, tempoBench])
        let lastUsedAt = Date(timeIntervalSince1970: 1_700_000_000)

        let existingPayload = [
            WatchExerciseInfo(
                id: "bench-press",
                name: "Bench Press",
                inputType: ExerciseInputType.setsRepsWeight.rawValue,
                defaultSets: WorkoutDefaults.setCount,
                defaultReps: WorkoutDefaults.defaultReps,
                defaultWeightKg: nil,
                isPreferred: false,
                lastUsedAt: lastUsedAt,
                usageCount: 4,
                equipment: Equipment.barbell.rawValue,
                cardioSecondaryUnit: nil,
                procedureSets: [
                    WatchProcedureSetSnapshot(setNumber: 1, weight: 70, reps: 10),
                    WatchProcedureSetSnapshot(setNumber: 2, weight: 72.5, reps: 8),
                ],
                procedureUpdatedAt: lastUsedAt,
                progressionIncrementKg: 2.5
            ),
            WatchExerciseInfo(
                id: "tempo-bench-press",
                name: "Tempo Bench Press",
                inputType: ExerciseInputType.setsRepsWeight.rawValue,
                defaultSets: WorkoutDefaults.setCount,
                defaultReps: WorkoutDefaults.defaultReps,
                defaultWeightKg: nil,
                isPreferred: false,
                lastUsedAt: lastUsedAt,
                usageCount: 4,
                equipment: Equipment.barbell.rawValue,
                cardioSecondaryUnit: nil,
                procedureSets: [
                    WatchProcedureSetSnapshot(setNumber: 1, weight: 75, reps: 6),
                    WatchProcedureSetSnapshot(setNumber: 2, weight: 77.5, reps: 5),
                ],
                procedureUpdatedAt: lastUsedAt,
                progressionIncrementKg: 2.5
            ),
        ]

        let defaultRecords = [
            ExerciseDefaultRecord(
                exerciseDefinitionID: "tempo-bench-press",
                defaultWeight: 95,
                defaultReps: 5,
                isManualOverride: true,
                isPreferred: true,
                lastUsedDate: lastUsedAt.addingTimeInterval(60)
            )
        ]

        let payload = WatchExerciseLibraryPayloadBuilder.makePayload(
            definitions: library.definitions,
            defaultRecords: defaultRecords,
            retaining: existingPayload,
            library: library
        )

        let benchPayload = try #require(payload.first { $0.id == "bench-press" })
        #expect(benchPayload.defaultReps == 5)
        #expect(benchPayload.defaultWeightKg == 95)
        #expect(benchPayload.isPreferred)
        #expect(benchPayload.lastUsedAt == lastUsedAt)
        #expect(benchPayload.usageCount == 4)
        #expect(benchPayload.procedureSets?.count == 2)
        #expect(benchPayload.procedureSets?.first?.weight == 70)
        #expect(benchPayload.procedureUpdatedAt == lastUsedAt)
        #expect(benchPayload.progressionIncrementKg == 2.5)

        let tempoPayload = try #require(payload.first { $0.id == "tempo-bench-press" })
        #expect(tempoPayload.defaultReps == 5)
        #expect(tempoPayload.defaultWeightKg == 95)
        #expect(tempoPayload.isPreferred)
        #expect(tempoPayload.lastUsedAt == lastUsedAt)
        #expect(tempoPayload.usageCount == 4)
        #expect(tempoPayload.procedureSets?.count == 2)
        #expect(tempoPayload.procedureSets?.first?.weight == 75)
        #expect(tempoPayload.procedureUpdatedAt == lastUsedAt)
        #expect(tempoPayload.progressionIncrementKg == 2.5)
    }
}
