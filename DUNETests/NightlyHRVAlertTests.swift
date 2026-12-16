import Foundation
import HealthKit
import Testing
@testable import DUNE

private typealias Policy = EvaluateNightlyHRVAlertUseCase

private struct HRVFixture {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
    let stream = Policy.Stream(source: "watch", device: "first")
    let otherStream = Policy.Stream(source: "watch", device: "second")
    private let referenceDay = Date(timeIntervalSince1970: 1_735_689_600)

    func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: referenceDay)! }

    func night(_ offset: Int, _ value: Double, stream: Policy.Stream? = nil) -> Policy.Night {
        Policy.Night(day: day(offset), stream: stream ?? self.stream, value: value)
    }

    func baseline(count: Int = 28, stream: Policy.Stream? = nil) -> [Policy.Night] {
        (0..<count).map { night(-30 + $0, 50, stream: stream) }
    }

    func store(_ defaults: UserDefaults) -> NotificationThrottleStore {
        NotificationThrottleStore(defaults: defaults, calendar: calendar)
    }
}

@Suite("Nightly HRV alerts")
struct NightlyHRVAlertTests {
    private let fixture = HRVFixture()

    @Test("Requires the latest night plus another low within three calendar nights", arguments: [-2, -1])
    func twoLowNights(priorDay: Int) {
        let nights = fixture.baseline() + [fixture.night(priorDay, 47), fixture.night(0, 48)]
        let result = Policy.evaluate(nights: nights, activeEpisode: nil, today: fixture.day(0), calendar: fixture.calendar)
        #expect(result?.alertValue == 48)
        #expect(result?.episode?.lowerBound == 50)
    }

    @Test("One low, an increase, an expired low, and historical-only lows stay quiet")
    func rejectsUnconfirmedOrStaleLows() {
        let cases = [
            [fixture.night(0, 38)],
            [fixture.night(-1, 60), fixture.night(0, 65)],
            [fixture.night(-3, 38), fixture.night(0, 38)],
            [fixture.night(-2, 38), fixture.night(-1, 38)],
            [fixture.night(-1, 38), fixture.night(0, 50)],
            [fixture.night(-1, 38), fixture.night(0, .nan)]
        ]
        for recent in cases {
            let result = Policy.evaluate(nights: fixture.baseline(count: 27) + recent, activeEpisode: nil,
                                         today: fixture.day(0), calendar: fixture.calendar)
            #expect(result?.alertValue == nil)
        }
    }

    @Test("At least 14 comparable earlier nights are required and the device is kept separate")
    func requiresPersonalBaseline() {
        let recent = [fixture.night(-1, 35), fixture.night(0, 36)]
        let enough = fixture.baseline(count: 14) + recent
        let insufficient = fixture.baseline(count: 13) + fixture.baseline(stream: fixture.otherStream) + recent
        #expect(Policy.evaluate(nights: enough, activeEpisode: nil, today: fixture.day(0),
                                calendar: fixture.calendar)?.alertValue == 36)
        #expect(Policy.evaluate(nights: insufficient, activeEpisode: nil, today: fixture.day(0),
                                calendar: fixture.calendar) == nil)
        let anotherDevice = [fixture.night(-1, 35, stream: fixture.otherStream), fixture.night(0, 36)]
        #expect(Policy.evaluate(nights: fixture.baseline() + anotherDevice, activeEpisode: nil,
                                today: fixture.day(0), calendar: fixture.calendar)?.alertValue == nil)
    }

    @Test("Uses the interpolated tenth percentile of the 28 nights before the comparison window")
    func personalLowerBound() throws {
        let baseline = (0..<28).map { fixture.night($0 - 30, Double(40 + $0)) }
        let result = try #require(Policy.evaluate(
            nights: baseline + [fixture.night(-2, 10), fixture.night(-1, 42), fixture.night(0, 42)],
            activeEpisode: nil, today: fixture.day(0), calendar: fixture.calendar
        ))
        #expect(result.episode?.lowerBound == 42.7)
        #expect(result.alertValue == 42)
    }

    @Test("A continuous decline stays quiet after seven days and across store recreation")
    func prolongedDecline() throws {
        let name = "hrv-episode-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let nights = fixture.baseline() + (-2...12).map { fixture.night($0, 37) }
        let first = fixture.store(defaults)
        #expect(first.claimNightlyHRVAlert(nights: nights, now: fixture.day(0)) == 37)
        #expect(first.claimNightlyHRVAlert(nights: nights, now: fixture.day(0)) == nil)
        #expect(fixture.store(defaults).claimNightlyHRVAlert(nights: nights, now: fixture.day(9)) == nil)
    }

    @Test("A missing night between typical readings does not end an episode")
    func missingNightDoesNotRearm() throws {
        let active = Policy.Episode(beganOn: fixture.day(-9), stream: fixture.stream, lowerBound: 45)
        let nights = fixture.baseline(count: 21) + [
            fixture.night(-5, 50), fixture.night(-3, 50), fixture.night(-1, 35), fixture.night(0, 36)
        ]
        let result = try #require(Policy.evaluate(nights: nights, activeEpisode: active, today: fixture.day(0), calendar: fixture.calendar))
        #expect(result.episode == active)
        #expect(result.alertValue == nil)
    }

    @Test("A partial recovery on the latest night cannot prematurely end a persisted decline")
    func sameDayRecoveryCorrection() throws {
        let name = "hrv-recovery-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = fixture.store(defaults)
        let baseline = fixture.baseline() + [fixture.night(-1, 37), fixture.night(0, 37)]
        #expect(store.claimNightlyHRVAlert(nights: baseline, now: fixture.day(0)) == 37)
        let partialRecovery = baseline + [fixture.night(6, 50), fixture.night(7, 50)]
        #expect(store.claimNightlyHRVAlert(nights: partialRecovery, now: fixture.day(7)) == nil)
        let corrected = baseline + [fixture.night(6, 50), fixture.night(7, 37), fixture.night(8, 37)]
        #expect(fixture.store(defaults).claimNightlyHRVAlert(nights: corrected, now: fixture.day(8)) == nil)
    }

    @Test("Baseline snapshots are reused only when both streams and the authorized window match", arguments: [true, false], [true, false])
    func baselineCacheInvalidation(sleepChanged: Bool, hrvChanged: Bool) {
        let window = NightlyHRVQueryService.HistoryWindow(sleepStart: fixture.day(-30), hrvStart: fixture.day(-30), end: fixture.day(-2))
        let snapshot = NightlyHRVQueryService.BaselineSnapshot(window: window, sleepCursor: Data(), hrvCursor: Data(), nights: fixture.baseline())
        let result = snapshot.reusableNights(in: window, sleepChanged: sleepChanged, hrvChanged: hrvChanged)
        #expect((result == nil) == (sleepChanged || hrvChanged))
        let restricted = NightlyHRVQueryService.HistoryWindow(sleepStart: fixture.day(-29), hrvStart: fixture.day(-30), end: fixture.day(-2))
        #expect(snapshot.reusableNights(in: restricted, sleepChanged: false, hrvChanged: false) == nil)
    }

    @Test("A recovered episode can notify again at exactly 168 elapsed hours", arguments: [-1.0, 0.0])
    func elapsedCooldown(secondOffset: TimeInterval) throws {
        let name = "hrv-interval-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = fixture.store(defaults)
        let nights = fixture.baseline() + [
            fixture.night(-1, 38), fixture.night(0, 38), fixture.night(2, 50), fixture.night(3, 50),
            fixture.night(6, 36), fixture.night(7, 36), fixture.night(8, 36)
        ]
        let firstSend = fixture.day(0).addingTimeInterval(9 * 3_600)
        #expect(store.claimNightlyHRVAlert(nights: nights, now: firstSend) == 38)
        let nextSend = firstSend.addingTimeInterval(7 * 86_400 + secondOffset)
        #expect(store.claimNightlyHRVAlert(nights: nights, now: nextSend) == (secondOffset == 0 ? 36 : nil))
        // Even an episode suppressed by the cooldown is not delivered retrospectively.
        #expect(store.claimNightlyHRVAlert(nights: nights, now: fixture.day(8)) == nil)
    }

    @Test("An HRV send made by the previous policy is honored after upgrade")
    func cooldownSurvivesUpgrade() throws {
        let name = "hrv-upgrade-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = fixture.store(defaults)
        let legacy = HealthInsight(type: .hrvAnomaly, title: "HRV", body: "38 ms", severity: .attention)
        store.recordSent(insight: legacy, now: fixture.day(-1))
        let nights = fixture.baseline() + [fixture.night(-1, 36), fixture.night(0, 36)]
        #expect(store.claimNightlyHRVAlert(nights: nights, now: fixture.day(0)) == nil)
    }

    @Test("Sleeping samples join across midnight, exclude awake gaps, and use a median per device")
    func joinsSleepAndHRV() throws {
        let day = fixture.day(0)
        func time(_ minutes: Double) -> Date { day.addingTimeInterval(minutes * 60) }
        func interval(_ start: Double, _ end: Double) -> VitalSourceRecord {
            .init(source: "watch", device: nil, value: end - start, start: time(start), end: time(end), receivedAt: nil)
        }
        func sample(_ start: Double, _ end: Double, _ value: Double, stream: Policy.Stream? = nil) -> NightlyHRVQueryService.Sample {
            .init(start: time(start), end: time(end), value: value, stream: stream ?? fixture.stream)
        }
        let sleep = VitalSourceDay(day: day, value: 470, measuredAt: time(370), adopted: [
            interval(-120, 0), interval(0, 150), interval(160, 370), interval(500, 535)
        ], overlaps: [])
        let intervals = try #require(NightlyHRVQueryService.sleepIntervals(for: sleep, through: time(550), calendar: fixture.calendar))
        let result = NightlyHRVQueryService.nightlyMedians(sleep: [intervals], samples: [
            sample(-1, 1, 40), sample(10, 11, 50), sample(15, 16, 100), sample(151, 154, 1),
            sample(500, 501, 500), sample(20, 21, 80, stream: fixture.otherStream)
        ])
        #expect(result.count == 2)
        #expect(result.first { $0.stream == fixture.stream }?.value == 50)
        #expect(result.first { $0.stream == fixture.otherStream }?.value == 80)
    }

    @Test("A partial low night waits for the sleep session gap before using its median")
    func unsettledNightCanReceiveNormalSamples() throws {
        let day = fixture.day(0)
        func time(_ minutes: Double) -> Date { day.addingTimeInterval(minutes * 60) }
        func sleep(endingAt end: Double) -> VitalSourceDay {
            let record = VitalSourceRecord(source: "watch", device: nil, value: end + 120,
                                           start: time(-120), end: time(end), receivedAt: nil)
            return VitalSourceDay(day: day, value: end + 120, measuredAt: time(end), adopted: [record], overlaps: [])
        }
        let firstBatch = time(370).addingTimeInterval(-DetectNapsUseCase.sleepSessionGap)
        #expect(NightlyHRVQueryService.sleepIntervals(for: sleep(endingAt: 360), through: firstBatch, calendar: fixture.calendar) == nil)

        let settledBatch = time(520).addingTimeInterval(-DetectNapsUseCase.sleepSessionGap)
        let night = try #require(NightlyHRVQueryService.sleepIntervals(
            for: sleep(endingAt: 480), through: settledBatch, calendar: fixture.calendar
        ))
        let samples = [(330.0, 35.0), (395, 54), (420, 55)].map { minute, value in
            NightlyHRVQueryService.Sample(start: time(minute), end: time(minute + 1), value: value, stream: fixture.stream)
        }
        let measurements = NightlyHRVQueryService.nightlyMedians(sleep: [night], samples: samples)
        #expect(measurements.first?.value == 54)
        let evaluation = Policy.evaluate(nights: fixture.baseline() + [fixture.night(-1, 38)] + measurements,
                                        activeEpisode: nil, today: day, calendar: fixture.calendar)
        #expect(evaluation?.alertValue == nil)
    }
}

@Suite("HRV notification frequency replay")
struct NightlyHRVReplayTests {
    private let fixture = HRVFixture()

    struct Day: Sendable {
        var night: Double? = 50
        var daytime: [Double] = [49, 50, 51]
        var readings: [Double] { (night.map { [$0, $0] } ?? []) + daytime }
    }

    struct Scenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let days: [Day]
        let previousDays: [Int]
        let proposedDays: [Int]
    }

    private static func makeDays(_ replace: (Int) -> Day?) -> [Day] {
        (0..<30).map { replace($0) ?? Day() }
    }

    static let scenarios = [
        Scenario(testDescription: "Isolated daytime spikes", days: makeDays { day in
            day.isMultiple(of: 3) ? Day(daytime: [69, 50, 51]) : nil
        }, previousDays: [0, 3, 6, 9, 12, 15, 18, 21, 24, 27], proposedDays: []),
        Scenario(testDescription: "Persistent decline and recovery", days: makeDays { day in
            day < 12 ? Day(night: 35, daytime: [35, 35, 35]) : nil
        }, previousDays: [0, 1, 2, 12, 13, 14, 15], proposedDays: [1]),
        Scenario(testDescription: "New episodes inside and outside cooldown", days: makeDays { day in
            switch day {
            case 0, 1, 4, 5: Day(night: 36, daytime: [36, 37, 38])
            case 11, 12: Day(night: 30, daytime: [30, 31, 32])
            case 23, 24: Day(night: 27, daytime: [27, 28, 29])
            default: nil
            }
        }, previousDays: [0, 1, 4, 6, 7, 11, 12, 23, 24], proposedDays: [1, 12, 24]),
        Scenario(testDescription: "Intermittent sleep tracking", days: makeDays { day in
            switch day {
            case 0, 2: Day(night: 35, daytime: [35, 49, 51])
            case 1, 3: Day(night: nil, daytime: [49, 50, 51])
            default: nil
            }
        }, previousDays: [0, 2], proposedDays: [2])
    ]

    @Test("Replays 30 days of identical input through both policies", arguments: scenarios)
    func replay(scenario: Scenario) throws {
        let name = "hrv-replay-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = fixture.store(defaults)
        let warmup = Array(repeating: Day(), count: 30)
        let history = warmup + scenario.days
        var previous: [Int] = []
        var proposed: [Int] = []
        for day in scenario.days.indices {
            let current = warmup.count + day
            let averages = history[(current - 7)..<current].map { day in
                day.readings.reduce(0, +) / Double(day.readings.count)
            }
            let average = averages.reduce(0, +) / Double(averages.count)
            // The old path compared each incoming batch's last sample to the
            // preceding seven calendar days, stopping at the first send that day.
            if history[current].readings.contains(where: { abs(($0 - average) / average) >= 0.20 }) {
                previous.append(day)
            }
            let nights = history.prefix(current + 1).enumerated().compactMap { index, record in
                record.night.map { fixture.night(index - warmup.count, $0) }
            }
            if store.claimNightlyHRVAlert(nights: nights, now: fixture.day(day).addingTimeInterval(9 * 3_600)) != nil {
                proposed.append(day)
            }
        }
        #expect(previous == scenario.previousDays)
        #expect(proposed == scenario.proposedDays)
    }
}
