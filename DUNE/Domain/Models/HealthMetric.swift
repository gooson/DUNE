import Foundation

struct HealthMetric: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let value: Double
    let unit: String
    let change: Double?
    let date: Date
    let category: Category
    var isHistorical: Bool = false
    var iconOverride: String? = nil
    var workoutTypeKey: String? = nil

    enum Category: String, Sendable, CaseIterable {
        case hrv
        case rhr
        case heartRate
        case sleep
        case exercise
        case steps
        case weight
        case bmi
        case bodyFat
        case leanBodyMass
        case spo2
        case respiratoryRate
        case vo2Max
        case heartRateRecovery
        case wristTemperature
        case breathingDisturbances
    }

    var changeSignificance: Double {
        guard let change else { return 0 }
        return abs(change)
    }
}

struct SleepStage: Sendable {
    let stage: Stage
    let duration: TimeInterval
    let startDate: Date
    let endDate: Date
    /// The HealthKit source whose interval was retained after deduplication.
    let sourceName: String?

    init(
        stage: Stage,
        duration: TimeInterval,
        startDate: Date,
        endDate: Date,
        sourceName: String? = nil
    ) {
        self.stage = stage
        self.duration = duration
        self.startDate = startDate
        self.endDate = endDate
        self.sourceName = sourceName
    }

    enum Stage: String, Sendable {
        case awake
        case core
        case deep
        case rem
        case unspecified
    }
}

/// Summarized sleep data for recovery modifier computation.
struct SleepSummary: Sendable {
    /// Total sleep duration in minutes (excludes awake time).
    let totalSleepMinutes: Double
    /// Deep sleep proportion (0.0...1.0) of total sleep.
    let deepSleepRatio: Double
    /// REM sleep proportion (0.0...1.0) of total sleep.
    let remSleepRatio: Double
    /// The date this sleep data corresponds to.
    let date: Date
}

extension SleepSummary {
    init?(stages: [SleepStage], date: Date) {
        let asleep = stages.filter { $0.stage != .awake }
        let totalSeconds = asleep.reduce(0.0) { $0 + $1.duration }
        guard totalSeconds.isFinite, totalSeconds > 0, totalSeconds <= 86400 else { return nil }

        let deepSeconds = asleep.filter { $0.stage == .deep }.reduce(0.0) { $0 + $1.duration }
        let remSeconds = asleep.filter { $0.stage == .rem }.reduce(0.0) { $0 + $1.duration }
        self.init(
            totalSleepMinutes: totalSeconds / 60,
            deepSleepRatio: min(1, deepSeconds / totalSeconds),
            remSleepRatio: min(1, remSeconds / totalSeconds),
            date: date
        )
    }
}

struct HRVSample: Sendable {
    let value: Double
    let date: Date
}

/// Heart rate sample point for workout timeline chart.
struct HeartRateSample: Sendable {
    let bpm: Double
    let date: Date
}

/// Aggregated heart rate data for a workout session.
struct HeartRateSummary: Sendable {
    let average: Double
    let max: Double
    let min: Double
    let samples: [HeartRateSample]

    var isEmpty: Bool { samples.isEmpty }
}

/// Heart rate recovery result computed from post-workout HR samples.
struct HeartRateRecovery: Sendable {
    /// Peak HR at or near workout end (bpm).
    let peakHR: Double
    /// HR measured ~60 seconds after workout end (bpm).
    let recoveryHR: Double
    /// HRR₁ = peakHR - recoveryHR (bpm).
    var hrr1: Double { peakHR - recoveryHR }

    enum Rating: Sendable {
        case low      // < 12 bpm
        case normal   // 12-20 bpm
        case good     // > 20 bpm

        var displayName: String {
            switch self {
            case .low: String(localized: "Low")
            case .normal: String(localized: "Normal")
            case .good: String(localized: "Good")
            }
        }
    }

    var rating: Rating {
        if hrr1 < 12 { return .low }
        if hrr1 > 20 { return .good }
        return .normal
    }
}

struct WorkoutSummary: Identifiable, Codable, Sendable {
    var peerDisplayTitle: String? = nil
    let id: String
    let type: String
    let activityType: WorkoutActivityType
    let duration: TimeInterval
    let calories: Double?
    let distance: Double?
    let date: Date
    /// Whether this workout was created by this app (resolved at Data layer from HealthKit source metadata).
    let isFromThisApp: Bool
    /// Present only when Apple Health metadata confirms a GymKit workout.
    let isGymKitWorkout: Bool?
    /// Completed sets saved by the DUNE workout writer on the originating device.
    let strengthArchive: WorkoutStrengthArchive?

    // MARK: - Rich data (populated from HKWorkout statistics/metadata)

    let heartRateAvg: Double?
    let heartRateMax: Double?
    let heartRateMin: Double?
    let heartRateZoneSeconds: [TimeInterval]?
    let endedAt: Date?
    let workoutSourceName: String?
    let averagePace: Double?        // seconds per kilometer (running/walking)
    let averageSpeed: Double?       // meters per second (cycling etc.)
    let elevationAscended: Double?  // meters
    let treadmillIncline: TreadmillIncline?
    let weatherTemperature: Double? // celsius
    let weatherCondition: Int?      // HKWeatherCondition rawValue
    let weatherHumidity: Double?    // 0-100 percent
    let isIndoor: Bool?
    let effortScore: Double?        // 1-10 (user-rated or estimated)
    /// Fallback fetched only for the Today workout load estimate.
    var dailyLoadEffortScore: Double? = nil
    let stepCount: Double?
    let flightsClimbed: Double?     // floors (from barometric altimeter)

    // MARK: - Achievement flags (set by PR/milestone detection)

    var milestoneDistance: MilestoneDistance?
    var isPersonalRecord: Bool
    var personalRecordTypes: [PersonalRecordType]

    init(
        id: String, type: String, activityType: WorkoutActivityType = .other,
        duration: TimeInterval,
        calories: Double?, distance: Double?, date: Date,
        isFromThisApp: Bool = false,
        isGymKitWorkout: Bool? = nil,
        strengthArchive: WorkoutStrengthArchive? = nil,
        heartRateAvg: Double? = nil, heartRateMax: Double? = nil, heartRateMin: Double? = nil,
        heartRateZoneSeconds: [TimeInterval]? = nil, endedAt: Date? = nil,
        workoutSourceName: String? = nil,
        averagePace: Double? = nil, averageSpeed: Double? = nil,
        elevationAscended: Double? = nil,
        treadmillIncline: TreadmillIncline? = nil,
        weatherTemperature: Double? = nil, weatherCondition: Int? = nil,
        weatherHumidity: Double? = nil,
        isIndoor: Bool? = nil,
        effortScore: Double? = nil,
        stepCount: Double? = nil,
        flightsClimbed: Double? = nil,
        milestoneDistance: MilestoneDistance? = nil,
        isPersonalRecord: Bool = false,
        personalRecordTypes: [PersonalRecordType] = []
    ) {
        self.id = id
        self.type = type
        self.activityType = activityType
        self.duration = duration
        self.calories = calories
        self.distance = distance
        self.date = date
        self.strengthArchive = strengthArchive
        self.isFromThisApp = isFromThisApp
        self.isGymKitWorkout = isGymKitWorkout
        self.heartRateAvg = heartRateAvg
        self.heartRateMax = heartRateMax
        self.heartRateMin = heartRateMin
        self.heartRateZoneSeconds = heartRateZoneSeconds
        self.endedAt = endedAt
        self.workoutSourceName = workoutSourceName
        self.averagePace = averagePace
        self.averageSpeed = averageSpeed
        self.elevationAscended = elevationAscended
        self.treadmillIncline = treadmillIncline
        self.weatherTemperature = weatherTemperature
        self.weatherCondition = weatherCondition
        self.weatherHumidity = weatherHumidity
        self.isIndoor = isIndoor
        self.effortScore = effortScore
        self.stepCount = stepCount
        self.flightsClimbed = flightsClimbed
        self.milestoneDistance = milestoneDistance
        self.isPersonalRecord = isPersonalRecord
        self.personalRecordTypes = personalRecordTypes
    }

    /// Whether this workout type primarily measures distance.
    var isDistanceBased: Bool {
        activityType.isDistanceBased
    }

    /// Whether the given lowercased workout type primarily measures distance (legacy).
    static func isDistanceBasedType(_ type: String) -> Bool {
        switch type {
        case "running", "cycling", "walking", "hiking", "swimming":
            return true
        default:
            return false
        }
    }
}
