import SwiftUI

/// A plan item for the selected calendar day. Recorded workouts are rendered by the parent.
struct WorkoutCalendarEntryRow<History: View, Actuals: View>: View {
    let entry: WeeklyWorkoutPlan.Entry
    let date: Date
    let template: WorkoutTemplate?
    let readiness: TrainingReadiness?
    let onStartTemplate: (WorkoutTemplate, UUID) -> Void
    let onStartRoutine: ((WorkoutMenuRoutine, UUID) -> Void)?
    @ViewBuilder let completedHistory: () -> History
    @ViewBuilder let actualWorkouts: () -> Actuals

    private var title: String {
        WorkoutCalendarPrescription.title(for: entry, template: template)
    }

    private var currentReadiness: TrainingReadiness? {
        guard Calendar.current.isDateInToday(date), let readiness,
              Calendar.current.isDateInToday(readiness.evaluationDate),
              readiness.measurementDates != nil, !readiness.isCalibrating else { return nil }
        return readiness
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            if entry.isCompleted {
                NavigationLink {
                    completedHistory()
                } label: {
                    heading(systemImage: "checkmark.circle.fill")
                }
                .accessibilityIdentifier("workout-calendar-completed-\(entry.id)")
            } else {
                NavigationLink {
                    detail
                } label: {
                    heading(systemImage: entry.isRestDay ? "moon.zzz" : "list.clipboard")
                }
                .accessibilityIdentifier("workout-calendar-entry-detail-\(entry.id)")

                if entry.routine == nil, let template {
                    Button {
                        onStartTemplate(template, entry.id)
                    } label: {
                        // Existing W15 tests and users start an assigned template from this button.
                        Label { Text("Start Workout") } icon: { Image(systemName: "play.fill") }
                            .accessibilityLabel(Text("Start Workout") + Text(verbatim: " · " + template.name))
                    }
                    .accessibilityIdentifier("weekly-plan-selected-template")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func heading(systemImage: String) -> some View {
        HStack(alignment: .top, spacing: DS.Spacing.sm) {
            Image(systemName: systemImage)
                .foregroundStyle(DS.Color.activity)
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(title).font(.headline)
                if !entry.isRestDay {
                    Text(entry.isCompleted ? LocalizedStringKey("Completed") : LocalizedStringKey("Planned"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var detail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Text(date.formatted(date: .complete, time: .omitted))
                    .font(.headline)

                if entry.isRestDay {
                    Text("Workouts recorded on this rest day still appear in the calendar.")
                        .foregroundStyle(.secondary)
                    actualWorkouts()
                } else {
                    WorkoutCalendarPrescription(entry: entry, template: template)
                }

                if let currentReadiness, entry.routine != nil {
                    LabeledContent("Readiness", value: currentReadiness.narrativeMessage)
                }

                if entry.routine != nil || template != nil {
                    Text("A workout saved from this plan is linked to this date.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let routine = entry.routine, let onStartRoutine {
                    NavigationLink {
                        routinePreparation(routine, onStart: onStartRoutine)
                    } label: {
                        Label("Prepare Workout", systemImage: "play.fill")
                    }
                    .accessibilityIdentifier("weekly-plan-start-\(entry.id)")
                } else if let template {
                    Button("Start Workout") { onStartTemplate(template, entry.id) }
                }
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(title)
    }

    func routinePreparation(
        _ routine: WorkoutMenuRoutine,
        onStart: @escaping (WorkoutMenuRoutine, UUID) -> Void
    ) -> WorkoutReadyView {
        WorkoutReadyView(routine: routine, readiness: currentReadiness, planEntryID: entry.id) { selected, _ in
            onStart(selected, entry.id)
        }
    }
}

/// Read-only prescription shared by the training calendar and Today.
struct WorkoutCalendarPrescription: View {
    let entry: WeeklyWorkoutPlan.Entry
    let template: WorkoutTemplate?

    static func title(for entry: WeeklyWorkoutPlan.Entry, template: WorkoutTemplate?) -> String {
        if entry.isRestDay { return String(localized: "Rest day") }
        if let routine = entry.routine { return routine.title }
        return template?.name ?? String(localized: "Template unavailable")
    }

    var body: some View {
        if let routine = entry.routine {
            LabeledContent("Estimated Time", value: "\(routine.minutes) min")
            if let sets = routine.setsPerExercise {
                LabeledContent("Sets per Exercise", value: sets.formatted())
            }
            ForEach(routine.exerciseIDs, id: \.self) { id in
                if let exercise = ExerciseLibraryService.shared.exercise(byID: id) {
                    Text(exercise.localizedName)
                }
            }
        } else if let template {
            ForEach(template.exerciseEntries) { exercise in
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(exercise.exerciseName)
                        .font(.subheadline.weight(.medium))
                    if showsStrengthPrescription(for: exercise) {
                        Text("\(exercise.defaultSets) sets · \(exercise.defaultReps) reps")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        } else {
            Text("Template unavailable").foregroundStyle(.secondary)
        }
    }

    private func showsStrengthPrescription(for entry: TemplateEntry) -> Bool {
        let stored = TemplateExerciseProfile(inputTypeRaw: entry.inputTypeRaw,
                                             cardioSecondaryUnitRaw: entry.cardioSecondaryUnitRaw)
        switch stored {
        case .strengthLike: return true
        case .cardio: return false
        case .unresolved:
            return TemplateExerciseProfile(exercise: ExerciseLibraryService.shared.exercise(byID: entry.exerciseDefinitionID))
                == .strengthLike
        }
    }
}
