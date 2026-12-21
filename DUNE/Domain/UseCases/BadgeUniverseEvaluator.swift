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
        var result = previous
        let grouped = Dictionary(grouping: definitions.filter { !$0.isLegacyDefinition }, by: \.series)
        // Source adapters produce deterministic cumulative values. A later sync may introduce older evidence.
        let observations = evidence.filter {
            $0.value.isFinite && $0.value > 0 && !$0.sourceID.isEmpty && $0.date <= now
                && $0.date.timeIntervalSinceReferenceDate.isFinite && grouped[$0.series] != nil
        }.sorted { a, b in
            if a.date != b.date { return a.date < b.date }
            if a.series != b.series { return a.series < b.series }
            return a.sourceID < b.sourceID
        }
        // Recompute the visible best for each refreshed series; durable awards keep their
        // original evidence even when a workout is later removed.
        for entry in observations {
            guard let first = grouped[entry.series]?.first else { continue }
            let year = first.isAnnual ? calendar.component(.year, from: entry.date) : nil
            result.best.removeValue(forKey: seriesKey(first, year: year))
        }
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
        return result
    }
}
