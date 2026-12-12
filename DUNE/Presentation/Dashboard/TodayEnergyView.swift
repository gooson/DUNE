import SwiftData
import SwiftUI

struct TodayEnergyCard<Destination: View>: View {
    let example: TodayEnergyExample?
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        HeroCard(tintColor: .accentColor) {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                NavigationLink {
                    destination()
                } label: {
                    HStack {
                        Text("Energy Balance").font(.headline)
                        Spacer(minLength: DS.Spacing.xs)
                        Text("View Energy Timeline")
                            .font(.caption.weight(.semibold))
                            .multilineTextAlignment(.trailing)
                        Image(systemName: "chevron.forward")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("today-energy-open")
                TodayEnergyReadout(point: example?.latest)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct TodayEnergyReadout: View {
    let point: TodayEnergyExample.Point?

    var body: some View {
        HStack(alignment: .center, spacing: DS.Spacing.sm) {
            if let point {
                Text(Double(point.percent) / 100, format: .percent.precision(.fractionLength(0)))
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .accessibilityIdentifier("today-energy-estimate")
            } else {
                Text("—")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .accessibilityHidden(true)
            }
            Spacer(minLength: DS.Spacing.xs)
            VStack(alignment: .trailing, spacing: DS.Spacing.xs) {
                battery
                    .accessibilityHidden(true)
                if let point {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: DS.Spacing.xs) {
                            Text("Last Estimate")
                            Text(point.date, format: .dateTime.hour().minute()).bold()
                        }
                        VStack(alignment: .trailing, spacing: DS.Spacing.xxs) {
                            Text("Last Estimate")
                            Text(point.date, format: .dateTime.hour().minute()).bold()
                        }
                    }
                    .accessibilityElement(children: .combine)
                    Text("Example Estimate").foregroundStyle(.secondary)
                } else {
                    Text("Energy Estimate Not Yet Offered")
                        .multilineTextAlignment(.trailing)
                        .accessibilityIdentifier("today-energy-unavailable")
                }
            }
            .font(.caption)
        }
    }

    private var battery: some View {
        let outline = RoundedRectangle(cornerRadius: DS.Radius.sm)
        return HStack(spacing: 2) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    outline.fill(DS.Color.hrv.opacity(0.10))
                    outline.strokeBorder(
                        DS.Color.hrv,
                        style: StrokeStyle(lineWidth: 1, dash: point == nil ? [3, 3] : [])
                    )
                    if let point {
                        RoundedRectangle(cornerRadius: DS.Radius.sm - 2)
                            .fill(LinearGradient(colors: [DS.Color.hrv.opacity(0.65), DS.Color.hrv],
                                                 startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(0, geometry.size.width - 6) * CGFloat(point.percent) / 100)
                            .padding(3)
                    }
                }
            }
            .frame(width: 92, height: 28)
            Capsule().fill(DS.Color.hrv.opacity(point == nil ? 0.5 : 1)).frame(width: 4, height: 10)
        }
    }
}

struct TodayEnergyView: View {
    let window: TodayEnergyWindow
    let example: TodayEnergyExample?
    let timeline: TodayTimeline
    let healthStatus: TodayTimelineHealth.Status
    let localDataPartial: Bool
    let canReadHealth: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selectedID: TodayEnergyWindow.Period.ID?
    @State private var samples: [HRVSample] = []
    @State private var signalStatus: SignalStatus = .loading
    @State private var eveningHealth = WorkoutCalendarActualsModel()
    @Query private var eveningLocal: [ExerciseRecord]
    private let calendar: Calendar

    init(window: TodayEnergyWindow, example: TodayEnergyExample?, timeline: TodayTimeline,
         healthStatus: TodayTimelineHealth.Status, localDataPartial: Bool, canReadHealth: Bool,
         calendar: Calendar) {
        self.window = window
        self.example = example
        self.timeline = timeline
        self.healthStatus = healthStatus
        self.localDataPartial = localDataPartial
        self.canReadHealth = canReadHealth
        self.calendar = calendar
        let start = window.interval.start
        let end = window.midnight
        _eveningLocal = Query(filter: #Predicate<ExerciseRecord> { $0.date >= start && $0.date < end })
    }

    private enum SignalStatus: Equatable {
        case loading, loaded, unavailable
    }

    private struct SignalRequest: Hashable {
        let day: Date
        let canReadHealth: Bool
    }

    private var recordsAreLoading: Bool {
        healthStatus == .loading || signalStatus == .loading || eveningHealth.isLoading
    }

    private var recordsArePartial: Bool {
        localDataPartial || healthStatus != .loaded || signalStatus == .unavailable
            || eveningHealth.errorMessage != nil || _eveningLocal.fetchError != nil
    }

    private var period: TodayEnergyWindow.Period? {
        window.periods.first { $0.id == selectedID } ?? window.periods.last
    }

    private var observations: [TodayEnergyObservation] {
        (eveningTimeline.timed + timeline.timed).compactMap { row in
            guard let item = TodayEnergyObservation(row: row),
                  window.contains(start: item.start, end: item.end) else { return nil }
            return item
        }
    }

    private var eveningInterval: DateInterval {
        DateInterval(start: window.interval.start, end: window.midnight)
    }

    private var eveningTimeline: TodayTimeline {
        TodayTimeline(interval: eveningInterval, calendar: calendar, now: window.interval.end,
                      sleep: [], records: eveningLocal, workouts: example?.eveningWorkouts ?? (canReadHealth ? eveningHealth.workouts : []),
                      plan: WeeklyWorkoutPlan(), templates: [], habitLogs: [],
                      tombstones: DeletedWorkoutTombstoneStore.shared.tombstonedIDs)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                Text(window.midnight, format: .dateTime.year().month(.wide).day().weekday(.wide))
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("today-energy-detail")
                HeroCard(tintColor: .accentColor) {
                    VStack(alignment: .leading, spacing: DS.Spacing.md) {
                        TodayEnergyReadout(point: example?.latest)
                        chartCard
                    }
                }
                selectionCard
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: DS.Layout.rootContentMaxWidth)
            .frame(maxWidth: .infinity)
        }
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Energy Balance")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: SignalRequest(day: window.midnight, canReadHealth: canReadHealth)) { await loadSignals() }
        .task(id: SignalRequest(day: window.midnight, canReadHealth: canReadHealth)) {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--uitesting") { return }
            #endif
            guard canReadHealth, HealthKitManager.shared.isAvailable else { return }
            await eveningHealth.load(interval: eveningInterval,
                                     tombstonedIDs: DeletedWorkoutTombstoneStore.shared.tombstonedIDs)
        }
    }

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text(example == nil ? "Recorded Timeline" : "Energy Timeline")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            dateRange(window.interval)
            if example == nil {
                Text("Explore the records available for this day.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            TodayEnergyChart(window: window, period: period, observations: observations,
                             samples: samples, example: example)
            HStack(spacing: DS.Spacing.sm) {
                Text("Sleep").foregroundStyle(DS.Color.sleep)
                Text("Workout").foregroundStyle(DS.Color.activity)
                Text("HRV").foregroundStyle(.secondary)
            }
            .font(.caption)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 210 : 75))],
                      alignment: .leading, spacing: DS.Spacing.xs) {
                ForEach(window.periods) { candidate in
                    Button {
                        selectedID = candidate.id
                    } label: {
                        Label(candidate.id.title,
                              systemImage: candidate.id == period?.id ? "checkmark.circle.fill" : "circle")
                        .font(.caption.weight(.semibold))
                        .padding(DS.Spacing.xs)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .background(
                            Color.accentColor.opacity(candidate.id == period?.id ? 0.16 : 0.05),
                            in: RoundedRectangle(cornerRadius: DS.Radius.sm)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(candidate.id == period?.id ? .isSelected : [])
                    .accessibilityIdentifier("today-energy-period-" + candidate.id.rawValue)
                }
            }
        }
    }

    private var selectionCard: some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                if let period {
                    Text(period.id.title)
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("today-energy-selection")
                    dateRange(period.interval)
                    if example?.showsGap(in: period.interval) == true {
                        Text("Estimate Gap")
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("today-energy-gap")
                    }
                    let matching = observations.filter { period.contains(start: $0.start, end: $0.end) }
                    let sample = latestSignal(in: period.interval)
                    if matching.isEmpty && sample == nil {
                        if recordsAreLoading {
                            Text("Loading Health Records").foregroundStyle(.secondary)
                        } else if recordsArePartial {
                            Text("Some Records Are Unavailable").foregroundStyle(.secondary)
                        } else {
                            Text("No Records in This Period").foregroundStyle(.secondary)
                        }
                    }
                    ForEach(matching) { record in sourceLink(record.row) }
                    if let sample { signalLink(sample) }
                    if example != nil, !matching.isEmpty || sample != nil {
                        Text("Records and example estimates share a timeline.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                NavigationLink {
                    inputs
                } label: {
                    rowLabel {
                        Text("Input Status").font(.subheadline.weight(.semibold))
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("today-energy-inputs")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var inputs: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Text("Input Status")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("today-energy-input-detail")
                if recordsAreLoading {
                    Label("Loading Health Records", systemImage: "clock")
                } else if recordsArePartial {
                    Label("Some Records Are Unavailable", systemImage: "exclamationmark.circle")
                }
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        Text("Sleep").font(.headline)
                        ForEach(observations.filter(\.isSleep)) { sourceLink($0.row) }
                        ForEach(timeline.untimed.filter { if case .sleepTotal = $0.record { true } else { false } }) {
                            sourceLink($0)
                        }
                        if !observations.contains(where: \.isSleep)
                            && !timeline.untimed.contains(where: { if case .sleepTotal = $0.record { true } else { false } }) {
                            Text("No Sleep Records").foregroundStyle(.secondary)
                        }
                        Divider()
                        Text("Workout").font(.headline)
                        ForEach(observations.filter { !$0.isSleep }) { sourceLink($0.row) }
                        if !observations.contains(where: { !$0.isSleep }) {
                            Text("No Workout Records").foregroundStyle(.secondary)
                        }
                        Divider()
                        Text("HRV").font(.headline)
                        if let last = samples.max(by: { $0.date < $1.date }) {
                            signalLink(last)
                        } else if signalStatus == .loaded {
                            Text("No HRV Records").foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: DS.Layout.rootContentMaxWidth)
            .frame(maxWidth: .infinity)
        }
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Input Status")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func sourceLink(_ row: TodayTimeline.Row) -> some View {
        NavigationLink {
            TodayTimelineRecordView(row: row, healthStatus: healthStatus)
        } label: {
            rowLabel {
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    switch row.record {
                    case .sleep(let sleep):
                        Text("Sleep Record")
                        dateRange(DateInterval(start: sleep.start, end: sleep.end))
                    case .sleepTotal:
                        Text("Daily Sleep Total")
                    case .workout(let workout, _):
                        Text(workout.displayName)
                        if let end = workout.workout?.endedAt, end > workout.date {
                            dateRange(DateInterval(start: workout.date, end: end))
                        } else {
                            Text(workout.date, format: .dateTime.hour().minute())
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    case .habit, .plan:
                        EmptyView()
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("today-energy-record-" + row.id)
    }

    private func signalLink(_ sample: HRVSample) -> some View {
        NavigationLink {
            ScrollView {
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        LabeledContent("HRV") {
                            Text(Int(sample.value.rounded()).formattedWithSeparator + " ms")
                        }
                        Text(sample.date, format: .dateTime.month(.abbreviated).day().hour().minute())
                        Text(example == nil ? "Apple Health" : "Example Record").foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(DS.Spacing.lg)
                .frame(maxWidth: DS.Layout.rootContentMaxWidth)
                .frame(maxWidth: .infinity)
            }
            .background { DetailWaveBackground() }
            .englishNavigationTitle("HRV")
            .navigationBarTitleDisplayMode(.inline)
        } label: {
            rowLabel {
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text("HRV")
                    Text(sample.date, format: .dateTime.hour().minute())
                        .foregroundStyle(.secondary)
                        .font(.caption)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("today-energy-record-hrv")
    }

    private func rowLabel<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack {
            content()
            Spacer(minLength: DS.Spacing.xs)
            Image(systemName: "chevron.forward")
                .font(.caption.weight(.semibold))
                .accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private func dateRange(_ interval: DateInterval) -> some View {
        HStack(spacing: DS.Spacing.xs) {
            Text(interval.start, format: .dateTime.month(.abbreviated).day().hour().minute())
            Text(verbatim: "–")
            Text(interval.end, format: .dateTime.month(.abbreviated).day().hour().minute())
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private func latestSignal(in interval: DateInterval) -> HRVSample? {
        samples.filter { $0.date >= interval.start && $0.date < interval.end }.max { $0.date < $1.date }
    }

    private func loadSignals() async {
        if let example {
            samples = example.samples
            signalStatus = .loaded
            return
        }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--uitesting") {
            signalStatus = .unavailable
            return
        }
        #endif
        guard canReadHealth, HealthKitManager.shared.isAvailable else {
            samples = []
            signalStatus = .unavailable
            return
        }
        signalStatus = .loading
        do {
            let result = try await HRVQueryService(manager: .shared)
                .fetchHRVSamples(start: window.interval.start, end: window.interval.end)
            guard !Task.isCancelled else { return }
            samples = result.filter { $0.value.isFinite && (1...500).contains($0.value)
                && window.contains(start: $0.date, end: $0.date) }
            signalStatus = .loaded
        } catch {
            guard !Task.isCancelled else { return }
            signalStatus = .unavailable
        }
    }
}

private extension TodayEnergyWindow.Period.ID {
    var title: LocalizedStringKey {
        switch self {
        case .night: "Night"
        case .morning: "Morning"
        case .afternoon: "Afternoon"
        case .evening: "Evening"
        }
    }
}
