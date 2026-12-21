import Foundation

/// Evidence adapters emit the observed series value on the actual record date, including cumulative
/// observations. Replay evaluates each threshold independently, even when a session crosses several.
enum BadgeUniverseEvaluator {
    struct Result: Codable, Sendable, Equatable {
        var awards: [String: BadgeUniverseAward] = [:]
        var best: [String: BadgeUniverseEvidence] = [:]
    }

    static func seriesKey(_ definition: BadgeUniverseDefinition, year: Int?) -> String {
        if definition.isAnnual, let year { return "\(definition.series):\(year)" }
        return definition.series
    }

    static func evaluate(definitions: [BadgeUniverseDefinition], evidence: [BadgeUniverseEvidence],
                         previous: Result = .init(), now: Date, calendar: Calendar) -> Result {
        var result = Result(awards: previous.awards, best: [:])
        let grouped = Dictionary(grouping: definitions.filter { !$0.isLegacyDefinition }, by: \.series)
        // Source adapters produce deterministic cumulative values. A later sync may introduce older evidence.
        let exerciseDays = Dictionary(grouping: evidence.filter { $0.series == "all.active-days" }, by: { calendar.startOfDay(for: $0.date) })
        let mindDays = Dictionary(grouping: evidence.filter { $0.series == "life.mindful-days" }, by: { calendar.startOfDay(for: $0.date) })
        let completedDays = Set(exerciseDays.keys).intersection(mindDays.keys).sorted()
        let combined = completedDays.enumerated().compactMap { index, day -> BadgeUniverseEvidence? in
            guard let exercise = exerciseDays[day]?.first, let mindful = mindDays[day]?.first else { return nil }
            return BadgeUniverseEvidence(series: "mix.active-mind", date: max(exercise.date, mindful.date),
                                         value: Double(index + 1), sourceID: "active-mind-\(day.timeIntervalSince1970)")
        }
        let observations = (evidence + combined).filter {
            $0.value.isFinite && $0.value > 0 && !$0.sourceID.isEmpty && $0.date <= now
                && $0.date.timeIntervalSinceReferenceDate.isFinite && grouped[$0.series] != nil
        }.sorted { a, b in
            if a.date != b.date { return a.date < b.date }
            if a.series != b.series { return a.series < b.series }
            return a.sourceID < b.sourceID
        }
        // Current best is reconstructed from this refresh, while the durable award ledger stays additive.
        for entry in observations {
            guard let tiers = grouped[entry.series], let first = tiers.first else { continue }
            let year = first.isAnnual ? calendar.component(.year, from: entry.date) : nil
            let key = seriesKey(first, year: year)
            if let current = result.best[key] {
                let isBetter = first.lowerIsBetter ? entry.value < current.value : entry.value > current.value
                if isBetter || entry.value == current.value && entry.date < current.date {
                    result.best[key] = entry
                }
            } else {
                result.best[key] = entry
            }
            for tier in tiers where tier.qualifies(entry.value) {
                let id = tier.awardID(year: year)
                // Preserve the first confirmed record and its actual value. Move earlier only on real evidence.
                if let existing = result.awards[id], existing.earnedAt <= entry.date { continue }
                result.awards[id] = BadgeUniverseAward(id: id, badgeID: tier.id, year: year,
                    earnedAt: entry.date, value: entry.value, sourceID: entry.sourceID)
            }
        }
        if let tiers = grouped["mix.collection-families"] {
            let collectionByID = Dictionary(definitions.map { ($0.id, $0.collection) }, uniquingKeysWith: { first, _ in first })
            let ordered = result.awards.values.sorted { a, b in a.earnedAt == b.earnedAt ? a.id < b.id : a.earnedAt < b.earnedAt }
            var collections = Set<String>()
            for award in ordered where !award.badgeID.hasPrefix("mix.collection-families.") {
                guard let collection = collectionByID[award.badgeID], collections.insert(collection).inserted else { continue }
                let value = Double(collections.count)
                let evidence = BadgeUniverseEvidence(series: "mix.collection-families", date: award.earnedAt, value: value, sourceID: award.id)
                result.best[evidence.series] = evidence
                for tier in tiers where tier.qualifies(value) {
                    if let existing = result.awards[tier.id], existing.earnedAt <= evidence.date { continue }
                    result.awards[tier.id] = BadgeUniverseAward(id: tier.id, badgeID: tier.id, year: nil,
                        earnedAt: evidence.date, value: value, sourceID: evidence.sourceID)
                }
            }
        }
        return result
    }
}
