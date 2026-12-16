import Foundation
import Testing
@testable import DUNE

@Suite("Muscle map original evidence")
struct MuscleMapEvidenceTests {
    private let calendar = Calendar(identifier: .gregorian)

    private func record(_ id: String, _ date: Date, muscles: [MuscleGroup] = [.chest], sets: [MuscleMapEvidence.Set]) -> MuscleMapEvidence.Record {
        .init(sourceID: id, date: date, exerciseName: id, primaryMuscles: muscles,
              secondaryMuscles: [], sets: sets, origin: .local, hasOriginalSets: !sets.isEmpty,
              durationMinutes: nil)
    }

    private func set(_ number: Int, _ weight: Double?, _ reps: Int?, _ completed: Bool = true, _ type: SetType = .working) -> MuscleMapEvidence.Set {
        .init(id: UUID().uuidString, number: number, type: type, isCompleted: completed,
              weightKg: weight, reps: reps)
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
}
