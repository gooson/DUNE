import SwiftUI
import SwiftData

enum TodayHistoricalSleep {
    case recorded(Double)
    case noRecord
    case noHealthAccess
    case readFailed
}

struct TodayDailyBriefView: View {
    let day: Date
    let canReadHealth: Bool
    var revision = 0
    var historicalSleep: TodayHistoricalSleep?
    var workouts: [TodayInsight.Workout] = []
    var completion: TodayInsight.Completion?
    var activityPartial = false
    var activityLoading = false
    var retryActivity: (() -> Void)?

    @Environment(\.calendar) private var calendar
    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    private var style: InsightStyle { InsightStyle(theme: theme, colorScheme: colorScheme) }

    @State private var read: Read?
    @State private var stepRead: StepRead?
    @State private var retry = 0

    private struct Scope: Equatable {
        let day: Date
        let calendar: Calendar
        let canReadHealth: Bool
    }

    private struct Request: Equatable {
        let scope: Scope
        let revision: Int
        let retry: Int
    }

    private struct StepRequest: Equatable {
        let read: Request
        let window: Int
    }

    private struct Read {
        let scope: Scope
        let evidence: TodayBriefEvidence
        let cutoff: Date
    }

    private struct StepRead {
        let scope: Scope
        let cutoff: Date
        let value: Double?
        let failed: Bool
    }

    var body: some View {
        TimelineView(.everyMinute) { _ in
            let now = DashboardClock.now()
            let scope = Scope(day: day, calendar: calendar, canReadHealth: canReadHealth)
            let historical = day < calendar.startOfDay(for: now)
            let includesSteps = !historical && calendar.component(.hour, from: now) >= 17
            let request = Request(scope: scope, revision: revision, retry: retry)
            let seconds = now.timeIntervalSinceReferenceDate
            let stepRequest = includesSteps && canReadHealth
                ? StepRequest(read: request, window: Int(seconds / 300)) : nil
            let current = read.flatMap { $0.scope == scope ? $0 : nil }
            let steps = includesSteps ? stepRead.flatMap { $0.scope == scope ? $0 : nil } : nil
            let insight = current.map { snapshot(for: $0, steps: steps, now: now, historical: historical) }

            let landscape = insight?.landscape ?? TodayInsightLandscape(date: now, calendar: calendar, historical: historical)
            TodayInsightHeroCard(landscape: landscape) {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    header(snapshot: insight, historical: historical)
                    if let insight {
                        insightSummary(insight)
                        Divider()
                        evidenceFooter(insight)
                    } else {
                        ProgressView()
                            .accessibilityLabel(Text("Loading measurements"))
                    }

                    TodayPlannedWorkoutLink(day: day, showsEmptyPlan: insight?.hasReading == true)
                    if let insight, let share = HeroShareSnapshot.todayInsight(insight) {
                        HStack {
                            Spacer(minLength: 0)
                            HeroShareButton(snapshot: share, tint: style.ink)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(style.ink)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("today-insight-card")
            .task(id: request) {
                await load(request, now: now)
            }
            .task(id: stepRequest) {
                guard let stepRequest else { return }
                await loadSteps(scope: stepRequest.read.scope, cutoff: now)
            }
        }
    }

    private func header(snapshot: TodayInsightSnapshot?, historical: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                heading(historical: historical)
                Spacer(minLength: DS.Spacing.sm)
                if let snapshot, !historical { cutoff(snapshot) }
            }
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                heading(historical: historical)
                if let snapshot, !historical { cutoff(snapshot) }
            }
        }
    }

    private func heading(historical: Bool) -> some View {
        (historical ? Text("Records for \(day.formatted(.dateTime.month(.abbreviated).day()))") : Text("Today Insight"))
            .font(.title3.weight(.semibold))
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("today-brief-heading")
    }

    private func cutoff(_ snapshot: TodayInsightSnapshot) -> some View {
        let time = snapshot.cutoff.formatted(date: .omitted, time: .shortened)
        let caption: Text
        if case .sleep = snapshot.focus {
            caption = Text("Checked at \(time)")
        } else {
            caption = Text("Through \(time)")
        }
        return caption
            .font(.footnote.weight(.semibold).monospacedDigit())
            .padding(.horizontal, DS.Spacing.sm)
            .padding(.vertical, DS.Spacing.xs)
            .background(.thickMaterial, in: Capsule())
    }

    @ViewBuilder
    private func evidenceFooter(_ snapshot: TodayInsightSnapshot) -> some View {
        if case .sleep = snapshot.focus, let comparison = snapshot.evidence.sleepComparison {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Spacing.md) {
                    interpretation(comparison).fixedSize()
                    evidenceLink(snapshot).fixedSize(horizontal: true, vertical: false)
                }
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    interpretation(comparison)
                    evidenceLink(snapshot)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            evidenceLink(snapshot)
        }
    }

    private func interpretation(_ comparison: TodayBriefEvidence.SleepComparison) -> some View {
        TodayBriefEvidenceView.sleepInterpretation(comparison)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(style.mark(theme.metricSleep))
            .accessibilityIdentifier("today-brief-sleep-interpretation")
    }

    private func evidenceLink(_ snapshot: TodayInsightSnapshot) -> some View {
        NavigationLink {
            TodayBriefEvidenceView(snapshot: snapshot)
        } label: {
            HStack(spacing: DS.Spacing.sm) {
                Text("Measurement evidence")
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(style.accent)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(CardNavigationButtonStyle())
        .accessibilityIdentifier("today-brief-evidence-link")
    }

    private func snapshot(for read: Read, steps: StepRead?, now: Date, historical: Bool) -> TodayInsightSnapshot {
        let partial = activityPartial || !canReadHealth || steps?.failed == true
        let activityCutoff = steps?.cutoff ?? now
        var focus = TodayInsight.focus(day: day, now: now, calendar: calendar, workouts: workouts,
                                      completion: completion, steps: steps?.value, partial: partial)
        #if DEBUG
        if isInsightFailureFixture(retry: retry) { focus = .sleep }
        #endif
        let cutoff: Date
        switch focus {
        case .sleep: cutoff = read.cutoff
        case .pending, .workout: cutoff = now
        case .activity:
            cutoff = activityCutoff
            focus = .activity(TodayInsight.activity(day: day, asOf: cutoff, calendar: calendar, workouts: workouts,
                                                    steps: steps?.value, partial: partial))
        }
        return TodayInsightSnapshot(day: day, cutoff: cutoff, historical: historical,
                                    landscape: TodayInsightLandscape(date: now, calendar: calendar, historical: historical),
                                    canReadHealth: canReadHealth, evidence: read.evidence,
                                    historicalSleep: historicalSleep, focus: focus,
                                    activityLoading: activityLoading || (canReadHealth && steps == nil))
    }

    @ViewBuilder
    private func insightSummary(_ snapshot: TodayInsightSnapshot) -> some View {
        TodayInsightHighlight(snapshot: snapshot)
        if case .sleep = snapshot.focus {
            if let sleep = snapshot.evidence.sleep.reading, let comparison = snapshot.evidence.sleepComparison {
                TodayInsightSleepBars(minutes: sleep.value, comparison: comparison, historical: snapshot.historical)
            }
            if snapshot.sleepMinutes != nil, let rhr = snapshot.evidence.restingHeartRate.reading {
                LabeledContent(VitalSourceMetric.rhr.title, value: VitalSourceMetric.rhr.formatted(rhr.value))
                    .font(.subheadline)
                    .accessibilityIdentifier("today-brief-rhr")
            }
            if case .missing = snapshot.evidence.hrv, !snapshot.historical, !snapshot.combinesMissingSleepAndHRV {
                Text("No HRV reading yet today")
                    .font(.caption)
                    .foregroundStyle(style.supportingText)
                    .accessibilityIdentifier("today-brief-hrv-missing")
            } else if case .unavailable = snapshot.evidence.hrv, !snapshot.failed, snapshot.canReadHealth {
                Text("HRV could not be loaded")
                    .font(.caption)
                    .foregroundStyle(style.supportingText)
                    .accessibilityIdentifier("today-brief-hrv-unavailable")
            }
        } else if case .activity(let activity) = snapshot.focus {
            TodayInsightActivityBars(activity: activity)
        }

        if snapshot.failed || snapshot.canReadHealth && snapshot.activityUnavailable {
            Button("Retry") {
                retry += 1
                retryActivity?()
            }
            .buttonStyle(.bordered)
            .tint(style.accent)
            .frame(minHeight: 44)
            .accessibilityIdentifier("today-insight-retry")
        }
    }

    private func load(_ request: Request, now: Date) async {
        let scope = request.scope
        guard let interval = scope.calendar.dateInterval(of: .day, for: scope.day) else { return }
        let cutoff = min(now, interval.end)
        let asOf = min(cutoff, interval.end.addingTimeInterval(-0.001))
        let evidence = await loadVitals(scope: scope, asOf: asOf, retry: request.retry)
        guard !Task.isCancelled else { return }
        read = Read(scope: scope, evidence: evidence, cutoff: cutoff)
    }

    private func loadVitals(scope: Scope, asOf: Date, retry: Int) async -> TodayBriefEvidence {
        #if DEBUG
        if isInsightFailureFixture(retry: retry) {
            return TodayBriefEvidence(day: scope.day, asOf: asOf, calendar: scope.calendar, sleep: nil, hrv: nil, rhr: nil)
        }
        #endif
        async let sleep = fetch(.sleep, asOf: asOf, canRead: scope.canReadHealth)
        async let hrv = fetch(.hrv, asOf: asOf, canRead: scope.canReadHealth)
        async let rhr = fetch(.rhr, asOf: asOf, canRead: scope.canReadHealth)
        return await TodayBriefEvidence(day: scope.day, asOf: asOf, calendar: scope.calendar,
                                        sleep: sleep, hrv: hrv, rhr: rhr)
    }

    #if DEBUG
    private func isInsightFailureFixture(retry: Int) -> Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return retry == 0 && arguments.contains("--uitesting") && arguments.contains("--ui-today-insight-error")
    }
    #endif

    private func loadSteps(scope: Scope, cutoff: Date) async {
        guard let start = scope.calendar.dateInterval(of: .day, for: scope.day)?.start, cutoff > start else { return }
        let result: StepRead
        do {
            let value = try await activitySteps(in: DateInterval(start: start, end: cutoff))
            result = StepRead(scope: scope, cutoff: cutoff, value: value, failed: false)
        } catch {
            AppLogger.ui.notice("Today insight could not read step totals")
            result = StepRead(scope: scope, cutoff: cutoff, value: nil, failed: true)
        }
        guard !Task.isCancelled else { return }
        stepRead = result
    }

    private func activitySteps(in interval: DateInterval) async throws -> Double? {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--uitesting"), arguments.contains("--ui-today-insight-fixture") {
            return 8_426
        }
        #endif
        return try await StepsQueryService(manager: .shared).fetchSteps(in: interval)
    }

    private func fetch(_ metric: VitalSourceMetric, asOf: Date, canRead: Bool) async -> [VitalSourceDay]? {
        guard canRead else { return nil }
        do {
            return try await VitalSourceLoader.fetch(metric, now: asOf)
        } catch {
            AppLogger.ui.notice("Today insight could not read \(metric.rawValue, privacy: .public)")
            return nil
        }
    }
}

private extension VitalSourceMetric {
    func insightTint(for theme: AppTheme) -> Color {
        switch self {
        case .sleep: theme.metricSleep
        case .rhr: theme.metricRHR
        case .hrv: theme.metricHRV
        }
    }
}

private struct TodayPlannedWorkoutLink: View {
    let day: Date
    var showsEmptyPlan = true

    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    @Environment(\.calendar) private var calendar

    private var style: InsightStyle { InsightStyle(theme: theme, colorScheme: colorScheme) }

    @State private var planStore = WeeklyWorkoutPlanStore.shared

    @ViewBuilder
    var body: some View {
        let planned = planStore.plan.pendingWorkouts(on: day, calendar: calendar)
        if let first = planned.first {
            NavigationLink {
                TodayPlannedWorkoutsView(day: day, calendar: calendar)
            } label: {
                CardNavigationHeader(chevronColor: style.accent) {
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Label("Planned Workouts", systemImage: "calendar.day.timeline.left")
                        if planned.count == 1 {
                            Group {
                                if let templateID = first.templateID {
                                    TodayPlannedTemplates(ids: [templateID]) { templates in
                                        Text(WorkoutCalendarPrescription.title(for: first, template: templates.first))
                                    }
                                } else {
                                    Text(WorkoutCalendarPrescription.title(for: first, template: nil))
                                }
                            }
                            .font(.subheadline)
                            .foregroundStyle(style.supportingText)
                        }
                    }
                }
                .frame(minHeight: 44)
            }
            .buttonStyle(CardNavigationButtonStyle())
            .accessibilityIdentifier("today-brief-planned-link")
        } else if !planStore.isReadable {
            Text("The workout plan could not be loaded.")
                .foregroundStyle(style.supportingText)
                .accessibilityIdentifier("today-brief-plan-unavailable")
        } else if planStore.plan.isRestDay(on: day, calendar: calendar) {
            Label("This is a planned rest day.", systemImage: "moon.zzz")
                .foregroundStyle(style.supportingText)
                .accessibilityIdentifier("today-brief-rest-day")
        } else if planStore.plan.items(on: day, calendar: calendar).contains(where: \.isCompleted) {
            Text("Planned workouts completed")
                .foregroundStyle(style.supportingText)
                .accessibilityIdentifier("today-brief-plan-completed")
        } else if showsEmptyPlan {
            Text("No workout planned yet.")
                .font(.footnote)
                .foregroundStyle(style.supportingText)
                .accessibilityIdentifier("today-brief-no-plan")
        }
    }
}

struct TodayBriefEvidenceView: View {
    @State private var snapshot: TodayInsightSnapshot
    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let evidenceTitle = "Measurement Evidence"

    private var style: InsightStyle { InsightStyle(theme: theme, colorScheme: colorScheme) }

    init(snapshot: TodayInsightSnapshot) {
        _snapshot = State(initialValue: snapshot)
    }

    private var day: Date { snapshot.day }
    private var evidence: TodayBriefEvidence { snapshot.evidence }
    private var historicalSleep: TodayHistoricalSleep? { snapshot.historicalSleep }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Group {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        if dynamicTypeSize.isAccessibilitySize {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(verbatim: "Measurement")
                                Text(verbatim: "Evidence")
                            }
                                .font(.title3.bold())
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(Text(verbatim: Self.evidenceTitle))
                                .accessibilityAddTraits(.isHeader)
                                .accessibilityIdentifier("today-insight-evidence-title")
                        }
                        Text(day.formatted(date: .complete, time: .omitted))
                            .font(.headline)
                            .accessibilityIdentifier("today-brief-evidence-date")
                    }
                }
                TodayInsightHeroCard(landscape: snapshot.landscape) {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        TodayInsightEvidenceHeader(snapshot: snapshot)
                        if isSleepFocus, let sleep = evidence.sleep.reading, let comparison = evidence.sleepComparison {
                            TodayInsightSleepBars(minutes: sleep.value, comparison: comparison,
                                                  historical: snapshot.historical)
                            Self.sleepInterpretation(comparison)
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                }
                if case .activity(let activity) = snapshot.focus, !activity.workouts.isEmpty || activity.steps != nil {
                    StandardCard { TodayInsightActivityEvidence(activity: activity) }
                }
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        sleepEvidence
                        Divider()
                        evidenceRow(.hrv, source: evidence.hrv)
                        Divider()
                        evidenceRow(.rhr, source: evidence.restingHeartRate)
                        if let range = evidence.restingHeartRateRange {
                            let lower = range.lowerBound.formatted(.number.precision(.fractionLength(0)))
                            let upper = VitalSourceMetric.rhr.formatted(range.upperBound)
                            LabeledContent("Personal range", value: "\(lower)–\(upper)")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                TodayPlannedWorkoutLink(day: day)
            }
            .foregroundStyle(style.ink)
            .padding(DS.Spacing.lg)
            .frame(maxWidth: DS.Layout.rootContentMaxWidth)
            .frame(maxWidth: .infinity)
        }
        .background { DetailWaveBackground() }
        .englishNavigationTitle(dynamicTypeSize.isAccessibilitySize ? "" : Self.evidenceTitle)
        .navigationBarTitleDisplayMode(dynamicTypeSize.isAccessibilitySize ? .inline : .automatic)
    }

    private var isSleepFocus: Bool {
        if case .sleep = snapshot.focus { return true }
        return false
    }

    private var sleepEvidence: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            if let sleep = evidence.sleep.reading {
                sleepEvidenceValue(sleep.value)
                Text(sleep.measuredAt, format: .dateTime.hour().minute())
                    .font(.caption)
                    .foregroundStyle(style.supportingText)
                if !isSleepFocus, let comparison = evidence.sleepComparison {
                    TodayInsightSleepBars(minutes: sleep.value, comparison: comparison, historical: snapshot.historical)
                    Self.sleepInterpretation(comparison)
                        .font(.subheadline.weight(.semibold))
                }
                NavigationLink {
                    WellnessVitalSourceDetailsView(metric: .sleep, day: sleep)
                } label: {
                    CardNavigationHeader(chevronColor: style.accent) {
                        Label("Measurement sources", systemImage: "waveform.path.ecg")
                    }
                }
                .buttonStyle(CardNavigationButtonStyle())
                .accessibilityValue(Text(VitalSourceMetric.sleep.formatted(sleep.value)))
                .accessibilityIdentifier("today-brief-source-sleep")
            } else if case .recorded(let minutes) = historicalSleep {
                sleepEvidenceValue(minutes)
                Text("Measurement sources unavailable")
                    .font(.caption)
                    .foregroundStyle(style.supportingText)
            } else {
                evidenceRow(.sleep, source: evidence.sleep)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func sleepEvidenceValue(_ minutes: Double) -> some View {
        if case .sleep = snapshot.focus {
            InsightLead(symbol: VitalSourceMetric.sleep.symbolName, tint: theme.metricSleep) {
                Text(VitalSourceMetric.sleep.title)
                Text(VitalSourceMetric.sleep.formatted(minutes))
                    .font(DS.Typography.cardScore.monospacedDigit())
            }
            .accessibilityElement(children: .combine)
        } else {
            LabeledContent(VitalSourceMetric.sleep.title, value: VitalSourceMetric.sleep.formatted(minutes))
                .font(.subheadline)
        }
    }

    @ViewBuilder
    static func sleepInterpretation(_ comparison: TodayBriefEvidence.SleepComparison) -> some View {
        let minutes = abs(comparison.differenceMinutes).formatted()
        switch comparison.differenceMinutes {
        case ..<0: Text("Sleep was \(minutes) min shorter than your recent average.")
        case 0: Text("Sleep matched your recent average.")
        default: Text("Sleep was \(minutes) min longer than your recent average.")
        }
    }

    @ViewBuilder
    private func evidenceRow(_ metric: VitalSourceMetric, source: TodayBriefEvidence.Source) -> some View {
        switch source {
        case .reading(let reading):
            NavigationLink {
                WellnessVitalSourceDetailsView(metric: metric, day: reading)
            } label: {
                CardNavigationHeader(chevronColor: style.accent) {
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Label {
                            Text(metric.title)
                        } icon: {
                            Image(systemName: metric.symbolName)
                                .foregroundStyle(style.mark(metric.insightTint(for: theme)))
                        }
                        Text(metric.formatted(reading.value))
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(style.ink)
                        Text(reading.measuredAt, format: .dateTime.hour().minute())
                            .font(.caption)
                            .foregroundStyle(style.supportingText)
                    }
                }
            }
            .buttonStyle(CardNavigationButtonStyle())
            .accessibilityIdentifier("today-brief-source-\(metric.rawValue)")
        case .missing:
            LabeledContent(metric.title) { Text("No record").foregroundStyle(style.supportingText) }
                .accessibilityIdentifier("today-brief-source-missing-\(metric.rawValue)")
        case .unavailable:
            LabeledContent(metric.title) {
                Text(snapshot.canReadHealth ? LocalizedStringKey("Unable to load data.") : "Health data unavailable")
                    .foregroundStyle(style.supportingText)
            }
            .accessibilityIdentifier("today-brief-source-unavailable-\(metric.rawValue)")
        }
    }
}

struct TodayPlannedWorkoutsView: View {
    let day: Date
    let calendar: Calendar
    @State private var planStore = WeeklyWorkoutPlanStore.shared
    @Query private var snapshots: [HourlyScoreSnapshot]

    init(day: Date, calendar: Calendar) {
        self.day = day
        self.calendar = calendar
        let start = calendar.startOfDay(for: day)
        let end = calendar.dateInterval(of: .day, for: start)?.end ?? start
        _snapshots = Query(filter: #Predicate<HourlyScoreSnapshot> {
            $0.date >= start && $0.date < end && $0.readinessScore != nil
        }, sort: [SortDescriptor(\.date, order: .reverse), SortDescriptor(\.createdAt, order: .reverse)])
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Text(day.formatted(date: .complete, time: .omitted))
                    .font(.headline)
                    .accessibilityIdentifier("today-brief-plan-date")
                readinessCard
                let entries = planStore.plan.pendingWorkouts(on: day, calendar: calendar)
                if entries.isEmpty {
                    Text("No workout planned yet.")
                        .foregroundStyle(.secondary)
                }
                let templateIDs = entries.compactMap(\.templateID)
                if templateIDs.isEmpty {
                    prescriptions(entries, templates: [])
                } else {
                    TodayPlannedTemplates(ids: templateIDs) { templates in
                        prescriptions(entries, templates: templates)
                    }
                }
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: DS.Layout.rootContentMaxWidth)
            .frame(maxWidth: .infinity)
        }
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Planned Workouts")
    }

    private func prescriptions(_ entries: [WeeklyWorkoutPlan.Entry], templates: [WorkoutTemplate]) -> some View {
        ForEach(entries) { entry in
            let template = templates.first { $0.id == entry.templateID }
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    Text(WorkoutCalendarPrescription.title(for: entry, template: template))
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    WorkoutCalendarPrescription(entry: entry, template: template)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var readinessCard: some View {
        let now = Date.now
        let saved = snapshots.lazy.compactMap {
            TodaySavedReadiness(value: $0.readinessScore, date: $0.date, day: day, asOf: now, calendar: calendar)
        }.first
        return StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                if let saved {
                    LabeledContent("Training Readiness") {
                        Text(saved.score.formatted())
                            .font(.title2.bold().monospacedDigit())
                            .accessibilityIdentifier("today-brief-plan-readiness")
                    }
                    LabeledContent("Hourly snapshot") {
                        Text(saved.date, format: .dateTime.hour())
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                } else {
                    Text("No saved readiness for this date")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("today-brief-plan-readiness-missing")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct TodayPlannedTemplates<Content: View>: View {
    @Query private var templates: [WorkoutTemplate]
    let content: ([WorkoutTemplate]) -> Content

    init(ids: [UUID], @ViewBuilder content: @escaping ([WorkoutTemplate]) -> Content) {
        _templates = Query(filter: #Predicate<WorkoutTemplate> { ids.contains($0.id) },
                           sort: [SortDescriptor(\.name)])
        self.content = content
    }

    var body: some View { content(templates) }
}
