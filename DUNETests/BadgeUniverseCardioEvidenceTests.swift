import Foundation
import Testing
@testable import DUNE

@Suite("Badge universe measured cardio evidence")
struct BadgeUniverseCardioEvidenceTests {
    private let origin = Date(timeIntervalSince1970: 1_700_000_000)
    private func interval(_ start: Double, _ end: Double) -> DateInterval {
        .init(start: origin.addingTimeInterval(start), end: origin.addingTimeInterval(end))
    }
    private func sample(_ start: Double, _ end: Double, _ meters: Double) -> CardioWorkoutDetail.DistanceSample {
        .init(interval: interval(start, end), meters: meters)
    }

    @Test("Whole totals and incomplete segments never unlock timed splits")
    func totalsAndPartials() {
        let total = CardioWorkoutDetail(workoutInterval: interval(0, 300), distanceSamples: [sample(0, 300, 1_000)])
        #expect(total.badgeSegments(targetMeters: 1_000).isEmpty)
        let partial = CardioWorkoutDetail(workoutInterval: interval(0, 300), distanceSamples: [
            sample(0, 150, 400), sample(150, 300, 400)
        ])
        #expect(partial.badgeSegments(targetMeters: 1_000).isEmpty)
    }

    @Test("A complete measured split uses its actual end time")
    func measuredEnd() throws {
        let detail = CardioWorkoutDetail(workoutInterval: interval(0, 600), distanceSamples: [
            sample(0, 100, 400), sample(100, 200, 400), sample(200, 300, 400)
        ])
        let segment = try #require(detail.badgeSegments(targetMeters: 1_000).first)
        #expect(segment.interval.end == origin.addingTimeInterval(250))
        #expect(segment.activeSeconds == 250)
        let evidence = BadgeUniverseCardioEvidence.derive(detail: detail, sport: .running, sourceID: "run")
        let observed = try #require(evidence.first { $0.series == "run.split.1000" })
        #expect(observed.date == segment.interval.end)
        #expect(observed.value == 250)
    }

    @Test("Recording gaps and pauses break a continuous split")
    func interruptions() {
        let gap = CardioWorkoutDetail(workoutInterval: interval(0, 300), distanceSamples: [
            sample(0, 100, 500), sample(120, 220, 500)
        ])
        #expect(gap.badgeSegments(targetMeters: 1_000).isEmpty)
        let paused = CardioWorkoutDetail(workoutInterval: interval(0, 300), distanceSamples: [
            sample(0, 100, 500), sample(100, 200, 500), sample(200, 300, 500)
        ], pauses: [interval(150, 170)])
        #expect(paused.badgeSegments(targetMeters: 1_000).isEmpty)
    }

    @Test("Overlaps and invalid sample values cannot bridge a qualifying distance")
    func invalidSamples() {
        let detail = CardioWorkoutDetail(workoutInterval: interval(0, 300), distanceSamples: [
            sample(0, 100, 500), sample(50, 150, 500), sample(100, 200, .nan), sample(200, 300, 500)
        ])
        #expect(detail.badgeSegments(targetMeters: 1_000).isEmpty)
        #expect(detail.badgeSegments(targetMeters: .nan).isEmpty)
    }

    @Test("Recorded event counts deduplicate lap and interval bounds and exclude paused-only events")
    func recordedEvents() {
        let detail = CardioWorkoutDetail(workoutInterval: interval(0, 400),
            pauses: [interval(200, 300)], laps: [interval(0, 100), interval(100, 200)],
            intervals: [interval(0, 100), interval(200, 300), interval(300, 400)])
        let evidence = BadgeUniverseCardioEvidence.derive(detail: detail, sport: .stairs, sourceID: "stairs")
        #expect(evidence.map(\.value) == [1, 2, 3])
        #expect(evidence.map(\.date) == [origin.addingTimeInterval(100), origin.addingTimeInterval(200), origin.addingTimeInterval(400)])
    }

    @Test("Cycling uses actual five kilometer samples without inventing interval events")
    func cycling() {
        let detail = CardioWorkoutDetail(workoutInterval: interval(0, 1_000), distanceSamples: [
            sample(0, 400, 2_500), sample(400, 800, 2_500)
        ])
        let evidence = BadgeUniverseCardioEvidence.derive(detail: detail, sport: .cycling, sourceID: "bike")
        #expect(evidence.contains { $0.series == "cycle.split.5000" && $0.value == 800 })
        #expect(!evidence.contains { $0.series.contains("interval.count") })
    }
}
