import Foundation
import Testing
@testable import DUNE

@Suite("NightSleepTimeline")
struct NightSleepTimelineTests {
    private let origin = Date(timeIntervalSinceReferenceDate: 1_000_000)

    private func at(_ minutes: Double) -> Date {
        origin.addingTimeInterval(minutes * 60)
    }

    private func sample(
        _ stage: SleepStage.Stage,
        _ start: Double,
        _ end: Double,
        source: String? = nil,
        reportedDuration: TimeInterval? = nil
    ) -> SleepStage {
        SleepStage(
            stage: stage,
            duration: reportedDuration ?? (end - start) * 60,
            startDate: at(start),
            endDate: at(end),
            sourceName: source
        )
    }

    @Test("Empty and invalid intervals have no timeline")
    func noUsableIntervals() {
        #expect(NightSleepTimeline(stages: [])?.start == nil)
        #expect(NightSleepTimeline(stages: [sample(.core, 10, 10)])?.start == nil)
        #expect(NightSleepTimeline(stages: [sample(.core, 20, 10)])?.start == nil)
    }

    @Test("Measured awake, unspecified sleep, and unrecorded gaps remain distinct")
    func classificationsAndTotals() throws {
        let timeline = try #require(NightSleepTimeline(stages: [
            sample(.core, 0, 30, source: "Watch"),
            sample(.awake, 30, 40, source: "Watch"),
            sample(.unspecified, 50, 70, source: "Phone")
        ]))

        #expect(timeline.start == at(0))
        #expect(timeline.end == at(70))
        #expect(timeline.segments.map(\.stage) == [.core, .awake, nil, .unspecified])
        #expect(timeline.segments.map(\.sourceName) == ["Watch", "Watch", nil, "Phone"])
        #expect(timeline.sleepDuration == 50 * 60)
        #expect(timeline.awakeDuration == 10 * 60)
        #expect(timeline.gapDuration == 10 * 60)
        #expect(timeline.segments.reduce(0) { $0 + $1.duration } == timeline.end.timeIntervalSince(timeline.start))
    }

    @Test("Overlapping samples are clipped without double counting")
    func overlapPrecedence() throws {
        let timeline = try #require(NightSleepTimeline(stages: [
            sample(.unspecified, 0, 60, source: "Phone", reportedDuration: 9_999),
            sample(.core, 10, 50, source: "Watch"),
            sample(.awake, 20, 30, source: "Watch")
        ]))

        #expect(timeline.segments.map(\.stage) == [
            .unspecified, .core, .awake, .core, .unspecified
        ])
        #expect(timeline.segments.map(\.duration) == [10, 10, 10, 20, 10].map { Double($0 * 60) })
        #expect(timeline.sleepDuration == 50 * 60)
        #expect(timeline.awakeDuration == 10 * 60)
        #expect(timeline.segments.map(\.sourceName) == ["Phone", "Watch", "Watch", "Watch", "Phone"])
    }

    @Test("Stage transitions and source changes keep stable selectable segments")
    func deterministicSegments() throws {
        let inputs = [
            sample(.deep, 0, 20, source: "Watch A"),
            sample(.rem, 15, 30, source: "Watch A"),
            sample(.rem, 30, 40, source: "Watch B")
        ]
        let forward = try #require(NightSleepTimeline(stages: inputs))
        let backward = try #require(NightSleepTimeline(stages: Array(inputs.reversed())))

        #expect(forward.segments.map(\.stage) == [.deep, .rem, .rem])
        #expect(forward.segments.map(\.sourceName) == ["Watch A", "Watch A", "Watch B"])
        #expect(forward.segments.map(\.id) == [at(0), at(15), at(30)])
        #expect(forward.segments.map(\.id) == backward.segments.map(\.id))
        #expect(forward.sleepDuration == 40 * 60)
    }

    @Test("Primary night excludes isolated naps and awake bookends")
    func primaryNight() throws {
        let timeline = try #require(NightSleepTimeline.primary(stages: [
            sample(.unspecified, -300, -280),
            sample(.awake, -5, 0),
            sample(.core, 0, 120),
            sample(.awake, 120, 225),
            sample(.rem, 225, 285),
            sample(.awake, 285, 300)
        ]))

        #expect(timeline.start == at(0))
        #expect(timeline.end == at(285))
        #expect(timeline.segments.map(\.stage) == [.core, .awake, .rem])
        #expect(timeline.sleepDuration == 180 * 60)
    }

    @Test("Awake-only data keeps an honest zero sleep total")
    func awakeOnly() throws {
        let timeline = try #require(NightSleepTimeline(stages: [sample(.awake, 0, 5)]))
        #expect(timeline.sleepDuration == 0)
        #expect(timeline.awakeDuration == 5 * 60)
        #expect(timeline.gapDuration == 0)
    }
}
