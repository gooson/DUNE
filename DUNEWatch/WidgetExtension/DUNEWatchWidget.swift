import SwiftUI
import WidgetKit

@main
struct DUNEWatchWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DUNEWatchLauncher", provider: LauncherTimelineProvider()) { _ in
            LauncherComplicationView()
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName(Text(verbatim: "DUNE"))
        .description("Open DUNE")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

private struct LauncherTimelineProvider: TimelineProvider {
    struct Entry: TimelineEntry {
        let date: Date
    }

    func placeholder(in context: Context) -> Entry {
        Entry(date: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [placeholder(in: context)], policy: .never))
    }
}

private struct LauncherComplicationView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                symbol
            }
            .accessibilityLabel(Text("Open DUNE"))
        case .accessoryCorner:
            symbol
                .widgetLabel { Text(verbatim: "DUNE") }
                .accessibilityLabel(Text("Open DUNE"))
        case .accessoryRectangular:
            label
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
        default:
            label
        }
    }

    private var symbol: some View {
        Image(systemName: "mountain.2")
            .font(.title3.weight(.semibold))
    }

    private var label: some View {
        Label {
            Text(verbatim: "DUNE")
        } icon: {
            Image(systemName: "mountain.2")
        }
    }
}

#Preview(as: .accessoryCircular) {
    DUNEWatchWidget()
} timeline: {
    LauncherTimelineProvider.Entry(date: .now)
}
