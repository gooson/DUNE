import SwiftUI

/// A read-only summary in the existing vertical Watch home.
struct WatchCompetitionCard: View {
    let snapshot: WatchCompetitionSnapshot
    @Environment(\.appTheme) private var theme

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Label("Workout League", systemImage: "trophy.fill")
                    .font(.headline)
                    .foregroundStyle(theme.accentColor)
                Text("Weekly Activity")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let record = snapshot.record, snapshot.isCurrent(at: context.date) {
                    Text("\(record.score) / 700")
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .monospacedDigit()
                        .accessibilityIdentifier("watch-competition-score")
                    ProgressView(value: Double(record.score), total: 700)
                        .tint(theme.accentColor)
                        .accessibilityHidden(true)
                    HStack(spacing: DS.Spacing.xs) {
                        Text("World Rank")
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                        Text(record.rank, format: .number)
                            .foregroundStyle(theme.accentColor)
                            .fontWeight(.semibold)
                            .monospacedDigit()
                            .accessibilityIdentifier("watch-competition-rank")
                    }
                    .font(.caption)
                    Text("Last synced \(record.updatedAt, format: .relative(presentation: .named))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if !snapshot.isFresh(at: context.date) {
                    Text("Open DUNE on iPhone to update.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("watch-competition-stale")
                }
            }
            .padding(.horizontal, DS.Spacing.md)
            .padding(.vertical, DS.Spacing.xs)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("watch-competition-summary")
    }
}
