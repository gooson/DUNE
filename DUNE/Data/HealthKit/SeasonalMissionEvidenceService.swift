import Foundation
import HealthKit
import OSLog

extension Notification.Name {
    static let seasonalMissionEvidenceDidChange = Notification.Name("dune.seasonalMissionEvidenceDidChange")
}

/// nil is unavailable/ambiguous; an explicit empty array is a successfully observed empty source.
struct SeasonalMissionSourceEvidence: Sendable {
    var workouts: [WorkoutSummary]?
    var mindfulIntervals: [DateInterval]?
    var sleepDates: [Date]?
}

struct SeasonalMissionEvidenceRequest: Sendable {
    var workouts = false
    var mindfulness = false
    var sleep = false
    var calendar: Calendar = .current
}

protocol SeasonalMissionEvidenceFetching: Sendable {
    func fetch(start: Date, end: Date, request: SeasonalMissionEvidenceRequest) async -> SeasonalMissionSourceEvidence
}

struct SeasonalMissionEvidenceService: SeasonalMissionEvidenceFetching, Sendable {
    private let manager: HealthKitManager
    private let workouts: any WorkoutQuerying
    private let sleep: any SleepQuerying

    init(manager: HealthKitManager = .shared) {
        self.manager = manager
        workouts = WorkoutQueryService(manager: manager)
        sleep = SleepQueryService(manager: manager)
    }

    func fetch(start: Date, end: Date, request: SeasonalMissionEvidenceRequest) async -> SeasonalMissionSourceEvidence {
        guard start < end, end.timeIntervalSince(start) <= Double(SeasonalMissionRecurrence.evidenceLookbackDays + 1) * 86_400 else {
            return SeasonalMissionSourceEvidence()
        }
        async let workoutResult = loadWorkouts(start: start, end: end, enabled: request.workouts)
        async let mindfulResult = loadMindfulness(start: start, end: end, enabled: request.mindfulness)
        async let sleepResult = loadSleep(start: start, end: end, enabled: request.sleep, calendar: request.calendar)
        return await SeasonalMissionSourceEvidence(
            workouts: workoutResult, mindfulIntervals: mindfulResult, sleepDates: sleepResult
        )
    }

    private func loadWorkouts(start: Date, end: Date, enabled: Bool) async -> [WorkoutSummary]? {
        guard enabled else { return nil }
        do {
            let result = try await workouts.fetchWorkouts(start: start, end: end)
            // HealthKit intentionally conceals read denial as an empty result. Do not fabricate zero.
            return result.isEmpty ? nil : result
        } catch {
            AppLogger.healthKit.error("Seasonal workout evidence failed: \(error.localizedDescription)")
            return nil
        }
    }

    private func loadMindfulness(start: Date, end: Date, enabled: Bool) async -> [DateInterval]? {
        guard enabled, manager.isAvailable else { return nil }
        do {
            let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
            let descriptor = HKSampleQueryDescriptor(
                predicates: [.categorySample(type: HKCategoryType(.mindfulSession), predicate: predicate)],
                sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
            )
            let samples = try await manager.execute(descriptor, treatUnrequestedAuthorizationAsEmpty: false)
            guard !samples.isEmpty else { return nil }
            return samples.compactMap { sample in
                // Never credit an in-progress or future-dated session.
                guard sample.endDate <= end, sample.endDate > start, sample.endDate > sample.startDate else { return nil }
                return DateInterval(start: max(start, sample.startDate), end: sample.endDate)
            }
        } catch {
            AppLogger.healthKit.error("Seasonal mindful evidence failed: \(error.localizedDescription)")
            return nil
        }
    }

    private func loadSleep(start: Date, end: Date, enabled: Bool, calendar: Calendar) async -> [Date]? {
        guard enabled, manager.isAvailable else { return nil }
        do {
            // Completed sleep days only. The existing service reads through each day's late-wake
            // window; excluding today prevents a future sample in that window from earning a badge.
            let lastCompleteDay = calendar.startOfDay(for: end)
            guard start < lastCompleteDay else { return nil }
            let rows = try await sleep.fetchDailySleepDurations(start: start, end: lastCompleteDay, calendar: calendar)
            guard !rows.isEmpty else { return nil }
            return rows.filter { $0.date >= start && $0.date < lastCompleteDay
                && $0.totalMinutes.isFinite && $0.totalMinutes > 0 && $0.totalMinutes <= 1_440 }
                .map(\.date)
        } catch {
            AppLogger.healthKit.error("Seasonal sleep evidence failed: \(error.localizedDescription)")
            return nil
        }
    }
}
