import Foundation
import Testing
@testable import DUNE

@Suite("Muscle map original evidence")
struct MuscleMapEvidenceTests {
    private let calendar = Calendar(identifier: .gregorian)

    private func record(
        _ id: String, _ date: Date, muscles: [MuscleGroup] = [.chest],
        sets: [MuscleMapEvidence.Set], durationMinutes: Double? = nil
    ) -> MuscleMapEvidence.Record {
        .init(sourceID: id, date: date, exerciseName: id, primaryMuscles: muscles,
              secondaryMuscles: [], sets: sets, origin: .local, hasOriginalSets: !sets.isEmpty,
              durationMinutes: durationMinutes)
    }

    private func set(_ number: Int, _ weight: Double?, _ reps: Int?, _ completed: Bool = true, _ type: SetType = .working) -> MuscleMapEvidence.Set {
        .init(id: UUID().uuidString, number: number, type: type, isCompleted: completed,
              weightKg: weight, reps: reps)
    }

    @Test("The iOS app excludes the retired 3D anatomy model")
    func iosBundleExcludes3DAnatomyModel() {
        let appBundle = Bundle(for: MuscleMapDetailViewModel.self)
        #expect(appBundle.bundleIdentifier == "com.raftel.dailve")
        #expect(appBundle.url(forResource: "muscle_body", withExtension: "usdz") == nil)
    }

    @Test("seven calendar days include the start and today, excluding older and future")
    func periodBoundary() {
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 12))!
        let start = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now))!
        let before = start.addingTimeInterval(-1)
        let future = now.addingTimeInterval(1)
        let evidence = MuscleMapEvidence(records: [
            record("start", start, sets: [set(1, 80, 10)]),
            record("before", before, sets: [set(1, 80, 10)]),
            record("future", future, sets: [set(1, 80, 10)])
        ], availability: .available, recoveryCalculatedAt: nil)
        let summary = evidence.summary(for: .chest, days: 7, referenceDate: now, calendar: calendar)
        #expect(summary.records.map(\.sourceID) == ["start"])
        #expect(summary.daily.count == 7)
        #expect(summary.volumeKg == 800)
        #expect(evidence.summary(for: .chest, days: 14, referenceDate: now, calendar: calendar).daily.count == 14)
        #expect(evidence.summary(for: .chest, days: 28, referenceDate: now, calendar: calendar).daily.count == 28)
    }

    @Test("all completed set types count; unfinished and zero weight do not become volume")
    func completedTypes() {
        let now = Date()
        let source = record("leg", now, muscles: [.quadriceps], sets: [
            set(1, 80, 10, true, .warmup), set(2, 80, 10, true, .working),
            set(3, 80, 9, true, .drop), set(4, 80, 10, false, .failure),
            set(5, 0, 10, true, .failure)
        ])
        let result = MuscleMapEvidence(records: [source], availability: .available, recoveryCalculatedAt: nil)
            .summary(for: .quadriceps, days: 7, referenceDate: now)
        #expect(result.volumeKg == 2320)
        #expect(result.completedSetCount == 4)
        #expect(result.reps == 39)
        #expect(result.daily.reduce(0) { $0 + $1.reps } == 39)
    }

    @Test("bodyweight, no original, and unmapped source remain distinct")
    func missingEvidence() {
        let now = Date()
        let bodyweight = record("body", now, sets: [set(1, nil, 12)])
        let missing = record("missing", now, sets: [])
        let unmapped = record("unmapped", now, muscles: [], sets: [set(1, 50, 10)])
        var confirmedBodyweight = bodyweight
        confirmedBodyweight.isBodyweightExercise = true
        let evidence = MuscleMapEvidence(records: [confirmedBodyweight, missing, unmapped], availability: .partial, recoveryCalculatedAt: nil)
        let result = evidence.summary(for: .chest, days: 7, referenceDate: now)
        #expect(result.volumeKg == 0)
        #expect(result.records.count == 2)
        #expect(result.records.first { $0.sourceID == "body" }?.isBodyweight == true)
        #expect(result.records.first { $0.sourceID == "missing" }?.hasOriginalSets == false)
        #expect(result.records.first { $0.sourceID == "missing" }?.isBodyweight == false)
        #expect(result.unmappedRecords.map(\.sourceID) == ["unmapped"])
        #expect(result.availability == .partial)
    }

    @Test("recorded duration uses valid selected workouts and reports missing time")
    func selectedWorkoutDuration() {
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 12))!
        let first = record("first", now, sets: [], durationMinutes: 15)
        let second = record("second", now, sets: [], durationMinutes: 20)
        let invalid = record("invalid", now, sets: [], durationMinutes: .infinity)
        let zero = record("zero", now, sets: [], durationMinutes: 0)
        let unmapped = record("unmapped", now, muscles: [], sets: [], durationMinutes: 40)
        let older = record("older", now.addingTimeInterval(-8 * 86_400), sets: [], durationMinutes: 60)
        let future = record("future", now.addingTimeInterval(1), sets: [], durationMinutes: 60)

        func duration(for records: [MuscleMapEvidence.Record]) -> MuscleMapEvidence.WorkoutDuration? {
            MuscleMapEvidence(records: records, availability: .available, recoveryCalculatedAt: nil)
                .summary(for: .chest, days: 7, referenceDate: now, calendar: calendar).workoutDuration
        }

        let partial = duration(for: [first, second, invalid, zero, unmapped, older, future])
        #expect(partial?.seconds == 2_100)
        #expect(partial?.isPartial == true)
        #expect(duration(for: [first, second, unmapped])?.isPartial == false)
        #expect(duration(for: [invalid, zero, unmapped]) == nil)
    }

    @MainActor
    @Test("duplicate HealthKit sessions sharing one archived record count original sets once")
    func duplicateArchiveRecord() {
        let archiveID = UUID()
        let workoutDate = Date().addingTimeInterval(-3600)
        let archive = archivedLegPress(recordID: archiveID)
        let first = archivedWorkout(id: "synthetic-hk-1", date: workoutDate, archive: archive)
        let second = archivedWorkout(id: "synthetic-hk-2", date: workoutDate, archive: archive)
        let viewModel = ActivityViewModel()
        viewModel.recentWorkouts = [first, second]
        viewModel.updateSuggestion(records: [])

        let summary = viewModel.muscleMapEvidence.summary(for: .quadriceps, days: 7)
        #expect(summary.records.count == 1)
        #expect(summary.volumeKg == 800)
        #expect(summary.completedSetCount == 1)
    }

    @MainActor
    @Test("a linked local record without sets uses its HealthKit archive")
    func emptyLocalUsesArchive() throws {
        let archiveID = UUID()
        let workoutDate = Date().addingTimeInterval(-3600)
        let archive = archivedLegPress(recordID: archiveID)
        let workout = archivedWorkout(id: "synthetic-hk-linked", date: workoutDate, archive: archive)
        let local = ExerciseRecord(date: workoutDate, exerciseType: "Leg Press",
                                   healthKitWorkoutID: workout.id,
                                   exerciseDefinitionID: "leg-press")
        local.id = archiveID
        let viewModel = ActivityViewModel()
        viewModel.recentWorkouts = [workout]
        viewModel.updateSuggestion(records: [local])

        let summary = viewModel.muscleMapEvidence.summary(for: .quadriceps, days: 7)
        #expect(summary.records.count == 1)
        let record = try #require(summary.records.first)
        #expect(record.sourceID == "record-\(archiveID.uuidString)")
        #expect(record.origin == .healthKit)
        #expect(summary.volumeKg == 800)
    }

    private func archivedLegPress(recordID: UUID) -> WorkoutStrengthArchive {
        let entry = WorkoutStrengthArchive.SetEntry(
            id: UUID(), number: 1, type: SetType.working.rawValue,
            weight: 80, reps: 10, duration: nil, distance: nil,
            intensity: nil, restDuration: nil, rpe: nil,
            plannedReps: nil, rpeSource: nil)
        return WorkoutStrengthArchive(recordID: recordID,
                                      exerciseDefinitionID: "leg-press", sets: [entry])
    }

    private func archivedWorkout(id: String, date: Date, archive: WorkoutStrengthArchive) -> WorkoutSummary {
        WorkoutSummary(id: id, type: "Leg Press", activityType: .traditionalStrengthTraining,
                       duration: 600, calories: nil, distance: nil, date: date,
                       isFromThisApp: true, strengthArchive: archive)
    }

    @Test("coverage is complete only for the selected calendar period")
    func periodCoverage() {
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 12))!
        let sevenStart = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now))!
        let evidence = MuscleMapEvidence(records: [], availability: .available,
            recoveryCalculatedAt: nil, authorizedCoverageStart: sevenStart, coverageQueriedAt: now)
        #expect(evidence.availability(for: 7, referenceDate: now, calendar: calendar) == .available)
        #expect(evidence.summary(for: .chest, days: 7, referenceDate: now, calendar: calendar).availability == .available)
        #expect(evidence.availability(for: 14, referenceDate: now, calendar: calendar) == .partial)
        #expect(evidence.availability(for: 28, referenceDate: now, calendar: calendar) == .partial)
    }

    @Test("an empty query without read coverage cannot establish zero workouts")
    func noAuthorizedCoverage() {
        let now = Date()
        let evidence = MuscleMapEvidence(records: [], availability: .available, recoveryCalculatedAt: nil)
        #expect(evidence.availability(for: 7, referenceDate: now) == .partial)
        #expect(evidence.summary(for: .chest, days: 7, referenceDate: now).availability == .partial)
    }
}
