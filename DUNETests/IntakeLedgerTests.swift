import Foundation
import Testing
@testable import DUNE

struct IntakeLedgerTests {
    private let now = Date(timeIntervalSince1970: 1_797_529_200)

    @Test func waterProgressPreservesMissingAndOverGoalStates() {
        #expect(IntakeSummary(records: []).waterProgress(goal: 2_000) == nil)
        let records = IntakeKind.water.presets.map {
            IntakeRecord(kind: .water, amount: $0, consumedAt: now, source: .phone)
        }
        let summary = IntakeSummary(records: records)
        #expect(summary.water == 750)
        #expect(summary.waterProgress(goal: nil) == nil)
        #expect(summary.waterProgress(goal: 0) == nil)
        #expect(summary.waterProgress(goal: 2_000) == 0.375)
        #expect(summary.waterProgress(goal: 500) == 1.5)
    }

    @Test func retransmittingSameIDDoesNotCreateCandidate() throws {
        var ledger = IntakeLedger()
        let record = watchRecord()
        let first = IntakeCommand(action: .create, record: record)
        try ledger.receive(first, now: now)
        try ledger.receive(first, now: now)
        try ledger.receive(IntakeCommand(action: .create, record: record), now: now)

        #expect(ledger.records.count == 1)
        #expect(ledger.candidatePairs(on: now).isEmpty)
        #expect(IntakeSummary(records: ledger.records(on: now)).water == 250)
    }

    @Test func independentSourcesNeedReviewBeforeContributing() throws {
        var ledger = IntakeLedger()
        let first = IntakeRecord(kind: .water, amount: 250, consumedAt: now, source: .phone)
        ledger.insert(first)
        let watch = watchRecord(timeOffset: -90)
        try ledger.receive(IntakeCommand(action: .create, record: watch), now: now)

        let pair = try #require(ledger.candidatePairs(on: now).first)
        #expect(pair.original.id == first.id)
        #expect(pair.candidate.id == watch.id)
        #expect(IntakeSummary(records: ledger.records(on: now)).water == 250)
        try ledger.resolve(pair, include: [first.id, watch.id])
        #expect(IntakeSummary(records: ledger.records(on: now)).water == 500)
        #expect(ledger.candidatePairs(on: now).isEmpty)
    }

    @Test func comparisonKeepsUnselectedRecordAsHistory() throws {
        var ledger = IntakeLedger()
        let first = IntakeRecord(kind: .water, amount: 250, consumedAt: now, source: .phone)
        ledger.insert(first)
        let watch = watchRecord()
        ledger.insert(watch)
        let pair = try #require(ledger.candidatePairs(on: now).first)
        #expect(throws: IntakeError.self) { try ledger.resolve(pair, include: []) }
        try ledger.resolve(pair, include: [watch.id])
        #expect(ledger.records[first.id]?.inclusion == .excluded)
        #expect(ledger.records(on: now).count == 2)
        #expect(IntakeSummary(records: ledger.records(on: now)).water == 250)
    }

    @Test func undoMayArriveBeforeCreateAndSurvivesRelaunch() throws {
        var ledger = IntakeLedger()
        let record = watchRecord()
        let undo = IntakeCommand(action: .delete, record: record)
        try ledger.receive(undo, now: now)

        let data = try JSONEncoder().encode(ledger)
        ledger = try JSONDecoder().decode(IntakeLedger.self, from: data)
        try ledger.receive(IntakeCommand(action: .create, record: record), now: now)
        try ledger.receive(undo, now: now)
        #expect(ledger.records.isEmpty)
        #expect(ledger.deleted == [record.id])
        #expect(ledger.processedCommands.contains(undo.id))
    }

    @Test func editingAnOriginalWithDifferentAmountReleasesItsPendingCandidate() throws {
        var ledger = IntakeLedger()
        var first = IntakeRecord(kind: .water, amount: 250, consumedAt: now, source: .phone)
        ledger.insert(first)
        let watch = watchRecord()
        ledger.insert(watch)
        first.amount = 300
        ledger.update(first)
        #expect(ledger.candidatePairs(on: now).isEmpty)
        #expect(IntakeSummary(records: ledger.records(on: now)).water == 550)
    }

    @Test func latestCaffeineIgnoresExcludedValuesAndEmptyMeansMissing() {
        let earlier = now.addingTimeInterval(-8_000)
        let included = IntakeRecord(kind: .caffeine, amount: 50, consumedAt: earlier, source: .watch)
        let excluded = IntakeRecord(kind: .caffeine, amount: 70, consumedAt: now, source: .phone, inclusion: .excluded)
        let summary = IntakeSummary(records: [included, excluded])
        #expect(summary.caffeine == 50)
        #expect(summary.lastCaffeineAt == earlier)
        #expect(summary.water == nil)
    }

    @Test func calendarSeparatesDaysAndSettingsAreEffectiveOnChangeDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 14)))
        let start = calendar.startOfDay(for: day)
        let previous = start.addingTimeInterval(-10)
        var ledger = IntakeLedger()
        ledger.insert(IntakeRecord(kind: .water, amount: 200, consumedAt: previous, source: .phone), calendar: calendar)
        ledger.insert(IntakeRecord(kind: .water, amount: 250, consumedAt: start, source: .watch), calendar: calendar)
        try ledger.setGoals(IntakeGoals(water: 2_000, caffeine: nil), at: day, calendar: calendar)
        #expect(ledger.records(on: day, calendar: calendar).map(\.amount) == [250])
        #expect(ledger.goals(on: previous, calendar: calendar).water == nil)
        #expect(ledger.goals(on: day, calendar: calendar).water == 2_000)
        #expect(ledger.goals(on: day, calendar: calendar).caffeine == nil)
        let snapshot = IntakeSnapshot(ledger: ledger, now: day, calendar: calendar)
        #expect(snapshot.covers(previous, calendar: calendar))
        #expect(snapshot.covers(day, calendar: calendar))
        #expect(snapshot.records.count == 2)
    }

    @Test func validationRejectsEmptyAndFutureIntake() {
        let empty = IntakeRecord(kind: .water, amount: 0, consumedAt: now, source: .phone)
        let future = IntakeRecord(kind: .caffeine, amount: 1, consumedAt: now.addingTimeInterval(600), source: .phone)
        #expect(throws: IntakeError.self) { try empty.validate(now: now) }
        #expect(throws: IntakeError.self) { try future.validate(now: now) }
        #expect(throws: IntakeError.self) { try IntakeGoals(water: nil, caffeine: -1).validate() }
    }

    private func watchRecord(timeOffset: TimeInterval = 0) -> IntakeRecord {
        IntakeRecord(kind: .water, amount: 250, consumedAt: now.addingTimeInterval(timeOffset), source: .watch)
    }
}
