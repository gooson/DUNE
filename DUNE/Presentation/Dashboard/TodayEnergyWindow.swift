import Foundation

/// The observable part of a selected local day, including the previous evening.
struct TodayEnergyWindow {
    struct Period: Identifiable {
        enum ID: String, CaseIterable {
            case night
            case morning
            case afternoon
            case evening
        }

        let id: ID
        let interval: DateInterval

        func contains(start: Date, end: Date) -> Bool {
            TodayEnergyWindow.overlaps(start: start, end: end, interval: interval)
        }
    }

    let interval: DateInterval
    /// Start of the selected day in the supplied calendar.
    let midnight: Date
    let periods: [Period]

    init?(day: Date, now: Date, calendar: Calendar) {
        guard let dayInterval = calendar.dateInterval(of: .day, for: day),
              let currentDay = calendar.dateInterval(of: .day, for: now),
              dayInterval.start <= currentDay.start,
              let previousDay = calendar.date(byAdding: .day, value: -1, to: dayInterval.start),
              let previousDayInterval = calendar.dateInterval(of: .day, for: previousDay),
              let nightStart = calendar.date(
                  bySettingHour: 22, minute: 0, second: 0, of: previousDayInterval.start
              ),
              let morningStart = calendar.date(
                  bySettingHour: 6, minute: 0, second: 0, of: dayInterval.start
              ),
              let afternoonStart = calendar.date(
                  bySettingHour: 12, minute: 0, second: 0, of: dayInterval.start
              ),
              let eveningStart = calendar.date(
                  bySettingHour: 18, minute: 0, second: 0, of: dayInterval.start
              ),
              nightStart < dayInterval.start,
              dayInterval.start < morningStart,
              morningStart < afternoonStart,
              afternoonStart < eveningStart,
              eveningStart < dayInterval.end else {
            return nil
        }

        let cutoff = min(dayInterval.end, now)
        guard nightStart < cutoff else { return nil }

        midnight = dayInterval.start
        interval = DateInterval(start: nightStart, end: cutoff)

        let bounds: [(Period.ID, Date, Date)] = [
            (.night, nightStart, morningStart),
            (.morning, morningStart, afternoonStart),
            (.afternoon, afternoonStart, eveningStart),
            (.evening, eveningStart, dayInterval.end),
        ]
        periods = bounds.compactMap { id, start, end in
            let clippedEnd = min(end, cutoff)
            guard start < clippedEnd else { return nil }
            return Period(id: id, interval: DateInterval(start: start, end: clippedEnd))
        }
    }

    func contains(start: Date, end: Date) -> Bool {
        Self.overlaps(start: start, end: end, interval: interval)
    }

    private static func overlaps(start: Date, end: Date, interval: DateInterval) -> Bool {
        guard start <= end else { return false }
        if start == end {
            return interval.start <= start && start < interval.end
        }
        return start < interval.end && interval.start < end
    }
}
