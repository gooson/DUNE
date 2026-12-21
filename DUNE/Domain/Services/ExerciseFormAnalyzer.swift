import Foundation

/// Analyzes exercise form from 2D keypoints in realtime.
///
/// Pure geometry — no Vision, UI, or AVFoundation dependencies.
/// Designed to be called once per frame from `RealtimePoseTracker`.
/// - Note: Not inherently thread-safe. Caller (RealtimePoseTracker) must serialize access.
final class ExerciseFormAnalyzer: @unchecked Sendable {

    // MARK: - Configuration

    /// Number of consecutive frames in the same direction to confirm a phase transition.
    private static let phaseDebounceDuration: TimeInterval = 0.08

    // MARK: - State (caller must synchronize access)

    private let rule: ExerciseFormRule
    private var currentPhase: ExercisePhase = .setup
    private var repCount: Int = 0
    private var repScoreSum: Int = 0       // Running sum of completed rep scores
    private var currentRepScoreSum: Int = 0
    private var currentRepScoreCount: Int = 0

    // Phase detection state
    private var keypointCache: [String: CGPoint] = [:]
    private var previousPrimaryAngle: Double?
    private var directionSince: TimeInterval?
    private var direction: Int = 0
    private var previousTimestamp: TimeInterval?
    private var syntheticTime: TimeInterval = 0
    private var cycleStart: TimeInterval?
    private var reachedPeak = false
    private var reachedBottom: Bool = false

    // MARK: - Init

    init(rule: ExerciseFormRule) {
        self.rule = rule
    }

    // MARK: - Public API

    /// Process a single frame of 2D keypoints.
    /// Returns the updated form state.
    func processFrame(
        keypoints: [(String, CGPoint)], imageSize: CGSize = CGSize(width: 1, height: 1),
        timestamp: TimeInterval? = nil
    ) -> ExerciseFormState {
        syntheticTime += 1.0 / 30.0
        let time = timestamp ?? syntheticTime
        let advances = time.isFinite && (previousTimestamp == nil || time > previousTimestamp!)
        if let previousTimestamp, time - previousTimestamp > 0.6 {
            resetCycle()
        }
        keypointCache.removeAll(keepingCapacity: true)
        for (name, point) in keypoints { keypointCache[name] = point }
        let kp = keypointCache

        // Evaluate all checkpoints
        var results: [CheckpointResult] = []
        var primaryAngle: Double?

        for checkpoint in rule.checkpoints {
            let isActivePhase = checkpoint.activePhases.contains(currentPhase)
            guard let points = Self.jointPoints(
                [checkpoint.jointA, checkpoint.jointVertex, checkpoint.jointC], keypoints: kp
            ) else {
                results.append(CheckpointResult(
                    checkpointName: checkpoint.name,
                    isActivePhase: isActivePhase,
                    status: .unmeasurable,
                    currentDegrees: 0
                ))
                continue
            }

            let degrees = Self.angle2D(a: points[0], vertex: points[1], c: points[2], imageSize: imageSize)
            guard degrees.isFinite else {
                results.append(CheckpointResult(
                    checkpointName: checkpoint.name,
                    isActivePhase: isActivePhase,
                    status: .unmeasurable,
                    currentDegrees: 0
                ))
                continue
            }

            if checkpoint.isPrimaryAngle {
                primaryAngle = degrees
            }

            let status: PostureStatus
            if isActivePhase {
                status = checkpoint.evaluate(degrees: degrees)
            } else {
                // Preserve the measured angle while marking the checkpoint inactive
                // so downstream consumers do not treat it as evaluated feedback.
                status = .normal
            }

            results.append(CheckpointResult(
                checkpointName: checkpoint.name,
                isActivePhase: isActivePhase,
                status: status,
                currentDegrees: degrees
            ))
        }

        // Update phase based on primary angle
        if advances {
            if let angle = primaryAngle {
                updatePhase(primaryAngle: angle, time: time)
                previousTimestamp = time
            } else {
                resetCycle()
            }
        }
        // Evaluate the phase reached by this frame, not the previous frame.
        results = results.map { result in
            guard let checkpoint = rule.checkpoints.first(where: { $0.name == result.checkpointName }) else { return result }
            let active = checkpoint.activePhases.contains(currentPhase)
            return CheckpointResult(
                checkpointName: result.checkpointName, isActivePhase: active,
                status: result.status == .unmeasurable ? .unmeasurable : (active ? checkpoint.evaluate(degrees: result.currentDegrees) : .normal),
                currentDegrees: result.currentDegrees
            )
        }

        // Score the current frame's active checkpoints (O(1) lookup via checkpointsByName)
        let activeResults = results.filter { result in
            result.isActivePhase && result.status != .unmeasurable
        }
        if advances, !activeResults.isEmpty, cycleStart != nil {
            let frameScore = Self.scoreFromResults(activeResults)
            currentRepScoreSum += frameScore
            currentRepScoreCount += 1
        }

        let currentRepScore = currentRepScoreCount > 0
            ? currentRepScoreSum / currentRepScoreCount
            : 0

        let averageScore = repCount > 0
            ? repScoreSum / repCount
            : currentRepScore

        return ExerciseFormState(
            exerciseID: rule.exerciseID,
            currentPhase: currentPhase,
            checkpointResults: results,
            repCount: repCount,
            currentRepScore: currentRepScore,
            averageScore: averageScore
        )
    }

    /// Reset all state (e.g., when camera switches).
    func reset() {
        currentPhase = .setup
        repCount = 0
        repScoreSum = 0
        currentRepScoreSum = 0
        currentRepScoreCount = 0
        keypointCache.removeAll(keepingCapacity: true)
        previousPrimaryAngle = nil
        resetCycle()
        previousTimestamp = nil
        syntheticTime = 0
    }

    // MARK: - Phase Detection

    private func resetCycle() {
        currentPhase = .setup
        previousPrimaryAngle = nil
        directionSince = nil
        direction = 0
        cycleStart = nil
        reachedBottom = false
        reachedPeak = false
        currentRepScoreSum = 0
        currentRepScoreCount = 0
    }

    private func updatePhase(primaryAngle: Double, time: TimeInterval) {
        defer { previousPrimaryAngle = primaryAngle }
        if let previous = previousPrimaryAngle, let previousTimestamp {
            let rate = (primaryAngle - previous) / max(0.001, time - previousTimestamp)
            let nextDirection = rate > 5 ? 1 : (rate < -5 ? -1 : 0)
            if nextDirection != direction {
                direction = nextDirection
                directionSince = previousTimestamp
            }
        }
        let confirmed = directionSince.map { time - $0 >= Self.phaseDebounceDuration } ?? false
        if rule.startsAtBottom {
            if cycleStart == nil, primaryAngle <= rule.bottomThreshold {
                cycleStart = time
                currentPhase = .bottom
            }
            guard let cycleStart else { return }
            if !reachedPeak {
                if confirmed, direction > 0 { currentPhase = .ascent }
                if primaryAngle >= rule.lockoutThreshold {
                    reachedPeak = true
                    currentPhase = .lockout
                }
            } else {
                if confirmed, direction < 0 { currentPhase = .descent }
                if primaryAngle <= rule.bottomThreshold, time - cycleStart >= 0.4 {
                    finalizeRep()
                    self.cycleStart = time
                    reachedPeak = false
                    currentPhase = .bottom
                }
            }
        } else {
            switch currentPhase {
            case .setup, .lockout:
                if cycleStart == nil, primaryAngle >= rule.lockoutThreshold { cycleStart = time }
                if cycleStart != nil, primaryAngle < rule.descentThreshold, confirmed, direction < 0 {
                    currentPhase = primaryAngle <= rule.bottomThreshold ? .bottom : .descent
                    reachedBottom = primaryAngle <= rule.bottomThreshold
                }
            case .descent:
                if primaryAngle <= rule.bottomThreshold {
                    currentPhase = .bottom
                    reachedBottom = true
                }
            case .bottom:
                if confirmed, direction > 0 { currentPhase = .ascent }
            case .ascent:
                if primaryAngle >= rule.lockoutThreshold, reachedBottom,
                   let cycleStart, time - cycleStart >= 0.4 {
                    finalizeRep()
                    reachedBottom = false
                    self.cycleStart = time
                    currentPhase = .lockout
                }
            }
        }
    }

    private func finalizeRep() {
        repCount += 1
        let repScore = currentRepScoreCount > 0
            ? currentRepScoreSum / currentRepScoreCount
            : 0
        repScoreSum += repScore
        currentRepScoreSum = 0
        currentRepScoreCount = 0
    }

    // MARK: - Geometry

    /// Prefer one complete side; never assemble a joint tuple from mixed body sides.
    static func jointPoints(_ names: [String], keypoints: [String: CGPoint]) -> [CGPoint]? {
        let mirrored = names.map { name in
            if name.hasPrefix("left") { return "right" + name.dropFirst(4) }
            if name.hasPrefix("right") { return "left" + name.dropFirst(5) }
            return name
        }
        for candidate in [names, mirrored] {
            let points = candidate.compactMap { keypoints[$0] }
            if points.count == names.count,
               points.allSatisfy({ $0.x.isFinite && $0.y.isFinite && (0...1).contains($0.x) && (0...1).contains($0.y) }) {
                return points
            }
        }
        return nil
    }

    /// 2D angle in degrees at vertex formed by points a, vertex, c.
    static func angle2D(
        a: CGPoint, vertex: CGPoint, c: CGPoint,
        imageSize: CGSize = CGSize(width: 1, height: 1)
    ) -> Double {
        guard imageSize.width.isFinite, imageSize.height.isFinite,
              imageSize.width > 0, imageSize.height > 0,
              [a, vertex, c].allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else { return .nan }
        let ba = (dx: (a.x - vertex.x) * imageSize.width, dy: (a.y - vertex.y) * imageSize.height)
        let bc = (dx: (c.x - vertex.x) * imageSize.width, dy: (c.y - vertex.y) * imageSize.height)

        let dot = ba.dx * bc.dx + ba.dy * bc.dy
        let magA = sqrt(ba.dx * ba.dx + ba.dy * ba.dy)
        let magC = sqrt(bc.dx * bc.dx + bc.dy * bc.dy)
        guard magA > 0, magC > 0, magA.isFinite, magC.isFinite else { return .nan }

        let cosAngle = max(-1, min(1, dot / (magA * magC)))
        return acos(cosAngle) * (180.0 / .pi)
    }

    /// Score 0-100 from checkpoint evaluation results.
    private static func scoreFromResults(_ results: [CheckpointResult]) -> Int {
        guard !results.isEmpty else { return 0 }
        var total = 0
        for result in results {
            switch result.status {
            case .normal: total += 100
            case .caution: total += 60
            case .warning: total += 30
            case .unmeasurable: total += 0
            }
        }
        return total / results.count
    }
}
