import Foundation
import Testing
@testable import DUNE

@Suite("WeeklyWorkoutPlan")
struct WeeklyWorkoutPlanTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    @Test("Assignment uses a calendar day and does not bleed into adjacent days")
    func dayAssignment() {
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        let midnight = calendar.startOfDay(for: day)
        let id = UUID()
        var plan = WeeklyWorkoutPlan()
        plan.assign(id, to: midnight, calendar: calendar)
        #expect(plan.templateID(on: midnight.addingTimeInterval(3600), calendar: calendar) == id)
        #expect(plan.templateID(on: midnight.addingTimeInterval(86400), calendar: calendar) == nil)
        plan.assign(nil, to: day, calendar: calendar)
        #expect(plan.assignments.isEmpty)
    }

    @Test("Plans retain template references across encoding and replacement")
    func persistence() throws {
        let date = Date()
        let first = UUID()
        let replacement = UUID()
        var plan = WeeklyWorkoutPlan()
        plan.assign(first, to: date)
        plan.assign(replacement, to: date)
        let restored = try JSONDecoder().decode(WeeklyWorkoutPlan.self, from: JSONEncoder().encode(plan))
        #expect(restored.templateID(on: date) == replacement)
        #expect(restored.assignments.count == 1)
    }
    @Test("Changing the display calendar does not hide a saved assignment")
    func calendarPreference() {
        let date = Date()
        var plan = WeeklyWorkoutPlan()
        let id = UUID()
        plan.assign(id, to: date, calendar: calendar)
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = calendar.timeZone
        #expect(plan.templateID(on: date, calendar: buddhist) == id)
    }

    @Test("A preparation link expires when its plan entry changes or finishes")
    func preparationLinkValidity() {
        let day = WeeklyWorkoutPlan.dayKey(.now, calendar: .current)
        var plan = WeeklyWorkoutPlan()
        var entry = WeeklyWorkoutPlan.Entry(dayKey: day, routine: .stair20)
        plan.put(entry)
        #expect(plan.activeRoutineEntryID(entry.id, expectedRoutine: .stair20) == entry.id)

        entry.routine = .stair25
        plan.put(entry)
        #expect(plan.activeRoutineEntryID(entry.id, expectedRoutine: .stair20) == nil)
        #expect(plan.activeRoutineEntryID(entry.id, expectedRoutine: .stair25) == entry.id)

        entry.completedRecordIDs = [UUID()]
        plan.put(entry)
        #expect(plan.activeRoutineEntryID(entry.id, expectedRoutine: .stair25) == nil)

        entry.completedRecordIDs = []
        entry.isDeleted = true
        plan.put(entry)
        #expect(plan.activeRoutineEntryID(entry.id, expectedRoutine: .stair25) == nil)
    }

    @Test("A template preview link expires when its plan entry finishes or is deleted")
    func templatePreviewLinkValidity() {
        var plan = WeeklyWorkoutPlan()
        let templateID = UUID()
        var entry = WeeklyWorkoutPlan.Entry(dayKey: WeeklyWorkoutPlan.dayKey(.now, calendar: .current), templateID: templateID)
        plan.put(entry)
        #expect(plan.activeTemplateEntryID(entry.id) == entry.id)
        #expect(plan.activeTemplateEntryID(entry.id, expectedTemplateID: templateID) == entry.id)
        #expect(plan.activeTemplateEntryID(entry.id, expectedTemplateID: UUID()) == nil)

        entry.completedRecordIDs = [UUID()]
        plan.put(entry)
        #expect(plan.activeTemplateEntryID(entry.id) == nil)

        entry.completedRecordIDs = []
        entry.isDeleted = true
        plan.put(entry)
        #expect(plan.activeTemplateEntryID(entry.id) == nil)
    }

}

@Suite("Workout plan widget publication")
@MainActor
struct WorkoutPlanWidgetTests {
    @Test func scheduledRestUnavailableAndExpiredDays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 31, hour: 12)))
        let dayAfter = try #require(calendar.date(byAdding: .day, value: 1, to: start))
        let later = try #require(calendar.date(byAdding: .day, value: 7, to: start))
        let template = WorkoutTemplate(name: "Legs", exerciseEntries: [
            TemplateEntry(exerciseDefinitionID: "squat", exerciseName: "Squat")
        ])
        var plan = WeeklyWorkoutPlan()
        plan.assign(template.id, to: start, calendar: calendar)
        let bytes = try JSONEncoder().encode(plan)
        let first = WorkoutPlanWidgetPublisher.schedule(planData: bytes, templates: [template], from: start, calendar: calendar)
        #expect(first.day(on: start, calendar: calendar) == .scheduled(id: template.id, name: "Legs", firstExercise: "Squat", count: 1))
        #expect(first.day(on: dayAfter, calendar: calendar) == .rest)
        #expect(first.day(on: later, calendar: calendar) == .unverified)
        #expect(first.days.count == 7)
        let deleted = WorkoutPlanWidgetPublisher.schedule(planData: bytes, templates: [], from: start, calendar: calendar)
        #expect(deleted.day(on: start, calendar: calendar) == .missingTemplate)
        let invalid = WorkoutPlanWidgetPublisher.schedule(planData: Data([0xff]), templates: [], from: start, calendar: calendar)
        #expect(invalid.day(on: start, calendar: calendar) == .unverified)
    }
    @Test("Routine, explicit rest and completion have distinct widget states")
    func routineRestCompletion() throws {
        let date = Date()
        let nextDay = try #require(Calendar.current.date(byAdding: .day, value: 1, to: date))
        var plan = WeeklyWorkoutPlan()
        var entry = WeeklyWorkoutPlan.Entry(dayKey: WeeklyWorkoutPlan.dayKey(date, calendar: .current), routine: .stair20)
        plan.put(entry)
        plan.put(.init(dayKey: WeeklyWorkoutPlan.dayKey(nextDay, calendar: .current), isRestDay: true))
        let scheduled = WorkoutPlanWidgetPublisher.schedule(plan: plan, templates: [], from: date)
        #expect(scheduled.day(on: date) == .plannedRoutine(name: WorkoutMenuRoutine.stair20.title, minutes: 20))
        #expect(scheduled.day(on: nextDay) == .restDay)
        entry.completedRecordIDs = [UUID()]
        plan.put(entry)
        let completed = WorkoutPlanWidgetPublisher.schedule(plan: plan, templates: [], from: date)
        #expect(completed.day(on: date) == .completed)
    }

}
