import SwiftUI
import OSLog

enum NightSleepDestination: Hashable {
    case detail
    case recorded(Date)
    case plan
}

struct NightSleepNavigationRow: View {
    let destination: NightSleepDestination
    let title: LocalizedStringKey
    let icon: String
    let identifier: String

    var body: some View {
        NavigationLink(value: destination) {
            Label {
                HStack(spacing: DS.Spacing.sm) {
                    Text(title)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .accessibilityHidden(true)
                }
            } icon: {
                Image(systemName: icon)
                    .foregroundStyle(DS.Color.sleep)
                    .accessibilityHidden(true)
            }
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    static var planFromDetail: Self {
        Self(destination: .plan, title: "Tonight’s Plan", icon: "moon.stars",
             identifier: "night-sleep-plan-link")
    }
}

struct NightSleepDetailView: View {
    let mirroredSleep: [SleepDailySample]?
    var recordedDay: Date? = nil
    var onDataViewed: () -> Void = {}

    private enum LoadState {
        case loading
        case timeline(NightSleepTimeline)
        case totalOnly(TimeInterval)
        case empty
        case failed
    }

    @Environment(\.calendar) private var calendar
    @Environment(\.scenePhase) private var phase
    @State private var wakeDay = Calendar.current.startOfDay(for: NightSleepFlowFixture.now ?? .now)
    @State private var refreshRevision = 0
    @State private var lastLoad: LoadIdentity?
    @State private var state = LoadState.loading
    @State private var selected: NightSleepTimeline.Segment.ID?
    @State private var insights: NightSleepInsights?
    @State private var showStageDetails = false
    @State private var segmentJumpRevision = 0
    @AccessibilityFocusState private var isSelectedSegmentFocused: Bool

    private struct LoadIdentity: Equatable {
        let day: Date
        let revision: Int
    }

    private var loadIdentity: LoadIdentity {
        .init(day: recordedDay.map { calendar.startOfDay(for: $0) } ?? wakeDay, revision: refreshRevision)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                content
            }
            .accessibilityIdentifier("night-sleep-screen")
            .onChange(of: segmentJumpRevision) { _, _ in
                proxy.scrollTo("night-sleep-segment-readout", anchor: .center)
                isSelectedSegmentFocused = true
            }
        }
        .background {
            DetailWaveBackground()
                .environment(\.waveColor, DS.Color.sleep)
        }
        .englishNavigationTitle(recordedDay?.formatted(.dateTime.year().month().day()) ?? "Last Night’s Sleep")
        .task(id: loadIdentity) {
            if lastLoad != loadIdentity { await load() }
        }
        .onChange(of: phase) { _, value in
            if value == .active {
                updateWakeDay()
                refreshRevision += 1
            }
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: .NSCalendarDayChanged)) { _ in
            updateWakeDay()
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: .NSSystemTimeZoneDidChange)) { _ in
            updateWakeDay()
            refreshRevision += 1
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            switch state {
            case .loading:
                ProgressView().frame(maxWidth: .infinity, minHeight: 160)
            case .timeline(let timeline):
                timelineCard(timeline)
                    .onAppear(perform: onDataViewed)
            case .totalOnly(let duration):
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        totalLabel(duration)
                        Text("This record contains sleep time only. Sleep stages and awakenings are unavailable.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityIdentifier("night-sleep-total-only")
                .onAppear(perform: onDataViewed)
            case .empty:
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        if recordedDay == nil {
                            Text("There’s no sleep record for last night yet.")
                        } else {
                            Text("No Sleep Records")
                        }
                        Text("Check your sleep records and DUNE’s access in Apple Health.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityIdentifier("night-sleep-empty")
            case .failed:
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        if recordedDay == nil {
                            Text("Couldn’t load last night’s sleep.")
                        } else {
                            Text("Unable to load data.")
                        }
                        Button("Try Again") { refreshRevision += 1 }
                            .frame(minHeight: 44)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if let insights {
                NightSleepVitalsCard(vitals: insights.vitals)
                NightSleepTrendCard(trend: insights.trend)
            } else if showInsightLoading {
                ProgressView("Loading sleep insights…")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }

            if case .timeline(let timeline) = state {
                stageDetails(timeline)
            }

            StandardCard {
                NightSleepNavigationRow.planFromDetail
            }
        }
        .frame(maxWidth: 680)
        .padding(DS.Spacing.lg)
        .frame(maxWidth: .infinity)
    }

    private var showInsightLoading: Bool {
        switch state {
        case .loading, .failed: false
        case .timeline, .totalOnly, .empty: true
        }
    }

    private func updateWakeDay() {
        wakeDay = calendar.startOfDay(for: NightSleepFlowFixture.now ?? .now)
    }

    private func load() async {
        let request = loadIdentity
        let loadingDay = request.day
        if lastLoad?.day != loadingDay {
            state = .loading
            selected = nil
            insights = nil
            showStageDetails = false
        }
        do {
            let queryService = NightSleepInsightsQueryService()
            let mirroredMinutes = mirroredSleep?.sleepMinutesByDay(calendar: calendar)
            let stages: [SleepStage]
            if mirroredMinutes != nil {
                stages = []
            } else if let fixture = NightSleepFlowFixture.scenario {
                stages = NightSleepFlowFixture.stages(scenario: fixture, day: loadingDay, calendar: calendar)
            } else {
                stages = try await queryService.fetchStages(day: loadingDay, calendar: calendar)
            }
            try Task.checkCancellation()
            guard request == loadIdentity else { return }
            let timeline = NightSleepTimeline.primary(stages: stages)
            let sleepMinutes = timeline.map { $0.sleepDuration / 60 } ?? mirroredMinutes?[loadingDay]
            let nextState: LoadState
            if let timeline {
                if timeline.segments.allSatisfy({ $0.stage == .unspecified }) {
                    nextState = .totalOnly(timeline.sleepDuration)
                } else {
                    nextState = .timeline(timeline)
                }
            } else if let sleepMinutes {
                nextState = .totalOnly(sleepMinutes * 60)
            } else {
                nextState = .empty
            }
            // Show the stages on first load while the longer history query runs.
            // Same-day refreshes publish stages and insights together, keeping both cards mounted.
            if insights == nil { state = nextState }
            let result: NightSleepInsights
            if let scenario = NightSleepFlowFixture.scenario, mirroredMinutes == nil {
                if scenario == .refresh, lastLoad?.day == loadingDay {
                    try await Task.sleep(for: .milliseconds(750))
                }
                result = NightSleepFlowFixture.insights(scenario: scenario, day: loadingDay, calendar: calendar,
                                                        sleepMinutes: sleepMinutes)
            } else {
                result = await queryService.fetch(day: loadingDay, calendar: calendar,
                                                  timeline: timeline, sleepMinutes: sleepMinutes,
                                                  mirroredMinutes: mirroredMinutes)
            }
            try Task.checkCancellation()
            guard request == loadIdentity else { return }
            if timeline?.segments.contains(where: { $0.id == selected }) != true {
                selected = nil
            }
            state = nextState
            insights = result
            lastLoad = request
        } catch is CancellationError {
            return
        } catch {
            guard request == loadIdentity else { return }
            AppLogger.healthKit.warning("Night sleep stages could not be loaded")
            insights = nil
            state = .failed
        }
    }

    private func timelineCard(_ timeline: NightSleepTimeline) -> some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                totalLabel(timeline.sleepDuration)
                ViewThatFits(in: .horizontal) {
                    HStack {
                        timeLabel("Asleep From", timeline.start)
                        Spacer(minLength: DS.Spacing.md)
                        timeLabel("Final Wake", timeline.end)
                    }
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        timeLabel("Asleep From", timeline.start)
                        timeLabel("Final Wake", timeline.end)
                    }
                }
                Text("Sleep Stage Timeline")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                NightSleepHypnogram(timeline: timeline, selected: $selected)
                segmentMenu(timeline)
                VStack {
                    if let segment = timeline.segments.first(where: { $0.id == selected }) {
                        segmentDetail(segment)
                            .accessibilityFocused($isSelectedSegmentFocused)
                    }
                }
                .id("night-sleep-segment-readout")
            }
        }
    }

    private func stageDetails(_ timeline: NightSleepTimeline) -> some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Button {
                    showStageDetails.toggle()
                } label: {
                    HStack {
                        Text("Stage Totals and Awakenings").font(.headline)
                        Spacer()
                        Image(systemName: showStageDetails ? "chevron.up" : "chevron.down")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(showStageDetails ? Text("Expanded") : Text("Collapsed"))
                .accessibilityIdentifier("night-sleep-stage-totals-toggle")

                if showStageDetails {
                    VStack(alignment: .leading, spacing: DS.Spacing.md) {
                        stageTotals(timeline)
                        awakeningSummary(timeline)
                        Text("Recorded sleep includes unclassified sleep. Awake time and recording gaps are separate.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("night-sleep-stage-totals-content")
                }
            }
        }
    }

    private func totalLabel(_ duration: TimeInterval) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Text("Recorded Sleep").font(.headline)
            Text(formattedDuration(duration))
                .font(.largeTitle.bold().monospacedDigit())
                .foregroundStyle(DS.Color.sleep)
                .accessibilityIdentifier("night-sleep-duration")
        }
        .accessibilityElement(children: .combine)
    }

    private func timeLabel(_ name: LocalizedStringKey, _ date: Date) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Text(name).font(.caption).foregroundStyle(.secondary)
            Text(date, format: .dateTime.month(.abbreviated).day().hour().minute())
                .font(.subheadline.monospacedDigit())
        }
        .accessibilityElement(children: .combine)
    }

    private func segmentMenu(_ timeline: NightSleepTimeline) -> some View {
        Menu {
            ForEach(timeline.segments.filter { $0.stage == nil } + timeline.segments.filter { $0.stage != nil }) { segment in
                let lane = NightSleepLane(stage: segment.stage)
                Button {
                    selected = segment.id
                } label: {
                    let start = segment.start.formatted(date: .omitted, time: .shortened)
                    let end = segment.end.formatted(date: .omitted, time: .shortened)
                    Text("\(lane.title), \(start)–\(end)")
                }
                .accessibilityIdentifier(lane == .gap ? "night-sleep-gap-option" : "night-sleep-segment-option")
            }
        } label: {
            HStack {
                Text("Select a Sleep Interval")
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down")
                    .accessibilityHidden(true)
            }
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("night-sleep-segment-picker")
    }

    private func segmentDetail(_ segment: NightSleepTimeline.Segment) -> some View {
        let lane = NightSleepLane(stage: segment.stage)
        let start = segment.start.formatted(.dateTime.month(.abbreviated).day().hour().minute())
        let end = segment.end.formatted(
            calendar.isDate(segment.start, inSameDayAs: segment.end)
                ? .dateTime.hour().minute()
                : .dateTime.month(.abbreviated).day().hour().minute()
        )
        return VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text(lane.title).font(.headline)
            Text("\(start)–\(end)").monospacedDigit()
            Text(formattedDuration(segment.duration)).fontWeight(.semibold)
            if let source = segment.sourceName {
                Text("Source: \(source)")
            } else if lane == .gap {
                Text("No samples received in this interval.")
            } else {
                Text("Source unavailable")
            }
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.md)
        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: DS.Radius.md))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("night-sleep-selected-record")
    }

    private func stageTotals(_ timeline: NightSleepTimeline) -> some View {
        let totals = Dictionary(grouping: timeline.segments, by: { NightSleepLane(stage: $0.stage) })
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), alignment: .leading)],
                         alignment: .leading, spacing: DS.Spacing.sm) {
            ForEach(NightSleepLane.allCases) { lane in
                if let segments = totals[lane] {
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Text(lane.title).font(.caption).foregroundStyle(.secondary)
                        Text(formattedDuration(segments.reduce(0) { $0 + $1.duration }))
                            .font(.subheadline.monospacedDigit().weight(.semibold))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    @ViewBuilder
    private func awakeningSummary(_ timeline: NightSleepTimeline) -> some View {
        let awakenings = timeline.segments.filter { $0.stage == .awake && $0.duration >= 300 }
        if let longest = awakenings.max(by: { $0.duration < $1.duration }) {
            Divider()
            LabeledContent("Awakenings of at least 5 min", value: awakenings.count.formatted())
                .font(.subheadline)
            LabeledContent("Total Awake", value: formattedDuration(timeline.awakeDuration))
                .font(.subheadline)
            Button {
                selected = longest.id
                segmentJumpRevision += 1
            } label: {
                LabeledContent("Longest Awakening", value: formattedDuration(longest.duration))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("night-sleep-longest-awakening")
        }
    }

    private func formattedDuration(_ seconds: TimeInterval) -> String {
        NightSleepDuration.formatted(minutes: seconds / 60)
    }
}

private enum NightSleepLane: Int, CaseIterable, Identifiable {
    case awake, rem, core, deep, unclassified, gap

    init(stage: SleepStage.Stage?) {
        switch stage {
        case .awake: self = .awake
        case .rem: self = .rem
        case .core: self = .core
        case .deep: self = .deep
        case .unspecified: self = .unclassified
        case nil: self = .gap
        }
    }

    var id: Self { self }

    var title: String {
        switch self {
        case .awake: String(localized: "Awake")
        case .rem: String(localized: "REM")
        case .core: String(localized: "Core")
        case .deep: String(localized: "Deep")
        case .unclassified: String(localized: "Unclassified Sleep")
        case .gap: String(localized: "Recording Gap")
        }
    }

    var color: Color {
        switch self {
        case .awake: .orange
        case .rem: .cyan
        case .core: DS.Color.sleep
        case .deep: .indigo
        case .unclassified, .gap: .secondary
        }
    }
}

private struct NightSleepHypnogram: View {
    let timeline: NightSleepTimeline
    @Binding var selected: NightSleepTimeline.Segment.ID?

    @Environment(\.calendar) private var calendar
    @ScaledMetric(relativeTo: .caption2) private var laneHeight: CGFloat = 27

    private var midnight: Date? {
        let startDay = calendar.startOfDay(for: timeline.start)
        guard let next = calendar.date(byAdding: .day, value: 1, to: startDay),
              next < timeline.end else { return nil }
        return next
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            if let midnight {
                HStack(spacing: DS.Spacing.xs) {
                    Text("Midnight")
                    Text(midnight, format: .dateTime.hour().minute())
                        .monospacedDigit()
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            HStack(alignment: .top, spacing: DS.Spacing.sm) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(NightSleepLane.allCases) { lane in
                        Text(lane.title)
                            .font(.caption2)
                            .frame(height: laneHeight)
                    }
                }
                .accessibilityHidden(true)
                VStack(spacing: DS.Spacing.xs) {
                    Canvas { context, size in
                        paint(context, size: size)
                    }
                    .frame(height: CGFloat(NightSleepLane.allCases.count) * laneHeight)
                    .overlay {
                        GeometryReader { geometry in
                            Rectangle().fill(.clear)
                                .contentShape(Rectangle())
                                .gesture(SpatialTapGesture().onEnded { value in
                                    select(at: value.location, width: geometry.size.width)
                                })
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Sleep Stage Timeline")
                    .accessibilityHint("Choose an interval using the menu below.")
                    .accessibilityIdentifier("night-sleep-stage-chart")
                    HStack {
                        Text(timeline.start, format: .dateTime.hour().minute())
                        Spacer(minLength: 0)
                        Text(timeline.end, format: .dateTime.hour().minute())
                    }
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                }
                .frame(minWidth: 28)
            }
        }
    }

    private func x(for date: Date, width: CGFloat) -> CGFloat {
        width * date.timeIntervalSince(timeline.start) / timeline.end.timeIntervalSince(timeline.start)
    }

    private func select(at point: CGPoint, width: CGFloat) {
        guard width > 0, point.x >= 0, point.x <= width, point.y >= 0,
              let lane = NightSleepLane(rawValue: Int(point.y / laneHeight)) else { return }
        let date = timeline.start.addingTimeInterval(
            (point.x / width) * timeline.end.timeIntervalSince(timeline.start)
        )
        if let segment = timeline.segments.first(where: {
            $0.start <= date && date < $0.end && NightSleepLane(stage: $0.stage) == lane
        }) {
            selected = segment.id
        }
    }

    private func paint(_ context: GraphicsContext, size: CGSize) {
        let plot = CGRect(origin: .zero, size: size)
        context.fill(Path(plot), with: .color(.primary.opacity(0.04)))

        for lane in NightSleepLane.allCases {
            let bottom = CGFloat(lane.rawValue + 1) * laneHeight
            context.fill(Path(CGRect(x: 0, y: bottom - 1, width: size.width, height: 1)),
                         with: .color(.secondary.opacity(0.25)))
        }
        if let midnight {
            let position = x(for: midnight, width: size.width)
            var guide = Path()
            guide.move(to: CGPoint(x: position, y: 0))
            guide.addLine(to: CGPoint(x: position, y: size.height))
            context.stroke(guide, with: .color(.secondary), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
        for segment in timeline.segments {
            let lane = NightSleepLane(stage: segment.stage)
            let start = x(for: segment.start, width: size.width)
            let width = max(1, x(for: segment.end, width: size.width) - start)
            let rect = CGRect(x: start, y: (CGFloat(lane.rawValue) + 0.23) * laneHeight,
                              width: width, height: laneHeight * 0.54)
            let bar = Path(roundedRect: rect, cornerRadius: 2)
            if segment.id == selected {
                context.fill(Path(CGRect(x: start, y: 0, width: width, height: size.height)),
                             with: .color(.orange.opacity(0.2)))
            }
            if lane == .gap || lane == .unclassified {
                context.stroke(bar, with: .color(lane.color), style: StrokeStyle(lineWidth: 1.3, dash: lane == .gap ? [3, 2] : [1, 1]))
            } else {
                context.fill(bar, with: .color(lane.color))
            }
            if segment.id == selected {
                context.stroke(bar, with: .color(.primary), lineWidth: 1.1)
            }
        }
    }
}
