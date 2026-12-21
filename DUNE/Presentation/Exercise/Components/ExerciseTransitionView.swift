import SwiftUI

/// Full-screen interstitial shown between exercises in a template workout.
/// Displays the upcoming exercise's info and auto-advances after a countdown.
struct ExerciseTransitionView: View {
    let exercise: ExerciseDefinition
    let entry: TemplateEntry
    let exerciseNumber: Int
    let totalExercises: Int
    let onStart: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var countdown = 5
    @State private var didStart = false

    var body: some View {
        VStack(spacing: DS.Spacing.xxl) {
            Spacer()

            // Progress label
            Text("EXERCISE \(exerciseNumber) OF \(totalExercises)")
                .font(.caption.weight(.bold))
                .foregroundStyle(DS.Color.textSecondary)
                .tracking(2)

            // Exercise icon
            WorkoutSymbolView(symbol: exercise.workoutSymbol, size: 48)
                .foregroundStyle(exercise.resolvedActivityType.color)
                .frame(width: 80, height: 80)
                .background(
                    exercise.resolvedActivityType.color.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: DS.Radius.lg)
                )

            // Exercise name + category
            VStack(spacing: DS.Spacing.xs) {
                Text(exercise.localizedName)
                    .font(.title.weight(.bold))
                    .multilineTextAlignment(.center)

                Text(exercise.categoryDisplayName)
                    .font(.subheadline)
                    .foregroundStyle(DS.Color.textSecondary)
            }

            // Template defaults
            templateDefaultsRow
            WorkoutNoteSection(exerciseID: exercise.id)
                .padding(.horizontal, DS.Spacing.lg)

            Spacer()

            // Start button with countdown
            Button {
                guard !didStart else { return }
                didStart = true
                onStart()
            } label: {
                HStack(spacing: DS.Spacing.sm) {
                    Image(systemName: "play.fill")
                    if countdown > 0 {
                        Text("Start (\(countdown))")
                            .contentTransition(.numericText())
                    } else {
                        Text("Start")
                    }
                }
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            .foregroundStyle(DS.Color.onActivity)
            .tint(DS.Color.activity)
            .accessibilityIdentifier("template-workout-transition-start")
            .padding(.horizontal, DS.Spacing.lg)
            .padding(.bottom, DS.Spacing.xl)
        }
        .accessibilityIdentifier("template-workout-transition-screen")
        .background { DetailWaveBackground() }
        .task {
            for tick in stride(from: 4, through: 0, by: -1) {
                do {
                    try await Task.sleep(for: .seconds(1))
                } catch { return }
                guard !Task.isCancelled, !didStart else { return }
                withAnimation { countdown = tick }
            }
            guard !Task.isCancelled, !didStart else { return }
            didStart = true
            onStart()
        }
    }

    // MARK: - Template Defaults

    private var templateDefaultsRow: some View {
        let profile = TemplateExerciseProfile(exercise: exercise)

        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.sm))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.lg))
        return layout {
            if profile.showsStrengthDefaultsEditor {
                Label("\(entry.defaultSets) sets", systemImage: "list.number")
                Label("\(entry.defaultReps) reps", systemImage: "repeat")
                if let weight = entry.defaultWeightKg, weight > 0 {
                    Label("\(Int(weight)) kg", systemImage: "scalemass")
                }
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
        .frame(maxWidth: .infinity, alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .center)
        .padding(.horizontal, dynamicTypeSize.isAccessibilitySize ? DS.Spacing.lg : 0)
    }
}
