import Foundation

/// Deterministic image-plane estimates. Missing observations never become measurements.
struct ExerciseFormVideoAnalyzer {
    func analyze(
        frames: [FormVideoFrame], duration: TimeInterval, exerciseID: String?,
        calibration: FormBarbellCalibration? = nil, id: UUID = UUID(), createdAt: Date = Date()
    ) -> FormVideoReport {
        if exerciseID == nil {
            let candidate = analyze(frames: frames, duration: duration, exerciseID: "overhead-press",
                                    calibration: calibration, id: id, createdAt: createdAt)
            let overhead = candidate.repetitions.allSatisfy { rep in
                guard let frame = candidate.frames.min(by: { abs($0.time - rep.peak) < abs($1.time - rep.peak) }),
                      let arm = ExerciseFormAnalyzer.jointPoints(["leftWrist", "leftShoulder", "leftElbow", "leftHip"], keypoints: frame.keypoints),
                      let alignment = ExerciseFormRule.overheadPress.checkpoints.last,
                      let degrees = Self.angle(alignment, in: frame) else { return false }
                return arm[0].y > arm[1].y && degrees >= 145
            }
            let selected = overhead && !candidate.repetitions.isEmpty ? candidate.suggestedExerciseID : nil
            return analyze(frames: frames, duration: duration, exerciseID: selected ?? "unknown",
                           calibration: calibration, id: id, createdAt: createdAt)
        }
        let exerciseID = exerciseID ?? "unknown"
        let duration = duration.isFinite ? max(0, duration) : 0
        // Oldest-first; discard duplicate timestamps so zero-time movement cannot count.
        var seen = Set<TimeInterval>()
        let frames = frames.filter { $0.time.isFinite && $0.time >= 0 && $0.time <= duration }
            .sorted { $0.time < $1.time }.filter { seen.insert($0.time).inserted }
        let rule = ExerciseFormRule.allBuiltIn.first { $0.exerciseID == exerciseID }
        let primary = rule?.checkpoints.first { $0.isPrimaryAngle }
        let angles = frames.map { frame in primary.flatMap { Self.angle($0, in: frame) } }
        var reps: [FormVideoRep] = []
        if let rule {
            var start: Int?
            var turn: Int?
            var lastValid: Int?
            for index in frames.indices {
                if Task.isCancelled { break }
                guard let angle = angles[index] else { continue }
                if let lastValid, frames[index].time - frames[lastValid].time > 0.6 {
                    start = nil
                    turn = nil
                }
                lastValid = index
                let atStart = rule.startsAtBottom ? angle <= rule.bottomThreshold : angle >= rule.lockoutThreshold
                let atTurn = rule.startsAtBottom ? angle >= rule.lockoutThreshold : angle <= rule.bottomThreshold
                guard let first = start else {
                    if atStart { start = index }
                    continue
                }
                if turn == nil {
                    if atTurn { turn = index }
                    else if atStart { start = index }
                } else if atStart, let turning = turn {
                    if frames[index].time - frames[first].time >= 0.4 {
                        reps.append(Self.rep(
                            frames: frames, angles: angles, rule: rule,
                            start: first, turn: turning, end: index,
                            number: reps.count + 1, calibration: calibration
                        ))
                    }
                    start = index
                    turn = nil
                }
            }
        }
        let scores = reps.compactMap(\.score)
        let velocities = reps.compactMap(\.meanVelocity)
        let peaks = reps.compactMap(\.peakVelocity)
        let loss: Double?
        if peaks.count >= 2, let best = peaks.max(), best > 0, let last = reps.last?.peakVelocity {
            loss = max(0, (best - last) / best * 100)
        } else { loss = nil }
        return FormVideoReport(
            id: id, createdAt: createdAt, exerciseID: exerciseID,
            suggestedExerciseID: Self.pressSuggestion(frames: frames, reps: reps, rule: rule),
            duration: duration, frames: frames, repetitions: reps,
            detectedFrameCount: frames.filter { frame in
                frame.keypoints.contains { Self.bodyJointNames.contains($0.key) && Self.validPoint($0.value) }
            }.count,
            averageScore: scores.isEmpty ? nil : scores.reduce(0, +) / scores.count,
            meanAscentVelocity: velocities.isEmpty ? nil : velocities.reduce(0, +) / Double(velocities.count),
            peakVelocityLossPercent: loss, calibration: calibration
        )
    }

    static func angle(_ checkpoint: FormCheckpoint, in frame: FormVideoFrame) -> Double? {
        guard frame.imageSize.width.isFinite, frame.imageSize.height.isFinite,
              frame.imageSize.width > 0, frame.imageSize.height > 0,
              let points = ExerciseFormAnalyzer.jointPoints(
                [checkpoint.jointA, checkpoint.jointVertex, checkpoint.jointC], keypoints: frame.keypoints
              ) else { return nil }
        let result = ExerciseFormAnalyzer.angle2D(a: points[0], vertex: points[1], c: points[2], imageSize: frame.imageSize)
        return result.isFinite ? result : nil
    }

    private static let bodyJointNames: Set<String> = [
        "nose", "neck", "root", "leftEye", "rightEye", "leftEar", "rightEar",
        "leftShoulder", "rightShoulder", "leftElbow", "rightElbow", "leftWrist", "rightWrist",
        "leftHip", "rightHip", "leftKnee", "rightKnee", "leftAnkle", "rightAnkle"
    ]

    private static func validPoint(_ point: CGPoint) -> Bool {
        point.x.isFinite && point.y.isFinite && (0...1).contains(point.x) && (0...1).contains(point.y)
    }

    private static func rep(
        frames: [FormVideoFrame], angles: [Double?], rule: ExerciseFormRule,
        start: Int, turn: Int, end: Int, number: Int, calibration: FormBarbellCalibration?
    ) -> FormVideoRep {
        let indices = Array(start...end)
        let valid = indices.filter { angles[$0] != nil }
        let coverage = Double(valid.count) / Double(indices.count)
        // Locate actual extrema within the threshold-confirmed cycle.
        let bottom = rule.startsAtBottom ? start : valid.min { angles[$0]! < angles[$1]! } ?? turn
        let peak = rule.startsAtBottom ? valid.max { angles[$0]! < angles[$1]! } ?? turn : end
        var checkpoints = rule.checkpoints.map { checkpoint in
            let relevant = indices.filter { index in
                let phase: ExercisePhase
                if rule.startsAtBottom {
                    phase = index == peak ? .lockout : (index < peak ? .ascent : .descent)
                } else {
                    phase = index == bottom ? .bottom : (index < bottom ? .descent : .ascent)
                }
                return checkpoint.activePhases.contains(phase)
            }
            let values = relevant.compactMap { angle(checkpoint, in: frames[$0]) }
            let sufficient = !relevant.isEmpty && Double(values.count) / Double(relevant.count) >= 0.7
            // Primary depth/extension is judged at the target, not while passing through it.
            let target = checkpoint.activePhases.contains(.lockout) ? peak : bottom
            let evaluated = checkpoint.isPrimaryAngle ? angle(checkpoint, in: frames[target]).map { [$0] } ?? [] : values
            let status = sufficient && !evaluated.isEmpty
                ? evaluated.map { checkpoint.evaluate(degrees: $0) }.max() ?? .unmeasurable
                : .unmeasurable
            return FormVideoCheckpoint(name: checkpoint.name, minimumDegrees: values.min(), maximumDegrees: values.max(), status: status)
        }
        if ["overhead-press", "push-press"].contains(rule.exerciseID) {
            checkpoints += pressMeasurements(frames: frames, start: start, peak: peak)
        }
        let scored = checkpoints.filter { $0.isScored != false }
        let measurable = scored.filter { $0.status != .unmeasurable }
        let score: Int? = coverage >= 0.7 && measurable.count == scored.count && !measurable.isEmpty
            ? measurable.reduce(0) { $0 + scoreValue($1.status) } / measurable.count : nil
        // Checkpoint phases above follow the rule's angular convention. Report timing
        // follows physical movement: elbow flexion raises the body during a pull-up.
        let isPullUp = rule.exerciseID == "pull-up"
        let physicalBottom = isPullUp ? start : bottom
        let physicalPeak = isPullUp ? bottom : peak
        let ascentStart = rule.startsAtBottom || isPullUp ? start : bottom
        let ascentEnd = rule.startsAtBottom || isPullUp ? physicalPeak : end
        let loweringDuration = rule.startsAtBottom || isPullUp
            ? frames[end].time - frames[physicalPeak].time
            : frames[bottom].time - frames[start].time
        let supportsBarbell = ["barbell-squat", "conventional-deadlift", "overhead-press", "push-press"].contains(rule.exerciseID)
        let velocity = supportsBarbell
            ? trackedVelocity(frames: frames, start: ascentStart, end: ascentEnd, calibration: calibration) : nil
        let range = valid.compactMap { angles[$0] }
        var holding: TimeInterval = 0
        if end > start {
            for index in (start + 1)...end {
                let dt = frames[index].time - frames[index - 1].time
                if let a = angles[index - 1], let b = angles[index], dt > 0, dt <= 0.6,
                   abs(b - a) / dt < 5 { holding += dt }
            }
        }
        return FormVideoRep(
            number: number, start: frames[start].time, bottom: frames[physicalBottom].time,
            peak: frames[physicalPeak].time, end: frames[end].time, score: score,
            loweringDuration: loweringDuration,
            raisingDuration: frames[ascentEnd].time - frames[ascentStart].time,
            holdingDuration: coverage >= 0.7 ? holding : nil,
            checkpoints: checkpoints, meanVelocity: velocity?.mean, peakVelocity: velocity?.peak,
            rangeOfMotionDegrees: range.count >= 3 ? (range.max()! - range.min()!) : nil, coverage: coverage
        )
    }

    private static func pressMeasurements(frames: [FormVideoFrame], start: Int, peak: Int) -> [FormVideoCheckpoint] {
        let samples = frames.filter { $0.time >= max(0, frames[start].time - 0.6) && $0.time <= frames[peak].time }
        let knee = ExerciseFormRule.barbellSquat.checkpoints[0]
        let knees = samples.compactMap { frame in angle(knee, in: frame).map { (frame: frame, degrees: $0) } }
        var dip: FormVideoFrame?
        var kneeDegrees: Double?
        if knees.count >= 3, Double(knees.count) / Double(samples.count) >= 0.7,
           let low = knees.min(by: { $0.degrees < $1.degrees }),
           let before = knees.first, let after = knees.last,
           low.frame.time < frames[peak].time, low.frame.time <= frames[start].time + 0.5,
           before.degrees - low.degrees >= 12, after.degrees - low.degrees >= 12 {
            dip = low.frame
            kneeDegrees = low.degrees
        }
        let torso = dip.flatMap { inclination(in: $0, from: "leftHip", to: "leftShoulder") }
        let elbow = angle(ExerciseFormRule.overheadPress.checkpoints[0], in: frames[peak])
        let arm = inclination(in: frames[peak], from: "leftShoulder", to: "leftWrist")
        return [
            measured("Knee Dip Angle", kneeDegrees),
            measured("Torso Inclination at Dip", torso),
            measured("Elbow Lockout Angle", elbow),
            measured("Overhead Arm Alignment", arm)
        ]
    }

    /// Absolute deviation from image vertical, in degrees (0 = vertically upright).
    /// Image-plane estimates do not imply a clinical or exercise-quality judgment.
    private static func inclination(in frame: FormVideoFrame, from: String, to: String) -> Double? {
        guard frame.imageSize.width.isFinite, frame.imageSize.height.isFinite,
              frame.imageSize.width > 0, frame.imageSize.height > 0,
              let points = ExerciseFormAnalyzer.jointPoints([from, to], keypoints: frame.keypoints) else { return nil }
        let dx = (points[1].x - points[0].x) * frame.imageSize.width
        let dy = (points[1].y - points[0].y) * frame.imageSize.height
        let length = hypot(dx, dy)
        guard length.isFinite, length > 0 else { return nil }
        return acos(max(-1, min(1, dy / length))) * 180 / .pi
    }

    private static func measured(_ name: String, _ value: Double?) -> FormVideoCheckpoint {
        FormVideoCheckpoint(name: name, minimumDegrees: value, maximumDegrees: value,
                            status: value == nil ? .unmeasurable : .normal, isScored: false)
    }

    private static func scoreValue(_ status: PostureStatus) -> Int {
        switch status {
        case .normal: 100
        case .caution: 60
        case .warning: 30
        case .unmeasurable: 0
        }
    }

    private static func trackedVelocity(
        frames: [FormVideoFrame], start: Int, end: Int, calibration: FormBarbellCalibration?
    ) -> (mean: Double, peak: Double)? {
        guard let calibration, end > start,
              let scale = calibration.metersPerPixel(imageSize: frames[start].imageSize) else { return nil }
        var distance = 0.0
        var elapsed = 0.0
        var peak = 0.0
        for index in (start + 1)...end {
            let previous = frames[index - 1]
            let current = frames[index]
            let dt = current.time - previous.time
            guard dt > 0, dt <= 0.6, current.imageSize.width == frames[start].imageSize.width, current.imageSize.height == frames[start].imageSize.height,
                  let a = previous.barbellCenter, let b = current.barbellCenter,
                  validPoint(a), validPoint(b) else { return nil }
            let displacement = max(0, b.y - a.y) * current.imageSize.height * scale
            distance += displacement
            elapsed += dt
            peak = max(peak, displacement / dt)
        }
        return elapsed > 0 ? (distance / elapsed, peak) : nil
    }

    private static func pressSuggestion(frames: [FormVideoFrame], reps: [FormVideoRep], rule: ExerciseFormRule?) -> String? {
        guard let rule, ["overhead-press", "push-press"].contains(rule.exerciseID), !reps.isEmpty,
              let knee = ExerciseFormRule.barbellSquat.checkpoints.first else { return nil }
        var observed = 0
        var dips = 0
        for rep in reps {
            let samples = frames.filter { $0.time >= max(0, rep.start - 0.6) && $0.time <= rep.peak }
            let knees = samples.compactMap { frame in angle(knee, in: frame).map { (frame.time, $0) } }
            guard knees.count >= 3, Double(knees.count) / Double(samples.count) >= 0.7 else { continue }
            observed += 1
            // A dip must precede arm lockout and recover while the press rises.
            if let low = knees.min(by: { $0.1 < $1.1 }),
               let before = knees.first, let after = knees.last,
               low.0 < rep.peak, low.0 <= rep.start + 0.5,
               before.1 - low.1 >= 12, after.1 - low.1 >= 12 { dips += 1 }
        }
        guard observed == reps.count else { return nil }
        return dips * 2 >= observed ? "push-press" : "overhead-press"
    }
}
