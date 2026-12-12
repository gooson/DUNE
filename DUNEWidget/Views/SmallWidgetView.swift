import SwiftUI

struct SmallWidgetView: View {
    let entry: WellnessDashboardEntry

    private var focus: WidgetMetric? {
        entry.metrics.first { $0.kind == entry.focusKind }
    }

    var body: some View {
        Group {
            if let focus {
                VStack(alignment: .leading, spacing: 0) {
                    WidgetArtHeader(
                        title: entry.isFocusCurrent ? WidgetMetricText.today.uppercased() : String(localized: "LAST RECORD"),
                        date: entry.metricDate(focus.kind)
                    )
                    VStack(alignment: .leading, spacing: 3) {
                        Spacer(minLength: 0)
                        Text(focus.title)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(WidgetDS.Color.ink)
                        WidgetScoreNumber(score: focus.score, size: 45)
                        Text(focus.statusLabel)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(focus.focusStatusColor)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if let recordedAt = entry.metricDate(focus.kind) {
                            Text(recordedAt, format: .dateTime.month().day().hour().minute())
                                .font(.caption2)
                                .foregroundStyle(WidgetDS.Color.mutedInk)
                                .lineLimit(1)
                        } else {
                            Text(WidgetMetricText.recordTimeUnavailable)
                                .font(.caption2)
                                .foregroundStyle(WidgetDS.Color.mutedInk)
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 11)
                    .privacySensitive()
                    .accessibilityIdentifier(WidgetSurfaceAccessibility.scoredLaneID(for: .small))
                    .accessibilityLabel("\(entry.isFocusCurrent ? WidgetMetricText.today : WidgetMetricText.lastRecord), \(focus.title), \(focus.scoreText) \(WidgetMetricText.points), \(focus.statusLabel), \(WidgetMetricText.recordedOn(entry.metricDate(focus.kind)))")
                }
                .background(WidgetDS.Color.paper)
                .widgetURL(WidgetLinkDestination.score(focus.kind, week: false).url)
            } else {
                WidgetScoreEmptyView(
                    family: .small,
                    title: WidgetMetricText.today.uppercased(),
                    headline: String(localized: "No score yet"),
                    caption: String(localized: "Check your first record in DUNE.")
                )
            }
        }
        .duneWidgetSurface()
        .accessibilityIdentifier(WidgetSurfaceAccessibility.rootID(for: .small))
    }
}
