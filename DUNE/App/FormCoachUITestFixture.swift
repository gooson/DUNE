#if DEBUG && !os(visionOS)
import Foundation
import SwiftData

/// Only touches two reserved report packages in the simulator's app container.
@MainActor
enum FormCoachUITestFixture {
    static let priorID = UUID(uuidString: "F0C00000-0000-4000-8000-000000000001")!
    static let currentID = UUID(uuidString: "F0C00000-0000-4000-8000-000000000002")!
    static let linkedWorkoutID = UUID(uuidString: "F0C00000-0000-4000-8000-000000000003")!

    /// With the explicit test-only flag, exercise the actual decoder, report UI and
    /// persistence independently of unsupported simulator Vision compute resources.
    static func videoService() -> ExerciseFormVideoService {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--uitesting"), arguments.contains("--ui-form-coach-fixture") else {
            return ExerciseFormVideoService()
        }
        if arguments.contains("--ui-form-coach-fail-analysis") {
            return ExerciseFormVideoService(poseDetector: { _ in throw FixturePoseError.unavailable })
        }
        return ExerciseFormVideoService(poseDetector: { _ in [:] })
    }

    private enum FixturePoseError: Error { case unavailable }

    static func seedIfRequested(context: ModelContext) {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--uitesting"), arguments.contains("--ui-form-coach-fixture") else { return }
        let store = ExerciseFormReportStore.shared
        for id in [priorID, currentID] { try? store.delete(id: id) }
        do {
            // The bundled H.264 clip exercises AVPlayer with synthetic, time-aligned report observations.
            let video = Bundle.main.url(forResource: "patisserie", withExtension: "mp4", subdirectory: "ArtistEditions")
            guard let video else { assertionFailure("Missing Form Coach UI video fixture"); return }
            let linked = try fixtureWorkout(in: context)
            let duration = 12.8
            let size = CGSize(width: 960, height: 384)
            _ = try store.save(report: makeReport(id: priorID, score: 72, offset: -3600), videoURL: nil, recordID: nil, setID: nil)
            _ = try store.save(report: makeReport(id: currentID, score: 84, offset: 0, duration: duration, imageSize: size), videoURL: video, recordID: linked.id, setID: linked.completedSets.first?.id)
        } catch {
            assertionFailure("Failed to seed form coach fixture: \(error)")
        }
    }

    private static func fixtureWorkout(in context: ModelContext) throws -> ExerciseRecord {
        // A reserved, test-only record is always recent enough to use the production Activity route.
        if let record = try context.fetch(FetchDescriptor<ExerciseRecord>()).first(where: { $0.id == linkedWorkoutID }) {
            record.date = .now
            try context.save()
            return record
        }
        let record = ExerciseRecord(date: .now, exerciseType: "Form Coach Squat", duration: 120, calories: 12, exerciseDefinitionID: "barbell-squat", equipment: .barbell)
        record.id = linkedWorkoutID
        context.insert(record)
        let set = WorkoutSet(setNumber: 1, weight: 60, reps: 3, isCompleted: true)
        set.exerciseRecord = record
        context.insert(set)
        record.sets = [set]
        try context.save()
        return record
    }

    private static func makeReport(id: UUID, score: Int, offset: TimeInterval, duration: TimeInterval = 6,
                                   imageSize: CGSize = CGSize(width: 480, height: 360)) -> FormVideoReport {
        let reps = (1...3).map { number in
            let start = Double(number - 1) * 2
            return FormVideoRep(number: number, start: start, bottom: start + 0.5,
                                peak: start + 1.2, end: start + 1.8, score: score + 2 - number,
                                loweringDuration: 0.5, raisingDuration: 0.7, holdingDuration: 0,
                                checkpoints: [], meanVelocity: nil, peakVelocity: nil,
                                rangeOfMotionDegrees: 80, coverage: 1)
        }
        let frames = (0..<Int(duration * 10)).map { pose(at: Double($0) / 10, imageSize: imageSize) }
        return FormVideoReport(id: id, createdAt: Date().addingTimeInterval(offset),
                               exerciseID: "barbell-squat", suggestedExerciseID: nil, duration: duration,
                               frames: frames, repetitions: reps, detectedFrameCount: frames.count,
                               averageScore: score, meanAscentVelocity: nil,
                               peakVelocityLossPercent: nil, calibration: nil)
    }

    private static func pose(at time: TimeInterval, imageSize: CGSize) -> FormVideoFrame {
        let depth = (1 - cos(Double.pi * time)) / 2
        let shoulder = CGPoint(x: 0.51 + 0.08 * depth, y: 0.71 - 0.15 * depth)
        let hip = CGPoint(x: 0.48 - 0.07 * depth, y: 0.49 - 0.17 * depth)
        let points = ["nose": CGPoint(x: shoulder.x + 0.05, y: shoulder.y + 0.12),
                      "leftShoulder": shoulder, "leftHip": hip,
                      "leftKnee": CGPoint(x: 0.50 + 0.14 * depth, y: 0.28 - 0.03 * depth),
                      "leftAnkle": CGPoint(x: 0.50, y: 0.08),
                      "leftElbow": CGPoint(x: shoulder.x + 0.06, y: shoulder.y - 0.08),
                      "leftWrist": CGPoint(x: shoulder.x + 0.04, y: shoulder.y + 0.03)]
        return FormVideoFrame(time: time, imageSize: imageSize, keypoints: points, barbellCenter: shoulder)
    }

}
#endif
