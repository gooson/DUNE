import SwiftUI

struct MediumWidgetView: View {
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
                    HStack(spacing: 12) {
                        Link(destination: WidgetLinkDestination.score(focus.kind, week: false).url) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(focus.title)
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(WidgetDS.Color.ink)
                                    .lineLimit(1)
                                WidgetScoreNumber(score: focus.score)
                                Text(focus.statusLabel)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(focus.focusStatusColor)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier(WidgetSurfaceAccessibility.summaryID(for: .medium))
                        .accessibilityLabel("\(entry.isFocusCurrent ? WidgetMetricText.today : WidgetMetricText.lastRecord), \(focus.title), \(focus.scoreText) \(WidgetMetricText.points), \(focus.statusLabel), \(WidgetMetricText.recordedOn(entry.metricDate(focus.kind)))")

                        VStack(spacing: 0) {
                            ForEach(entry.metrics.filter { $0.kind != focus.kind }) { metric in
                                Link(destination: WidgetLinkDestination.score(metric.kind, week: false).url) {
                                    HStack(spacing: 5) {
                                        Text(metric.title)
                                            .font(.caption.weight(.medium))
                                            .lineLimit(1)
                                        Spacer(minLength: 0)
                                        if let recordedAt = entry.metricDate(metric.kind),
                                           !Calendar.autoupdatingCurrent.isDate(recordedAt, inSameDayAs: entry.date) {
                                            Text(recordedAt, format: .dateTime.month().day())
                                                .font(.system(size: 10))
                                                .foregroundStyle(WidgetDS.Color.mutedInk)
                                        }
                                        Text(metric.scoreText)
                                            .font(.system(size: 20, weight: .bold, design: .rounded))
                                            .monospacedDigit()
                                    }
                                    .foregroundStyle(WidgetDS.Color.ink)
                                    .frame(maxWidth: .infinity, minHeight: 40)
                                    .contentShape(Rectangle())
                                }
                                .accessibilityIdentifier(WidgetSurfaceAccessibility.metricID(metric.kind, family: .medium))
                                .accessibilityLabel("\(metric.title), \(metric.scoreText) \(WidgetMetricText.points), \(WidgetMetricText.recordedOn(entry.metricDate(metric.kind)))")
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier(WidgetSurfaceAccessibility.scoredLaneID(for: .medium))
                    }
                    .padding(.horizontal, 15)
                    .frame(maxHeight: .infinity)
                    .privacySensitive()
                    HStack {
                        if let recordedAt = entry.metricDate(focus.kind) {
                            Text(recordedAt, format: .dateTime.month().day().hour().minute())
                                .accessibilityIdentifier(WidgetSurfaceAccessibility.updatedAtID(for: .medium))
                        } else {
                            Text(WidgetMetricText.recordTimeUnavailable)
                                .accessibilityIdentifier(WidgetSurfaceAccessibility.updatedAtID(for: .medium))
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right")
                    }
                    .font(.caption2)
                    .foregroundStyle(WidgetDS.Color.mutedInk)
                    .padding(.horizontal, 15)
                    .padding(.bottom, 10)
                    .privacySensitive()
                    .accessibilityIdentifier(WidgetSurfaceAccessibility.footerID(for: .medium))
                }
                .background(WidgetDS.Color.paper)
                .widgetURL(WidgetLinkDestination.score(focus.kind, week: false).url)
            } else {
                WidgetScoreEmptyView(
                    family: .medium,
                    title: WidgetMetricText.today.uppercased(),
                    headline: String(localized: "No score yet"),
                    caption: String(localized: "Check your first record in DUNE.")
                )
            }
        }
        .duneWidgetSurface()
        .accessibilityIdentifier(WidgetSurfaceAccessibility.rootID(for: .medium))
    }
}
