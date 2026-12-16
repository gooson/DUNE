import Foundation

enum EvaluateNightlyHRVAlertUseCase {
    static let historyDays = 31
    static let minimumSendInterval: TimeInterval = 7 * 24 * 60 * 60

    struct Stream: Codable, Hashable, Sendable {
        let source: String
        let device: String
    }

    struct Night: Sendable {
        let day: Date
        let stream: Stream
        let value: Double
    }

    struct Episode: Codable, Equatable, Sendable {
        let beganOn: Date
        let stream: Stream
        let lowerBound: Double
    }

    struct Evaluation: Sendable {
        let episode: Episode?
        let alertValue: Double?
    }

    private struct Calibration {
        let stream: Stream
        let values: [Date: Double]
        let baselineCount: Int
        let lowerBound: Double
    }

    static func evaluate(
        nights: [Night],
        activeEpisode: Episode?,
        today: Date,
        calendar: Calendar
    ) -> Evaluation? {
        let days = (0..<historyDays).compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
        guard days.count == historyDays else { return nil }
        var byStream: [Stream: [Date: Double]] = [:]
        for night in nights where (1...500).contains(night.value) {
            byStream[night.stream, default: [:]][night.day] = night.value
        }

        let calibrated = byStream.compactMap { stream, values -> Calibration? in
            guard values[today] != nil else { return nil }
            let baseline = days.dropFirst(3).compactMap { values[$0] }.sorted()
            guard baseline.count >= 14 else { return nil }
            return Calibration(stream: stream, values: values, baselineCount: baseline.count,
                               lowerBound: interpolatedPercentile(0.1, in: baseline))
        }
        let selected = calibrated.sorted { lhs, rhs in
            if lhs.baselineCount != rhs.baselineCount { return lhs.baselineCount > rhs.baselineCount }
            return (lhs.stream.source, lhs.stream.device) < (rhs.stream.source, rhs.stream.device)
        }.first

        var recoveredOn: Date?
        if let activeEpisode {
            // The current night can still change as Watch records arrive in batches.
            let previousNights = days.dropFirst()
            let activeValues = byStream[activeEpisode.stream] ?? [:]
            recoveredOn = recoveryDay(
                after: activeEpisode.beganOn, in: previousNights, values: activeValues, lowerBound: activeEpisode.lowerBound
            )
            // A replacement device must establish its own baseline and show recovery
            // before it can report a new episode. Missing nights do not end one.
            if recoveredOn == nil, let selected,
               !days.prefix(3).contains(where: { activeValues[$0] != nil }) {
                recoveredOn = recoveryDay(
                    after: activeEpisode.beganOn, in: previousNights, values: selected.values, lowerBound: selected.lowerBound
                )
            }
            if recoveredOn == nil {
                guard selected != nil || activeValues[today] != nil else { return nil }
                return Evaluation(episode: activeEpisode, alertValue: nil)
            }
        }

        guard let selected else {
            return recoveredOn.map { _ in Evaluation(episode: nil, alertValue: nil) }
        }
        let lowNights = days.prefix(3).filter { day in
            (recoveredOn.map { day > $0 } ?? true) && (selected.values[day].map { $0 < selected.lowerBound } ?? false)
        }
        guard lowNights.count >= 2, lowNights.first == today else {
            return Evaluation(episode: nil, alertValue: nil)
        }
        return Evaluation(
            episode: Episode(beganOn: today, stream: selected.stream, lowerBound: selected.lowerBound),
            alertValue: selected.values[today]
        )
    }

    private static func recoveryDay(
        after beganOn: Date, in days: ArraySlice<Date>, values: [Date: Double], lowerBound: Double
    ) -> Date? {
        zip(days, days.dropFirst()).first { recent, earlier in
            guard earlier > beganOn, let first = values[earlier], let second = values[recent] else { return false }
            return first >= lowerBound && second >= lowerBound
        }?.0
    }

    // The same linear interpolation used by the Wellness personal range.
    private static func interpolatedPercentile(_ fraction: Double, in sorted: [Double]) -> Double {
        let position = Double(sorted.count - 1) * fraction
        let lower = Int(position)
        return sorted[lower] + (position - Double(lower)) * (sorted[Int(ceil(position))] - sorted[lower])
    }
}
