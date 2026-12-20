import SwiftUI
import WatchKit

/// A single, lightweight page in the existing vertically scrolling Watch home.
struct SeasonalMissionWatchCard: View {
    let snapshot: WatchSeasonalMissionSnapshot
    let event: WatchSeasonalMissionSnapshot.Event
    let start: (() -> Void)?
    @Environment(\.appTheme) private var theme

    private func currentStatus(at date: Date) -> WatchSeasonalMissionSnapshot.Status {
        if date >= event.end && event.status != .earned { return .ended }
        if event.status == .upcoming && date >= event.start { return .checking }
        return event.status
    }

    private func statusLabel(at date: Date) -> String {
        let status = currentStatus(at: date)
        if !snapshot.isFresh(at: date), status != .earned, status != .ended {
            return String(localized: "Update Needed")
        }
        return switch status {
        case .upcoming: String(localized: "Upcoming")
        case .active: String(localized: "In Progress")
        case .checking: String(localized: "Checking Records")
        case .earned: String(localized: "Badge Earned")
        case .ended: String(localized: "Ended")
        }
    }

    private func canStart(at date: Date) -> Bool {
        snapshot.isFresh(at: date) && event.canStartWorkout && date >= event.start && date < event.end
            && (currentStatus(at: date) == .active || currentStatus(at: date) == .checking)
    }

    var body: some View {
        TimelineView(.periodic(from: snapshot.generatedAt, by: 30)) { context in
            content(at: context.date)
        }
    }

    private func content(at date: Date) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            HStack(spacing: DS.Spacing.sm) {
                medal
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text("Event Missions")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(statusLabel(at: date))
                        .accessibilityIdentifier("watch-seasonal-status")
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
            if !snapshot.isFresh(at: date) {
                Text("Last synced \(snapshot.generatedAt, format: .relative(presentation: .named))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text("Open DUNE on iPhone to update.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("watch-seasonal-stale")
            }
            if event.canStartWorkout, currentStatus(at: date) != .earned, currentStatus(at: date) != .ended {
                if let start {
                    Button {
                        guard canStart(at: Date()) else { return }
                        start()
                    } label: {
                        Label("Start", systemImage: "play.fill")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(theme.accentColor)
                    .background(theme.accentColor.opacity(DS.Opacity.border), in: Capsule())
                    .disabled(!canStart(at: date))
                    .opacity(canStart(at: date) ? 1 : 0.45)
                    .accessibilityIdentifier("watch-seasonal-start")
                } else {
                    NavigationLink(value: WatchRoute.quickStartAll) {
                        Label("Choose Workout", systemImage: "figure.run")
                    }
                    .disabled(!canStart(at: date))
                    .accessibilityIdentifier("watch-seasonal-choose")
                }
            }
        }
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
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
