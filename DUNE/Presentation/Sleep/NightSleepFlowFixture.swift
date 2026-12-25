import Foundation

enum NightSleepFlowFixture {
    enum Scenario: String {
        case full, aggregate, scarce, blocked, elevated, calibrating, refresh, mirrored, short, historical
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
        if scenario == .historical {
            return Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 5, minute: 51))
        }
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
        if scenario == .historical {
            let duration: TimeInterval = 350 * 60
            return [SleepStage(stage: .core, duration: duration, startDate: start,
                               endDate: start.addingTimeInterval(duration))]
        }
        if scenario == .aggregate || scenario == .short {
            let duration: TimeInterval = scenario == .short ? 305 * 60 : 402 * 60
            return [SleepStage(stage: .unspecified, duration: duration,
                               startDate: start, endDate: start.addingTimeInterval(duration))]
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

    static func insights(scenario: Scenario, day: Date, calendar: Calendar, sleepMinutes: Double?) -> NightSleepInsights {
        typealias Vital = NightSleepInsights.Vital
        let isCalibrating = scenario == .calibrating
        let history: [Double?] = [
            384, 374, 395, 405, 380, nil, 366, 415, 392, 398, nil, 348, 360, 373,
            430, 423, 381, nil, 415, 384, 409, 420, 445, 460, 410, 395, 460
        ]
        var minutesByDay: [Date: Double] = [:]
        for (index, minutes) in history.enumerated() {
            let offset = index - history.count
            let recorded = scenario == .scarce || isCalibrating ? (offset == -1 ? 460 : nil) : minutes
            if let recorded, let date = calendar.date(byAdding: .day, value: offset, to: day) {
                minutesByDay[calendar.startOfDay(for: date)] = recorded
            }
        }
        minutesByDay[calendar.startOfDay(for: day)] = sleepMinutes

        let elevated = scenario == .elevated
        let hasVitals = scenario != .scarce && scenario != .aggregate
        let vitals: [Vital] = [
            .init(kind: .heartRate, value: hasVitals ? (elevated ? 67 : 54) : nil, range: isCalibrating ? nil : 49...61),
            .init(kind: .respiratoryRate, value: elevated ? 15.1 : nil, range: 13.5...16.5),
            .init(kind: .wristTemperature, value: elevated ? 0.2 : nil, range: -0.3...0.4),
            .init(kind: .oxygenSaturation, value: hasVitals ? 97 : nil, range: isCalibrating ? nil : 95...98),
            .init(kind: .sleepDuration, value: sleepMinutes, range: isCalibrating ? nil : 320...450)
        ]
        return NightSleepInsights(vitals: vitals, trend: .init(day: day, calendar: calendar, minutesByDay: minutesByDay))
    }
}
