import SwiftData
import SwiftUI

struct WeeklyWorkoutPlanView: View {
    @Query(sort: \WorkoutTemplate.name) private var templates: [WorkoutTemplate]
    @Query(sort: \ExerciseRecord.date, order: .reverse) private var records: [ExerciseRecord]
    @Query private var exerciseNotes: [ExerciseNoteRecord]
    @State private var store = WeeklyWorkoutPlanStore.shared
    @State private var selectedDate = Date()
    @State private var errorMessage: String?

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

    private var days: [Date] {
        let calendar = Calendar.current
        let start = calendar.dateInterval(of: .weekOfYear, for: selectedDate)?.start ?? selectedDate
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    var body: some View {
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

        return AdaptivePaneView {
            ScrollView {
                VStack(spacing: DS.Spacing.md) {
                    HStack {
                        Button { shiftWeek(-1) } label: { Image(systemName: "chevron.left").frame(minWidth: 44, minHeight: 44) }
                            .accessibilityLabel("Previous Week")
                        Spacer()
                        Text(selectedDate.formatted(.dateTime.year().month())).font(.headline)
                        Spacer()
                        Button { shiftWeek(1) } label: { Image(systemName: "chevron.right").frame(minWidth: 44, minHeight: 44) }
                            .accessibilityLabel("Next Week")
                    }
                    ForEach(days, id: \.self) { day in
                        Button { selectedDate = day } label: {
                            HStack {
                                Text(day.formatted(.dateTime.weekday().day()))
                                Spacer()
                                Text(summary(on: day))
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.trailing)
                            }
                            .padding(DS.Spacing.md)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Calendar.current.isDate(day, inSameDayAs: selectedDate) ? DS.Color.activity.opacity(0.15) : .clear,
                                        in: RoundedRectangle(cornerRadius: DS.Radius.sm))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("weekly-plan-day-\(WeeklyWorkoutPlan.dayKey(day, calendar: .current))")
                        .dropDestination(for: String.self) { items, _ in
                            guard let text = items.first, let id = UUID(uuidString: text),
                                  templates.contains(where: { $0.id == id }) else { return false }
                            assignTemplate(id, on: day)
                            return true
                        }
                    }
                }
                .padding(DS.Spacing.lg)
            }
        } secondary: {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    Text(selectedDate.formatted(date: .complete, time: .omitted)).font(.headline)
                    let entries = store.plan.items(on: selectedDate)
                    if entries.isEmpty {
                        Text("No workout planned yet.").foregroundStyle(.secondary)
                    }
                    ForEach(entries) { entry in
                        if entry.isRestDay {
                            Label("Rest day", systemImage: "moon.zzz")
                        } else if let routine = entry.routine {
                            HStack {
                                Text(routine.title)
                                Spacer()
                                if entry.isCompleted { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                            }
                            if let onStartRoutine, !entry.isCompleted {
                                plannedExerciseNotes(
                                    for: routine.exerciseIDs,
                                    latestNotesByID: latestNotesByID,
                                    onStart: { onStartRoutine(routine, entry.id) },
                                    routinePreparation: { plannedRoutinePreparation(routine, entryID: entry.id, onStart: onStartRoutine) }
                                )
                                NavigationLink {
                                    plannedRoutinePreparation(routine, entryID: entry.id, onStart: onStartRoutine)
                                } label: {
                                    Label("Prepare Workout", systemImage: "play.fill")
                                }
                                    .accessibilityIdentifier("weekly-plan-start-\(entry.id)")
                            } else if entry.isCompleted {
                                NavigationLink("View Completed Workout") { completedHistory(for: entry) }
                            }
                        } else if let id = entry.templateID {
                            if let template = templates.first(where: { $0.id == id }) {
                                if entry.isCompleted {
                                    NavigationLink { completedHistory(for: entry) } label: {
                                        Label(template.name, systemImage: "checkmark.circle.fill")
                                    }
                                    .accessibilityIdentifier("weekly-plan-selected-template")
                                } else {
                                    plannedExerciseNotes(for: template.exerciseEntries.map(\.exerciseDefinitionID),
                                                         latestNotesByID: latestNotesByID, onStart: {
                                        if let onStartPlannedTemplate { onStartPlannedTemplate(template, entry.id) }
                                        else { onStartTemplate(template) }
                                    })
                                    Button {
                                        if let onStartPlannedTemplate {
                                            onStartPlannedTemplate(template, entry.id)
                                        } else {
                                            onStartTemplate(template)
                                        }
                                    } label: {
                                        Label(template.name, systemImage: "play.fill")
                                    }
                                    .accessibilityIdentifier("weekly-plan-selected-template")
                                }
                            } else if entry.isCompleted {
                                NavigationLink { completedHistory(for: entry) } label: {
                                    Label("Template unavailable", systemImage: "checkmark.circle.fill")
                                }
                            } else {
                                Text("Template unavailable").foregroundStyle(.secondary)
                            }
                        }
                        if !entry.isRestDay {
                            Button("Remove from Plan", role: .destructive) { perform { try store.remove(entry.id) } }
                                .accessibilityIdentifier("weekly-plan-remove")
                        }
                    }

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
                .padding(DS.Spacing.lg)
            }
            .accessibilityIdentifier("weekly-plan-template-list")
        }
        .background { DetailWaveBackground().opacity(0.65) }
        .navigationTitle("Weekly Workout Plan")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Could not save the plan", isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: { Text(errorMessage ?? "Please try again.") }
        .accessibilityIdentifier("weekly-workout-plan")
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

    private func plannedRoutinePreparation(
        _ routine: WorkoutMenuRoutine,
        entryID: UUID,
        onStart: @escaping (WorkoutMenuRoutine, UUID) -> Void
    ) -> WorkoutReadyView {
        WorkoutReadyView(routine: routine, readiness: readiness, planEntryID: entryID) { selected, _ in
            onStart(selected, entryID)
        }
    }

    private func summary(on date: Date) -> String {
        let entries = store.plan.items(on: date)
        if store.plan.isRestDay(on: date) { return String(localized: "Rest Day") }
        if entries.isEmpty { return String(localized: "Unplanned") }
        return entries.map { entry in
            if let routine = entry.routine { return routine.title }
            return templates.first(where: { $0.id == entry.templateID })?.name ?? String(localized: "Template unavailable")
        }.joined(separator: " · ")
    }

    private func completedHistory(for entry: WeeklyWorkoutPlan.Entry) -> some View {
        let ids = Set(entry.completedRecordIDs)
        return ScrollView {
            ExerciseListSection(workouts: [], exerciseRecords: records.filter { ids.contains($0.id) },
                                limit: 20, showsSeeAllButton: false, rowStyle: .full,
                                preferLocalMetricRecords: true)
                .padding()
        }
        .navigationTitle("Completed Workouts")
    }

    private func assignTemplate(_ id: UUID, on date: Date) {
        perform { try store.assignTemplate(id, on: date) }
    }

    private func perform(_ action: () throws -> Void) {
        do { try action() }
        catch { errorMessage = String(localized: "Please try again.") }
    }

    private func shiftWeek(_ offset: Int) {
        if let date = Calendar.current.date(byAdding: .weekOfYear, value: offset, to: selectedDate) { selectedDate = date }
    }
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
