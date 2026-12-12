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
