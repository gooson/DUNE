import SwiftUI
import WidgetKit

private struct WorkoutPlanEntry: TimelineEntry {
    let date: Date
    let plan: WidgetWorkoutSchedule.Day

    static var preview: Self {
        Self(date: .now, plan: .scheduled(id: UUID(), name: String(localized: "Lower Body"), firstExercise: String(localized: "Squat"), count: 3))
    }
}

private struct WorkoutPlanProvider: TimelineProvider {
    func placeholder(in context: Context) -> WorkoutPlanEntry { .preview }

    func getSnapshot(in context: Context, completion: @escaping (WorkoutPlanEntry) -> Void) {
        let now = Date.now
        completion(context.isPreview ? .preview : WorkoutPlanEntry(date: now, plan: WidgetWorkoutSchedule.load()?.day(on: now) ?? .unverified))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WorkoutPlanEntry>) -> Void) {
        let calendar = Calendar.autoupdatingCurrent
        let now = Date.now
        let data = WidgetWorkoutSchedule.load()
        let midnight = calendar.startOfDay(for: now)
        let dates = [now] + (1...7).compactMap { calendar.date(byAdding: .day, value: $0, to: midnight) }
        let entries = dates.map { WorkoutPlanEntry(date: $0, plan: data?.day(on: $0, calendar: calendar) ?? .unverified) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct DailyWorkoutPlanWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetWorkoutSchedule.widgetKind, provider: WorkoutPlanProvider()) { entry in
            WorkoutPlanTicket(entry: entry)
        }
        .configurationDisplayName(String(localized: "DUNE Workout Plan"))
        .description(String(localized: "Open today’s planned workout."))
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

private struct WorkoutPlanTicket: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: WorkoutPlanEntry

    var body: some View {
        Group {
            if family == .systemSmall {
                VStack(spacing: 0) {
                    HStack {
                        Text(verbatim: "TRAINING")
                        Spacer(minLength: 4)
                        Text(entry.date, format: .dateTime.month().day())
                    }
                    .font(.caption.bold())
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity, minHeight: 37)
                    .background { stubBackground }
                    .foregroundStyle(renderingMode == .fullColor ? Color.white : Color.primary)
                    details
                }
            } else {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: "TRAINING").font(.caption2.bold())
                        Spacer(minLength: 0)
                        Text(entry.date, format: .dateTime.month(.abbreviated)).font(.caption.bold())
                        Text(entry.date, format: .dateTime.day()).font(.system(.largeTitle, design: .serif))
                        Spacer(minLength: 0)
                        Text(entry.date, format: .dateTime.weekday(.wide)).font(.caption)
                    }
                    .padding(14)
                    .frame(maxHeight: .infinity, alignment: .leading)
                    .foregroundStyle(renderingMode == .fullColor ? Color.white : Color.primary)
                    .background { stubBackground }
                    details
                }
            }
        }
        .duneWidgetSurface()
        .widgetURL(destination.url)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("widget-workout-plan-root")
    }

    @ViewBuilder private var stubBackground: some View {
        if renderingMode == .fullColor {
            GeometryReader { proxy in
                ZStack {
                    WidgetDS.themeAccent
                    Image(WidgetDS.themeArtName)
                        .resizable().scaledToFill()
                    Color.black.opacity(0.60)
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipped()
                .overlay(alignment: family == .systemSmall ? .bottom : .trailing) {
                    if WidgetDS.isRedBreath {
                        Rectangle()
                            .fill(WidgetDS.themeAccent)
                            .frame(width: family == .systemSmall ? nil : 2,
                                   height: family == .systemSmall ? 2 : nil)
                    }
                }
            }
            .accessibilityHidden(true)
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Weekly Workout Plan").font(.caption2.bold()).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            switch entry.plan {
            case .scheduled(_, let name, let first, let count):
                Text(verbatim: name).font(.headline).lineLimit(2).privacySensitive()
                Text(verbatim: first).font(.caption).lineLimit(1).privacySensitive()
                if family == .systemMedium {
                    Text("\(count) exercises").font(.caption2).foregroundStyle(.secondary).privacySensitive()
                }
            case .plannedRoutine(let name, let minutes):
                Text(verbatim: name).font(.headline).lineLimit(2).privacySensitive()
                Text("\(minutes) min").font(.caption).privacySensitive()
            case .restDay:
                Text("Rest Day").font(.headline)
            case .completed:
                Text("Completed").font(.headline)
            case .missingTemplate:
                Text("Template unavailable").font(.headline)
            case .unverified:
                Text("Check today’s plan").font(.headline)
            case .rest:
                Text("No workout planned").font(.headline)
            }
            Spacer(minLength: 0)
            Divider()
            HStack {
                Text(actionTitle)
                Spacer(minLength: 4)
                Image(systemName: "arrow.up.right").accessibilityHidden(true)
            }
            .font(.caption.bold())
            .foregroundStyle(WidgetDS.themeAccent)
            .privacySensitive()
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var destination: WidgetLinkDestination {
        if case .scheduled(let id, _, _, _) = entry.plan {
            return .preparePlan(id: id, day: WeeklyWorkoutPlan.dayKey(entry.date, calendar: .current))
        }
        return .plan
    }

    private var actionTitle: LocalizedStringKey {
        switch entry.plan {
        case .scheduled: "Prepare workout"
        case .missingTemplate: "Edit plan"
        case .unverified: "Open plan"
        case .rest: "Add workout"
        case .plannedRoutine, .restDay, .completed: "Open plan"
        }
    }
}
