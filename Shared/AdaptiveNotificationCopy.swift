import Foundation

/// Selects a localized variant by calendar period. Re-evaluating an event on
/// the same day produces the same copy, including retries and pending requests.
enum AdaptiveNotificationCopy {
    enum Cadence { case day, week }

    static func choose<T>(
        _ first: T,
        alternatives: [T],
        on date: Date = Date(),
        cadence: Cadence = .day,
        calendar: Calendar = .current
    ) -> T {
        guard !alternatives.isEmpty else { return first }
        let periodStart = cadence == .week
            ? calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date
            : calendar.startOfDay(for: date)
        guard let day = calendar.ordinality(of: .day, in: .era, for: periodStart) else { return first }
        let period = cadence == .week ? day / 7 : day
        let index = period % (alternatives.count + 1)
        return index == 0 ? first : alternatives[index - 1]
    }
}
