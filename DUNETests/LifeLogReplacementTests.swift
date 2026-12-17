import Foundation
import SwiftData
import Testing
@testable import DUNE

@Suite("Life log replacement")
@MainActor
struct LifeLogReplacementTests {
    private let calendar = Calendar.current

    private func day(_ offset: Int, from referenceDate: Date) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: referenceDate))!
    }

    private func habit(
        type: HabitType = .count,
        frequency: HabitFrequency = .daily,
        createdAt: Date
    ) -> HabitDefinition {
        let habit = HabitDefinition(
            name: "Practice",
            iconCategory: .health,
            habitType: type,
            goalValue: type == .check ? 1 : 5,
            goalUnit: nil,
            frequency: frequency
        )
        habit.createdAt = createdAt
        habit.recurringStartConfiguredAt = createdAt
        return habit
    }

    @Test("Failed quick record save restores the original total and retry writes once")
    func quickRecordRollbackAndRetry() throws {
        enum DiskFailure: Error { case unavailable }
        let now = Date()
        let priorDay = day(-1, from: now)
        let container = try ModelContainer(
            for: HabitDefinition.self, HabitLog.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        let habit = habit(createdAt: day(-7, from: now))
        let vm = LifeViewModel()
        context.insert(habit)
        let original = HabitLog(date: priorDay, value: 20)
        LifeHabitLogSync.insert(original, into: habit)
        context.insert(original)

        let failure = try #require(vm.prepareLogReplacement(
            for: habit, value: 30, date: priorDay, referenceDate: now, isPastEntry: true
        ))
        #expect(!LifeHabitLogSync.persist(failure, to: habit, in: context, save: { throw DiskFailure.unavailable }))
        vm.didFinishSaving()
        let previousLogs = try context.fetch(FetchDescriptor<HabitLog>())
        #expect(previousLogs.map(\.value) == [20])
        #expect(habit.logs?.map(\.value) == [20])

        let retry = try #require(vm.prepareLogReplacement(
            for: habit, value: 30, date: priorDay, referenceDate: now, isPastEntry: true
        ))
        #expect(LifeHabitLogSync.persist(retry, to: habit, in: context))
        vm.didFinishSaving()
        let reloaded = try ModelContext(container).fetch(FetchDescriptor<HabitLog>())
        #expect(reloaded.map(\.value) == [30])
        #expect(reloaded.map(\.date) == [priorDay])
    }

    @Test("Invalid total preserves existing logs and save state")
    func invalidTotalPreservesExistingLogs() {
        let now = Date()
        let yesterday = day(-1, from: now)
        let habit = habit(createdAt: day(-10, from: now))
        let existing = HabitLog(date: yesterday, value: 3)
        habit.logs = [existing]
        let vm = LifeViewModel()

        #expect(vm.prepareLogReplacement(for: habit, value: 1000, date: yesterday, referenceDate: now, isPastEntry: true) == nil)
        #expect(habit.logs?.count == 1)
        #expect(habit.logs?.first?.id == existing.id)
        #expect(!vm.isSaving)
        #expect(vm.validationError != nil)
    }

    @Test("NaN and infinity are rejected before any replacement")
    func nonfiniteValues() {
        let now = Date()
        let habit = habit(createdAt: day(-10, from: now))
        let vm = LifeViewModel()

        for value in [Double.nan, Double.infinity, -Double.infinity] {
            #expect(vm.prepareLogReplacement(for: habit, value: value, referenceDate: now) == nil)
            #expect(!vm.isSaving)
        }
    }

    @Test("Zero prepares deletion for check, count, and duration")
    func zeroClearsManualLogs() {
        let now = Date()
        let yesterday = day(-1, from: now)
        for type in HabitType.allCases {
            let habit = habit(type: type, createdAt: day(-10, from: now))
            let manual = HabitLog(date: yesterday, value: 1)
            habit.logs = [manual]
            let vm = LifeViewModel()

            let plan = vm.prepareLogReplacement(for: habit, value: 0, date: yesterday, referenceDate: now, isPastEntry: true)
            #expect(plan?.existingLogs.map(\.id) == [manual.id])
            #expect(plan?.newLog?.value == 0)
            #expect(plan?.newLog?.memo == HabitLogResolution.dailyTotalMemo)
            #expect(vm.isSaving)
            vm.didFinishSaving()
        }
    }

    @Test("Same day manual duplicates and scheduling actions are replaced, auto logs remain")
    func sameDayDuplicates() {
        let now = Date()
        let yesterday = day(-1, from: now)
        let habit = habit(type: .check, frequency: .interval(days: 7), createdAt: day(-20, from: now))
        let first = HabitLog(date: yesterday, value: 1)
        let second = HabitLog(date: yesterday, value: 0, memo: "[dune-life-cycle-skip]")
        let auto = HabitLog(date: yesterday, value: 1, isAutoCompleted: true)
        let otherDay = HabitLog(date: day(-2, from: now), value: 1)
        habit.logs = [first, second, auto, otherDay]
        let vm = LifeViewModel()

        let plan = vm.prepareLogReplacement(for: habit, value: 1, date: yesterday, referenceDate: now, isPastEntry: true)
        #expect(Set(plan?.existingLogs.map(\.id) ?? []) == Set([first.id, second.id]))
        #expect(plan?.newLog?.date == yesterday)
        #expect(plan?.newLog?.completedAt == now)
        #expect(habit.logs?.count == 4)
        vm.didFinishSaving()
    }

    @Test("Past entry rejects today, future, precreation, and preconfiguration dates")
    func dateBounds() {
        let now = Date()
        let habit = habit(type: .check, frequency: .interval(days: 7), createdAt: day(-10, from: now))
        habit.recurringStartConfiguredAt = day(-5, from: now)
        let vm = LifeViewModel()

        for date in [day(-11, from: now), day(-6, from: now), day(0, from: now), day(1, from: now)] {
            #expect(vm.prepareLogReplacement(for: habit, value: 1, date: date, referenceDate: now, isPastEntry: true) == nil)
            #expect(!vm.isSaving)
        }
        let plan = vm.prepareLogReplacement(for: habit, value: 1, date: day(-5, from: now), referenceDate: now, isPastEntry: true)
        #expect(plan?.newLog != nil)
        vm.didFinishSaving()
    }

    @Test("Archived and auto linked habits are not manually replaced")
    func ineligibleHabits() {
        let now = Date()
        let habit = habit(createdAt: day(-10, from: now))
        let vm = LifeViewModel()
        habit.isAutoLinked = true
        #expect(vm.prepareLogReplacement(for: habit, value: 1, referenceDate: now) == nil)
        habit.isAutoLinked = false
        habit.isArchived = true
        #expect(vm.prepareLogReplacement(for: habit, value: 1, referenceDate: now) == nil)
        #expect(!vm.isSaving)
    }

    @Test("Weekly and recurring logs remain untouched until caller applies the plan")
    func scheduleContracts() {
        let now = Date()
        let older = day(-8, from: now)
        let recent = day(-1, from: now)
        for frequency in [HabitFrequency.weekly(targetDays: 3), .interval(days: 7)] {
            let habit = habit(type: .check, frequency: frequency, createdAt: day(-20, from: now))
            let oldLog = HabitLog(date: older, value: 1)
            let latestLog = HabitLog(date: recent, value: 1)
            habit.logs = [oldLog, latestLog]
            let vm = LifeViewModel()
            let beforeCycle = vm.cycleSnapshot(for: habit, referenceDate: now)?.nextDueDate

            let plan = vm.prepareLogReplacement(for: habit, value: 0, date: older, referenceDate: now, isPastEntry: true)
            #expect(plan?.existingLogs.map(\.id) == [oldLog.id])
            #expect(plan?.newLog?.value == 0)
            #expect(habit.logs?.map(\.id) == [oldLog.id, latestLog.id])
            #expect(vm.cycleSnapshot(for: habit, referenceDate: now)?.nextDueDate == beforeCycle)
            vm.didFinishSaving()
        }
    }

    @Test("Preview keeps the newest completion as the recurring anchor")
    func previewKeepsNewestCompletion() {
        let now = Date()
        let habit = habit(type: .check, frequency: .interval(days: 7), createdAt: day(-30, from: now))
        let older = HabitLog(date: day(-15, from: now), value: 1)
        let latest = HabitLog(date: day(-2, from: now), value: 1)
        habit.logs = [older, latest]
        let vm = LifeViewModel()

        let preview = vm.previewPastRecordNextDueDate(
            for: habit,
            value: 1,
            date: day(-15, from: now),
            referenceDate: now
        )

        #expect(preview == day(5, from: now))
        #expect(habit.logs?.map(\.id) == [older.id, latest.id])
        #expect(!vm.isSaving)
    }

    @Test("Preview replays later skip and snooze events without changing logs")
    func previewReplaysLaterActions() {
        let now = Date()
        let habit = habit(type: .check, frequency: .interval(days: 2), createdAt: day(-30, from: now))
        let old = HabitLog(date: day(-10, from: now), value: 1)
        let skip = HabitLog(date: day(-5, from: now), value: 0, memo: "[dune-life-cycle-skip]")
        let snooze = HabitLog(date: day(-1, from: now), value: 0, memo: "[dune-life-cycle-snooze]")
        habit.logs = [old, skip, snooze]
        let vm = LifeViewModel()

        let preview = vm.previewPastRecordNextDueDate(
            for: habit,
            value: 1,
            date: day(-10, from: now),
            referenceDate: now
        )

        #expect(preview == day(-1, from: now))
        #expect(habit.logs?.map(\.id) == [old.id, skip.id, snooze.id])
        #expect(!vm.isSaving)
    }

    @Test("Preview of zero clears the selected completion only in its temporary log list")
    func previewClear() {
        let now = Date()
        let habit = habit(type: .check, frequency: .interval(days: 7), createdAt: day(-30, from: now))
        let old = HabitLog(date: day(-8, from: now), value: 1)
        habit.logs = [old]
        let vm = LifeViewModel()

        let preview = vm.previewPastRecordNextDueDate(
            for: habit,
            value: 0,
            date: day(-8, from: now),
            referenceDate: now
        )

        #expect(preview == day(-23, from: now))
        #expect(habit.logs?.map(\.id) == [old.id])
        #expect(!vm.isSaving)
    }

    @Test("Latest synced daily total wins instead of adding concurrent totals")
    func concurrentTotalsResolve() {
        let now = Date()
        let habit = habit(createdAt: day(-10, from: now))
        let date = day(-1, from: now)
        let earlier = HabitLog(date: date, value: 8, completedAt: now.addingTimeInterval(-60), memo: HabitLogResolution.dailyTotalMemo)
        let later = HabitLog(date: date, value: 5, completedAt: now, memo: HabitLogResolution.dailyTotalMemo)
        let oldIncrement = HabitLog(date: date, value: 3, completedAt: now.addingTimeInterval(-120))
        habit.logs = [earlier, later, oldIncrement]

        let resolved = HabitLogResolution.resolve(habit.logs ?? [], habitID: habit.id)
        #expect(resolved.map(\.id) == [later.id])
        #expect(resolved.reduce(0) { $0 + $1.value } == 5)
    }

    @Test("Equal completed timestamps use a stable UUID tie breaker")
    func sameTimestampTie() {
        let now = Date()
        let habit = habit(createdAt: day(-10, from: now))
        let date = day(-1, from: now)
        let first = HabitLog(date: date, value: 8, completedAt: now, memo: HabitLogResolution.dailyTotalMemo)
        let second = HabitLog(date: date, value: 5, completedAt: now, memo: HabitLogResolution.dailyTotalMemo)
        let expected = first.id.uuidString > second.id.uuidString ? first.id : second.id

        #expect(HabitLogResolution.resolve([first, second], habitID: habit.id).map(\.id) == [expected])
        #expect(HabitLogResolution.resolve([second, first], habitID: habit.id).map(\.id) == [expected])
    }

    @Test("Zero total tombstone suppresses older increments but keeps auto logs")
    func zeroTombstoneResolution() {
        let now = Date()
        let habit = habit(createdAt: day(-10, from: now))
        let date = day(-1, from: now)
        let old = HabitLog(date: date, value: 3, completedAt: now.addingTimeInterval(-60))
        let zero = HabitLog(date: date, value: 0, completedAt: now, memo: HabitLogResolution.dailyTotalMemo)
        let auto = HabitLog(date: date, value: 2, isAutoCompleted: true)

        let resolved = HabitLogResolution.resolve([old, zero, auto], habitID: habit.id)
        #expect(Set(resolved.map(\.id)) == Set([zero.id, auto.id]))
        #expect(!resolved.contains { $0.id == old.id })
    }

    @Test("Legacy manual increments remain additive without a marked total")
    func legacyIncrementsRemainAdditive() {
        let now = Date()
        let habit = habit(createdAt: day(-10, from: now))
        let date = day(-1, from: now)
        let first = HabitLog(date: date, value: 2)
        let second = HabitLog(date: date, value: 3)

        let resolved = HabitLogResolution.resolve([first, second], habitID: habit.id)
        #expect(resolved.count == 2)
        #expect(resolved.reduce(0) { $0 + $1.value } == 5)
    }

    @Test("Independent log query supplies missing relationship logs for replacement")
    func additionalLogsFillRelationshipGap() {
        let now = Date()
        let date = day(-1, from: now)
        let habit = habit(createdAt: day(-10, from: now))
        let queried = HabitLog(date: date, value: 3)
        let queryOwner = self.habit(createdAt: day(-10, from: now))
        queryOwner.id = habit.id
        queried.habitDefinition = queryOwner
        habit.logs = nil
        let vm = LifeViewModel()

        let plan = vm.prepareLogReplacement(
            for: habit,
            value: 8,
            date: date,
            referenceDate: now,
            isPastEntry: true,
            additionalLogs: [queried]
        )

        #expect(plan?.existingLogs.map(\.id) == [queried.id])
        #expect(plan?.newLog?.value == 8)
        vm.didFinishSaving()
    }

    @Test("A later explicit cycle action survives a same-day total")
    func laterCycleActionSurvives() {
        let now = Date()
        let date = day(-1, from: now)
        let habit = habit(type: .check, frequency: .interval(days: 7), createdAt: day(-20, from: now))
        let total = HabitLog(date: date, value: 1, completedAt: now.addingTimeInterval(-60), memo: HabitLogResolution.dailyTotalMemo)
        let skip = HabitLog(date: date, value: 0, completedAt: now, memo: "[dune-life-cycle-skip]")

        let resolved = HabitLogResolution.resolve([skip, total], habitID: habit.id)
        #expect(Set(resolved.map(\.id)) == Set([total.id, skip.id]))
    }

    @Test("A zero total does not start a first-completion cycle")
    func zeroDoesNotStartFirstCompletionCycle() {
        let now = Date()
        let habit = habit(type: .check, frequency: .interval(days: 7), createdAt: day(-20, from: now))
        habit.recurringStartPointRaw = HabitRecurringStartPoint.firstCompletion.rawValue
        let old = HabitLog(date: day(-8, from: now), value: 1, completedAt: now.addingTimeInterval(-60))
        let zero = HabitLog(date: day(-8, from: now), value: 0, completedAt: now, memo: HabitLogResolution.dailyTotalMemo)
        habit.logs = [old, zero]
        let vm = LifeViewModel()

        let snapshot = vm.cycleSnapshot(for: habit, referenceDate: now)
        #expect(snapshot?.startDate == nil)
        #expect(snapshot?.lastCompletedAt == nil)
        #expect(snapshot?.nextDueDate == nil)
        #expect(vm.historyEntries(for: habit).isEmpty)
    }

    @Test("Cycle replay orders same-day actions by completion time")
    func stableCycleOrdering() {
        let now = Date()
        let habit = habit(type: .check, frequency: .interval(days: 7), createdAt: day(-20, from: now))
        let date = day(-1, from: now)
        let complete = HabitLog(date: date, value: 1, completedAt: now.addingTimeInterval(-60))
        let skip = HabitLog(date: date, value: 0, completedAt: now, memo: "[dune-life-cycle-skip]")
        let vm = LifeViewModel()

        habit.logs = [complete, skip]
        let first = vm.cycleSnapshot(for: habit, referenceDate: now)
        habit.logs = [skip, complete]
        let second = vm.cycleSnapshot(for: habit, referenceDate: now)

        #expect(first?.lastAction == .skip)
        #expect(second?.lastAction == .skip)
        #expect(first?.nextDueDate == second?.nextDueDate)
    }
    @Test("Independent query logs drive progress, history, streak, and cycle consistently")
    func queryLogsDriveAllReadPaths() {
        let now = Date()
        let daily = habit(createdAt: day(-10, from: now))
        let todayLog = HabitLog(date: now, value: 5, completedAt: now, memo: HabitLogResolution.dailyTotalMemo)
        let queryOwner = habit(createdAt: day(-10, from: now))
        queryOwner.id = daily.id
        todayLog.habitDefinition = queryOwner
        daily.logs = nil
        let vm = LifeViewModel()
        vm.calculateProgresses(habits: [daily], todayExerciseExists: false, referenceDate: now, additionalLogs: [todayLog])
        #expect(vm.completedCount == 1)
        #expect(vm.habitProgresses.first?.todayValue == 5)
        #expect(vm.habitProgresses.first?.streak == 1)
        #expect(vm.historyEntries(for: daily, additionalLogs: [todayLog]).map(\.id) == [todayLog.id])

        let recurring = habit(type: .check, frequency: .interval(days: 7), createdAt: day(-30, from: now))
        let past = HabitLog(date: day(-1, from: now), value: 1, completedAt: now)
        let cycleOwner = habit(type: .check, frequency: .interval(days: 7), createdAt: day(-30, from: now))
        cycleOwner.id = recurring.id
        past.habitDefinition = cycleOwner
        recurring.logs = nil
        let cycle = vm.cycleSnapshot(for: recurring, referenceDate: now, additionalLogs: [past])
        #expect(cycle?.nextDueDate == day(6, from: now))
        #expect(cycle?.historyCount == 1)
    }

    @Test("Projected workout history responds to synced totals and goal edits")
    func workoutProjectionTracksLogAndGoalChanges() {
        let now = Date()
        let workoutDay = day(-1, from: now)
        let habit = habit(createdAt: day(-10, from: now))
        habit.isAutoLinked = true
        habit.autoLinkSourceRaw = "exercise"
        let prior = HabitLog(date: workoutDay, value: 1, completedAt: now.addingTimeInterval(-60), memo: HabitLogResolution.dailyTotalMemo)
        let latest = HabitLog(date: workoutDay, value: 2, completedAt: now, memo: HabitLogResolution.dailyTotalMemo)
        habit.logs = [prior, latest]
        let vm = LifeViewModel()
        vm.setWorkoutDates([workoutDay])

        let expectedInitial = [2.0, 3.0]
        #expect(vm.historyEntries(for: habit).map(\.value).sorted() == expectedInitial)
        vm.calculateProgresses(habits: [habit], todayExerciseExists: false, referenceDate: now)
        vm.setWorkoutDates([workoutDay])
        #expect(vm.historyEntries(for: habit).map(\.value).sorted() == expectedInitial)

        latest.value = 4
        #expect(vm.historyEntries(for: habit).map(\.value).sorted() == [1.0, 4.0])
        habit.goalValue = 7
        #expect(vm.historyEntries(for: habit).map(\.value).sorted() == [3.0, 4.0])
    }

    @Test("Workout corrections update projected history and the recurring anchor")
    func workoutProjectionTracksCorrections() {
        let now = Date()
        let workoutDay = day(-2, from: now)
        let habit = habit(type: .check, frequency: .interval(days: 7), createdAt: day(-10, from: now))
        habit.isAutoLinked = true
        habit.autoLinkSourceRaw = "exercise"
        habit.recurringStartPointRaw = HabitRecurringStartPoint.firstCompletion.rawValue
        let vm = LifeViewModel()
        vm.setWorkoutDates([workoutDay])

        #expect(vm.cycleSnapshot(for: habit, referenceDate: now)?.nextDueDate == day(5, from: now))
        let initialID = vm.historyEntries(for: habit).first?.id
        let correctedTime = workoutDay.addingTimeInterval(3_600)
        vm.setWorkoutDates([correctedTime])
        #expect(vm.historyEntries(for: habit).first?.completedAt == correctedTime)
        #expect(vm.historyEntries(for: habit).first?.id == initialID)

        habit.createdAt = day(-1, from: now)
        #expect(vm.historyEntries(for: habit).isEmpty)
        habit.createdAt = day(-10, from: now)
        vm.setWorkoutDates([])
        #expect(vm.historyEntries(for: habit).isEmpty)
        #expect(vm.cycleSnapshot(for: habit, referenceDate: now)?.nextDueDate == nil)
    }

    @Test("An explicit negative check is visible without completing a day or streak")
    func explicitNotDoneHistoryAndProgress() throws {
        let now = Date()
        let habit = habit(type: .check, createdAt: day(-10, from: now))
        let previous = HabitLog(date: now, value: 1, completedAt: now.addingTimeInterval(-60))
        habit.logs = [previous]
        let vm = LifeViewModel()
        let plan = try #require(vm.prepareLogReplacement(
            for: habit, value: 0, date: now, referenceDate: now, explicitNotDone: true
        ))
        let negative = try #require(plan.newLog)
        #expect(plan.existingLogs.map(\.id) == [previous.id])
        #expect(HabitLogResolution.isExplicitlyNotDone(negative))
        #expect(!HabitLogResolution.isZeroTombstone(negative))
        habit.logs = [previous, negative]
        vm.didFinishSaving()
        vm.calculateProgresses(habits: [habit], todayExerciseExists: false, referenceDate: now)

        let history = vm.historyEntries(for: habit)
        #expect(history.count == 1)
        #expect(history.first?.isExplicitlyNotDone == true)
        #expect(history.first?.isAutoCompleted == false)
        #expect(vm.habitProgresses.first?.todayValue == 0)
        #expect(vm.habitProgresses.first?.streak == 0)
        #expect(vm.habitProgresses.first?.historyCount == 1)
        #expect(vm.completedCount == 0)
    }

    @Test("Negative checks compete with totals and clearing markers by timestamp")
    func negativeReplacementConvergence() {
        let now = Date()
        let date = day(-1, from: now)
        let habit = habit(type: .check, createdAt: day(-10, from: now))
        let completed = HabitLog(date: date, value: 1, completedAt: now.addingTimeInterval(-60), memo: HabitLogResolution.dailyTotalMemo)
        let negative = HabitLog(date: date, value: 0, completedAt: now, memo: HabitLogResolution.notDoneMemo)
        let cleared = HabitLog(date: date, value: 0, completedAt: now.addingTimeInterval(60), memo: HabitLogResolution.dailyTotalMemo)
        let vm = LifeViewModel()

        for logs in [[completed, negative], [negative, completed]] {
            #expect(HabitLogResolution.resolve(logs, habitID: habit.id).map(\.id) == [negative.id])
        }
        habit.logs = [negative, cleared, completed]
        #expect(vm.historyEntries(for: habit).isEmpty)
        completed.completedAt = now.addingTimeInterval(120)
        #expect(vm.historyEntries(for: habit).map(\.id) == [completed.id])
        #expect(vm.historyEntries(for: habit).first?.isExplicitlyNotDone == false)
    }

    @Test("Negative checks preserve auto logs and newer scheduling actions")
    func negativePreservesAutoAndLaterCycleActions() {
        let now = Date()
        let date = day(-1, from: now)
        let habit = habit(type: .check, frequency: .interval(days: 7), createdAt: day(-10, from: now))
        let negative = HabitLog(date: date, value: 0, completedAt: now, memo: HabitLogResolution.notDoneMemo)
        let auto = HabitLog(date: date, value: 1, isAutoCompleted: true)
        let skip = HabitLog(date: date, value: 0, completedAt: now.addingTimeInterval(60), memo: "[dune-life-cycle-skip]")
        let oldSkip = HabitLog(date: date, value: 0, completedAt: now.addingTimeInterval(-60), memo: "[dune-life-cycle-skip]")

        let resolved = HabitLogResolution.resolve([oldSkip, negative, auto, skip], habitID: habit.id)
        #expect(Set(resolved.map(\.id)) == Set([negative.id, auto.id, skip.id]))
        habit.logs = resolved
        let vm = LifeViewModel()
        #expect(vm.cycleSnapshot(for: habit, referenceDate: now)?.lastAction == .skip)
        #expect(vm.historyEntries(for: habit).first { $0.id == auto.id }?.isAutoCompleted == true)
    }

    @Test("A negative check never starts or advances a recurring cycle")
    func negativeDoesNotAdvanceCycle() {
        let now = Date()
        let habit = habit(type: .check, frequency: .interval(days: 7), createdAt: day(-20, from: now))
        habit.recurringStartPointRaw = HabitRecurringStartPoint.firstCompletion.rawValue
        let negative = HabitLog(date: day(-1, from: now), value: 0, memo: HabitLogResolution.notDoneMemo)
        habit.logs = [negative]
        let vm = LifeViewModel()
        #expect(vm.cycleSnapshot(for: habit, referenceDate: now)?.nextDueDate == nil)
        #expect(vm.cycleSnapshot(for: habit, referenceDate: now)?.lastCompletedAt == nil)
        #expect(vm.cycleSnapshot(for: habit, referenceDate: now)?.historyCount == 1)

        let completed = HabitLog(date: day(-10, from: now), value: 1)
        habit.logs = [completed, negative]
        #expect(vm.cycleSnapshot(for: habit, referenceDate: now)?.nextDueDate == day(-3, from: now))
        #expect(vm.cycleSnapshot(for: habit, referenceDate: now)?.lastCompletedAt == day(-10, from: now))
    }

    @Test("Only a zero-valued check may be saved as explicitly not done")
    func negativeInputValidation() {
        let now = Date()
        for (type, value) in [(HabitType.check, 1.0), (.count, 0.0), (.duration, 0.0)] {
            let habit = habit(type: type, createdAt: day(-10, from: now))
            let vm = LifeViewModel()
            #expect(vm.prepareLogReplacement(for: habit, value: value, referenceDate: now, explicitNotDone: true) == nil)
            #expect(vm.validationError != nil)
            #expect(!vm.isSaving)
        }
    }

    @Test("Milliliter goals and totals accept realistic volume across input paths", arguments: [1250.0, 2000.0, 10_000.0])
    func milliliterGoalAndTotal(value: Double) throws {
        let now = Date()
        let vm = LifeViewModel()
        vm.name = "Water"
        vm.selectedType = .count
        vm.goalUnit = " mL "
        vm.goalValue = String(value)
        let habit = try #require(vm.createValidatedHabit())
        #expect(habit.goalValue == value)
        habit.createdAt = day(-10, from: now)
        vm.didFinishSaving()
        #expect(vm.createValidatedLog(for: habit, value: value)?.value == value)
        vm.didFinishSaving()
        #expect(vm.prepareLogReplacement(for: habit, value: value, referenceDate: now)?.newLog?.value == value)
        vm.didFinishSaving()
        habit.frequencyTypeRaw = "interval"
        habit.weeklyTargetDays = 7
        habit.recurringStartConfiguredAt = habit.createdAt
        #expect(vm.previewPastRecordNextDueDate(for: habit, value: value, date: day(-1, from: now), referenceDate: now) != nil)
    }

    @Test("Volume extension preserves ordinary count and duration limits")
    func quantityBoundsRemainLimited() {
        let now = Date()
        for (type, unit, value) in [
            (HabitType.count, "mL", 10_001.0), (.count, "glasses", 1250.0),
            (.duration, "mL", 1441.0), (.count, "mL", -1.0)
        ] {
            let habit = habit(type: type, createdAt: day(-10, from: now))
            habit.goalUnit = unit
            let vm = LifeViewModel()
            #expect(vm.prepareLogReplacement(for: habit, value: value, referenceDate: now) == nil)
            #expect(vm.createValidatedLog(for: habit, value: value) == nil)
            vm.name = "Practice"
            vm.selectedType = type
            vm.goalUnit = unit
            vm.goalValue = String(value)
            #expect(vm.createValidatedHabit() == nil)
            #expect(!vm.isSaving)
        }
    }

    @Test("Journal workouts retain origin and time while collapsing linked Health copies")
    func journalWorkoutSourcesAndDeduplication() throws {
        let now = day(0, from: Date()).addingTimeInterval(12 * 3600)
        let local = ExerciseRecord(date: now.addingTimeInterval(-3600), exerciseType: "My routine", duration: 900)
        let imported = ExerciseRecord(date: now.addingTimeInterval(-1800), exerciseType: "Running", duration: 100,
                                      isFromHealthKit: true, healthKitWorkoutID: "LINKED")
        let linked = WorkoutSummary(id: "linked", type: "Running", activityType: .running,
                                    duration: 1200, calories: nil, distance: nil, date: imported.date)
        let healthOnly = WorkoutSummary(id: "health", type: "Cycling", activityType: .cycling,
                                        duration: 600, calories: nil, distance: nil, date: now.addingTimeInterval(-600))
        let vm = LifeViewModel()
        vm.calculateAutoExerciseProgresses(exerciseRecords: [local, imported],
                                          healthKitWorkouts: [linked, healthOnly, healthOnly], referenceDate: now)
        let rows = try #require(vm.journalWorkoutsByDay[day(0, from: now)])
        #expect(rows.map(\.id) == [healthOnly.id, imported.id.uuidString, local.id.uuidString])
        #expect(rows.map(\.fromHealth) == [true, true, false])
        #expect(rows.map(\.duration) == [600, 1200, 900])
        #expect(rows.last?.title == "My routine")
        #expect(rows.first?.title == WorkoutActivityType.cycling.displayName)
    }

    @Test("Journal workout refresh removes old days and rejects future or invalid samples")
    func journalWorkoutRefreshAndEligibility() {
        let now = day(0, from: Date()).addingTimeInterval(12 * 3600)
        let previous = ExerciseRecord(date: day(-1, from: now), exerciseType: "Routine", duration: 600)
        let future = ExerciseRecord(date: now.addingTimeInterval(3600), exerciseType: "Routine", duration: 600)
        let invalid = ExerciseRecord(date: now, exerciseType: "Routine", duration: .nan)
        let empty = ExerciseRecord(date: now, exerciseType: "Empty", duration: 0)
        let health = WorkoutSummary(id: "future", type: "Running", activityType: .running,
                                    duration: 600, calories: nil, distance: nil, date: future.date)
        let vm = LifeViewModel()
        vm.calculateAutoExerciseProgresses(exerciseRecords: [previous, future, invalid, empty],
                                          healthKitWorkouts: [health], referenceDate: now)
        #expect(vm.journalWorkoutsByDay.count == 1)
        #expect(vm.journalWorkoutsByDay[day(-1, from: now)]?.map(\.id) == [previous.id.uuidString])
        vm.calculateAutoExerciseProgresses(exerciseRecords: [], referenceDate: now)
        #expect(vm.journalWorkoutsByDay.isEmpty)
    }
}
