import SwiftUI

struct ExerciseDetailSheet: View {
    let exercise: ExerciseDefinition
    let onSelect: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                    headerSection
                    descriptionSection
                    formCuesSection
                    targetMuscleSection
                    equipmentInfoSection
                    infoSection
                }
                .padding(.horizontal, DS.Spacing.lg)
                .padding(.bottom, DS.Spacing.xl)
            }
            .background { SheetWaveBackground().opacity(0.65) }
            .accessibilityIdentifier("exercise-detail-screen")
            .englishNavigationTitle(exercise.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .accessibilityIdentifier("exercise-detail-close")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start") {
                        dismiss()
                        onSelect()
                    }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("exercise-detail-start")
                }
            }
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    headerIcon
                    headerLabels
                }
            } else {
                HStack(spacing: DS.Spacing.md) {
                    headerIcon
                    headerLabels
                }
            }
        }
        .padding(.top, DS.Spacing.md)
    }

    private var headerIcon: some View {
        WorkoutSymbolView(symbol: exercise.workoutSymbol, size: 40)
            .foregroundStyle(exercise.resolvedActivityType.color)
            .frame(width: 64, height: 64)
            .background(DS.Color.activity.opacity(0.12), in: RoundedRectangle(cornerRadius: DS.Radius.md))
    }

    private var headerLabels: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Text(exercise.localizedName)
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text(exercise.name)
                .font(.caption)
                .foregroundStyle(DS.Color.textSecondary)
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        categoryLabel
                        equipmentLabel
                    }
                } else {
                    HStack(spacing: DS.Spacing.sm) {
                        categoryLabel
                        equipmentLabel
                    }
                }
            }
        }
    }

    private var categoryLabel: some View {
        Label(exercise.category.displayName, systemImage: categoryIcon)
            .font(.caption)
            .foregroundStyle(DS.Color.textSecondary)
    }

    private var equipmentLabel: some View {
        Label {
            Text(exercise.equipment.displayName)
        } icon: {
            exercise.equipment.svgIcon(size: 12, exerciseID: exercise.id)
        }
        .font(.caption)
        .foregroundStyle(DS.Color.textSecondary)
    }

    private var categoryIcon: String {
        switch exercise.category {
        case .strength: "figure.strengthtraining.traditional"
        case .cardio: "figure.run"
        case .hiit: "bolt.fill"
        case .flexibility: "figure.flexibility"
        case .bodyweight: "figure.core.training"
        }
    }

    // MARK: - Description

    @ViewBuilder
    private var descriptionSection: some View {
        if let desc = exercise.description ?? ExerciseDescriptions.description(for: exercise.id) {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text("About")
                    .font(.headline)
                Text(NSLocalizedString(desc, comment: "Exercise description"))
                    .font(.body)
                    .foregroundStyle(DS.Color.textSecondary)
            }
        }
    }

    // MARK: - Form Cues

    @ViewBuilder
    private var formCuesSection: some View {
        let cues = ExerciseDescriptions.formCues(for: exercise.id)
            .map { NSLocalizedString($0, comment: "Exercise form cue") }
        if !cues.isEmpty {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Text("Form Cues")
                    .font(.headline)
                ForEach(Array(cues.enumerated()), id: \.offset) { index, cue in
                    HStack(alignment: .top, spacing: DS.Spacing.sm) {
                        Text("\(index + 1)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(minWidth: 24, minHeight: 24)
                            .background(DS.Color.activity, in: Circle())
                        Text(cue)
                            .font(.subheadline)
                            .foregroundStyle(DS.Color.textSecondary)
                    }
                }
            }
        }
    }

    // MARK: - Target Muscle Map

    @ViewBuilder
    private var targetMuscleSection: some View {
        if !exercise.primaryMuscles.isEmpty || !exercise.secondaryMuscles.isEmpty {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Text("Target Muscles")
                    .font(.headline)
                ExerciseMuscleMapView(
                    primaryMuscles: exercise.primaryMuscles,
                    secondaryMuscles: exercise.secondaryMuscles
                )

                // Legend
                HStack(spacing: DS.Spacing.lg) {
                    HStack(spacing: DS.Spacing.xs) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(DS.Color.activity.opacity(0.7))
                            .frame(width: 12, height: 12)
                        Text("Primary")
                            .font(.caption2)
                            .foregroundStyle(DS.Color.textSecondary)
                    }
                    HStack(spacing: DS.Spacing.xs) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(DS.Color.activity.opacity(0.25))
                            .frame(width: 12, height: 12)
                        Text("Secondary")
                            .font(.caption2)
                            .foregroundStyle(DS.Color.textSecondary)
                    }
                }

                Text("Primary muscles are the main targets of the movement. Secondary muscles assist and are activated alongside.")
                    .font(.caption2)
                    .foregroundStyle(DS.Color.textSecondary)
            }
        }
    }

    // MARK: - Equipment Info

    private var equipmentInfoSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text("Equipment")
                .font(.headline)
            HStack(spacing: DS.Spacing.md) {
                exercise.equipment.svgIcon(size: 80, exerciseID: exercise.id)
                    .foregroundStyle(DS.Color.activity)
                    .padding(DS.Spacing.sm)
                    .background(DS.Color.activity.opacity(0.06), in: RoundedRectangle(cornerRadius: DS.Radius.md))
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(exercise.equipment.displayName)
                        .font(.subheadline.weight(.medium))
                    Text(exercise.equipment.equipmentDescription)
                        .font(.caption)
                        .foregroundStyle(DS.Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - Info

    private var infoSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text("Details")
                .font(.headline)

            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        infoItem(label: "Input", value: inputTypeLabel)
                        infoItem(label: "MET", value: exercise.metValue.formattedWithSeparator(fractionDigits: 1))
                    }
                } else {
                    HStack(spacing: DS.Spacing.lg) {
                        infoItem(label: "Input", value: inputTypeLabel)
                        infoItem(label: "MET", value: exercise.metValue.formattedWithSeparator(fractionDigits: 1))
                    }
                }
            }
        }
    }

    private func infoItem(label: LocalizedStringKey, value: String) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.tertiary)
            Text(value)
                .font(.subheadline.weight(.medium))
        }
    }

    private var inputTypeLabel: String {
        switch exercise.inputType {
        case .setsRepsWeight: String(localized: "Weight + Reps")
        case .setsReps: String(localized: "Reps Only")
        case .durationDistance: String(localized: "Duration + Distance")
        case .durationIntensity: String(localized: "Duration + Intensity")
        case .roundsBased: String(localized: "Rounds")
        }
    }
}
