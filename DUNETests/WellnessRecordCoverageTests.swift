import Foundation
import Testing
@testable import DUNE

@Suite("Wellness record coverage")
struct WellnessRecordCoverageTests {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return value
    }

    @Test("The 28 completed days stay aligned across the daylight saving transition")
    func completedDays() throws {
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 11, hour: 11)))
        let window = WellnessRecordCoverage.Window(now: now, calendar: calendar)
        #expect(window.days.count == 28)
        #expect(calendar.dateComponents([.day], from: window.start, to: window.end).day == 28)
        #expect(calendar.component(.day, from: window.lastDay) == 10)
        #expect(window.includes(window.start))
        #expect(!window.includes(window.end))
        #expect(window.end.timeIntervalSince(window.start) == 28 * 86_400 + 3_600)
    }

    @Test("Keep the latest valid measurement per day and reject out-of-window inputs")
    func choosesDistinctDays() throws {
        let window = WellnessRecordCoverage.Window(now: .now, calendar: calendar)
        let older = try #require(calendar.date(byAdding: .day, value: -1, to: window.start))
        let readings: [WellnessRecordCoverage.Reading] = [
            .init(day: window.start, measuredAt: window.start, value: 56, sources: ["Older source"]),
            .init(day: window.start, measuredAt: window.start.addingTimeInterval(60), value: 53, sources: ["Newer source"]),
            .init(day: window.lastDay, measuredAt: window.lastDay, value: .infinity, sources: []),
            .init(day: older, measuredAt: older, value: 52, sources: []),
            .init(day: window.end, measuredAt: window.end, value: 51, sources: []),
            .init(day: window.lastDay, measuredAt: window.end, value: 50, sources: [])
        ]
        let history = WellnessRecordCoverage.History(readings: readings, window: window)
        #expect(history.readings.map(\.value) == [53])
        #expect(history.readings.flatMap(\.sources) == ["Newer source"])
        #expect(history.hasReading(on: window.start))
        #expect(!history.hasReading(on: window.lastDay))
    }

    @Test("An empty successful query remains distinct from unavailable")
    func emptyVersusUnavailable() {
        let window = WellnessRecordCoverage.Window(now: .now)
        let coverage = WellnessRecordCoverage(window: window, histories: [.sleep: .init(readings: [], window: window)])
        guard case .records(let empty) = coverage[.sleep] else {
            Issue.record("Expected an empty successful query")
            return
        }
        #expect(empty.isEmpty)
        guard case .unavailable = coverage[.rhr] else {
            Issue.record("Expected an unavailable query")
            return
        }
    }
}

@Suite("Wellness body age research")
struct WellnessBodyAgeExperimentTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func days(steps: [Double?], hours: Int = 12) -> [WellnessBodyAgeExperiment.Day] {
        steps.enumerated().map { index, count in
            .init(date: now.addingTimeInterval(Double(index) * 86_400), steps: count, watchHeartRateHours: hours)
        }
    }

    @Test func defaultBetaCalculatesFromStepsWithoutBirthDateOrWatch() {
        let week = days(steps: [6_200, 7_000, 8_100, 9_000, 7_600, 7_200, 6_500], hours: 0)
        let result = WellnessBodyAgeExperiment(chronologicalAge: nil, days: week, watchReadFailed: true)
        #expect(result.estimate == 35)
        #expect(result.chronologicalAge == nil)
        #expect(!result.inputReadFailed)
        #expect(WellnessBodyAgeExperiment(chronologicalAge: 40, days: week).estimate == 35)
    }

    @Test func defaultBetaRequiresACompleteWeekAndUsesReferenceBounds() {
        let week = days(steps: Array(repeating: 7_500, count: 7))
        #expect(WellnessBodyAgeExperiment(chronologicalAge: nil, days: week).estimate == 30)
        let low = days(steps: Array(repeating: 4_500, count: 7))
        #expect(WellnessBodyAgeExperiment(chronologicalAge: nil, days: low).estimate == 75)
        let missing = days(steps: [nil, 7_500, 7_500, 7_500, 7_500, 7_500, 7_500])
        #expect(WellnessBodyAgeExperiment(chronologicalAge: 40, days: missing).estimate == nil)
        let duplicate = Array(repeating: week[0], count: 7)
        #expect(WellnessBodyAgeExperiment(chronologicalAge: 40, days: duplicate).estimate == nil)
        let failed = WellnessBodyAgeExperiment(chronologicalAge: 40, days: week, stepReadFailed: true)
        #expect(failed.estimate == nil)
        #expect(failed.chronologicalAge == 40)
    }

    @Test func validatesModelAndRequiresAllSevenDays() throws {
        let model = try #require(WellnessBodyAgeExperiment.Model(configuration: "-2,1,0,0,10"))
        let complete = days(steps: Array(repeating: 7_000, count: 7))
        #expect(model.estimate(age: 40, days: complete) == 38)
        #expect(model.estimate(age: 40, days: Array(complete.dropLast())) == nil)
        #expect(model.estimate(age: 40, days: Array(repeating: complete[0], count: 7)) == nil)
        #expect(model.estimate(age: 19, days: complete) == nil)
        #expect(model.estimate(age: 40, days: days(steps: Array(repeating: 7_000, count: 7), hours: 9)) == nil)
        #expect(model.estimate(age: 40, days: days(steps: [nil, 1, 1, 1, 1, 1, 1])) == nil)
        #expect(model.estimate(age: 40, days: days(steps: [0, 1, 1, 1, 1, 1, 1])) == nil)
        #expect(model.estimate(age: 40, days: days(steps: [200_000, 1, 1, 1, 1, 1, 1])) == 38)
        #expect(model.estimate(age: 40, days: days(steps: [200_001, 1, 1, 1, 1, 1, 1])) == nil)
        #expect(model.estimate(age: 40, days: days(steps: [.infinity, 1, 1, 1, 1, 1, 1])) == nil)
        #expect(WellnessBodyAgeExperiment.Model(configuration: "nan,1,0,0,10") == nil)
        #expect(WellnessBodyAgeExperiment.Model(configuration: "-2,1,0,0,25") == nil)
    }

    @Test func appliesMaximumAndSampleDeviation() throws {
        let model = try #require(WellnessBodyAgeExperiment.Model(configuration: "0,1,-0.1,1,10"))
        let week = days(steps: [10, 20, 30, 40, 50, 60, 70])
        // Sample SD is sqrt(2800 / 6) = 21.602; 40 - 7 + 21.602 rounds to 55.
        #expect(model.estimate(age: 40, days: week) == 55)
    }

    @Test func keepsChronologicalAgeWhenInputsFail() throws {
        let model = try #require(WellnessBodyAgeExperiment.Model(configuration: "-2,1,0,0,10"))
        let complete = days(steps: Array(repeating: 7_000, count: 7))
        let result = WellnessBodyAgeExperiment(chronologicalAge: 40, days: complete, model: model, stepReadFailed: true)
        #expect(result.estimate == nil)
        #expect(result.chronologicalAge == 40)
        #expect(result.stepReadFailed)
    }

    @MainActor @Test func aLateReadCannotReplaceAFresherResult() async {
        let session = WellnessBodyAgeSession()
        let (started, markStarted) = AsyncStream<Void>.makeStream()
        let (results, complete) = AsyncStream<WellnessBodyAgeExperiment>.makeStream()
        let first = Task {
            await session.refresh {
                var iterator = results.makeAsyncIterator()
                markStarted.yield(())
                return await iterator.next() ?? .init(chronologicalAge: nil, days: [], model: nil)
            }
        }
        var start = started.makeAsyncIterator()
        _ = await start.next()
        await session.refresh { .init(chronologicalAge: 40, days: [], model: nil) }
        complete.yield(.init(chronologicalAge: nil, days: [], model: nil))
        complete.finish()
        markStarted.finish()
        await first.value
        #expect(session.result?.chronologicalAge == 40)
    }

    @Test func calculatesAgeOnlyFromValidBirthDates() throws {
        let zone = try #require(TimeZone(identifier: "Asia/Seoul"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let birthday = DateComponents(year: 1986, month: 12, day: 13)
        let before = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 12)))
        let after = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 13)))
        #expect(WellnessBodyAgeExperiment.age(from: birthday, on: before, timeZone: zone) == 39)
        #expect(WellnessBodyAgeExperiment.age(from: birthday, on: after, timeZone: zone) == 40)
        #expect(WellnessBodyAgeExperiment.age(from: .init(year: 1986, month: 2, day: 30), on: after, timeZone: zone) == nil)
        #expect(WellnessBodyAgeExperiment.age(from: .init(year: 2040, month: 1, day: 1), on: after, timeZone: zone) == nil)
    }
}
