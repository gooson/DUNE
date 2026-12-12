import SwiftData
import SwiftUI

struct WeeklyWorkoutPlanView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.workoutCalendarRefreshSignal) private var refreshSignal
    @Environment(\.calendar) private var calendar
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Query(sort: \WorkoutTemplate.name) private var templates: [WorkoutTemplate]
    @Query private var exerciseNotes: [ExerciseNoteRecord]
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
            selectedDate: $selectedDate, interval: period, showsMonth: $showsMonth, calendar: calendar,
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
        .background { DetailWaveBackground().opacity(0.65) }
        .navigationTitle("Workout Calendar")
        .navigationBarTitleDisplayMode(.inline)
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
    }

    @ViewBuilder
    private func dayStatus(_ entries: [WeeklyWorkoutPlan.Entry], hasRecords: Bool) -> some View {
        if entries.contains(where: { !$0.isRestDay && !$0.isCompleted }) {
            Label("Planned", systemImage: "circle")
        }
        if entries.contains(where: \.isCompleted) || hasRecords {
            Label("Completed", systemImage: "checkmark.circle.fill")
        }
        if entries.contains(where: \.isRestDay) {
            Label("Rest Day", systemImage: "moon.fill")
        }
    }

    private func dayDetails(_ index: WorkoutCalendarActuals.Index) -> some View {
        let entries = store.plan.items(on: selectedDate, calendar: calendar)
        let hasRecords = index.dates.contains(calendar.startOfDay(for: selectedDate))
        let latestNotesByID = exerciseNotes.reduce(into: [String: ExerciseNoteRecord]()) { latest, note in
            guard let current = latest[note.exerciseDefinitionID] else {
                latest[note.exerciseDefinitionID] = note
                return
            }
            if current.updatedAt < note.updatedAt
                || (current.updatedAt == note.updatedAt && current.id.uuidString < note.id.uuidString) {
                latest[note.exerciseDefinitionID] = note
            }
        }

        return VStack(alignment: .leading, spacing: DS.Spacing.md) {
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    Text(selectedDate.formatted(date: .complete, time: .omitted))
                        .font(.title3.weight(.bold))
                        .accessibilityIdentifier("calendar-selected-date")
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: DS.Spacing.sm) {
                            dayStatus(entries, hasRecords: hasRecords)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                            dayStatus(entries, hasRecords: hasRecords)
                        }
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(DS.Color.activity)
                    .labelStyle(.titleAndIcon)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if entries.isEmpty {
                Text("No workout planned yet.").foregroundStyle(.secondary)
            }
            ForEach(entries) { entry in
                let template = templates.first { $0.id == entry.templateID }
                let row = WorkoutCalendarEntryRow(entry: entry, date: selectedDate, template: template,
                                                  readiness: readiness, onStartTemplate: startTemplate,
                                                  onStartRoutine: onStartRoutine) {
                    WorkoutCalendarLinkedDetailsView(entry: entry, index: index)
                } actualWorkouts: {
                    actualWorkouts(index)
                }
                StandardCard { row }
                if !entry.isRestDay {
                    if !entry.isCompleted {
                        if let routine = entry.routine, let onStartRoutine {
                            plannedExerciseNotes(for: routine.exerciseIDs, latestNotesByID: latestNotesByID,
                                                 onStart: { onStartRoutine(routine, entry.id) },
                                                 routinePreparation: { row.routinePreparation(routine, onStart: onStartRoutine) })
                        } else if let template {
                            plannedExerciseNotes(for: template.exerciseEntries.map(\.exerciseDefinitionID),
                                                 latestNotesByID: latestNotesByID,
                                                 onStart: { startTemplate(template, entryID: entry.id) })
                        }
                    }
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

    @ViewBuilder
    private func plannedExerciseNotes(
        for exerciseIDs: [String],
        latestNotesByID: [String: ExerciseNoteRecord],
        onStart: @escaping () -> Void,
        routinePreparation: (() -> WorkoutReadyView)? = nil
    ) -> some View {
        let orderedIDs = exerciseIDs.reduce(into: [String]()) { ids, id in
            if !ids.contains(id) { ids.append(id) }
        }
        if !orderedIDs.isEmpty {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text("Planned Exercises").font(.subheadline.weight(.semibold))
                ForEach(orderedIDs, id: \.self) { exerciseID in
                    if let exercise = ExerciseLibraryService.shared.exercise(byID: exerciseID) {
                        let note = latestNotesByID[exerciseID]
                        NavigationLink {
                            PlannedExerciseNoteDetailView(
                                exercise: exercise, onStart: onStart, routinePreparation: routinePreparation
                            )
                        } label: {
                            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                                Text(exercise.localizedName).font(.subheadline.weight(.medium))
                                if let note, !note.text.isEmpty {
                                    Text(note.text).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .accessibilityIdentifier("weekly-plan-exercise-detail-\(exerciseID)")
                    }
                }
            }
            .padding(.vertical, DS.Spacing.sm)
        }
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

private struct PlannedExerciseNoteDetailView: View {
    let exercise: ExerciseDefinition
    let onStart: () -> Void
    let routinePreparation: (() -> WorkoutReadyView)?

    @Environment(\.modelContext) private var modelContext
    @State private var previous: ExerciseRecord?
    @State private var loadError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                WorkoutNoteSection(exerciseID: exercise.id)
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    Text("Previous Workout").font(.headline)
                    if let previous {
                        Text(previous.date.formatted(date: .abbreviated, time: .shortened))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        WorkoutCompletedSetsSection(sets: previous.completedSets)
                    } else {
                        Text("No previous sets for this exercise")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("planned-exercise-previous-workout")
                if let routinePreparation {
                    NavigationLink {
                        routinePreparation()
                    } label: {
                        Text("Prepare Workout")
                    }
                    .accessibilityIdentifier("planned-exercise-prepare")
                } else {
                    Button("Start Planned Workout", action: onStart)
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("planned-exercise-start")
                }
            }
            .padding(DS.Spacing.lg)
        }
        .background { DetailWaveBackground() }
        .englishNavigationTitle(exercise.name)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: exercise.id) { loadPrevious() }
        .alert("Could not load the previous workout", isPresented: Binding(
            get: { loadError != nil }, set: { if !$0 { loadError = nil } }
        )) { Button("OK") { loadError = nil } } message: { Text(loadError ?? "") }
    }

    private func loadPrevious() {
        do {
            let exerciseID = exercise.id
            var query = FetchDescriptor<ExerciseRecord>(
                predicate: #Predicate { $0.exerciseDefinitionID == exerciseID },
                sortBy: [SortDescriptor(\.date, order: .reverse)]
            )
            query.fetchLimit = 1
            previous = try modelContext.fetch(query).first
        } catch { loadError = error.localizedDescription }
    }
}
