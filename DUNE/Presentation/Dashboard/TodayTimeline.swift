import Foundation

/// Read-only projection of the records that belong to one Today date.
@MainActor
struct TodayTimeline {
    struct Sleep {
        let start: Date
        let end: Date
        let minutes: Double

        static func sessions(stages: [SleepStage], on day: Date, calendar: Calendar) -> [Self] {
            let valid = stages.filter {
                $0.startDate < $0.endDate && $0.duration.isFinite && $0.duration > 0
                    && $0.startDate.timeIntervalSinceReferenceDate.isFinite
                    && $0.endDate.timeIntervalSinceReferenceDate.isFinite
            }
            return DetectNapsUseCase.sleepSessions(from: valid).compactMap { session in
                guard calendar.isDate(session.end, inSameDayAs: day),
                      let summary = SleepSummary(stages: session.stages, date: day) else { return nil }
                return Self(start: session.start, end: session.end, minutes: summary.totalSleepMinutes)
            }
        }

    }

    struct Habit {
        let name: String
        let action: HabitCycleAction
        let isDailyTotal: Bool
        let isExplicitlyNotDone: Bool
        let isAutomatic: Bool
        let type: HabitType
        let value: Double
        let unit: String?
    }

    struct Plan {
        let entry: WeeklyWorkoutPlan.Entry
        let date: Date
        let template: WorkoutTemplate?
        let linked: [WorkoutCalendarActuals.Item]
        let missingCompletion: Bool
    }

    struct Row: Identifiable {
        enum Record {
            case sleep(Sleep)
            case sleepTotal(Double)
            case workout(WorkoutCalendarActuals.Item, linkedToPlan: Bool)
            case habit(Habit)
            case plan(Plan)
        }

        let id: String
        let time: Date?
        let record: Record
    }

    let timed: [Row]
    let untimed: [Row]
    let nextPlan: Plan?
    let insightWorkoutCandidates: [WorkoutCalendarActuals.Item]

    var recent: [Row] { Array(timed.suffix(2)) }

    init(
        interval: DateInterval,
        calendar: Calendar,
        now: Date,
        sleep: [Sleep],
        sleepTotal: Double? = nil,
        records: [ExerciseRecord],
        workouts: [WorkoutSummary],
        plan: WeeklyWorkoutPlan,
        templates: [WorkoutTemplate],
        habitLogs: [HabitLog],
        tombstones: Set<String>,
        includesPreviousWorkouts: Bool = false
    ) {
        let day = interval.start
        let plannedRecords = Set(plan.entries.filter { !$0.isDeleted }.flatMap(\.completedRecordIDs))
        let index = Self.workoutIndex(records: records, workouts: workouts, plannedRecords: plannedRecords,
                                      tombstones: tombstones, calendar: calendar)
        let dayWorkouts = index.day(day, plan: plan)
        if includesPreviousWorkouts, let previousDay = calendar.date(byAdding: .day, value: -1, to: day) {
            // The model uses the completion time to admit sessions that began before midnight.
            insightWorkoutCandidates = index.day(previousDay, plan: plan).actual + dayWorkouts.actual
        } else {
            insightWorkoutCandidates = dayWorkouts.actual
        }
        let linkedIDs = Set(dayWorkouts.linkedToday.map(\.id))
        let workoutRows = dayWorkouts.actual.map { workout in
            Row(id: "workout-" + workout.id, time: workout.date,
                record: .workout(workout, linkedToPlan: linkedIDs.contains(workout.id)))
        }
        let sleepRows = sleep.filter { interval.containsTimestamp($0.end) }.map { item in
            Row(id: "sleep-\(item.start.timeIntervalSinceReferenceDate)", time: item.end, record: .sleep(item))
        }
        let habitRows = Self.habitRows(logs: habitLogs, interval: interval, calendar: calendar)
        let templatesByID = Dictionary(templates.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let planRows = plan.items(on: day, calendar: calendar).compactMap { entry -> Row? in
            let linked = index.linkedDetails(for: entry)
            let missing = !Set(entry.completedRecordIDs).isSubset(of: Set(linked.flatMap(\.linkedRecordIDs)))
            // A fully resolved same-day workout already represents this entry at its actual time.
            if entry.isCompleted && !missing && linked.allSatisfy({ interval.containsTimestamp($0.date) }) {
                return nil
            }
            let item = Plan(entry: entry, date: day, template: entry.templateID.flatMap { templatesByID[$0] },
                            linked: linked, missingCompletion: missing)
            return Row(id: "plan-" + entry.id.uuidString, time: nil, record: .plan(item))
        }
        timed = (sleepRows + workoutRows + habitRows.filter { $0.time != nil }).sorted {
            guard let left = $0.time, let right = $1.time, left != right else { return $0.id < $1.id }
            return left < right
        }
        let sleepTotalRows = sleepTotal.flatMap { minutes in
            (0...1_440).contains(minutes) ? [Row(id: "sleep-total", time: nil, record: .sleepTotal(minutes))] : nil
        } ?? []
        untimed = sleepTotalRows + planRows + habitRows.filter { $0.time == nil }
        nextPlan = Self.nextPlan(from: plan, templates: templatesByID, day: day, now: now, calendar: calendar)
    }

    private static func workoutIndex(
        records: [ExerciseRecord], workouts: [WorkoutSummary], plannedRecords: Set<UUID>,
        tombstones: Set<String>, calendar: Calendar
    ) -> WorkoutCalendarActuals.Index {
        let meaningful = records.filter {
            $0.hasMeaningfulContent && $0.date.timeIntervalSinceReferenceDate.isFinite
                && $0.duration.isFinite && $0.duration >= 0
                && !tombstones.contains("record-" + $0.id.uuidString)
                && !($0.healthKitWorkoutID.map(tombstones.contains) ?? false)
        }
        // The calendar index handles stored IDs and archives. Apply the existing Today fallback
        // for old app-created copies without IDs, and keep valid local-only sessions.
        let visible = workouts.filter {
            $0.date.timeIntervalSinceReferenceDate.isFinite && $0.duration.isFinite && $0.duration >= 0
                && !tombstones.contains($0.id)
        }
        let archiveIDs = Set(visible.compactMap { $0.strengthArchive?.recordID })
        let explicitWorkoutIDs = Set(meaningful.compactMap(\.healthKitWorkoutID))
        let unlinked = meaningful.filter { ($0.healthKitWorkoutID?.isEmpty ?? true) && !archiveIDs.contains($0.id) }
        let localPreferred = unlinked.filter { $0.hasSetData || plannedRecords.contains($0.id) }
        let unclaimed = visible.filter { !explicitWorkoutIDs.contains($0.id) && $0.strengthArchive == nil }
        let duplicateHealthIDs = Set(unclaimed.map(\.id))
            .subtracting(unclaimed.filteringAppDuplicates(against: localPreferred).map(\.id))
        let visibleWorkouts = visible.filter { !duplicateHealthIDs.contains($0.id) }
        let otherLegacyCandidates = unlinked.filter { !$0.hasSetData && !plannedRecords.contains($0.id) }
        let unlinkedCardio = [WorkoutSummary]().localRecordsForDisplay(against: otherLegacyCandidates)
        let visibleUnlinked = visibleWorkouts.localRecordsForDisplay(against: unlinkedCardio)
        let duplicateIDs = Set(unlinkedCardio.map(\.id)).subtracting(visibleUnlinked.map(\.id))
        return WorkoutCalendarActuals.Index(records: meaningful.filter { !duplicateIDs.contains($0.id) },
                                            workouts: visibleWorkouts, tombstonedIDs: tombstones, calendar: calendar)
    }

    private static func habitRows(logs: [HabitLog], interval: DateInterval, calendar: Calendar) -> [Row] {
        let valid = logs.filter { interval.containsTimestamp($0.date) && $0.value.isFinite && $0.value >= 0 }
        return HabitLogResolution.resolve(valid, calendar: calendar)
            .sorted(by: HabitLogResolution.isEarlier)
            .compactMap { log in
                guard let habit = log.habitDefinition, !HabitLogResolution.isZeroTombstone(log) else { return nil }
                let total = HabitLogResolution.isDailyTotal(log)
                let notDone = HabitLogResolution.isExplicitlyNotDone(log)
                let time = total || notDone ? nil : log.completedAt.flatMap { interval.containsTimestamp($0) ? $0 : nil }
                let item = Habit(name: habit.name, action: HabitLogResolution.action(for: log),
                                 isDailyTotal: total, isExplicitlyNotDone: notDone, isAutomatic: log.isAutoCompleted,
                                 type: habit.habitType, value: log.value, unit: habit.goalUnit)
                return Row(id: "habit-" + log.id.uuidString, time: time, record: .habit(item))
            }
    }

    private static func nextPlan(
        from plan: WeeklyWorkoutPlan, templates: [UUID: WorkoutTemplate], day: Date, now: Date, calendar: Calendar
    ) -> Plan? {
        // Past-day previews explain that date's plan. Today's preview can surface the next date.
        let isPast = day < calendar.startOfDay(for: now)
        let candidates = plan.entries.compactMap { entry -> Plan? in
            guard !entry.isDeleted, !entry.isRestDay, !entry.isCompleted,
                  let date = WeeklyWorkoutPlan.date(forDayKey: entry.dayKey, timeZone: calendar.timeZone),
                  isPast ? calendar.isDate(day, inSameDayAs: date) : date >= day else { return nil }
            return Plan(entry: entry, date: date, template: entry.templateID.flatMap { templates[$0] },
                        linked: [], missingCompletion: false)
        }
        return candidates.min {
            if $0.date != $1.date { return $0.date < $1.date }
            if $0.entry.modifiedAt != $1.entry.modifiedAt { return $0.entry.modifiedAt < $1.entry.modifiedAt }
            return $0.entry.id.uuidString < $1.entry.id.uuidString
        }
    }
}

private extension DateInterval {
    func containsTimestamp(_ date: Date) -> Bool { date >= start && date < end }
}
