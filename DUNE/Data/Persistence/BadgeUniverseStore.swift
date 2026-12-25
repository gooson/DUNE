import Foundation

/// Atomic, file-protected local ledger independent of workout, HealthKit and SwiftData writes.
/// The record is additive and can be restored from genuine history on another device.
actor BadgeUniverseStore {
    static let shared: BadgeUniverseStore = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--uitesting"),
           ProcessInfo.processInfo.arguments.contains("--ui-grand-badge-single-image") {
            return BadgeUniverseStore(grandPosterFixture: BadgeUniverseCatalog.shared.definitions)
        }
        if ProcessInfo.processInfo.arguments.contains("--uitesting") || ProcessInfo.processInfo.arguments.contains("--ui-testing") || ProcessInfo.processInfo.arguments.contains("--ui-test-badge-universe") || ProcessInfo.processInfo.arguments.contains("--seed-mock") {
            return BadgeUniverseStore(url: nil)
        }
        #endif
        return BadgeUniverseStore()
    }()
    private let url: URL?
    private var memory = BadgeUniverseEvaluator.Result()

    init(url: URL? = URL.applicationSupportDirectory.appending(path: "BadgeUniverse/v1.json")) {
        self.url = url
    }

    #if DEBUG
    /// A dedicated, in-memory UI fixture for verifying a large, visually repetitive decorated collection.
    private init(grandPosterFixture definitions: [BadgeUniverseDefinition]) {
        url = nil
        let now = Date()
        let earned = definitions.filter { !$0.isLegacyDefinition && $0.qualifies($0.threshold) }
        let strength = earned.filter { $0.collection == "근력·세부 운동" }
        let other = earned.filter { $0.collection != "근력·세부 운동" }
        let sample = Array(strength.prefix(815)) + Array(other.prefix(100))
        for (index, definition) in sample.enumerated() {
            let date = now.addingTimeInterval(-Double(index + 1))
            let year = definition.isAnnual ? Calendar.current.component(.year, from: date) : nil
            let id = definition.awardID(year: year)
            memory.awards[id] = BadgeUniverseAward(id: id, badgeID: definition.id, year: year, earnedAt: date,
                                                   value: definition.threshold, sourceID: "ui-grand-badge-\(index)")
        }
    }
    #endif

    func load() throws -> BadgeUniverseEvaluator.Result {
        guard let url else { return memory }
        do {
            if FileManager.default.fileExists(atPath: url.deletingLastPathComponent().path) {
                try excludeDirectoryFromBackup(url.deletingLastPathComponent())
            }
            return try JSONDecoder().decode(BadgeUniverseEvaluator.Result.self, from: Data(contentsOf: url))
        } catch CocoaError.fileReadNoSuchFile {
            return .init()
        }
    }

    func update(definitions: [BadgeUniverseDefinition], evidence: [BadgeUniverseEvidence],
                now: Date, calendar: Calendar, ringHistory: ActivityRingHistory? = nil,
                ringsOnly: Bool = false) throws -> BadgeUniverseEvaluator.Result {
        let previous = try load()
        var result = BadgeUniverseEvaluator.evaluate(
            definitions: definitions, evidence: evidence + (ringHistory?.evidence(for: definitions) ?? []),
            previous: previous, now: now, calendar: calendar
        )
        // A partial refresh must not erase progress from other sources.
        for (key, point) in previous.best {
            let ring = key == ActivityRingHistory.cumulative || key == ActivityRingHistory.streak
            if (ringsOnly && !ring) || (ring && ringHistory == nil) {
                result.best[key] = point
            }
        }
        guard result != previous else { return previous }
        if let url {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try excludeDirectoryFromBackup(url.deletingLastPathComponent())
            try JSONEncoder().encode(result).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } else {
            memory = result
        }
        return result
    }

    private func excludeDirectoryFromBackup(_ url: URL) throws {
        var directory = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
    }
}
