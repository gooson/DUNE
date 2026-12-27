import Foundation

/// One uninterrupted choice of environment. Duration excludes pauses, distance is in meters.
struct CardioEnvironmentSegment: Codable, Equatable, Sendable {
    let isOutdoor: Bool
    let duration: TimeInterval
    let distanceMeters: Double
    let hasRoute: Bool
    let incline: TreadmillIncline?
    let estimatedMeters: Double

    var isValid: Bool {
        duration > 0 && duration <= 604_800
            && (0...500_000).contains(distanceMeters)
            && (0...distanceMeters).contains(estimatedMeters)
            && (isOutdoor ? incline == nil : !hasRoute)
    }
}

/// Separate envelope so legacy machine level arrays and single indoor profiles still decode as before.
struct CardioEnvironmentHistory: Codable, Sendable {
    let segments: [CardioEnvironmentSegment]

    static func validated(_ segments: [CardioEnvironmentSegment]) -> Self? {
        guard segments.count > 1, segments.allSatisfy(\.isValid),
              segments.contains(where: \.isOutdoor), segments.contains(where: { !$0.isOutdoor }),
              segments.reduce(0, { $0 + $1.duration }) <= 604_800,
              segments.reduce(0, { $0 + $1.distanceMeters }) <= 500_000 else { return nil }
        return Self(segments: segments)
    }
}

/// All boundaries use the same cumulative active-time and distance clocks as the session totals.
struct CardioEnvironmentTimeline: Codable, Sendable {
    private(set) var isOutdoor: Bool
    private(set) var pending = false
    private(set) var completed: [CardioEnvironmentSegment] = []

    init(isOutdoor: Bool) {
        self.isOutdoor = isOutdoor
    }

    var completedSeconds: TimeInterval { completed.reduce(0) { $0 + $1.duration } }
    var completedMeters: Double { completed.reduce(0) { $0 + $1.distanceMeters } }

    mutating func togglePending() { pending.toggle() }

    mutating func switchNow(
        elapsed: TimeInterval, distanceMeters: Double, hasRoute: Bool = false,
        incline: TreadmillIncline? = nil, estimatedMeters: Double = 0
    ) {
        guard elapsed.isFinite, distanceMeters.isFinite, elapsed >= completedSeconds,
              distanceMeters >= 0 else { return }
        completed = segments(
            elapsed: elapsed, distanceMeters: distanceMeters, hasRoute: hasRoute,
            incline: incline, estimatedMeters: estimatedMeters
        )
        isOutdoor.toggle()
        pending = false
    }

    func segments(
        elapsed: TimeInterval, distanceMeters: Double, hasRoute: Bool = false,
        incline: TreadmillIncline? = nil, estimatedMeters: Double = 0
    ) -> [CardioEnvironmentSegment] {
        guard elapsed.isFinite, distanceMeters.isFinite, estimatedMeters.isFinite else { return completed }
        let distance = max(0, distanceMeters - completedMeters)
        let current = CardioEnvironmentSegment(
            isOutdoor: isOutdoor, duration: elapsed - completedSeconds, distanceMeters: distance,
            hasRoute: isOutdoor && hasRoute, incline: isOutdoor ? nil : incline,
            estimatedMeters: min(distance, max(0, estimatedMeters))
        )
        guard current.isValid else { return completed }
        return completed + [current]
    }
}
