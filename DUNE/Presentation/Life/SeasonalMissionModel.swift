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
    @ObservationIgnored private var refreshTask: Task<Void, Never>?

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

    var currentEditionYear: Int { max(2027, calendar.component(.year, from: referenceDate)) }
    var availableYears: [Int] {
        let latest = max(currentEditionYear + 1, awards.values.map(\.year).max() ?? 2027)
        return Array(2027...min(9998, latest))
    }

    func occurrences(year: Int) -> [SeasonalMissionOccurrence] {
        let catalogOccurrences: [SeasonalMissionOccurrence]
        if let cached = occurrenceCache[year] {
            catalogOccurrences = cached
        } else {
            catalogOccurrences = catalog.occurrences(year: year, calendar: calendar)
            occurrenceCache[year] = catalogOccurrences
        }
        var issued = Dictionary(uniqueKeysWithValues: catalogOccurrences.map { ($0.id, $0) })
        for award in awards.values where award.year == year {
            if let snapshot = award.occurrenceSnapshot { issued[snapshot.id] = snapshot }
        }
        return issued.values.sorted { $0.start == $1.start ? $0.id < $1.id : $0.start < $1.start }
    }

    func status(for occurrence: SeasonalMissionOccurrence) -> SeasonalMissionStatus {
        if awards[occurrence.id] != nil { return .earned }
        if referenceDate < occurrence.start { return .upcoming }
        guard occurrence.isEligibleForAward(at: referenceDate, calendar: calendar) else { return .ended }
        if referenceDate >= occurrence.end || progressByID[occurrence.id] == nil { return .checking }
        return .active
    }

    func toggleRegion(_ code: String) {
        guard catalog.definitions.contains(where: { $0.regionCode == code })
              || awards.values.contains(where: { $0.occurrenceSnapshot?.definition.regionCode == code }) else { return }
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
        var now = Date()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-seasonal-missions") { now = referenceDate }
        #endif
        await refresh(localRecords: lastRecords, canLoadHealthKitData: lastCanLoadHealthKit, now: now)
    }

    func refresh(localRecords: [ExerciseRecord], canLoadHealthKitData: Bool, now: Date = Date()) async {
        pendingRefresh = (localRecords, canLoadHealthKitData, now)
        if let refreshTask {
            await refreshTask.value
            return
        }
        isRefreshing = true
        // Keep the coalesced work alive if a SwiftUI keyed task is replaced during a query.
        let task = Task { @MainActor in
            defer {
                isRefreshing = false
                refreshTask = nil
            }
            while let request = pendingRefresh {
                pendingRefresh = nil
                await performRefresh(records: request.records, canLoad: request.canLoad, now: request.now)
            }
        }
        refreshTask = task
        await task.value
    }

    private func performRefresh(records: [ExerciseRecord], canLoad: Bool, now: Date) async {
        if tracksSystemTimeZone, calendar.timeZone != TimeZone.current {
            calendar.timeZone = .current
            occurrenceCache.removeAll()
        }
        referenceDate = now
        lastRecords = records
        lastCanLoadHealthKit = canLoad
        reloadState()
        let year = calendar.component(.year, from: now)
        let candidates = [year - 1, year, year + 1].flatMap { occurrences(year: $0) }.filter {
            awards[$0.id] == nil && $0.isEligibleForAward(at: now, calendar: calendar)
        }
        updateFeatured()
        guard !candidates.isEmpty,
              let first = candidates.map(\.start).min(),
              let floor = calendar.date(byAdding: .day, value: -SeasonalMissionRecurrence.evidenceLookbackDays, to: now),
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
            mindfulness: metrics.contains(.mindfulMinutes), sleep: metrics.contains(.sleepDays),
            calendar: calendar
        )
        // A new HealthKit or foreground signal may contain newly synchronized evidence.
        let raw = canLoad ? await evidenceService.fetch(start: start, end: end, request: request)
                          : SeasonalMissionSourceEvidence()
        let evidence = makeEvidence(raw, records: records, start: start, end: end)
        var progress: [String: SeasonalMissionProgress] = [:]
        for occurrence in candidates {
            guard let value = SeasonalMissionEvaluator.evaluate(occurrence, evidence: evidence, calendar: calendar) else { continue }
            progress[occurrence.id] = value
            if value.isComplete {
                let award = SeasonalMissionAward(
                    occurrenceID: occurrence.id, eventID: occurrence.definition.id, year: occurrence.year,
                    earnedAt: now, value: value.value, target: value.goal.target,
                    metric: value.goal.metric, artworkVersion: occurrence.artwork.version,
                    occurrenceSnapshot: occurrence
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
        let remote = visible.filter { workout in
            !validRecords.contains { self.matches(workout, record: $0) }
        }
        var values = remote.map {
            SeasonalMissionWorkout(id: $0.id, start: $0.date, duration: $0.duration,
                                   distanceMeters: $0.distance, activityType: $0.activityType)
        }
        for record in validRecords {
            let matching = record.healthKitWorkoutID.flatMap { linked[$0] }
                ?? visible.first { matches($0, record: record) }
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

    private func matches(_ workout: WorkoutSummary, record: ExerciseRecord) -> Bool {
        if let linked = record.healthKitWorkoutID, !linked.isEmpty { return linked == workout.id }
        // Independent sequential workouts can be close in time without being mirrored.
        guard record.date < workout.date.addingTimeInterval(workout.duration),
              workout.date < record.date.addingTimeInterval(record.duration) else { return false }
        return [workout].filteringAppDuplicates(against: [record]).isEmpty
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
