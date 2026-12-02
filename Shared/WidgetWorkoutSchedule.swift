import Foundation

/// Only today's and the next six local calendar days leave the app. An absent
/// day means the app has not supplied that date, distinct from a known rest day.
struct WidgetWorkoutSchedule: Codable, Equatable, Sendable {
    enum Day: Codable, Equatable, Sendable {
        case scheduled(id: UUID, name: String, firstExercise: String, count: Int)
        case rest
        case restDay
        case completed
        case plannedRoutine(name: String, minutes: Int)
        case missingTemplate
        case unverified
    }

    static let widgetKind = "DUNEDailyWorkoutPlan"
    let days: [String: Day]

    func day(on date: Date, calendar: Calendar = .current) -> Day {
        days[WeeklyWorkoutPlan.dayKey(date, calendar: calendar)] ?? .unverified
    }

    private static var fileURL: URL? {
        WidgetScoreData.sharedContainerURL()?.appendingPathComponent("widget-workout-plan.json")
    }

    static func load() -> Self? {
        guard let fileURL, let bytes = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: bytes)
    }

    func save() throws {
        guard let url = Self.fileURL else { throw CocoaError(.fileNoSuchFile) }
        try JSONEncoder().encode(self).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
