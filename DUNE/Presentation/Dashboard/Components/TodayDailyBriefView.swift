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

    @Environment(\.calendar) private var calendar
    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var evidence: TodayBriefEvidence?

    private struct LoadID: Equatable {
        let day: Date
        let calendar: Calendar
        let canReadHealth: Bool
        let revision: Int
    }

    var body: some View {
        DashboardSupportCard {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Text("Daily Brief").font(.headline)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("today-brief-heading")

                if let evidence {
                    summary(evidence)
                    NavigationLink {
                        TodayBriefEvidenceView(day: day, evidence: evidence, historicalSleep: historicalSleep)
                    } label: {
                        CardNavigationHeader { Label("Measurement evidence", systemImage: "waveform.path.ecg") }
                    }
                    .buttonStyle(CardNavigationButtonStyle())
                    .accessibilityIdentifier("today-brief-evidence-link")
                } else {
                    sleepSummary(nil)
                    ProgressView()
                        .accessibilityLabel(Text("Loading measurements"))
                }

                Divider()
                TodayPlannedWorkoutLink(day: day)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task(id: LoadID(day: day, calendar: calendar, canReadHealth: canReadHealth, revision: revision)) {
            await loadEvidence()
        }
    }

    @ViewBuilder
    private func summary(_ evidence: TodayBriefEvidence) -> some View {
        if let comparison = evidence.sleepComparison {
            TodayBriefEvidenceView.sleepInterpretation(comparison)
                .font(DS.Typography.sectionTitle)
                .foregroundStyle(.primary)
                .accessibilityIdentifier("today-brief-sleep-interpretation")
        }
        let metrics = dynamicType.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .top, spacing: DS.Spacing.md))
        metrics {
            sleepSummary(evidence.sleep.reading)
            if let rhr = evidence.restingHeartRate.reading {
                TodayBriefMeasurement(metric: .rhr, value: rhr.value)
                    .accessibilityIdentifier("today-brief-rhr")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if case .missing = evidence.hrv {
            Text(calendar.isDateInToday(day) ? LocalizedStringKey("No HRV reading yet today") : LocalizedStringKey("No HRV reading on this date"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("today-brief-hrv-missing")
        } else if case .unavailable = evidence.hrv {
            Text("HRV could not be loaded")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("today-brief-hrv-unavailable")
        } else if evidence.sleep.reading == nil && evidence.restingHeartRate.reading == nil,
                  let hrv = evidence.hrv.reading {
            TodayBriefMeasurement(metric: .hrv, value: hrv.value)
        }
    }

    @ViewBuilder
    private func sleepSummary(_ reading: VitalSourceDay?) -> some View {
        if let reading {
            TodayBriefMeasurement(metric: .sleep, value: reading.value)
                .accessibilityIdentifier(historicalSleep == nil ? "today-brief-sleep" : "today-date-sleep")
        } else if let historicalSleep {
            LabeledContent("Sleep") {
                switch historicalSleep {
                case .recorded(let minutes):
                    Text(VitalSourceMetric.sleep.formatted(minutes))
                case .noRecord:
                    Text("No record").foregroundStyle(.secondary)
                case .noHealthAccess:
                    Text("Health data unavailable").foregroundStyle(.secondary)
                case .readFailed:
                    Text("Unable to load data.").foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("today-date-sleep")
        }
    }

    private func loadEvidence() async {
        if !canReadHealth { evidence = nil }
        let now = Date.now
        guard let interval = calendar.dateInterval(of: .day, for: day) else { return }
        let asOf = min(now, interval.end.addingTimeInterval(-0.001))
        async let sleep = fetch(.sleep, asOf: asOf)
        async let hrv = fetch(.hrv, asOf: asOf)
        async let rhr = fetch(.rhr, asOf: asOf)
        let result = await TodayBriefEvidence(day: day, asOf: asOf, calendar: calendar, sleep: sleep, hrv: hrv, rhr: rhr)
        guard !Task.isCancelled else { return }
        evidence = result
    }

    private func fetch(_ metric: VitalSourceMetric, asOf: Date) async -> [VitalSourceDay]? {
        guard canReadHealth else { return nil }
        do {
            return try await VitalSourceLoader.fetch(metric, now: asOf)
        } catch {
            AppLogger.ui.error("Today brief could not load \(metric.rawValue, privacy: .public): \(error.localizedDescription)")
            return nil
        }
    }
}

private struct TodayBriefMeasurement: View {
    let metric: VitalSourceMetric
    let value: Double

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Label(metric.title, systemImage: symbol)
                .font(.subheadline.weight(.medium))
            Text(metric.formatted(value))
                .font(DS.Typography.cardScore)
                .foregroundStyle(metric.tint)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch metric {
        case .sleep: "moon.stars"
        case .rhr: "heart"
        case .hrv: "waveform.path.ecg"
        }
    }
}

private struct TodayPlannedWorkoutLink: View {
    let day: Date

    @Environment(\.calendar) private var calendar
    @State private var planStore = WeeklyWorkoutPlanStore.shared

    @ViewBuilder
    var body: some View {
        let planned = planStore.plan.pendingWorkouts(on: day, calendar: calendar)
        if let first = planned.first {
            NavigationLink {
                TodayPlannedWorkoutsView(day: day, calendar: calendar)
            } label: {
                CardNavigationHeader {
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
                            .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .buttonStyle(CardNavigationButtonStyle())
            .accessibilityIdentifier("today-brief-planned-link")
        } else if !planStore.isReadable {
            Text("The workout plan could not be loaded.")
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("today-brief-plan-unavailable")
        } else if planStore.plan.isRestDay(on: day, calendar: calendar) {
            Label("This is a planned rest day.", systemImage: "moon.zzz")
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("today-brief-rest-day")
        } else if planStore.plan.items(on: day, calendar: calendar).contains(where: \.isCompleted) {
            Text("Planned workouts completed")
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("today-brief-plan-completed")
        } else {
            Text("No workout planned yet.")
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("today-brief-no-plan")
        }
    }
}

struct TodayBriefEvidenceView: View {
    let day: Date
    let evidence: TodayBriefEvidence
    let historicalSleep: TodayHistoricalSleep?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Text(day.formatted(date: .complete, time: .omitted))
                    .font(.headline)
                    .accessibilityIdentifier("today-brief-evidence-date")
                HeroCard(tintColor: DS.Color.sleep) {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        if let sleep = evidence.sleep.reading {
                            TodayBriefMeasurement(metric: .sleep, value: sleep.value)
                            Text(sleep.measuredAt, format: .dateTime.hour().minute())
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if let comparison = evidence.sleepComparison {
                                sleepComparison(comparison, minutes: sleep.value)
                            }
                            NavigationLink {
                                WellnessVitalSourceDetailsView(metric: .sleep, day: sleep)
                            } label: {
                                CardNavigationHeader {
                                    Label("Measurement sources", systemImage: "waveform.path.ecg")
                                }
                            }
                            .buttonStyle(CardNavigationButtonStyle())
                            .accessibilityValue(Text(VitalSourceMetric.sleep.formatted(sleep.value)))
                            .accessibilityIdentifier("today-brief-source-sleep")
                        } else if case .recorded(let minutes) = historicalSleep {
                            TodayBriefMeasurement(metric: .sleep, value: minutes)
                            Text("Measurement sources unavailable")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            evidenceRow(.sleep, source: evidence.sleep)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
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
            .padding(DS.Spacing.lg)
            .frame(maxWidth: DS.Layout.rootContentMaxWidth)
            .frame(maxWidth: .infinity)
        }
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Measurement Evidence")
    }

    private func sleepComparison(_ comparison: TodayBriefEvidence.SleepComparison, minutes: Double) -> some View {
        let average = VitalSourceMetric.sleep.formatted(comparison.averageMinutes)
        let maximum = max(1, minutes, comparison.averageMinutes)
        return VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            ProgressView(value: minutes, total: maximum)
                .tint(DS.Color.sleep)
                .accessibilityHidden(true)
            Text("Previous 14 days · Average \(average)")
                .font(.subheadline.weight(.medium))
                .accessibilityIdentifier("today-brief-sleep-average")
            ProgressView(value: comparison.averageMinutes, total: maximum)
                .tint(DS.Color.sleep.opacity(0.6))
                .accessibilityHidden(true)
            Text("Nights measured: \(comparison.measuredDays.formatted())")
                .font(.caption)
                .foregroundStyle(.secondary)
            Self.sleepInterpretation(comparison)
                .font(.subheadline.weight(.semibold))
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
                CardNavigationHeader {
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Text(metric.title)
                        Text(metric.formatted(reading.value))
                            .font(.headline)
                            .foregroundStyle(metric.tint)
                        Text(reading.measuredAt, format: .dateTime.hour().minute())
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .buttonStyle(CardNavigationButtonStyle())
            .accessibilityIdentifier("today-brief-source-\(metric.rawValue)")
        case .missing:
            LabeledContent(metric.title) { Text("No record").foregroundStyle(.secondary) }
                .accessibilityIdentifier("today-brief-source-missing-\(metric.rawValue)")
        case .unavailable:
            LabeledContent(metric.title) { Text("Unable to load data.").foregroundStyle(.secondary) }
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
