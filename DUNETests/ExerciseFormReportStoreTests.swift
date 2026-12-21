import Foundation
import Testing
@testable import DUNE

@Suite("Exercise form report storage")
@MainActor
struct ExerciseFormReportStoreTests {
    @Test("Workout links require a compatible exercise including recognized press variation")
    func compatibleWorkoutLink() {
        #expect(FormWorkoutLinkPolicy.matches(exerciseID: "barbell-squat", definitionID: "barbell-squat", exerciseName: "Squat"))
        #expect(!FormWorkoutLinkPolicy.matches(exerciseID: "barbell-squat", definitionID: "barbell-bench-press", exerciseName: "Bench Press"))
        #expect(FormWorkoutLinkPolicy.matches(exerciseID: "push-press", definitionID: "overhead-press", exerciseName: "Overhead Press"))
        #expect(!FormWorkoutLinkPolicy.matches(exerciseID: "unknown", definitionID: nil, exerciseName: "Unknown"))
        #expect(FormWorkoutLinkPolicy.matches(exerciseID: "barbell-squat", definitionID: nil, exerciseName: "Barbell Squat"))
    }
    private func report(id: UUID = UUID(), exerciseID: String = "barbell-squat", date: Date = .now) -> FormVideoReport {
        FormVideoReport(id: id, createdAt: date, exerciseID: exerciseID, suggestedExerciseID: nil,
                        duration: 2, frames: [], repetitions: [], detectedFrameCount: 0,
                        averageScore: nil, meanAscentVelocity: nil, peakVelocityLossPercent: nil,
                        calibration: nil)
    }

    private func makeStore() throws -> (ExerciseFormReportStore, URL) {
        let directory = FileManager.default.temporaryDirectory.appending(path: "form-store-tests-\(UUID().uuidString)")
        return (ExerciseFormReportStore(directory: directory), directory)
    }

    @Test("Saved report and optional video survive store recreation")
    func saveAndReadBack() throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let input = directory.deletingLastPathComponent().appending(path: "form-video-\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: input) }
        let videoData = Data([0, 1, 2, 3])
        try videoData.write(to: input)
        let first = report()
        let recordID = UUID()
        let setID = UUID()
        let saved = try store.save(report: first, videoURL: input, recordID: recordID, setID: setID)
        let second = report()
        _ = try store.save(report: second, videoURL: nil, recordID: nil, setID: nil)
        let reopened = ExerciseFormReportStore(directory: directory)
        #expect(reopened.list().count == 2)
        #expect(reopened.report(id: first.id)?.recordID == recordID)
        #expect(reopened.report(id: first.id)?.setID == setID)
        #expect(reopened.report(id: first.id)?.report.exerciseID == first.exerciseID)
        #expect(reopened.report(id: second.id)?.hasVideo == false)
        #expect(reopened.videoURL(for: saved).flatMap { try? Data(contentsOf: $0) } == videoData)
        #expect(FileManager.default.fileExists(atPath: input.path))
    }

    @Test("Previous report uses same exercise and strictly earlier time")
    func previousMatching() throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let base = Date(timeIntervalSince1970: 100_000)
        let earlier = report(date: base)
        let current = report(date: base.addingTimeInterval(10))
        let later = report(date: base.addingTimeInterval(20))
        let other = report(exerciseID: "overhead-press", date: base.addingTimeInterval(9))
        for value in [earlier, current, later, other] {
            _ = try store.save(report: value, videoURL: nil, recordID: nil, setID: nil)
        }
        #expect(store.previous(exerciseID: current.exerciseID, excluding: current.id)?.id == earlier.id)
        #expect(store.previous(exerciseID: earlier.exerciseID, excluding: earlier.id)?.id == nil)
    }

    @Test("Delete removes package; invalid and duplicate saves leave originals intact")
    func deletionAndValidation() throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let value = report()
        #expect(throws: ExerciseFormReportStore.StoreError.setRequiresRecord) {
            try store.save(report: value, videoURL: nil, recordID: nil, setID: UUID())
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        #expect(throws: ExerciseFormReportStore.StoreError.invalidVideo) {
            try store.save(report: value, videoURL: directory, recordID: nil, setID: nil)
        }
        #expect(store.list().isEmpty)
        _ = try store.save(report: value, videoURL: nil, recordID: nil, setID: nil)
        #expect(throws: ExerciseFormReportStore.StoreError.alreadyExists) {
            try store.save(report: value, videoURL: nil, recordID: nil, setID: nil)
        }
        #expect(store.report(id: value.id)?.report.exerciseID == value.exerciseID)
        try store.delete(id: value.id)
        #expect(store.report(id: value.id)?.id == nil)
        #expect(store.list().isEmpty)
        try store.delete(id: value.id)
    }

    @Test("Async replacement preserves record and video links")
    func asyncReplacement() async throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let original = report()
        let recordID = UUID()
        let setID = UUID()
        _ = try await store.saveAsync(report: original, videoURL: nil, recordID: recordID, setID: setID)
        let revised = report(id: original.id, exerciseID: "overhead-press", date: original.createdAt)
        let updated = try await store.replaceAnalysisAsync(revised)
        #expect(updated.recordID == recordID)
        #expect(updated.setID == setID)
        #expect(updated.hasVideo == false)
        #expect(store.report(id: original.id)?.report.exerciseID == "overhead-press")
        #expect((await store.listAsync()).count == 1)
    }
}
