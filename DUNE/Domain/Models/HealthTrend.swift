import Foundation

/// Units match daily chart data: minutes, milliseconds, bpm, steps and kilograms.
enum HealthTrendMetric: String, Codable, CaseIterable, Sendable {
    case sleep, hrv, restingHeartRate, steps, weight

    init?(category: HealthMetric.Category) {
        switch category {
        case .sleep: self = .sleep
        case .hrv: self = .hrv
        case .rhr: self = .restingHeartRate
        case .steps: self = .steps
        case .weight: self = .weight
        default: return nil
        }
    }

    var category: HealthMetric.Category {
        switch self {
        case .sleep: .sleep
        case .hrv: .hrv
        case .restingHeartRate: .rhr
        case .steps: .steps
        case .weight: .weight
        }
    }

    var threshold: Double {
        switch self {
        case .sleep: 30
        case .hrv: 5
        case .restingHeartRate: 3
        case .steps: 1_000
        case .weight: 0.5
        }
    }

    func isValid(_ value: Double) -> Bool {
        guard value.isFinite else { return false }
        switch self {
        case .sleep: return value > 0 && value <= 1_440
        case .hrv, .weight: return value > 0 && value <= 500
        case .restingHeartRate: return (20...300).contains(value)
        case .steps: return (0...200_000).contains(value)
        }
    }
}

enum HealthTrendDirection: String, Codable, Sendable {
    case increase, decrease
}

struct HealthTrendDay: Sendable, Equatable {
    let date: Date
    let value: Double
}

struct HealthTrendComparison: Sendable, Equatable {
    let metric: HealthTrendMetric
    /// Start of the first excluded day. All compared days have completed.
    let referenceDate: Date
    let baselineInterval: DateInterval
    let recentInterval: DateInterval
    let baselineCount: Int
    let recentCount: Int
    let baselineAverage: Double?
    let recentAverage: Double?
    /// Non-nil only when both coverage and change criteria pass.
    let direction: HealthTrendDirection?

    var isReady: Bool { baselineCount >= 14 && recentCount == 5 }
    var delta: Double? {
        guard isReady, let baselineAverage, let recentAverage else { return nil }
        return recentAverage - baselineAverage
    }
}
