import Foundation
import SwiftData

@MainActor
enum HabitComparisonRecords {
    static func sleepIsAvailable(canReadSleep: Bool) -> Bool {
#if DEBUG
        if SimulatorAdvancedMockDataModeStore.isEnabled { return true }
#endif
        return canReadSleep && HealthKitManager.shared.isAvailable
    }

    static func measurements(
        for metric: HabitComparison.Metric, window: HabitComparison.Window,
        container: ModelContainer, canReadSleep: Bool
    ) async throws -> [HabitComparison.Measurement] {
        switch metric {
        case .condition:
            let service = ScoreRefreshService(modelContainer: container, canWriteSnapshots: false)
            return try await service.fetchConditionHistory(from: window.firstOutcomeDay, to: window.referenceDate)
                .map { .init(date: $0.date, value: $0.score) }
        case .sleep:
#if DEBUG
            if let mock = SimulatorAdvancedMockDataProvider.current() {
                return mock.sleepDailyDurations(start: window.firstOutcomeDay, end: window.referenceDate)
                    .compactMap { night in
                        let end = mock.sleepStages(for: night.date).filter { $0.stage != .awake }.map(\.endDate).max()
                            ?? window.calendar.date(bySettingHour: 7, minute: 0, second: 0, of: night.date)
                        guard let end else { return nil }
                        return .init(date: end, value: night.totalMinutes, outcomeDay: night.date)
                    }
            }
#endif
            guard canReadSleep, HealthKitManager.shared.isAvailable else { throw ReadError.sleepUnavailable }
            let service = SleepQueryService(manager: .shared)
            return try await service.fetchVitalSourceDays(
                start: window.firstOutcomeDay, end: window.referenceDate, calendar: window.calendar
            ).map { .init(date: $0.measuredAt, value: $0.value, outcomeDay: $0.day) }
        }
    }

    private enum ReadError: Error {
        case sleepUnavailable
    }
}
