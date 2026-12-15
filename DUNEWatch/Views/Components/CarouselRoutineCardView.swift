import SwiftUI

/// Fullscreen routine card for the carousel home.
/// Displays exercise icon strip + routine name + meta info (exercises · sets · ~time).
struct CarouselRoutineCardView: View {
    let name: String
    let entries: [TemplateEntry]
    let compact: Bool

    @Environment(\.appTheme) private var theme
    @Environment(WatchConnectivityManager.self) private var connectivity

    private var metaLabel: String {
        routineMetaLabel(
            entries: entries,
            exerciseLibraryByID: connectivity.exerciseLibraryByID,
            globalRestSeconds: connectivity.globalRestSeconds
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? DS.Spacing.xs : DS.Spacing.sm) {
            Text("ROUTINE")
                .font(DS.Typography.metricLabel)
                .foregroundStyle(theme.accentColor)

            VStack(alignment: .leading, spacing: compact ? DS.Spacing.xs : DS.Spacing.sm) {
                HStack(spacing: DS.Spacing.md) {
                    if let first = entries.first {
                        WorkoutExerciseIcon(
                            exerciseID: first.exerciseDefinitionID,
                            name: first.exerciseName,
                            inputType: connectivity.exerciseInfo(for: first.exerciseDefinitionID)?.inputType ?? first.inputTypeRaw,
                            equipment: first.equipment,
                            size: compact ? 26 : 32
                        )
                        .padding(DS.Spacing.xs)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: DS.Radius.sm))
                    }
                    Text(name)
                        .font(DS.Typography.exerciseName)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Text(metaLabel)
                    .font(DS.Typography.metricLabel)
                    .foregroundStyle(.secondary)
                    .lineLimit(compact ? 1 : 2)
                    .minimumScaleFactor(compact ? 0.8 : 1)

                if let first = entries.first {
                    Divider()
                    Text(first.exerciseName)
                        .font(DS.Typography.tileSubtitle)
                        .lineLimit(1)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(compact ? DS.Spacing.sm : DS.Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.lg))

        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
