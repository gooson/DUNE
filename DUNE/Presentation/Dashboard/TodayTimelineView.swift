import SwiftUI

struct TodayTimelineEntry<Between: View>: View {
    let day: Date
    let canReadHealth: Bool
    let revision: Int
    let templates: [WorkoutTemplate]
    let sharedHealthService: (any SharedHealthDataService)?
    let includesInsight: Bool
    let showsEnergy: Bool
    @ViewBuilder let between: ([TodayInsight.Workout], Bool, Bool) -> Between

    @Environment(\.calendar) private var calendar

    var body: some View {
        if let interval = calendar.dateInterval(of: .day, for: day) {
            TodayTimelinePreview(interval: interval, calendar: calendar, canReadHealth: canReadHealth,
                                 revision: revision, templates: templates, sharedHealthService: sharedHealthService,
                                 includesInsight: includesInsight, showsEnergy: showsEnergy, between: between)
                .id(interval.start)
        }
    }
}

private struct TodayTimelinePreview<Between: View>: View {
    let interval: DateInterval
    let calendar: Calendar
    let canReadHealth: Bool
    let revision: Int
    let templates: [WorkoutTemplate]
    let sharedHealthService: (any SharedHealthDataService)?
    let includesInsight: Bool
    let showsEnergy: Bool
    @ViewBuilder let between: ([TodayInsight.Workout], Bool, Bool) -> Between

    @State private var store = WeeklyWorkoutPlanStore.shared
    @State private var health = TodayTimelineHealth()
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        timelineContent { timeline, coverage in
            TimelineView(.periodic(from: .now, by: 300)) { _ in
                if showsEnergy, let window = energyWindow {
                    let example = TodayEnergyExample.make(window: window, calendar: calendar)
                    let availability = availability(for: coverage)
                    TodayEnergyCard(estimate: estimate(for: timeline, in: window, example: example,
                                                       availability: availability),
                                    showsExample: example != nil, availability: availability,
                                    day: interval.start) {
                        energyDetail()
                    }
                }
            }
            between(insightWorkouts(from: timeline), !coverage.workoutsAvailable || health.status != .loaded,
                    health.status == .loading)
            timelineCard(timeline, partial: coverage.isPartial)
        }
    }

    private func insightWorkouts(from timeline: TodayTimeline) -> [TodayInsight.Workout] {
        guard includesInsight else { return [] }
        return timeline.insightWorkoutCandidates.map { item in
            let duration = (item.workout?.duration ?? item.record?.duration).flatMap {
                (0 < $0 && $0 <= 86_400) ? $0 : nil
            }
            let distance = (item.workout?.distance ?? item.record?.distance).flatMap {
                (0 < $0 && $0 <= 1_000_000) ? $0 : nil
            }
            let estimatedEnd = item.workout == nil ? duration.map { item.date.addingTimeInterval($0) } : nil
            let source = item.workout.map { $0.workoutSourceName ?? String(localized: "Apple Health") } ?? "DUNE"
            return TodayInsight.Workout(id: item.id, title: item.displayName, start: item.date,
                                        end: item.workout?.endedAt ?? estimatedEnd, duration: duration,
                                        distance: distance, source: source, estimatesEnd: estimatedEnd != nil)
        }
    }

    private var energyWindow: TodayEnergyWindow? {
        TodayEnergyWindow(day: interval.start,
                          now: TodayEnergyExample.displayNow(DashboardClock.now(), for: interval.start, calendar: calendar),
                          calendar: calendar)
    }

    private func availability(for coverage: TodayTimelineLocalCoverage) -> TodayEnergyAvailability {
        TodayEnergyAvailability(healthStatus: health.status, localWorkoutsAvailable: coverage.workoutsAvailable)
    }

    private func estimate(
        for timeline: TodayTimeline, in window: TodayEnergyWindow, example: TodayEnergyExample?,
        availability: TodayEnergyAvailability
    ) -> TodayEnergyEstimate? {
        example?.estimate ?? (availability == .ready ? timeline.energyEstimate(in: window) : nil)
    }

    private func energyDetail() -> some View {
        timelineContent { timeline, coverage in
            TimelineView(.periodic(from: .now, by: 300)) { _ in
                if let window = energyWindow {
                    let example = TodayEnergyExample.make(window: window, calendar: calendar)
                    let availability = availability(for: coverage)
                    TodayEnergyView(window: window, example: example,
                                    estimate: estimate(for: timeline, in: window, example: example,
                                                       availability: availability),
                                    availability: availability, timeline: timeline, healthStatus: health.status,
                                    localDataPartial: coverage.isPartial, canReadHealth: canReadHealth, calendar: calendar)
                }
            }
        }
    }

    private func timelineContent<Content: View>(
        @ViewBuilder _ content: @escaping (TodayTimeline, TodayTimelineLocalCoverage) -> Content
    ) -> some View {
        TodayTimelineData(interval: interval, calendar: calendar, canReadHealth: canReadHealth,
                          revision: revision, templates: templates, store: store, health: health,
                          sharedHealthService: sharedHealthService, includesPreviousWorkouts: includesInsight,
                          content: content)
    }

    private func timelineCard(_ timeline: TodayTimeline, partial: Bool) -> some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Day Timeline").font(.headline).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: DS.Spacing.xs)
                    Text(interval.start, format: .dateTime.month(.abbreviated).day())
                        .font(.caption).foregroundStyle(.secondary)
                        .accessibilityIdentifier("today-timeline-preview-date")
                }
                if dynamicType.isAccessibilitySize {
                    timelinePreview(timeline, partial: partial, vertical: true)
                } else {
                    ViewThatFits(in: .horizontal) {
                        timelinePreview(timeline, partial: partial, vertical: false)
                        timelinePreview(timeline, partial: partial, vertical: true)
                    }
                }
                if health.status != .loaded || partial {
                    TodayTimelineStatus(status: health.status, localDataPartial: partial,
                                        isEmpty: timeline.timed.isEmpty && timeline.untimed.isEmpty)
                }
                Divider()
                NavigationLink {
                    TodayTimelineData(interval: interval, calendar: calendar, canReadHealth: canReadHealth,
                                      revision: revision, templates: templates, store: store, health: health,
                                      sharedHealthService: sharedHealthService,
                                      includesPreviousWorkouts: includesInsight) { timeline, coverage in
                        TodayTimelineView(day: interval.start, timeline: timeline, healthStatus: health.status,
                                          localDataPartial: coverage.isPartial)
                    }
                } label: {
                    HStack(spacing: DS.Spacing.sm) {
                        Text("View Day Timeline")
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.forward")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("today-timeline-open")
                if health.status != .loading,
                   let share = HeroShareSnapshot.todayTimeline(timeline, day: interval.start,
                                                                isPartial: partial || health.status != .loaded,
                                                                now: DashboardClock.now(), calendar: calendar) {
                    HeroShareFooter(snapshot: share)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func timelinePreview(_ timeline: TodayTimeline, partial: Bool, vertical: Bool) -> some View {
        let layout = vertical
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.md))
            : AnyLayout(HStackLayout(alignment: .center, spacing: DS.Spacing.md))
        return layout {
            TodayTimelineDial(day: interval.start, rows: timeline.timed, calendar: calendar,
                              identifier: "today-timeline-dial-preview")
                .frame(width: vertical ? 190 : 150, height: vertical ? 190 : 150)
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                if health.status == .loaded, !partial, timeline.timed.isEmpty, timeline.untimed.isEmpty, timeline.nextPlan == nil {
                    TodayTimelineStatus(status: .loaded, localDataPartial: false, isEmpty: true)
                }
                ForEach(timeline.recent) { row in
                    TodayTimelineRowLabel(row: row, showsDisclosure: false, healthStatus: health.status)
                }
                if let next = timeline.nextPlan {
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Text("Next on the Plan").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        Text(next.title)
                        Text(next.date, format: .dateTime.month(.abbreviated).day())
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct TodayTimelineView: View {
    let day: Date
    let timeline: TodayTimeline
    let healthStatus: TodayTimelineHealth.Status
    let localDataPartial: Bool

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.calendar) private var calendar
    @State private var position = ScrollPosition(idType: String.self)
    @State private var viewport: ScrollGeometry?
    @State private var returnViewport: ScrollGeometry?
    @State private var selectedRecord: TodayTimeline.Row?
    @State private var showsRecord = false

    private var restorationY: CGFloat? {
        guard !showsRecord, let returnViewport, let viewport,
              returnViewport.containerSize.width == viewport.containerSize.width else { return nil }
        let previousTop = -returnViewport.contentInsets.top
        // Keep the top aligned when the list never scrolled. Otherwise preserve the
        // visible content when the native navigation bar changes the top inset.
        if returnViewport.contentOffset.y <= previousTop + 1 { return 0 }
        return max(0, returnViewport.contentOffset.y + viewport.contentInsets.top)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Text(day, format: .dateTime.year().month(.wide).day().weekday(.wide))
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("today-timeline-date")
                    .id("date")
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        TodayTimelineDial(day: day, rows: timeline.timed, calendar: calendar,
                                          identifier: "today-timeline-dial-detail")
                            .frame(width: 220, height: 220)
                            .frame(maxWidth: .infinity)
                        TodayTimelineStatus(status: healthStatus, localDataPartial: localDataPartial,
                                            isEmpty: timeline.timed.isEmpty && timeline.untimed.isEmpty)
                        if !timeline.timed.isEmpty {
                            Label("Timed Records", systemImage: "clock")
                                .font(.headline)
                                .accessibilityAddTraits(.isHeader)
                                .accessibilityIdentifier("today-timeline-timed")
                            recordRows(timeline.timed)
                        } else if !timeline.untimed.isEmpty {
                            Text("No timed records for this day.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                if !timeline.untimed.isEmpty {
                    StandardCard {
                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                            Text("Records Without a Time")
                                .font(.headline)
                                .accessibilityAddTraits(.isHeader)
                                .accessibilityIdentifier("today-timeline-untimed")
                            recordRows(timeline.untimed)
                        }
                    }
                    .id("untimed")
                }
            }
            .scrollTargetLayout()
            .padding(sizeClass == .regular ? DS.Spacing.xxl : DS.Spacing.lg)
            .frame(maxWidth: DS.Layout.rootContentMaxWidth)
            .frame(maxWidth: .infinity)
        }
        .scrollPosition($position)
        .onScrollGeometryChange(for: ScrollGeometry.self, of: { $0 }) { _, geometry in
            viewport = geometry
        }
        .onScrollPhaseChange { _, phase in
            if !showsRecord && (phase == .tracking || phase == .interacting) {
                returnViewport = nil
            }
        }
        .navigationDestination(isPresented: $showsRecord) {
            if let selectedRecord {
                TodayTimelineRecordView(row: selectedRecord, healthStatus: healthStatus)
            }
        }
        .task(id: restorationY) {
            guard let restorationY else { return }
            await Task.yield()
            guard !Task.isCancelled, !showsRecord else { return }
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) { position.scrollTo(y: restorationY) }
        }
        .accessibilityIdentifier("today-timeline-scroll")
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Day Timeline")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func recordRows(_ rows: [TodayTimeline.Row]) -> some View {
        let firstID = rows.first?.id
        return ForEach(rows) { row in
            if row.id != firstID {
                Divider()
            }
            Button {
                returnViewport = viewport
                selectedRecord = row
                showsRecord = true
            } label: {
                TodayTimelineRowLabel(row: row, showsDisclosure: true, healthStatus: healthStatus)
                    .frame(minHeight: 44)
                    .padding(.vertical, DS.Spacing.xs)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("today-timeline-row-" + row.id)
            .id(row.id)
        }
    }
}

/// A local wall-clock projection of the same rows used by the list below it.
/// Calendar components keep the dial aligned to the selected day through DST changes.
private struct TodayTimelineDial: View {
    let day: Date
    let rows: [TodayTimeline.Row]
    let calendar: Calendar
    let identifier: String

    private struct Mark: Identifiable {
        let row: TodayTimeline.Row
        let time: Date
        let slot: Int
        let count: Int

        var id: String { row.id }
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            let now = DashboardClock.now()
            let isCurrentDay = calendar.isDate(day, inSameDayAs: now)
            let marks = recordMarks()
            GeometryReader { geometry in
                let side = min(geometry.size.width, geometry.size.height)
                ZStack {
                    Circle()
                        .fill(DS.Color.cardBackground.opacity(0.65))
                    Circle()
                        .strokeBorder(DS.Color.textSecondary.opacity(0.22), lineWidth: 1)
                    Canvas { context, size in
                        let center = CGPoint(x: size.width / 2, y: size.height / 2)
                        let radius = min(size.width, size.height) / 2
                        for quarter in 0..<96 {
                            let angle = Double(quarter) * .pi / 48 - .pi / 2
                            let isHour = quarter.isMultiple(of: 4)
                            let outer = point(center: center, radius: radius * 0.91, angle: angle)
                            let inner = point(center: center, radius: radius * (isHour ? 0.82 : 0.87), angle: angle)
                            var path = Path()
                            path.move(to: inner)
                            path.addLine(to: outer)
                            context.stroke(path, with: .color(DS.Color.textSecondary.opacity(isHour ? 0.7 : 0.35)),
                                           style: StrokeStyle(lineWidth: isHour ? 1.5 : 0.8, lineCap: .round))
                        }
                    }
                    .accessibilityHidden(true)
                    ForEach(0..<8, id: \.self) { index in
                        let angle = Double(index) * .pi / 4 - .pi / 2
                        Text(["00", "03", "06", "09", "12", "15", "18", "21"][index])
                            .font(.system(size: side * 0.075, weight: .medium, design: .rounded).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .position(point(center: CGPoint(x: side / 2, y: side / 2),
                                            radius: side * 0.32, angle: angle))
                            .accessibilityHidden(true)
                    }
                    VStack(spacing: 2) {
                        if isCurrentDay {
                            Text("Now")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier(identifier)
                            Text(verbatim: clockTime(now))
                                .font(.headline.weight(.bold).monospacedDigit())
                                .accessibilityIdentifier("today-timeline-now")
                        } else {
                            Text(day, format: .dateTime.month(.abbreviated))
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier(identifier)
                            Text(day, format: .dateTime.day())
                                .font(.headline.weight(.bold).monospacedDigit())
                        }
                    }
                    .minimumScaleFactor(0.75)
                    if isCurrentDay {
                        let angle = angle(for: now)
                        let center = CGPoint(x: side / 2, y: side / 2)
                        let tip = point(center: center, radius: side * 0.44, angle: angle)
                        Path { hand in
                            hand.move(to: point(center: center, radius: side * 0.35, angle: angle))
                            hand.addLine(to: tip)
                        }
                        .stroke(.tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .accessibilityHidden(true)
                        Circle().fill(.tint)
                            .frame(width: side * 0.043, height: side * 0.043)
                            .padding(3)
                            .background(.tint.opacity(0.18), in: Circle())
                            .position(tip)
                            .accessibilityHidden(true)
                    }
                    ForEach(marks) { mark in
                        let point = point(center: CGPoint(x: side / 2, y: side / 2),
                                          radius: side * (0.42 - Double(mark.slot) * 0.07),
                                          angle: angle(for: mark.time))
                        if mark.count > 1 {
                            Text(mark.count.formatted())
                                .font(.system(size: side * 0.05, weight: .bold).monospacedDigit())
                                .padding(2)
                                .background(DS.Color.cardBackground, in: Capsule())
                                .position(point)
                                .accessibilityLabel(Text("\(mark.count.formatted()) records"))
                                .accessibilityValue(Text(mark.time, format: .dateTime.hour().minute()))
                        } else {
                            Circle().fill(color(for: mark.row))
                                .frame(width: max(8, side * 0.055), height: max(8, side * 0.055))
                                .overlay { Circle().strokeBorder(DS.Color.cardBackground, lineWidth: 1.5) }
                                .position(point)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(mark.row.title)
                                .accessibilityValue(Text(mark.time, format: .dateTime.hour().minute()))
                                .accessibilityIdentifier("today-timeline-marker-" + mark.id)
                        }
                    }
                }
                .frame(width: side, height: side)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func recordMarks() -> [Mark] {
        let timed = rows.compactMap { row in row.time.map { (row: row, time: $0) } }
        let byMinute = Dictionary(grouping: timed) { entry in
            let parts = calendar.dateComponents([.hour, .minute], from: entry.time)
            return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        }
        return byMinute.keys.sorted().flatMap { minute in
            let group = byMinute[minute, default: []]
            return group.prefix(3).enumerated().map { slot, entry in
                Mark(row: entry.row, time: entry.time, slot: slot, count: slot == 2 ? group.count - 2 : 1)
            }
        }
    }

    private func angle(for date: Date) -> Double {
        let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
        let minutes = Double((parts.hour ?? 0) * 60 + (parts.minute ?? 0)) + Double(parts.second ?? 0) / 60
        return minutes * .pi / 720 - .pi / 2
    }

    private func clockTime(_ date: Date) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let format = IntegerFormatStyle<Int>.number.precision(.integerLength(2))
        return "\((parts.hour ?? 0).formatted(format)):\((parts.minute ?? 0).formatted(format))"
    }

    private func point(center: CGPoint, radius: CGFloat, angle: Double) -> CGPoint {
        CGPoint(x: center.x + radius * CGFloat(cos(angle)),
                y: center.y + radius * CGFloat(sin(angle)))
    }

    private func color(for row: TodayTimeline.Row) -> Color {
        switch row.record {
        case .sleep, .sleepTotal: DS.Color.sleep
        case .workout, .plan: DS.Color.activity
        case .habit: DS.Color.positive
        }
    }
}

private struct TodayTimelineStatus: View {
    let status: TodayTimelineHealth.Status
    let localDataPartial: Bool
    let isEmpty: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            switch status {
            case .loading:
                Label("Checking Health Records…", systemImage: "arrow.trianglehead.clockwise.rotate.90")
                    .accessibilityIdentifier("today-timeline-health-loading")
            case .partial:
                Text("Some Health records could not be loaded.")
                    .accessibilityIdentifier("today-timeline-health-partial")
            case .unavailable:
                Text("Health data unavailable")
                    .accessibilityIdentifier("today-timeline-health-unavailable")
            case .loaded:
                if isEmpty && !localDataPartial {
                    Text("No records or plans for this day.")
                        .accessibilityIdentifier("today-timeline-empty")
                }
            }
            if localDataPartial {
                Text("Some saved records could not be loaded.")
                    .accessibilityIdentifier("today-timeline-local-partial")
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }
}

private struct TodayTimelineRowLabel: View {
    let row: TodayTimeline.Row
    let showsDisclosure: Bool
    let healthStatus: TodayTimelineHealth.Status

    @Environment(\.calendar) private var calendar
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        let layout = dynamicType.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .top, spacing: DS.Spacing.md))
        layout {
            if let time = row.time {
                HStack(spacing: DS.Spacing.xs) {
                    Circle()
                        .fill(tint)
                        .frame(width: 7, height: 7)
                        .accessibilityHidden(true)
                    Text(time, format: .dateTime.hour().minute())
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                }
                .fixedSize()
            }
            HStack(spacing: DS.Spacing.sm) {
                if row.time == nil {
                    Image(systemName: symbol)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(tint)
                        .frame(width: DS.Spacing.xxl)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    row.title.font(.subheadline.weight(.semibold))
                    subtitle.font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if showsDisclosure {
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }
        }
    }

    private var symbol: String {
        switch row.record {
        case .sleep, .sleepTotal: "moon.stars"
        case .workout: "figure.run"
        case .habit: "checkmark.circle"
        case .plan: "calendar"
        }
    }

    private var tint: Color {
        switch row.record {
        case .sleep, .sleepTotal: DS.Color.sleep
        case .workout, .plan: DS.Color.activity
        case .habit: DS.Color.positive
        }
    }

    @ViewBuilder private var subtitle: some View {
        switch row.record {
        case .sleep(let sleep):
            Text(timelineDuration(sleep.minutes * 60))
            if !calendar.isDate(sleep.start, inSameDayAs: sleep.end) {
                HStack(spacing: DS.Spacing.xs) {
                    Text("Started")
                    Text(sleep.start, format: .dateTime.month(.abbreviated).day().hour().minute())
                }
                .accessibilityElement(children: .combine)
            }
        case .sleepTotal(let minutes):
            Text(timelineDuration(minutes * 60))
            Text("Daily Total")
        case .workout(let item, let linked):
            HStack(spacing: DS.Spacing.xs) {
                if let minutes = item.durationMinutes { Text(timelineDuration(Double(minutes) * 60)) }
                if linked {
                    Text("Linked to Plan")
                } else if item.workout != nil {
                    Text("Apple Health")
                } else {
                    Text("Completed")
                }
            }
            .accessibilityElement(children: .combine)
        case .habit(let habit):
            Text(habit.valueLabel)
            if habit.isDailyTotal { Text("Daily Total") }
            else if habit.isAutomatic { Text("Automatic Record") }
            else { Text("Life") }
        case .plan(let plan):
            if plan.entry.isRestDay {
                EmptyView()
            } else if plan.entry.isCompleted {
                if plan.missingCompletion {
                    Text(healthStatus == .loading ? "Completion Record Pending" : "Linked workout unavailable")
                } else {
                    Text("Completed on Another Day")
                }
            } else {
                Text("Planned")
            }
        }
    }
}

struct TodayTimelineRecordView: View {
    let row: TodayTimeline.Row
    let healthStatus: TodayTimelineHealth.Status

    var body: some View {
        switch row.record {
        case .workout(let item, _):
            TodayTimelineWorkoutDestination(item: item)
        case .sleep(let sleep):
            sourceDetail(title: "Sleep Record") {
                LabeledContent("Started") {
                    Text(sleep.start, format: .dateTime.month(.abbreviated).day().hour().minute())
                }
                LabeledContent("Ended") {
                    Text(sleep.end, format: .dateTime.month(.abbreviated).day().hour().minute())
                }
                LabeledContent("Sleep") { Text(timelineDuration(sleep.minutes * 60)) }
                Text("Apple Health").foregroundStyle(.secondary)
            }
        case .sleepTotal(let minutes):
            sourceDetail(title: "Sleep Record") {
                Text(timelineDuration(minutes * 60)).font(.title2.bold())
                Text("Daily Total").foregroundStyle(.secondary)
            }
        case .habit(let habit):
            sourceDetail(title: "Habit Record") {
                Text(habit.name).font(.title2.bold())
                Text(habit.valueLabel)
                if let time = row.time { Text(time, format: .dateTime.month(.abbreviated).day().hour().minute()) }
                Text(habit.isDailyTotal ? "Daily Total" : habit.isAutomatic ? "Automatic Record" : "Life")
                    .foregroundStyle(.secondary)
            }
        case .plan(let plan):
            sourceDetail(title: "Workout Plan") {
                Text(plan.title).font(.title2.bold())
                Text(plan.date, format: .dateTime.year().month(.wide).day())
                if let routine = plan.entry.routine {
                    Text(timelineDuration(Double(routine.minutes) * 60))
                    ForEach(routine.exerciseIDs, id: \.self) { id in
                        if let exercise = ExerciseLibraryService.shared.exercise(byID: id) {
                            Text(exercise.localizedName)
                        }
                    }
                } else if let template = plan.template {
                    ForEach(template.exerciseEntries) { entry in
                        Text(entry.exerciseName)
                    }
                }
                ForEach(plan.linked) { item in
                    NavigationLink {
                        TodayTimelineWorkoutDestination(item: item)
                    } label: {
                        LabeledContent(item.displayName) {
                            Text(item.date, format: .dateTime.month(.abbreviated).day().hour().minute())
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if plan.missingCompletion {
                    Text(healthStatus == .loading ? "Completion Record Pending" : "Linked workout unavailable")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func sourceDetail(title: String, @ViewBuilder content: @escaping () -> some View) -> some View {
        ScrollView {
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.md, content: content)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: DS.Layout.rootContentMaxWidth)
            .frame(maxWidth: .infinity)
        }
        .background { DetailWaveBackground() }
        .englishNavigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct TodayTimelineWorkoutDestination: View {
    let item: WorkoutCalendarActuals.Item

    var body: some View {
        Group {
            if let record = item.record {
                ExerciseSessionDetailView(record: record, activityType: item.activityType, displayName: item.displayName,
                                          showHistoryLink: false)
            } else if let workout = item.workout {
                HealthKitWorkoutDetailView(workout: workout)
            }
        }
        .environment(\.workoutRecordIsReadOnly, true)
    }
}

private extension TodayTimeline.Row {
    var title: Text {
        switch record {
        case .sleep: Text("Sleep Ended")
        case .sleepTotal: Text("Sleep")
        case .workout(let item, _): Text(item.displayName)
        case .habit(let item): Text(item.name)
        case .plan(let item): Text(item.title)
        }
    }
}

private extension TodayTimeline.Habit {
    var valueLabel: String {
        if isExplicitlyNotDone { return String(localized: "Not Done") }
        switch action {
        case .skip: return String(localized: "Skipped")
        case .snooze: return String(localized: "Snoozed")
        case .complete:
            switch type {
            case .check: return String(localized: "Completed")
            case .duration: return timelineDuration(value * 60)
            case .count:
                let amount = value.formatted(.number.precision(.fractionLength(0...2)))
                guard let unit, !unit.isEmpty else { return amount }
                return "\(amount) \(unit)"
            }
        }
    }
}

private extension TodayTimeline.Plan {
    var title: String {
        if entry.isRestDay { return String(localized: "Rest Day") }
        return entry.routine?.title ?? template?.name ?? String(localized: "Planned Workout")
    }
}

private func timelineDuration(_ seconds: Double) -> String {
    guard seconds.isFinite, (0...31_622_400).contains(seconds) else { return "—" }
    return Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
}
