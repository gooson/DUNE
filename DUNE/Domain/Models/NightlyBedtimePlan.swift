import Foundation

/// A single plan for the upcoming night. All minute values are user-editable clock settings.
struct NightlyBedtimePlan: Equatable, Sendable {
    var sleepMinutes: Int
    var wakeMinutes: Int
    var leadMinutes: Int

    init(sleepMinutes: Int = 450, wakeMinutes: Int = 405, leadMinutes: Int = 30) {
        self.sleepMinutes = sleepMinutes
        self.wakeMinutes = wakeMinutes
        self.leadMinutes = leadMinutes
    }

    struct Schedule: Equatable, Sendable {
        let wake: Date
        let bedtime: Date
        let reminder: Date
    }

    /// Resolves tomorrow's wake clock time in the supplied calendar, then subtracts elapsed time.
    /// `nil` means an input is out of range or the next calendar day cannot be resolved.
    func schedule(now: Date, calendar: Calendar = .current) -> Schedule? {
        guard (1...1_440).contains(sleepMinutes),
              (0..<1_440).contains(wakeMinutes),
              (0..<1_440).contains(leadMinutes),
              let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else {
            return nil
        }

        let wakeHour = wakeMinutes / 60
        let wakeMinute = wakeMinutes % 60
        let clock = DateComponents(hour: wakeHour, minute: wakeMinute, second: 0)
        guard let wake = calendar.nextDate(
            after: tomorrow.addingTimeInterval(-1),
            matching: clock,
            matchingPolicy: .nextTime,
            repeatedTimePolicy: .first,
            direction: .forward
        ), calendar.isDate(wake, inSameDayAs: tomorrow) else {
            return nil
        }

        let bedtime = wake.addingTimeInterval(TimeInterval(-sleepMinutes * 60))
        let reminder = bedtime.addingTimeInterval(TimeInterval(-leadMinutes * 60))
        return Schedule(wake: wake, bedtime: bedtime, reminder: reminder)
    }
}
