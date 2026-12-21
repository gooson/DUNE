import Foundation
import SwiftData
import HealthKit

@MainActor
enum BadgeUniverseWorkoutEvidence {
    static func load(
        context: ModelContext, canLoadHealthKitData: Bool,
        now: Date = Date(), calendar: Calendar = .current
    ) async -> [BadgeUniverseEvidence] {
        let records = (try? context.fetch(FetchDescriptor<ExerciseRecord>(
            predicate: #Predicate { $0.date <= now }))) ?? []
        let library = ExerciseLibraryService.shared
        let local = records.compactMap { $0.badgeHistorySession(library: library) }
        let tombstones = DeletedWorkoutTombstoneStore.shared.tombstonedIDs
        var localDetails: [UUID: BadgeUniverseWorkoutAggregation.Detail] = [:]
        for record in records {
            localDetails[record.id] = .init(
                exerciseID: record.exerciseDefinitionID, equipment: record.equipmentRaw,
                sets: record.completedSets.filter { $0.setType != .warmup }.map {
                    .init(id: $0.id.uuidString, weight: $0.weight, reps: $0.reps, duration: $0.duration,
                          distanceMeters: $0.distance.map { $0 * 1_000 })
                }, hasNote: !record.memo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        let capturedDetails = localDetails
        let loaded = await Task.detached(priority: .utility) {
            let workouts: [WorkoutSummary]
            if canLoadHealthKitData {
                workouts = (try? await WorkoutQueryService(manager: .shared)
                    .fetchWorkouts(start: .distantPast, end: now)) ?? []
            } else {
                workouts = []
            }
            let sessions = WorkoutBadgeHistoryRecovery.sessions(workouts: workouts, local: local, excluding: tombstones)
            var details: [String: BadgeUniverseWorkoutAggregation.Detail] = [:]
            for workout in workouts {
                guard let archive = workout.strengthArchive else { continue }
                details[workout.id] = .init(exerciseID: archive.exerciseDefinitionID,
                    sets: archive.sets.filter { $0.type != SetType.warmup.rawValue }.map {
                        .init(id: $0.id.uuidString, weight: $0.weight, reps: $0.reps, duration: $0.duration,
                          distanceMeters: $0.distance.map { $0 * 1_000 })
                    })
            }
            for session in sessions {
                if let id = session.localRecordID, let detail = capturedDetails[id] {
                    // Prefer the local completed source when it exists; never combine duplicate sets.
                    if !detail.sets.isEmpty || details[session.workout.id] == nil {
                        details[session.workout.id] = detail
                    }
                }
            }
            var evidence = BadgeUniverseWorkoutAggregation.evidence(
                sessions: sessions, details: details, now: now, calendar: calendar)
            if canLoadHealthKitData {
                evidence += await steps(now: now, calendar: calendar)
                evidence += await BadgeUniverseCardioEvidence.shared.load(
                    workouts: sessions.map(\.workout), excluding: tombstones, now: now)
            }
            let archiveAliases = Dictionary(workouts.compactMap { workout -> (String, String)? in
                workout.strengthArchive.map { (workout.id, "record-\($0.recordID.uuidString)") }
            }, uniquingKeysWith: { first, _ in first })
            return (evidence: evidence.sorted { $0.date < $1.date }, archiveAliases: archiveAliases)
        }.value
        // Deletions may arrive while historical sample queries are in flight.
        var deleted = DeletedWorkoutTombstoneStore.shared.tombstonedIDs
        for record in records where deleted.contains("record-\(record.id.uuidString)") {
            if let linkedID = record.healthKitWorkoutID { deleted.insert(linkedID) }
        }
        return loaded.evidence.filter {
            !deleted.contains($0.sourceID)
                && !(loaded.archiveAliases[$0.sourceID].map { deleted.contains($0) } ?? false)
        }
    }

    /// Find the first actual sample before creating daily buckets, avoiding a distant-past enumeration.
    private nonisolated static func steps(now: Date, calendar: Calendar) async -> [BadgeUniverseEvidence] {
        let manager = HealthKitManager.shared
        guard manager.isAvailable else { return [] }
        do {
            let type = HKQuantityType(.stepCount)
            try await manager.ensureNotDenied(for: type)
            let descriptor = HKSampleQueryDescriptor(
                predicates: [.quantitySample(type: type,
                    predicate: HKQuery.predicateForSamples(withStart: nil, end: now))],
                sortDescriptors: [SortDescriptor(\.startDate, order: .forward)], limit: 1)
            guard let first = try await manager.execute(descriptor).first else { return [] }
            let days = try await StepsQueryService(manager: manager).fetchStepsCollection(
                start: calendar.startOfDay(for: first.startDate), end: now, interval: DateComponents(day: 1))
            var total = 0.0
            var result: [BadgeUniverseEvidence] = []
            for day in days.sorted(by: { $0.date < $1.date }) where day.sum.isFinite && day.sum > 0 && day.date <= now {
                total += day.sum
                let source = "steps-\(day.date.timeIntervalSince1970)"
                guard let interval = calendar.dateInterval(of: .day, for: day.date) else { continue }
                let observedAt = min(now, interval.end.addingTimeInterval(-0.001))
                result.append(.init(series: "all.daily-steps", date: observedAt, value: day.sum, sourceID: source))
                result.append(.init(series: "all.total-steps", date: observedAt, value: total, sourceID: source))
            }
            return result
        } catch {
            return []
        }
    }
}
