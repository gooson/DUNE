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
    private(set) var workouts: [WorkoutSummary] = []
    private(set) var status: Status = .loading
    private var completedRequest: Request?
    private var generation = 0

    func load(_ request: Request, calendar: Calendar, sharedService: (any SharedHealthDataService)?) async {
        guard completedRequest != request else { return }
        generation += 1
        let currentGeneration = generation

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
            if let previous = calendar.date(byAdding: .day, value: -1, to: day),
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
                                               date: walk)]
                }
                status = .loaded
            }
            completedRequest = request
            return
        }
        #endif

        guard request.canRead, HealthKitManager.shared.isAvailable else {
            sleep = []
            workouts = []
            status = .unavailable
            completedRequest = request
            return
        }

        status = .loading
        let actuals = WorkoutCalendarActualsModel()
        async let stages = Self.fetchSleep(on: request.day.start, calendar: calendar, sharedService: sharedService)
        await actuals.load(interval: request.day, unresolvedRecordIDs: request.unresolved,
                           tombstonedIDs: request.tombstones)
        let sleepResult = await stages
        guard !Task.isCancelled, generation == currentGeneration else { return }
        sleep = TodayTimeline.Sleep.sessions(stages: sleepResult ?? [], on: request.day.start, calendar: calendar)
        workouts = actuals.workouts
        status = sleepResult == nil || actuals.errorMessage != nil ? .partial : .loaded
        completedRequest = request
    }

    private nonisolated static func fetchSleep(
        on day: Date, calendar: Calendar, sharedService: (any SharedHealthDataService)?
    ) async -> [SleepStage]? {
        let now = Date()
        if let sharedService,
           calendar.isDate(day, inSameDayAs: now) || calendar.isDateInYesterday(day) {
            let snapshot = await sharedService.fetchSnapshot()
            if calendar.isDate(day, inSameDayAs: snapshot.fetchedAt) {
                return snapshot.failedSources.contains(.todaySleepStages) ? nil : snapshot.todaySleepStages
            }
            if let yesterday = calendar.date(byAdding: .day, value: -1, to: snapshot.fetchedAt),
               calendar.isDate(day, inSameDayAs: yesterday) {
                return snapshot.failedSources.contains(.yesterdaySleepStages) ? nil : snapshot.yesterdaySleepStages
            }
        }
        do {
            return try await SleepQueryService(manager: .shared).fetchSleepStages(for: day)
        } catch {
            return nil // The source exposes this as a partial read while retaining workouts and plans.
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
    let content: (TodayTimeline, Bool) -> Content

    let calendar: Calendar
    @Query private var records: [ExerciseRecord]
    @Query private var habitLogs: [HabitLog]

    init(interval: DateInterval, calendar: Calendar, canReadHealth: Bool, revision: Int, templates: [WorkoutTemplate],
         store: WeeklyWorkoutPlanStore, health: TodayTimelineHealth, sharedHealthService: (any SharedHealthDataService)?,
         @ViewBuilder content: @escaping (TodayTimeline, Bool) -> Content) {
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

    var body: some View {
        let tombstones = DeletedWorkoutTombstoneStore.shared.tombstonedIDs
        let linkedIDs = store.plan.items(on: interval.start, calendar: calendar).flatMap(\.completedRecordIDs)
        let localIDs = Set(records.filter(\.hasMeaningfulContent).map(\.id))
        let request = TodayTimelineHealth.Request(day: interval, canRead: canReadHealth,
                                                  unresolved: Set(linkedIDs).subtracting(localIDs),
                                                  tombstones: tombstones, revision: revision)
        let localDataPartial = store.errorMessage != nil || _records.fetchError != nil || _habitLogs.fetchError != nil
        let timeline = TodayTimeline(interval: interval, calendar: calendar, now: DashboardClock.now(),
                                     sleep: health.sleep, records: records, workouts: health.workouts,
                                     plan: store.plan, templates: templates, habitLogs: habitLogs, tombstones: tombstones)
        content(timeline, localDataPartial)
            .task(id: request) {
                await health.load(request, calendar: calendar, sharedService: sharedHealthService)
            }
    }
}
