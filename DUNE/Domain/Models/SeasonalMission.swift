import Foundation

/// Catalog translations also support maintenance validation. Runtime localization uses the app's String Catalog.
struct SeasonalMissionText: Codable, Hashable, Sendable {
    let en: String
    let ko: String
    let ja: String

    var localized: String { String(localized: String.LocalizationValue(en)) }
}

enum SeasonalMissionMetric: String, Codable, Hashable, Sendable {
    case workoutMinutes, workoutMeters, workoutDays, sleepDays, mindfulMinutes

    var unitLabel: String {
        switch self {
        case .workoutMinutes, .mindfulMinutes: String(localized: "min")
        case .workoutMeters: String(localized: "m")
        case .workoutDays, .sleepDays: String(localized: "days")
        }
    }
}

struct SeasonalMissionGoal: Codable, Hashable, Sendable {
    let metric: SeasonalMissionMetric
    let target: Double
    var activityTypes: [WorkoutActivityType] = []
    var minimumMinutesPerDay: Double?

    var localizedDescription: String {
        let value = target.formatted(.number.precision(.fractionLength(0...1)))
        return "\(value) \(metric.unitLabel)"
    }
}

/// Month/day are Gregorian unless kind is lunar. Weekdays follow Foundation (Sunday = 1).
struct SeasonalMissionRecurrence: Codable, Hashable, Sendable {
    // Keep the complete participation window plus late evidence within the bounded query.
    static let maximumDurationDays = 38
    static let lateReceiptDays = 7
    static let evidenceLookbackDays = maximumDurationDays + lateReceiptDays

    enum Kind: String, Codable, Sendable { case fixed, weekday, lunar, announced }
    let kind: Kind
    var month: Int?
    var day: Int?
    var weekday: Int?
    /// 1...5 = nth weekday; -1 = last weekday in the month.
    var ordinal: Int?
    var startOffsetDays: Int = 0
    var durationDays: Int = 1
    /// ISO dates are the event anchor, before startOffsetDays. Announced rules publish only these years.
    var confirmedDates: [String: String] = [:]
    var sourceNote: String = ""

    func interval(year: Int, calendar supplied: Calendar) -> DateInterval? {
        guard (2027...9998).contains(year), (1...Self.maximumDurationDays).contains(durationDays),
              (-31...31).contains(startOffsetDays) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = supplied.timeZone
        let anchor: Date?
        if let confirmed = confirmedDates[String(year)] {
            let tokens = confirmed.split(separator: "-", omittingEmptySubsequences: false)
            let parts = tokens.compactMap { Int($0) }
            guard tokens.count == 3, parts.count == 3, parts[0] == year else { return nil }
            anchor = Self.date(year: year, month: parts[1], day: parts[2], calendar: calendar)
        } else {
            switch kind {
            case .announced: return nil
            case .fixed:
                guard let month, let day else { return nil }
                anchor = Self.date(year: year, month: month, day: day, calendar: calendar)
            case .weekday:
                guard let month, let weekday, let ordinal, (1...7).contains(weekday),
                      ordinal == -1 || (1...5).contains(ordinal),
                      let first = Self.date(year: year, month: month, day: 1, calendar: calendar),
                      let range = calendar.range(of: .day, in: .month, for: first) else { return nil }
                let offset = (weekday - calendar.component(.weekday, from: first) + 7) % 7
                let number = ordinal == -1
                    ? 1 + offset + ((range.count - 1 - offset) / 7) * 7
                    : 1 + offset + (ordinal - 1) * 7
                anchor = Self.date(year: year, month: month, day: number, calendar: calendar)
            case .lunar:
                // Foundation's Chinese calendar differs from the Korean calendar even
                // with a Seoul timezone (e.g. lunar New Year 2027). Publish only a
                // KASI-confirmed anchor rather than silently schedule the wrong day.
                return nil
            }
        }
        guard let anchor,
              let start = calendar.date(byAdding: .day, value: startOffsetDays, to: anchor),
              let end = calendar.date(byAdding: .day, value: durationDays, to: start), end > start else { return nil }
        return DateInterval(start: start, end: end)
    }

    private static func date(year: Int, month: Int, day: Int, calendar: Calendar) -> Date? {
        guard (1...12).contains(month), (1...31).contains(day),
              let date = calendar.date(from: DateComponents(year: year, month: month, day: day)) else { return nil }
        let actual = calendar.dateComponents([.year, .month, .day], from: date)
        guard actual.year == year, actual.month == month, actual.day == day else { return nil }
        return date
    }
}

struct SeasonalMissionDefinition: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let regionCode: String?
    let title: SeasonalMissionText
    let badgeTitle: SeasonalMissionText
    let sourceURL: String
    let goals: [SeasonalMissionGoal]
    let assetName: String
    let missionText: SeasonalMissionText
    let recurrence: SeasonalMissionRecurrence

    func occurrence(year: Int, calendar: Calendar = .current) -> SeasonalMissionOccurrence? {
        guard let interval = recurrence.interval(year: year, calendar: calendar) else { return nil }
        return SeasonalMissionOccurrence(id: "\(id):\(year)", definition: self, year: year,
                                         start: interval.start, end: interval.end)
    }
}

struct SeasonalMissionOccurrence: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let definition: SeasonalMissionDefinition
    let year: Int
    let start: Date
    /// Exclusive local-calendar day boundary.
    let end: Date

    var artwork: SeasonalMissionArtwork { SeasonalMissionArtwork(eventID: definition.id, year: year, version: SeasonalMissionArtwork.astraAsset(eventID: definition.id, year: year) == nil ? 1 : 2) }

    func isEligibleForAward(at date: Date, calendar: Calendar = .current) -> Bool {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        guard let launch = gregorian.date(from: DateComponents(year: 2027, month: 1, day: 1)),
              year >= 2027, end > start, date >= max(start, launch),
              let deadline = calendar.date(byAdding: .day, value: SeasonalMissionRecurrence.lateReceiptDays, to: end) else { return false }
        return date < deadline
    }
}

/// Versioned, stable FNV-1a recipe; never Swift.Hasher (randomized between launches).
/// The original image is used in 2027; later editions compose the country motif with these parameters.
struct SeasonalMissionArtwork: Codable, Hashable, Sendable {
    let version: Int
    let seed: UInt64
    let frameVariant: Int
    let paletteVariant: Int
    let surfaceVariant: Int
    let compositionVariant: Int

    static let supportedVersions: Set<Int> = [1, 2]

    static func astraAsset(eventID: String, year: Int) -> String? {
        guard year == 2027 else { return nil }
        switch eventID {
        case "earth-day": return "BadgeUniverse-world-event"
        case "kr-liberation": return "BadgeUniverse-korea-event"
        case "ca-national": return "BadgeUniverse-canada-event"
        case "kr-harvest": return "BadgeUniverse-chuseok-event"
        default: return nil
        }
    }

    init(eventID: String, year: Int, version requestedVersion: Int = 1) {
        // Unknown recipes explicitly fall back to the preserved v1 renderer.
        // New recipe versions must retain a distinct branch for all historical versions.
        version = Self.supportedVersions.contains(requestedVersion) ? requestedVersion : 1
        seed = Self.stableHash("dune-seasonal-v1:\(eventID):\(year)")
        // The event determines its own visual family, then each year advances every treatment.
        let identity = Self.stableHash("dune-seasonal-event-v1:\(eventID)")
        let edition = year >= 2027 ? year - 2027 : 0
        frameVariant = (Int(identity % 6) + edition) % 6
        paletteVariant = (Int((identity >> 8) % 7) + edition) % 7
        surfaceVariant = (Int((identity >> 16) % 4) + edition) % 4
        compositionVariant = (Int((identity >> 24) % 5) + edition) % 5
    }

    private static func stableHash(_ input: String) -> UInt64 {
        var value: UInt64 = 14_695_981_039_346_656_037
        for byte in input.utf8 {
            value = (value ^ UInt64(byte)) &* 1_099_511_628_211
        }
        return value
    }
}

struct SeasonalMissionCatalog: Sendable {
    let definitions: [SeasonalMissionDefinition]
    static let shared = SeasonalMissionCatalog.load()

    func occurrences(year: Int, calendar: Calendar = .current) -> [SeasonalMissionOccurrence] {
        definitions.compactMap { $0.occurrence(year: year, calendar: calendar) }
            .sorted { $0.start == $1.start ? $0.id < $1.id : $0.start < $1.start }
    }

    func availableYears(referenceDate: Date = Date()) -> [Int] {
        let year = Calendar(identifier: .gregorian).component(.year, from: referenceDate)
        return Array(2027...max(2027, min(9998, year + 1)))
    }

    private static func load() -> SeasonalMissionCatalog {
        let bundle = Bundle.main
        let url = bundle.url(forResource: "SeasonalMissionCatalog", withExtension: "json", subdirectory: "SeasonalMissions")
            ?? bundle.url(forResource: "SeasonalMissionCatalog", withExtension: "json")
        guard let url, let data = try? Data(contentsOf: url),
              let definitions = try? JSONDecoder().decode([SeasonalMissionDefinition].self, from: data),
              !definitions.isEmpty, definitions.count <= 2_000,
              Set(definitions.map(\.id)).count == definitions.count,
              definitions.allSatisfy({ !$0.id.isEmpty && !$0.goals.isEmpty
                  && $0.goals.allSatisfy { $0.target.isFinite && $0.target > 0 } }) else {
            return SeasonalMissionCatalog(definitions: [])
        }
        return SeasonalMissionCatalog(definitions: definitions)
    }
}

struct SeasonalMissionWorkout: Hashable, Sendable {
    let id: String
    let start: Date
    let duration: TimeInterval
    let distanceMeters: Double?
    let activityType: WorkoutActivityType
}

struct SeasonalMissionEvidence: Sendable {
    var workouts: [SeasonalMissionWorkout]?
    var mindfulIntervals: [DateInterval]?
    var sleepDates: [Date]?
}

struct SeasonalMissionProgress: Hashable, Sendable {
    let goal: SeasonalMissionGoal
    let value: Double
    var isComplete: Bool { value.isFinite && goal.target.isFinite && goal.target > 0 && value >= goal.target }
    var ratio: Double {
        guard value.isFinite, goal.target.isFinite, goal.target > 0 else { return 0 }
        return min(1, max(0, value / goal.target))
    }
}

struct SeasonalMissionAward: Codable, Hashable, Sendable {
    let occurrenceID: String
    let eventID: String
    let year: Int
    let earnedAt: Date
    let value: Double
    let target: Double
    let metric: SeasonalMissionMetric
    let artworkVersion: Int
    /// Keep the issued definition and dates even if the annual catalog changes.
    var occurrenceSnapshot: SeasonalMissionOccurrence? = nil
}
