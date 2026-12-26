import Foundation
import HealthKit

extension HealthKitManager {
    /// This status indicates whether a sheet is needed, not whether read access was granted.
    func needsActivityRingRequest() async throws -> Bool {
        try await healthStore.statusForAuthorizationRequest(
            toShare: [], read: [HKObjectType.activitySummaryType()]
        ) == .shouldRequest
    }

    /// Activity summaries are read-only and are not HKSampleTypes.
    func requestActivityRingAccess() async throws {
        try await healthStore.requestAuthorization(toShare: [], read: [HKObjectType.activitySummaryType()])
    }

    func activityRingHistory(now: Date, calendar: Calendar) async throws -> ActivityRingHistory {
        let summaries = try await HKActivitySummaryQueryDescriptor(predicate: nil).result(for: healthStore)
        let days = summaries.compactMap { summary -> ActivityRingDay? in
            guard let date = calendar.date(from: summary.dateComponents(for: calendar)) else { return nil }
            let minutes = summary.activityMoveMode == .appleMoveTime
            let unit: HKUnit = minutes ? .minute() : .kilocalorie()
            let move = minutes ? summary.appleMoveTime : summary.activeEnergyBurned
            let goal = minutes ? summary.appleMoveTimeGoal : summary.activeEnergyBurnedGoal
            return ActivityRingDay(
                day: calendar.startOfDay(for: date),
                moveInMinutes: minutes,
                paused: summary.isPaused,
                move: .init(move.doubleValue(for: unit), goal.doubleValue(for: unit)),
                exercise: .init(summary.appleExerciseTime.doubleValue(for: .minute()),
                                summary.exerciseTimeGoal?.doubleValue(for: .minute())),
                stand: .init(summary.appleStandHours.doubleValue(for: .count()),
                             summary.standHoursGoal?.doubleValue(for: .count()))
            )
        }
        return ActivityRingHistory(days, now: now, calendar: calendar)
    }
}
