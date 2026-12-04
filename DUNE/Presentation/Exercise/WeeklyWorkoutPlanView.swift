import SwiftData
import SwiftUI

struct WeeklyWorkoutPlanView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.workoutCalendarRefreshSignal) private var refreshSignal
    @Environment(\.calendar) private var calendar
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Query(sort: \WorkoutTemplate.name) private var templates: [WorkoutTemplate]
    @State private var store = WeeklyWorkoutPlanStore.shared
    @State private var selectedDate = Date()
    @State private var errorMessage: String?
    @State private var showsMonth = false
    @State private var actuals = WorkoutCalendarActualsModel()

    let readiness: TrainingReadiness?
    let onStartTemplate: (WorkoutTemplate) -> Void
    let onStartRoutine: ((WorkoutMenuRoutine, UUID) -> Void)?
    let onStartPlannedTemplate: ((WorkoutTemplate, UUID) -> Void)?

    init(readiness: TrainingReadiness? = nil, onStartTemplate: @escaping (WorkoutTemplate) -> Void,
         onStartRoutine: ((WorkoutMenuRoutine, UUID) -> Void)? = nil,
         onStartPlannedTemplate: ((WorkoutTemplate, UUID) -> Void)? = nil) {
        self.readiness = readiness
        self.onStartTemplate = onStartTemplate
        self.onStartRoutine = onStartRoutine
        self.onStartPlannedTemplate = onStartPlannedTemplate
    }

    private var period: DateInterval {
        calendar.dateInterval(of: showsMonth ? .month : .weekOfYear, for: selectedDate)
            ?? DateInterval(start: calendar.startOfDay(for: selectedDate), duration: 0)
    }

    var body: some View {
        let linkedIDs = store.plan.items(on: selectedDate, calendar: calendar).flatMap(\.completedRecordIDs)
        WorkoutCalendarRecords(interval: period, linkedIDs: linkedIDs) { records in
            calendarContent(records: records)
        }
    }

    private func calendarContent(records: [ExerciseRecord]) -> some View {
        let index = WorkoutCalendarActuals.Index(records: records, workouts: actuals.workouts,
                                                 tombstonedIDs: DeletedWorkoutTombstoneStore.shared.tombstonedIDs,
                                                 calendar: calendar)
        let known = Set(records.map(\.id))
        let unresolved = Set(store.plan.items(on: selectedDate, calendar: calendar).flatMap(\.completedRecordIDs)).subtracting(known)
        let refresh = CalendarRefresh(period: period, unresolved: unresolved, signal: refreshSignal, active: scenePhase == .active)
        let days = WorkoutCalendarPeriodView(
            selectedDate: $selectedDate, interval: period, showsMonth: showsMonth, calendar: calendar,
            entries: Dictionary(grouping: store.plan.entries.filter { !$0.isDeleted }, by: \.dayKey),
            actualDays: index.dates
        ) { id, day in
            guard templates.contains(where: { $0.id == id }) else { return false }
            assignTemplate(id, on: day)
            return true
        }
        return Group {
            if sizeClass == .regular && !dynamicType.isAccessibilitySize {
                HStack(alignment: .top, spacing: DS.Spacing.lg) {
                    ScrollView { days.padding(DS.Spacing.lg) }
                        .frame(maxWidth: .infinity)
                    Divider()
                    ScrollView { dayDetails(index).padding(DS.Spacing.lg) }
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("weekly-plan-template-list")
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                        days
                        Divider()
                        dayDetails(index)
                    }
                    .padding(DS.Spacing.lg)
                }
                .accessibilityIdentifier("weekly-plan-template-list")
            }
        }
        .accessibilityElement(children: .contain)
        .background { DetailWaveBackground().opacity(0.65) }
        .navigationTitle("Workout Calendar")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showsMonth.toggle() } label: {
                    Text(showsMonth ? LocalizedStringKey("Week View") : LocalizedStringKey("Month View"))
                }
                .accessibilityIdentifier("calendar-month-toggle")
            }
        }
        .task(id: refresh) {
            if refresh.active {
                await actuals.load(interval: refresh.period, unresolvedRecordIDs: refresh.unresolved,
                                   tombstonedIDs: DeletedWorkoutTombstoneStore.shared.tombstonedIDs)
            }
        }
        .alert("Could not save the plan", isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: { Text(errorMessage ?? "Please try again.") }
        .accessibilityIdentifier("weekly-workout-plan")
    }

    private func dayDetails(_ index: WorkoutCalendarActuals.Index) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            Text(selectedDate.formatted(date: .complete, time: .omitted))
                .font(.headline)
                .accessibilityIdentifier("calendar-selected-date")
            let entries = store.plan.items(on: selectedDate, calendar: calendar)
            if entries.isEmpty {
                Text("No workout planned yet.").foregroundStyle(.secondary)
            }
            ForEach(entries) { entry in
                WorkoutCalendarEntryRow(entry: entry, date: selectedDate,
                                        template: templates.first { $0.id == entry.templateID },
                                        readiness: readiness, onStartTemplate: startTemplate, onStartRoutine: onStartRoutine) {
                    WorkoutCalendarLinkedDetailsView(entry: entry, index: index)
                } actualWorkouts: {
                    actualWorkouts(index)
                }
                if !entry.isRestDay {
                    Button("Remove from Plan", role: .destructive) { perform { try store.remove(entry.id) } }
                        .accessibilityIdentifier("weekly-plan-remove")
                }
            }

            actualWorkouts(index)
            Divider()
            let restDayAction: LocalizedStringKey = store.plan.isRestDay(on: selectedDate) ? "Clear Rest Day" : "Set Rest Day"
            Button(restDayAction) {
                do {
                    try store.setRestDay(!store.plan.isRestDay(on: selectedDate), on: selectedDate)
                } catch WeeklyWorkoutPlanStore.Failure.dayHasWorkouts {
                    errorMessage = String(localized: "Remove planned workouts before setting a rest day.")
                } catch {
                    errorMessage = String(localized: "Please try again.")
                }
            }
            .accessibilityIdentifier("weekly-plan-rest-toggle")

            Text("Add a workout").font(.headline)
            ForEach(WorkoutMenuRoutine.catalog) { routine in
                Button {
                    perform { _ = try store.add(routine, on: selectedDate) }
                } label: {
                    Label("\(routine.title) · \(routine.minutes) min", systemImage: "plus.circle")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .accessibilityIdentifier("weekly-plan-routine-\(routine.rawValue)")
            }
            ForEach(templates) { template in
                Button { assignTemplate(template.id, on: selectedDate) } label: {
                    Label(template.name, systemImage: "plus.circle")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .draggable(template.id.uuidString)
                .accessibilityIdentifier("weekly-plan-template-\(template.id.uuidString)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func actualWorkouts(_ index: WorkoutCalendarActuals.Index) -> some View {
        WorkoutCalendarActualsView(selectedDate: selectedDate, plan: store.plan, index: index,
                                   errorMessage: actuals.errorMessage, isLoading: actuals.isLoading)
    }

    private func startTemplate(_ template: WorkoutTemplate, entryID: UUID) {
        if let onStartPlannedTemplate { onStartPlannedTemplate(template, entryID) }
        else { onStartTemplate(template) }
    }

    private func assignTemplate(_ id: UUID, on date: Date) {
        perform { try store.assignTemplate(id, on: date) }
    }

    private func perform(_ action: () throws -> Void) {
        do { try action() }
        catch { errorMessage = String(localized: "Please try again.") }
    }

}

/// Load the visible period and the selected plan's explicitly linked records, even across midnight.
private struct WorkoutCalendarRecords<Content: View>: View {
    @Query private var records: [ExerciseRecord]
    let content: ([ExerciseRecord]) -> Content

    init(interval: DateInterval, linkedIDs: [UUID], @ViewBuilder content: @escaping ([ExerciseRecord]) -> Content) {
        let start = interval.start
        let end = interval.end
        _records = Query(filter: #Predicate<ExerciseRecord> { record in
            (record.date >= start && record.date < end) || linkedIDs.contains(record.id)
        })
        self.content = content
    }

    var body: some View { content(records) }
}

private struct CalendarRefresh: Hashable {
    let period: DateInterval
    let unresolved: Set<UUID>
    let signal: Int
    let active: Bool
}

extension EnvironmentValues {
    @Entry var workoutCalendarRefreshSignal = 0
}
