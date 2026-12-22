import Foundation
import Testing
@testable import DUNE

struct IntakeLedgerTests {
    private let now = Date(timeIntervalSince1970: 1_797_529_200)

    private let cup = CoffeeServing(name: "Morning", caffeineMG: 85, volumeML: 275, includesWater: true)

    @Test("Daily history preserves gaps, effective goals and calendar boundaries", arguments: [7, 30, 90])
    func dailyHistory(days: Int) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let end = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 9, hour: 9)))
        let today = calendar.startOfDay(for: end)
        let first = try #require(calendar.date(byAdding: .day, value: 1 - days, to: today))
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: today))
        let tomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: today))
        var ledger = IntakeLedger()
        try ledger.setGoals(.init(water: 2_000), at: first.addingTimeInterval(-1), calendar: calendar)
        try ledger.setGoals(.init(caffeine: 300), at: end, calendar: calendar)
        try ledger.setGoals(.init(water: 500), at: tomorrow, calendar: calendar)
        for time in [first.addingTimeInterval(-1), first, today, tomorrow] {
            ledger.insert(.init(kind: .water, amount: 200, consumedAt: time, source: .phone), calendar: calendar)
        }
        let coffee = IntakeRecord(kind: .caffeine, amount: 85, consumedAt: end, source: .phone, coffee: cup.details)
        ledger.insert(coffee, calendar: calendar)
        for inclusion in [IntakeInclusion.pending, .excluded] {
            ledger.insert(.init(
                kind: .caffeine, amount: 100, consumedAt: yesterday, source: .phone,
                inclusion: inclusion, coffee: cup.details
            ), calendar: calendar)
        }

        let history = ledger.dailyHistory(endingOn: end, days: days, calendar: calendar)
        #expect(history.count == days)
        #expect(history.first?.date == first)
        #expect(history.last?.date == today)
        #expect(history.compactMap(\.summary.water) == [200, 475])
        #expect(history.compactMap(\.summary.caffeine) == [85])
        #expect(history.last?.summary.lastCaffeineAt == end)
        #expect(history.last?.records.first == coffee)
        #expect(history.last?.goals == IntakeGoals(caffeine: 300))
        let gap = try #require(history.first { $0.date == yesterday })
        #expect(gap.goals == IntakeGoals(water: 2_000))
        #expect(gap.records.count == 2)
        #expect(gap.summary == IntakeSummary(records: []))
        #expect(history.dropLast().allSatisfy { $0.goals.water == 2_000 })
        #expect(ledger.dailyHistory(endingOn: end, days: 0).isEmpty)
    }

    @Test func recentRecordsSurviveSnapshotGapWithoutChangingTotals() throws {
        var ledger = IntakeLedger()
        let earlier = now.addingTimeInterval(-5 * 86_400)
        let water = IntakeRecord(kind: .water, amount: 325, consumedAt: earlier, source: .phone)
        let coffee = IntakeRecord(
            kind: .caffeine, amount: 85, consumedAt: earlier.addingTimeInterval(600), source: .watch, coffee: cup.details
        )
        ledger.insert(.init(kind: .water, amount: 125, consumedAt: earlier.addingTimeInterval(-60), source: .phone))
        ledger.insert(water)
        ledger.insert(coffee)
        ledger.insert(.init(kind: .water, amount: 200, consumedAt: now, source: .phone, inclusion: .pending))
        ledger.insert(.init(kind: .caffeine, amount: 60, consumedAt: now, source: .watch, inclusion: .excluded))
        let deleted = watchRecord()
        ledger.insert(deleted)
        ledger.remove(id: deleted.id)
        try ledger.receive(IntakeCommand(action: .create, record: deleted), now: now)

        let data = try JSONEncoder().encode(IntakeSnapshot(ledger: ledger, now: now))
        let snapshot = try JSONDecoder().decode(IntakeSnapshot.self, from: data)
        #expect(snapshot.recentRecords?.count == 2)
        #expect(ledger.recentRecord(kind: .water) == water)
        #expect(ledger.recentRecord(kind: .caffeine) == coffee)
        #expect(snapshot.recentRecord(kind: .water) == water)
        #expect(snapshot.recentRecord(kind: .caffeine) == coffee)
        #expect(IntakeSummary(records: snapshot.records) == IntakeSummary(records: []))
        #expect(!snapshot.covers(earlier))
        ledger.remove(id: coffee.id)
        #expect(IntakeSnapshot(ledger: ledger, now: now).recentRecord(kind: .caffeine) == nil)
    }

    @Test func legacySnapshotUsesIncludedRecordsAndStableTieBreak() throws {
        var ledger = IntakeLedger()
        let low = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        let high = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000002"))
        let first = IntakeRecord(id: low, kind: .water, amount: 100, consumedAt: now, source: .phone)
        let second = IntakeRecord(id: high, kind: .water, amount: 150, consumedAt: now, source: .phone)
        ledger.insert(second)
        ledger.insert(first)
        ledger.insert(.init(kind: .caffeine, amount: 60, consumedAt: now, source: .watch, inclusion: .pending))
        let data = try JSONEncoder().encode(IntakeSnapshot(ledger: ledger, now: now))
        #expect(!String(decoding: data, as: UTF8.self).contains("recentRecords"))
        let snapshot = try JSONDecoder().decode(IntakeSnapshot.self, from: data)
        #expect(ledger.recentRecord(kind: .water) == second)
        #expect(snapshot.recentRecord(kind: .water) == second)
        #expect(snapshot.recentRecord(kind: .water, excluding: [second.id]) == first)
        #expect(snapshot.recentRecord(kind: .caffeine) == nil)
    }

    @Test func repeatWaitsForReceiptAndAnOlderSnapshotCannotReverseUndo() throws {
        var ledger = IntakeLedger()
        let older = watchRecord(timeOffset: -4 * 86_400)
        ledger.insert(older)
        let repeated = watchRecord()
        let create = IntakeCommand(action: .create, record: repeated)
        try ledger.receive(create, now: now)
        ledger.revision += 1
        let created = IntakeSnapshot(ledger: ledger, now: now)
        #expect(created.recentRecord(kind: .water, excluding: [repeated.id]) == older)
        #expect(created.recentRecord(kind: .water) == repeated)
        try ledger.receive(IntakeCommand(action: .delete, record: repeated), now: now)
        ledger.revision += 1
        try ledger.receive(create, now: now)
        let undone = IntakeSnapshot(ledger: ledger, now: now)
        #expect(undone.shouldReplace(created))
        #expect(!created.shouldReplace(undone))
        #expect(undone.recentRecord(kind: .water) == older)
        #expect(undone.records.isEmpty)
    }

    @Test func scalesFromOneCupAndChecksBothLimits() throws {
        let half = try #require(cup.scaled(halfCups: 1))
        #expect(half.caffeineMG == 43)
        #expect(half.volumeML == 138)
        #expect(cup.scaled(halfCups: 2) == cup)
        #expect(cup.scaled(halfCups: 3)?.volumeML == 413)
        #expect(cup.scaled(halfCups: 73) == nil)
        #expect(cup.scaled(halfCups: Int.max) == nil)
        #expect(cup.scaled(halfCups: 0) == nil)
        var plain = CoffeeServing(name: nil, caffeineMG: 9_999, volumeML: nil, includesWater: false)
        #expect(plain.details == nil)
        #expect(plain.scaled(halfCups: 3) == nil)
        #expect(plain.scaled(halfCups: 1)?.volumeML == nil)
        plain.includesWater = true
        #expect(plain.scaled(halfCups: 1) == nil)
    }

    @Test func volumeIsOptionalAndNeverAddedTwiceOnReplayOrUndo() throws {
        var ledger = IntakeLedger()
        var record = IntakeRecord(kind: .caffeine, amount: 85, consumedAt: now, source: .watch, coffee: cup.details)
        record.coffee?.includesWater = false
        let command = IntakeCommand(action: .create, record: record)
        try ledger.receive(command, now: now)
        #expect(IntakeSummary(records: ledger.records(on: now)).water == nil)
        record.coffee?.includesWater = true
        ledger.update(record)
        try ledger.receive(command, now: now)
        ledger.insert(IntakeRecord(kind: .water, amount: 250, consumedAt: now, source: .phone))
        let snapshot = IntakeSnapshot(ledger: ledger, now: now)
        let decoded = try JSONDecoder().decode(IntakeSnapshot.self, from: JSONEncoder().encode(snapshot))
        #expect(IntakeSummary(records: decoded.records).water == 525)
        #expect(IntakeSummary(records: decoded.records).caffeine == 85)
        try ledger.receive(IntakeCommand(action: .delete, record: record), now: now)
        let after = IntakeSummary(records: ledger.records(on: now))
        #expect(after.water == 250)
        #expect(after.caffeine == nil)
    }

    @Test func pendingCoffeeContributesNeitherValueUntilReviewed() throws {
        var ledger = IntakeLedger()
        let original = IntakeRecord(kind: .caffeine, amount: 85, consumedAt: now, source: .phone)
        ledger.insert(original)
        let second = IntakeRecord(kind: .caffeine, amount: 85, consumedAt: now, source: .watch, coffee: cup.details)
        ledger.insert(second)
        let pair = try #require(ledger.candidatePairs(on: now).first)
        #expect(IntakeSummary(records: ledger.records(on: now)).water == nil)
        try ledger.resolve(pair, include: [second.id])
        let summary = IntakeSummary(records: ledger.records(on: now))
        #expect(summary.caffeine == 85)
        #expect(summary.water == 275)
    }

    @Test func favoriteIsNotConsumptionAndDelayedRetryPreservesNewestRecipe() throws {
        var ledger = IntakeLedger()
        var older = cup
        older.caffeineMG = 50
        let first = try CoffeeFavorite(older, at: now.addingTimeInterval(-10))
        let last = try CoffeeFavorite(cup, at: now)
        let command = IntakeCommand(action: .saveFavorite, favorite: last)
        let data = try JSONEncoder().encode(command)
        try ledger.receive(JSONDecoder().decode(IntakeCommand.self, from: data), now: now)
        try ledger.receive(IntakeCommand(action: .saveFavorite, favorite: first), now: now)
        try ledger.receive(command, now: now)
        #expect(ledger.records.isEmpty)
        #expect(IntakeSnapshot(ledger: ledger, now: now).coffeeFavorites == [last])
        older.name = "  "
        #expect(throws: IntakeError.self) { try CoffeeFavorite(older, at: now) }
        #expect(throws: IntakeError.self) { try ledger.receive(IntakeCommand(action: .saveFavorite), now: now) }
    }

    @Test func legacyRecordDecodesAndMalformedCoffeeIsRejected() throws {
        let old = IntakeRecord(kind: .caffeine, amount: 20, consumedAt: now, source: .phone)
        let json = try JSONEncoder().encode(old)
        #expect(!String(decoding: json, as: UTF8.self).contains("coffee"))
        let restored = try JSONDecoder().decode(IntakeRecord.self, from: json)
        #expect(restored == old)
        #expect(IntakeSummary(records: [restored]).water == nil)
        var bad = old
        bad.coffee = CoffeeDetails(volumeML: nil, includesWater: true)
        #expect(throws: IntakeError.self) { try bad.validate(now: now) }
        bad.coffee?.volumeML = 10_000
        #expect(throws: IntakeError.self) { try bad.validate(now: now) }
        bad.coffee = cup.details
        bad.kind = .water
        #expect(throws: IntakeError.self) { try bad.validate(now: now) }
    }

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

    @Test func goalSnapshotUsesCommittedWaterAndIncludedCoffee() throws {
        var ledger = IntakeLedger()
        #expect(ledger.confirmedWaterGoal(on: now, now: now) == nil)
        try ledger.setGoals(.init(water: 500, caffeine: nil), at: now)
        ledger.insert(.init(kind: .water, amount: 250, consumedAt: now, source: .phone))
        ledger.insert(.init(kind: .caffeine, amount: 85, consumedAt: now, source: .phone, coffee: cup.details))
        let confirmed = ledger.confirmedWaterGoal(on: now, now: now)
        #expect(confirmed?.value == 525)
        #expect(confirmed?.goal == 500)
        let tomorrow = try #require(Calendar.current.date(byAdding: .day, value: 1, to: now))
        #expect(ledger.confirmedWaterGoal(on: tomorrow, now: tomorrow) == nil)
    }

    @Test func goalSnapshotWaitsForRelevantDuplicateReview() throws {
        var ledger = IntakeLedger()
        try ledger.setGoals(.init(water: 250, caffeine: nil), at: now)
        let original = IntakeRecord(kind: .water, amount: 250, consumedAt: now, source: .phone)
        let candidate = IntakeRecord(kind: .water, amount: 250, consumedAt: now, source: .watch)
        ledger.insert(original)
        ledger.insert(candidate)
        #expect(ledger.confirmedWaterGoal(on: now, now: now) == nil)
        let pair = try #require(ledger.candidatePairs(on: now).first)
        try ledger.resolve(pair, include: [original.id])
        #expect(ledger.confirmedWaterGoal(on: now, now: now)?.value == 250)
    }

    @Test func goalSnapshotWaitsWhenPendingCandidateOmitsOriginalCoffeeWater() throws {
        var ledger = IntakeLedger()
        try ledger.setGoals(.init(water: 500, caffeine: nil), at: now)
        ledger.insert(.init(kind: .water, amount: 250, consumedAt: now, source: .phone))
        let original = IntakeRecord(kind: .caffeine, amount: 85, consumedAt: now, source: .phone, coffee: cup.details)
        ledger.insert(original)
        let candidate = IntakeRecord(kind: .caffeine, amount: 85, consumedAt: now, source: .watch)
        ledger.insert(candidate)
        #expect(ledger.confirmedWaterGoal(on: now, now: now) == nil)

        let pair = try #require(ledger.candidatePairs(on: now).first)
        try ledger.resolve(pair, include: [original.id])
        #expect(ledger.confirmedWaterGoal(on: now, now: now)?.value == 525)
    }

    @Test func goalSnapshotExcludesNextMidnight() throws {
        let calendar = Calendar.current
        let day = try #require(calendar.dateInterval(of: .day, for: now))
        var ledger = IntakeLedger()
        try ledger.setGoals(.init(water: 500, caffeine: nil), at: day.start)
        ledger.insert(.init(kind: .water, amount: 250, consumedAt: day.start, source: .phone))
        ledger.insert(.init(kind: .water, amount: 500, consumedAt: day.end, source: .phone))
        #expect(ledger.confirmedWaterGoal(on: day.start, now: day.end, calendar: calendar)?.value == 250)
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
