import Foundation

struct CheckInSchedule: Codable, Equatable, Sendable {
    var enabled = false
    var repetition: Repetition = .daily
    var weekday = 2
    var hour = 20
    var minute = 30

    enum Repetition: String, Codable, Sendable {
        case daily, weekly
    }

    var isValid: Bool {
        (1...7).contains(weekday) && (0...23).contains(hour) && (0...59).contains(minute)
    }

    var matchingComponents: DateComponents {
        DateComponents(hour: hour, minute: minute, weekday: repetition == .weekly ? weekday : nil)
    }

    /// A draft's local-calendar estimate. Saved reminders use the system's pending trigger.
    func expectedNextDate(after date: Date = .now, calendar: Calendar = .current) -> Date? {
        guard enabled, isValid else { return nil }
        return calendar.nextDate(after: date, matching: matchingComponents,
                                 matchingPolicy: .nextTime, repeatedTimePolicy: .first, direction: .forward)
    }
}

enum CheckInAnswer: Int, CaseIterable, Codable, Sendable {
    case followedPlan, partial, rested
}

struct CheckInRecord: Codable, Equatable, Sendable {
    enum Status: String, Codable, Sendable {
        case completed, skipped
    }

    let dayKey: String
    let status: Status
    let answer: CheckInAnswer?
    let savedAt: Date
}

struct CheckInState: Codable, Equatable, Sendable {
    var version = 1
    var schedule = CheckInSchedule()
    var records: [String: CheckInRecord] = [:]
}

enum CheckInStorageError: Error {
    case unavailable, invalidInput, unsupportedVersion
}
