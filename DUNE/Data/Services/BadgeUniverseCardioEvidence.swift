import Foundation
import HealthKit

/// Process-local derived-evidence cache. Raw distance histories never remain in the cache.
/// Successful results expire after a day; empty/unavailable detail retries after ten minutes.
actor BadgeUniverseCardioEvidence {
    static let shared = BadgeUniverseCardioEvidence()
    private struct Entry: Sendable {
        let evidence: [BadgeUniverseEvidence]
        let expires: Date
    }
    private var cache: [String: Entry] = [:]
    private var pending: Task<[String: Entry], Never>?
    private let capacity = 20_000

    func load(workouts: [WorkoutSummary], excluding tombstones: Set<String>, now: Date) async -> [BadgeUniverseEvidence] {
        let candidates = workouts.filter {
            guard !tombstones.contains($0.id), UUID(uuidString: $0.id) != nil,
                  $0.date <= now, $0.duration.isFinite, $0.duration > 0 else { return false }
            if let archive = $0.strengthArchive,
               tombstones.contains("record-\(archive.recordID.uuidString)") { return false }
            switch $0.activityType {
            case .running, .cycling, .stairClimbing: return true
            default: return false
            }
        }
        let ids = Set(candidates.map(\.id))
        cache = cache.filter { ids.contains($0.key) }
        if let pending {
            let updated = await pending.value
            cache.merge(updated.filter { ids.contains($0.key) }) { _, new in new }
        } else {
            let missing = candidates.filter { cache[$0.id].map { $0.expires <= now } ?? true }
            if !missing.isEmpty {
                let task = Task { await Self.fetch(workouts: missing, now: now) }
                pending = task
                let updated = await task.value
                cache.merge(updated.filter { ids.contains($0.key) }) { _, new in new }
                pending = nil
            }
        }
        let result = cache.filter { ids.contains($0.key) }.values.flatMap(\.evidence)
        if cache.count > capacity {
            let retained = Set(candidates.sorted { $0.date > $1.date }.prefix(capacity).map(\.id))
            cache = cache.filter { retained.contains($0.key) }
        }
        return result.filter { $0.date <= now && !tombstones.contains($0.sourceID) }
    }

    private static func fetch(workouts: [WorkoutSummary], now: Date) async -> [String: Entry] {
        var entries: [String: Entry] = [:]
        let manager = HealthKitManager.shared
        guard manager.isAvailable else { return [:] }
        // Batch workout objects, then run at most two associated-distance queries concurrently.
        for offset in stride(from: 0, to: workouts.count, by: 64) {
            if Task.isCancelled { break }
            let batch = Array(workouts[offset..<min(offset + 64, workouts.count)])
            let ids = Set(batch.compactMap { UUID(uuidString: $0.id) })
            let query = HKSampleQueryDescriptor(predicates: [.workout(HKQuery.predicateForObjects(with: ids))],
                                                sortDescriptors: [])
            guard let raw = try? await manager.execute(query) else { continue }
            let sports = Dictionary(batch.compactMap { item -> (String, CardioDetailSport)? in
                CardioDetailSport(item.activityType).map { (item.id, $0) }
            }, uniquingKeysWith: { first, _ in first })
            let available = raw.filter { $0.endDate <= now && sports[$0.uuid.uuidString] != nil }
            let found = Set(available.map { $0.uuid.uuidString })
            for item in batch where !found.contains(item.id) {
                entries[item.id] = Entry(evidence: [], expires: now.addingTimeInterval(600))
            }
            await withTaskGroup(of: (String, Entry)?.self) { group in
                var iterator = available.makeIterator()
                func enqueue(_ workout: HKWorkout) {
                    guard let sport = sports[workout.uuid.uuidString] else { return }
                    group.addTask {
                        if Task.isCancelled { return nil }
                        // Stairs need recorded events; no distance query is made for them.
                        if sport == .stairs, !(workout.workoutEvents ?? []).contains(where: { $0.type == .lap || $0.type == .segment }) {
                            return (workout.uuid.uuidString, Entry(evidence: [], expires: now.addingTimeInterval(600)))
                        }
                        guard let detail = try? await CardioWorkoutDetailQuery().fetch(workout: workout, sport: sport),
                              !Task.isCancelled else { return nil }
                        let evidence = derive(detail: detail, sport: sport, sourceID: workout.uuid.uuidString)
                        let expiry = now.addingTimeInterval(evidence.isEmpty || detail.distanceUnavailable ? 600 : 86_400)
                        return (workout.uuid.uuidString, Entry(evidence: evidence, expires: expiry))
                    }
                }
                for _ in 0..<2 { if let next = iterator.next() { enqueue(next) } }
                while let item = await group.next() {
                    if let (id, entry) = item { entries[id] = entry }
                    if let next = iterator.next() { enqueue(next) }
                }
            }
        }
        return entries
    }

    static func derive(detail: CardioWorkoutDetail, sport: CardioDetailSport, sourceID: String) -> [BadgeUniverseEvidence] {
        let targets: [Double]
        let prefix: String
        switch sport {
        case .running:
            targets = [400, 800, 1_000, 3_000, 5_000, 10_000, 21_097.5, 42_195]
            prefix = "run.split"
        case .cycling:
            targets = [5_000, 10_000, 20_000]
            prefix = "cycle.split"
        case .stairs:
            targets = []; prefix = ""
        }
        var result: [BadgeUniverseEvidence] = []
        for target in targets {
            var best = Double.infinity
            let key = target == 21_097.5 ? "21097p5" : String(Int(target))
            for segment in detail.badgeSegments(targetMeters: target).sorted(by: { $0.interval.end < $1.interval.end }) {
                guard segment.activeSeconds < best else { continue }
                best = segment.activeSeconds
                result.append(.init(series: "\(prefix).\(key)", date: segment.interval.end,
                                    value: best, sourceID: sourceID))
            }
        }
        let activity = sport == .stairs ? "stairClimbing" : sport.rawValue
        let intervals = detail.badgeIntervals().sorted { $0.interval.end < $1.interval.end }
        for (index, interval) in intervals.enumerated() {
            result.append(.init(series: "sport.\(activity).interval.count", date: interval.interval.end,
                                value: Double(index + 1), sourceID: sourceID))
        }
        return result
    }
}
