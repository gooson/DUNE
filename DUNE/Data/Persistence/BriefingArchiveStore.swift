import Foundation
import Observation

@MainActor @Observable
final class BriefingArchiveStore {
    private struct Archive: Codable {
        var version = 1
        var entries: [String: BriefingSnapshot] = [:]
    }

    enum ArchiveError: Error {
        case unreadable
    }

    static let shared: BriefingArchiveStore = {
        let directory = URL.applicationSupportDirectory.appending(path: "Briefings", directoryHint: .isDirectory)
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--uitesting") {
            let empty = args.contains("--ui-briefing-empty")
            let seeded = args.contains("--ui-briefing-checkin")
            let file = directory.appending(path: seeded ? (empty ? "qa-empty.json" : "qa-history.json") : "qa.json")
            if args.contains("--ui-briefing-reset") {
                try? FileManager.default.removeItem(at: file)
            }
            let store = BriefingArchiveStore(file: file)
            if seeded && !empty && store.latest == nil && !store.readFailed {
                store.seedHistory()
            }
            return store
        }
        #endif
        return BriefingArchiveStore(file: directory.appending(path: "archive-v1.json"))
    }()

    private let file: URL
    private var archive = Archive()
    private(set) var readFailed = false
    private(set) var writeFailed = false
    private var pending: Set<String> = []

    func isSaving(on day: Date, calendar: Calendar) -> Bool {
        pending.contains(BriefingSnapshot.dayKey(day, calendar: calendar))
    }

    var latest: BriefingSnapshot? { archive.entries.values.max { $0.createdAt < $1.createdAt } }
    var entries: [BriefingSnapshot] { archive.entries.values.sorted { $0.id > $1.id } }

    init(file: URL) {
        self.file = file
        reload()
    }

    func reload() {
        do {
            let decoded = try JSONDecoder().decode(Archive.self, from: Data(contentsOf: file))
            guard decoded.version == 1, decoded.entries.allSatisfy({ key, entry in
                key == entry.id && VitalSourceMetric.allCases.allSatisfy { metric in
                    guard case let .recorded(value, _) = entry.evidence[metric] else { return true }
                    return BriefingEvidence.isValid(value, metric: metric)
                }
            }) else { throw ArchiveError.unreadable }
            archive = decoded
            readFailed = false
        } catch CocoaError.fileReadNoSuchFile where archive.entries.isEmpty {
            readFailed = false
        } catch {
            readFailed = true
        }
    }

    func snapshot(on day: Date, calendar: Calendar = .current) -> BriefingSnapshot? {
        archive.entries[BriefingSnapshot.dayKey(day, calendar: calendar)]
    }

    /// Commit the exact opening before yielding to HealthKit. Losing the query only loses attribution.
    @discardableResult
    func capture(
        data: MorningBriefingData, sections: BriefingTemplateEngine.Sections,
        createdAt: Date, calendar: Calendar, canReadHealth: Bool
    ) -> Task<Void, Never>? {
        if readFailed { reload() }
        let key = BriefingSnapshot.dayKey(createdAt, calendar: calendar)
        guard !readFailed, archive.entries[key] == nil else { return nil }
        let absent = canReadHealth
            ? BriefingEvidence(sleep: .missing, rhr: .missing, hrv: .missing)
            : .unavailable
        let original = BriefingSnapshot(
            createdAt: createdAt, timeZone: calendar.timeZone, condition: data.conditionStatus.rawValue,
            sections: sections, evidence: absent.preserving(data)
        )
        do {
            try insert(original)
        } catch {
            writeFailed = true
            return nil
        }
        pending.insert(key)
        return Task {
            let evidence = await BriefingEvidenceLoader.load(
                on: createdAt, now: createdAt, calendar: calendar, canReadHealth: canReadHealth
            )
            do {
                try addSources(evidence, to: original)
            } catch {
                AppLogger.ui.notice("Could not save briefing measurement sources")
            }
            pending.remove(key)
        }
    }

    func addSources(_ observations: BriefingEvidence, to original: BriefingSnapshot) throws {
        guard !readFailed, archive.entries[original.id] == original else { return }
        let enriched = original.evidence.addingSources(from: observations, asOf: original.createdAt)
        guard enriched != original.evidence else { return }
        var updated = archive
        updated.entries[original.id] = BriefingSnapshot(
            createdAt: original.createdAt, timeZone: original.timeZone, condition: original.condition,
            sections: original.sections, evidence: enriched
        )
        try commit(updated)
    }

    func insert(_ snapshot: BriefingSnapshot) throws {
        guard !readFailed else { throw ArchiveError.unreadable }
        guard archive.entries[snapshot.id] == nil else { return }
        var updated = archive
        updated.entries[snapshot.id] = snapshot
        try commit(updated)
        writeFailed = false
    }

    private func commit(_ updated: Archive) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(updated).write(
            to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
        archive = updated
    }

    #if DEBUG
    private func seedHistory() {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        for offset in [-1, -3] {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let createdAt = calendar.date(bySettingHour: 7, minute: 12, second: 0, of: day) else { continue }
            let data = MorningBriefingData(
                conditionScore: 76, conditionStatus: .good, hrvValue: 48, hrvDelta: 4,
                rhrValue: offset == -1 ? nil : 56, rhrDelta: nil,
                sleepDurationMinutes: offset == -1 ? 425 : 444, deepSleepMinutes: nil, sleepDeltaMinutes: nil,
                recoveryInsight: nil, trainingInsight: nil, sleepDebtHours: nil,
                recentScores: [.init(date: day, score: 76)], weeklyAverage: 76, previousWeekAverage: nil,
                activeDays: 3, goalDays: 5, weatherCondition: nil, temperature: nil,
                outdoorFitnessLevel: nil, weatherInsight: nil
            )
            let original = BriefingEvidenceLoader.fixture(day: day, calendar: calendar, original: offset == -1)
            do {
                try insert(BriefingSnapshot(
                    createdAt: createdAt, timeZone: calendar.timeZone, condition: data.conditionStatus.rawValue,
                    sections: BriefingTemplateEngine.generate(from: data), evidence: original.preserving(data)
                ))
            } catch { writeFailed = true }
        }
    }
    #endif
}
