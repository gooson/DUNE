import Foundation
import Testing
@testable import DUNE

@MainActor
@Suite("Briefing archive")
struct BriefingArchiveTests {
    private let created = Date(timeIntervalSince1970: 1_767_225_600) // 2026-01-01 00:00 UTC
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private var data: MorningBriefingData {
        MorningBriefingData(
            conditionScore: 74, conditionStatus: .good, hrvValue: 48, hrvDelta: 3,
            rhrValue: nil, rhrDelta: nil, sleepDurationMinutes: 425, deepSleepMinutes: nil, sleepDeltaMinutes: nil,
            recoveryInsight: nil, trainingInsight: nil, sleepDebtHours: nil,
            recentScores: [.init(date: created, score: 74)], weeklyAverage: 74, previousWeekAverage: nil,
            activeDays: 3, goalDays: 5, weatherCondition: "Sunny", temperature: 4,
            outdoorFitnessLevel: nil, weatherInsight: "Morning walk"
        )
    }

    private func snapshot(at date: Date) -> BriefingSnapshot {
        BriefingSnapshot(
            createdAt: date, timeZone: calendar.timeZone, condition: data.conditionStatus.rawValue,
            sections: BriefingTemplateEngine.generate(from: data),
            evidence: .init(sleep: .recorded(425, nil), rhr: .missing, hrv: .recorded(48, nil))
        )
    }

    private var temporaryDirectory: URL {
        FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    }

    @Test
    func firstOpeningWinsAcrossConcurrentOpeningsAndRelaunch() async throws {
        let directory = temporaryDirectory
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "test.json")
        let store = BriefingArchiveStore(file: file)
        let sections = BriefingTemplateEngine.generate(from: data)
        let task = try #require(store.capture(data: data, sections: sections, createdAt: created,
                                              calendar: calendar, canReadHealth: false))
        // No suspension yet. A new process must already see the original without relying on HealthKit.
        let immediate = BriefingArchiveStore(file: file)
        #expect(immediate.latest?.createdAt == created)
        #expect(immediate.latest?.sections == sections)
        #expect(immediate.latest?.evidence.sleep == .recorded(425, nil))
        #expect(immediate.capture(data: data, sections: sections, createdAt: created.addingTimeInterval(1),
                                  calendar: calendar, canReadHealth: false) == nil)
        let duplicate = store.capture(data: data, sections: sections, createdAt: created.addingTimeInterval(60),
                                      calendar: calendar, canReadHealth: false)
        #expect(duplicate == nil)
        await task.value
        #expect(!store.isSaving(on: created, calendar: calendar))
        try store.insert(snapshot(at: created.addingTimeInterval(120)))
        let reopened = BriefingArchiveStore(file: file)
        let entry = try #require(reopened.snapshot(on: created, calendar: calendar))
        #expect(entry.createdAt == created)
        #expect(entry.sections == sections)
        #expect(entry.evidence.sleep == .recorded(425, nil))
        #expect(entry.evidence.rhr == .unavailable)
        #expect(reopened.entries.count == 1)
    }

    @Test
    func enrichmentOnlyAddsMatchingAttributionToFirstOpening() throws {
        let directory = temporaryDirectory
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "test.json")
        let store = BriefingArchiveStore(file: file)
        let entry = snapshot(at: created)
        try store.insert(entry)
        let source = BriefingEvidence.Source(measuredAt: created, names: ["Test"], receivedAt: created)
        let observations = BriefingEvidence(sleep: .recorded(425, source), rhr: .recorded(56, source),
                                            hrv: .recorded(48, source))
        try store.addSources(observations, to: entry)
        try store.addSources(.unavailable, to: entry)
        let saved = try #require(BriefingArchiveStore(file: file).latest)
        #expect(saved.sections == entry.sections)
        #expect(saved.createdAt == entry.createdAt)
        #expect(saved.evidence.sleep == .recorded(425, source))
        #expect(saved.evidence.rhr == .missing)
        #expect(saved.evidence.hrv == .recorded(48, nil))
    }

    @Test
    func midnightAndOriginalTimeZoneRemainDistinct() throws {
        let directory = temporaryDirectory
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "test.json")
        let store = BriefingArchiveStore(file: file)
        let previous = snapshot(at: created.addingTimeInterval(-1))
        let current = snapshot(at: created)
        try store.insert(current)
        try store.insert(previous)
        var western = calendar
        western.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let reopened = BriefingArchiveStore(file: file)
        #expect(previous.id == "2025-12-31")
        #expect(current.id == "2026-01-01")
        #expect(reopened.snapshot(on: created, calendar: western) == previous)
        #expect(reopened.snapshot(on: created, calendar: calendar) == current)
        #expect(reopened.latest == current)
    }

    @Test
    func corruptOrNewerFileIsNeverReplaced() throws {
        let directory = temporaryDirectory
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: "test.json")
        for content in ["broken", #"{"version":2,"entries":{}}"#] {
            let bytes = Data(content.utf8)
            try bytes.write(to: file)
            let store = BriefingArchiveStore(file: file)
            #expect(store.readFailed)
            #expect(throws: BriefingArchiveStore.ArchiveError.self) { try store.insert(snapshot(at: created)) }
            #expect(try Data(contentsOf: file) == bytes)
        }
    }

    @Test
    func failedWriteKeepsPriorCommittedState() throws {
        let directory = temporaryDirectory
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "test.json")
        let store = BriefingArchiveStore(file: file)
        let entry = snapshot(at: created)
        try store.insert(entry)
        let backup = directory.appending(path: "backup.json")
        try FileManager.default.moveItem(at: file, to: backup)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
        let next = snapshot(at: created.addingTimeInterval(86_400))
        #expect(throws: (any Error).self) { try store.insert(next) }
        #expect(store.entries == [entry])
        #expect(BriefingArchiveStore(file: backup).latest == entry)
    }

    @Test
    func onlyMatchingValuesRetainAttributionAndInvalidInputIsUnavailable() {
        let source = BriefingEvidence.Source(measuredAt: created, names: ["Test"], receivedAt: created)
        let observed = BriefingEvidence(sleep: .recorded(444, source), rhr: .recorded(56, source),
                                        hrv: .recorded(48, source), hrvBasis: .sameDayRecord)
        let saved = observed.preserving(data)
        #expect(saved.sleep == .recorded(425, nil))
        #expect(saved.rhr == .missing)
        #expect(saved.hrv == .recorded(48, source))
        #expect(saved.sleep.compared(to: observed.sleep) == .changed)
        #expect(saved.rhr.compared(to: observed.rhr) == .added)
        #expect(saved.hrv.compared(to: observed.hrv) == .unchanged)
        #expect(saved.hrv.compared(to: .unavailable) == .unavailable)
        #expect(saved.hrv.compared(to: .missing) == .missing)
        #expect(saved.rhr.preserving(10, metric: .rhr) == .unavailable)
        #expect(saved.sleep.preserving(.infinity, metric: .sleep) == .unavailable)
        #expect(saved.hrv.preserving(.nan, metric: .hrv) == .unavailable)
    }

    @Test
    func unknownReceiptCanOnlyLabelTheCurrentRecord() {
        let sample = VitalSourceRecord(source: "Test", device: nil, value: 425, start: created, end: created, receivedAt: nil)
        let day = VitalSourceDay(day: created, value: 425, measuredAt: created, adopted: [sample], overlaps: [])
        let live = BriefingEvidence.reading(.sleep, days: [day], asOf: created, receivedThrough: created, calendar: calendar)
        #expect(live == .recorded(425, .init(measuredAt: created, names: ["Test"])))
        let observed = BriefingEvidence(sleep: live, rhr: .missing, hrv: .missing)
        let original = snapshot(at: created).evidence
        #expect(original.addingSources(from: observed, asOf: created) == original)
    }

    @Test
    func averageAndUndatedRestingRateAreNotComparedWithSingleSamples() {
        let original = BriefingEvidence(sleep: .recorded(425, nil), rhr: .recorded(55, nil), hrv: .recorded(48, nil))
        let source = BriefingEvidence.Source(measuredAt: created, names: ["Test"], receivedAt: created)
        let observed = BriefingEvidence(sleep: .missing, rhr: .recorded(55, source), hrv: .recorded(48, source))
        #expect(original.addingSources(from: observed, asOf: created) == original)
        #expect(original.change(for: .hrv, current: .recorded(49, source)) == .unavailable)
        #expect(original.change(for: .rhr, current: .recorded(56, source)) == .unavailable)
        #expect(original.change(for: .sleep, current: .recorded(444, source)) == .changed)
        #expect(original.change(for: .hrv, current: .recorded(48, source)) == .unavailable)
    }

    @Test
    func previousDayFutureMeasurementAndDelayedReceiptAreNotAttributedToOpening() {
        let later = created.addingTimeInterval(120)
        func reading(at time: Date) -> VitalSourceDay {
            let sample = VitalSourceRecord(source: "Test", device: nil, value: 48, start: time, end: time, receivedAt: later)
            return VitalSourceDay(day: calendar.startOfDay(for: time), value: 48, measuredAt: time,
                                  adopted: [sample], overlaps: [])
        }
        let days = [reading(at: created.addingTimeInterval(-1)), reading(at: later)]
        #expect(BriefingEvidence.reading(.hrv, days: days, asOf: created,
                                         receivedThrough: created, calendar: calendar) == .missing)
        let delayed = [reading(at: created)]
        #expect(BriefingEvidence.reading(.hrv, days: delayed, asOf: created,
                                         receivedThrough: created, calendar: calendar) == .recorded(48, nil))
        #expect(BriefingEvidence.reading(.hrv, days: delayed, asOf: created, receivedThrough: later, calendar: calendar)
                == .recorded(48, .init(measuredAt: created, names: ["Test"], receivedAt: later)))
    }
}
