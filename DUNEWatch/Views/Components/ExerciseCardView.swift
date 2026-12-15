import SwiftUI

/// Fullscreen exercise card with a compact identity panel and a clear preview action.
/// Display data is pre-computed by the caller; rendering does not read UserDefaults.
struct ExerciseCardView: View {
    let exercise: WatchExerciseInfo
    let sectionLabel: String
    let sectionColor: Color
    let daysAgo: String?
    let compact: Bool

    private let subtitle: String

    init(
        exercise: WatchExerciseInfo,
        sectionLabel: String,
        sectionColor: Color,
        daysAgo: String?,
        compact: Bool
    ) {
        self.exercise = exercise
        self.sectionLabel = sectionLabel
        self.sectionColor = sectionColor
        self.daysAgo = daysAgo
        self.compact = compact
        self.subtitle = exerciseSubtitle(for: exercise)
    }

    @Environment(\.appTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? DS.Spacing.xxs : DS.Spacing.sm) {
            Text(sectionLabel)
                .font(compact ? .caption2 : DS.Typography.metricLabel)
                .foregroundStyle(sectionColor)

            VStack(alignment: .leading, spacing: compact ? DS.Spacing.xxs : DS.Spacing.sm) {
                HStack(spacing: compact ? DS.Spacing.sm : DS.Spacing.md) {
                    WorkoutExerciseIcon(
                        exerciseID: exercise.id,
                        name: exercise.name,
                        inputType: exercise.inputType,
                        equipment: exercise.equipment,
                        size: compact ? 24 : 32
                    )
                    .padding(compact ? DS.Spacing.xxs : DS.Spacing.xs)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: DS.Radius.sm))

                    Text(exercise.name)
                        .font(compact ? .headline : DS.Typography.exerciseName)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Text(subtitle)
                    .font(compact ? .footnote : DS.Typography.tileSubtitle)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                if let daysAgo {
                    Text(daysAgo)
                        .font(compact ? .caption2 : DS.Typography.metricLabel)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, compact ? DS.Spacing.sm : DS.Spacing.md)
            .padding(.vertical, compact ? DS.Spacing.xs : DS.Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.lg))

        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
