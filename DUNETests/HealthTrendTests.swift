import Foundation
import Testing
@testable import DUNE

@Suite("HealthTrend")
struct HealthTrendTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return calendar
    }

    private var reference: Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: 15))!
    }

    private func day(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: reference)!
    }

    private func samples(baseline: Double = 60, recent: Double = 70) -> [HealthTrendDay] {
        (-31 ... -1).map { HealthTrendDay(date: day($0), value: $0 < -5 ? baseline : recent) }
    }

    private func compare(_ samples: [HealthTrendDay], metric: HealthTrendMetric = .hrv, offset: Int = 0) -> HealthTrendComparison {
        EvaluateHealthTrendUseCase.evaluate(metric: metric, days: samples, referenceDate: day(offset), calendar: calendar)
    }

    private func evaluate(
        _ samples: [HealthTrendDay], state: EvaluateHealthTrendAlertUseCase.State = .init(), offset: Int = 0
    ) -> EvaluateHealthTrendAlertUseCase.Evaluation {
        EvaluateHealthTrendAlertUseCase.evaluate(
            comparison: compare(samples, offset: offset), days: samples, state: state, calendar: calendar
        )
    }

    @Test("Each metric uses its own inclusive change threshold", arguments: HealthTrendMetric.allCases)
    func thresholds(metric: HealthTrendMetric) {
        let baseline: Double = switch metric {
        case .sleep: 420
        case .hrv, .restingHeartRate, .weight: 60
        case .steps: 8_000
        }
        let exact = compare(samples(baseline: baseline, recent: baseline + metric.threshold), metric: metric)
        #expect(exact.direction == .increase)
        #expect(compare(samples(baseline: baseline, recent: baseline - metric.threshold), metric: metric).direction == .decrease)
        #expect(compare(samples(baseline: baseline, recent: baseline + metric.threshold - 0.001), metric: metric).direction == nil)
        #expect(HealthTrendMetric(category: metric.category) == metric)
    }

    @Test("Coverage is 14 valid baseline dates and five contiguous completed dates")
    func coverage() {
        let full = samples()
        let minimal = Array(full.suffix(19))
        #expect(compare(minimal).isReady)
        #expect(compare(minimal).baselineCount == 14)
        #expect(!compare(Array(minimal.dropFirst())).isReady)
        let missing = full.filter { $0.date != day(-3) }
        #expect(compare(missing).recentCount == 4)
        #expect(compare(missing).delta == nil)
        #expect(compare(missing).direction == nil)
        #expect(compare([]).baselineAverage == nil)
    }

    @Test("Every recent date must be strictly on the same side of the baseline")
    func strictSide() {
        for value in [60.0, 59.0] {
            var mixed = samples(recent: 90)
            mixed[mixed.count - 1] = HealthTrendDay(date: day(-1), value: value)
            #expect(compare(mixed).isReady)
            #expect(compare(mixed).direction == nil)
        }
    }

    @Test("Calendar windows include DST and exclude current and old observations")
    func calendarWindows() {
        let extra = samples() + [HealthTrendDay(date: day(0), value: 200), HealthTrendDay(date: day(-32), value: 200)]
        let result = compare(extra)
        #expect(result.baselineCount == 26)
        #expect(result.recentCount == 5)
        #expect(result.baselineInterval.start == day(-31))
        #expect(result.baselineInterval.end == day(-5))
        #expect(result.recentInterval.end == reference)
        #expect(result.baselineInterval.duration != 26 * 86_400)
        #expect(result.baselineAverage == 60)
        #expect(result.recentAverage == 70)
    }

    @Test("Invalid values do not become observations", arguments: [Double.nan, .infinity, -.infinity, -1, 0, 501])
    func invalid(value: Double) {
        var input = samples()
        input[input.count - 1] = HealthTrendDay(date: day(-1), value: value)
        #expect(compare(input).recentCount == 4)
        #expect(compare(input).direction == nil)
    }

    @Test("Zero steps are recorded; missing steps are not zero")
    func zeroSteps() {
        #expect(compare(samples(baseline: 2_000, recent: 0), metric: .steps).direction == .decrease)
        #expect(compare(Array(samples(baseline: 2_000, recent: 0).dropLast()), metric: .steps).recentCount == 4)
        #expect(!HealthTrendMetric.sleep.isValid(0))
        #expect(!HealthTrendMetric.sleep.isValid(1_441))
        #expect(!HealthTrendMetric.restingHeartRate.isValid(19))
        #expect(!HealthTrendMetric.steps.isValid(200_001))
        #expect(HealthTrendMetric(category: .bodyFat) == nil)
    }

    @Test("Same-date duplicate values deduplicate, conflicting or invalid aggregates invalidate the date")
    func duplicates() {
        let same = HealthTrendDay(date: day(-1).addingTimeInterval(3_600), value: 70)
        #expect(compare(samples() + [same]).recentCount == 5)
        for value in [80.0, .nan] {
            let duplicate = HealthTrendDay(date: day(-1), value: value)
            #expect(compare(samples() + [duplicate]).recentCount == 4)
            #expect(compare([duplicate] + samples()).recentCount == 4)
        }
    }

    @Test("Late arrivals can qualify after an earlier incomplete evaluation")
    func lateSync() {
        let initial = evaluate(Array(samples().dropLast()))
        #expect(!initial.shouldNotify)
        let complete = evaluate(samples(), state: initial.state)
        #expect(complete.shouldNotify)
        #expect(!evaluate(samples(), state: complete.state).shouldNotify)
    }

    @Test("Encoded state suppresses duplicate callbacks and restart replay")
    func restart() throws {
        let first = evaluate(samples())
        let restored = try JSONDecoder().decode(
            EvaluateHealthTrendAlertUseCase.State.self, from: JSONEncoder().encode(first.state)
        )
        #expect(!evaluate(samples(), state: restored).shouldNotify)
        #expect(restored == first.state)
    }

    @Test("A rolling baseline or missing data does not end a plateau episode")
    func plateau() {
        let state = evaluate(samples()).state
        let plateau = samples() + (0...35).map { HealthTrendDay(date: day($0), value: 70) }
        let result = evaluate(plateau, state: state, offset: 36)
        #expect(result.state == state)
        #expect(!result.shouldNotify)
        #expect(evaluate([], state: state, offset: 36).state == state)
    }

    @Test("Historical corrections on the episode start day do not re-arm it")
    func sameDayCorrection() {
        let state = evaluate(samples()).state
        #expect(!evaluate(samples(recent: 40), state: state).shouldNotify)
        #expect(evaluate(samples(recent: 40), state: state).state.recoveredOn == nil)
    }

    @Test("Two consecutive completed recovery days are required; missing and current dates do not count")
    func recovery() {
        let state = evaluate(samples()).state
        let gap = samples() + [HealthTrendDay(date: day(0), value: 60), HealthTrendDay(date: day(2), value: 60)]
        #expect(evaluate(gap, state: state, offset: 3).state.recoveredOn == nil)
        let completed = samples() + (0...1).map { HealthTrendDay(date: day($0), value: 60) }
        #expect(evaluate(completed, state: state, offset: 1).state.recoveredOn == nil)
        let recovered = evaluate(completed, state: state, offset: 2)
        #expect(recovered.state.recoveredOn == day(1))
        #expect(!recovered.shouldNotify)
    }

    @Test("Same-direction recurrence needs five entirely new days after recovery")
    func recurrence() {
        let first = evaluate(samples()).state
        let recovery = samples() + (0...1).map { HealthTrendDay(date: day($0), value: 60) }
        let recovered = evaluate(recovery, state: first, offset: 2).state
        let recurrence = recovery + (2...6).map { HealthTrendDay(date: day($0), value: 80) }
        #expect(!evaluate(recurrence, state: recovered, offset: 6).shouldNotify)
        let next = evaluate(recurrence, state: recovered, offset: 7)
        #expect(next.shouldNotify)
        #expect(next.state.recoveredOn == nil)
        #expect(!evaluate(recurrence, state: next.state, offset: 7).shouldNotify)
    }

    @Test("A five-day reversal qualifies without five extra days after recovery")
    func reversal() {
        let first = evaluate(samples()).state
        let reversal = samples() + (0...4).map { HealthTrendDay(date: day($0), value: 40) }
        let result = evaluate(reversal, state: first, offset: 5)
        #expect(result.shouldNotify)
        #expect(result.state.episode?.direction == .decrease)
        #expect(!evaluate(reversal, state: result.state, offset: 5).shouldNotify)
    }

    @Test("Corrected or missing recovery days cannot re-arm the original plateau", arguments: ["missing", "modified", "conflicting"])
    func correctedRecovery(kind: String) {
        let first = evaluate(samples()).state
        let recovery = samples() + (0...1).map { HealthTrendDay(date: day($0), value: 60) }
        let recovered = evaluate(recovery, state: first, offset: 2).state
        var corrected = recovery.filter { $0.date != day(1) }
        if kind != "missing" { corrected.append(HealthTrendDay(date: day(1), value: 80)) }
        if kind == "conflicting" { corrected.append(HealthTrendDay(date: day(1), value: 60)) }
        corrected += (2...6).map { HealthTrendDay(date: day($0), value: 80) }
        #expect(compare(corrected, offset: 7).direction == .increase)
        let result = evaluate(corrected, state: recovered, offset: 7)
        #expect(!result.shouldNotify)
        #expect(result.state.recoveredOn == nil)
        #expect(result.state.episode == first.episode)
    }

    @Test("Invalidated recovery can move to a later valid pair")
    func laterRecoveryPair() {
        let first = evaluate(samples()).state
        let recovery = samples() + (0...1).map { HealthTrendDay(date: day($0), value: 60) }
        let recovered = evaluate(recovery, state: first, offset: 2).state
        let corrected = recovery.filter { $0.date != day(1) }
            + [HealthTrendDay(date: day(1), value: 80)]
            + (2...3).map { HealthTrendDay(date: day($0), value: 60) }
        let result = evaluate(corrected, state: recovered, offset: 4)
        #expect(!result.shouldNotify)
        #expect(result.state.recoveredOn == day(3))
    }

    @Test("Confirmed recovery is retained when its pair has aged out of query coverage")
    func agedRecoveryPair() {
        let first = evaluate(samples()).state
        let recovery = samples() + (0...1).map { HealthTrendDay(date: day($0), value: 60) }
        let recovered = evaluate(recovery, state: first, offset: 2).state
        let result = evaluate([], state: recovered, offset: 32)
        #expect(!result.shouldNotify)
        #expect(result.state == recovered)
    }

    @Test("An older callback cannot invalidate a recovery it does not yet cover")
    func olderRecoveryEvaluation() {
        let first = evaluate(samples()).state
        let recovery = samples() + (0...1).map { HealthTrendDay(date: day($0), value: 60) }
        let recovered = evaluate(recovery, state: first, offset: 2).state
        #expect(evaluate(samples(), state: recovered, offset: 1).state == recovered)
        #expect(!evaluate(samples(), state: recovered, offset: 1).shouldNotify)
        #expect(evaluate(samples(), state: first, offset: -1).state == first)
    }


    @Test("Raw weight measurements use the same valid daily average as detail charts")
    func dailyWeightAverages() {
        let raw = [
            HealthTrendDay(date: day(-1).addingTimeInterval(3_600), value: 72),
            HealthTrendDay(date: day(-2), value: 65),
            HealthTrendDay(date: day(-1), value: 68),
            HealthTrendDay(date: day(-1), value: 501),
            HealthTrendDay(date: day(-1), value: 0),
            HealthTrendDay(date: day(-1), value: -1),
            HealthTrendDay(date: day(-1), value: .nan),
            HealthTrendDay(date: day(-1), value: .infinity),
            HealthTrendDay(date: day(-3), value: 501)
        ]
        let averaged = EvaluateHealthTrendUseCase.dailyWeightAverages(raw, calendar: calendar)
        #expect(averaged == [HealthTrendDay(date: day(-2), value: 65), HealthTrendDay(date: day(-1), value: 70)])
        #expect(EvaluateHealthTrendUseCase.dailyWeightAverages([], calendar: calendar).isEmpty)
    }

}
