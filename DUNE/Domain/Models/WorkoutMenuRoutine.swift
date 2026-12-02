import Foundation

/// Prescriptions contain intended work. Recorded duration, machine level and sets come from the session.
enum WorkoutMenuRoutine: String, CaseIterable, Codable, Sendable, Identifiable {
    case walk5, run15, stair20, stair25, strength30, run40, strength45, run60
    case lowerBody30

    var id: Self { self }

    var minutes: Int {
        switch self {
        case .walk5: 5
        case .run15: 15
        case .stair20: 20
        case .stair25: 25
        case .strength30, .lowerBody30: 30
        case .run40: 40
        case .strength45: 45
        case .run60: 60
        }
    }

    var title: String {
        switch self {
        case .walk5: String(localized: "Easy walk")
        case .run15: String(localized: "Easy run")
        case .run40, .run60: String(localized: "Endurance run")
        case .stair20, .stair25: String(localized: "Stair intervals")
        case .strength30: String(localized: "Full-body strength")
        case .strength45, .lowerBody30: String(localized: "Lower-body strength")
        }
    }

    var exerciseIDs: [String] {
        switch self {
        case .walk5: ["walking"]
        case .run15, .run40, .run60: ["running"]
        case .stair20, .stair25: ["stair-climber"]
        case .strength45, .lowerBody30: ["bodyweight-squat", "walking-lunge", "glute-bridge", "calf-raise"]
        case .strength30: ["bodyweight-squat", "push-up", "glute-bridge", "crunch"]
        }
    }

    var setsPerExercise: Int? {
        switch self {
        case .strength45: 3
        case .strength30, .lowerBody30: 2
        default: nil
        }
    }

    var lighterAlternative: Self? {
        switch self {
        case .strength45: .lowerBody30
        case .stair25: .stair20
        case .run60: .run40
        case .run40: .run15
        case .run15, .stair20, .strength30, .lowerBody30: .walk5
        case .walk5: nil
        }
    }

    var stairProgram: StairIntervalProgram? {
        switch self {
        case .stair20: .twentyMinutes
        case .stair25: .twentyFiveMinutes
        default: nil
        }
    }

    static func parseMinutes(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.utf8.allSatisfy({ (48...57).contains($0) }),
              let value = Int(trimmed), value > 0 else { return nil }
        return value
    }

    static func fitting(minutes: Int) -> [Self] {
        // The shortened lower-body prescription is offered when reviewing the regular session.
        allCases.filter { $0 != .lowerBody30 && $0.minutes <= minutes }.sorted { $0.minutes > $1.minutes }
    }
}

enum StairIntervalProgram: Int, Codable, Sendable {
    case twentyMinutes = 4
    case twentyFiveMinutes = 5

    var durationSeconds: Int { rawValue * 5 * 60 }

    /// Use active session time so pausing never consumes the next interval.
    func phase(at elapsed: TimeInterval) -> StairIntervalPhase? {
        guard elapsed.isFinite, elapsed >= 0, elapsed < Double(durationSeconds) else { return nil }
        let seconds = Int(elapsed)
        let bookend = 60 * rawValue
        let middle = seconds - bookend
        if middle < 0 {
            return StairIntervalPhase(kind: .warmUp, index: 0, remainingSeconds: -middle)
        }
        let cycle = middle / 180
        if cycle >= rawValue {
            return StairIntervalPhase(kind: .coolDown, index: rawValue * 2 + 1, remainingSeconds: durationSeconds - seconds)
        }
        let offset = middle % 180
        if offset < 120 {
            return StairIntervalPhase(kind: .work, index: cycle * 2 + 1, remainingSeconds: 120 - offset)
        }
        return StairIntervalPhase(kind: .recovery, index: cycle * 2 + 2, remainingSeconds: 180 - offset)
    }
}

struct StairIntervalPhase: Equatable, Sendable {
    enum Kind: Equatable, Sendable { case warmUp, work, recovery, coolDown }

    let kind: Kind
    let index: Int
    let remainingSeconds: Int

    var targetLevel: Int {
        switch kind {
        case .warmUp, .coolDown: 3
        case .work: 7
        case .recovery: 4
        }
    }

    var title: String {
        switch kind {
        case .warmUp: String(localized: "Warm-up")
        case .work: String(localized: "Work interval")
        case .recovery: String(localized: "Recovery")
        case .coolDown: String(localized: "Cool-down")
        }
    }
}
