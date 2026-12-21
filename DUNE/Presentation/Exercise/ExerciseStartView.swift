import SwiftUI

/// Pre-workout confirmation sheet for iPhone single exercise flow.
/// Presented as a non-dismissable bottom sheet (.large detent, no drag indicator).
/// Start button pushes into a full-screen NavigationStack for WorkoutSessionView.
struct ExerciseStartView: View {
    let exercise: ExerciseDefinition
    let templateEntry: TemplateEntry?
    let stairProgram: StairIntervalProgram?
    let onRecordSaved: ((UUID) -> Void)?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var showSession = false

    init(exercise: ExerciseDefinition, templateEntry: TemplateEntry? = nil,
         stairProgram: StairIntervalProgram? = nil, onRecordSaved: ((UUID) -> Void)? = nil) {
        self.exercise = exercise
        self.templateEntry = templateEntry
        self.stairProgram = stairProgram
        self.onRecordSaved = onRecordSaved
    }

    /// Whether this exercise should use the cardio live tracking flow.
    private var isCardioLiveTracking: Bool {
        WorkoutActivityType.resolveCardioActivity(
            from: exercise.id,
            name: exercise.name,
            inputTypeRaw: exercise.inputType.rawValue
        ) != nil
    }

    var body: some View {
        if isCardioLiveTracking {
            CardioStartSheet(exercise: exercise, stairProgram: stairProgram, onRecordSaved: onRecordSaved)
        } else {
            strengthFlow
        }
    }

    private var strengthFlow: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                        exerciseInfoCard
                        WorkoutNoteSection(exerciseID: exercise.id)
                        muscleSection
                        detailRow
                    }
                    .padding(.horizontal, DS.Spacing.lg)
                    .padding(.top, DS.Spacing.lg)
                    .padding(.bottom, 100)
                }
                .accessibilityIdentifier("exercise-start-screen")

                startButton
            }
            .background { SheetWaveBackground() }
            .englishNavigationTitle(exercise.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .navigationDestination(isPresented: $showSession) {
                WorkoutHealthAccessGate(workoutName: exercise.localizedName) {
                    WorkoutSessionView(
                        exercise: exercise,
                        defaultSetCount: templateEntry?.defaultSets,
                        templateEntry: templateEntry,
                        onRecordSaved: onRecordSaved,
                        onWorkoutFinished: { dismiss() }
                    )
                }
            }
        }
    }

    // MARK: - Exercise Info Card

    private var exerciseInfoCard: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.md))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.md))

        return layout {
            WorkoutSymbolView(symbol: exercise.workoutSymbol, size: 36)
                .foregroundStyle(exercise.resolvedActivityType.color)
                .frame(width: 60, height: 60)
                .background(DS.Color.activity.opacity(0.12), in: RoundedRectangle(cornerRadius: DS.Radius.md))

            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(exercise.localizedName)
                    .font(.title2.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)

                Text(exercise.categoryDisplayName)
                    .font(.subheadline)
                    .foregroundStyle(DS.Color.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Muscles

    private var muscleSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            if !exercise.primaryMuscles.isEmpty {
                Text("Primary Muscles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(DS.Color.textSecondary)

                FlowLayout(spacing: DS.Spacing.xs) {
                    ForEach(exercise.primaryMuscles, id: \.self) { muscle in
                        Text(muscle.displayName)
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, DS.Spacing.sm)
                            .padding(.vertical, DS.Spacing.xxs)
                            .background(DS.Color.activity.opacity(0.15), in: Capsule())
                            .foregroundStyle(DS.Color.activity)
                    }
                }
            }

            if !exercise.secondaryMuscles.isEmpty {
                Text("Secondary Muscles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(DS.Color.textSecondary)
                    .padding(.top, DS.Spacing.xs)

                FlowLayout(spacing: DS.Spacing.xs) {
                    ForEach(exercise.secondaryMuscles, id: \.self) { muscle in
                        Text(muscle.displayName)
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, DS.Spacing.sm)
                            .padding(.vertical, DS.Spacing.xxs)
                            .background(Color.secondary.opacity(0.12), in: Capsule())
                            .foregroundStyle(DS.Color.textSecondary)
                    }
                }
            }
        }
    }

    // MARK: - Detail Row

    private var detailRow: some View {
        let profile = TemplateExerciseProfile(exercise: exercise)

        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.sm))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.lg))

        return layout {
            Label {
                Text(exercise.equipment.displayName)
            } icon: {
                exercise.equipment.svgIcon(size: 14, exerciseID: exercise.id)
            }

            if profile.showsStrengthDefaultsEditor {
                Label(
                    "\((templateEntry?.defaultSets ?? WorkoutDefaults.setCount).formattedWithSeparator) sets",
                    systemImage: "list.number"
                )
            } else {
                Label { Text(profile.primarySummaryLabel) } icon: {
                    WorkoutSymbolView(symbol: exercise.workoutSymbol, size: 16)
                }
                if let secondary = profile.secondarySummaryLabel {
                    Label(secondary, systemImage: "ruler")
                }
            }
        }
        .font(.subheadline)
        .foregroundStyle(DS.Color.textSecondary)
    }

    // MARK: - Start Button (non-distance exercises)

    private var startButton: some View {
        VStack(spacing: 0) {
            Divider()
            Button {
                showSession = true
            } label: {
                HStack {
                    Image(systemName: "play.fill")
                    Text("Start Workout")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            .foregroundStyle(DS.Color.onActivity)
            .tint(DS.Color.activity)
            .accessibilityIdentifier("exercise-start-button")
            .padding(.horizontal, DS.Spacing.lg)
            .padding(.vertical, DS.Spacing.md)
        }
        .background(.ultraThinMaterial)
    }

}
