import Foundation

/// Persistence must atomically read, evaluate and save State before delivering an alert.
enum EvaluateHealthTrendAlertUseCase {
    struct Episode: Codable, Equatable, Sendable {
        let beganOn: Date
        let direction: HealthTrendDirection
        let baselineAverage: Double
    }

    struct State: Codable, Equatable, Sendable {
        // Retain the preceding episode after recovery to distinguish a reversal from
        // recurrence and to keep the original baseline as the recovery reference.
        var episode: Episode?
        var recoveredOn: Date?

        init(episode: Episode? = nil, recoveredOn: Date? = nil) {
            self.episode = episode
            self.recoveredOn = recoveredOn
        }
    }

    struct Evaluation: Sendable {
        let state: State
        let shouldNotify: Bool
    }

    static func evaluate(
        comparison: HealthTrendComparison,
        days: [HealthTrendDay],
        state: State,
        calendar: Calendar = .current
    ) -> Evaluation {
        var next = state
        let values = EvaluateHealthTrendUseCase.validDailyValues(
            metric: comparison.metric, days: days, calendar: calendar
        )
        if let episode = state.episode {
            // A later correction to the same completed day cannot re-arm an episode.
            guard comparison.referenceDate > episode.beganOn,
                  state.recoveredOn.map({ comparison.referenceDate > $0 }) ?? true else {
                return Evaluation(state: next, shouldNotify: false)
            }
            let opposite: (Double) -> Bool = { value in
                episode.direction == .increase ? value <= episode.baselineAverage : value >= episode.baselineAverage
            }
            let isRecoveryPair: (Date) -> Bool = { day in
                guard let previous = calendar.date(byAdding: .day, value: -1, to: day),
                      previous > episode.beganOn,
                      previous >= comparison.baselineInterval.start,
                      let earlier = values[previous], let latest = values[day] else { return false }
                return opposite(earlier) && opposite(latest)
            }
            // Completed days can still be corrected by delayed sync. Revalidate a
            // stored pair while both dates remain in the query's calendar coverage.
            // Once it ages out, absent observations are not evidence of a correction.
            if let recoveredOn = next.recoveredOn,
               let previous = calendar.date(byAdding: .day, value: -1, to: recoveredOn),
               previous >= comparison.baselineInterval.start,
               !isRecoveryPair(recoveredOn) {
                next.recoveredOn = nil
            }
            if next.recoveredOn == nil {
                let completed = values.keys.filter {
                    $0 > episode.beganOn && $0 >= comparison.baselineInterval.start
                        && $0 < comparison.referenceDate
                }.sorted()
                next.recoveredOn = completed.first(where: isRecoveryPair)
            }
            let recent = values.filter {
                $0.key >= comparison.recentInterval.start && $0.key < comparison.recentInterval.end
            }.map(\.value)
            let reverses = comparison.direction != nil && comparison.direction != episode.direction
                && comparison.recentInterval.start > episode.beganOn
                && recent.count == 5 && recent.allSatisfy {
                    episode.direction == .increase ? $0 < episode.baselineAverage : $0 > episode.baselineAverage
                }
            let recurs = next.recoveredOn.map { comparison.recentInterval.start > $0 } ?? false
            guard reverses || recurs else { return Evaluation(state: next, shouldNotify: false) }
        }
        guard let direction = comparison.direction, let baseline = comparison.baselineAverage,
              let beganOn = calendar.date(byAdding: .day, value: -1, to: comparison.referenceDate) else {
            return Evaluation(state: next, shouldNotify: false)
        }
        next = State(episode: Episode(beganOn: beganOn, direction: direction, baselineAverage: baseline))
        return Evaluation(state: next, shouldNotify: true)
    }
}
