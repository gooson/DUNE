import Foundation
import SwiftData

/// A single bounded read shared by the calendar's badges and the selected-day summary.
@MainActor
struct TodayHistory {
    var scores: [Date: ConditionScore] = [:]
    var sleepMinutes: [Date: Double] = [:]
    var localWorkouts: [Date: [ExerciseRecord]] = [:]
    var healthWorkouts: [Date: [WorkoutSummary]] = [:]
    var scoresUnavailable = false
    var sleepUnavailable = false
    var workoutsUnavailable = false

    func hasRecords(on day: Date) -> Bool {
        scores[day] != nil || sleepMinutes[day] != nil || localWorkouts[day] != nil || healthWorkouts[day] != nil
    }

    mutating func includeScore(_ value: Double?, at date: Date, in interval: DateInterval, calendar: Calendar) {
        guard date >= interval.start, date < interval.end,
              let value, (0...100).contains(value) else { return }
        let day = calendar.startOfDay(for: date)
        guard scores[day].map({ $0.date > date }) != true else { return }
        scores[day] = ConditionScore(score: Int(value.rounded()), date: date)
    }

    static func load(
        interval: DateInterval, calendar: Calendar, context: ModelContext, canReadHealth: Bool
    ) async -> Self {
        let start = interval.start
        let end = interval.end
        var result = Self()
        do {
            let snapshots = try context.fetch(FetchDescriptor<HourlyScoreSnapshot>(
                predicate: #Predicate { $0.date >= start && $0.date < end && $0.conditionScore != nil },
                sortBy: [SortDescriptor(\.date), SortDescriptor(\.createdAt)]
            ))
            for snapshot in snapshots {
                result.includeScore(snapshot.conditionScore, at: snapshot.date, in: interval, calendar: calendar)
            }
        } catch {
            result.scoresUnavailable = true
        }

        var local: [ExerciseRecord] = []
        do {
            local = try context.fetch(FetchDescriptor<ExerciseRecord>(
                predicate: #Predicate { $0.date >= start && $0.date < end },
                sortBy: [SortDescriptor(\.date, order: .reverse)]
            )).filter(\.hasMeaningfulContent)
        } catch {
            result.workoutsUnavailable = true
        }

        var external: [WorkoutSummary] = []
        if canReadHealth {
            async let nights = SleepQueryService(manager: .shared).fetchDailySleepDurations(start: start, end: end)
            async let workouts = WorkoutQueryService(manager: .shared).fetchWorkouts(start: start, end: end)
            do {
                for night in try await nights where night.date >= start && night.date < end
                    && night.totalMinutes.isFinite && (0...1_440).contains(night.totalMinutes) {
                    result.sleepMinutes[calendar.startOfDay(for: night.date)] = night.totalMinutes
                }
            } catch {
                result.sleepUnavailable = true
            }
            do {
                external = try await workouts.filter { $0.date >= start && $0.date < end }
            } catch {
                result.workoutsUnavailable = true
            }
        } else {
            result.sleepUnavailable = true
            result.workoutsUnavailable = true
        }

        let tombstones = DeletedWorkoutTombstoneStore.shared.tombstonedIDs
        let visibleExternal = external.filteringAppDuplicates(against: local.filter(\.hasSetData), tombstonedIDs: tombstones)
        let externalIDs = Set(visibleExternal.map(\.id))
        let visibleLocal = local.filter { record in
            guard let id = record.healthKitWorkoutID else { return true }
            return !externalIDs.contains(id) && !tombstones.contains(id)
        }
        result.localWorkouts = Dictionary(grouping: visibleLocal) { calendar.startOfDay(for: $0.date) }
        result.healthWorkouts = Dictionary(grouping: visibleExternal) { calendar.startOfDay(for: $0.date) }
        return result
    }
}
