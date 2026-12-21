import Foundation
import CoreGraphics
import Testing
@testable import DUNE

@Suite("ExerciseFormVideoAnalyzer")
struct ExerciseFormVideoAnalyzerTests {
    private func frames(_ angles: [Double], press: Bool = false) -> [FormVideoFrame] {
        angles.enumerated().map { index, degrees in
            let radians = degrees * .pi / 180
            let a = CGPoint(x: 0.5 + 0.2 * cos(radians), y: 0.5 + 0.2 * sin(radians))
            let points: [String: CGPoint] = press ? [
                "leftShoulder": a, "leftElbow": CGPoint(x: 0.5, y: 0.5),
                "leftWrist": CGPoint(x: 0.7, y: 0.5), "leftHip": CGPoint(x: 0.5, y: 0.1)
            ] : [
                "leftHip": a, "leftKnee": CGPoint(x: 0.5, y: 0.5),
                "leftAnkle": CGPoint(x: 0.7, y: 0.5), "leftShoulder": CGPoint(x: 0.5, y: 0.9)
            ]
            return FormVideoFrame(time: Double(index) * 0.1, imageSize: CGSize(width: 100, height: 100), keypoints: points)
        }
    }

    @Test("Two complete squats count exactly twice and report real timestamps")
    func exactSquatCycles() {
        let input = frames([180, 150, 120, 90, 90, 120, 150, 180, 150, 120, 90, 120, 150, 180])
        let report = ExerciseFormVideoAnalyzer().analyze(frames: input, duration: 2, exerciseID: "barbell-squat")
        #expect(report.repetitions.count == 2)
        #expect(report.repetitions.first?.start == 0)
        #expect(abs((report.repetitions.first?.end ?? 0) - 0.7) < 0.001)
        #expect(report.repetitions.first?.rangeOfMotionDegrees == 90)
        #expect(report.meanAscentVelocity == nil)
    }

    @Test("Press counts bottom-up-down cycles without a preparatory lowering")
    func pressCycles() {
        let input = frames([90, 110, 140, 175, 175, 140, 110, 90, 110, 140, 175, 140, 110, 90], press: true)
        let report = ExerciseFormVideoAnalyzer().analyze(frames: input, duration: 2, exerciseID: "push-press")
        #expect(report.repetitions.count == 2)
        #expect(report.exerciseID == "push-press")
        #expect(report.suggestedExerciseID == nil) // Occluded knees cannot establish a strict press.
    }

    @Test("Partial and long occluded cycles do not count")
    func missingAndPartial() {
        let partial = frames([180, 150, 120, 90])
        #expect(ExerciseFormVideoAnalyzer().analyze(frames: partial, duration: 2, exerciseID: "barbell-squat").repetitions.isEmpty)
        let full = frames([180, 150, 120, 90, 120, 150, 180])
        let gap = full.enumerated().map { index, frame in
            FormVideoFrame(time: frame.time + (index >= 4 ? 2 : 0), imageSize: frame.imageSize, keypoints: frame.keypoints)
        }
        #expect(ExerciseFormVideoAnalyzer().analyze(frames: gap, duration: 4, exerciseID: "barbell-squat").repetitions.isEmpty)
    }

    @Test("Missing secondary joints suppress scores without fabricating angles")
    func missingScore() {
        let input = frames([180, 150, 120, 90, 120, 150, 180]).map { frame in
            FormVideoFrame(time: frame.time, imageSize: frame.imageSize, keypoints: frame.keypoints.filter { $0.key != "leftShoulder" })
        }
        let report = ExerciseFormVideoAnalyzer().analyze(frames: input, duration: 2, exerciseID: "barbell-squat")
        #expect(report.repetitions.count == 1)
        #expect(report.averageScore == nil)
        #expect(report.repetitions[0].checkpoints.last?.minimumDegrees == nil)
        #expect(report.repetitions[0].checkpoints.last?.status == .unmeasurable)
    }

    @Test("Velocity requires both calibrated scale and a continuous tracked bar")
    func measuredVelocity() {
        let input = frames([180, 150, 120, 90, 120, 150, 180]).enumerated().map { index, frame in
            FormVideoFrame(time: frame.time, imageSize: frame.imageSize, keypoints: frame.keypoints,
                           barbellCenter: CGPoint(x: 0.5, y: 0.2 + Double(max(0, index - 3)) * 0.1))
        }
        let calibration = FormBarbellCalibration(region: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.2), diameterMeters: 0.4)
        let report = ExerciseFormVideoAnalyzer().analyze(frames: input, duration: 2, exerciseID: "barbell-squat", calibration: calibration)
        #expect(abs((report.meanAscentVelocity ?? 0) - 2) < 0.001)
        #expect(ExerciseFormVideoAnalyzer().analyze(frames: input, duration: 2, exerciseID: "barbell-squat").meanAscentVelocity == nil)
        #expect(calibration.metersPerPixel(imageSize: .zero) == nil)
    }

    @Test("Pixel aspect ratio and degenerate joints are handled explicitly")
    func aspectAndDegenerate() {
        let angle = ExerciseFormAnalyzer.angle2D(a: CGPoint(x: 0, y: 1), vertex: .zero, c: CGPoint(x: 1, y: 1), imageSize: CGSize(width: 2, height: 1))
        #expect(abs(angle - 63.4349488) < 0.001)
        #expect(ExerciseFormAnalyzer.angle2D(a: .zero, vertex: .zero, c: CGPoint(x: 1, y: 1)).isNaN)
    }

    @Test("Duplicate timestamps do not create extra repetitions")
    func duplicateTimes() {
        let input = frames([180, 150, 120, 90, 120, 150, 180])
        let report = ExerciseFormVideoAnalyzer().analyze(frames: input + input, duration: 2, exerciseID: "barbell-squat")
        #expect(report.repetitions.count == 1)
        #expect(report.frames.count == input.count)
    }
    @Test("Knee dip before lockout suggests push press and user selection wins")
    func kneeDipClassification() {
        let elbows: [Double] = [90, 110, 140, 160, 175, 150, 120, 90]
        let knees: [Double] = [180, 160, 145, 160, 180, 180, 180, 180]
        let input = elbows.indices.map { index in
            let elbow = elbows[index] * .pi / 180
            let knee = knees[index] * .pi / 180
            return FormVideoFrame(time: Double(index) * 0.1, imageSize: CGSize(width: 100, height: 100), keypoints: [
                "leftShoulder": CGPoint(x: 0.5, y: 0.55), "leftElbow": CGPoint(x: 0.5, y: 0.75),
                "leftWrist": CGPoint(x: 0.5 + 0.2 * sin(elbow), y: 0.75 - 0.2 * cos(elbow)),
                "leftHip": CGPoint(x: 0.5, y: 0.3), "leftKnee": CGPoint(x: 0.5, y: 0.15),
                "leftAnkle": CGPoint(x: 0.5 + 0.1 * sin(knee), y: 0.15 + 0.1 * cos(knee))
            ])
        }
        let analyzer = ExerciseFormVideoAnalyzer()
        let manual = analyzer.analyze(frames: input, duration: 1, exerciseID: "overhead-press")
        #expect(manual.exerciseID == "overhead-press")
        #expect(manual.suggestedExerciseID == "push-press")
        #expect(analyzer.analyze(frames: input, duration: 1, exerciseID: nil).exerciseID == "push-press")
        let strict = input.map { frame in
            var points = frame.keypoints
            points["leftAnkle"] = CGPoint(x: 0.5, y: 0.05)
            return FormVideoFrame(time: frame.time, imageSize: frame.imageSize, keypoints: points)
        }
        #expect(analyzer.analyze(frames: strict, duration: 1, exerciseID: nil).exerciseID == "overhead-press")
    }

    @Test("Unknown footage requires selection and reports round-trip without geometry overlays")
    func unknownAndRoundTrip() throws {
        let input = frames([180, 150, 120, 90, 120, 150, 180])
        let analyzer = ExerciseFormVideoAnalyzer()
        let unknown = analyzer.analyze(frames: input, duration: 1, exerciseID: nil)
        #expect(unknown.exerciseID == "unknown")
        #expect(unknown.repetitions.isEmpty)
        let calibration = FormBarbellCalibration(region: CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.4), diameterMeters: 0.45)
        let original = analyzer.analyze(frames: input, duration: 1, exerciseID: "barbell-squat", calibration: calibration)
        let copy = try JSONDecoder().decode(FormVideoReport.self, from: JSONEncoder().encode(original))
        #expect(copy.id == original.id)
        #expect(copy.frames.count == input.count)
        #expect(copy.calibration?.diameterMeters == 0.45)
        #expect(copy.repetitions.count == 1)
    }

    @Test("Deadlift follows the hip hinge while the knees remain nearly straight")
    func deadliftHipCycle() {
        let angles: [Double] = [70, 95, 130, 175, 140, 110, 70]
        let input = angles.enumerated().map { index, angle in
            let radians = angle * .pi / 180
            return FormVideoFrame(time: Double(index) * 0.15, imageSize: CGSize(width: 100, height: 100), keypoints: [
                "leftShoulder": CGPoint(x: 0.5 + 0.2 * sin(radians), y: 0.5 - 0.2 * cos(radians)),
                "leftHip": CGPoint(x: 0.5, y: 0.5), "leftKnee": CGPoint(x: 0.5, y: 0.3),
                "leftAnkle": CGPoint(x: 0.5, y: 0.1)
            ])
        }
        let report = ExerciseFormVideoAnalyzer().analyze(frames: input, duration: 1, exerciseID: "conventional-deadlift")
        #expect(report.repetitions.count == 1)
        #expect(report.repetitions[0].peak > report.repetitions[0].start)
    }

}
