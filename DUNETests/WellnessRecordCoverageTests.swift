import Foundation
import SwiftData
import Testing
@testable import DUNE

@Suite("Wellness record coverage")
struct WellnessRecordCoverageTests {
    @Test("A partial boundary keeps point readings and withholds incomplete daily totals")
    func limitedHistorySeparatesUnknownPartialEmptyAndRecordedDays() throws {
        let window = WellnessRecordCoverage.Window(now: .now)
        let boundaryDay = try #require(window.days.dropLast(2).last)
        let boundary = try #require(window.calendar.date(bySettingHour: 12, minute: 0, second: 0, of: boundaryDay))
        let point = WellnessRecordCoverage.Reading(day: boundaryDay, measuredAt: boundary, value: 61, sources: ["Watch"])
        let steps = WellnessRecordCoverage.Reading(day: boundaryDay, measuredAt: boundaryDay, value: 4200, sources: [])
        let result = WellnessRecordCoverage(window: window, histories: [
            .rhr: .init(readings: [point], window: window),
            .steps: .init(readings: [steps], window: window),
            .sleep: .unavailable,
            .vo2max: .records([:])
        ], limitedStarts: [.rhr: boundary, .steps: boundary])

        #expect(result.dayStatus(for: .rhr, on: window.start) == .outsideHistory)
        #expect(result.dayStatus(for: .rhr, on: boundaryDay) == .recordedInPartialDay)
        #expect(result[.rhr].reading(on: boundaryDay)?.measuredAt == boundary)
        #expect(result.dayStatus(for: .steps, on: boundaryDay) == .partialDay)
        #expect(result[.steps].reading(on: boundaryDay) == nil)
        #expect(result.dayStatus(for: .steps, on: window.lastDay) == .empty)
        #expect(result.dayStatus(for: .sleep, on: window.lastDay) == .unavailable)
        #expect(result.dayStatus(for: .vo2max, on: window.start) == .empty)
    }

    @Test("Sleep retains exact provenance only for a complete night, even across midnight")
    func sleepProvenanceRespectsBoundaryAndWakeDate() throws {
        let window = WellnessRecordCoverage.Window(now: .now)
        let boundaryDay = try #require(window.days.dropLast(2).last)
        let partialDay = try #require(window.days.dropLast().last)
        let boundary = try #require(window.calendar.date(bySettingHour: 23, minute: 0, second: 0, of: boundaryDay))
        let completeStart = try #require(window.calendar.date(bySettingHour: 23, minute: 0, second: 0, of: partialDay))
        func reading(day: Date, start: Date) throws -> WellnessRecordCoverage.Reading {
            let end = try #require(window.calendar.date(bySettingHour: 6, minute: 0, second: 0, of: day))
            let record = VitalSourceRecord(source: "Apple Health", device: "Watch", value: 420,
                                           start: start, end: end, receivedAt: nil)
            let source = VitalSourceDay(day: day, value: 420, measuredAt: end, adopted: [record], overlaps: [])
            return .init(day: day, measuredAt: end, value: 420, sources: ["Watch"], vitalDay: source)
        }
        let firstVisibleStage = try #require(window.calendar.date(byAdding: .minute, value: 30, to: boundary))
        let incomplete = try reading(day: partialDay, start: firstVisibleStage)
        let complete = try reading(day: window.lastDay, start: completeStart)
        let clippedDays = WellnessRecordCoverageLoader.sleepDaysCrossingBoundary(boundary, in: window)
        let result = WellnessRecordCoverage(window: window, histories: [
            .sleep: .init(readings: [incomplete, complete], window: window)
        ], limitedStarts: [.sleep: boundary], incompleteSleepDays: clippedDays)

        #expect(result.dayStatus(for: .sleep, on: partialDay) == .partialDay)
        #expect(result[.sleep].reading(on: partialDay) == nil)
        #expect(result[.sleep].reading(on: window.lastDay)?.vitalDay?.adopted.first?.start == completeStart)
    }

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
            .init(day: window.start.addingTimeInterval(60), measuredAt: window.start.addingTimeInterval(60), value: 53, sources: ["Newer source"]),
            .init(day: window.lastDay, measuredAt: window.lastDay, value: .infinity, sources: []),
            .init(day: older, measuredAt: older, value: 52, sources: []),
            .init(day: window.end, measuredAt: window.end, value: 51, sources: []),
            .init(day: window.lastDay, measuredAt: window.end, value: 50, sources: [])
        ]
        let history = WellnessRecordCoverage.History(readings: readings, window: window)
        #expect(history.readings.map(\.value) == [53])
        #expect(history.readings.flatMap(\.sources) == ["Newer source"])
        #expect(history.readings.first?.day == window.start)
        #expect(history.readings.first?.measuredAt == window.start.addingTimeInterval(60))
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

    typealias Model = WellnessBodyAgeExperiment

    private func days(
        steps: Double? = 7_057, bpm: Double? = 60, sleep: Double? = 420,
        zone: Int? = 35, hours: Int = 12, count: Int = 14
    ) -> [Model.Day] {
        (0..<count).map { i in
            let date = now.addingTimeInterval(Double(i) * 86_400)
            return .init(date: date, restingBPM: bpm, sleepMinutes: sleep,
                         activity: .init(date: date, steps: steps, watchHours: hours, zoneMinutes: zone))
        }
    }

    @Test func publishedTermsAndPlateaus() {
        let rhr = Model.Metric.restingHeartRate
        let sleep = Model.Metric.sleep
        let zones = Model.Metric.zones
        #expect(rhr.years(for: 45) == 0)
        #expect(abs(rhr.years(for: 70) - 0.76961) < 0.00001)
        #expect(abs(rhr.years(for: 90) - 4.39101) < 0.0001)
        #expect(abs(sleep.years(for: 300) - 1.82322) < 0.0001)
        #expect(sleep.years(for: 360) == 0 && sleep.years(for: 540) == 0)
        #expect(abs(sleep.years(for: 600) - 2.92670) < 0.0001)
        for (minutes, delta) in [(0.0, 0.0), (115, 0), (180, -1.37218), (245, -2.74437),
                                 (418, -3.42490), (500, -3.85662), (1_000, -3.85662)] {
            #expect(abs(zones.years(for: minutes) - delta) < 0.0001)
        }
    }

    @Test func age43RegressionAndIntensity() {
        let noZone = Model(chronologicalAge: 43, days: days(zone: nil))
        #expect(noZone.estimate == 43 && noZone.isPartial)
        let active = Model(chronologicalAge: 43, days: days())
        #expect(active.estimate == 40 && !active.isPartial)
        #expect(Model(chronologicalAge: 43, days: days(steps: 9_000, zone: 72)).estimate == 39)
        #expect(Model(chronologicalAge: 18, days: days(steps: 9_000, zone: 72)).estimate == 18)
        #expect(Model(chronologicalAge: 43, days: days(steps: 7_249, zone: 0)).estimate == 43)
        #expect(Model(chronologicalAge: 43, days: days(steps: 7_415, zone: 0)).estimate == 43)
        #expect(Model(chronologicalAge: 43, days: days(bpm: 90, sleep: 300)).estimate == 46)
        #expect(Model(chronologicalAge: 43, days: days(), peakVO2: 65).estimate == active.estimate)
    }

    @Test func stepsCannotSubstituteForPhysiologyOrBirthDate() {
        #expect(Model(chronologicalAge: 43, days: days(bpm: nil, sleep: nil)).estimate == nil)
        #expect(Model(chronologicalAge: nil, days: days()).estimate == nil)
        #expect(Model(chronologicalAge: 17, days: days()).estimate == nil)
        #expect(Model(chronologicalAge: 43, days: days(bpm: .nan, sleep: .infinity)).estimate == nil)
        #expect(Model(chronologicalAge: 43, days: days(bpm: 300, sleep: 60)).estimate == nil)
        #expect(Model(chronologicalAge: 43, days: days(count: 15)).estimate == nil)
        #expect(Model(chronologicalAge: 43, days: days(count: 1) + days(count: 1)).estimate == nil)
    }

    @Test func missingDataIsNotInactivity() {
        let sparse = Model(chronologicalAge: 43, days: days(steps: 100, bpm: 70, sleep: nil, hours: 9))
        #expect(sparse.estimate == 44)
        #expect(sparse.factors.map(\.id) == [.restingHeartRate])
        #expect(Model(chronologicalAge: 43, days: days(steps: 100, count: 6)).estimate == 43)
        #expect(Model(chronologicalAge: 43, days: days(count: 7)).estimate == 43)
        #expect(Model(chronologicalAge: 43, days: days(steps: .nan, zone: nil)).estimate == 43)
        #expect(Model(chronologicalAge: 43, days: days(steps: nil, bpm: nil, sleep: 300)).estimate == 45)
    }

    @Test func evidenceUsesTheSameInputsAsTheEstimate() throws {
        let window = DateInterval(start: now, duration: 14 * 86_400)
        let start = now.addingTimeInterval(2 * 86_400)
        let recorded = Model.Day(date: start, restingBPM: 60, sleepMinutes: nil,
                                 activity: .init(date: start, steps: nil, watchHours: 10, zoneMinutes: 7,
                                                 fallbackMinutes: 3, measuredZoneMinutes: 4))
        let excluded = Model.Day(date: now, restingBPM: nil, sleepMinutes: nil,
                                 activity: .init(date: now, steps: nil, watchHours: 5, zoneMinutes: 8,
                                                 fallbackMinutes: 8, measuredZoneMinutes: 0))
        let result = Model(chronologicalAge: nil, days: [recorded, excluded], window: window, reads: [
            .sleep: .init(failed: true), .restingHeartRate: .init(limitedStart: start)
        ])
        #expect(result.usedFactor(.restingHeartRate) == nil)
        let estimated = result.applyingAge(43)
        #expect(estimated.estimate == 43 && estimated.isPartial)
        #expect(estimated.usedFactor(.restingHeartRate)?.count == 1)
        #expect(estimated.usedFactor(.zones)?.value == 3.5)
        #expect(estimated.usedFactor(.sleep) == nil && estimated.hasFailedReads)
        #expect(estimated.reads[.restingHeartRate]?.limitedStart == start)
        #expect(estimated.window == window)
        #expect(estimated.measuredZoneMinutes == 4 && estimated.fallbackMinutes == 3)
        let activity = try #require(recorded.activity)
        let bytes = try JSONEncoder().encode(activity)
        let mirrored = try JSONDecoder().decode(Model.Activity.self, from: bytes)
        #expect(mirrored.zoneMinutes == activity.zoneMinutes && mirrored.measuredZoneMinutes == nil)
    }

    @Test func reserveZonesRespectMinuteBoundariesAndGaps() {
        var watch = Model.WatchDay()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        for (seconds, bpm) in [(0, 80), (1, 140), (60, 132), (180, 108), (3600, 107)] {
            watch.record(bpm: Double(bpm), at: start.addingTimeInterval(Double(seconds)), calendar: .current)
        }
        #expect(watch.hourCount == 2)
        #expect(watch.activity(date: start, age: 40, restingBPM: 60, steps: nil).zoneMinutes == nil)
        for hour in 2...9 {
            watch.record(bpm: 70, at: start.addingTimeInterval(Double(hour * 3600)), calendar: .current)
        }
        #expect(watch.activity(date: start, age: 40, restingBPM: 60, steps: nil).zoneMinutes == 4)
        #expect(watch.activity(date: start, age: 40, restingBPM: nil, steps: nil).zoneMinutes == nil)
    }

    @Test func runningStairsAndWeightsNeverDoubleCount() throws {
        let start = Calendar.current.startOfDay(for: now)
        let window = DateInterval(start: start, duration: 3_600)
        var watch: [Date: Model.WatchDay] = [:]
        let run = try #require(Model.Workout(type: .running, start: start, duration: 1_800, steps: 4_800))
        let stairs = try #require(Model.Workout(type: .stairClimbing, start: start.addingTimeInterval(1_800),
                                                duration: 900, steps: nil))
        let strength = try #require(Model.Workout(type: .traditionalStrengthTraining,
                                                  start: start.addingTimeInterval(2_700), duration: 900, steps: nil))
        for session in [run, run, stairs, strength, strength] {
            session.merge(into: &watch, window: window, calendar: .current)
        }
        // A measured easy minute overrides fallback cadence. A hard stair minute counts twice.
        watch[start]?.record(bpm: 80, at: start, calendar: .current)
        watch[start]?.record(bpm: 150, at: start.addingTimeInterval(1_800), calendar: .current)
        watch[start]?.record(bpm: 160, at: start.addingTimeInterval(2_700), calendar: .current)
        let row = try #require(watch[start]?.activity(date: start, age: 43, restingBPM: 60, steps: nil))
        #expect(row.runMinutes == 30 && row.stairMinutes == 15 && row.strengthMinutes == 15)
        #expect(row.fallbackMinutes == 43)
        #expect(row.zoneMinutes == 74)
        #expect(Model.Workout(type: .walking, start: start, duration: 600, steps: 1_500) == nil)
        #expect(Model.Workout(type: .stairStepper, start: start, duration: 600, steps: nil)?.kind == .stairs)
        #expect(Model.Workout(type: .running, start: start, duration: 600, steps: 1_000)?.kind == .run)
        #expect(Model.Workout(type: .functionalStrengthTraining, start: start, duration: 600, steps: nil)?.kind == .strength)
        #expect(WorkoutActivityType.infer(from: "천국의 계단") == .stairClimbing)
    }

    @Test func pauseAndMidnightAreExcludedOrSplit() {
        let midnight = Calendar.current.startOfDay(for: now)
        let start = midnight.addingTimeInterval(-600)
        let window = DateInterval(start: start, duration: 1_800)
        var days: [Date: Model.WatchDay] = [:]
        let workout = Model.Workout(kind: .strength, start: start, duration: 1_200,
                                    pauses: [.init(start: midnight.addingTimeInterval(-300), duration: 600)])
        workout.merge(into: &days, window: window, calendar: .current)
        #expect(days.count == 2)
        #expect(days[midnight]?.activity(date: midnight, age: 43, restingBPM: 60, steps: nil).strengthMinutes == 15)
    }

    @Test func measuredStrengthHasAnIndependentPlateau() {
        let input = days(zone: 0).enumerated().map { i, day in
            Model.Day(date: day.date, restingBPM: 60, sleepMinutes: 420,
                      activity: .init(date: day.date, steps: 10, watchHours: 0,
                                      zoneMinutes: nil, strengthMinutes: i < 4 ? 45 : 0))
        }
        let result = Model(chronologicalAge: 43, days: input)
        #expect(result.estimate == 42)
        #expect(result.factors.last?.value == 90)
        #expect(abs(Model.Metric.strength.years(for: 90) + 1.39262) < 0.0001)
        #expect(Model.Metric.strength.years(for: 90) == Model.Metric.strength.years(for: 300))
    }

    @Test func stepCountCannotChangeAgeAtFixedPhysiologyAndExercise() {
        for count in [1, 1_000, 4_591, 6_290, 7_057, 7_249, 7_415, 8_000, 9_000, 20_000, 200_000] {
            let result = Model(chronologicalAge: 43, days: days(steps: Double(count)))
            #expect(result.estimate == 40)
            #expect(result.days.first?.steps == Double(count))
        }
    }

    @Test func zoneEffectIsContinuousAndMonotonic() {
        for i in 1...1_000 {
            let change = Model.Metric.zones.years(for: Double(i)) - Model.Metric.zones.years(for: Double(i - 1))
            #expect((-0.0212...0).contains(change))
        }
    }

    @MainActor @Test func macLegacyAndEnrichedMirrors() async throws {
        let dates = Array(WellnessRecordCoverage.Window(now: now).days.suffix(14))
        var snapshot = SharedHealthSnapshot(
            hrvSamples: [], todayRHR: 110, yesterdayRHR: nil, latestRHR: nil,
            rhrCollection: dates.map { ($0, 60, 60, 60) }, todaySleepStages: [], yesterdaySleepStages: [],
            latestSleepStages: nil, sleepDailyDurations: dates.map {
                .init(date: $0, totalMinutes: 420, stageBreakdown: [.core: 420])
            }, todaySteps: 1, conditionScore: nil, baselineStatus: nil, recentConditionScores: [],
            failedSources: [], fetchedAt: now
        )
        func roundTrip(_ input: SharedHealthSnapshot) throws -> Model {
            let json = try HealthSnapshotMirrorMapper.encode(HealthSnapshotMirrorMapper.makePayload(from: input))
            #expect(!json.contains("birthDate"))
            let decoded = HealthSnapshotMirrorMapper.makeSnapshot(from: try HealthSnapshotMirrorMapper.decode(json))
            return WellnessRecordCoverageLoader.bodyAge(from: decoded, now: now)
        }
        let legacy = try roundTrip(snapshot)
        let session = WellnessBodyAgeSession()
        await session.refresh { legacy }
        #expect(session.result?.estimate == nil)
        session.applyAge(44)
        #expect(session.result?.estimate == 44)
        #expect(session.result?.isPartial == true)
        await session.refresh { legacy }
        #expect(session.result?.chronologicalAge == 44)
        snapshot.bodyAgeSupplement = .init(age: 43, activity: dates.map {
            .init(date: $0, steps: 7_057, watchHours: 12, zoneMinutes: 35)
        }, peakVO2: 46)
        let enriched = try roundTrip(snapshot)
        await session.refresh { enriched }
        #expect(session.result?.chronologicalAge == 43)
        #expect(session.manualAge == nil)
        #expect(enriched.estimate == 40)
        #expect(enriched.peakVO2 == 46)
        #expect(enriched.factors.map(\.count) == [14, 14, 14])
        let container = try ModelContainer(
            for: HealthSnapshotMirrorRecord.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let writer = HealthSnapshotMirrorStore(modelContainer: container, isCloudSyncEnabled: { true })
        await writer.persist(snapshot: snapshot)
        let reader = CloudMirroredSharedHealthDataService(modelContainer: container)
        let restored = WellnessRecordCoverageLoader.bodyAge(from: await reader.fetchSnapshot(), now: now)
        #expect(restored.estimate == enriched.estimate)
        #expect(restored.chronologicalAge == 43)
        let tomorrow = WellnessRecordCoverageLoader.bodyAge(from: snapshot, now: now.addingTimeInterval(86_400))
        #expect(tomorrow.days.count == 13)
        #expect(tomorrow.isPartial)
        let stale = WellnessRecordCoverageLoader.bodyAge(from: snapshot, now: now.addingTimeInterval(16 * 86_400))
        #expect(stale.estimate == nil && stale.peakVO2 == nil)
    }

    @MainActor @Test func aLateReadCannotReplaceAFresherResult() async {
        let session = WellnessBodyAgeSession()
        let (started, markStarted) = AsyncStream<Void>.makeStream()
        let (results, complete) = AsyncStream<WellnessBodyAgeExperiment>.makeStream()
        let first = Task {
            await session.refresh {
                var iterator = results.makeAsyncIterator()
                markStarted.yield(())
                return await iterator.next() ?? .init(chronologicalAge: nil, days: [])
            }
        }
        var start = started.makeAsyncIterator()
        _ = await start.next()
        await session.refresh { .init(chronologicalAge: 40, days: []) }
        complete.yield(.init(chronologicalAge: nil, days: []))
        complete.finish()
        markStarted.finish()
        await first.value
        #expect(session.result?.chronologicalAge == 40)
    }

    @MainActor @Test func invalidatedReadCannotRestoreEvidenceAfterBackgrounding() async {
        let session = WellnessBodyAgeSession()
        let result = Model(chronologicalAge: 43, days: days())
        await session.refresh { result }
        let (started, markStarted) = AsyncStream<Void>.makeStream()
        let (continueReading, resumeRead) = AsyncStream<Void>.makeStream()
        let read = Task {
            await session.refresh {
                var iterator = continueReading.makeAsyncIterator()
                markStarted.yield(())
                _ = await iterator.next()
                return result
            }
        }
        var start = started.makeAsyncIterator()
        _ = await start.next()
        session.suspend()
        #expect(session.result == nil)
        resumeRead.finish()
        markStarted.finish()
        await read.value
        #expect(session.result == nil)
        await session.refresh { result }
        #expect(session.result == nil)
        await session.resume(.init(
            load: { result }, requestBirthDateAccess: nil,
            loadAfterPermissionChange: { .init(chronologicalAge: 43, days: []) }
        ))
        #expect(session.result?.estimate == nil)
        #expect(session.result?.usedFactor(.restingHeartRate) == nil)
    }

    @MainActor @Test func cancelledResumeStillRequiresFreshPermissionRead() async {
        let session = WellnessBodyAgeSession()
        let (started, markStarted) = AsyncStream<Void>.makeStream()
        let (pending, release) = AsyncStream<Void>.makeStream()
        session.suspend()
        let resume = Task {
            await session.resume(.init(
                load: { .init(chronologicalAge: 40, days: []) },
                requestBirthDateAccess: nil,
                loadAfterPermissionChange: {
                    var waiter = pending.makeAsyncIterator()
                    markStarted.yield(())
                    _ = await waiter.next()
                    return .init(chronologicalAge: 41, days: [])
                }
            ))
        }
        var start = started.makeAsyncIterator()
        _ = await start.next()
        resume.cancel()
        release.finish()
        markStarted.finish()
        await resume.value
        #expect(session.result == nil)
        await session.resume(.init(
            load: { .init(chronologicalAge: 40, days: []) },
            requestBirthDateAccess: nil,
            loadAfterPermissionChange: { .init(chronologicalAge: 42, days: []) }
        ))
        #expect(session.result?.chronologicalAge == 42)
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
