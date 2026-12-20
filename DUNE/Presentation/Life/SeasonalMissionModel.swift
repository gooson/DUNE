import Foundation
import Observation
import OSLog

// The grace period is checking, not a second active participation window.
enum SeasonalMissionStatus: String, Sendable {
    case upcoming, active, checking, earned, ended
}

@MainActor
@Observable
final class SeasonalMissionModel {
    static let shared = SeasonalMissionModel()

    let catalog: SeasonalMissionCatalog
    private(set) var referenceDate: Date
    private(set) var awards: [String: SeasonalMissionAward] = [:]
    private(set) var interestRegions: Set<String> = []
    private(set) var progressByID: [String: SeasonalMissionProgress] = [:]
    private(set) var isRefreshing = false
    private(set) var active: [SeasonalMissionOccurrence] = []
    private(set) var upcoming: [SeasonalMissionOccurrence] = []
    private(set) var activeAndUpcoming: [SeasonalMissionOccurrence] = []
    private(set) var latestEarned: SeasonalMissionAward?
    var featuredOccurrence: SeasonalMissionOccurrence? { activeAndUpcoming.first }

    @ObservationIgnored private let store: SeasonalMissionStore
    @ObservationIgnored private let evidenceService: any SeasonalMissionEvidenceFetching
    @ObservationIgnored private let tombstones: DeletedWorkoutTombstoneStore
    @ObservationIgnored private var calendar: Calendar
    @ObservationIgnored private let tracksSystemTimeZone: Bool
    @ObservationIgnored private var occurrenceCache: [Int: [SeasonalMissionOccurrence]] = [:]
    @ObservationIgnored private var lastRecords: [ExerciseRecord] = []
    @ObservationIgnored private var lastCanLoadHealthKit = false
    @ObservationIgnored private var pendingRefresh: (records: [ExerciseRecord], canLoad: Bool, now: Date)?
    @ObservationIgnored private var lastQuerySignature: Int?
    @ObservationIgnored private var lastQueryDate: Date?
    @ObservationIgnored private var cachedEvidence = SeasonalMissionSourceEvidence()

    init(
        catalog: SeasonalMissionCatalog = .shared,
        store: SeasonalMissionStore = .shared,
        evidenceService: any SeasonalMissionEvidenceFetching = SeasonalMissionEvidenceService(),
        tombstones: DeletedWorkoutTombstoneStore = .shared,
        calendar: Calendar = .current,
        now: Date = Date()
    ) {
        self.catalog = catalog
        self.store = store
        self.evidenceService = evidenceService
        self.tombstones = tombstones
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        self.calendar = gregorian
        tracksSystemTimeZone = calendar == Calendar.current
        referenceDate = now
        reloadState()
        updateFeatured()
    }

    func occurrences(year: Int) -> [SeasonalMissionOccurrence] {
        if let cached = occurrenceCache[year] { return cached }
        let result = catalog.occurrences(year: year, calendar: calendar)
        occurrenceCache[year] = result
        return result
    }

    func status(for occurrence: SeasonalMissionOccurrence) -> SeasonalMissionStatus {
        if awards[occurrence.id] != nil { return .earned }
        if referenceDate < occurrence.start { return .upcoming }
        guard occurrence.isEligibleForAward(at: referenceDate, calendar: calendar) else { return .ended }
        if referenceDate >= occurrence.end || progressByID[occurrence.id] == nil { return .checking }
        return .active
    }

    func toggleRegion(_ code: String) {
        guard catalog.definitions.contains(where: { $0.regionCode == code }) else { return }
        var updated = interestRegions
        if updated.contains(code) { updated.remove(code) } else { updated.insert(code) }
        do {
            try store.setInterestRegions(updated)
            interestRegions = updated
            updateFeatured()
        } catch {
            AppLogger.healthKit.error("Seasonal preferences retained after storage failure: \(error.localizedDescription)")
        }
    }

    func refreshLastEvidence() async {
        // Explicit user refresh bypasses the foreground query throttle.
        lastQueryDate = nil
        var now = Date()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-seasonal-missions") { now = referenceDate }
        #endif
        await refresh(localRecords: lastRecords, canLoadHealthKitData: lastCanLoadHealthKit, now: now)
    }

    func refresh(localRecords: [ExerciseRecord], canLoadHealthKitData: Bool, now: Date = Date()) async {
        pendingRefresh = (localRecords, canLoadHealthKitData, now)
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        // A record-change arriving during a query is coalesced, not silently dropped.
        while let request = pendingRefresh {
            pendingRefresh = nil
            guard !Task.isCancelled else { return }
            await performRefresh(records: request.records, canLoad: request.canLoad, now: request.now)
        }
    }

    private func performRefresh(records: [ExerciseRecord], canLoad: Bool, now: Date) async {
        if tracksSystemTimeZone, calendar.timeZone != TimeZone.current {
            calendar.timeZone = .current
            occurrenceCache.removeAll()
            lastQueryDate = nil
        }
        referenceDate = now
        lastRecords = records
        lastCanLoadHealthKit = canLoad
        reloadState()
        let year = calendar.component(.year, from: now)
        let candidates = [year - 1, year].flatMap { occurrences(year: $0) }.filter {
            awards[$0.id] == nil && $0.isEligibleForAward(at: now, calendar: calendar)
        }
        updateFeatured()
        guard !candidates.isEmpty,
              let first = candidates.map(\.start).min(),
              let floor = calendar.date(byAdding: .day, value: -45, to: now),
              let launch = calendar.date(from: DateComponents(year: 2027, month: 1, day: 1)) else {
            progressByID = [:]
            return
        }
        let start = max(first, floor, launch)
        let end = now
        guard start < end else { return }
        let metrics = Set(candidates.flatMap { $0.definition.goals.map(\.metric) })
        let request = SeasonalMissionEvidenceRequest(
            workouts: !metrics.isDisjoint(with: [.workoutMinutes, .workoutMeters, .workoutDays]),
            mindfulness: metrics.contains(.mindfulMinutes), sleep: metrics.contains(.sleepDays)
        )
        var hasher = Hasher()
        hasher.combine(canLoad)
        hasher.combine(calendar.timeZone.identifier)
        for id in candidates.map(\.id).sorted() { hasher.combine(id) }
        let signature = hasher.finalize()
        let elapsed = lastQueryDate.map { now.timeIntervalSince($0) } ?? .infinity
        let raw: SeasonalMissionSourceEvidence
        if canLoad, elapsed >= 0, elapsed < 30, lastQuerySignature == signature {
            raw = cachedEvidence
        } else if canLoad {
            raw = await evidenceService.fetch(start: start, end: end, request: request)
            guard !Task.isCancelled else { return }
            cachedEvidence = raw
            lastQueryDate = now
            lastQuerySignature = signature
        } else {
            raw = SeasonalMissionSourceEvidence()
            cachedEvidence = raw
            lastQueryDate = nil
        }
        let evidence = makeEvidence(raw, records: records, start: start, end: end)
        var progress: [String: SeasonalMissionProgress] = [:]
        for occurrence in candidates {
            guard let value = SeasonalMissionEvaluator.evaluate(occurrence, evidence: evidence, calendar: calendar) else { continue }
            progress[occurrence.id] = value
            if value.isComplete {
                let award = SeasonalMissionAward(
                    occurrenceID: occurrence.id, eventID: occurrence.definition.id, year: occurrence.year,
                    earnedAt: now, value: value.value, target: value.goal.target,
                    metric: value.goal.metric, artworkVersion: occurrence.artwork.version
                )
                do { try store.record(award) }
                catch { AppLogger.healthKit.error("Seasonal award retained after storage failure: \(error.localizedDescription)") }
            }
        }
        guard !Task.isCancelled else { return }
        progressByID = progress
        reloadState()
        updateFeatured()
    }

    private func makeEvidence(
        _ raw: SeasonalMissionSourceEvidence, records: [ExerciseRecord], start: Date, end: Date
    ) -> SeasonalMissionEvidence {
        let deleted = tombstones.tombstonedIDs
        let locals = records.filter {
            $0.date >= start && $0.date < end && !$0.isFromHealthKit
                && !deleted.contains("record-" + $0.id.uuidString)
                && !($0.healthKitWorkoutID.map(deleted.contains) ?? false)
                && $0.duration.isFinite && $0.duration > 0 && $0.duration <= 86_400
                && $0.date.addingTimeInterval($0.duration) <= end
        }
        // Imported rows may remain useful offline, but only explicit linked identities are retained.
        let imports = records.filter {
            $0.isFromHealthKit && $0.healthKitWorkoutID?.isEmpty == false
                && $0.date >= start && $0.date < end && $0.duration.isFinite && $0.duration > 0
                && $0.duration <= 86_400 && $0.date.addingTimeInterval($0.duration) <= end
                && !deleted.contains("record-" + $0.id.uuidString)
                && !($0.healthKitWorkoutID.map(deleted.contains) ?? false)
        }
        let validRecords = locals + imports
        let visible = (raw.workouts ?? []).filter {
            !deleted.contains($0.id) && $0.date >= start && $0.date < end
                && $0.duration.isFinite && $0.duration > 0 && $0.duration <= 86_400
                && $0.date.addingTimeInterval($0.duration) <= end
        }
        var linked: [String: WorkoutSummary] = [:]
        for workout in visible where linked[workout.id] == nil { linked[workout.id] = workout }
        let remote = visible.filteringAppDuplicates(against: validRecords, tombstonedIDs: deleted)
        var values = remote.map {
            SeasonalMissionWorkout(id: $0.id, start: $0.date, duration: $0.duration,
                                   distanceMeters: $0.distance, activityType: $0.activityType)
        }
        for record in validRecords {
            let matching = record.healthKitWorkoutID.flatMap { linked[$0] }
                ?? visible.first { [$0].filteringAppDuplicates(against: [record]).isEmpty }
            let type = matching?.activityType ?? WorkoutActivityType(rawValue: record.exerciseType)
                ?? record.exerciseDefinitionID.flatMap { WorkoutActivityType(rawValue: $0) ?? WorkoutActivityType.infer(from: $0) }
                ?? WorkoutActivityType.infer(from: record.exerciseType)
                ?? (record.hasSetData ? .traditionalStrengthTraining : .other)
            values.append(SeasonalMissionWorkout(
                id: matching?.id ?? record.healthKitWorkoutID ?? "record-\(record.id.uuidString)",
                start: matching?.date ?? record.date, duration: matching?.duration ?? record.duration,
                distanceMeters: matching?.distance ?? record.distance.map { LifeAutoAchievementService.legacyDistanceKm($0) * 1_000 },
                activityType: type
            ))
        }
        return SeasonalMissionEvidence(
            workouts: raw.workouts != nil || !values.isEmpty ? values : nil,
            mindfulIntervals: raw.mindfulIntervals?.filter { $0.end <= end },
            sleepDates: raw.sleepDates?.filter { $0 < end }
        )
    }

    private func reloadState() {
        do {
            let state = try store.load()
            awards = state.awards
            interestRegions = state.interestRegions
            latestEarned = awards.values.max { $0.earnedAt < $1.earnedAt }
        } catch {
            // Keep the last successfully loaded view and every original byte on disk.
            AppLogger.healthKit.error("Seasonal state unavailable; existing bytes preserved: \(error.localizedDescription)")
        }
    }

    private func updateFeatured() {
        let year = max(2027, calendar.component(.year, from: referenceDate))
        let all = [year - 1, year, year + 1].flatMap { occurrences(year: $0) }.filter {
            $0.definition.regionCode.map(interestRegions.contains) ?? true
        }
        active = all.filter { $0.start <= referenceDate && referenceDate < $0.end && awards[$0.id] == nil }
        upcoming = all.filter { $0.start > referenceDate }
        activeAndUpcoming = active + upcoming
    }
}
