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
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                mark(size: 32)
            }
            .accessibilityLabel(Text("Open DUNE"))
        case .accessoryCorner:
            mark(size: 30)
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

    private func mark(size: CGFloat) -> some View {
        let fullColor = renderingMode == .fullColor
        return Image(fullColor ? "WatchLauncherFullColorMark" : "WatchLauncherMark")
            .renderingMode(fullColor ? .original : .template)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .foregroundStyle(.primary)
            .widgetAccentable(renderingMode == .accented)
    }

    private var label: some View {
        Label {
            Text(verbatim: "DUNE")
        } icon: {
            mark(size: family == .accessoryInline ? 16 : 20)
        }
    }
}

#Preview(as: .accessoryCircular) {
    DUNEWatchWidget()
} timeline: {
    LauncherTimelineProvider.Entry(date: .now)
}
