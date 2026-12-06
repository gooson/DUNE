import Foundation
import Testing
@testable import DUNE

@MainActor
@Suite("Today timeline")
struct TodayTimelineTests {
    private let calendar: Calendar = {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return value
    }()

    private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private func snapshot(
        day: Int = 5, now: Int = 5, sleep: [TodayTimeline.Sleep] = [], sleepTotal: Double? = nil,
        records: [ExerciseRecord] = [], workouts: [WorkoutSummary] = [], plan: WeeklyWorkoutPlan = .init(),
        habits: [HabitLog] = [], tombstones: Set<String> = []
    ) -> TodayTimeline {
        TodayTimeline(interval: calendar.dateInterval(of: .day, for: date(day))!,
                      calendar: calendar, now: date(now, 22), sleep: sleep, sleepTotal: sleepTotal, records: records,
                      workouts: workouts, plan: plan, templates: [], habitLogs: habits, tombstones: tombstones)
    }

    private func habit(_ name: String, value: Double, time: Date?, memo: String? = nil) -> HabitLog {
        let definition = HabitDefinition(name: name, iconCategory: .health, habitType: .count,
                                         goalValue: 2_000, goalUnit: "mL", frequency: .daily)
        let log = HabitLog(date: date(5), value: value, completedAt: time, memo: memo)
        log.date = date(5)
        log.completedAt = time
        log.habitDefinition = definition
        return log
    }

    private func planEntry(day: Int = 5, routine: WorkoutMenuRoutine = .walk15) -> WeeklyWorkoutPlan.Entry {
        .init(dayKey: WeeklyWorkoutPlan.dayKey(date(day), calendar: calendar), routine: routine)
    }

    @Test("An overnight sleep is timed by its end and belongs only to the day it ends")
    func overnightSleep() throws {
        let start = date(4, 23, 38)
        let finish = date(5, 6, 47)
        let stage = SleepStage(stage: .core, duration: finish.timeIntervalSince(start), startDate: start, endDate: finish)
        let sleep = TodayTimeline.Sleep.sessions(stages: [stage], on: date(5), calendar: calendar)
        #expect(TodayTimeline.Sleep.sessions(stages: [stage], on: date(4), calendar: calendar).isEmpty)
        let session = try #require(sleep.first)
        #expect(session.start == start)
        #expect(session.end == finish)
        #expect(snapshot(sleep: sleep).timed.first?.time == finish)
        #expect(snapshot(day: 4, sleep: sleep).timed.isEmpty)
    }

    @Test("Separate naps keep their own dates and times")
    func separatesSleepSessions() {
        func stage(_ start: Date, _ end: Date) -> SleepStage {
            SleepStage(stage: .core, duration: end.timeIntervalSince(start), startDate: start, endDate: end)
        }
        let overnight = stage(date(4, 23), date(5, 7))
        let yesterdayNap = stage(date(4, 14), date(4, 14, 40))
        let morningNap = stage(date(5, 10, 30), date(5, 11))
        let sessions = TodayTimeline.Sleep.sessions(stages: [morningNap, yesterdayNap, overnight],
                                                   on: date(5), calendar: calendar)
        #expect(sessions.map(\.start) == [date(4, 23), date(5, 10, 30)])
        #expect(sessions.map(\.minutes) == [480, 30])
        let timed = snapshot(sleep: sessions).timed
        #expect(timed.compactMap(\.time) == [date(5, 7), date(5, 11)])
        #expect(Set(timed.map(\.id)).count == 2)
    }

    @Test("A mirrored sleep total with no measured interval stays untimed")
    func showsMirroredTotalWithoutATimestamp() {
        let timeline = snapshot(sleepTotal: 425)
        #expect(timeline.timed.isEmpty)
        #expect(timeline.untimed.map(\.id) == ["sleep-total"])
        #expect(timeline.untimed.first?.time == nil)
        #expect(snapshot(sleepTotal: .infinity).untimed.isEmpty)
    }

    @Test("Workouts and habits are ordered by recorded time and midnight belongs to the next day")
    func sortAndPreview() {
        let workout = ExerciseRecord(date: date(5, 13, 12), exerciseType: "walking", duration: 1_260)
        let midnight = ExerciseRecord(date: date(6), exerciseType: "walking", duration: 300)
        let early = habit("Morning", value: 300, time: date(5, 7))
        let late = habit("Evening", value: 300, time: date(5, 22, 10))
        let day = snapshot(records: [midnight, workout], habits: [late, early])
        #expect(day.timed.compactMap(\.time) == [date(5, 7), date(5, 13, 12), date(5, 22, 10)])
        #expect(day.recent.compactMap(\.time) == [date(5, 13, 12), date(5, 22, 10)])
    }

    @Test("Daily totals, timestamp-less history, and historical edits do not use a clock time")
    func untimedHabits() {
        let older = habit("Water", value: 500, time: date(5, 10), memo: HabitLogResolution.dailyTotalMemo)
        let latest = habit("Water", value: 1_250, time: date(6, 18), memo: HabitLogResolution.dailyTotalMemo)
        older.habitDefinition = latest.habitDefinition
        let noTime = habit("Read", value: 1, time: nil)
        let replacedByZero = habit("Water", value: 0, time: date(6, 19), memo: HabitLogResolution.dailyTotalMemo)
        replacedByZero.habitDefinition = latest.habitDefinition
        let day = snapshot(habits: [older, latest, noTime])
        #expect(day.timed.isEmpty)
        #expect(Set(day.untimed.map(\.id)) == ["habit-" + latest.id.uuidString, "habit-" + noTime.id.uuidString])
        #expect(snapshot(habits: [latest, replacedByZero]).untimed.isEmpty)
    }

    @Test("An invalid replacement total does not hide a valid stored total")
    func keepsValidHabitTotal() {
        let earlier = habit("Water", value: 1_250, time: date(5, 10), memo: HabitLogResolution.dailyTotalMemo)
        let corrupt = habit("Water", value: .infinity, time: date(5, 11), memo: HabitLogResolution.dailyTotalMemo)
        corrupt.habitDefinition = earlier.habitDefinition
        #expect(snapshot(habits: [earlier, corrupt]).untimed.map(\.id) == ["habit-" + earlier.id.uuidString])
    }

    @Test("A nonfinite local session does not hide a usable Health workout")
    func omitsInvalidWorkout() {
        let record = ExerciseRecord(date: date(5, 13, 12), exerciseType: "walking", duration: 1_260)
        record.duration = .infinity
        let health = WorkoutSummary(id: "health-valid", type: "Walking", activityType: .walking, duration: 1_260,
                                    calories: nil, distance: nil, date: date(5, 13, 12), isFromThisApp: true)
        #expect(snapshot(records: [record], workouts: [health]).timed.map(\.id) == ["workout-health-health-valid"])
    }

    @Test("A plan completion and linked local and Health workout produce one visible event")
    func exactWorkoutLinks() throws {
        let record = ExerciseRecord(date: date(5, 13, 12), exerciseType: "walking", duration: 1_260,
                                    healthKitWorkoutID: "health-one")
        let health = WorkoutSummary(id: "health-one", type: "Walking", activityType: .walking, duration: 1_260,
                                    calories: nil, distance: nil, date: date(5, 13, 12))
        var entry = planEntry()
        entry.completedRecordIDs = [record.id, record.id]
        var plan = WeeklyWorkoutPlan()
        plan.put(entry)
        let timeline = snapshot(records: [record], workouts: [health, health], plan: plan)
        #expect(timeline.timed.map(\.id) == ["workout-health-health-one"])
        #expect(timeline.untimed.isEmpty)
        let row = try #require(timeline.timed.first)
        if case .workout(_, let linked) = row.record { #expect(linked) } else { Issue.record("Expected workout") }
    }

    @Test("Unresolved and cross-date completions remain visible on their planned dates")
    func crossDateAndMissing() throws {
        let workout = ExerciseRecord(date: date(4, 21), exerciseType: "walking", duration: 1_260)
        let missing = UUID()
        var entry = planEntry()
        entry.completedRecordIDs = [workout.id, missing]
        var plan = WeeklyWorkoutPlan()
        plan.put(entry)
        let timeline = snapshot(records: [workout], plan: plan)
        #expect(timeline.timed.isEmpty)
        let row = try #require(timeline.untimed.first)
        if case .plan(let item) = row.record {
            #expect(item.missingCompletion)
            #expect(item.linked.map(\.date) == [date(4, 21)])
        } else { Issue.record("Expected plan") }
    }

    @Test("The preview uses the next date with a plan and excludes deleted and completed entries")
    func nextPlanUsesStoredDate() {
        let tomorrow = planEntry(day: 6)
        var completed = planEntry()
        completed.completedRecordIDs = [UUID()]
        var deleted = planEntry()
        deleted.isDeleted = true
        var plan = WeeklyWorkoutPlan()
        [tomorrow, completed, deleted].forEach { plan.put($0) }
        #expect(snapshot(plan: plan).nextPlan?.entry.id == tomorrow.id)
        #expect(snapshot(now: 6, plan: plan).nextPlan == nil)
        #expect(snapshot(plan: plan).untimed.allSatisfy { $0.time == nil })
    }
}
