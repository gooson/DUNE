import Foundation
import HealthKit
import Testing
@testable import DUNE

@Suite("CardioWorkoutDetail")
struct CardioWorkoutDetailTests {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)

    @Test("Each sport has its own preference and rejects a metric from another sport")
    func preferenceOrder() {
        let run = CardioDetailSport.running
        let cycle = CardioDetailSport.cycling
        let stairs = CardioDetailSport.stairs
        #expect(Set([run.preferenceKey, cycle.preferenceKey, stairs.preferenceKey]).count == 3)
        #expect(run.metricOrder(first: "elevation") == [.elevation, .pace, .heartRate])
        #expect(cycle.metricOrder(first: "pace") == [.speed, .heartRate, .elevation])
        #expect(stairs.metricOrder(first: "unknown") == [.levels, .heartRate])
        #expect(run.metricOrder(first: "") == run.metrics)
    }

    @Test("Automatic splits interpolate the boundary and retain the measured partial distance")
    func automaticSplits() throws {
        let detail = CardioWorkoutDetail(distanceSamples: [distance(0, 300, 800), distance(300, 540, 600)])
        let rows = detail.segments(for: .running, heartRate: [
            HeartRateSample(bpm: 140, date: start.addingTimeInterval(10)),
            HeartRateSample(bpm: 155, date: start.addingTimeInterval(380))
        ])
        try #require(rows.count == 2)
        #expect(rows[0].meters == 1_000)
        #expect(rows[0].activeSeconds == 380)
        #expect(rows[0].averageBPM == 140)
        #expect(rows[1].meters == 400)
        #expect(rows[1].activeSeconds == 160)
        #expect(rows[1].averageBPM == 155)
    }

    @Test("Pauses and samples at the next boundary do not contaminate an interval")
    func pausedInterval() throws {
        let range = interval(0, 240)
        let detail = CardioWorkoutDetail(
            distanceSamples: [distance(0, 120, 300), distance(120, 240, 500)],
            pauses: [interval(60, 110), interval(100, 120)], intervals: [range, range]
        )
        let rows = detail.segments(for: .running, heartRate: [
            HeartRateSample(bpm: 170, date: start.addingTimeInterval(80)),
            HeartRateSample(bpm: 144, date: start.addingTimeInterval(170)),
            HeartRateSample(bpm: 150, date: range.end)
        ])
        let recorded = try #require(rows.first { $0.kind == .interval })
        #expect(rows.filter { $0.kind == .interval }.count == 1)
        #expect(recorded.activeSeconds == 180)
        #expect(recorded.averageBPM == 144)
        #expect(recorded.meters == 800)
    }

    @Test("A whole-workout total cannot invent a split")
    func summaryOnly() {
        let detail = CardioWorkoutDetail(
            workoutInterval: interval(0, 1_200), distanceSamples: [distance(0, 1_200, 4_000)]
        )
        #expect(detail.segments(for: .running, heartRate: []).isEmpty)
    }

    @Test("An associated distance sample inside a recorded interval remains available")
    func oneMeasuredInterval() throws {
        let detail = CardioWorkoutDetail(
            workoutInterval: interval(0, 1_200), distanceSamples: [distance(30, 150, 480)],
            intervals: [interval(30, 150)]
        )
        let segments = detail.segments(for: .running, heartRate: [])
        let recorded = try #require(segments.first { $0.kind == .interval })
        #expect(recorded.meters == 480)
    }

    @Test("Cycling uses five-kilometer splits and distance recording gaps do not bridge GPS segments")
    func cyclingAndRouteGaps() throws {
        let cycling = CardioWorkoutDetail(distanceSamples: [distance(0, 600, 4_000), distance(600, 900, 2_000)])
        let cycleRows = cycling.segments(for: .cycling, heartRate: [])
        #expect(cycleRows.map(\.meters) == [5_000, 1_000])

        let points: [(Double, Double, Bool)] = [(0, 0, true), (0.005, 60, false), (0.008, 600, true), (0.013, 660, false)]
        let route = try points.map { point in
            try #require(WorkoutRoutePoint(latitude: point.0, longitude: 0, timestamp: start.addingTimeInterval(point.1),
                                           startsNewSegment: point.2))
        }
        let runRows = CardioWorkoutDetail(route: route).segments(for: .running, heartRate: [])
        #expect(runRows.count == 2)
        #expect(runRows.map(\.activeSeconds) == [60, 60])
    }

    @Test("Recorded intervals work without a distance or heart rate series")
    func durationOnlyInterval() throws {
        let detail = CardioWorkoutDetail(intervals: [interval(0, 120)])
        let row = try #require(detail.segments(for: .stairs, heartRate: []).first)
        #expect(row.kind == .interval)
        #expect(row.activeSeconds == 120)
        #expect(row.averageBPM == nil)
        #expect(row.meters == nil)
    }

    @Test("A GPS discontinuity does not create a distance sample")
    func discontinuousRoute() throws {
        let route = try (0...2).map { index in
            try #require(WorkoutRoutePoint(latitude: Double(index) / 1_000, longitude: 0,
                                           timestamp: start.addingTimeInterval(Double(index) * 30),
                                           startsNewSegment: index == 2))
        }
        #expect(CardioWorkoutDetail.routeDistanceSamples(route).count == 1)
    }

    @Test("Legacy zero-duration laps end at their timestamps")
    func legacyLaps() {
        let events = [100.0, 200.0].map {
            HKWorkoutEvent(type: .lap, dateInterval: interval($0, $0), metadata: nil)
        }
        #expect(CardioWorkoutDetailQuery.lapIntervals(events, in: interval(0, 300)) == [
            interval(0, 100), interval(100, 200)
        ])
    }

    private func interval(_ lower: Double, _ upper: Double) -> DateInterval {
        DateInterval(start: start.addingTimeInterval(lower), end: start.addingTimeInterval(upper))
    }

    private func distance(_ lower: Double, _ upper: Double, _ meters: Double) -> CardioWorkoutDetail.DistanceSample {
        .init(interval: interval(lower, upper), meters: meters)
    }
}
