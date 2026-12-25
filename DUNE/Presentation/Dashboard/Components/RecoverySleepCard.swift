import SwiftUI
import Charts

/// Keep the displayed total, sharing and overnight comparisons on the same wake day.
struct RecoveryNight {
    struct ID: Equatable {
        let revision: Date
        let day: Date
        let timeZone: TimeZone
    }

    var id: ID { ID(revision: revision, day: day, timeZone: calendar.timeZone) }
    let revision: Date
    let day: Date
    let isHistorical: Bool
    let calendar: Calendar
    let timeline: NightSleepTimeline?
    let mirroredSleep: [SleepDailySample]?
    let minutes: Double

    init?(revision: Date, day: Date, calendar: Calendar, metricDate: Date?,
          stages: [SleepStage], mirroredSleep: [SleepDailySample]?) {
        guard let metricDate else { return nil }
        let recordedDay = calendar.startOfDay(for: metricDate)
        let today = calendar.startOfDay(for: day)
        guard recordedDay <= today else { return nil }
        let timeline = mirroredSleep == nil ? NightSleepTimeline.primary(stages: stages) : nil
        let minutes = timeline.map { $0.sleepDuration / 60 } ??
            mirroredSleep?.sleepMinutesByDay(calendar: calendar)[recordedDay]
        guard let minutes, NightSleepInsights.Vital.Kind.sleepDuration.accepts(minutes) else { return nil }
        self.revision = revision
        self.day = recordedDay
        self.isHistorical = recordedDay < today
        self.calendar = calendar
        self.timeline = timeline
        self.mirroredSleep = mirroredSleep
        self.minutes = minutes
    }

    func load() async -> NightSleepInsights {
        if let scenario = NightSleepFlowFixture.scenario, mirroredSleep == nil {
            return NightSleepFlowFixture.insights(scenario: scenario, day: day, calendar: calendar,
                                                  sleepMinutes: minutes)
        }
        return await NightSleepInsightsQueryService().fetch(
            day: day, calendar: calendar, timeline: timeline, sleepMinutes: minutes,
            mirroredMinutes: mirroredSleep?.sleepMinutesByDay(calendar: calendar)
        )
    }
}

/// Consolidated recovery & sleep card combining sleep deficit gauge with sleep-related insights.
/// Replaces the separate SleepDeficitBadgeView and sleep-category InsightCards.
struct RecoverySleepCard: View {
    let sleepDeficit: SleepDeficitAnalysis?
    let sleepInsights: [InsightCardData]
    let sleepMetric: HealthMetric?
    var day: Date? = nil
    var night: RecoveryNight? = nil
    var hasShortViewport = false
    let onDismissInsight: (String) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var insights: NightSleepInsights?
    @State private var loadedNight: RecoveryNight.ID?
    @State private var visible = false

    private var currentInsights: NightSleepInsights? {
        guard let night, loadedNight == night.id else { return nil }
        return insights
    }

    var body: some View {
        if shouldShow {
            StandardCard(padding: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    header
                    sleepSummary
                    if hasShortViewport { actions }
                    if let insights = currentInsights {
                        Divider()
                        NightSleepVitalsCard(vitals: insights.vitals, embedded: true)
                        Divider()
                        NightSleepTrendCard(trend: insights.trend, embedded: true)
                    } else {
                        sleepHistory
                    }
                    insightRows
                    if !hasShortViewport { actions }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("dashboard-recovery-sleep-card")
            .onScrollVisibilityChange(threshold: 0.01) { visible = $0 }
            .task(id: visible ? night?.id : nil) {
                guard let night else {
                    insights = nil
                    loadedNight = nil
                    return
                }
                guard visible, loadedNight != night.id else { return }
                let result = await night.load()
                guard !Task.isCancelled else { return }
                insights = result
                loadedNight = night.id
            }
        }
    }

    private var shouldShow: Bool {
        hasValidSleep || hasValidDeficit || !sleepInsights.isEmpty
    }

    @ViewBuilder
    private var actions: some View {
        if let share = HeroShareSnapshot.recovery(sleepMetric: sleepMetric, deficit: sleepDeficit,
                                                  day: night?.day ?? day ?? sleepMetric?.date ?? deficitDate,
                                                  primaryMinutes: night?.minutes) {
            ShareCardFooter {
                HStack(spacing: DS.Spacing.md) {
                    if let night {
                        NightSleepNavigationRow(
                            destination: night.isHistorical ? .recorded(night.day) : .detail,
                            title: night.isHistorical ? "Sleep Record" : "Last Night’s Sleep",
                            icon: "waveform.path", identifier: "dashboard-recovery-night-link"
                        )
                    }
                    HeroShareButton(snapshot: share)
                }
            }
        }
    }

    private var hasValidSleep: Bool {
        if night != nil { return true }
        guard let metric = sleepMetric else { return false }
        return metric.value.isFinite && metric.value > 0
    }

    private var hasValidDeficit: Bool {
        guard let deficit = sleepDeficit else { return false }
        return deficit.level != .insufficient && deficit.weeklyDeficit.isFinite && deficit.weeklyDeficit >= 0
    }

    private var deficitDate: Date {
        sleepDeficit?.dailyDeficits.last?.date ?? .distantPast
    }

    // MARK: - Header

    @ViewBuilder
    private var sleepSummary: some View {
        if hasValidSleep && hasValidDeficit && !dynamicTypeSize.isAccessibilitySize {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .bottom, spacing: 12) {
                    lastSleep.fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    deficitRow.fixedSize(horizontal: true, vertical: false)
                }
                stackedSummary
            }
        } else if hasValidSleep || hasValidDeficit {
            stackedSummary
        }
    }

    private var stackedSummary: some View {
        VStack(alignment: .leading, spacing: 8) {
            lastSleep
            deficitRow
        }
    }

    @ViewBuilder
    private var header: some View {
        if let metric = sleepMetric, hasValidSleep {
            NavigationLink(value: metric) {
                CardNavigationHeader {
                    headerTitle
                }
            }
            .buttonStyle(CardNavigationButtonStyle())
            .accessibilityHint("Sleep Details")
            .accessibilityIdentifier("dashboard-recovery-sleep-details")
        } else {
            headerTitle
        }
    }

    private var headerTitle: some View {
        Label {
            Text("Recovery & Sleep")
                .foregroundStyle(.primary)
        } icon: {
            Image(systemName: "bed.double.fill")
                .foregroundStyle(DS.Color.sleep)
        }
        .font(.headline)
    }

    @ViewBuilder
    private var lastSleep: some View {
        if let minutes = night?.minutes.rounded() ?? sleepMetric?.value,
           let recordedDay = night?.day ?? sleepMetric?.date, hasValidSleep {
            VStack(alignment: .leading, spacing: 4) {
                Text("Last Sleep")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(minutes.hoursMinutesFormatted)
                    .font(.system(.title, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("dashboard-recovery-last-sleep-value")
                Text(recordedDay, format: .dateTime.month(.abbreviated).day())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("dashboard-recovery-last-sleep-date")
            }
        }
    }

    // MARK: - Deficit Row

    @ViewBuilder
    private var deficitRow: some View {
        if let deficit = sleepDeficit, hasValidDeficit {
            HStack(spacing: DS.Spacing.sm) {
                ProgressRingView(
                    // Match the 10-hour debt scale in the sleep detail.
                    progress: min(deficit.weeklyDeficit / 600, 1),
                    ringColor: deficit.level.color,
                    lineWidth: 4,
                    size: 40
                )
                .overlay {
                    Image(systemName: deficit.weeklyDeficit == 0 ? "checkmark" : "moon.zzz.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(deficit.level.color)
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text("Sleep Debt")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(deficit.weeklyDeficit.hoursMinutesFormatted)
                        .font(.headline)
                        .monospacedDigit()
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityIdentifier("dashboard-recovery-sleep-debt")
        }
    }

    // MARK: - Sleep Insights

    @ViewBuilder
    private var sleepHistory: some View {
        if let deficit = sleepDeficit, hasValidDeficit {
            let samples = Array(deficit.dailyDeficits
                .filter { $0.actualMinutes.isFinite && $0.actualMinutes > 0 }
                .sorted { $0.date < $1.date }
                .suffix(7))
            if samples.count >= 2 {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            Text("Sleep History (hours)")
                            Spacer()
                            historyRange(samples)
                        }
                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                            Text("Sleep History (hours)")
                            historyRange(samples)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    Chart(samples, id: \.date) { sample in
                        BarMark(
                            x: .value("Date", sample.date, unit: .day),
                            y: .value("Hours", sample.actualMinutes / 60)
                        )
                        .foregroundStyle(DS.Color.sleep)
                        .cornerRadius(3)
                    }
                    .chartYScale(range: .plotDimension(padding: 6))
                    .chartXAxis {
                        AxisMarks(values: .stride(by: .day)) { _ in
                            AxisValueLabel(format: .dateTime.weekday(.narrow))
                        }
                    }
                    .chartYAxis {
                        AxisMarks(position: .leading, values: .automatic(desiredCount: 3))
                    }
                    .frame(height: 72)
                    .clipped()
                    .accessibilityIdentifier("dashboard-recovery-sleep-chart")
                    if deficit.dailyDeficits.contains(where: { !$0.actualMinutes.isFinite || $0.actualMinutes <= 0 }) {
                        Text("Days without records are left blank.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func historyRange(_ samples: [SleepDeficitAnalysis.DailyDeficit]) -> some View {
        Group {
            if let first = samples.first, let last = samples.last {
                Text("\(first.date.formatted(.dateTime.month(.abbreviated).day())) – \(last.date.formatted(.dateTime.month(.abbreviated).day()))")
            }
        }
    }

    @ViewBuilder
    private var insightRows: some View {
        if !sleepInsights.isEmpty {
            if hasValidDeficit || currentInsights != nil {
                Divider()
            }

            VStack(spacing: 8) {
                ForEach(sleepInsights.prefix(2)) { card in
                    HStack(alignment: .top, spacing: DS.Spacing.sm) {
                        Image(systemName: card.iconName)
                            .font(.subheadline)
                            .foregroundStyle(card.category.iconColor)
                            .frame(width: 20)

                        Text(card.message)
                            .font(.caption)
                            .foregroundStyle(DS.Color.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: 0)

                        Button {
                            onDismissInsight(card.id)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.tertiary)
                                .frame(minWidth: 44, minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(String(localized: "Dismiss"))
                        .accessibilityIdentifier("dashboard-recovery-dismiss-\(card.id)")
                    }
                }
            }
        }
    }

}

#Preview {
    RecoverySleepCard(
        sleepDeficit: nil,
        sleepInsights: [],
        sleepMetric: nil,
        onDismissInsight: { _ in }
    )
    .padding()
}
