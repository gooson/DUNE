import SwiftData
import SwiftUI

struct TodayEnergyCard<Destination: View>: View {
    let estimate: TodayEnergyEstimate?
    let showsExample: Bool
    let availability: TodayEnergyAvailability
    let day: Date
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        HeroCard(tintColor: .accentColor) {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                HStack(spacing: DS.Spacing.xs) {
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
                }
                TodayEnergyReadout(point: estimate?.latest, showsExample: showsExample, availability: availability)
                if let estimate, estimate.points.count > 1 {
                    TodayEnergyMiniTrend(estimate: estimate)
                }
                if let estimate,
                   let snapshot = HeroShareSnapshot.energy(estimate, day: day, isExample: showsExample) {
                    HStack {
                        Spacer(minLength: 0)
                        HeroShareButton(snapshot: snapshot)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct TodayEnergyReadout: View {
    let point: TodayEnergyEstimate.Point?
    let showsExample: Bool
    let availability: TodayEnergyAvailability
    var isDetail = false

    @Environment(\.locale) private var locale

    var body: some View {
        HStack(alignment: .center, spacing: DS.Spacing.sm) {
            if let point {
                let formatted = (Double(point.percent) / 100)
                    .formatted(.percent.precision(.fractionLength(0)).locale(locale))
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(verbatim: formatted)
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .accessibilityLabel(Text("Energy estimate \(formatted)"))
                        .accessibilityIdentifier("today-energy-estimate")
                    if !showsExample {
                        Text("Estimate").font(.caption).foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                }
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
                    if showsExample {
                        Text("Example Estimate").foregroundStyle(Color.primary.opacity(0.8))
                    }
                } else {
                    Text(missingEstimateLabel)
                        .multilineTextAlignment(.trailing)
                        .accessibilityIdentifier("today-energy-unavailable")
                }
            }
            .font(.caption)
        }
    }

    private var missingEstimateLabel: LocalizedStringKey {
        switch availability {
        case .loading: "Loading Health Records"
        case .recordsUnavailable: "Some Records Are Unavailable"
        case .ready: "More Health Records Needed"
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
            .frame(width: isDetail ? 100 : 92, height: isDetail ? 30 : 28)
            Capsule().fill(DS.Color.hrv.opacity(point == nil ? 0.5 : 1)).frame(width: 4, height: 10)
        }
    }
}

struct TodayEnergyView: View {
    let window: TodayEnergyWindow
    let example: TodayEnergyExample?
    let estimate: TodayEnergyEstimate?
    let availability: TodayEnergyAvailability
    let timeline: TodayTimeline
    let healthStatus: TodayTimelineHealth.Status
    let localDataPartial: Bool
    let canReadHealth: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selectedID: TodayEnergyWindow.Period.ID?
    @State private var showsInputs = false
    @State private var inputSnapshot: TodayEnergyInputStatusView?
    @State private var samples: [HRVSample] = []
    @State private var signalStatus: SignalStatus = .loading
    @State private var eveningHealth = WorkoutCalendarActualsModel()
    @Query private var eveningLocal: [ExerciseRecord]
    private let calendar: Calendar

    init(window: TodayEnergyWindow, example: TodayEnergyExample?, estimate: TodayEnergyEstimate?,
         availability: TodayEnergyAvailability, timeline: TodayTimeline,
         healthStatus: TodayTimelineHealth.Status, localDataPartial: Bool, canReadHealth: Bool,
         calendar: Calendar) {
        self.window = window
        self.example = example
        self.estimate = estimate
        self.availability = availability
        self.timeline = timeline
        self.healthStatus = healthStatus
        self.localDataPartial = localDataPartial
        self.canReadHealth = canReadHealth
        self.calendar = calendar
        // Fetch previous-day starts so a workout underway at the left edge can still appear.
        let start = calendar.startOfDay(for: window.interval.start)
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
        DateInterval(start: calendar.startOfDay(for: window.interval.start), end: window.midnight)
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
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text(window.midnight, format: .dateTime.year().month(.wide).day().weekday(.wide))
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("today-energy-detail")
                    Button {
                        openInputs()
                    } label: {
                        HStack(spacing: DS.Spacing.xs) {
                            Text(recordsAreLoading ? "Loading Health Records" : "Input Status")
                            Image(systemName: "chevron.forward")
                                .font(.caption.weight(.semibold))
                                .accessibilityHidden(true)
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(recordsAreLoading)
                    .accessibilityIdentifier("today-energy-inputs")
                }
                HeroCard(tintColor: .accentColor) {
                    VStack(alignment: .leading, spacing: DS.Spacing.md) {
                        TodayEnergyReadout(point: estimate?.latest, showsExample: example != nil,
                                           availability: availability, isDetail: true)
                        chartCard
                    }
                }
                selectionCard
            }
            .padding(DS.Spacing.lg)
            .padding(.bottom, DS.Spacing.xl)
            .frame(maxWidth: DS.Layout.rootContentMaxWidth)
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("today-energy-scroll")
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Energy Balance")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showsInputs) {
            if let inputSnapshot { inputSnapshot }
        }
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
            Text(estimate == nil ? "Recorded Timeline" : "Energy Timeline")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Self.dateRange(window.interval)
            if example == nil, availability == .ready {
                Text(estimate == nil
                     ? "At least 90 minutes of recorded sleep are needed."
                     : "Estimated from sleep, time awake, and recorded workouts.")
                    .font(.caption)
                    .foregroundStyle(Color.primary.opacity(0.8))
            }

            TodayEnergyChart(window: window, period: period, observations: observations,
                             samples: samples, estimate: estimate)
            HStack(spacing: DS.Spacing.sm) {
                Label {
                    Text("Sleep")
                } icon: {
                    Capsule().fill(DS.Color.sleep).frame(width: 13, height: 5)
                }
                Label {
                    Text("Workout")
                } icon: {
                    RoundedRectangle(cornerRadius: 1).fill(DS.Color.activity).frame(width: 7, height: 7)
                }
                Label {
                    Text("HRV")
                } icon: {
                    Rectangle().fill(Color.primary.opacity(0.75)).frame(width: 5, height: 5).rotationEffect(.degrees(45))
                }
            }
            .font(.caption)
            .foregroundStyle(Color.primary.opacity(0.8))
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
                    Self.dateRange(period.interval)
                    if example?.showsGap(in: period.interval) == true {
                        Text("Estimate Gap")
                            .foregroundStyle(Color.primary.opacity(0.8))
                            .accessibilityIdentifier("today-energy-gap")
                    }
                    let matching = observations.filter { period.contains(start: $0.start, end: $0.end) }
                    let sample = latestSignal(in: period.interval)
                    if matching.isEmpty && sample == nil {
                        if recordsAreLoading {
                            Text("Loading Health Records").foregroundStyle(Color.primary.opacity(0.8))
                        } else if recordsArePartial {
                            Text("Some Records Are Unavailable").foregroundStyle(Color.primary.opacity(0.8))
                        } else {
                            Text("No Records in This Period").foregroundStyle(Color.primary.opacity(0.8))
                        }
                    }
                    ForEach(matching) { record in links.sourceLink(record.row) }
                    if let sample { links.signalLink(sample) }
                    if example != nil, !matching.isEmpty || sample != nil {
                        Text("Records and example estimates share a timeline.")
                            .font(.caption)
                            .foregroundStyle(Color.primary.opacity(0.8))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func openInputs() {
        // Resolve SwiftData-backed rows before pushing. The destination has no query dependency.
        let current = observations
        inputSnapshot = TodayEnergyInputStatusView(
            sleep: current.filter(\.isSleep).map(\.row) + sleepTotals,
            workouts: current.filter { !$0.isSleep }.map(\.row),
            signal: samples.max { $0.date < $1.date },
            showsLoading: recordsAreLoading, showsPartial: recordsArePartial,
            showsMissingSignal: signalStatus == .loaded, links: links
        )
        showsInputs = true
    }

    private var sleepTotals: [TodayTimeline.Row] {
        timeline.untimed.filter { row in
            if case .sleepTotal = row.record { return true }
            return false
        }
    }

    private var links: TodayEnergyRecordLinks {
        TodayEnergyRecordLinks(healthStatus: healthStatus, showsExample: example != nil)
    }

    fileprivate static func dateRange(_ interval: DateInterval) -> some View {
        HStack(spacing: DS.Spacing.xs) {
            Text(interval.start, format: .dateTime.month(.abbreviated).day().hour().minute())
            Text(verbatim: "–")
            Text(interval.end, format: .dateTime.month(.abbreviated).day().hour().minute())
        }
        .font(.caption)
        .foregroundStyle(Color.primary.opacity(0.8))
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

private struct TodayEnergyInputStatusView: View {
    let sleep: [TodayTimeline.Row]
    let workouts: [TodayTimeline.Row]
    let signal: HRVSample?
    let showsLoading: Bool
    let showsPartial: Bool
    let showsMissingSignal: Bool
    let links: TodayEnergyRecordLinks

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Text("Input Status")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("today-energy-input-detail")

                if showsLoading {
                    Label("Loading Health Records", systemImage: "clock")
                } else if showsPartial {
                    Label("Some Records Are Unavailable", systemImage: "exclamationmark.circle")
                }
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        Text("Sleep").font(.headline)
                        ForEach(sleep) { links.sourceLink($0) }
                        if sleep.isEmpty && !showsLoading {
                            Text("No Sleep Records").foregroundStyle(Color.primary.opacity(0.8))
                        }
                        Divider()
                        Text("Workout").font(.headline)
                        ForEach(workouts) { links.sourceLink($0) }
                        if workouts.isEmpty && !showsLoading {
                            Text("No Workout Records").foregroundStyle(Color.primary.opacity(0.8))
                        }
                        Divider()
                        Text("HRV").font(.headline)
                        if let signal {
                            links.signalLink(signal)
                        } else if showsMissingSignal {
                            Text("No HRV Records").foregroundStyle(Color.primary.opacity(0.8))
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
}

@MainActor
private struct TodayEnergyRecordLinks {
    let healthStatus: TodayTimelineHealth.Status
    let showsExample: Bool

    func sourceLink(_ row: TodayTimeline.Row) -> some View {
        NavigationLink {
            TodayTimelineRecordView(row: row, healthStatus: healthStatus)
        } label: {
            rowLabel {
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    switch row.record {
                    case .sleep(let sleep):
                        Text("Sleep Record")
                        TodayEnergyView.dateRange(DateInterval(start: sleep.start, end: sleep.end))
                    case .sleepTotal:
                        Text("Daily Sleep Total")
                    case .workout(let workout, _):
                        Text(workout.displayName)
                        if let observation = TodayEnergyObservation(row: row), observation.end > observation.start {
                            TodayEnergyView.dateRange(DateInterval(start: observation.start, end: observation.end))
                        } else {
                            Text(workout.date, format: .dateTime.hour().minute())
                                .font(.caption)
                                .foregroundStyle(Color.primary.opacity(0.8))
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

    func signalLink(_ sample: HRVSample) -> some View {
        NavigationLink {
            ScrollView {
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        LabeledContent("HRV") {
                            Text(Int(sample.value.rounded()).formattedWithSeparator + " ms")
                        }
                        Text(sample.date, format: .dateTime.month(.abbreviated).day().hour().minute())
                        Text(showsExample ? "Example Record" : "Apple Health").foregroundStyle(Color.primary.opacity(0.8))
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
                        .foregroundStyle(Color.primary.opacity(0.8))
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
