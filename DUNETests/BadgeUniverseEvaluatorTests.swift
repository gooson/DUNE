import Foundation
import Testing
@testable import DUNE

struct BadgeUniverseEvaluatorTests {
    private let definitions = BadgeUniverseCatalog.shared.definitions
    private var calendar: Calendar { Calendar(identifier: .gregorian) }

    private func date(_ year: Int, _ month: Int = 1, _ day: Int = 1) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    @Test func completeCatalogAndArtMappings() {
        #expect(definitions.count == 7_188)
        #expect(Set(definitions.map(\.series)).count == 1_376)
        #expect(Set(definitions.map(\.id)).count == definitions.count)
        #expect(definitions.filter(\.isAnnual).count == 46)
        #expect(definitions.filter(\.isLegacyDefinition).count == 16)
        #expect(definitions.first { $0.id == "sport.running.distance.15" }?.artworkName == "BadgeUniverse-running-15k")
    }

    @Test func firstCrossingAndBestAreIndependent() {
        let candidates = definitions.filter { $0.series == "sport.running.distance" }
        let first = BadgeUniverseEvidence(series: "sport.running.distance", date: date(2026, 1, 3), value: 15.24, sourceID: "first")
        let later = BadgeUniverseEvidence(series: first.series, date: date(2026, 1, 8), value: 17.32, sourceID: "later")
        let result = BadgeUniverseEvaluator.evaluate(definitions: candidates, evidence: [later, first, first],
                                                     now: date(2026, 2), calendar: calendar)
        #expect(result.awards["sport.running.distance.15"]?.earnedAt == first.date)
        #expect(result.awards["sport.running.distance.15"]?.value == 15.24)
        #expect(result.awards["sport.running.distance.5"]?.earnedAt == first.date)
        #expect(result.awards["sport.running.distance.20"] == nil)
        #expect(result.best[first.series]?.value == 17.32)
        let earlier = BadgeUniverseEvidence(series: first.series, date: date(2026, 1, 1), value: 15.1, sourceID: "older")
        let sync = BadgeUniverseEvaluator.evaluate(definitions: candidates, evidence: [first, later, earlier], previous: result,
                                                   now: date(2026, 2), calendar: calendar)
        #expect(sync.awards["sport.running.distance.15"]?.earnedAt == earlier.date)
        #expect(sync.best[first.series]?.date == later.date)
    }

    @Test func timeTiersUseLowerThresholdAndInvalidEvidenceCannotAward() {
        let series = "run.split.1000"
        let candidates = definitions.filter { $0.series == series }
        let points = [BadgeUniverseEvidence(series: series, date: date(2026), value: 300, sourceID: "measured"),
                      BadgeUniverseEvidence(series: series, date: date(2026), value: 0, sourceID: "zero"),
                      BadgeUniverseEvidence(series: series, date: date(2027), value: 210, sourceID: "future")]
        let result = BadgeUniverseEvaluator.evaluate(definitions: candidates, evidence: points, now: date(2026, 2), calendar: calendar)
        #expect(result.awards["run.split.1000.300"] != nil)
        #expect(result.awards["run.split.1000.240"] == nil)
        #expect(result.best[series]?.value == 300)
    }

    @Test func annualEditionsAndFileReadBack() async throws {
        let candidates = definitions.filter { $0.series == "annual.workouts" }
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let url = directory.appending(path: "badge.json")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = BadgeUniverseStore(url: url)
        let evidence = [BadgeUniverseEvidence(series: "annual.workouts", date: date(2025, 3), value: 100, sourceID: "y25"),
                        BadgeUniverseEvidence(series: "annual.workouts", date: date(2026, 3), value: 25, sourceID: "y26")]
        let result = try await store.update(definitions: candidates, evidence: evidence, now: date(2026, 5), calendar: calendar)
        #expect(result.awards["annual.workouts.100:2025"]?.year == 2025)
        #expect(result.awards["annual.workouts.100:2026"] == nil)
        #expect(result.awards["annual.workouts.25:2026"]?.earnedAt == date(2026, 3))
        let reopened = try await BadgeUniverseStore(url: url).load()
        #expect(reopened == result)
    }
}
