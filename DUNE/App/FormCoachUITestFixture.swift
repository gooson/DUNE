#if DEBUG && !os(visionOS)
import Foundation

/// Only touches two reserved report packages in the simulator's app container.
@MainActor
enum FormCoachUITestFixture {
    static let priorID = UUID(uuidString: "F0C00000-0000-4000-8000-000000000001")!
    static let currentID = UUID(uuidString: "F0C00000-0000-4000-8000-000000000002")!

    static func seedIfRequested() {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--uitesting"), arguments.contains("--ui-form-coach-fixture") else { return }
        let store = ExerciseFormReportStore.shared
        for id in [priorID, currentID] { try? store.delete(id: id) }
        do {
            // A real, bundled H.264 asset (12.8 s) exercises AVPlayer. The report's
            // joint observations are synthetic input and do not describe this asset.
            let video = Bundle.main.url(forResource: "patisserie", withExtension: "mp4", subdirectory: "ArtistEditions")
            guard let video else { assertionFailure("Missing Form Coach UI video fixture"); return }
            try store.save(report: makeReport(id: priorID, score: 72, offset: -3600), videoURL: nil, recordID: nil, setID: nil)
            try store.save(report: makeReport(id: currentID, score: 84, offset: 0), videoURL: video, recordID: nil, setID: nil)
        } catch {
            assertionFailure("Failed to seed form coach fixture: \(error)")
        }
    }

    private static func makeReport(id: UUID, score: Int, offset: TimeInterval) -> FormVideoReport {
        let reps = (1...3).map { number in
            let start = Double(number - 1) * 2
            return FormVideoRep(number: number, start: start, bottom: start + 0.5,
                                peak: start + 1.2, end: start + 1.8, score: score + 2 - number,
                                loweringDuration: 0.5, raisingDuration: 0.7, holdingDuration: 0,
                                checkpoints: [], meanVelocity: nil, peakVelocity: nil,
                                rangeOfMotionDegrees: 80, coverage: 1)
        }
        let frames = (0...64).map { index in
            let time = Double(index) * 0.2
            let depth = (1 - cos(Double.pi * time)) / 2
            let shoulder = CGPoint(x: 0.5 + 0.08 * depth, y: 0.71 - 0.15 * depth)
            return FormVideoFrame(time: time, imageSize: CGSize(width: 640, height: 480),
                keypoints: ["leftShoulder": shoulder, "leftHip": CGPoint(x: 0.48 - 0.07 * depth, y: 0.49 - 0.17 * depth),
                            "leftKnee": CGPoint(x: 0.50 + 0.14 * depth, y: 0.28), "leftAnkle": CGPoint(x: 0.50, y: 0.08)],
                barbellCenter: shoulder)
        }
        return FormVideoReport(id: id, createdAt: Date().addingTimeInterval(offset),
                               exerciseID: "barbell-squat", suggestedExerciseID: nil, duration: 12.8,
                               frames: frames, repetitions: reps, detectedFrameCount: frames.count,
                               averageScore: score, meanAscentVelocity: nil,
                               peakVelocityLossPercent: nil, calibration: nil)
    }
}
#endif
