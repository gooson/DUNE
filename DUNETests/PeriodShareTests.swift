import CoreImage
import Foundation
import SwiftUI
import Testing
import UIKit
@testable import DUNE

@Suite("Period history sharing")
@MainActor
struct PeriodShareTests {
    private let day = Date(timeIntervalSince1970: 1_700_000_000)

    private func snapshot(_ series: [PeriodShareSnapshot.Series], duration: TimeInterval = 604_800,
                          source: String? = "Apple Health", notice: String? = nil,
                          markers: [Date] = []) -> PeriodShareSnapshot? {
        PeriodShareSnapshot(title: "Steps", rangeLabel: "Nov 14 – 20", basis: "Daily totals",
                            primaryLabel: "Total", primaryValue: "342", unit: "steps",
                            start: day, end: day.addingTimeInterval(duration), series: series,
                            facts: [.init(title: "Avg", value: "114"), .init(title: "Min", value: "0"),
                                    .init(title: "Max", value: "222")],
                            comparison: "Your average is 3.1% higher than last period", source: source, notice: notice, markers: markers)
    }

    private var observations: [ChartDataPoint] {
        [.init(date: day, value: 0), .init(date: day.addingTimeInterval(86_400), value: 120),
         .init(date: day.addingTimeInterval(6 * 86_400), value: 222)]
    }

    @Test("Retains recorded zero, sorts by time and excludes both preload buffers and nonfinite values")
    func visibleWindow() throws {
        let points = [ChartDataPoint(date: day.addingTimeInterval(-1), value: 999),
                      ChartDataPoint(date: day.addingTimeInterval(604_800), value: 999),
                      ChartDataPoint(date: day.addingTimeInterval(10), value: .nan),
                      ChartDataPoint(date: day.addingTimeInterval(20), value: .infinity)] + observations.reversed()
        let value = try #require(snapshot([.init(label: "Steps", kind: .bar, points: points)], source: " "))
        #expect(value.series.first?.points == observations)
        #expect(value.source == nil)
    }

    @Test("An invalid time window, absent observations and an isolated overlay cannot be shared")
    func invalidWindow() {
        let visible = PeriodShareSnapshot.Series(label: "Steps", kind: .bar, points: observations)
        #expect(snapshot([visible], duration: 0) == nil)
        #expect(snapshot([visible], duration: -1) == nil)
        #expect(snapshot([visible], duration: .infinity) == nil)
        #expect(snapshot([]) == nil)
        #expect(snapshot([.init(label: "Trend", kind: .line, points: observations, isOverlay: true)]) == nil)
        #expect(snapshot([.init(label: "Steps", kind: .bar, points: [.init(date: day, value: 0)])]) != nil)
    }

    @Test("Range charts keep the average inside valid lower and upper bounds")
    func rangeBounds() throws {
        let ranges = [RangeDataPoint(date: day, min: 50, max: 80, average: 70),
                      RangeDataPoint(date: day, min: 80, max: 50, average: 60),
                      RangeDataPoint(date: day, min: 20, max: 40, average: .nan),
                      RangeDataPoint(date: day, min: 20, max: 30, average: 50),
                      RangeDataPoint(date: day.addingTimeInterval(604_800), min: 30, max: 50, average: 40)]
        let value = try #require(snapshot([.init(label: "RHR", kind: .range, points: observations, ranges: ranges)]))
        #expect(value.series.first?.ranges.map(\.average) == [70])
        #expect(value.series.first?.points.isEmpty == true)
    }

    @Test("Complete and chart layouts render the selected size and honor source and QR choices",
          arguments: HeroShareFormat.allCases)
    func posterOptions(_ format: HeroShareFormat) throws {
        let model = try #require(snapshot([.init(label: "Steps", kind: .bar, points: observations, category: .steps),
                                           .init(label: "Trend", kind: .line, points: [
                                            .init(date: day, value: 20), .init(date: day.addingTimeInterval(518_400), value: 210)
                                           ], isOverlay: true)]))
        func render(_ layout: PeriodShareLayout, source: Bool = true, qr: Bool = true) throws -> UIImage {
            try #require(HeroShareRenderer.render(model, layout: layout, format: format,
                                                 theme: .redBreath, scheme: .dark, locale: Locale(identifier: "en_US"),
                                                 showsSources: source, showsQR: qr))
        }
        let complete = try render(.complete)
        let image = try #require(complete.cgImage)
        #expect(image.width == 1080)
        #expect(image.height == (format == .feed ? 1350 : 1920))
        let full = try #require(complete.pngData())
        let chart = try render(.chart)
        let anonymous = try render(.complete, source: false)
        #expect(full != chart.pngData())
        #expect(full != anonymous.pngData())
        let detector = try #require(CIDetector(ofType: CIDetectorTypeQRCode, context: nil,
                                               options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]))
        let codes = detector.features(in: CIImage(cgImage: image)).compactMap { $0 as? CIQRCodeFeature }
        #expect(codes.map(\.messageString) == [HeroShareRenderer.storeURL])
        let noQR = try #require(render(.complete, qr: false).cgImage)
        #expect(detector.features(in: CIImage(cgImage: noQR)).isEmpty)
    }

    @Test("Line, area and range plots render distinctly for a constant series")
    func chartVariants() throws {
        let points = observations.map { ChartDataPoint(date: $0.date, value: 60) }
        let ranges = points.map { RangeDataPoint(date: $0.date, min: 55, max: 70, average: 60) }
        func rendered(_ kind: PeriodShareSnapshot.Kind) throws -> Data {
            let model = try #require(snapshot([.init(label: "Pulse", kind: kind, points: points, ranges: ranges)]))
            return try #require(HeroShareRenderer.render(model, layout: .chart, format: .feed, theme: .oceanCool,
                                                         scheme: .light, locale: Locale(identifier: "ko_KR"))?.pngData())
        }
        let line = try rendered(.line)
        let area = try rendered(.area)
        let range = try rendered(.range)
        #expect(line != area)
        #expect(line != range)
    }

    @Test("Workout history defaults to the activity’s primary metric")
    func workoutHistoryInitialMetric() {
        #expect(WorkoutPeriodHistoryMetric.initial(for: .running, duration: 1_800) == .distance)
        #expect(WorkoutPeriodHistoryMetric.initial(for: .cycling, duration: 0) == .distance)
        #expect(WorkoutPeriodHistoryMetric.initial(for: .traditionalStrengthTraining, duration: 1_800) == .volume)
        #expect(WorkoutPeriodHistoryMetric.initial(for: .functionalStrengthTraining, duration: 0) == .volume)
        #expect(WorkoutPeriodHistoryMetric.initial(for: .stairClimbing, duration: 1_800) == .duration)
        #expect(WorkoutPeriodHistoryMetric.initial(for: .other, duration: 0) == .sessions)
    }

    @Test("Manual histories recover the primary metric from saved definitions and recorded values")
    func manualWorkoutHistoryInitialMetric() {
        let bench = ExerciseRecord(exerciseType: "Bench Press", duration: 1_800,
                                   exerciseDefinitionID: "barbell-bench-press")
        #expect(WorkoutPeriodHistoryMetric.initial(for: bench, activity: .other) == .volume)

        let legacyStrength = ExerciseRecord(exerciseType: "Seal Press", duration: 600)
        legacyStrength.sets = [WorkoutSet(setNumber: 1, weight: 30, reps: 8, isCompleted: true)]
        #expect(WorkoutPeriodHistoryMetric.initial(for: legacyStrength, activity: .other) == .volume)

        let cardio = ExerciseRecord(exerciseType: "Studio Cardio", duration: 600, distance: 2.5)
        #expect(WorkoutPeriodHistoryMetric.initial(for: cardio, activity: .mixedCardio) == .distance)
        cardio.distance = nil
        #expect(WorkoutPeriodHistoryMetric.initial(for: cardio, activity: .mixedCardio) == .duration)
    }

    @Test("Workout day, week and month are adjacent calendar windows containing the chosen session")
    func workoutHistoryWindows() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let date = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 14)))
        for period in [TimePeriod.day, .week, .month] {
            let window = try #require(WorkoutPeriodHistoryWindow(period: period, anchor: date, page: 0, calendar: calendar))
            let earlier = try #require(WorkoutPeriodHistoryWindow(period: period, anchor: date, page: -1, calendar: calendar))
            #expect(window.current.contains(date))
            #expect(window.previous == earlier.current)
            #expect(earlier.current.upperBound == window.current.lowerBound)
        }
    }

    @Test("Period export uses only the selected exercise and suppresses incomplete comparison")
    func workoutPeriodScopeAndSnapshot() throws {
        let window = try #require(WorkoutPeriodHistoryWindow(period: .week, anchor: day, page: 0))
        let record = ExerciseRecord(date: day, exerciseType: "Bench Press", duration: 1_800,
                                    exerciseDefinitionID: "barbell-bench-press")
        let other = ExerciseRecord(date: day, exerciseType: "Squat", duration: 2_400,
                                   exerciseDefinitionID: "barbell-squat")
        let scope = WorkoutPeriodHistoryScope.definition("barbell-bench-press")
        let observations = WorkoutPeriodHistoryData.observations(scope: scope, records: [record, other], workouts: [], tombstones: [])
        #expect(observations.count == 1)
        let snapshot = try #require(WorkoutPeriodHistoryData.snapshot(title: "Bench Press", window: window,
            observations: observations, metric: .duration, weightUnit: .kg, incomplete: true))
        #expect(snapshot.series.first?.points.map(\.value) == [30])
        #expect(snapshot.comparison == nil)
        #expect(snapshot.notice != nil)
    }

    @Test("Workout period history preserves richer cardio and exact archive precedence")
    func workoutHistorySourceDeduplication() throws {
        let record = ExerciseRecord(date: day, exerciseType: "running", duration: 1_200, exerciseDefinitionID: "running")
        let workout = WorkoutSummary(id: "running-hk", type: "Running", activityType: .running,
                                     duration: 1_200, calories: 100, distance: 2_000, date: day,
                                     isFromThisApp: true)
        let cardio = WorkoutPeriodHistoryData.observations(
            scope: .activity(.running), records: [record], workouts: [workout], tombstones: []
        )
        #expect(cardio.count == 1)
        #expect(cardio.first?.isLocal == false)
        #expect(cardio.first?.distance == 2)

        let bench = ExerciseRecord(date: day, exerciseType: "strength", duration: 1_800,
                                   exerciseDefinitionID: "barbell-bench-press")
        let archive = WorkoutStrengthArchive(recordID: bench.id, exerciseDefinitionID: "barbell-bench-press", sets: [
            .init(id: UUID(), number: 1, type: "working", weight: 60, reps: 10, duration: nil,
                  distance: nil, intensity: nil, restDuration: nil, rpe: nil, plannedReps: nil, rpeSource: nil)
        ])
        let imported = WorkoutSummary(id: "bench-hk", type: "Bench Press", activityType: .traditionalStrengthTraining,
                                      duration: 1_800, calories: 100, distance: nil, date: day,
                                      strengthArchive: archive)
        let strength = WorkoutPeriodHistoryData.observations(
            scope: .definition("barbell-bench-press"), records: [bench], workouts: [imported], tombstones: []
        )
        #expect(strength.count == 1)
        #expect(strength.first?.isLocal == false)
        #expect(strength.first?.volume == 600)
        bench.sets = [WorkoutSet(setNumber: 1, weight: 65, reps: 10, isCompleted: true)]
        let completed = WorkoutPeriodHistoryData.observations(
            scope: .definition("barbell-bench-press"), records: [bench], workouts: [imported], tombstones: []
        )
        #expect(completed.count == 1)
        #expect(completed.first?.isLocal == true)
        #expect(completed.first?.volume == 650)

        let duplicateImport = WorkoutSummary(id: "bench-hk-duplicate", type: "Bench Press",
                                             activityType: .traditionalStrengthTraining, duration: 1_800,
                                             calories: 100, distance: nil, date: day, strengthArchive: archive)
        let restored = WorkoutPeriodHistoryData.observations(
            scope: .definition("barbell-bench-press"), records: [], workouts: [imported, duplicateImport], tombstones: []
        )
        #expect(restored.count == 1)
        let deleted = WorkoutPeriodHistoryData.observations(
            scope: .definition("barbell-bench-press"), records: [bench], workouts: [imported, duplicateImport],
            tombstones: ["record-\(bench.id.uuidString)"]
        )
        #expect(deleted.isEmpty)
    }

    @Test("Named workout histories include exact HealthKit links without archive metadata")
    func workoutHistoryLinkedRecordWithoutArchive() {
        let workout = WorkoutSummary(id: "linked", type: "Strength", activityType: .traditionalStrengthTraining,
                                     duration: 1_800, calories: 100, distance: nil, date: day)
        let unrelated = WorkoutSummary(id: "other", type: "Strength", activityType: .traditionalStrengthTraining,
                                        duration: 900, calories: 20, distance: nil, date: day)
        let record = ExerciseRecord(date: day, exerciseType: "Bench Press", duration: 0,
                                    healthKitWorkoutID: workout.id, exerciseDefinitionID: "barbell-bench-press")
        for scope in [WorkoutPeriodHistoryScope.definition("barbell-bench-press"), .manualType("Bench Press")] {
            let observations = WorkoutPeriodHistoryData.observations(
                scope: scope, records: [record], workouts: [workout, unrelated], tombstones: []
            )
            #expect(observations.count == 1)
            #expect(observations.first?.duration == 30)
            #expect(observations.first?.calories == 100)
            let deleted = WorkoutPeriodHistoryData.observations(
                scope: scope, records: [record], workouts: [workout, unrelated], tombstones: [workout.id]
            )
            #expect(deleted.isEmpty)
        }
    }

    @Test("Navigating forward from an older session does not display future workout dates")
    func workoutHistoryClampsNewestPage() throws {
        let calendar = Calendar(identifier: .gregorian)
        let now = day.addingTimeInterval(3 * 86_400)
        let window = try #require(WorkoutPeriodHistoryWindow(period: .week, anchor: day, page: 1, calendar: calendar, now: now))
        let tomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)))
        #expect(window.current.upperBound == tomorrow)
    }

    @Test("Gaps split connected points and meal markers stay inside the displayed window")
    func segmentsAndMarkers() throws {
        let value = try #require(snapshot([.init(label: "Water", kind: .area, points: observations,
                                                 gapThreshold: 36 * 3600)],
                                          markers: [day.addingTimeInterval(-1), day, day.addingTimeInterval(604_800)]))
        #expect(value.series.first?.segments.map { $0.count } == [2, 1])
        #expect(value.markers == [day])
    }

    @Test("Training load moving averages preserve missing observation gaps")
    func trainingLoadAverageGaps() throws {
        let window = day..<day.addingTimeInterval(7 * 86_400)
        let model = try #require(ActivityDailyHistoryShare.makeTrend(title: "Training Load", metric: "Load",
            basis: "Daily totals", window: window, period: .week, points: observations,
            movingAverage: observations, summarizesTotal: true, isComplete: false,
            movingAverageGapThreshold: 36 * 3600))
        #expect(model.series.last?.isOverlay == true)
        #expect(model.series.last?.segments.map(\.count) == [2, 1])
    }

    @Test("A partial-records notice survives source removal in both layouts", arguments: PeriodShareLayout.allCases)
    func visibleNotice(_ layout: PeriodShareLayout) throws {
        let series = [PeriodShareSnapshot.Series(label: "Run", kind: .stackedBar, points: observations),
                      PeriodShareSnapshot.Series(label: "Bike", kind: .stackedBar, points: observations)]
        func png(_ notice: String?) throws -> Data {
            let model = try #require(snapshot(series, notice: notice))
            return try #require(HeroShareRenderer.render(model, layout: layout, format: .feed, theme: .redBreath,
                                                         scheme: .dark, locale: Locale(identifier: "en_US"),
                                                         showsSources: false)?.pngData())
        }
        let partial = try png("Partial records")
        let complete = try png(nil)
        #expect(partial != complete)
    }

    @Test("Isolated glucose measurements and meal markers render independently")
    func pointMarkers() throws {
        func png(_ kind: PeriodShareSnapshot.Kind, markers: [Date] = []) throws -> Data {
            let model = try #require(snapshot([.init(label: "Glucose", kind: kind, points: observations)],
                                              markers: markers))
            return try #require(HeroShareRenderer.render(model, layout: .chart, format: .feed, theme: .redBreath,
                                                         scheme: .dark, locale: Locale(identifier: "en_US"))?.pngData())
        }
        let dots = try png(.point)
        let line = try png(.line)
        let meal = try png(.point, markers: [day.addingTimeInterval(7200)])
        #expect(dots != line)
        #expect(dots != meal)
    }
}
