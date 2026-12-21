import Foundation
import Testing
@testable import DUNE

@Suite("ExerciseFormAnalyzer")
struct ExerciseFormAnalyzerTests {

    // MARK: - Helpers

    /// Generate keypoints simulating a standing position (knee ~170°).
    private func standingKeypoints() -> [(String, CGPoint)] {
        [
            ("leftHip", CGPoint(x: 0.5, y: 0.4)),
            ("leftKnee", CGPoint(x: 0.5, y: 0.6)),
            ("leftAnkle", CGPoint(x: 0.5, y: 0.8)),
            ("leftShoulder", CGPoint(x: 0.5, y: 0.2)),
            ("leftElbow", CGPoint(x: 0.5, y: 0.3)),
            ("leftWrist", CGPoint(x: 0.5, y: 0.35)),
            ("rightHip", CGPoint(x: 0.5, y: 0.4)),
            ("rightKnee", CGPoint(x: 0.5, y: 0.6)),
            ("rightAnkle", CGPoint(x: 0.5, y: 0.8)),
            ("rightShoulder", CGPoint(x: 0.5, y: 0.2)),
            ("nose", CGPoint(x: 0.5, y: 0.1)),
        ]
    }

    /// Generate keypoints simulating a parallel squat (knee 90°).
    private func squatBottomKeypoints() -> [(String, CGPoint)] {
        [
            ("leftHip", CGPoint(x: 0.5, y: 0.65)),       // Hip at knee height
            ("leftKnee", CGPoint(x: 0.55, y: 0.65)),     // Knee forward
            ("leftAnkle", CGPoint(x: 0.55, y: 0.8)),
            ("leftShoulder", CGPoint(x: 0.48, y: 0.35)),
            ("leftElbow", CGPoint(x: 0.48, y: 0.45)),
            ("leftWrist", CGPoint(x: 0.48, y: 0.5)),
            ("rightHip", CGPoint(x: 0.5, y: 0.55)),
            ("rightKnee", CGPoint(x: 0.55, y: 0.65)),
            ("rightAnkle", CGPoint(x: 0.5, y: 0.8)),
            ("rightShoulder", CGPoint(x: 0.52, y: 0.35)),
            ("nose", CGPoint(x: 0.5, y: 0.25)),
        ]
    }

    /// Linearly interpolate between two keypoint sets.
    private func interpolate(
        from: [(String, CGPoint)],
        to: [(String, CGPoint)],
        t: Double
    ) -> [(String, CGPoint)] {
        let fromDict = Dictionary(from, uniquingKeysWith: { _, last in last })
        return to.map { (name, toPoint) in
            if let fromPoint = fromDict[name] {
                let x = fromPoint.x + (toPoint.x - fromPoint.x) * t
                let y = fromPoint.y + (toPoint.y - fromPoint.y) * t
                return (name, CGPoint(x: x, y: y))
            }
            return (name, toPoint)
        }
    }

    // MARK: - Tests

    @Test("Initial state is setup phase with 0 reps")
    func initialState() {
        let analyzer = ExerciseFormAnalyzer(rule: .barbellSquat)
        let state = analyzer.processFrame(keypoints: standingKeypoints())

        #expect(state.exerciseID == "barbell-squat")
        #expect(state.currentPhase == .setup)
        #expect(state.repCount == 0)
    }

    @Test("Checkpoint evaluation returns results for each checkpoint")
    func checkpointEvaluation() {
        let analyzer = ExerciseFormAnalyzer(rule: .barbellSquat)
        let state = analyzer.processFrame(keypoints: standingKeypoints())

        #expect(state.checkpointResults.count == ExerciseFormRule.barbellSquat.checkpoints.count)
        // All results should have a checkpoint name
        for result in state.checkpointResults {
            #expect(!result.checkpointName.isEmpty)
        }
    }

    @Test("Inactive checkpoints are flagged outside their active phases")
    func inactiveCheckpointsAreFlagged() {
        let analyzer = ExerciseFormAnalyzer(rule: .barbellSquat)
        let state = analyzer.processFrame(keypoints: standingKeypoints())

        #expect(state.currentPhase == .setup)
        #expect(state.checkpointResults.allSatisfy { $0.isActivePhase == false })
    }

    @Test("Missing keypoints produce unmeasurable status")
    func missingKeypoints() {
        let analyzer = ExerciseFormAnalyzer(rule: .barbellSquat)
        // Only provide nose — all joint triplets will be incomplete
        let state = analyzer.processFrame(keypoints: [("nose", CGPoint(x: 0.5, y: 0.1))])

        for result in state.checkpointResults {
            #expect(result.status == .unmeasurable)
        }
    }

    @Test("Phase transitions through full squat cycle")
    func squatPhaseCycle() {
        let analyzer = ExerciseFormAnalyzer(rule: .barbellSquat)
        let standing = standingKeypoints()
        let bottom = squatBottomKeypoints()

        // Initial frames at standing
        for _ in 0..<10 {
            _ = analyzer.processFrame(keypoints: standing)
        }

        // Descent: interpolate from standing to bottom
        var lastState: ExerciseFormState?
        for i in 0..<20 {
            let t = Double(i) / 19.0
            let kp = interpolate(from: standing, to: bottom, t: t)
            lastState = analyzer.processFrame(keypoints: kp)
        }

        // At bottom
        for _ in 0..<5 {
            lastState = analyzer.processFrame(keypoints: bottom)
        }

        // Ascent: interpolate from bottom back to standing
        for i in 0..<20 {
            let t = Double(i) / 19.0
            let kp = interpolate(from: bottom, to: standing, t: t)
            lastState = analyzer.processFrame(keypoints: kp)
        }

        // Final standing frames
        for _ in 0..<10 {
            lastState = analyzer.processFrame(keypoints: standing)
        }

        #expect(lastState != nil)
        #expect(lastState!.repCount == 1)
    }

    @Test("Rep count increases after complete cycle")
    func repCounting() {
        let analyzer = ExerciseFormAnalyzer(rule: .barbellSquat)
        let standing = standingKeypoints()
        let bottom = squatBottomKeypoints()

        // Warm up with standing frames
        for _ in 0..<10 {
            _ = analyzer.processFrame(keypoints: standing)
        }

        // Do 2 complete cycles
        for _ in 0..<2 {
            // Descent
            for i in 0..<20 {
                let t = Double(i) / 19.0
                _ = analyzer.processFrame(keypoints: interpolate(from: standing, to: bottom, t: t))
            }
            // Hold bottom
            for _ in 0..<5 {
                _ = analyzer.processFrame(keypoints: bottom)
            }
            // Ascent
            for i in 0..<20 {
                let t = Double(i) / 19.0
                _ = analyzer.processFrame(keypoints: interpolate(from: bottom, to: standing, t: t))
            }
            // Hold top
            for _ in 0..<10 {
                _ = analyzer.processFrame(keypoints: standing)
            }
        }

        let finalState = analyzer.processFrame(keypoints: standing)
        #expect(finalState.repCount == 2)
    }

    @Test("Reset clears all state")
    func resetState() {
        let analyzer = ExerciseFormAnalyzer(rule: .barbellSquat)

        // Process some frames
        for _ in 0..<10 {
            _ = analyzer.processFrame(keypoints: standingKeypoints())
        }

        analyzer.reset()
        let state = analyzer.processFrame(keypoints: standingKeypoints())

        #expect(state.currentPhase == .setup)
        #expect(state.repCount == 0)
        #expect(state.currentRepScore == 0)
    }

    @Test("angle2D computes correct angle for known geometry")
    func angle2DCalculation() {
        // Right angle: a=(0,1), vertex=(0,0), c=(1,0) → 90°
        let degrees = ExerciseFormAnalyzer.angle2D(
            a: CGPoint(x: 0, y: 1),
            vertex: .zero,
            c: CGPoint(x: 1, y: 0)
        )
        #expect(abs(degrees - 90.0) < 0.1)

        // Straight line: a=(0,0), vertex=(0.5,0), c=(1,0) → 180°
        let straight = ExerciseFormAnalyzer.angle2D(
            a: CGPoint(x: 0, y: 0),
            vertex: CGPoint(x: 0.5, y: 0),
            c: CGPoint(x: 1, y: 0)
        )
        #expect(abs(straight - 180.0) < 0.1)
    }

    @Test("FormCheckpoint evaluates degrees correctly")
    func checkpointEvaluation_degrees() {
        let checkpoint = FormCheckpoint(
            name: "TestAngle",
            jointA: "a", jointVertex: "v", jointC: "c",
            passRange: 60...100,
            cautionRange: 50...120,
            activePhases: [.descent, .bottom],
            isPrimaryAngle: false
        )

        #expect(checkpoint.evaluate(degrees: 80) == .normal)    // In pass range
        #expect(checkpoint.evaluate(degrees: 55) == .caution)   // In caution but not pass
        #expect(checkpoint.evaluate(degrees: 110) == .caution)  // In caution but not pass
        #expect(checkpoint.evaluate(degrees: 40) == .warning)   // Outside caution
        #expect(checkpoint.evaluate(degrees: 130) == .warning)  // Outside caution
        #expect(checkpoint.evaluate(degrees: Double.nan) == .unmeasurable)
    }

    @Test("Overhead press uses elbow angle for phase detection")
    func overheadPressCheckpoints() {
        let analyzer = ExerciseFormAnalyzer(rule: .overheadPress)
        let state = analyzer.processFrame(keypoints: standingKeypoints())

        #expect(state.exerciseID == "overhead-press")
        #expect(state.checkpointResults.count == ExerciseFormRule.overheadPress.checkpoints.count)
    }

    @Test("Empty keypoints array produces all unmeasurable")
    func emptyKeypoints() {
        let analyzer = ExerciseFormAnalyzer(rule: .barbellSquat)
        let state = analyzer.processFrame(keypoints: [])

        for result in state.checkpointResults {
            #expect(result.status == .unmeasurable)
        }
        #expect(state.currentPhase == .setup)
    }

    @Test("All built-in rules have at least one primary angle")
    func builtInRulesHavePrimaryAngle() {
        for rule in ExerciseFormRule.allBuiltIn {
            let hasPrimary = rule.checkpoints.contains { $0.isPrimaryAngle }
            #expect(hasPrimary, "Rule \(rule.exerciseID) must have a primary angle checkpoint")
        }
    }
    @Test("Timestamp-based counting is stable across capture rates", arguments: [15, 30, 60])
    func timeBasedCycles(fps: Int) {
        let analyzer = ExerciseFormAnalyzer(rule: .barbellSquat)
        var state = analyzer.processFrame(keypoints: standingKeypoints(), timestamp: 0)
        for index in 1...(4 * fps) {
            let time = Double(index) / Double(fps)
            let phaseTime = time.truncatingRemainder(dividingBy: 2)
            let amount = phaseTime <= 1 ? phaseTime : 2 - phaseTime
            let points = interpolate(from: standingKeypoints(), to: squatBottomKeypoints(), t: amount)
            state = analyzer.processFrame(keypoints: points, timestamp: time)
        }
        #expect(state.repCount == 2)
        let repeated = analyzer.processFrame(keypoints: standingKeypoints(), timestamp: 4)
        #expect(repeated.repCount == 2)
    }

    @Test("Live right-side squat counts a complete repetition")
    func rightSideCycle() {
        let analyzer = ExerciseFormAnalyzer(rule: .barbellSquat)
        var state: ExerciseFormState?
        for index in 0...60 {
            let t = Double(index) / 30
            let amount = t <= 1 ? t : 2 - t
            let points = interpolate(from: standingKeypoints(), to: squatBottomKeypoints(), t: amount)
                .filter { $0.0.hasPrefix("left") }
                .map { ("right" + $0.0.dropFirst(4), $0.1) }
            state = analyzer.processFrame(keypoints: points, timestamp: t)
        }
        #expect(state?.repCount == 1)
    }

}
