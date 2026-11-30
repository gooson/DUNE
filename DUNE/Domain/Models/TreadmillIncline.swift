import Foundation

extension WorkoutActivityType {
    var supportsTreadmillIncline: Bool { self == .walking || self == .running }
}

struct TreadmillInclineChange: Codable, Equatable, Sendable {
    let elapsedSeconds: TimeInterval
    let percent: Double

    var isValid: Bool {
        (0...604_800).contains(elapsedSeconds) && TreadmillIncline.percentRange.contains(percent)
    }
}

struct TreadmillIncline: Codable, Equatable, Sendable {
    static let percentRange: ClosedRange<Double> = 0...40
    static let step = 0.5
    static let metadataKey = "com.dune.workout.treadmillIncline"
    static let defaultBodyMassKg = 70.0

    let changes: [TreadmillInclineChange]
    let estimatedActiveCalories: Double?

    init?(changes: [TreadmillInclineChange], estimatedActiveCalories: Double?) {
        guard !changes.isEmpty, changes.allSatisfy(\.isValid),
              zip(changes, changes.dropFirst()).allSatisfy({ $0.elapsedSeconds < $1.elapsedSeconds })
        else { return nil }
        self.changes = changes
        self.estimatedActiveCalories = estimatedActiveCalories.flatMap { (0..<10_000).contains($0) ? $0 : nil }
    }

    func averagePercent(duration: TimeInterval) -> Double? {
        guard duration.isFinite, duration > 0 else { return nil }
        let weighted = changes.indices.reduce(0.0) { sum, index in
            let change = changes[index]
            let next = changes.indices.contains(index + 1) ? changes[index + 1].elapsedSeconds : duration
            return sum + change.percent * max(0, min(next, duration) - change.elapsedSeconds)
        }
        return weighted / duration
    }

    var maximumPercent: Double { changes.map(\.percent).max() ?? 0 }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let changes = try values.decode([TreadmillInclineChange].self, forKey: .changes)
        let calories = try values.decodeIfPresent(Double.self, forKey: .estimatedActiveCalories)
        guard let incline = Self(changes: changes, estimatedActiveCalories: calories) else {
            throw DecodingError.dataCorruptedError(forKey: .changes, in: values, debugDescription: "Invalid treadmill grade history")
        }
        self = incline
    }

    static func formattedPercent(_ percent: Double) -> String {
        (percent / 100).formatted(.percent.precision(.fractionLength(0...1)))
    }

    func encodedMetadata() -> String? {
        guard let data = try? JSONEncoder().encode(self), data.count < 32_000 else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    static func read(from metadata: [String: Any]?, isDUNEWorkout: Bool) -> Self? {
        guard isDUNEWorkout, let value = metadata?[metadataKey] as? String, value.utf8.count < 32_000 else { return nil }
        return try? JSONDecoder().decode(Self.self, from: Data(value.utf8))
    }
}

/// Applies grade changes to cumulative distance samples on an active-time clock.
/// A batched distance sample is distributed by time across the grades it spans.
struct TreadmillInclineTracker: Codable, Sendable {
    private(set) var changes: [TreadmillInclineChange] = []
    private(set) var ascentMeters: Double = 0
    private var measuredMeters: Double = 0
    private var gradeDistance: Double = 0
    private var lastDistanceMeters: Double = 0
    private var lastSampleElapsed: TimeInterval = 0
    private var lastSampleWallElapsed: TimeInterval?

    var percent: Double? { changes.last?.percent }

    @discardableResult
    mutating func setPercent(_ percent: Double, elapsed: TimeInterval) -> Bool {
        let change = TreadmillInclineChange(elapsedSeconds: elapsed, percent: percent)
        guard change.isValid, percent != self.percent,
              elapsed >= (changes.last?.elapsedSeconds ?? 0) else { return false }
        if changes.last?.elapsedSeconds == elapsed {
            changes[changes.count - 1] = change
        } else {
            changes.append(change)
        }
        return true
    }

    /// Reset the sensor baseline at pause/resume without counting the paused interval.
    mutating func rebase(distanceMeters: Double, elapsed: TimeInterval) {
        guard (0..<500_000).contains(distanceMeters), (lastSampleElapsed...604_800).contains(elapsed) else { return }
        lastDistanceMeters = distanceMeters
        lastSampleElapsed = elapsed
        lastSampleWallElapsed = nil
    }

    mutating func recordDistance(_ distanceMeters: Double, elapsed: TimeInterval, wallElapsed: TimeInterval? = nil) {
        guard (0..<500_000).contains(distanceMeters), (lastSampleElapsed...604_800).contains(elapsed),
              distanceMeters >= lastDistanceMeters else { return }
        let delta = distanceMeters - lastDistanceMeters
        let interval = elapsed - lastSampleElapsed
        let activeDistance: Double
        if let wallElapsed {
            let wallInterval = wallElapsed - (lastSampleWallElapsed ?? 0)
            guard wallInterval.isFinite, wallInterval > 0 else { return }
            // Core Motion batches cumulative distance across pauses. Attribute only the active-time share.
            activeDistance = delta * min(1, interval / wallInterval)
        } else {
            guard interval > 0, delta > 0 else { return }
            activeDistance = delta
        }

        var end = elapsed
        if activeDistance > 0 {
            for change in changes.reversed() where change.elapsedSeconds < elapsed {
                let start = max(change.elapsedSeconds, lastSampleElapsed)
                let meters = activeDistance * (end - start) / interval
                let grade = change.percent / 100
                gradeDistance += meters * grade
                // Belt distance is along the surface. Grade is rise / horizontal run.
                ascentMeters += meters * grade / sqrt(1 + grade * grade)
                end = start
                if end == lastSampleElapsed { break }
            }
            measuredMeters += activeDistance
        }
        rebase(distanceMeters: distanceMeters, elapsed: elapsed)
        lastSampleWallElapsed = wallElapsed
    }

    func estimatedActiveCalories(activity: WorkoutActivityType, bodyMassKg: Double) -> Double? {
        guard activity.supportsTreadmillIncline, !changes.isEmpty, measuredMeters > 0,
              (20...500).contains(bodyMassKg) else { return nil }
        // ACSM net oxygen cost: integrate speed × time as distance. Exclude resting VO₂.
        let isWalking = activity == .walking
        let oxygenMLPerKg = (isWalking ? 0.1 : 0.2) * measuredMeters + (isWalking ? 1.8 : 0.9) * gradeDistance
        let calories = oxygenMLPerKg * bodyMassKg * 0.005
        return (0..<10_000).contains(calories) ? calories : nil
    }

    func summary(activity: WorkoutActivityType, bodyMassKg: Double) -> TreadmillIncline? {
        TreadmillIncline(changes: changes, estimatedActiveCalories: estimatedActiveCalories(activity: activity, bodyMassKg: bodyMassKg))
    }
}
