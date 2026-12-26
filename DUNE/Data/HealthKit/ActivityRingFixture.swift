#if DEBUG
import Foundation

enum ActivityRingFixture {
    enum Scenario {
        case offer, empty, failed, past, records

        static var current: Self? {
            let arguments = ProcessInfo.processInfo.arguments
            guard arguments.contains("--uitesting") || arguments.contains("--ui-testing") else { return nil }
            if arguments.contains("--ui-activity-rings-offer") { return .offer }
            if arguments.contains("--ui-activity-rings-empty") { return .empty }
            if arguments.contains("--ui-activity-rings-failure") { return .failed }
            if arguments.contains("--ui-activity-rings-past") { return .past }
            return arguments.contains("--ui-activity-rings") ? .records : nil
        }
    }

    static func history(calendar: Calendar, missingToday: Bool) -> ActivityRingHistory {
        let today = calendar.date(from: .init(year: 2026, month: 12, day: 25)) ?? Date()
        let records = (11...12).flatMap { month in
            let completed = month == 11 ? [18, 21, 25, 29] : [1, 2, 4, 6, 8, 9, 10, 11, 12, 13, 14, 16, 18, 20, 24, 25]
            return (1...(month == 11 ? 30 : 25)).compactMap { day -> ActivityRingDay? in
                if missingToday, month == 12, day == 25 { return nil }
                guard let date = calendar.date(from: .init(year: 2026, month: month, day: day)),
                      month == 11 ? day >= 17 : ![3, 22].contains(day) else { return nil }
                let target = month == 11 ? 450.0 : day <= 14 ? 500.0 : 550.0
                let full = completed.contains(day)
                let partial = month == 12 && day == 23
                let current = date == today
                return .init(day: date, moveInMinutes: false, paused: false,
                             move: .init(current ? 628 : partial ? 582 : full ? target + 50 : 260, target),
                             exercise: .init(current ? 46 : partial ? 36 : full ? 35 : 18, 30),
                             stand: partial ? nil : .init(current ? 13 : full ? 12 : 8, 12))
            }
        }
        return ActivityRingHistory(records, now: today, calendar: calendar)
    }
}
#endif
