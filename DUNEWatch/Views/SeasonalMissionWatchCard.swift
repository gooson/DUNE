import SwiftUI
import WatchKit

/// A single, lightweight page in the existing vertically scrolling Watch home.
struct SeasonalMissionWatchCard: View {
    let snapshot: WatchSeasonalMissionSnapshot
    let event: WatchSeasonalMissionSnapshot.Event
    let start: (() -> Void)?
    @Environment(\.appTheme) private var theme

    private var currentStatus: WatchSeasonalMissionSnapshot.Status {
        if Date() >= event.end && event.status != .earned { return .ended }
        if event.status == .upcoming && Date() >= event.start { return .checking }
        return event.status
    }

    private var statusLabel: String {
        switch currentStatus {
        case .upcoming: String(localized: "Upcoming")
        case .active: String(localized: "In Progress")
        case .checking: String(localized: "Checking Records")
        case .earned: String(localized: "Badge Earned")
        case .ended: String(localized: "Ended")
        }
    }

    private var canStart: Bool {
        snapshot.isFresh() && event.canStartWorkout && Date() >= event.start && Date() < event.end
            && (currentStatus == .active || currentStatus == .checking)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            HStack(spacing: DS.Spacing.sm) {
                medal
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text("Event Missions")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(statusLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(theme.accentColor)
                }
            }
            Text(verbatim: event.title)
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("watch-seasonal-title")
            Text(verbatim: event.requirement)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let ratio = event.progress, let value = event.currentValue, let target = event.targetValue {
                ProgressView(value: ratio)
                    .tint(theme.accentColor)
                    .accessibilityIdentifier("watch-seasonal-progress")
                Text("\(value, format: .number.precision(.fractionLength(0...1))) / \(target, format: .number.precision(.fractionLength(0...1))) \(event.unit ?? "")")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            if !snapshot.isFresh() {
                Text("Last synced \(snapshot.generatedAt, format: .relative(presentation: .named))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            if canStart {
                if let start {
                    Button(action: start) {
                        Label("Start", systemImage: "play.fill")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(theme.accentColor)
                    .background(theme.accentColor.opacity(DS.Opacity.border), in: Capsule())
                    .accessibilityIdentifier("watch-seasonal-start")
                } else {
                    NavigationLink(value: WatchRoute.quickStartAll) {
                        Label("Choose Workout", systemImage: "figure.run")
                    }
                    .accessibilityIdentifier("watch-seasonal-choose")
                }
            }
        }
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("watch-seasonal-mission")
    }

    @ViewBuilder
    private var medal: some View {
        if let data = event.artworkData, let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .accessibilityHidden(true)
        } else {
            Image(systemName: "medal.fill")
                .font(.largeTitle)
                .foregroundStyle(theme.accentColor)
                .accessibilityHidden(true)
        }
    }
}
