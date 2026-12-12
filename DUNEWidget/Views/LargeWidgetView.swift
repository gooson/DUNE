import SwiftUI

struct LargeWidgetView: View {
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
                        date: entry.metricDate(focus.kind),
                        height: 66
                    )
                    Link(destination: WidgetLinkDestination.score(focus.kind, week: false).url) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(focus.title)
                                    .font(.headline)
                                Text(focus.statusLabel)
                                    .font(.subheadline)
                                    .foregroundStyle(focus.focusStatusColor)
                            }
                            Spacer()
                            WidgetScoreNumber(score: focus.score, size: 58)
                        }
                        .foregroundStyle(WidgetDS.Color.ink)
                        .frame(maxWidth: .infinity, minHeight: 100)
                        .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier(WidgetSurfaceAccessibility.summaryID(for: .large))
                    .accessibilityLabel("\(entry.isFocusCurrent ? WidgetMetricText.today : WidgetMetricText.lastRecord), \(focus.title), \(focus.scoreText) \(WidgetMetricText.points), \(focus.statusLabel), \(WidgetMetricText.recordedOn(entry.metricDate(focus.kind)))")
                    .padding(.horizontal, 16)
                    VStack(spacing: 8) {
                        ForEach(entry.metrics.filter { $0.kind != focus.kind }) { metric in
                            Link(destination: WidgetLinkDestination.score(metric.kind, week: false).url) {
                                HStack(spacing: 10) {
                                    Text(metric.title)
                                        .font(.subheadline.weight(.semibold))
                                    Spacer()
                                    if let recordedAt = entry.metricDate(metric.kind) {
                                        Text(recordedAt, format: .dateTime.month().day())
                                            .font(.caption)
                                            .foregroundStyle(WidgetDS.Color.mutedInk)
                                    }
                                    Text(metric.scoreText)
                                        .font(.title3.bold().monospacedDigit())
                                    Image(systemName: "arrow.up.right")
                                        .font(.caption2)
                                }
                                .foregroundStyle(WidgetDS.Color.ink)
                                .padding(12)
                                .background(
                                    WidgetDS.isDesertWarm ? WidgetDS.Color.warmTile : WidgetDS.themeAccent.opacity(0.09),
                                    in: RoundedRectangle(cornerRadius: 12)
                                )
                                .contentShape(Rectangle())
                            }
                            .accessibilityIdentifier(WidgetSurfaceAccessibility.metricID(metric.kind, family: .large))
                            .accessibilityLabel("\(metric.title), \(metric.scoreText) \(WidgetMetricText.points), \(WidgetMetricText.recordedOn(entry.metricDate(metric.kind)))")
                        }
                    }
                    .accessibilityIdentifier(WidgetSurfaceAccessibility.scoredLaneID(for: .large))
                    .padding(.horizontal, 16)
                    Spacer(minLength: 0)
                    HStack {
                        if let recordedAt = entry.metricDate(focus.kind) {
                            Text(recordedAt, format: .dateTime.month().day().hour().minute())
                                .accessibilityIdentifier(WidgetSurfaceAccessibility.updatedAtID(for: .large))
                        } else {
                            Text(WidgetMetricText.recordTimeUnavailable)
                                .accessibilityIdentifier(WidgetSurfaceAccessibility.updatedAtID(for: .large))
                        }
                        Spacer()
                        Text(WidgetMetricText.openDune)
                        Image(systemName: "arrow.up.right")
                    }
                    .font(.caption)
                    .foregroundStyle(WidgetDS.Color.mutedInk)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 14)
                    .accessibilityIdentifier(WidgetSurfaceAccessibility.footerID(for: .large))
                }
                .background(WidgetDS.Color.paper)
                .privacySensitive()
                .widgetURL(WidgetLinkDestination.score(focus.kind, week: false).url)
            } else {
                WidgetScoreEmptyView(
                    family: .large,
                    title: WidgetMetricText.today.uppercased(),
                    headline: String(localized: "No score yet"),
                    caption: String(localized: "Check your first record in DUNE.")
                )
            }
        }
        .duneWidgetSurface()
        .accessibilityIdentifier(WidgetSurfaceAccessibility.rootID(for: .large))
    }
}
