import Foundation

enum NightSleepFlowFixture {
    enum Scenario: String {
        case full, aggregate, scarce, blocked
    }

    @MainActor static var pendingReminder: Date?

    static var scenario: Scenario? {
        #if DEBUG && targetEnvironment(simulator)
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--uitesting"),
           let flag = args.firstIndex(of: "--uitest-night-sleep-scenario"),
           args.indices.contains(flag + 1) {
            return Scenario(rawValue: args[flag + 1])
        }
        #endif
        return nil
    }

    static var now: Date? {
        guard scenario != nil else { return nil }
        return Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 17))
    }

    static var recentSleep: [SleepDailySample]? {
        guard let scenario, let now else { return nil }
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: now)
        let minutes: [Double?] = scenario == .scarce
            ? [nil, nil, nil, nil, nil, 460, nil]
            : [435, 480, nil, 420, 445, 460, 402]
        return minutes.enumerated().compactMap { index, duration in
            guard let duration, let date = calendar.date(byAdding: .day, value: index - 6, to: day) else {
                return nil
            }
            return SleepDailySample(date: date, minutes: duration)
        }
    }

    static func stages(scenario: Scenario, day: Date, calendar: Calendar) -> [SleepStage] {
        if scenario == .scarce { return [] }
        let start = calendar.startOfDay(for: day).addingTimeInterval(-22 * 60)
        if scenario == .aggregate {
            return [SleepStage(stage: .unspecified, duration: 402 * 60,
                               startDate: start, endDate: start.addingTimeInterval(402 * 60))]
        }
        let intervals: [(Int, Int, SleepStage.Stage)] = [
            (0, 34, .core), (34, 87, .deep), (87, 126, .core), (126, 131, .awake),
            (131, 156, .rem), (156, 199, .core), (199, 216, .deep), (216, 224, .core),
            (224, 236, .awake), (236, 267, .core), (277, 308, .rem), (308, 338, .core),
            (338, 350, .unspecified), (350, 376, .rem), (376, 401, .core),
            (401, 413, .rem), (413, 429, .core)
        ]
        return intervals.map { offset, end, stage in
            SleepStage(stage: stage, duration: Double(end - offset) * 60,
                       startDate: start.addingTimeInterval(Double(offset) * 60),
                       endDate: start.addingTimeInterval(Double(end) * 60),
                       sourceName: stage == .unspecified ? "Apple Health" : "Apple Watch")
        }
    }
}
