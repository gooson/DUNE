import AppIntents
import SwiftUI
import WidgetKit

enum WidgetMetricChoice: String, AppEnum {
    case condition
    case readiness
    case wellness

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Score"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .condition: "Condition",
        .readiness: "Readiness",
        .wellness: "Wellness",
    ]

    var surfaceMetric: WidgetSurfaceMetric {
        switch self {
        case .condition: .condition
        case .readiness: .readiness
        case .wellness: .wellness
        }
    }
}

struct SingleMetricConfiguration: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "DUNE Score"
    static let description = IntentDescription("Choose the health score to show.")

    @Parameter(title: "Score") var metric: WidgetMetricChoice?

    var selectedMetric: WidgetMetricChoice { metric ?? .condition }

    init() { metric = .condition }
}

struct SingleMetricEntry: TimelineEntry {
    let date: Date
    let kind: WidgetSurfaceMetric
    let snapshot: WidgetMetricSnapshot
    var history: [WidgetDailyScore] = []
    var dailyChange: Int? = nil
    var isGalleryExample = false

    var mostRecent: WidgetDailyScore? {
        history.last { $0.score != nil }
    }

    var displayedScore: Int? {
        mostRecent?.score ?? snapshot.score
    }

    var displayedDate: Date? {
        if let snapshotDate = snapshot.date,
           let day = mostRecent?.date,
           Calendar.autoupdatingCurrent.isDate(snapshotDate, inSameDayAs: day) {
            return snapshotDate
        }
        return mostRecent?.date ?? snapshot.date
    }

    var hasExactDisplayedTime: Bool {
        guard let snapshotDate = snapshot.date, let displayedDate else { return false }
        return Calendar.autoupdatingCurrent.isDate(snapshotDate, inSameDayAs: displayedDate)
    }
}

struct SingleMetricProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SingleMetricEntry {
        entry(for: .condition, preview: true)
    }

    func snapshot(for configuration: SingleMetricConfiguration, in context: Context) async -> SingleMetricEntry {
        entry(for: configuration.selectedMetric.surfaceMetric, preview: context.isPreview)
    }

    func timeline(for configuration: SingleMetricConfiguration, in context: Context) async -> Timeline<SingleMetricEntry> {
        let entry = entry(for: configuration.selectedMetric.surfaceMetric, preview: false)
        let nextHour = Calendar.autoupdatingCurrent.nextDate(
            after: entry.date,
            matching: DateComponents(minute: 0),
            matchingPolicy: .nextTime
        ) ?? entry.date.addingTimeInterval(3600)
        return Timeline(entries: [entry], policy: .after(nextHour))
    }

    private func entry(for kind: WidgetSurfaceMetric, preview: Bool) -> SingleMetricEntry {
        let now = Date.now
        if preview {
            let calendar = Calendar.autoupdatingCurrent
            let values = [65, 72, nil, 73, 67, 60, 54]
            let history = zip(-6...0, values).compactMap { offset, score -> WidgetDailyScore? in
                guard let date = calendar.date(byAdding: .day, value: offset, to: now) else { return nil }
                return WidgetDailyScore(date: date, score: score)
            }
            return SingleMetricEntry(
                date: now,
                kind: kind,
                snapshot: WidgetMetricSnapshot(score: 54, statusRaw: "light", message: nil, date: now),
                history: history,
                dailyChange: -6,
                isGalleryExample: true
            )
        }
        guard let data = WidgetScoreData.loadSharedData() else {
            return SingleMetricEntry(
                date: now,
                kind: kind,
                snapshot: WidgetMetricSnapshot(score: nil, statusRaw: nil, message: nil)
            )
        }
        return SingleMetricEntry(
            date: now,
            kind: kind,
            snapshot: data.metric(kind),
            history: data.rollingHistory(for: kind, endingAt: now),
            dailyChange: data.dailyChange(for: kind, referenceDate: now)
        )
    }
}

struct SingleMetricWidget: Widget {
    let kind = WidgetSurfaceAccessibility.singleMetricWidgetKind

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: SingleMetricConfiguration.self, provider: SingleMetricProvider()) { entry in
            if entry.isGalleryExample {
                // WidgetKit can request a redacted placeholder while presenting configuration.
                // This entry contains only fixed example scores.
                SingleMetricWidgetView(entry: entry).unredacted()
            } else {
                SingleMetricWidgetView(entry: entry)
            }
        }
        .configurationDisplayName(String(localized: "DUNE Score"))
        .description(String(localized: "A health score you choose, at a glance."))
        .supportedFamilies(WidgetSingleMetricFamily.allCases.map(\.widgetFamily))
        .contentMarginsDisabled()
    }
}

struct SingleMetricWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SingleMetricEntry

    private var metricTitle: String {
        switch entry.kind {
        case .condition: WidgetMetricText.condition
        case .readiness: WidgetMetricText.readiness
        case .wellness: WidgetMetricText.wellness
        }
    }

    private var surfaceFamily: WidgetSurfaceFamily {
        switch family {
        case .systemSmall: .small
        case .systemMedium: .medium
        default: .large
        }
    }

    private var compact: Bool { family == .systemSmall }

    var body: some View {
        Group {
            if entry.mostRecent == nil {
                WidgetScoreEmptyView(
                    family: surfaceFamily,
                    title: String(localized: "7 DAYS"),
                    headline: entry.snapshot.score != nil && entry.snapshot.date == nil
                        ? String(localized: "Record date unavailable")
                        : String(localized: "No score in the last 7 days"),
                    caption: entry.snapshot.score != nil && entry.snapshot.date == nil
                        ? String(localized: "Open DUNE to check this score.")
                        : String(localized: "No scores in the last 7 days."),
                    destination: .score(entry.kind, week: true)
                )
            } else {
                trendContent
                    .background(WidgetDS.Color.paper)
                    .widgetURL(WidgetLinkDestination.score(entry.kind, week: true).url)
            }
        }
        .duneWidgetSurface()
        .accessibilityIdentifier("widget-single-\(entry.kind.rawValue)-root")
    }

    private var trendContent: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 8) {
            HStack {
                Text("7 DAYS")
                    .font(.system(size: 10, weight: .heavy))
                    .tracking(1.2)
                Spacer()
                if let first = entry.history.first?.date, let last = entry.history.last?.date {
                    Text(first, format: .dateTime.month().day())
                    Text("–")
                    Text(last, format: .dateTime.month().day())
                }
            }
            .font(.caption2)
            .foregroundStyle(WidgetDS.themeAccent)
            if compact {
                Text(metricTitle)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(WidgetDS.Color.ink)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    WidgetScoreNumber(score: entry.displayedScore, size: 34)
                    comparisonText
                        .font(.system(size: 10))
                }
                Spacer(minLength: 0)
                chart(height: 30, labels: false)
            } else {
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(metricTitle)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(WidgetDS.Color.ink)
                        WidgetScoreNumber(score: entry.displayedScore, size: family == .systemMedium ? 46 : 58)
                        comparisonText
                            .font(.caption)
                    }
                    .frame(maxWidth: family == .systemMedium ? 125 : 190, alignment: .leading)
                    chart(height: family == .systemMedium ? 68 : 150, labels: true)
                }
                .frame(maxHeight: .infinity)
            }
            HStack {
                if let date = entry.displayedDate {
                    if entry.hasExactDisplayedTime {
                        Text(date, format: .dateTime.month().day().hour().minute())
                    } else {
                        Text(date, format: .dateTime.month().day())
                    }
                } else {
                    Text(WidgetMetricText.recordTimeUnavailable)
                }
                Spacer()
                Image(systemName: "arrow.up.right")
            }
            .font(.caption2)
            .foregroundStyle(WidgetDS.Color.mutedInk)
        }
        .padding(.horizontal, compact ? 14 : 16)
        .padding(.vertical, compact ? 10 : 13)
        .privacySensitive(!entry.isGalleryExample)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilitySummary)
    }

    private var comparisonText: some View {
        Text(comparisonLabel)
        .foregroundStyle(WidgetDS.Color.mutedInk)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    private var comparisonLabel: String {
        if let change = entry.dailyChange {
            let formattedChange = (change > 0 ? "+" : "") + String(change)
            return String(localized: "From yesterday: \(formattedChange)")
        }
        if let date = entry.displayedDate,
           !Calendar.autoupdatingCurrent.isDate(date, inSameDayAs: entry.date) {
            return WidgetMetricText.lastRecord
        }
        return WidgetMetricText.noComparison
    }

    private func chart(height: CGFloat, labels: Bool) -> some View {
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(entry.history.indices, id: \.self) { index in
                let day = entry.history[index]
                VStack(spacing: 3) {
                    GeometryReader { geometry in
                        ZStack(alignment: .bottom) {
                            Rectangle()
                                .fill(WidgetDS.Color.mutedInk.opacity(0.18))
                                .frame(height: 1)
                            if let score = day.score {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(index == entry.history.lastIndex(where: { $0.score != nil })
                                          ? WidgetDS.themeAccent : WidgetDS.themeAccent.opacity(0.4))
                                    .frame(height: max(2, geometry.size.height * CGFloat(score) / 100))
                            } else {
                                Text("–")
                                    .font(.caption2)
                                    .foregroundStyle(WidgetDS.Color.mutedInk)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    }
                    .frame(height: height)
                    if labels {
                        Text(day.date, format: .dateTime.weekday(.narrow))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(WidgetDS.Color.mutedInk)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(historyAccessibilitySummary)
    }

    private var historyAccessibilitySummary: String {
        entry.history.map { day in
            let date = day.date.formatted(.dateTime.month().day())
            return "\(date): \(day.score.map(String.init) ?? WidgetMetricText.noRecord)"
        }.joined(separator: ", ")
    }

    private var accessibilitySummary: String {
        "\(metricTitle), \(entry.displayedScore.map(String.init) ?? WidgetMetricText.noRecord) \(WidgetMetricText.points). \(historyAccessibilitySummary)"
    }
}

private extension WidgetSingleMetricFamily {
    var widgetFamily: WidgetFamily {
        switch self {
        case .small: .systemSmall
        case .medium: .systemMedium
        case .large: .systemLarge
        case .portrait: .systemExtraLargePortrait
        }
    }
}
