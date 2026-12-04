import Foundation
import Testing
@testable import DUNE

@Suite("Workout calendar actual sessions")
struct WorkoutCalendarActualsTests {
    private let calendar: Calendar = {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }()

    private func date(_ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    @Test("A linked HealthKit and local session creates one marker and row")
    func deduplicatesLinkedSession() {
        let record = ExerciseRecord(date: date(5), exerciseType: "running", duration: 600,
                                    healthKitWorkoutID: "health-one")
        let workout = WorkoutSummary(id: "health-one", type: "Run", activityType: .running,
                                     duration: 600, calories: nil, distance: nil, date: date(5))
        let items = WorkoutCalendarActuals.items(records: [record], workouts: [workout])
        #expect(items.count == 1)
        #expect(items[0].linkedRecordIDs == [record.id])
        #expect(WorkoutCalendarActuals.Index(records: [record], workouts: [workout],
                                             calendar: calendar).dates == [calendar.startOfDay(for: date(5))])
    }

    @Test("Completion stays linked to the plan date when the actual workout was another day")
    func crossDateCompletion() {
        var plan = WeeklyWorkoutPlan()
        var entry = WeeklyWorkoutPlan.Entry(dayKey: WeeklyWorkoutPlan.dayKey(date(5), calendar: calendar),
                                            routine: .run15)
        let record = ExerciseRecord(date: date(6), exerciseType: "running", duration: 900)
        entry.completedRecordIDs = [record.id]
        plan.put(entry)
        let index = WorkoutCalendarActuals.Index(records: [record], workouts: [], calendar: calendar)
        let fifth = index.day(date(5), plan: plan)
        let sixth = index.day(date(6), plan: plan)
        #expect(fifth.actual.isEmpty)
        #expect(fifth.linkedElsewhere.map(\.id) == ["record-\(record.id.uuidString)"])
        #expect(fifth.missingLinkedRecordIDs.isEmpty)
        #expect(sixth.actual.count == 1)
        #expect(sixth.linkedToday.count == 1)
        #expect(sixth.otherToday.isEmpty)
        #expect(index.linkedDetails(for: entry).count == 1)
    }

    @Test("Rest days and dates outside the plan retain actual sessions")
    func actualsIndependentOfPlan() {
        var plan = WeeklyWorkoutPlan()
        plan.put(.init(dayKey: WeeklyWorkoutPlan.dayKey(date(5), calendar: calendar), isRestDay: true))
        let restRecord = ExerciseRecord(date: date(5), exerciseType: "walking", duration: 300)
        let unplannedRecord = ExerciseRecord(date: date(6), exerciseType: "running", duration: 600)
        let index = WorkoutCalendarActuals.Index(records: [restRecord, unplannedRecord], workouts: [], calendar: calendar)
        #expect(index.day(date(5), plan: plan).actual.count == 1)
        #expect(index.day(date(6), plan: plan).actual.count == 1)
    }

    @Test("Missing completion links are visible and sport matching excludes another sport")
    func missingLinkAndSport() {
        var plan = WeeklyWorkoutPlan()
        var entry = WeeklyWorkoutPlan.Entry(dayKey: WeeklyWorkoutPlan.dayKey(date(5), calendar: calendar),
                                            routine: .run15)
        let missing = UUID()
        entry.completedRecordIDs = [missing]
        plan.put(entry)
        let walk = ExerciseRecord(date: date(5), exerciseType: "walking", duration: 300)
        let day = WorkoutCalendarActuals.Index(records: [walk], workouts: [], calendar: calendar)
            .day(date(5), plan: plan)
        #expect(day.missingLinkedRecordIDs == [missing])
        #expect(!WorkoutCalendarActualsView.Sport.running.includes(day.actual[0]))
    }

    @Test("Tombstoned HealthKit sessions do not create actual markers")
    func tombstone() {
        let workout = WorkoutSummary(id: "deleted", type: "Run", activityType: .running,
                                     duration: 600, calories: nil, distance: nil, date: date(5))
        #expect(WorkoutCalendarActuals.Index(records: [], workouts: [workout],
                                             tombstonedIDs: ["deleted"], calendar: calendar).dates.isEmpty)
    }

    @Test("Cold tombstones suppress local record and HealthKit workout identities")
    func coldTombstones() {
        let record = ExerciseRecord(date: date(5), exerciseType: "running", duration: 600)
        let workout = WorkoutSummary(id: "health-deleted", type: "Run", activityType: .running,
                                     duration: 600, calories: nil, distance: nil, date: date(5))
        let index = WorkoutCalendarActuals.Index(records: [record], workouts: [workout],
            tombstonedIDs: ["record-\(record.id.uuidString)", workout.id], calendar: calendar)
        #expect(index.items.isEmpty)
        #expect(index.dates.isEmpty)
        let archive = WorkoutStrengthArchive(recordID: record.id, exerciseDefinitionID: "bodyweight-squat", sets: [])
        let archived = WorkoutSummary(id: "archive-still-present", type: "Strength", activityType: .traditionalStrengthTraining,
                                      duration: 600, calories: nil, distance: nil, date: date(5), strengthArchive: archive)
        let surviving = WorkoutCalendarActuals.Index(records: [], workouts: [archived],
            tombstonedIDs: ["record-\(record.id.uuidString)"], calendar: calendar)
        #expect(surviving.items.count == 1)
        #expect(surviving.items[0].linkedRecordIDs.isEmpty)
    }

    @MainActor
    @Test("An archived completion outside the visible period resolves without a local record")
    func archivedCompletionOutsidePeriod() async {
        let id = UUID()
        let archive = WorkoutStrengthArchive(recordID: id, exerciseDefinitionID: "bodyweight-squat", sets: [])
        let workout = WorkoutSummary(id: "archived-outside", type: "Strength", activityType: .traditionalStrengthTraining,
                                     duration: 600, calories: nil, distance: nil, date: date(9), strengthArchive: archive)
        let service = CalendarArchiveWorkoutStub(visible: [], archived: [workout])
        let model = WorkoutCalendarActualsModel()
        let interval = DateInterval(start: date(5, hour: 0), end: date(6, hour: 0))
        await model.load(interval: interval, unresolvedRecordIDs: [id], service: service)
        var entry = WeeklyWorkoutPlan.Entry(dayKey: WeeklyWorkoutPlan.dayKey(date(5), calendar: calendar), routine: .strength30)
        entry.completedRecordIDs = [id]
        var plan = WeeklyWorkoutPlan()
        plan.put(entry)
        let day = WorkoutCalendarActuals.Index(records: [], workouts: model.workouts, calendar: calendar).day(date(5), plan: plan)
        #expect(day.linkedElsewhere.map(\.id) == ["health-archived-outside"])
        #expect(day.missingLinkedRecordIDs.isEmpty)
    }

    @MainActor
    @Test("The same visible period refetches workouts when reopened")
    func sameIntervalRefreshes() async {
        let service = CalendarArchiveWorkoutStub(visible: [], archived: [])
        let model = WorkoutCalendarActualsModel()
        let interval = DateInterval(start: date(5, hour: 0), end: date(6, hour: 0))
        await model.load(interval: interval, service: service)
        let workout = WorkoutSummary(id: "new", type: "Run", activityType: .running,
                                     duration: 600, calories: nil, distance: nil, date: date(5))
        await service.replaceVisible([workout])
        await model.load(interval: interval, service: service)
        #expect(model.workouts.map(\.id) == ["new"])
    }

    @Test("Two stored records in one HealthKit session retain their own linked details")
    func linkedRecordsStayDistinct() {
        let first = ExerciseRecord(date: date(5, hour: 9), exerciseType: "Bench Press", duration: 480,
                                   healthKitWorkoutID: "combined", exerciseDefinitionID: "dumbbell-bench-press")
        let second = ExerciseRecord(date: date(5, hour: 10), exerciseType: "Squat", duration: 720,
                                    healthKitWorkoutID: "combined", exerciseDefinitionID: "bodyweight-squat")
        first.sets = [WorkoutSet(setNumber: 1, reps: 8, isCompleted: true)]
        second.sets = [WorkoutSet(setNumber: 1, reps: 10, isCompleted: true),
                       WorkoutSet(setNumber: 2, reps: 9, isCompleted: true)]
        let workout = WorkoutSummary(id: "combined", type: "Strength", activityType: .traditionalStrengthTraining,
                                     duration: 1200, calories: nil, distance: nil, date: date(5, hour: 9))
        var firstEntry = WeeklyWorkoutPlan.Entry(dayKey: WeeklyWorkoutPlan.dayKey(date(5), calendar: calendar),
                                                routine: .strength30)
        firstEntry.completedRecordIDs = [first.id]
        var secondEntry = WeeklyWorkoutPlan.Entry(dayKey: WeeklyWorkoutPlan.dayKey(date(5), calendar: calendar),
                                                 routine: .strength30)
        secondEntry.completedRecordIDs = [second.id]
        let index = WorkoutCalendarActuals.Index(records: [first, second], workouts: [workout], calendar: calendar)
        #expect(index.items.count == 1)
        let firstDetail = index.linkedDetails(for: firstEntry)
        let secondDetail = index.linkedDetails(for: secondEntry)
        #expect(firstDetail.map(\.record?.id) == [first.id])
        #expect(secondDetail.map(\.record?.id) == [second.id])
        #expect(firstDetail[0].durationMinutes == 8)
        #expect(secondDetail[0].durationMinutes == 12)
        #expect(firstDetail[0].completedSetCount == 1)
        #expect(secondDetail[0].completedSetCount == 2)
        #expect(WorkoutCalendarActualsView.Sport.strength.includes(firstDetail[0]))
    }

    @Test("A HealthKit archive can resolve its completion ID without a local record")
    func archivedRecordIDResolvesLink() {
        let id = UUID()
        let archive = WorkoutStrengthArchive(recordID: id, exerciseDefinitionID: "bodyweight-squat", sets: [])
        let workout = WorkoutSummary(id: "archived", type: "Strength", activityType: .traditionalStrengthTraining,
                                     duration: 600, calories: nil, distance: nil, date: date(5), strengthArchive: archive)
        var entry = WeeklyWorkoutPlan.Entry(dayKey: WeeklyWorkoutPlan.dayKey(date(5), calendar: calendar),
                                            routine: .strength30)
        entry.completedRecordIDs = [id]
        var plan = WeeklyWorkoutPlan()
        plan.put(entry)
        let index = WorkoutCalendarActuals.Index(records: [], workouts: [workout], calendar: calendar)
        #expect(index.linkedDetails(for: entry).count == 1)
        #expect(index.day(date(5), plan: plan).missingLinkedRecordIDs.isEmpty)
    }

    @Test("Nonfinite duration never converts to Int")
    func invalidDuration() {
        let record = ExerciseRecord(date: date(5), exerciseType: "running", duration: .infinity)
        let item = WorkoutCalendarActuals.Index(records: [record], workouts: [], calendar: calendar).items[0]
        #expect(item.durationMinutes == nil)
    }
}

private actor CalendarArchiveWorkoutStub: WorkoutQuerying {
    private var visible: [WorkoutSummary]
    private let archived: [WorkoutSummary]

    init(visible: [WorkoutSummary], archived: [WorkoutSummary]) {
        self.visible = visible
        self.archived = archived
    }

    func replaceVisible(_ workouts: [WorkoutSummary]) { visible = workouts }
    func fetchWorkouts(days: Int) async throws -> [WorkoutSummary] { visible }
    func fetchWorkouts(start: Date, end: Date) async throws -> [WorkoutSummary] { visible }
    func fetchWorkouts(start: Date, end: Date, limit: Int) async throws -> [WorkoutSummary] { Array(visible.prefix(limit)) }
    func fetchArchivedWorkouts(recordIDs: Set<UUID>, excludingIDs: Set<String>) async throws -> [WorkoutSummary] {
        archived.filter { !excludingIDs.contains($0.id)
            && $0.strengthArchive.map { recordIDs.contains($0.recordID)
                && !excludingIDs.contains("record-\($0.recordID.uuidString)") } == true }
    }
}
