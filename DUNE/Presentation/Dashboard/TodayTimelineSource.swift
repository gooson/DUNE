import SwiftUI
import SwiftData

/// The preview and pushed screen can share the health read. Local records remain live SwiftData queries.
@MainActor @Observable
final class TodayTimelineHealth {
    enum Status: Equatable {
        case loading, loaded, partial, unavailable
    }

    struct Request: Hashable {
        let day: DateInterval
        let canRead: Bool
        let unresolved: Set<UUID>
        let tombstones: Set<String>
        let revision: Int
    }

    private(set) var sleep: [TodayTimeline.Sleep] = []
    private(set) var sleepTotal: Double?
    private(set) var workouts: [WorkoutSummary] = []
    private(set) var status: Status = .loading
    private var completedRequest: Request?
    @ObservationIgnored private var loadingRequest: Request?
    @ObservationIgnored private var loadingTask: Task<Void, Never>?
    private var generation = 0

    func load(_ request: Request, calendar: Calendar, sharedService: (any SharedHealthDataService)?) async {
        guard completedRequest != request else { return }
        if loadingRequest == request {
            await loadingTask?.value
            return
        }

        loadingTask?.cancel()
        generation += 1
        let currentGeneration = generation
        loadingRequest = request
        // The Today card and a pushed destination can await the same bounded HealthKit read.
        let task = Task {
            await loadOnce(request, calendar: calendar, sharedService: sharedService, generation: currentGeneration)
        }
        loadingTask = task
        await task.value
        if currentGeneration == generation {
            loadingRequest = nil
            loadingTask = nil
        }
    }

    private func loadOnce(_ request: Request, calendar: Calendar, sharedService: (any SharedHealthDataService)?,
                          generation currentGeneration: Int) async {
        guard !Task.isCancelled, currentGeneration == generation else { return }

        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--uitesting"), arguments.contains("--ui-today-timeline-fixture") {
            if arguments.contains("--ui-today-timeline-health-pending") {
                status = .loading
                return
            }
            if arguments.contains("--ui-today-timeline-health-unavailable") {
                status = .unavailable
                completedRequest = request
                return
            }
            let day = request.day.start
            sleep = []
            workouts = []
            if !arguments.contains("--ui-today-energy-missing-sleep"),
               let previous = calendar.date(byAdding: .day, value: -1, to: day),
               let start = calendar.date(bySettingHour: 23, minute: 38, second: 0, of: previous),
               let end = calendar.date(bySettingHour: 6, minute: 47, second: 0, of: day) {
                let stage = SleepStage(stage: .core, duration: end.timeIntervalSince(start),
                                       startDate: start, endDate: end)
                sleep = TodayTimeline.Sleep.sessions(stages: [stage], on: day, calendar: calendar)
            }
            if arguments.contains("--ui-today-timeline-health-partial") {
                status = .partial
            } else {
                if let walk = calendar.date(bySettingHour: 13, minute: 12, second: 0, of: day) {
                    workouts = [WorkoutSummary(id: "D1600000-0000-4000-8000-000000000041", type: "Walking",
                                               activityType: .walking, duration: 1_260, calories: 79, distance: 1_500,
                                               date: walk, endedAt: walk.addingTimeInterval(1_260))]
                }
                status = .loaded
            }
            completedRequest = request
            return
        }
        #endif

        let healthKitAvailable = HealthKitManager.shared.isAvailable
        let canReadHealth = healthKitAvailable ? request.canRead : sharedService != nil
        guard canReadHealth else {
            sleep = []
            sleepTotal = nil
            workouts = []
            status = .unavailable
            completedRequest = request
            return
        }

        status = .loading
        let actuals = WorkoutCalendarActualsModel()
        async let stages = Self.fetchSleep(on: request.day.start, calendar: calendar,
                                          sharedService: sharedService, canQueryHealthKit: healthKitAvailable)
        if healthKitAvailable || ProcessInfo.processInfo.isiOSAppOnMac {
            await actuals.load(interval: request.day, unresolvedRecordIDs: request.unresolved,
                               tombstonedIDs: request.tombstones)
        }
        let sleepResult = await stages
        guard !Task.isCancelled, generation == currentGeneration else { return }
        sleep = []
        sleepTotal = nil
        switch sleepResult {
        case .sessions(let stages):
            sleep = TodayTimeline.Sleep.sessions(stages: stages, on: request.day.start, calendar: calendar)
        case .total(let minutes):
            sleepTotal = minutes
        case nil:
            break
        }
        workouts = actuals.workouts
        if !healthKitAvailable && sleepTotal == nil && workouts.isEmpty {
            status = .unavailable
        } else {
            status = sleepResult == nil || actuals.errorMessage != nil ? .partial : .loaded
        }
        completedRequest = request
    }

    private enum SleepRead: Sendable {
        case sessions([SleepStage])
        case total(Double)
    }

    private nonisolated static func fetchSleep(
        on day: Date, calendar: Calendar, sharedService: (any SharedHealthDataService)?, canQueryHealthKit: Bool
    ) async -> SleepRead? {
        if !canQueryHealthKit {
            guard let snapshot = await sharedService?.fetchSnapshot() else { return nil }
            // The Cloud mirror carries daily totals. Its synthesized stages have no measured timestamps.
            let sample = snapshot.sleepDailyDurations.first { calendar.isDate(day, inSameDayAs: $0.date) }
            guard let minutes = sample?.totalMinutes, (0...1_440).contains(minutes) else { return nil }
            return .total(minutes)
        }

        if let sharedService, calendar.isDateInToday(day) || calendar.isDateInYesterday(day) {
            let snapshot = await sharedService.fetchSnapshot()
            if calendar.isDate(day, inSameDayAs: snapshot.fetchedAt) {
                return snapshot.failedSources.contains(.todaySleepStages) ? nil : .sessions(snapshot.todaySleepStages)
            }
            if let yesterday = calendar.date(byAdding: .day, value: -1, to: snapshot.fetchedAt),
               calendar.isDate(day, inSameDayAs: yesterday) {
                return snapshot.failedSources.contains(.yesterdaySleepStages) ? nil : .sessions(snapshot.yesterdaySleepStages)
            }
        }
        do {
            return .sessions(try await SleepQueryService(manager: .shared).fetchSleepStages(for: day))
        } catch {
            return nil // The source exposes this as a partial read while retaining workouts and plans.
        }
    }
}

struct TodayTimelineLocalCoverage {
    let isPartial: Bool
    let workoutsAvailable: Bool
}

enum TodayEnergyAvailability: Equatable {
    case loading, recordsUnavailable, ready

    init(healthStatus: TodayTimelineHealth.Status, localWorkoutsAvailable: Bool) {
        if healthStatus == .loading {
            self = .loading
        } else {
            self = healthStatus == .loaded && localWorkoutsAvailable ? .ready : .recordsUnavailable
        }
    }
}

struct TodayTimelineData<Content: View>: View {
    let interval: DateInterval
    let canReadHealth: Bool
    let revision: Int
    let templates: [WorkoutTemplate]
    let sharedHealthService: (any SharedHealthDataService)?
    let store: WeeklyWorkoutPlanStore
    let health: TodayTimelineHealth
    let content: (TodayTimeline, TodayTimelineLocalCoverage) -> Content

    let calendar: Calendar
    @Query private var records: [ExerciseRecord]
    @Query private var habitLogs: [HabitLog]

    init(interval: DateInterval, calendar: Calendar, canReadHealth: Bool, revision: Int, templates: [WorkoutTemplate],
         store: WeeklyWorkoutPlanStore, health: TodayTimelineHealth, sharedHealthService: (any SharedHealthDataService)?,
         @ViewBuilder content: @escaping (TodayTimeline, TodayTimelineLocalCoverage) -> Content) {
        self.interval = interval
        self.calendar = calendar
        self.canReadHealth = canReadHealth
        self.revision = revision
        self.templates = templates
        self.sharedHealthService = sharedHealthService
        self.store = store
        self.health = health
        self.content = content
        let start = interval.start
        let end = interval.end
        let linkedIDs = store.plan.items(on: start, calendar: calendar).flatMap(\.completedRecordIDs)
        _records = Query(filter: #Predicate<ExerciseRecord> { record in
            (record.date >= start && record.date < end) || linkedIDs.contains(record.id)
        })
        _habitLogs = Query(filter: #Predicate<HabitLog> { log in log.date >= start && log.date < end })
    }

    private var localWorkoutsAvailable: Bool {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--uitesting"), arguments.contains("--ui-today-energy-local-incomplete") {
            return false
        }
        #endif
        return _records.fetchError == nil
    }

    var body: some View {
        let tombstones = DeletedWorkoutTombstoneStore.shared.tombstonedIDs
        let linkedIDs = store.plan.items(on: interval.start, calendar: calendar).flatMap(\.completedRecordIDs)
        let localIDs = Set(records.filter(\.hasMeaningfulContent).map(\.id))
        let request = TodayTimelineHealth.Request(day: interval, canRead: canReadHealth,
                                                  unresolved: Set(linkedIDs).subtracting(localIDs),
                                                  tombstones: tombstones, revision: revision)
        let coverage = TodayTimelineLocalCoverage(
            isPartial: store.errorMessage != nil || !localWorkoutsAvailable || _habitLogs.fetchError != nil,
            workoutsAvailable: localWorkoutsAvailable
        )
        let timeline = TodayTimeline(interval: interval, calendar: calendar, now: DashboardClock.now(),
                                     sleep: health.sleep, sleepTotal: health.sleepTotal, records: records, workouts: health.workouts,
                                     plan: store.plan, templates: templates, habitLogs: habitLogs, tombstones: tombstones)
        content(timeline, coverage)
            .task(id: request) {
                await health.load(request, calendar: calendar, sharedService: sharedHealthService)
            }
    }
}


extension TodayTimeline {
    func energyEstimate(in window: TodayEnergyWindow) -> TodayEnergyEstimate? {
        let sleep = timed.compactMap { row -> CalculateTodayEnergyUseCase.Sleep? in
            guard case .sleep(let session) = row.record else { return nil }
            return .init(start: session.start, end: session.end, minutes: session.minutes)
        }
        let workouts = timed.compactMap { row -> DateInterval? in
            guard case .workout(let item, _) = row.record,
                  let observation = TodayEnergyObservation(row: row),
                  observation.start.timeIntervalSinceReferenceDate.isFinite else { return nil }
            if observation.end > observation.start, observation.end.timeIntervalSinceReferenceDate.isFinite {
                return .init(start: observation.start, end: observation.end)
            }

            // Older summaries may supply the recorded duration without a timestamped end.
            // Use it in the estimate without representing that end as an observed event in the chart.
            let duration = [item.workout?.duration, item.record?.duration]
                .compactMap { $0 }
                .first { $0 > 0 && $0 <= 86_400 }
            guard let duration else { return nil }
            return .init(start: observation.start, duration: duration)
        }
        return CalculateTodayEnergyUseCase.execute(sleep: sleep, workouts: workouts,
                                                   dayStart: window.midnight, through: window.interval.end)
    }
}
