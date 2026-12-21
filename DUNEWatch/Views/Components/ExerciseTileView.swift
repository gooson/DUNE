import SwiftUI

/// Reusable exercise tile for Watch quick-start lists.
/// Displays equipment icon (asset or SF Symbol fallback) alongside exercise name and defaults.
struct ExerciseTileView: View {
    let exercise: WatchExerciseInfo
    let subtitle: String

    /// Icon size adapts to tile context (list row vs standalone card)
    var iconSize: CGFloat = 28

    var body: some View {
        HStack(spacing: DS.Spacing.md) {
            WorkoutExerciseIcon(
                exerciseID: exercise.id,
                name: exercise.name,
                inputType: exercise.inputType,
                equipment: exercise.equipment,
                size: iconSize
            )
            .padding(DS.Spacing.xs)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: DS.Radius.sm))

            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(exercise.name)
                    .font(DS.Typography.tileTitle)
                    .lineLimit(2)

                Text(subtitle)
                    .font(DS.Typography.metricLabel)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .frame(minHeight: 44)
        .padding(.vertical, DS.Spacing.xs)
        .accessibilityElement(children: .combine)
    }
}

/// Resolves a stable exercise ID first, then uses the cardio activity or equipment fallback.
/// Resolution happens at initialization, outside scrolling view rendering.
struct WorkoutExerciseIcon: View {
    private let symbol: WorkoutSymbol
    private let size: CGFloat
    @Environment(\.appTheme) private var theme

    init(exerciseID: String, name: String, inputType: String?, equipment: String?, size: CGFloat) {
        let activity = WorkoutActivityType.resolveCardioActivity(
            from: exerciseID,
            name: name,
            inputTypeRaw: inputType
        )
        self.symbol = WorkoutSymbolCatalog.exercise(id: exerciseID, equipment: equipment, activity: activity)
        self.size = size
    }

    var body: some View {
        WorkoutSymbolView(symbol: symbol, size: size)
            .foregroundStyle(theme.sandColor)
    }
}
