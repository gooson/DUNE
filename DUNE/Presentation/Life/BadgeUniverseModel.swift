import Foundation
import HealthKit
import Observation
import SwiftData
import OSLog

extension Notification.Name {
    static let badgeUniverseEvidenceDidChange = Notification.Name("badgeUniverseEvidenceDidChange")
}

/// One observable catalog for all four navigation stacks. Replay is coalesced and persisted off-main.
@MainActor
@Observable
final class BadgeUniverseModel {
    static let shared = BadgeUniverseModel()
    let definitions: [BadgeUniverseDefinition]
    let definitionsBySeries: [String: [BadgeUniverseDefinition]]
    let ringDefinitions: [BadgeUniverseDefinition]
    private(set) var awards: [String: BadgeUniverseAward] = [:]
    private(set) var best: [String: BadgeUniverseEvidence] = [:]
    private(set) var isRefreshing = false
    private(set) var refreshFailed = false
    private(set) var legacyBadges: [String: WorkoutCollectionBadge] = [:]
    enum RingState {
        case loading, connect, empty, failed
        case records(ActivityRingHistory)

        init(history: ActivityRingHistory) {
            self = history.days.isEmpty ? .empty : .records(history)
        }
    }

    private(set) var ringState: RingState = .loading
    var ringHistory: ActivityRingHistory? {
        if case .records(let history) = ringState { return history }
        return nil
    }
    private(set) var ringRefreshing = false
    @ObservationIgnored private var ringTask: Task<Void, Never>?
    struct RingQuery: Equatable {
        let day: Date
        let canRead: Bool
    }

    @ObservationIgnored private var ringQuery: RingQuery?
    @ObservationIgnored private let store: BadgeUniverseStore
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var pending = false
    @ObservationIgnored private var hasLoaded = false
    @ObservationIgnored private var latestRequest: (context: ModelContext, canLoad: Bool)?

    init(catalog: BadgeUniverseCatalog = .shared, store: BadgeUniverseStore = .shared) {
        self.definitions = catalog.definitions
        self.ringDefinitions = catalog.definitions.filter(\.isActivityRing)
        self.definitionsBySeries = Dictionary(grouping: catalog.definitions, by: \.series)
        self.store = store
    }

    var years: [Int] {
        let current = Calendar.current.component(.year, from: Date())
        return Set(awards.values.compactMap(\.year) + [current, current - 1, current + 1]).sorted(by: >)
    }

    private func editionYear(_ definition: BadgeUniverseDefinition, _ year: Int?) -> Int? {
        definition.isAnnual ? year ?? Calendar.current.component(.year, from: Date()) : nil
    }

    func award(for definition: BadgeUniverseDefinition, year: Int? = nil) -> BadgeUniverseAward? {
        awards[definition.awardID(year: editionYear(definition, year))]
    }

    func best(for definition: BadgeUniverseDefinition, year: Int? = nil) -> BadgeUniverseEvidence? {
        best[BadgeUniverseEvaluator.seriesKey(definition, year: editionYear(definition, year))]
    }

    func isEarned(_ definition: BadgeUniverseDefinition, year: Int? = nil) -> Bool {
        award(for: definition, year: year) != nil ||
            (!definition.legacyKey.isEmpty && legacyBadges[definition.legacyKey]?.isUnlocked == true)
    }

    func legacyEarnedDate(for definition: BadgeUniverseDefinition) -> Date? {
        legacyBadges[definition.legacyKey]?.earnedAt
    }

    func legacyBadge(for definition: BadgeUniverseDefinition) -> WorkoutCollectionBadge? {
        guard let badge = legacyBadges[definition.legacyKey], badge.isUnlocked else { return nil }
        return badge
    }

    func isAwaitingEvidence(_ definition: BadgeUniverseDefinition, year: Int? = nil) -> Bool {
        !isEarned(definition, year: year) && best(for: definition, year: year) == nil
            && (definition.requiresAdditionalEvidence || Self.requiresUnrecordedSource(definition.series))
    }

    private static func requiresUnrecordedSource(_ series: String) -> Bool {
        series.contains(".rounds") || series == "all.recovery" ||
            series == "all.zone2" || series == "all.zone2-total" ||
            series == "life.habit-total" || series == "life.habit-days" || series.hasPrefix("life.habit.") ||
            series == "life.habit-variety" || series == "sleep.stages-data" || series == "sleep.efficiency" ||
            series == "sleep.efficiency-days" || series == "sleep.regularity" || series == "sleep.regularity-days"
    }

    func artworkName(for definition: BadgeUniverseDefinition, year: Int? = nil) -> String? {
        if let year = editionYear(definition, year) { return definition.artworkByYear?[String(year)] }
        return definition.artworkName
    }

    func refresh(context: ModelContext, canLoadHealthKitData: Bool) async {
        latestRequest = (context, canLoadHealthKitData)
        if let refreshTask {
            pending = true
            await refreshTask.value
            return
        }
        let task = Task { @MainActor in
            isRefreshing = true
            defer { isRefreshing = false; refreshTask = nil }
            repeat {
                pending = false
                guard let request = latestRequest else { break }
                await runRefresh(context: request.context, canLoad: request.canLoad)
            } while pending
        }
        refreshTask = task
        await task.value
    }

    #if DEBUG
    @ObservationIgnored private var ringScenario = ActivityRingFixture.Scenario.current
    #endif

    private static let ringRequestKey = "hasRequestedActivityRingAccess"

    func refreshRings(canRead: Bool, requestAccess: Bool = false, retry: Bool = false) async {
        let query = RingQuery(day: Calendar.current.startOfDay(for: Date()), canRead: canRead)
        while let running = ringTask {
            let needsNewQuery = requestAccess || retry || ringQuery != query
            await running.value
            if !needsNewQuery { return }
        }
        ringQuery = query
        let task = Task { @MainActor in
            ringRefreshing = true
            defer {
                ringTask = nil
                ringRefreshing = false
            }
            do {
                let now = Date()
                let calendar = Calendar.current
                #if DEBUG
                if let scenario = ringScenario {
                    if requestAccess, scenario == .offer { ringScenario = .empty }
                    if retry { ringScenario = .records }
                    switch ringScenario {
                    case .offer: ringState = .connect; return
                    case .empty: ringState = .empty; return
                    case .failed: ringState = .failed; return
                    case .past, .records, nil:
                        let history = ActivityRingFixture.history(calendar: calendar, missingToday: ringScenario == .past)
                        try await updateRingAwards(history, now: now, calendar: calendar)
                        return
                    }
                }
                #endif
                guard let history = try await readRings(now: now, calendar: calendar, canRead: canRead, requestAccess: requestAccess) else {
                    ringState = .connect
                    return
                }
                try await updateRingAwards(history, now: now, calendar: calendar)
            } catch let error as HKError where error.code == .errorUserCanceled {
                ringState = .connect
            } catch let error as HKError where error.code == .errorAuthorizationDenied && !requestAccess {
                ringState = .empty
            } catch {
                ringState = .failed
                AppLogger.data.error("Could not refresh activity rings")
            }
        }
        ringTask = task
        await task.value
    }

    private func updateRingAwards(_ history: ActivityRingHistory, now: Date, calendar: Calendar) async throws {
        let state = RingState(history: history)
        guard case .records = state else {
            ringState = state
            return
        }
        let result = try await store.update(
            definitions: definitions, evidence: [], now: now, calendar: calendar,
            ringHistory: history, ringsOnly: true
        )
        ringState = state
        awards = result.awards
        best = result.best
    }

    private func readRings(
        now: Date, calendar: Calendar, canRead: Bool, requestAccess: Bool
    ) async throws -> ActivityRingHistory? {
        let manager = HealthKitManager.shared
        if requestAccess {
            try await manager.requestActivityRingAccess()
            UserDefaults.standard.set(true, forKey: Self.ringRequestKey)
        } else {
            // A completed ring-only request must survive relaunch without unlocking other HealthKit queries.
            guard canRead || UserDefaults.standard.bool(forKey: Self.ringRequestKey) else { return nil }
            if try await manager.needsActivityRingRequest() { return nil }
        }
        return try await manager.activityRingHistory(now: now, calendar: calendar)
    }

    private func runRefresh(context: ModelContext, canLoad: Bool) async {
        refreshFailed = false
        async let rings: Void = refreshRings(canRead: canLoad)
        let now = Date()
        let calendar = Calendar.current
        do {
            if !hasLoaded {
                let cached = try await store.load()
                awards = cached.awards
                best = cached.best
                hasLoaded = true
            }
            legacyBadges = Dictionary(PersonalRecordStore.shared.collectionBadges().map { ($0.id, $0) },
                                      uniquingKeysWith: { first, _ in first })
            let tombstones = DeletedWorkoutTombstoneStore.shared.tombstonedIDs
            // Both adapters read only. Main actor access to SwiftData models stays inside their loaders.
            let workout = await BadgeUniverseWorkoutEvidence.load(context: context, canLoadHealthKitData: canLoad,
                                                                    now: now, calendar: calendar)
            let health = await BadgeUniverseHealthEvidence.load(context: context, canLoadHealthKitData: canLoad,
                                                                  now: now, calendar: calendar)
            await rings
            // Cumulative observations already include prior sessions. Replay if a deletion
            // arrived during collection so later observations cannot retain a deleted contribution.
            guard tombstones == DeletedWorkoutTombstoneStore.shared.tombstonedIDs else {
                pending = true
                return
            }
            let evidence = workout + health + legacyEvidence()
            let result = try await store.update(definitions: definitions, evidence: evidence, now: now, calendar: calendar)
            awards = result.awards
            best = result.best
        } catch {
            refreshFailed = true
            AppLogger.data.error("Could not update badge collection")
        }
    }

    /// Only typed, equal-threshold legacy milestone measurements are promoted. Undated or
    /// unmeasured original awards remain in the original workout collection without fabricated values.
    private func legacyEvidence() -> [BadgeUniverseEvidence] {
        definitions.compactMap { definition in
            guard !definition.legacyKey.isEmpty, !definition.isLegacyDefinition,
                  let badge = legacyBadges[definition.legacyKey], badge.isUnlocked,
                  let date = badge.earnedAt, let award = badge.award,
                  case .milestone(let milestone) = award.kind else { return nil }
            let value: Double
            let target: Double
            switch milestone.metric {
            case .distanceMeters: value = milestone.achievedValue / 1_000; target = milestone.threshold / 1_000
            case .durationSeconds: value = milestone.achievedValue / 60; target = milestone.threshold / 60
            case .stepCount: value = milestone.achievedValue; target = milestone.threshold
            }
            guard target == definition.threshold, definition.qualifies(value) else { return nil }
            return BadgeUniverseEvidence(series: definition.series, date: date, value: value,
                                         sourceID: badge.workoutID ?? "legacy-\(badge.id)")
        }
    }

}
