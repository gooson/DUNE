import Foundation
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
    private(set) var awards: [String: BadgeUniverseAward] = [:]
    private(set) var best: [String: BadgeUniverseEvidence] = [:]
    private(set) var isRefreshing = false
    private(set) var refreshFailed = false
    private(set) var legacyBadges: [String: WorkoutCollectionBadge] = [:]
    @ObservationIgnored private let store: BadgeUniverseStore
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var pending = false
    @ObservationIgnored private var hasLoaded = false
    @ObservationIgnored private var latestRequest: (context: ModelContext, canLoad: Bool)?

    init(catalog: BadgeUniverseCatalog = .shared, store: BadgeUniverseStore = .shared) {
        self.definitions = catalog.definitions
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

    func isAwaitingEvidence(_ definition: BadgeUniverseDefinition, year: Int? = nil) -> Bool {
        !isEarned(definition, year: year) && best(for: definition, year: year) == nil
            && (definition.requiresAdditionalEvidence || Self.requiresUnrecordedSource(definition.series))
    }

    private static func requiresUnrecordedSource(_ series: String) -> Bool {
        series.hasSuffix(".notes") || series.contains(".rounds") || series == "all.recovery" ||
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

    private func runRefresh(context: ModelContext, canLoad: Bool) async {
        refreshFailed = false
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
            // Both adapters read only. Main actor access to SwiftData models stays inside their loaders.
            async let workout = BadgeUniverseWorkoutEvidence.load(context: context, canLoadHealthKitData: canLoad,
                                                                    now: now, calendar: calendar)
            async let health = BadgeUniverseHealthEvidence.load(context: context, canLoadHealthKitData: canLoad,
                                                                  now: now, calendar: calendar)
            let legacy = legacyEvidence()
            let evidence = await workout + health + legacy
            let result = try await store.update(definitions: definitions, evidence: evidence, now: now, calendar: calendar)
            awards = result.awards
            best = result.best
            let collectionEvidence = Self.collectionEvidence(definitions: definitions, awards: awards)
            if !collectionEvidence.isEmpty {
                let result = try await store.update(definitions: definitions, evidence: collectionEvidence,
                                                    now: now, calendar: calendar)
                awards = result.awards
                best = result.best
            }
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

    private static func collectionEvidence(definitions: [BadgeUniverseDefinition], awards: [String: BadgeUniverseAward]) -> [BadgeUniverseEvidence] {
        let collectionByID = Dictionary(definitions.map { ($0.id, $0.collection) }, uniquingKeysWith: { first, _ in first })
        let ordered = awards.values.sorted { a, b in
            a.earnedAt == b.earnedAt ? a.id < b.id : a.earnedAt < b.earnedAt
        }
        var earned = Set<String>()
        return ordered.compactMap { award in
            guard let collection = collectionByID[award.badgeID], !award.badgeID.hasPrefix("mix.collection-families."),
                  earned.insert(collection).inserted else { return nil }
            return BadgeUniverseEvidence(series: "mix.collection-families", date: award.earnedAt,
                                         value: Double(earned.count), sourceID: award.id)
        }
    }
}
