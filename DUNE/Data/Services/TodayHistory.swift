import Foundation
import SwiftData

/// Values shared by the calendar badges and the selected day's summary.
@MainActor
struct TodayHistory {
    struct LocalWorkout: Identifiable, Sendable {
        let id: UUID
        let date: Date
        let exerciseType: String
        let duration: TimeInterval
    }

    var scores: [Date: ConditionScore] = [:]
    var sleepMinutes: [Date: Double] = [:]
    var localWorkouts: [Date: [LocalWorkout]] = [:]
    var healthWorkouts: [Date: [WorkoutSummary]] = [:]
    var scoresUnavailable = false
    var sleepUnavailable = false
    var workoutsUnavailable = false
    var healthUnavailable = false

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
        var result = Self()
        var external: [WorkoutSummary] = []
        if canReadHealth {
            async let nights = SleepQueryService(manager: .shared).fetchDailySleepDurations(start: interval.start, end: interval.end)
            async let workouts = WorkoutQueryService(manager: .shared).fetchWorkouts(start: interval.start, end: interval.end)
            do {
                for night in try await nights where night.date >= interval.start && night.date < interval.end
                    && night.totalMinutes.isFinite && (0...1_440).contains(night.totalMinutes) {
                    result.sleepMinutes[calendar.startOfDay(for: night.date)] = night.totalMinutes
                }
            } catch {
                result.sleepUnavailable = true
            }
            do {
                external = try await workouts.filter { $0.date >= interval.start && $0.date < interval.end }
            } catch {
                result.workoutsUnavailable = true
            }
        } else {
            result.healthUnavailable = true
        }

        let tombstones = DeletedWorkoutTombstoneStore.shared.tombstonedIDs
        let local = await readLocal(interval: interval, container: context.container,
                                    external: external, tombstones: tombstones)
        result.scoresUnavailable = local.scoresUnavailable
        result.workoutsUnavailable = result.workoutsUnavailable || local.workoutsUnavailable
        for score in local.scores {
            result.includeScore(score.value, at: score.date, in: interval, calendar: calendar)
        }

        result.localWorkouts = Dictionary(grouping: local.workouts) { calendar.startOfDay(for: $0.date) }
        result.healthWorkouts = Dictionary(grouping: local.healthWorkouts) { calendar.startOfDay(for: $0.date) }
        return result
    }

    private struct LocalRead: Sendable {
        struct Score: Sendable { let value: Double?; let date: Date }
        var scores: [Score] = []
        var workouts: [LocalWorkout] = []
        var healthWorkouts: [WorkoutSummary] = []
        var scoresUnavailable = false
        var workoutsUnavailable = false
    }

    /// Keep local records unless the existing display policy identifies an app cardio duplicate.
    nonisolated static func visibleLocalRecords(
        _ records: [ExerciseRecord], external: [WorkoutSummary], tombstones: Set<String>
    ) -> [ExerciseRecord] {
        let visible = records.filter {
            $0.hasMeaningfulContent && !tombstones.contains("record-" + $0.id.uuidString)
        }
        // The empty list selects only records eligible for cardio deduplication.
        // Manual strength and custom records outside that policy remain visible.
        let candidates = [WorkoutSummary]().localRecordsForDisplay(against: visible)
        let retained = external.localRecordsForDisplay(against: candidates, tombstonedIDs: tombstones)
        let duplicateIDs = Set(candidates.map(\.id)).subtracting(retained.map(\.id))
        let externalIDs = Set(external.filter { !tombstones.contains($0.id) }.map(\.id))
        return visible.filter { record in
            guard !duplicateIDs.contains(record.id) else { return false }
            guard let linkedID = record.healthKitWorkoutID else { return true }
            return !externalIDs.contains(linkedID) && !tombstones.contains(linkedID)
        }
    }

    @concurrent private nonisolated static func readLocal(
        interval: DateInterval, container: ModelContainer,
        external: [WorkoutSummary], tombstones: Set<String>
    ) async -> LocalRead {
        let context = ModelContext(container)
        let start = interval.start
        let end = interval.end
        var result = LocalRead()
        do {
            let snapshots = try context.fetch(FetchDescriptor<HourlyScoreSnapshot>(
                predicate: #Predicate { $0.date >= start && $0.date < end && $0.conditionScore != nil },
                sortBy: [SortDescriptor(\.date), SortDescriptor(\.createdAt)]
            ))
            result.scores = snapshots.map { .init(value: $0.conditionScore, date: $0.date) }
        } catch {
            result.scoresUnavailable = true
        }
        do {
            let records = try context.fetch(FetchDescriptor<ExerciseRecord>(
                predicate: #Predicate { $0.date >= start && $0.date < end },
                sortBy: [SortDescriptor(\.date, order: .reverse)]
            ))
            let visibleRecords = records.filter {
                $0.hasMeaningfulContent && !tombstones.contains("record-" + $0.id.uuidString)
            }
            let visibleExternal = external.filteringAppDuplicates(
                against: visibleRecords.filter(\.hasSetData), tombstonedIDs: tombstones
            )
            result.healthWorkouts = visibleExternal
            result.workouts = visibleLocalRecords(visibleRecords, external: visibleExternal,
                                                  tombstones: tombstones).map {
                LocalWorkout(id: $0.id, date: $0.date, exerciseType: $0.exerciseType,
                             duration: $0.duration)
            }
        } catch {
            result.workoutsUnavailable = true
            result.healthWorkouts = external.filter { !tombstones.contains($0.id) }
        }
        return result
    }
}
