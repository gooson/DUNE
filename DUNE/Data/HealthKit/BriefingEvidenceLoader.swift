import Foundation

enum BriefingEvidenceLoader {
    static func load(on day: Date, now: Date, calendar: Calendar, canReadHealth: Bool) async -> BriefingEvidence {
        guard let interval = calendar.dateInterval(of: .day, for: day), interval.start <= now else {
            return .unavailable
        }
        let asOf = min(now, interval.end.addingTimeInterval(-0.001))
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--uitesting"), args.contains("--ui-briefing-checkin") {
            if args.contains("--ui-briefing-read-failure") { return .unavailable }
            return fixture(day: day, calendar: calendar, original: false, asOf: asOf)
        }
        #endif
        guard canReadHealth else { return .unavailable }
        async let sleep = fetch(.sleep, asOf: asOf, receivedThrough: now, calendar: calendar)
        async let rhr = fetch(.rhr, asOf: asOf, receivedThrough: now, calendar: calendar)
        async let hrv = fetch(.hrv, asOf: asOf, receivedThrough: now, calendar: calendar)
        return await BriefingEvidence(sleep: sleep, rhr: rhr, hrv: hrv)
    }

    private static func fetch(
        _ metric: VitalSourceMetric, asOf: Date, receivedThrough: Date, calendar: Calendar
    ) async -> BriefingEvidence.Reading {
        do {
            let days: [VitalSourceDay]
            if calendar.timeZone == Calendar.current.timeZone {
                days = try await VitalSourceLoader.fetch(metric, now: asOf)
            } else {
                // Respect the original local day when the device has since moved.
                days = try await VitalSourceQueryService(calendar: calendar).fetch(metric, now: asOf)
            }
            return BriefingEvidence.reading(
                metric, days: days, asOf: asOf, receivedThrough: receivedThrough, calendar: calendar
            )
        } catch {
            return .unavailable
        }
    }

    #if DEBUG
    static func fixture(
        day: Date, calendar: Calendar, original: Bool, asOf: Date = .distantFuture
    ) -> BriefingEvidence {
        func reading(_ value: Double, _ hour: Int, _ minute: Int) -> BriefingEvidence.Reading {
            guard let time = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day),
                  time <= asOf else { return .missing }
            return .recorded(value, .init(measuredAt: time, names: ["Apple Watch"], receivedAt: time))
        }
        return BriefingEvidence(
            sleep: original ? reading(425, 6, 51) : reading(444, 7, 10),
            rhr: original ? .missing : reading(56, 5, 54),
            hrv: reading(48, 6, 24), hrvBasis: .sameDayRecord, rhrBasis: .sameDayRecord
        )
    }
    #endif
}
