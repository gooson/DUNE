import Foundation
import SwiftData
import OSLog
import Observation

/// Coalesces collection entry and pull-to-refresh requests, including navigation to a badge while recovery runs.
@MainActor
@Observable
final class WorkoutBadgeDateRestore {
    static let shared = WorkoutBadgeDateRestore()
    private(set) var isRestoring = false
    @ObservationIgnored private var task: Task<Void, Never>?

    func restore(context: ModelContext, canLoadHealthKitData: Bool) async {
        if let task {
            await task.value
            return
        }
        let store = PersonalRecordStore.shared
        isRestoring = true
        let now = Date()
        let records: [ExerciseRecord]
        do {
            records = try context.fetch(FetchDescriptor<ExerciseRecord>(
                predicate: #Predicate { $0.date <= now }))
        } catch {
            AppLogger.data.error("Could not load local workout history for badge dates")
            records = []
        }
        let library = ExerciseLibraryService.shared
        let local = records.compactMap { $0.badgeHistorySession(library: library) }
        let tombstones = DeletedWorkoutTombstoneStore.shared.tombstonedIDs
        let calendar = Calendar.current
        let recovery = Task.detached(priority: .utility) {
#if DEBUG
            // Let the UI regression observe the first render before the historical values arrive.
            if ProcessInfo.processInfo.arguments.contains("--ui-delay-workout-badge-restore") {
                try? await Task.sleep(for: .seconds(15))
            }
#endif
            let workouts: [WorkoutSummary]
            if canLoadHealthKitData {
                do {
                    workouts = try await WorkoutQueryService(manager: .shared).fetchWorkouts(start: .distantPast, end: now)
                } catch {
                    AppLogger.healthKit.error("Could not load HealthKit workout history for badge dates")
                    workouts = []
                }
            } else {
                workouts = []
            }
            let sessions = WorkoutBadgeHistoryRecovery.sessions(workouts: workouts, local: local, excluding: tombstones)
            store.restoreBadgeDates(sessions: sessions, now: now, calendar: calendar, excluding: tombstones)
        }
        let completion = Task { @MainActor in
            _ = await recovery.value
            isRestoring = false
            task = nil
        }
        task = completion
        await completion.value
    }
}
