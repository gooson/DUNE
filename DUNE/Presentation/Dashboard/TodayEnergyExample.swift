import Foundation

/// Synthetic estimates are reachable only from an explicitly launched Debug UI test.
struct TodayEnergyExample {
    let estimate: TodayEnergyEstimate
    let samples: [HRVSample]
    let eveningWorkouts: [WorkoutSummary]
    let gap: DateInterval?

    func showsGap(in interval: DateInterval) -> Bool {
        gap.map { $0.start < interval.end && $0.end > interval.start } ?? false
    }

    static func displayNow(_ now: Date, for day: Date, calendar: Calendar) -> Date {
        #if DEBUG
        if (enabled || calculatedFixture), calendar.isDate(day, inSameDayAs: now),
           let fixed = calendar.date(bySettingHour: 14, minute: 2, second: 0, of: day) {
            return fixed
        }
        #endif
        return now
    }

    static func make(window: TodayEnergyWindow, calendar: Calendar) -> Self? {
        #if DEBUG
        guard enabled,
              let morning = calendar.date(bySettingHour: 6, minute: 47, second: 0, of: window.midnight),
              let lateMorning = calendar.date(bySettingHour: 11, minute: 45, second: 0, of: window.midnight),
              let last = calendar.date(bySettingHour: 13, minute: 42, second: 0, of: window.midnight),
              let gapStart = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: window.midnight),
              let gapEnd = calendar.date(bySettingHour: 13, minute: 40, second: 0, of: window.midnight)
        else { return nil }

        let partial = ProcessInfo.processInfo.arguments.contains("--ui-today-energy-partial")
        let points = [
            TodayEnergyEstimate.Point(date: window.interval.start, percent: 33, segment: 0),
            TodayEnergyEstimate.Point(date: window.midnight, percent: 39, segment: 0),
            TodayEnergyEstimate.Point(date: morning, percent: 80, segment: 0),
            TodayEnergyEstimate.Point(date: lateMorning, percent: 67, segment: 0),
            TodayEnergyEstimate.Point(date: gapEnd, percent: 59, segment: partial ? 1 : 0),
            TodayEnergyEstimate.Point(date: last, percent: 58, segment: partial ? 1 : 0)
        ]
        let eveningStart = window.interval.start.addingTimeInterval(30 * 60)
        let eveningWorkout = WorkoutSummary(id: "D1600000-0000-4000-8000-000000000051",
                                            type: "Walking", activityType: .walking, duration: 600,
                                            calories: nil, distance: nil, date: eveningStart,
                                            endedAt: eveningStart.addingTimeInterval(600))
        let crossingStart = window.interval.start.addingTimeInterval(-10 * 60)
        let crossingWorkout = WorkoutSummary(id: "D1600000-0000-4000-8000-000000000052",
                                             type: "Running", activityType: .running, duration: 1_200,
                                             calories: nil, distance: nil, date: crossingStart,
                                             endedAt: crossingStart.addingTimeInterval(1_200))
        return Self(
            estimate: TodayEnergyEstimate(
                points: points.filter { window.contains(start: $0.date, end: $0.date) }
            ),
            samples: [HRVSample(value: 44, date: morning)],
            eveningWorkouts: [crossingWorkout, eveningWorkout],
            gap: partial ? DateInterval(start: gapStart, end: gapEnd) : nil
        )
        #else
        return nil
        #endif
    }

    #if DEBUG
    private static var calculatedFixture: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("--uitesting") && arguments.contains("--ui-today-energy-calculated")
    }

    private static var enabled: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("--uitesting") && arguments.contains("--ui-today-energy-fixture")
    }
    #endif
}
