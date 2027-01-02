import Foundation
import Testing
@testable import DUNEWatch

@Suite("WatchExerciseHelpers")
struct WatchExerciseHelpersTests {
    @Test("Session metadata follows the library instead of a stale weighted template")
    func resolvesStaleCrunchTemplate() {
        let old = entry(exerciseID: "crunch", name: "Crunch")
        let latest = exercise(id: "crunch", inputType: "setsReps", equipment: "bodyweight")
        let result = resolvedWatchEntry(old, exercise: latest)
        #expect(result.id == old.id)
        #expect(result.inputTypeRaw == "setsReps")
        #expect(result.equipment == "bodyweight")
        #expect(result.defaultWeightKg == old.defaultWeightKg)
    }

    @Test("Offline templates preserve defaults and normalize old aliases")
    func resolvesOfflineTemplate() {
        var old = entry()
        old.inputTypeRaw = "bodyweight_reps"
        let result = resolvedWatchEntry(old, exercise: nil)
        #expect(result.inputTypeRaw == "setsReps")
        #expect(result.defaultSets == old.defaultSets)
    }
    @Test("Single stair exercise uses floors for both home start and preview")
    func cardioStartResolvesOfflineStairMachine() {
        var stairs = entry(exerciseID: "stair-climber", name: "Stair Climber")
        stairs.inputTypeRaw = "duration"
        let configuration = WatchCardioStartConfiguration(entries: [stairs], exercise: nil)
        #expect(configuration?.activityType == .stairClimbing)
        #expect(configuration?.secondaryUnit == .floors)
    }

    @Test("A cardio start follows live metadata and keeps strength routines on the strength route")
    func cardioStartUsesCurrentProfileAndRequiresOneEntry() {
        let row = entry(exerciseID: "rowing", name: "Rowing")
        let synced = exercise(id: "rowing", inputType: "duration", cardioSecondaryUnit: CardioSecondaryUnit.timeOnly.rawValue)
        let configuration = WatchCardioStartConfiguration(entries: [row], exercise: synced)
        #expect(configuration?.activityType == .rowing)
        #expect(configuration?.secondaryUnit == .timeOnly)
        #expect(configuration?.supportsOutdoor == false)
        #expect(WatchCardioStartConfiguration(entries: [row, entry()], exercise: synced) == nil)
        #expect(WatchCardioStartConfiguration(entries: [entry(exerciseID: "walking-lunge", name: "Walking Lunge")], exercise: nil) == nil)
    }

    private func exercise(
        id: String,
        name: String = "Bench Press",
        inputType: String = "weight_reps",
        defaultSets: Int = 3,
        defaultReps: Int? = 10,
        defaultWeightKg: Double? = 50,
        isPreferred: Bool = false,
        equipment: String? = "barbell",
        cardioSecondaryUnit: String? = nil,
        aliases: [String]? = nil,
        procedureSets: [WatchProcedureSetSnapshot]? = nil,
        procedureUpdatedAt: Date? = nil,
        progressionIncrementKg: Double? = nil
    ) -> WatchExerciseInfo {
        WatchExerciseInfo(
            id: id,
            name: name,
            inputType: inputType,
            defaultSets: defaultSets,
            defaultReps: defaultReps,
            defaultWeightKg: defaultWeightKg,
            isPreferred: isPreferred,
            equipment: equipment,
            cardioSecondaryUnit: cardioSecondaryUnit,
            aliases: aliases,
            procedureSets: procedureSets,
            procedureUpdatedAt: procedureUpdatedAt,
            progressionIncrementKg: progressionIncrementKg
        )
    }

    private func entry(exerciseID: String = "bench-press", name: String = "Bench Press") -> TemplateEntry {
        TemplateEntry(
            exerciseDefinitionID: exerciseID,
            exerciseName: name,
            defaultSets: 3,
            defaultReps: 10,
            defaultWeightKg: 60,
            equipment: "barbell",
            inputTypeRaw: "weight_reps"
        )
    }

    @Test("exerciseSubtitle formats optional weight and applies bounds")
    func exerciseSubtitleFormatting() {
        let expectedBase = String(localized: "\(3) sets · \(10) reps")
        #expect(exerciseSubtitle(sets: 3, reps: 10, weight: nil) == expectedBase)
        #expect(exerciseSubtitle(sets: 3, reps: 10, weight: 80) == "\(expectedBase) · 80.0kg")
        #expect(exerciseSubtitle(sets: 3, reps: 10, weight: 0) == expectedBase)
        #expect(exerciseSubtitle(sets: 3, reps: 10, weight: 501) == expectedBase)
    }

    @Test("exerciseSubtitle adapts cardio exercises to duration summary")
    func exerciseSubtitleForCardio() {
        let stair = exercise(
            id: "stair-climber",
            name: "Stair Climber",
            inputType: "duration",
            defaultSets: 1,
            defaultReps: nil,
            defaultWeightKg: nil,
            equipment: "machine",
            cardioSecondaryUnit: "floors"
        )

        let expectedSummary = "\(String(localized: "Duration")) · \(String(localized: "Floors"))"
        #expect(exerciseSubtitle(for: stair) == expectedSummary)
    }

    @Test("uniqueByCanonical keeps first exercise for canonical duplicates")
    func uniqueByCanonicalKeepsFirst() {
        let runID = UUID().uuidString
        let first = exercise(id: "tempo-\(runID)-bench-press", name: "Tempo Bench")
        let duplicate = exercise(id: "\(runID)-bench-press", name: "Bench")
        let squat = exercise(id: "\(runID)-squat", name: "Squat")

        let result = uniqueByCanonical([first, duplicate, squat])
        #expect(result.count == 2)
        #expect(result[0].id == first.id)
        #expect(result[1].id == squat.id)
    }

    @Test("resolvedDefaults returns fallback reps when no defaults are present")
    func resolvedDefaultsFallback() {
        let runID = UUID().uuidString
        let noDefaults = exercise(
            id: "\(runID)-no-defaults",
            name: "No Defaults",
            defaultSets: 2,
            defaultReps: nil,
            defaultWeightKg: nil
        )

        let defaults = resolvedDefaults(for: noDefaults)
        #expect(defaults.reps == 10)
        #expect(defaults.weight == nil)
    }

    @Test("resolvedDefaults prefers latest set over exercise defaults")
    func resolvedDefaultsPrefersLatestSet() {
        let runID = UUID().uuidString
        let target = exercise(
            id: "\(runID)-squat",
            name: "Squat",
            defaultSets: 4,
            defaultReps: 12,
            defaultWeightKg: 60
        )
        RecentExerciseTracker.recordLatestSet(exerciseID: target.id, weight: 100, reps: 6)

        let defaults = resolvedDefaults(for: target)
        #expect(defaults.reps == 6)
        #expect(defaults.weight == 100)
    }

    @Test("Legacy procedure defaults keep the first completed weight")
    func resolvedDefaultsPrefersProcedureSnapshot() {
        let target = exercise(
            id: "\(UUID().uuidString)-bench",
            defaultSets: 3,
            defaultReps: 10,
            defaultWeightKg: 60,
            procedureSets: [
                WatchProcedureSetSnapshot(setNumber: 1, weight: 80, reps: 10),
                WatchProcedureSetSnapshot(setNumber: 2, weight: 82.5, reps: 8),
                WatchProcedureSetSnapshot(setNumber: 3, weight: 85, reps: 6),
            ],
            procedureUpdatedAt: Date(timeIntervalSince1970: 1_700_010_000),
            progressionIncrementKg: 2.5
        )

        let defaults = resolvedDefaults(for: target)
        #expect(defaults.reps == 10)
        #expect(defaults.weight == 80)
    }

    @Test("resolvedProcedureSets prefers newer local procedure over synced payload")
    func resolvedProcedureSetsPrefersNewerLocalProcedure() {
        let runID = UUID().uuidString
        let target = exercise(
            id: "\(runID)-bench",
            procedureSets: [
                WatchProcedureSetSnapshot(setNumber: 1, weight: 70, reps: 10),
                WatchProcedureSetSnapshot(setNumber: 2, weight: 72.5, reps: 8),
            ],
            procedureUpdatedAt: Date(timeIntervalSince1970: 1_700_000_000),
            progressionIncrementKg: 2.5
        )

        RecentExerciseTracker.recordLatestProcedure(
            exerciseID: target.id,
            sets: [
                WatchProcedureSetSnapshot(setNumber: 1, weight: 80, reps: 6),
                WatchProcedureSetSnapshot(setNumber: 2, weight: 82.5, reps: 5),
                WatchProcedureSetSnapshot(setNumber: 3, weight: 85, reps: 4),
            ]
        )

        let procedure = resolvedProcedureSets(for: target)
        #expect(procedure?.count == 3)
        #expect(procedure?.first?.weight == 80)
        #expect(procedure?[1].weight == 82.5)
    }

    @Test("exerciseSubtitle reflects restored procedure set count")
    func exerciseSubtitleUsesProcedureSetCount() {
        let target = exercise(
            id: "\(UUID().uuidString)-bench",
            defaultSets: 2,
            defaultReps: 10,
            defaultWeightKg: 60,
            procedureSets: [
                WatchProcedureSetSnapshot(setNumber: 1, weight: 80, reps: 10),
                WatchProcedureSetSnapshot(setNumber: 2, weight: 82.5, reps: 8),
                WatchProcedureSetSnapshot(setNumber: 3, weight: 85, reps: 6),
            ],
            procedureUpdatedAt: Date(timeIntervalSince1970: 1_700_010_000),
            progressionIncrementKg: nil
        )

        let expected = String(localized: "\(3) sets · \(10) reps") + " · 80.0kg"
        #expect(exerciseSubtitle(for: target) == expected)
    }

    @Test("recentWatchExercises falls back to synced last-used metadata")
    func recentWatchExercisesUsesSyncedLastUsedFallback() {
        let recentDate = Date(timeIntervalSince1970: 1_700_010_000)
        let olderDate = recentDate.addingTimeInterval(-600)
        let syncedRecent = WatchExerciseInfo(
            id: "bench-press",
            name: "Bench Press",
            inputType: "weight_reps",
            defaultSets: 3,
            defaultReps: 8,
            defaultWeightKg: 80,
            isPreferred: false,
            lastUsedAt: recentDate,
            usageCount: 3,
            equipment: "barbell",
            cardioSecondaryUnit: nil
        )
        let syncedOlder = WatchExerciseInfo(
            id: "squat",
            name: "Squat",
            inputType: "weight_reps",
            defaultSets: 3,
            defaultReps: 5,
            defaultWeightKg: 100,
            isPreferred: false,
            lastUsedAt: olderDate,
            usageCount: 1,
            equipment: "barbell",
            cardioSecondaryUnit: nil
        )

        let recent = recentWatchExercises(
            from: [syncedOlder, syncedRecent],
            limit: 5,
            lastUsedTimestamps: [:]
        )

        #expect(recent.map(\.id) == ["bench-press", "squat"])
    }

    @Test("popularWatchExercises falls back to synced usage metadata")
    func popularWatchExercisesUsesSyncedUsageFallback() {
        let syncedPopular = WatchExerciseInfo(
            id: "bench-press",
            name: "Bench Press",
            inputType: "weight_reps",
            defaultSets: 3,
            defaultReps: 8,
            defaultWeightKg: 80,
            isPreferred: false,
            lastUsedAt: Date(timeIntervalSince1970: 1_700_010_000),
            usageCount: 5,
            equipment: "barbell",
            cardioSecondaryUnit: nil
        )
        let syncedLessPopular = WatchExerciseInfo(
            id: "squat",
            name: "Squat",
            inputType: "weight_reps",
            defaultSets: 3,
            defaultReps: 5,
            defaultWeightKg: 100,
            isPreferred: false,
            lastUsedAt: Date(timeIntervalSince1970: 1_700_009_000),
            usageCount: 2,
            equipment: "barbell",
            cardioSecondaryUnit: nil
        )

        let popular = popularWatchExercises(
            from: [syncedLessPopular, syncedPopular],
            limit: 2,
            excludingCanonical: [],
            usageCounts: [:],
            lastUsedTimestamps: [:]
        )

        #expect(popular.map(\.id) == ["bench-press", "squat"])
    }

    @Test("snapshotFromExercise uses resolved defaults in template entry")
    func snapshotFromExerciseUsesResolvedDefaults() {
        let runID = UUID().uuidString
        let exerciseInfo = exercise(
            id: "tempo-\(runID)-deadlift-paused",
            name: "Deadlift",
            defaultSets: 4,
            defaultReps: 5,
            defaultWeightKg: 120
        )
        RecentExerciseTracker.recordLatestSet(
            exerciseID: "\(runID)-deadlift",
            weight: 130,
            reps: 3
        )

        let snapshot = snapshotFromExercise(exerciseInfo)
        #expect(snapshot.name == "Deadlift")
        #expect(snapshot.entries.count == 1)

        let entry = snapshot.entries[0]
        #expect(entry.exerciseDefinitionID == exerciseInfo.id)
        #expect(entry.defaultSets == 4)
        #expect(entry.defaultReps == 3)
        #expect(entry.defaultWeightKg == 130)
        #expect(entry.inputTypeRaw == ExerciseInputType.setsRepsWeight.rawValue)
        #expect(entry.cardioSecondaryUnitRaw == exerciseInfo.cardioSecondaryUnit)
    }

    @Test("snapshotFromExercise carries restored procedure plans")
    func snapshotFromExerciseCarriesProcedurePlans() {
        let exerciseInfo = exercise(
            id: "\(UUID().uuidString)-bench",
            defaultSets: 2,
            defaultReps: 10,
            defaultWeightKg: 60,
            procedureSets: [
                WatchProcedureSetSnapshot(setNumber: 1, weight: 80, reps: 10),
                WatchProcedureSetSnapshot(setNumber: 2, weight: 82.5, reps: 8),
                WatchProcedureSetSnapshot(setNumber: 3, weight: 85, reps: 6),
            ],
            procedureUpdatedAt: Date(timeIntervalSince1970: 1_700_010_000),
            progressionIncrementKg: nil
        )

        let snapshot = snapshotFromExercise(exerciseInfo)
        let entry = try! #require(snapshot.entries.first)
        let plannedSets = try! #require(snapshot.procedureSetsByExerciseID?[exerciseInfo.id])

        #expect(entry.defaultSets == 3)
        #expect(entry.defaultReps == 10)
        #expect(entry.defaultWeightKg == 80)
        #expect(plannedSets.count == 3)
        #expect(plannedSets[1].weight == 82.5)
    }

    @Test("Quick Start keeps three planned sets after only two were completed")
    func partialProcedureKeepsPlannedCount() throws {
        let info = exercise(
            id: UUID().uuidString,
            defaultSets: 2,
            procedureSets: [1, 2].map { number in
                WatchProcedureSetSnapshot(
                    setNumber: number, weight: 40, reps: 8, plannedReps: 8,
                    plannedSetCount: 3
                )
            },
            procedureUpdatedAt: .distantFuture
        )
        let snapshot = snapshotFromExercise(info)
        #expect(snapshot.entries.first?.defaultSets == 3)
        #expect(snapshot.procedureSetsByExerciseID?[info.id]?.count == 2)
    }

    @Test("Oversized procedure metadata safely caps the editable plan")
    func oversizedProcedureCapsPlan() {
        let info = exercise(
            id: UUID().uuidString,
            procedureSets: (1...21).map { number in
                WatchProcedureSetSnapshot(
                    setNumber: number, weight: 40, reps: 8, plannedSetCount: 21
                )
            },
            procedureUpdatedAt: .distantFuture
        )
        let snapshot = snapshotFromExercise(info)
        #expect(snapshot.entries.first?.defaultSets == 20)
        #expect(snapshot.procedureSetsByExerciseID?[info.id]?.count == 21)
    }

    @Test("snapshotFromExercise preserves cardio metadata")
    func snapshotFromExercisePreservesCardioMetadata() {
        let cardioExercise = exercise(
            id: "custom-stair-cardio",
            name: "Custom Stair",
            inputType: "duration",
            defaultSets: 1,
            defaultReps: nil,
            defaultWeightKg: nil,
            equipment: "machine",
            cardioSecondaryUnit: "floors"
        )

        let snapshot = snapshotFromExercise(cardioExercise)
        let entry = try! #require(snapshot.entries.first)

        #expect(entry.inputTypeRaw == ExerciseInputType.durationDistance.rawValue)
        #expect(entry.cardioSecondaryUnitRaw == "floors")
    }

    @Test("Legacy procedure without targets and RPE source keeps its weight")
    func legacyProcedureDoesNotProgress() {
        let previous = WatchProcedureSetSnapshot(setNumber: 1, weight: 50, reps: 10)
        let info = exercise(
            id: UUID().uuidString,
            procedureSets: [previous],
            procedureUpdatedAt: .distantFuture,
            progressionIncrementKg: 2.5
        )
        #expect(resolvedProcedureSets(for: info)?.first?.weight == 50)
    }

    @Test("High or estimated RPE never increases the Watch preview")
    func highOrEstimatedRPEDoesNotProgress() {
        for (rpe, source) in [(9.0, "user"), (7.0, "estimated")] {
            let previous = WatchProcedureSetSnapshot(
                setNumber: 1, weight: 50, reps: 10, plannedReps: 10,
                rpe: rpe, rpeSourceRaw: source, setTypeRaw: SetType.working.rawValue,
                plannedSetCount: 1
            )
            let info = exercise(
                id: UUID().uuidString,
                procedureSets: [previous],
                procedureUpdatedAt: .distantFuture,
                progressionIncrementKg: 2.5
            )
            #expect(resolvedProcedureSets(for: info)?.first?.weight == 50)
        }
    }

    @Test("A complete, confirmed plan increases only the first preview weight")
    func completePlanProgresses() throws {
        let previous = [1, 2].map { number in
            WatchProcedureSetSnapshot(
                setNumber: number, weight: 50, reps: 10, plannedReps: 8,
                rpe: 7, rpeSourceRaw: "user", setTypeRaw: SetType.working.rawValue,
                plannedSetCount: 2
            )
        }
        let info = exercise(
            id: UUID().uuidString,
            procedureSets: previous,
            procedureUpdatedAt: .distantFuture,
            progressionIncrementKg: 2.5
        )
        let result = try #require(resolvedProcedureSets(for: info))
        #expect(result[0].weight == 52.5)
        #expect(result[1].weight == 50)
        #expect(result[0].plannedReps == 8)
        #expect(result[0].rpeSourceRaw == "user")
    }

    @Test("A warmup stays unchanged when the first working set qualifies")
    func warmupFirstProgressesWorkingSet() throws {
        let previous = [
            WatchProcedureSetSnapshot(
                setNumber: 1, weight: 20, reps: 10, setTypeRaw: SetType.warmup.rawValue,
                plannedSetCount: 2
            ),
            WatchProcedureSetSnapshot(
                setNumber: 2, weight: 50, reps: 10, plannedReps: 10,
                rpe: 7, rpeSourceRaw: "user", setTypeRaw: SetType.working.rawValue,
                plannedSetCount: 2
            )
        ]
        let info = exercise(
            id: UUID().uuidString,
            procedureSets: previous,
            procedureUpdatedAt: .distantFuture,
            progressionIncrementKg: 2.5
        )
        let result = try #require(resolvedProcedureSets(for: info))
        #expect(result[0].weight == 20)
        #expect(result[0].setTypeRaw == SetType.warmup.rawValue)
        #expect(result[1].weight == 52.5)
    }

    @MainActor
    @Test("Unacknowledged completions survive relaunch and late acknowledgments")
    func completionOutboxReopens() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let id = UUID()
        let other = UUID()
        let queue = WatchCompletionOutbox(directory: directory)
        try queue.enqueue(id)
        let first = try #require(queue.pending()[id.uuidString])
        try queue.enqueue(other)
        try queue.enqueue(id)
        let restored = WatchCompletionOutbox(directory: directory)
        let current = try #require(restored.pending()[id.uuidString])
        try restored.acknowledge(recordID: id.uuidString, ticket: first)
        #expect(try directory.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        #expect(try restored.pending().count == 2)
        try restored.acknowledge(recordID: id.uuidString, ticket: current)
        #expect(try restored.pending().keys.sorted() == [other.uuidString])
    }

    @MainActor
    @Test("Floor-only delivery does not resubmit effort and retains a pending effort edit")
    func floorCorrectionOutbox() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let id = UUID()
        let queue = WatchCompletionOutbox(directory: directory)
        try queue.enqueue(id, includesEffortEdit: false)
        let floorTicket = try #require(queue.pending()[id.uuidString])
        #expect(!WatchCompletionOutbox.includesEffortEdit(ticket: floorTicket))
        try queue.enqueue(id)
        try queue.enqueue(id, includesEffortEdit: false)
        let pendingEffort = try #require(queue.pending()[id.uuidString])
        #expect(WatchCompletionOutbox.includesEffortEdit(ticket: pendingEffort))
        try queue.acknowledge(recordID: id.uuidString, ticket: floorTicket)
        #expect(try queue.pending()[id.uuidString] == pendingEffort)
    }

    @Test("An authoritative phone snapshot removes stale Watch templates including the last template")
    func templateSnapshotRemovesDeletedRoutine() {
        let local = WorkoutTemplate(name: "Removed", exerciseEntries: [entry()])
        let current = WatchWorkoutTemplateInfo(id: UUID(), name: "Current", entries: [entry()], updatedAt: .now)
        #expect(mergedRoutineTemplates(local: [local], synced: [current], authoritative: true).map(\.id) == [current.id])
        #expect(mergedRoutineTemplates(local: [local], synced: [], authoritative: true).isEmpty)
    }

    @Test("mergedRoutineTemplates prefers local template when IDs overlap")
    func mergedRoutineTemplatesPrefersLocal() {
        let templateID = UUID()
        let remote = WatchWorkoutTemplateInfo(
            id: templateID,
            name: "Remote Push",
            entries: [entry()],
            updatedAt: Date(timeIntervalSince1970: 10)
        )
        let local = WorkoutTemplate(name: "Local Push", exerciseEntries: [entry(name: "Local Bench")])
        local.id = templateID
        local.updatedAt = Date(timeIntervalSince1970: 20)

        let merged = mergedRoutineTemplates(local: [local], synced: [remote])
        #expect(merged.count == 1)
        #expect(merged[0].name == "Local Push")
        #expect(merged[0].entries.first?.exerciseName == "Local Bench")
    }

    @Test("mergedRoutineTemplates includes remote template when local store is empty")
    func mergedRoutineTemplatesIncludesRemoteFallback() {
        let remote = WatchWorkoutTemplateInfo(
            id: UUID(),
            name: "Remote Legs",
            entries: [entry(exerciseID: "squat", name: "Squat")],
            updatedAt: Date(timeIntervalSince1970: 100)
        )

        let merged = mergedRoutineTemplates(local: [], synced: [remote])
        #expect(merged.count == 1)
        #expect(merged[0].name == "Remote Legs")
        #expect(merged[0].entries.first?.exerciseDefinitionID == "squat")
    }

    @Test("mergedRoutineTemplates sorts by most recent update")
    func mergedRoutineTemplatesSortsByDateDescending() {
        let olderRemote = WatchWorkoutTemplateInfo(
            id: UUID(),
            name: "Older Remote",
            entries: [entry(name: "Old")],
            updatedAt: Date(timeIntervalSince1970: 50)
        )
        let newerRemote = WatchWorkoutTemplateInfo(
            id: UUID(),
            name: "Newer Remote",
            entries: [entry(name: "New")],
            updatedAt: Date(timeIntervalSince1970: 150)
        )

        let merged = mergedRoutineTemplates(local: [], synced: [olderRemote, newerRemote])
        #expect(merged.count == 2)
        #expect(merged[0].name == "Newer Remote")
        #expect(merged[1].name == "Older Remote")
    }

    @Test("routineMetaLabel omits strength set summary for cardio entries")
    func routineMetaLabelSkipsCardioStrengthMeta() {
        let stairEntry = TemplateEntry(
            exerciseDefinitionID: "stair-climber",
            exerciseName: "Stair Climber",
            defaultSets: 1,
            defaultReps: 10,
            defaultWeightKg: nil,
            equipment: "machine"
        )
        let stairInfo = exercise(
            id: "stair-climber",
            name: "Stair Climber",
            inputType: "duration",
            defaultSets: 1,
            defaultReps: nil,
            defaultWeightKg: nil,
            equipment: "machine",
            cardioSecondaryUnit: "floors"
        )

        let meta = routineMetaLabel(
            entries: [stairEntry],
            exerciseLibraryByID: [stairInfo.id: stairInfo],
            globalRestSeconds: 90
        )

        #expect(meta == String(localized: "\(1) exercise"))
    }

    @Test("routineMetaLabel falls back to persisted cardio metadata when library is missing")
    func routineMetaLabelUsesEntryMetadataFallback() {
        let stairEntry = TemplateEntry(
            exerciseDefinitionID: "custom-stair-cardio",
            exerciseName: "Custom Stair",
            defaultSets: 1,
            defaultReps: 10,
            defaultWeightKg: nil,
            equipment: "machine",
            inputTypeRaw: ExerciseInputType.durationDistance.rawValue,
            cardioSecondaryUnitRaw: "floors"
        )

        let meta = routineMetaLabel(
            entries: [stairEntry],
            exerciseLibraryByID: [:],
            globalRestSeconds: 90
        )

        #expect(meta == String(localized: "\(1) exercise"))
    }

    @Test("WatchExerciseCategory maps known inputType values")
    func watchExerciseCategoryMapping() {
        #expect(WatchExerciseCategory(inputTypeRaw: "setsRepsWeight") == .strength)
        #expect(WatchExerciseCategory(inputTypeRaw: "setsReps") == .bodyweight)
        #expect(WatchExerciseCategory(inputTypeRaw: "durationDistance") == .cardio)
        #expect(WatchExerciseCategory(inputTypeRaw: "roundsBased") == .hiit)
        #expect(WatchExerciseCategory(inputTypeRaw: "durationIntensity") == .flexibility)
        #expect(WatchExerciseCategory(inputTypeRaw: "unknown-type") == .other)
    }

    @Test("Assisted machine movements appear in strength groups and keyword results")
    func assistedMachineCategory() {
        let dip = exercise(id: "assisted-dip", name: "어시스트 딥스", inputType: "setsReps", equipment: "machine")
        #expect(groupedWatchExercisesByCategory([dip]).first?.category == .strength)
        #expect(filterWatchExercises(exercises: [dip], query: "근력 어시스트", category: .strength).map(\.id) == [dip.id])
        #expect(filterWatchExercises(exercises: [dip], query: "", category: .bodyweight).isEmpty)
    }

    @Test("Machine aliases match compact spelling, separators and Korean initials on Watch")
    func machineAliases() {
        let curl = exercise(id: "preacher-curl-machine", name: "프리처 컬 머신", equipment: "machine",
                            aliases: ["암 컬", "프리쳐 컬 머신", "Biceps Curl Machine"])
        let bar = exercise(id: "barbell-curl", name: "바벨 컬", equipment: "barbell", aliases: ["싱글 암 바벨 컬"])
        for term in ["암컬", "암 컬", "ㅍㄹㅊㅋㅁㅅ", "프리쳐컬", "biceps-curl", "근력 암컬"] {
            #expect(filterWatchExercises(exercises: [curl, bar], query: term, category: nil).map(\.id) == [curl.id])
        }
    }

    @Test("filterWatchExercises matches aliases and equipment keywords")
    func filterWatchExercisesAliasAndEquipment() {
        let bench = exercise(
            id: "bench",
            name: "Bench Press",
            equipment: "barbell",
            aliases: ["Flat Bench Press"]
        )
        let squat = exercise(
            id: "squat",
            name: "Squat",
            equipment: "smithMachine",
            aliases: ["Back Squat"]
        )

        let aliasResults = filterWatchExercises(
            exercises: [bench, squat],
            query: "flat bench",
            category: nil
        )
        #expect(aliasResults.map(\.id) == ["bench"])

        let equipmentResults = filterWatchExercises(
            exercises: [bench, squat],
            query: "스미스",
            category: nil
        )
        #expect(equipmentResults.map(\.id) == ["squat"])
    }

    @Test("filterWatchExercises combines category filter and query terms")
    func filterWatchExercisesWithCategory() {
        let run = exercise(
            id: "run",
            name: "Interval Running",
            inputType: "durationDistance",
            equipment: nil
        )
        let bike = exercise(
            id: "bike",
            name: "Bike Sprint",
            inputType: "durationDistance",
            equipment: "machine"
        )
        let burpee = exercise(
            id: "burpee",
            name: "Burpee",
            inputType: "roundsBased",
            equipment: nil
        )

        let cardioOnly = filterWatchExercises(
            exercises: [run, bike, burpee],
            query: "bike",
            category: .cardio
        )
        #expect(cardioOnly.map(\.id) == ["bike"])
    }

    @Test("groupedWatchExercisesByCategory follows fixed category order")
    func groupedWatchExercisesOrdering() {
        let exercises = [
            exercise(id: "flex", name: "Stretch", inputType: "durationIntensity"),
            exercise(id: "strength", name: "Bench", inputType: "setsRepsWeight"),
            exercise(id: "cardio", name: "Run", inputType: "durationDistance")
        ]

        let grouped = groupedWatchExercisesByCategory(exercises)
        #expect(grouped.map(\.category) == [.strength, .cardio, .flexibility])
    }

    @Test("preferredWatchExercises sorts preferred items and excludes higher-priority canonicals")
    func preferredWatchExercisesOrdering() {
        let bench = exercise(id: "bench", name: "Bench", isPreferred: true)
        let squat = exercise(id: "squat", name: "Squat", isPreferred: true)
        let run = exercise(id: "run", name: "Run", isPreferred: false)

        let result = preferredWatchExercises(
            from: [bench, squat, run],
            excludingCanonical: ["bench"],
            lastUsedTimestamps: [squat.id: 200, bench.id: 100]
        )

        #expect(result.map(\.id) == ["squat"])
    }

    @Test("prioritizedWatchExercises keeps recent before preferred before popular")
    func prioritizedWatchExercisesOrdering() {
        let recent = exercise(id: "recent", name: "Recent")
        let preferred = exercise(id: "preferred", name: "Preferred", isPreferred: true)
        let popular = exercise(id: "popular", name: "Popular")
        let other = exercise(id: "other", name: "Other")

        let ordered = prioritizedWatchExercises(
            [other, popular, preferred, recent],
            recent: [recent],
            preferred: [preferred],
            popular: [popular]
        )

        #expect(ordered.map(\.id) == ["recent", "preferred", "popular", "other"])
    }
}
