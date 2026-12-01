import SwiftUI
import WidgetKit

struct WellnessDashboardWidget: Widget {
    let kind = WidgetSurfaceAccessibility.widgetKind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WidgetScoreProvider()) { entry in
            WellnessDashboardWidgetEntryView(entry: entry)
        }
        .configurationDisplayName(String(localized: "DUNE Today"))
        .description(String(localized: "Condition, Readiness, and Wellness scores at a glance."))
        .supportedFamilies(WidgetSurfaceFamily.allCases.map(\.widgetFamily))
        .contentMarginsDisabled()
    }
}

struct WellnessDashboardWidgetEntryView: View {
    @Environment(\.widgetFamily) var family
    let entry: WellnessDashboardEntry

    var body: some View {
        switch family {
        case .systemSmall:
            SmallWidgetView(entry: entry)
        case .systemMedium:
            MediumWidgetView(entry: entry)
        case .systemLarge:
            LargeWidgetView(entry: entry)
        default:
            MediumWidgetView(entry: entry)
        }
    }
}

@main
struct DUNEWidgetBundle: WidgetBundle {
    var body: some Widget {
        WellnessDashboardWidget()
        SingleMetricWidget()
        DailyWorkoutPlanWidget()
        WorkoutRestLiveActivity()
        WatchWorkoutLiveActivity()
    }
}

private extension WidgetSurfaceFamily {
    var widgetFamily: WidgetFamily {
        switch self {
        case .small:
            .systemSmall
        case .medium:
            .systemMedium
        case .large:
            .systemLarge
        }
    }
}

#Preview("Today · Small", as: .systemSmall) {
    WellnessDashboardWidget()
} timeline: {
    WellnessDashboardEntry.placeholder
    WellnessDashboardEntry.partialPreview
    WellnessDashboardEntry.emptyPreview
}

#Preview("Today · Large", as: .systemLarge) {
    WellnessDashboardWidget()
} timeline: {
    WellnessDashboardEntry.placeholder
    WellnessDashboardEntry.partialPreview
    WellnessDashboardEntry.emptyPreview
}
