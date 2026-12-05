import Foundation

/// Resolves manual daily totals after independent CloudKit writes converge.
@MainActor
enum HabitLogResolution {
    static let dailyTotalMemo = "[dune-life-daily-total]"
    static let notDoneMemo = "[dune-life-not-done]"
    private static let skipMemo = "[dune-life-cycle-skip]"
    private static let snoozeMemo = "[dune-life-cycle-snooze]"

    private struct DayKey: Hashable {
        let habitID: UUID
        let day: Date
    }

    static func resolve(
        _ logs: [HabitLog], habitID: UUID? = nil, calendar: Calendar = .current
    ) -> [HabitLog] {
        let groups = Dictionary(grouping: logs) {
            DayKey(habitID: habitID ?? $0.habitDefinition?.id ?? $0.id, day: calendar.startOfDay(for: $0.date))
        }
        var retainedIDs = Set<UUID>()

        for dayLogs in groups.values {
            guard let winner = dayLogs.filter({
                !$0.isAutoCompleted && ($0.memo == dailyTotalMemo || isExplicitlyNotDone($0))
            })
                .max(by: isEarlier) else {
                retainedIDs.formUnion(dayLogs.map(\.id))
                continue
            }

            retainedIDs.insert(winner.id)
            for log in dayLogs where log.isAutoCompleted {
                retainedIDs.insert(log.id)
            }
            // An explicit cycle action made after the total remains an event.
            for log in dayLogs where isCycleAction(log) && isEarlier(winner, log) {
                retainedIDs.insert(log.id)
            }
        }

        return logs.filter { retainedIDs.contains($0.id) }
    }

    static func comparisonDays(
        for habit: HabitDefinition, queryLogs: [HabitLog], window: HabitComparison.Window
    ) -> [HabitComparison.HabitDay] {
        let calendar = window.calendar
        let firstDay = max(window.firstHabitDay, calendar.startOfDay(for: habit.createdAt))
        let end = calendar.startOfDay(for: window.referenceDate)
        let queryMatches = queryLogs.filter { $0.habitDefinition?.id == habit.id }
        let candidates = ((habit.logs ?? []) + queryMatches).filter {
            !$0.isAutoCompleted && $0.date >= firstDay && $0.date < end
        }
        let unique = Dictionary(candidates.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        let resolved = resolve(Array(unique.values), habitID: habit.id, calendar: calendar)
        let byDay = Dictionary(grouping: resolved) { calendar.startOfDay(for: $0.date) }

        return byDay.compactMap { day, logs in
            if logs.contains(where: isExplicitlyNotDone) {
                return .init(day: day, state: .notDone)
            }
            guard logs.contains(where: { $0.value.isFinite && $0.value > 0 }) else { return nil }
            return .init(day: day, state: .done)
        }
    }

    static func isDailyTotal(_ log: HabitLog) -> Bool {
        !log.isAutoCompleted && log.memo == dailyTotalMemo
    }

    static func isZeroTombstone(_ log: HabitLog) -> Bool {
        isDailyTotal(log) && log.value == 0
    }

    static func isExplicitlyNotDone(_ log: HabitLog) -> Bool {
        !log.isAutoCompleted && log.memo == notDoneMemo && log.value == 0
    }

    static func isEarlier(_ lhs: HabitLog, _ rhs: HabitLog) -> Bool {
        let leftTime = lhs.completedAt ?? .distantPast
        let rightTime = rhs.completedAt ?? .distantPast
        if leftTime != rightTime { return leftTime < rightTime }
        return lhs.id.uuidString < rhs.id.uuidString
    }

    static func action(for log: HabitLog) -> HabitCycleAction {
        switch log.memo {
        case skipMemo: .skip
        case snoozeMemo: .snooze
        default: .complete
        }
    }

    private static func isCycleAction(_ log: HabitLog) -> Bool {
        !log.isAutoCompleted && (log.memo == skipMemo || log.memo == snoozeMemo)
    }
}
