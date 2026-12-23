import Foundation
import Observation
import UserNotifications

@Observable
@MainActor
final class LifeViewModel {
    struct HabitLogReplacement {
        let existingLogs: [HabitLog]
        let newLog: HabitLog?
    }

    private let maxNameLength = 50
    private let maxGoalValue: Double = 1440 // 24 hours in minutes
    private let maxIntervalDays = 365
    // Reminder offsets are now computed per-habit via reminderOffsets(for:)

    private let skipMemoMarker = "[dune-life-cycle-skip]"
    private let snoozeMemoMarker = "[dune-life-cycle-snooze]"

    // MARK: - Sheet State

    var isShowingAddSheet = false
    var isShowingEditSheet = false
    var editingHabit: HabitDefinition?

    // MARK: - Form Fields

    var name: String = "" { didSet { validationError = nil } }
    var selectedIconCategory: HabitIconCategory = .health
    var selectedType: HabitType = .check
    var goalValue: String = "1"
    var goalUnit: String = ""
    var frequencyType: String = "daily"
    var weeklyTargetDays: Int = 3
    var intervalDays: Int = 7
    var intervalStartPoint: HabitRecurringStartPoint = .createdAt
    var intervalCustomStartDate: Date = Calendar.current.startOfDay(for: Date())
    var isAutoLinked: Bool = false
    var reminderHour: Int = 9
    var reminderMinute: Int = 0
    var selectedTimeOfDay: HabitTimeOfDay = .anytime
    var validationError: String?
    var isSaving = false

    // MARK: - Log Input

    var logInputValue: String = ""

    // MARK: - Progress State

    private(set) var habitProgresses: [HabitProgress] = []
    private(set) var todayHabitProgresses: [HabitProgress] = []
    private(set) var weeklyHabitProgresses: [HabitProgress] = []
    private(set) var upcomingHabitProgresses: [HabitProgress] = []
    private(set) var completedCount: Int = 0
    private(set) var totalActiveCount: Int = 0
    private(set) var autoExerciseProgresses: [LifeAutoAchievementProgress] =
        LifeAutoAchievementService.calculateProgresses(from: [])

    private(set) var autoLinkedProgresses: [HabitProgress] = []
    private(set) var journalWorkoutsByDay: [Date: [LifeJournalWorkout]] = [:]

    /// Context-aware narrative for the Life hero card.
    var heroNarrative: String {
        if totalActiveCount == 0 {
            if !weeklyHabitProgresses.isEmpty || !upcomingHabitProgresses.isEmpty {
                return String(localized: "No habits due today")
            }
            return String(localized: "Add habits to start tracking your daily routine")
        }
        if completedCount == 0 {
            return String(localized: "\(totalActiveCount) habits waiting — start your day!")
        }
        if completedCount >= totalActiveCount {
            return String(localized: "All done! Great consistency today")
        }
        return String(localized: "\(completedCount) of \(totalActiveCount) habits done — keep going!")
    }

    struct HabitCycleSnapshot: Sendable {
        let nextDueDate: Date?
        let startDate: Date?
        let startPoint: HabitRecurringStartPoint
        let isScheduled: Bool
        let canComplete: Bool
        let isDue: Bool
        let isOverdue: Bool
        let lastAction: HabitCycleAction?
        let lastCompletedAt: Date?
        let historyCount: Int
    }

    struct HabitHistoryEntry: Identifiable, Sendable {
        let id: UUID
        let action: HabitCycleAction
        let date: Date
        let value: Double
        let goalValue: Double
        let goalUnit: String?
        let habitType: HabitType
        let completedAt: Date?
        let isExplicitlyNotDone: Bool
        let isAutoCompleted: Bool
    }

    /// Volume goals need room for milliliters; other count units keep their existing bound.
    static func maximumCountValue(for unit: String?) -> Double {
        unit?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "ml" ? 10_000 : 999
    }

    // MARK: - Habit CRUD

    func createValidatedHabit() -> HabitDefinition? {
        guard !isSaving else { return nil }
        guard let validated = validateHabitInputs() else { return nil }
        isSaving = true

        return HabitDefinition(
            name: validated.name,
            iconCategory: validated.iconCategory,
            habitType: validated.habitType,
            goalValue: validated.goalValue,
            goalUnit: validated.goalUnit,
            frequency: validated.frequency,
            recurringStartPoint: validated.recurringStartPoint,
            recurringCustomStartDate: validated.recurringCustomStartDate,
            recurringStartConfiguredAt: validated.recurringStartConfiguredAt,
            isAutoLinked: validated.isAutoLinked,
            autoLinkSource: validated.isAutoLinked ? "exercise" : nil,
            reminderHour: reminderHour,
            reminderMinute: reminderMinute,
            timeOfDay: selectedTimeOfDay
        )
    }

    func applyUpdate(to habit: HabitDefinition) -> Bool {
        guard !isSaving else { return false }
        guard let validated = validateHabitInputs() else { return false }
        isSaving = true

        habit.name = validated.name
        habit.iconCategoryRaw = validated.iconCategory.rawValue
        habit.habitTypeRaw = validated.habitType.rawValue
        habit.goalValue = validated.goalValue
        habit.goalUnit = validated.goalUnit
        habit.isAutoLinked = validated.isAutoLinked
        habit.autoLinkSourceRaw = validated.isAutoLinked ? "exercise" : nil
        habit.reminderHour = reminderHour
        habit.reminderMinute = reminderMinute
        habit.timeOfDayRaw = selectedTimeOfDay.rawValue

        let calendar = Calendar.current
        let previousStartPoint = habit.recurringStartPoint
        let previousCustomDate = habit.recurringCustomStartDate.map { calendar.startOfDay(for: $0) }
        let nextCustomDate = validated.recurringCustomStartDate.map { calendar.startOfDay(for: $0) }
        let wasInterval = habit.frequency.intervalDays != nil
        let recurringStartPointChanged = previousStartPoint != validated.recurringStartPoint
            || previousCustomDate != nextCustomDate

        switch validated.frequency {
        case .daily:
            habit.frequencyTypeRaw = "daily"
            habit.weeklyTargetDays = 7
        case .weekly(let days):
            habit.frequencyTypeRaw = "weekly"
            habit.weeklyTargetDays = days
        case .interval(let days):
            habit.frequencyTypeRaw = "interval"
            habit.weeklyTargetDays = days
            habit.recurringStartPointRaw = validated.recurringStartPoint.rawValue
            habit.recurringCustomStartDate = nextCustomDate
            if !wasInterval || recurringStartPointChanged {
                habit.recurringStartConfiguredAt = validated.recurringStartConfiguredAt
            }
        }

        // Caller (View) must call didFinishSaving() after SwiftData auto-save (Correction #43)
        return true
    }

    /// Call from View after `modelContext.insert(record)` completes.
    func didFinishSaving() {
        isSaving = false
    }

    // MARK: - Log CRUD

    /// Prepares a daily total replacement. The View applies both parts to its ModelContext.
    func prepareLogReplacement(
        for habit: HabitDefinition,
        value: Double,
        date: Date = Date(),
        referenceDate: Date = Date(),
        isPastEntry: Bool = false,
        additionalLogs: [HabitLog] = [],
        explicitNotDone: Bool = false
    ) -> HabitLogReplacement? {
        guard !isSaving else { return nil }
        validationError = nil

        guard !habit.isArchived, !habit.isAutoLinked else {
            validationError = String(localized: "This habit cannot be recorded manually")
            return nil
        }

        let calendar = Calendar.current
        let selectedDay = calendar.startOfDay(for: date)
        let today = calendar.startOfDay(for: referenceDate)
        let createdDay = calendar.startOfDay(for: habit.createdAt)
        let configuredDay = habit.frequency.intervalDays == nil
            ? createdDay
            : calendar.startOfDay(for: habit.recurringStartConfiguredAt ?? habit.createdAt)
        guard selectedDay >= max(createdDay, configuredDay) else {
            validationError = String(localized: "Date is before this habit started")
            return nil
        }
        guard selectedDay <= today, !isPastEntry || selectedDay < today else {
            validationError = String(localized: "Choose a date before today")
            return nil
        }

        guard value.isFinite else {
            validationError = String(localized: "Enter a valid total")
            return nil
        }
        guard !explicitNotDone || (habit.habitType == .check && value == 0) else {
            validationError = String(localized: "Enter a valid total")
            return nil
        }
        switch habit.habitType {
        case .check:
            guard value == 0 || value == 1 else {
                validationError = String(localized: "Completion must be 0 or 1")
                return nil
            }
        case .duration:
            guard value >= 0, value <= maxGoalValue else {
                validationError = String(localized: "Duration must be between 0 and \(Int(maxGoalValue)) minutes")
                return nil
            }
        case .count:
            let maxCountGoal = Self.maximumCountValue(for: habit.goalUnit)
            guard value >= 0, value <= maxCountGoal else {
                validationError = String(localized: "Count must be between 0 and \(Int(maxCountGoal))")
                return nil
            }
        }

        // Include same-day cycle actions so the cycle engine replays remaining events.
        let existingLogs = rawLogs(for: habit, additionalLogs: additionalLogs).filter {
            !$0.isAutoCompleted && calendar.isDate($0.date, inSameDayAs: selectedDay)
        }
        let newLog = HabitLog(
            date: selectedDay,
            value: value,
            completedAt: referenceDate,
            memo: explicitNotDone ? HabitLogResolution.notDoneMemo : HabitLogResolution.dailyTotalMemo
        )
        isSaving = true
        return HabitLogReplacement(existingLogs: existingLogs, newLog: newLog)
    }

    /// Evaluates a past total against a temporary log list without changing persistence or save state.
    func previewPastRecordNextDueDate(
        for habit: HabitDefinition,
        value: Double,
        date: Date,
        referenceDate: Date = Date(),
        additionalLogs: [HabitLog] = []
    ) -> Date? {
        guard habit.frequency.intervalDays != nil,
              !habit.isArchived,
              !habit.isAutoLinked,
              value.isFinite else { return nil }

        let calendar = Calendar.current
        let selectedDay = calendar.startOfDay(for: date)
        let today = calendar.startOfDay(for: referenceDate)
        let createdDay = calendar.startOfDay(for: habit.createdAt)
        let configuredDay = calendar.startOfDay(for: habit.recurringStartConfiguredAt ?? habit.createdAt)
        guard selectedDay >= max(createdDay, configuredDay), selectedDay < today else { return nil }

        switch habit.habitType {
        case .check:
            guard value == 0 || value == 1 else { return nil }
        case .duration:
            guard value >= 0, value <= maxGoalValue else { return nil }
        case .count:
            let maxCountGoal = Self.maximumCountValue(for: habit.goalUnit)
            guard value >= 0, value <= maxCountGoal else { return nil }
        }

        var simulatedLogs = rawLogs(for: habit, additionalLogs: additionalLogs).filter {
            $0.isAutoCompleted || !calendar.isDate($0.date, inSameDayAs: selectedDay)
        }
        simulatedLogs.append(HabitLog(
            date: selectedDay,
            value: value,
            completedAt: referenceDate,
            memo: HabitLogResolution.dailyTotalMemo
        ))
        return makeCycleSnapshot(
            for: habit,
            referenceDate: referenceDate,
            calendar: calendar,
            logsOverride: simulatedLogs
        )?.nextDueDate
    }

    // Project one completion per workout day. Reading the source keeps history in sync
    // with Health corrections without writing duplicate, device-specific CloudKit logs.
    private struct WorkoutDay: Equatable {
        let id: UUID
        let time: Date
    }

    private struct WorkoutLogProjection {
        let firstDay: Date
        let timeZone: TimeZone
        let goalValue: Double
        let loggedTotals: [Date: Double]
        let logs: [HabitLog]
    }

    private var workoutDays: [Date: WorkoutDay] = [:]
    @ObservationIgnored private var workoutLogProjections: [UUID: WorkoutLogProjection] = [:]

    func hasWorkout(on date: Date) -> Bool {
        workoutDays[Calendar.current.startOfDay(for: date)] != nil
    }

    func setWorkoutDates(_ dates: [Date]) {
        let calendar = Calendar.current
        var days: [Date: WorkoutDay] = [:]
        for date in dates {
            let day = calendar.startOfDay(for: date)
            if let existing = days[day], existing.time >= date { continue }
            days[day] = WorkoutDay(id: days[day]?.id ?? workoutDays[day]?.id ?? UUID(), time: date)
        }
        guard days != workoutDays else { return }
        workoutDays = days
        workoutLogProjections.removeAll()
    }

    private func rawLogs(for habit: HabitDefinition, additionalLogs: [HabitLog]) -> [HabitLog] {
        var seen = Set<UUID>()
        var result: [HabitLog] = []
        for log in habit.logs ?? [] {
            if seen.insert(log.id).inserted { result.append(log) }
        }
        for log in additionalLogs where log.habitDefinition?.id == habit.id {
            if seen.insert(log.id).inserted { result.append(log) }
        }
        if habit.isAutoLinked, habit.autoLinkSourceRaw == "exercise", !workoutDays.isEmpty {
            result.append(contentsOf: projectedWorkoutLogs(for: habit, recordedLogs: result))
        }
        return result
    }

    private func projectedWorkoutLogs(for habit: HabitDefinition, recordedLogs: [HabitLog]) -> [HabitLog] {
        let calendar = Calendar.current
        let firstDay = calendar.startOfDay(for: habit.createdAt)
        let goalValue = habit.goalValue
        var loggedTotals: [Date: Double] = [:]
        for log in HabitLogResolution.resolve(recordedLogs, habitID: habit.id) where log.value != 0 {
            let day = calendar.startOfDay(for: log.date)
            guard day >= firstDay, workoutDays[day] != nil else { continue }
            loggedTotals[day, default: 0] += log.value
        }
        if let cached = workoutLogProjections[habit.id],
           cached.firstDay == firstDay, cached.timeZone == calendar.timeZone,
           cached.goalValue == goalValue, cached.loggedTotals == loggedTotals {
            return cached.logs
        }

        var logs: [HabitLog] = []
        for (day, workout) in workoutDays where day >= firstDay {
            let remainder = goalValue - (loggedTotals[day] ?? 0)
            guard remainder > 0 else { continue }
            let log = HabitLog(date: day, value: remainder, isAutoCompleted: true, completedAt: workout.time)
            log.id = workout.id
            logs.append(log)
        }
        if !habit.isArchived {
            workoutLogProjections[habit.id] = WorkoutLogProjection(
                firstDay: firstDay, timeZone: calendar.timeZone, goalValue: goalValue, loggedTotals: loggedTotals, logs: logs
            )
        }
        return logs
    }

    func createValidatedLog(for habit: HabitDefinition, value: Double, date: Date = Date()) -> HabitLog? {
        guard !isSaving else { return nil }

        let clampedValue: Double
        switch habit.habitType {
        case .check:
            clampedValue = 1.0
        case .duration:
            guard value > 0, value <= maxGoalValue else {
                validationError = String(localized: "Duration must be between 1 and \(Int(maxGoalValue)) minutes")
                return nil
            }
            clampedValue = value
        case .count:
            let maxCountGoal = Self.maximumCountValue(for: habit.goalUnit)
            guard value > 0, value <= maxCountGoal else {
                validationError = String(localized: "Count must be between 1 and \(Int(maxCountGoal))")
                return nil
            }
            clampedValue = value
        }

        isSaving = true
        return HabitLog(date: date, value: clampedValue)
    }

    func createCycleActionLog(
        for habit: HabitDefinition,
        action: HabitCycleAction,
        date: Date = Date()
    ) -> HabitLog? {
        guard !isSaving else { return nil }
        guard habit.frequency.intervalDays != nil else { return nil }

        let normalizedDate = Calendar.current.startOfDay(for: date)
        let value: Double
        let memo: String?

        switch action {
        case .complete:
            value = 1
            memo = nil
        case .skip:
            value = 0
            memo = skipMemoMarker
        case .snooze:
            value = 0
            memo = snoozeMemoMarker
        }

        isSaving = true
        return HabitLog(date: normalizedDate, value: value, memo: memo)
    }

    // MARK: - Cycle Snapshot / History

    func cycleSnapshot(for habit: HabitDefinition, referenceDate: Date = Date(), additionalLogs: [HabitLog] = []) -> HabitCycleSnapshot? {
        makeCycleSnapshot(for: habit, referenceDate: referenceDate, calendar: Calendar.current, logsOverride: rawLogs(for: habit, additionalLogs: additionalLogs))
    }

    func historyEntries(for habit: HabitDefinition, additionalLogs: [HabitLog] = []) -> [HabitHistoryEntry] {
        let logs = HabitLogResolution.resolve(rawLogs(for: habit, additionalLogs: additionalLogs), habitID: habit.id)
            .filter { !HabitLogResolution.isZeroTombstone($0) }
            .sorted { $0.date > $1.date }
        return logs.map { log in
            HabitHistoryEntry(
                id: log.id,
                action: action(for: log),
                date: log.date,
                value: log.value,
                goalValue: habit.goalValue,
                goalUnit: habit.goalUnit,
                habitType: habit.habitType,
                completedAt: log.completedAt,
                isExplicitlyNotDone: HabitLogResolution.isExplicitlyNotDone(log),
                isAutoCompleted: log.isAutoCompleted
            )
        }
    }

    func suggestedSnoozeDate(for habit: HabitDefinition, days: Int = 1, referenceDate: Date = Date(), additionalLogs: [HabitLog] = []) -> Date? {
        guard let snapshot = cycleSnapshot(for: habit, referenceDate: referenceDate, additionalLogs: additionalLogs) else { return nil }
        guard let nextDueDate = snapshot.nextDueDate else { return nil }
        return Calendar.current.date(
            byAdding: .day,
            value: Swift.max(1, days),
            to: nextDueDate
        )
    }

    func refreshReminderSchedule(
        for habit: HabitDefinition,
        referenceDate: Date = Date(),
        additionalLogs: [HabitLog] = [],
        todayExerciseExists: Bool = false,
        scheduler: HabitReminderScheduler = .shared
    ) {
        guard !habit.isArchived else {
            scheduler.enqueueRefresh(habitID: habit.id, requests: [])
            return
        }
        let calendar = Calendar.current
        let logs = rawLogs(for: habit, additionalLogs: additionalLogs)
        let nextDueDate: Date?
        let isCompletedToday: Bool
        switch habit.frequency {
        case .daily, .weekly:
            nextDueDate = nil
            let isAutoCompleted = habit.isAutoLinked && habit.autoLinkSourceRaw == "exercise" && todayExerciseExists
            let todayValue = HabitLogResolution.resolve(logs, habitID: habit.id)
                .filter { calendar.isDate($0.date, inSameDayAs: referenceDate) }
                .reduce(0.0) { $0 + $1.value }
            isCompletedToday = isAutoCompleted || todayValue >= habit.goalValue
        case .interval:
            nextDueDate = makeCycleSnapshot(
                for: habit, referenceDate: referenceDate, calendar: calendar, logsOverride: logs
            )?.nextDueDate
            isCompletedToday = false
        }
        let requests = HabitReminderScheduler.makeRequests(
            habitID: habit.id,
            habitName: habit.name,
            frequency: habit.frequency,
            nextDueDate: nextDueDate,
            isArchived: habit.isArchived,
            isCompletedToday: isCompletedToday,
            reminderHour: habit.reminderHour,
            reminderMinute: habit.reminderMinute,
            now: referenceDate
        )
        scheduler.enqueueRefresh(habitID: habit.id, requests: requests)
    }

    /// Cancel all pending reminders for a deleted or archived habit.
    func cancelPendingReminders(for habit: HabitDefinition) {
        cancelPendingReminders(habitID: habit.id)
    }

    /// Use an ID after deleting a habit, when its model is no longer available.
    func cancelPendingReminders(habitID: UUID) {
        HabitReminderScheduler.shared.enqueueRemoval(habitID: habitID)
    }

    /// Reconcile pending habit reminders after loading the current SwiftData habits.
    func cleanupOrphanedReminders(validHabitIDs: Set<UUID>) {
        HabitReminderScheduler.shared.enqueueOrphanCleanup(validHabitIDs: validHabitIDs)
    }

    // MARK: - Progress Calculation

    func calculateProgresses(
        habits: [HabitDefinition],
        todayExerciseExists: Bool,
        referenceDate: Date = Date(),
        additionalLogs: [HabitLog] = []
    ) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: referenceDate)

        var progresses: [HabitProgress] = []

        let activeHabits = habits.filter { !$0.isArchived }
        if !workoutLogProjections.isEmpty {
            let workoutHabitIDs = Set(activeHabits.lazy.filter {
                $0.isAutoLinked && $0.autoLinkSourceRaw == "exercise"
            }.map(\.id))
            workoutLogProjections = workoutLogProjections.filter { workoutHabitIDs.contains($0.key) }
        }
        let logsByHabit = Dictionary(grouping: additionalLogs, by: { $0.habitDefinition?.id })
        for habit in activeHabits {
            let raw = rawLogs(for: habit, additionalLogs: logsByHabit[habit.id] ?? [])
            if let cycleSnapshot = makeCycleSnapshot(for: habit, referenceDate: referenceDate, calendar: calendar, logsOverride: raw) {
                let isCompleted = cycleSnapshot.lastAction == .complete
                    && cycleSnapshot.lastCompletedAt.map { calendar.isDate($0, inSameDayAs: today) } == true
                let effectiveValue = isCompleted ? habit.goalValue : 0

                progresses.append(HabitProgress(
                    id: habit.id,
                    name: habit.name,
                    iconCategory: habit.iconCategory,
                    type: habit.habitType,
                    goalValue: habit.goalValue,
                    goalUnit: habit.goalUnit,
                    frequency: habit.frequency,
                    todayValue: effectiveValue,
                    isCompleted: isCompleted,
                    streak: 0,
                    isAutoLinked: habit.isAutoLinked,
                    isAutoCompleted: isCompleted && raw.contains {
                        $0.isAutoCompleted && calendar.isDate($0.date, inSameDayAs: today)
                    },
                    isCycleBased: true,
                    canCompleteCycle: cycleSnapshot.canComplete,
                    nextDueDate: cycleSnapshot.nextDueDate,
                    cycleStartDate: cycleSnapshot.startDate,
                    cycleStartPoint: cycleSnapshot.startPoint,
                    isScheduled: cycleSnapshot.isScheduled,
                    isDue: cycleSnapshot.isDue,
                    isOverdue: cycleSnapshot.isOverdue,
                    lastCycleAction: cycleSnapshot.lastAction,
                    historyCount: cycleSnapshot.historyCount,
                    timeOfDay: habit.timeOfDay
                ))
                continue
            }

            let logs = HabitLogResolution.resolve(raw, habitID: habit.id)
            let todayLogs = logs.filter { calendar.isDate($0.date, inSameDayAs: today) }
            let todayValue = todayLogs.reduce(0.0) { $0 + $1.value }

            // Auto-link: exercise
            let effectiveValue: Double
            let isAutoCompleted: Bool
            if habit.isAutoLinked, habit.autoLinkSourceRaw == "exercise" {
                isAutoCompleted = todayExerciseExists
                effectiveValue = isAutoCompleted ? Swift.max(todayValue, habit.goalValue) : todayValue
            } else {
                isAutoCompleted = false
                effectiveValue = todayValue
            }

            let isCompleted = effectiveValue >= habit.goalValue

            let streak = HabitStreakService.calculateStreak(
                completedDates: streakDates(habit: habit, logs: logs, todayCompleted: isAutoCompleted, today: today),
                frequency: habit.frequency,
                referenceDate: referenceDate
            )

            progresses.append(HabitProgress(
                id: habit.id,
                name: habit.name,
                iconCategory: habit.iconCategory,
                type: habit.habitType,
                goalValue: habit.goalValue,
                goalUnit: habit.goalUnit,
                frequency: habit.frequency,
                todayValue: effectiveValue,
                isCompleted: isCompleted,
                streak: streak,
                isAutoLinked: habit.isAutoLinked,
                isAutoCompleted: isAutoCompleted,
                isCycleBased: false,
                canCompleteCycle: false,
                nextDueDate: nil,
                cycleStartDate: nil,
                cycleStartPoint: nil,
                isScheduled: false,
                isDue: false,
                isOverdue: false,
                lastCycleAction: nil,
                historyCount: logs.filter { !HabitLogResolution.isZeroTombstone($0) }.count,
                timeOfDay: habit.timeOfDay
            ))
        }

        habitProgresses = progresses
        autoLinkedProgresses = progresses.filter(\.isAutoLinked)

        let manualProgresses = progresses.filter { !$0.isAutoLinked }
        var todayProgresses: [HabitProgress] = []
        var weeklyProgresses: [HabitProgress] = []
        var upcomingProgresses: [HabitProgress] = []
        for progress in manualProgresses {
            switch progress.frequency {
            case .daily:
                todayProgresses.append(progress)
            case .weekly:
                weeklyProgresses.append(progress)
            case .interval:
                if progress.isDue || progress.isOverdue || progress.isCompleted {
                    todayProgresses.append(progress)
                } else {
                    upcomingProgresses.append(progress)
                }
            }
        }
        todayHabitProgresses = todayProgresses
        weeklyHabitProgresses = weeklyProgresses
        upcomingHabitProgresses = upcomingProgresses
        completedCount = todayProgresses.filter(\.isCompleted).count
        totalActiveCount = todayProgresses.count
    }

    func calculateAutoExerciseProgresses(
        exerciseRecords: [ExerciseRecord],
        healthKitWorkouts: [WorkoutSummary] = [],
        referenceDate: Date = Date()
    ) {
        let deleted = DeletedWorkoutTombstoneStore.shared.tombstonedIDs
        var seenRecordIdentities = Set<String>()
        // Collapse local copies before one of them can acquire a different HealthKit identity.
        let records = exerciseRecords.filter {
            $0.date <= referenceDate && $0.date.timeIntervalSinceReferenceDate.isFinite
                && !deleted.contains($0.healthKitWorkoutID ?? "")
        }.sorted { $0.date > $1.date }.filter { record in
            let identity = LifeAutoAchievementService.workoutIdentity(
                sourceWorkoutID: record.healthKitWorkoutID,
                date: record.date,
                activityID: record.exerciseDefinitionID,
                exerciseType: record.exerciseType
            )
            return seenRecordIdentities.insert(identity).inserted
        }
        var seenWorkoutIDs = Set<String>()
        let workouts = LifeHealthKitWorkouts.eligible(healthKitWorkouts).filter {
            $0.date <= referenceDate && $0.date.timeIntervalSinceReferenceDate.isFinite
                && seenWorkoutIDs.insert($0.id.lowercased()).inserted
        }
        let byID = Dictionary(workouts.map { ($0.id.lowercased(), $0) }, uniquingKeysWith: { first, _ in first })
        let linkedIDs = Set(records.compactMap {
            $0.healthKitWorkoutID?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        })
        // Older app workouts can lack an ID link. Restrict the shared two-minute
        // matching rule to nearby candidates, even when loading years of history.
        let unlinkedByBucket = Dictionary(grouping: workouts.filter {
            $0.isFromThisApp && !linkedIDs.contains($0.id.lowercased())
        }) { floor($0.date.timeIntervalSinceReferenceDate / 120) }
        var matchedIDs = Set<String>()
        var journalWorkouts: [LifeJournalWorkout] = []
        var entries = records.map { record in
            let linkedID = record.healthKitWorkoutID?.trimmingCharacters(in: .whitespacesAndNewlines)
            var summary = linkedID.flatMap { byID[$0.lowercased()] }
            if linkedID?.isEmpty ?? true {
                let bucket = floor(record.date.timeIntervalSinceReferenceDate / 120)
                summary = [bucket - 1, bucket, bucket + 1].flatMap { unlinkedByBucket[$0] ?? [] }
                    .filter { !matchedIDs.contains($0.id.lowercased()) && [$0].filteringAppDuplicates(against: [record]).isEmpty }
                    .min { abs($0.date.timeIntervalSince(record.date)) < abs($1.date.timeIntervalSince(record.date)) }
            }
            if let summary { matchedIDs.insert(summary.id.lowercased()) }
            let duration = summary?.duration ?? record.duration
            if duration.isFinite, duration > 0 || record.hasSetData {
                let definition = record.exerciseDefinitionID.flatMap { ExerciseLibraryService.shared.exercise(byID: $0) }
                let title = definition?.localizedName
                    ?? WorkoutActivityType.localizedDisplayName(forStoredTitle: record.exerciseType)
                    ?? record.exerciseType
                journalWorkouts.append(LifeJournalWorkout(
                    id: record.id.uuidString,
                    title: title,
                    date: record.date,
                    duration: max(0, duration),
                    fromHealth: record.isFromHealthKit
                ))
            }
            return LifeAutoWorkoutEntry(
                sourceWorkoutID: summary?.id ?? linkedID,
                date: record.date,
                activityID: record.exerciseDefinitionID,
                exerciseType: record.exerciseType,
                distanceKm: summary?.distance.map { $0 / 1_000 } ?? LifeAutoAchievementService.legacyDistanceKm(record.distance),
                hasSetData: record.hasSetData,
                primaryMuscles: record.primaryMuscles,
                secondaryMuscles: record.secondaryMuscles,
                healthKitActivityType: summary?.activityType
            )
        }
        for workout in workouts where !matchedIDs.contains(workout.id.lowercased()) {
            journalWorkouts.append(LifeJournalWorkout(
                id: workout.id,
                title: workout.activityType.displayName,
                date: workout.date,
                duration: workout.duration,
                fromHealth: true
            ))
            entries.append(LifeAutoWorkoutEntry(
                sourceWorkoutID: workout.id, date: workout.date, activityID: nil,
                exerciseType: workout.type, distanceKm: workout.distance.map { $0 / 1_000 },
                hasSetData: false, primaryMuscles: [], secondaryMuscles: [], healthKitActivityType: workout.activityType
            ))
        }

        journalWorkoutsByDay = Dictionary(grouping: journalWorkouts) {
            Calendar.current.startOfDay(for: $0.date)
        }.mapValues { workouts in
            // Newest-first, with a stable tie breaker for equal timestamps.
            workouts.sorted { $0.date != $1.date ? $0.date > $1.date : $0.id < $1.id }
        }
        setWorkoutDates(entries.map(\.date))
        autoExerciseProgresses = LifeAutoAchievementService.calculateProgresses(
            from: entries,
            referenceDate: referenceDate
        )
    }

    // MARK: - Form Helpers

    func startEditing(_ habit: HabitDefinition) {
        editingHabit = habit
        name = habit.name
        selectedIconCategory = habit.iconCategory
        selectedType = habit.habitType
        goalValue = habit.habitType == .check ? "1" : String(format: "%.0f", habit.goalValue)
        goalUnit = habit.goalUnit ?? ""
        isAutoLinked = habit.isAutoLinked
        reminderHour = habit.reminderHour
        reminderMinute = habit.reminderMinute
        selectedTimeOfDay = habit.timeOfDay
        validationError = nil

        switch habit.frequency {
        case .daily:
            frequencyType = "daily"
            weeklyTargetDays = 7
            intervalDays = 7
            intervalStartPoint = .createdAt
            intervalCustomStartDate = calendarStartOfDay(Date())
        case .weekly(let days):
            frequencyType = "weekly"
            weeklyTargetDays = days
            intervalDays = 7
            intervalStartPoint = .createdAt
            intervalCustomStartDate = calendarStartOfDay(Date())
        case .interval(let days):
            frequencyType = "interval"
            intervalDays = days
            weeklyTargetDays = 3
            intervalStartPoint = habit.recurringStartPoint
            intervalCustomStartDate = calendarStartOfDay(habit.recurringCustomStartDate ?? Date())
        }

        isShowingEditSheet = true
    }

    func resetForm() {
        name = ""
        selectedIconCategory = .health
        selectedType = .check
        goalValue = "1"
        goalUnit = ""
        frequencyType = "daily"
        weeklyTargetDays = 3
        intervalDays = 7
        intervalStartPoint = .createdAt
        intervalCustomStartDate = calendarStartOfDay(Date())
        isAutoLinked = false
        reminderHour = 9
        reminderMinute = 0
        selectedTimeOfDay = .anytime
        validationError = nil
        editingHabit = nil
        logInputValue = ""
    }

    // MARK: - Template Prefill

    func prefillFromTemplate(_ template: HabitTemplate) {
        name = template.name
        selectedIconCategory = template.iconCategory
        selectedType = template.type
        goalValue = template.type == .check ? "1" : String(format: "%.0f", template.suggestedGoalValue)
        goalUnit = template.suggestedGoalUnit ?? ""
        selectedTimeOfDay = template.suggestedTimeOfDay

        switch template.suggestedFrequency {
        case .daily:
            frequencyType = "daily"
            weeklyTargetDays = 7
            intervalDays = 7
        case .weekly(let days):
            frequencyType = "weekly"
            weeklyTargetDays = days
            intervalDays = 7
        case .interval(let days):
            frequencyType = "interval"
            intervalDays = days
            weeklyTargetDays = 3
            intervalStartPoint = .createdAt
        }

        validationError = nil
    }

    // MARK: - Private

    private func calendarStartOfDay(_ date: Date) -> Date {
        Calendar.current.startOfDay(for: date)
    }

    private func streakDates(habit: HabitDefinition, logs: [HabitLog], todayCompleted: Bool, today: Date) -> [Date] {
        let logs = HabitLogResolution.resolve(logs, habitID: habit.id).map {
            HabitLogSnapshot(habitID: habit.id, date: $0.date, value: $0.value, memo: $0.memo)
        }
        var dates = HabitStreakService.completedDates(logs: logs, for: habit.id, goalValue: habit.goalValue)

        if todayCompleted, !dates.contains(where: { Calendar.current.isDate($0, inSameDayAs: today) }) {
            dates.append(today)
        }
        return dates
    }

    private func makeCycleSnapshot(
        for habit: HabitDefinition,
        referenceDate: Date,
        calendar: Calendar,
        logsOverride: [HabitLog]? = nil
    ) -> HabitCycleSnapshot? {
        guard let intervalDays = habit.frequency.intervalDays else { return nil }

        let allLogs = HabitLogResolution.resolve(logsOverride ?? habit.logs ?? [], habitID: habit.id)
            .filter { !HabitLogResolution.isZeroTombstone($0) }
            .sorted {
                if $0.date != $1.date { return $0.date < $1.date }
                return HabitLogResolution.isEarlier($0, $1)
            }
        let configuredAt = calendarStartOfDay(habit.recurringStartConfiguredAt ?? habit.createdAt)
        let logs = allLogs.filter { calendarStartOfDay($0.date) >= configuredAt }
        let startPoint = habit.recurringStartPoint
        let today = calendarStartOfDay(referenceDate)

        let startDate: Date?
        switch startPoint {
        case .createdAt:
            startDate = calendarStartOfDay(habit.createdAt)
        case .today:
            startDate = configuredAt
        case .customDate:
            startDate = calendarStartOfDay(habit.recurringCustomStartDate ?? configuredAt)
        case .firstCompletion:
            startDate = logs.first(where: {
                !HabitLogResolution.isExplicitlyNotDone($0) && action(for: $0) == .complete
            })
                .map { calendarStartOfDay($0.date) }
        }

        guard let startDate else {
            return HabitCycleSnapshot(
                nextDueDate: nil,
                startDate: nil,
                startPoint: startPoint,
                isScheduled: true,
                canComplete: startPoint == .firstCompletion,
                isDue: false,
                isOverdue: false,
                lastAction: nil,
                lastCompletedAt: nil,
                historyCount: logs.count
            )
        }

        if today < startDate {
            let firstDueDate = calendar.date(byAdding: .day, value: intervalDays, to: startDate)
            return HabitCycleSnapshot(
                nextDueDate: firstDueDate,
                startDate: startDate,
                startPoint: startPoint,
                isScheduled: true,
                canComplete: false,
                isDue: false,
                isOverdue: false,
                lastAction: nil,
                lastCompletedAt: nil,
                historyCount: logs.count
            )
        }

        var anchorDate = startDate
        var latestSnoozeDate: Date?
        var lastAction: HabitCycleAction?
        var lastCompletedAt: Date?

        for log in logs {
            // A negative check records an answer without advancing or snoozing the cycle.
            guard !HabitLogResolution.isExplicitlyNotDone(log) else { continue }
            let action = action(for: log)
            let logDate = calendarStartOfDay(log.date)
            guard logDate >= startDate else { continue }

            switch action {
            case .complete:
                anchorDate = logDate
                lastAction = .complete
                lastCompletedAt = logDate
                latestSnoozeDate = nil
            case .skip:
                anchorDate = logDate
                lastAction = .skip
                latestSnoozeDate = nil
            case .snooze:
                guard logDate >= anchorDate else { continue }
                if let existing = latestSnoozeDate {
                    latestSnoozeDate = logDate > existing ? logDate : existing
                } else {
                    latestSnoozeDate = logDate
                }
            }
        }

        var dueDate = calendar.date(byAdding: .day, value: intervalDays, to: anchorDate) ?? anchorDate
        if let latestSnoozeDate, latestSnoozeDate > dueDate {
            dueDate = latestSnoozeDate
        }

        let isDue = today >= dueDate
        let isOverdue = today > dueDate
        // Early completion: allow completing before due date, only block same-day double-tap
        let isCompletedToday: Bool
        if lastAction == .complete, let completedAt = lastCompletedAt {
            isCompletedToday = calendar.isDate(completedAt, inSameDayAs: today)
        } else {
            isCompletedToday = false
        }
        let canComplete = !isCompletedToday

        return HabitCycleSnapshot(
            nextDueDate: dueDate,
            startDate: startDate,
            startPoint: startPoint,
            isScheduled: false,
            canComplete: canComplete,
            isDue: isDue,
            isOverdue: isOverdue,
            lastAction: lastAction,
            lastCompletedAt: lastCompletedAt,
            historyCount: logs.count
        )
    }

    private func action(for log: HabitLog) -> HabitCycleAction {
        if log.memo == skipMemoMarker {
            return .skip
        }
        if log.memo == snoozeMemoMarker {
            return .snooze
        }
        return .complete
    }

    private struct ValidatedHabitInput {
        let name: String
        let iconCategory: HabitIconCategory
        let habitType: HabitType
        let goalValue: Double
        let goalUnit: String?
        let frequency: HabitFrequency
        let recurringStartPoint: HabitRecurringStartPoint
        let recurringCustomStartDate: Date?
        let recurringStartConfiguredAt: Date?
        let isAutoLinked: Bool
    }

    private func validateHabitInputs() -> ValidatedHabitInput? {
        validationError = nil

        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        guard !trimmedName.isEmpty else {
            validationError = String(localized: "Habit name is required")
            return nil
        }

        let safeName = String(trimmedName.prefix(maxNameLength))

        let parsedGoal: Double
        switch selectedType {
        case .check:
            parsedGoal = 1.0
        case .duration:
            let trimmedGoal = goalValue.trimmingCharacters(in: .whitespaces)
            guard !trimmedGoal.isEmpty, let value = Double(trimmedGoal) else {
                validationError = String(localized: "Please enter a valid duration")
                return nil
            }
            guard value > 0, value <= maxGoalValue else {
                validationError = String(localized: "Duration must be between 1 and \(Int(maxGoalValue)) minutes")
                return nil
            }
            parsedGoal = value
        case .count:
            let trimmedGoal = goalValue.trimmingCharacters(in: .whitespaces)
            guard !trimmedGoal.isEmpty, let value = Double(trimmedGoal) else {
                validationError = String(localized: "Please enter a valid count")
                return nil
            }
            let maxCountGoal = Self.maximumCountValue(for: goalUnit)
            guard value > 0, value <= maxCountGoal else {
                validationError = String(localized: "Count must be between 1 and \(Int(maxCountGoal))")
                return nil
            }
            parsedGoal = value
        }

        let trimmedUnit = goalUnit.trimmingCharacters(in: .whitespaces)
        let safeUnit: String? = trimmedUnit.isEmpty ? nil : String(trimmedUnit.prefix(20))

        let frequency: HabitFrequency
        let recurringStartPoint: HabitRecurringStartPoint
        let recurringCustomStartDate: Date?
        let recurringStartConfiguredAt: Date?
        if frequencyType == "weekly" {
            let clampedDays = Swift.max(1, Swift.min(weeklyTargetDays, 7))
            frequency = .weekly(targetDays: clampedDays)
            recurringStartPoint = .createdAt
            recurringCustomStartDate = nil
            recurringStartConfiguredAt = nil
        } else if frequencyType == "interval" {
            let clampedDays = Swift.max(1, Swift.min(intervalDays, maxIntervalDays))
            frequency = .interval(days: clampedDays)
            recurringStartPoint = intervalStartPoint
            recurringCustomStartDate = intervalStartPoint == .customDate
                ? calendarStartOfDay(intervalCustomStartDate)
                : nil
            recurringStartConfiguredAt = calendarStartOfDay(Date())
        } else {
            frequency = .daily
            recurringStartPoint = .createdAt
            recurringCustomStartDate = nil
            recurringStartConfiguredAt = nil
        }

        return ValidatedHabitInput(
            name: safeName,
            iconCategory: selectedIconCategory,
            habitType: selectedType,
            goalValue: parsedGoal,
            goalUnit: safeUnit,
            frequency: frequency,
            recurringStartPoint: recurringStartPoint,
            recurringCustomStartDate: recurringCustomStartDate,
            recurringStartConfiguredAt: recurringStartConfiguredAt,
            isAutoLinked: isAutoLinked
        )
    }
}

@MainActor
protocol HabitReminderNotificationScheduling {
    func pendingNotificationRequests() async -> [UNNotificationRequest]
    func add(_ request: UNNotificationRequest) async throws
    func removePendingNotificationRequests(withIdentifiers identifiers: [String])
}

@MainActor
private struct SystemHabitReminderNotifications: HabitReminderNotificationScheduling {
    func pendingNotificationRequests() async -> [UNNotificationRequest] {
        await UNUserNotificationCenter.current().pendingNotificationRequests()
    }

    func add(_ request: UNNotificationRequest) async throws {
        try await UNUserNotificationCenter.current().add(request)
    }

    func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
    }
}

@MainActor
final class HabitReminderScheduler {
    static let shared = HabitReminderScheduler(client: SystemHabitReminderNotifications())

    private let client: any HabitReminderNotificationScheduling
    private var pendingOperation: Task<Void, Never>?
    private var latestOperationID: UUID?

    init(client: any HabitReminderNotificationScheduling) {
        self.client = client
    }

    // MARK: - Interval-Proportional Offsets

    nonisolated static func reminderOffsets(for frequency: HabitFrequency) -> [Int] {
        switch frequency {
        case .daily:
            return [0]
        case .weekly:
            return [0]
        case .interval(let days):
            switch days {
            case 1:       return [0]
            case 2...7:   return [1, 0]
            case 8...14:  return [3, 1, 0]
            case 15...30: return [7, 3, 1, 0]
            default:      return [14, 7, 3, 0]
            }
        }
    }

    // MARK: - Request Generation

    static func makeRequests(
        habitID: UUID,
        habitName: String,
        frequency: HabitFrequency,
        nextDueDate: Date?,
        isArchived: Bool,
        isCompletedToday: Bool = false,
        reminderHour: Int = 9,
        reminderMinute: Int = 0,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [UNNotificationRequest] {
        guard !isArchived else { return [] }
        let hour = max(0, min(reminderHour, 23))
        let minute = max(0, min(reminderMinute, 59))

        switch frequency {
        case .daily, .weekly:
            if isCompletedToday {
                // Calendar repeats cannot skip one occurrence. Keep the next week queued
                // while the app is closed; the next lifecycle refresh restores daily repeats.
                return (1...7).compactMap { day in
                    guard let date = calendar.date(byAdding: .day, value: day, to: now) else { return nil }
                    var components = calendar.dateComponents([.year, .month, .day], from: date)
                    components.hour = hour
                    components.minute = minute
                    return UNNotificationRequest(
                        identifier: "dune.life.habit.\(habitID.uuidString).next\(day)d",
                        content: reminderContent(habitName: habitName, on: date, calendar: calendar),
                        trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                    )
                }
            }
            var components = DateComponents()
            components.hour = hour
            components.minute = minute
            let next = calendar.nextDate(after: now, matching: components, matchingPolicy: .nextTime) ?? now
            let content = reminderContent(habitName: habitName, on: next, calendar: calendar)
            return [UNNotificationRequest(
                identifier: notificationID(for: habitID, offsetInDays: 0),
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            )]
        case .interval:
            guard let nextDueDate else { return [] }
            return reminderOffsets(for: frequency).compactMap { offset in
                guard let candidateDate = calendar.date(byAdding: .day, value: -offset, to: nextDueDate) else {
                    return nil
                }

                var components = calendar.dateComponents([.year, .month, .day], from: candidateDate)
                components.hour = hour
                components.minute = minute

                guard let triggerDate = calendar.date(from: components), triggerDate > now else { return nil }

                return UNNotificationRequest(
                    identifier: notificationID(for: habitID, offsetInDays: offset),
                    content: reminderContent(habitName: habitName, on: triggerDate, calendar: calendar,
                                             dueDate: nextDueDate, offset: offset),
                    trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                )
            }
        }
    }

    private static func reminderContent(
        habitName: String, on date: Date, calendar: Calendar, dueDate: Date? = nil, offset: Int = 0
    ) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        if let dueDate, offset > 0 {
            let due = dueDate.formatted(
                Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).month(.abbreviated).day()
            )
            content.title = offset == 1
                ? String(localized: "Due tomorrow")
                : String(localized: "Due in \(offset) days")
            content.body = AdaptiveNotificationCopy.choose(
                String(localized: "\(habitName) is scheduled for \(due)."),
                alternatives: [String(localized: "Coming up on \(due) · \(habitName)")],
                on: date, calendar: calendar
            )
        } else if dueDate != nil {
            content.title = String(localized: "Due today")
            content.body = AdaptiveNotificationCopy.choose(
                String(localized: "\(habitName) is on today's checklist."),
                alternatives: [String(localized: "Today's scheduled habit · \(habitName)")],
                on: date, calendar: calendar
            )
        } else {
            // Weekly goals also use a daily reminder. Its next delivery need not be a due date.
            let (title, body) = AdaptiveNotificationCopy.choose(
                (String(localized: "Today's routine"), String(localized: "How is \(habitName) going today?")),
                alternatives: [
                    (String(localized: "Habit check-in"), String(localized: "Track your progress on \(habitName).")),
                    (String(localized: "Life Checklist"), String(localized: "Time to check in on \(habitName)."))
                ],
                on: date, calendar: calendar
            )
            content.title = title
            content.body = body
        }
        content.sound = .default
        content.userInfo = NotificationResponsePayload(
            routeKind: NotificationRoute.lifeChecklist.destination.rawValue,
            insightType: HealthInsight.InsightType.lifeChecklistReminder.rawValue
        ).userInfo
        return content
    }

    // MARK: - Ordered Notification Updates

    func enqueueRefresh(habitID: UUID, requests: [UNNotificationRequest]) {
        let previous = pendingOperation
        let operationID = UUID()
        latestOperationID = operationID
        pendingOperation = Task { [client] in
            await previous?.value
            await NotificationScheduleCapacityGate.shared.acquire()
            defer { NotificationScheduleCapacityGate.shared.release() }
            let pending = await Self.removeAllReminders(habitID: habitID, client: client)
            // Share the system's pending-request budget with other notification features.
            // Preserve baseline schedules before filling spare slots with a rolling week.
            let habitRequests = pending.filter { Self.habitID(from: $0.identifier) != nil }
            let otherCount = pending.count - habitRequests.count
            let candidates = (habitRequests + requests).map { request in
                (
                    request: request,
                    isRolling: request.identifier.contains(".next"),
                    date: (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() ?? .distantFuture
                )
            }
            let retained = candidates.sorted {
                if $0.isRolling != $1.isRolling { return !$0.isRolling }
                if $0.date != $1.date { return $0.date < $1.date }
                return $0.request.identifier < $1.request.identifier
            }.prefix(max(0, 64 - otherCount))
            let retainedIDs = Set(retained.map { $0.request.identifier })
            let evictedIDs = habitRequests.map(\.identifier).filter { !retainedIDs.contains($0) }
            if !evictedIDs.isEmpty {
                client.removePendingNotificationRequests(withIdentifiers: evictedIDs)
            }
            for request in requests where retainedIDs.contains(request.identifier) {
                do {
                    try await client.add(request)
                } catch {
                    AppLogger.notification.error("[LifeReminder] Failed to schedule habit reminder: \(error.localizedDescription)")
                }
            }
            finishOperation(operationID)
        }
    }

    func enqueueRemoval(habitID: UUID) {
        let previous = pendingOperation
        let operationID = UUID()
        latestOperationID = operationID
        pendingOperation = Task { [client] in
            await previous?.value
            await Self.removeAllReminders(habitID: habitID, client: client)
            finishOperation(operationID)
        }
    }

    func enqueueOrphanCleanup(validHabitIDs: Set<UUID>) {
        let previous = pendingOperation
        let operationID = UUID()
        latestOperationID = operationID
        pendingOperation = Task { [client] in
            await previous?.value
            let pending = await client.pendingNotificationRequests()
            let orphanIDs = pending.compactMap { request -> String? in
                guard let habitID = Self.habitID(from: request.identifier),
                      !validHabitIDs.contains(habitID) else { return nil }
                return request.identifier
            }
            if !orphanIDs.isEmpty {
                client.removePendingNotificationRequests(withIdentifiers: orphanIDs)
            }
            finishOperation(operationID)
        }
    }

    private func finishOperation(_ operationID: UUID) {
        if latestOperationID == operationID {
            pendingOperation = nil
            latestOperationID = nil
        }
    }

    /// Wait for queued updates; intended for deterministic tests and lifecycle barriers.
    func waitForPendingOperations() async {
        await pendingOperation?.value
    }

    @discardableResult
    private static func removeAllReminders(
        habitID: UUID,
        client: any HabitReminderNotificationScheduling
    ) async -> [UNNotificationRequest] {
        let prefix = "dune.life.habit.\(habitID.uuidString)."
        let pending = await client.pendingNotificationRequests()
        let matching = pending.filter { $0.identifier.hasPrefix(prefix) }.map(\.identifier)
        if !matching.isEmpty {
            client.removePendingNotificationRequests(withIdentifiers: matching)
        }
        return pending.filter { !$0.identifier.hasPrefix(prefix) }
    }

    private static func notificationID(for habitID: UUID, offsetInDays: Int) -> String {
        "dune.life.habit.\(habitID.uuidString).\(offsetInDays)d"
    }

    private static func habitID(from notificationID: String) -> UUID? {
        let prefix = "dune.life.habit."
        guard notificationID.hasPrefix(prefix) else { return nil }
        let remainder = notificationID.dropFirst(prefix.count)
        guard let separator = remainder.firstIndex(of: "."),
              separator != remainder.startIndex,
              remainder.index(after: separator) != remainder.endIndex else { return nil }
        return UUID(uuidString: String(remainder[..<separator]))
    }
}
