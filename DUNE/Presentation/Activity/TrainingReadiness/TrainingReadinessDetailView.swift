import SwiftUI

/// Detail view for Training Readiness.
/// Follows the canonical score detail layout:
/// Hero → Time-of-Day → Period Picker → Chart Header → DotLineChart
/// → Summary Stats → Highlights → Sub-Scores → Component Weights
/// → Calculation Card → Explainer
struct TrainingReadinessDetailView: View {
    let readiness: TrainingReadiness?
    let scoreRefreshService: ScoreRefreshService?
    let fatigueStates: [MuscleFatigueState]

    @State private var viewModel: TrainingReadinessDetailViewModel
    @State private var selectedFactor: TrainingReadiness.Factor?
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        readiness: TrainingReadiness?,
        scoreRefreshService: ScoreRefreshService? = nil,
        initialPeriod: TimePeriod = .week,
        fatigueStates: [MuscleFatigueState] = []
    ) {
        self.readiness = readiness
        self.scoreRefreshService = scoreRefreshService
        self.fatigueStates = fatigueStates
        _viewModel = State(initialValue: TrainingReadinessDetailViewModel(
            scoreRefreshService: scoreRefreshService,
            initialPeriod: initialPeriod
        ))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: sizeClass == .regular ? DS.Spacing.xxl : DS.Spacing.xl) {
                if viewModel.isLoading && viewModel.chartData.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 200)
                } else if let readiness = viewModel.readiness {
                    // 1. Score Hero
                    scoreHero(readiness)
                        .staggeredAppear(index: 0)
                    readinessBands(readiness: readiness)
                        .staggeredAppear(index: 0)

                    // 2. Time-of-Day Card
                    TimeOfDayCard(
                        currentAdjustment: readiness.timeOfDayAdjustment,
                        baseScore: Double(readiness.score) - readiness.timeOfDayAdjustment,
                        usesAdaptiveLayout: true
                    )
                    .staggeredAppear(index: 1)

                    // 3. Period, visible range, plot, and summary share one reading surface.
                    trendCard(readiness)
                        .staggeredAppear(index: 2)

                    // 8. Sub-Score Charts (HRV → RHR → Sleep)
                    if viewModel.selectedPeriod != .day {
                        SubScoreTrendChartView(
                            title: "HRV",
                            data: viewModel.hrvTrend,
                            color: DS.Color.hrv,
                            unit: "ms"
                        )
                        .accessibilityIdentifier("training-readiness-subscore-hrv")
                        .staggeredAppear(index: 6)

                        SubScoreTrendChartView(
                            title: "Resting Heart Rate",
                            data: viewModel.rhrTrend,
                            color: DS.Color.heartRate,
                            unit: "bpm"
                        )
                        .accessibilityIdentifier("training-readiness-subscore-rhr")
                        .staggeredAppear(index: 6)

                        SubScoreTrendChartView(
                            title: "Sleep Duration",
                            data: viewModel.sleepTrend,
                            color: DS.Color.sleep,
                            unit: "hrs",
                            fractionDigits: 1
                        )
                        .accessibilityIdentifier("training-readiness-subscore-sleep")
                        .staggeredAppear(index: 6)
                    }

                    // 9. Component Weights
                    ScoreCompositionCard(
                        title: "Score Composition",
                        components: [
                            .init(label: String(localized: "HRV Variability"), weight: "30%", score: readiness.components.hrvScore, color: DS.Color.hrv),
                            .init(label: String(localized: "Sleep Quality"), weight: "25%", score: readiness.components.sleepScore, color: DS.Color.sleep),
                            .init(label: String(localized: "Resting Heart Rate"), weight: "20%", score: readiness.components.rhrScore, color: DS.Color.heartRate),
                            .init(label: String(localized: "Recovery Status"), weight: "15%", score: readiness.components.fatigueScore, color: DS.Color.activity),
                            .init(label: String(localized: "Trend Bonus"), weight: "10%", score: readiness.components.trendBonus, color: DS.Color.fitness),
                        ]
                    )
                    .staggeredAppear(index: 7)

                    // 10. Calculation Card
                    CalculationMethodCard(
                        icon: "function",
                        title: "Calculation Method",
                        bullets: calculationBullets(readiness)
                    )
                    .staggeredAppear(index: 7)
                } else {
                    ScoreDetailEmptyState(
                        icon: "figure.run",
                        title: "Need More Data",
                        message: "Track your workouts and wear Apple Watch to see your training readiness breakdown."
                    )
                }
            }
            .padding(sizeClass == .regular ? DS.Spacing.xxl : DS.Spacing.lg)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("activity-training-readiness-detail-screen")
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Training Readiness")
        .sheet(item: $selectedFactor) { factor in
            if let readiness, let evidence = readiness.factorEvidence {
                TrainingReadinessFactorSheet(
                    factor: factor, score: readiness.components[factor], evidence: evidence,
                    fatigueStates: fatigueStates
                )
            }
        }
        .onChange(of: readiness?.evaluationDate) { selectedFactor = nil }
        .task(id: readiness) {
            viewModel.configure(readiness: readiness)
            await viewModel.loadData()
        }
    }

    // MARK: - Subviews

    private func scoreHero(_ readiness: TrainingReadiness) -> some View {
        A02ReadinessDetailHero(readiness: readiness) { selectedFactor = $0 }
    }

    private func trendCard(_ readiness: TrainingReadiness) -> some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                Picker("Period", selection: $viewModel.selectedPeriod) {
                    ForEach(TimePeriod.allCases, id: \.self) { period in
                        Text(period.displayName).tag(period)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("training-readiness-period-picker")
                .sensoryFeedback(.selection, trigger: viewModel.selectedPeriod)

                ScoreDetailChartHeader(
                    visibleRangeLabel: viewModel.visibleRangeLabel,
                    showTrendLine: $viewModel.showTrendLine,
                    tintColor: readiness.status.color
                )

                VStack(spacing: 0) {
                    Group {
                        if viewModel.chartData.isEmpty && !viewModel.isLoading {
                            ScoreDetailEmptyState(chartHeight: chartHeight)
                        } else {
                            DotLineChartView(
                                data: viewModel.chartData,
                                baseline: 50,
                                yAxisLabel: "Score",
                                timePeriod: viewModel.selectedPeriod,
                                tintColor: readiness.status.color,
                                trendLine: viewModel.trendLineData,
                                scrollDomain: viewModel.scrollDomain,
                                scrollPosition: $viewModel.scrollPosition
                            )
                            .frame(height: dynamicTypeSize.isAccessibilitySize ? nil : chartHeight)
                            .accessibilityIdentifier("trainingreadiness-chart-trend")
                        }
                    }
                    .id(viewModel.selectedPeriod)
                    .transition(.opacity)
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("trainingreadiness-chart-trend")

                if sizeClass == .regular && !dynamicTypeSize.isAccessibilitySize {
                    HStack(alignment: .top, spacing: DS.Spacing.lg) {
                        if let summary = viewModel.visibleSummaryStats {
                            ScoreDetailSummaryStats(summary: summary)
                                .frame(maxWidth: .infinity)
                        }
                        if !viewModel.highlights.isEmpty {
                            ScoreDetailHighlights(highlights: viewModel.highlights)
                                .frame(maxWidth: .infinity)
                        }
                    }
                } else {
                    if let summary = viewModel.visibleSummaryStats {
                        ScoreDetailSummaryStats(summary: summary)
                    }
                    if !viewModel.highlights.isEmpty {
                        ScoreDetailHighlights(highlights: viewModel.highlights)
                    }
                }
                if !viewModel.isLoading {
                    PeriodShareFooter(snapshot: .scoreHistory(title: String(localized: "Training Readiness"), preset: .train,
                                                              rangeLabel: viewModel.visibleRangeLabel,
                                                              start: viewModel.scrollPosition,
                                                              duration: viewModel.selectedPeriod.visibleDomainSeconds,
                                                              period: viewModel.selectedPeriod,
                                                              points: viewModel.chartData, trend: viewModel.trendLineData,
                                                              summary: viewModel.visibleSummaryStats))
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("training-readiness-detail-trend-card")
        .animation(.easeInOut(duration: 0.25), value: viewModel.selectedPeriod)
    }

    private func readinessBands(readiness: TrainingReadiness) -> some View {
        let bands: [(TrainingReadiness.Status, String, CGFloat)] = [
            (.rest, "0–39", 0.40), (.light, "40–59", 0.20),
            (.moderate, "60–79", 0.20), (.ready, "80–100", 0.20)
        ]
        return StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Text("Readiness")
                    .font(.headline)
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        HStack(spacing: 2) {
                            ForEach(bands.indices, id: \.self) { index in
                                Capsule().fill(bands[index].0.color)
                                    .frame(width: (geometry.size.width - 6) * bands[index].2)
                            }
                        }
                        Circle()
                            .fill(.primary)
                            .frame(width: 12, height: 12)
                            .offset(x: max(0, min(geometry.size.width - 12,
                                                  geometry.size.width * CGFloat(readiness.score) / 100 - 6)))
                    }
                }
                .frame(height: 12)
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        ForEach(bands.indices, id: \.self) { index in
                            HStack(spacing: DS.Spacing.xs) {
                                Capsule().fill(bands[index].0.color).frame(width: 12, height: 4)
                                Text(bands[index].1).monospacedDigit()
                                Text(bands[index].0.label)
                            }
                            .font(.caption)
                        }
                    }
                } else {
                    GeometryReader { geometry in
                        HStack(alignment: .top, spacing: 2) {
                            ForEach(bands.indices, id: \.self) { index in
                                VStack(spacing: 2) {
                                    Text(bands[index].1).monospacedDigit()
                                    Text(bands[index].0.label)
                                }
                                .font(.caption2)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .minimumScaleFactor(0.7)
                                .frame(width: (geometry.size.width - 6) * bands[index].2)
                            }
                        }
                    }
                    .frame(height: 42)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Readiness \(readiness.score), \(readiness.status.label)"))
        .accessibilityIdentifier("training-readiness-score-bands")
    }

    private func calculationBullets(_ readiness: TrainingReadiness) -> [LocalizedStringKey] {
        var bullets: [LocalizedStringKey] = [
            "Final score = HRV(\(30, format: .percent)) + RHR(\(20, format: .percent)) + Sleep(\(25, format: .percent)) + Recovery(\(15, format: .percent)) + Trend(\(10, format: .percent)).",
            "Each component is normalized to 0-100 before weighting.",
            "HRV/RHR are compared against your personal baseline; positive trend increases score.",
        ]
        if readiness.isCalibrating {
            bullets.append("Calibration in progress: more recent data will stabilize the baseline.")
        }
        return bullets
    }

    // MARK: - Helpers

    private var chartHeight: CGFloat {
        sizeClass == .regular ? 360 : 250
    }
}

/// A02 owns its score presentation so the shared detail hero keeps its other consumers.
private struct A02ReadinessDetailHero: View {
    let readiness: TrainingReadiness
    let onSelectFactor: (TrainingReadiness.Factor) -> Void

    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var palette: ScoreHeroPalette { ScoreHeroPalette(theme: theme, colorScheme: colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            HStack(spacing: DS.Spacing.sm) {
                Image(systemName: readiness.status.iconName)
                    .accessibilityLabel(readiness.status.label)
                    .accessibilityIdentifier("training-readiness-detail-status-icon")
                Text("Readiness")
                    .textCase(.uppercase)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(palette.ink)
            .accessibilityAddTraits(.isHeader)

            if dynamicTypeSize.isAccessibilitySize {
                Text(readiness.score.formatted())
                    .font(.largeTitle.bold().monospacedDigit())
                    .foregroundStyle(palette.ink)
                    .accessibilityLabel("Training readiness \(readiness.score), \(readiness.status.label)")
                    .accessibilityIdentifier("training-readiness-detail-external-score")
                status
            } else {
                HStack(alignment: .center, spacing: DS.Spacing.lg) {
                    CompactConditionRing(
                        score: readiness.score,
                        ringColor: palette.heroAccent,
                        highlightColor: palette.heroHighlight,
                        tipColor: readiness.status.color,
                        trackColor: palette.track,
                        textColor: palette.ink,
                        accessibilityLabel: "Training readiness \(readiness.score), \(readiness.status.label)",
                        accessibilityIdentifier: "training-readiness-detail-hero-ring"
                    )
                    status
                }
            }

            evaluationTime
                .font(.caption)
                .foregroundStyle(palette.muted)
                .accessibilityIdentifier("training-readiness-detail-evaluation-date")

            if readiness.isCalibrating {
                Text("Calibrating")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.ink)
                    .padding(.horizontal, DS.Spacing.sm)
                    .padding(.vertical, DS.Spacing.xs)
                    .background(palette.ink.opacity(0.12), in: Capsule())
                    .accessibilityIdentifier("training-readiness-detail-calibrating")
            }

            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Score Composition")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.ink)
                    Spacer(minLength: DS.Spacing.sm)
                    Text("Each out of 100")
                        .font(.caption2)
                        .foregroundStyle(palette.muted)
                }
                ForEach(TrainingReadiness.Factor.allCases) { factor in
                    if readiness.factorEvidence != nil {
                        Button { onSelectFactor(factor) } label: {
                            factorRow(factor, disclosure: true)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("training-readiness-detail-factor-\(factor.id)")
                    } else {
                        factorRow(factor, disclosure: false)
                            .accessibilityIdentifier("training-readiness-detail-factor-\(factor.id)")
                    }
                }
            }
            .padding(.top, DS.Spacing.sm)
        }
        .padding(DS.Spacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if let edition = ArtistThemeEdition.forTheme(theme) {
                ArtistCardSurface(edition: edition, cornerRadius: DS.Radius.xl, isScoreSurface: true)
            } else {
                RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous)
                    .fill(palette.surface)
                    .overlay {
                        RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous)
                            .strokeBorder(palette.border, lineWidth: 1)
                    }
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("training-readiness-detail-hero")
    }

    private var evaluationTime: Text {
        let date = readiness.evaluationDate
        if Calendar.current.isDateInToday(date) {
            return Text("Calculated today at \(date.formatted(.dateTime.hour().minute()))")
        }
        return Text("Calculated \(date.formatted(.dateTime.month(.abbreviated).day().hour().minute()))")
    }

    private var status: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text(readiness.status.label)
                .font(.title3.weight(.semibold))
                .foregroundStyle(palette.ink)
                .accessibilityIdentifier("training-readiness-detail-status")
            Text(readiness.status.guideMessage)
                .font(.subheadline)
                .foregroundStyle(palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func factorRow(_ factor: TrainingReadiness.Factor, disclosure: Bool) -> some View {
        let weight = (Double(factor.weight) / 100).formatted(.percent)
        let score = readiness.components[factor]
        return VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    factorTitle(factor)
                    HStack(spacing: DS.Spacing.sm) {
                        Text(weight)
                            .font(.caption)
                            .foregroundStyle(palette.muted)
                        Spacer(minLength: DS.Spacing.sm)
                        factorScore(score)
                        if disclosure { factorChevron }
                    }
                }
            } else {
                HStack(spacing: DS.Spacing.sm) {
                    factorTitle(factor)
                    Spacer(minLength: DS.Spacing.sm)
                    Text(weight)
                        .font(.caption)
                        .foregroundStyle(palette.muted)
                    factorScore(score)
                    if disclosure { factorChevron }
                }
            }

            GeometryReader { geometry in
                Capsule()
                    .fill(palette.ink.opacity(0.16))
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(factor.color)
                            .frame(width: geometry.size.width * CGFloat(max(0, min(100, score))) / 100)
                    }
            }
            .frame(height: 6)
            .accessibilityHidden(true)
        }
        .frame(minHeight: dynamicTypeSize.isAccessibilitySize ? 62 : 44)
        .accessibilityElement(children: .combine)
    }

    private var factorChevron: some View {
        Image(systemName: "chevron.forward")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(palette.muted)
            .accessibilityHidden(true)
    }

    private func factorTitle(_ factor: TrainingReadiness.Factor) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            Image(systemName: factor.icon)
                .font(dynamicTypeSize.isAccessibilitySize ? .system(size: 16, weight: .medium) : .caption)
                .foregroundStyle(palette.ink)
                .frame(width: dynamicTypeSize.isAccessibilitySize ? 26 : 20)
                .clipped()
                .accessibilityHidden(true)
            Text(factor.title)
                .font(.subheadline)
                .foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func factorScore(_ score: Int) -> some View {
        Text(score.formattedWithSeparator)
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(palette.ink)
    }
}

private extension TrainingReadiness.Factor {
    var title: LocalizedStringKey {
        switch self {
        case .hrv: "HRV Variability"
        case .sleep: "Sleep Quality"
        case .rhr: "Resting Heart Rate"
        case .recovery: "Recovery Status"
        case .trend: "Trend Bonus"
        }
    }

    var icon: String {
        switch self {
        case .hrv: "waveform.path.ecg"
        case .sleep: "moon.zzz.fill"
        case .rhr: "heart.fill"
        case .recovery: "heart.text.clipboard"
        case .trend: "chart.line.uptrend.xyaxis"
        }
    }

    var color: Color {
        switch self {
        case .hrv: DS.Color.hrv
        case .sleep: DS.Color.sleep
        case .rhr: DS.Color.heartRate
        case .recovery: DS.Color.activity
        case .trend: DS.Color.fitness
        }
    }

    var historyCategory: HealthMetric.Category? {
        switch self {
        case .hrv, .trend: .hrv
        case .rhr: .rhr
        case .sleep: .sleep
        case .recovery: nil
        }
    }

    var evidenceTitle: LocalizedStringKey {
        switch self {
        case .hrv: "Heart Rate Variability (HRV)"
        case .rhr: "Resting Heart Rate"
        case .sleep: "Sleep"
        case .recovery: "Muscle Fatigue"
        case .trend: "HRV Trend"
        }
    }

    var role: LocalizedStringKey {
        switch self {
        case .hrv: "Compares your latest daily average with your usual HRV and how much it varies."
        case .rhr: "A lower reading relative to your usual resting heart rate raises this score."
        case .sleep: "Sleep duration and the shares of deep and REM sleep affect this score."
        case .recovery: "Fatigue in recently trained muscles has more weight."
        case .trend: "Uses the direction of your recent daily HRV averages."
        }
    }
}

private struct TrainingReadinessFactorSheet: View {
    let factor: TrainingReadiness.Factor
    let score: Int
    let evidence: TrainingReadiness.FactorEvidence
    let fatigueStates: [MuscleFatigueState]

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                    StandardCard {
                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                            metric
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("readiness-factor-measurement")
                    }
                    VStack(alignment: .leading, spacing: DS.Spacing.md) {
                        basis
                        Divider()
                        evidenceRow("Record Source") {
                            if factor == .recovery {
                                Text("Workout Records")
                            } else {
                                Text("Apple Health")
                            }
                        }
                        Divider()
                        evidenceRow("Contribution to Readiness") {
                            let contribution = Double(score * factor.weight) / 100
                            Text("\(contribution.formatted(.number.precision(.fractionLength(0...2)))) points")
                                .fontWeight(.semibold)
                            Text(verbatim: "\(score.formattedWithSeparator) × \((Double(factor.weight) / 100).formatted(.percent))")
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text(factor.role)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                    recordLink
                }
                .padding(DS.Spacing.lg)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("readiness-factor-sheet-\(factor.id)")
            .background { SheetWaveBackground() }
            .navigationTitle(factor.evidenceTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Close") { dismiss() }
                        .accessibilityIdentifier("readiness-factor-close")
                }
            }
        }
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.fraction(0.66), .large])
        .presentationContentInteraction(.scrolls)
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder
    private var metric: some View {
        switch factor {
        case .hrv:
            metricValue("Daily Average", value: milliseconds(evidence.hrv.value))
            recordDate(evidence.hrv.date)
        case .rhr:
            metricValue("Recorded Value", value: beatsPerMinute(evidence.restingHeartRate.value))
            if evidence.restingHeartRateHasSampleTime {
                Text(evidence.restingHeartRate.date, format: .dateTime.month(.abbreviated).day().hour().minute())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                recordDate(evidence.restingHeartRate.date)
            }
        case .sleep:
            metricValue("Total Sleep", value: duration(evidence.sleep.durationMinutes))
            recordDate(evidence.sleep.date)
        case .recovery:
            metricValue("Estimated Recovery", value: String(localized: "\(score.formattedWithSeparator) points"))
            if let date = evidence.latestWorkoutDate {
                Text("Most recent workout \(date.formatted(.dateTime.month(.abbreviated).day()))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .trend:
            if let first = evidence.hrvTrend.first, let last = evidence.hrvTrend.last {
                metricValue("First and Last Daily Averages", value: milliseconds(first.value) + " → " + milliseconds(last.value))
                Text(dateRange(first.date...last.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func metricValue(_ label: LocalizedStringKey, value: String) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title.bold().monospacedDigit())
        }
    }

    private func recordDate(_ date: Date) -> some View {
        Text(date, format: .dateTime.month(.abbreviated).day())
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private var basis: some View {
        switch factor {
        case .hrv:
            baseline(evidence.hrvBaseline, format: milliseconds)
        case .rhr:
            baseline(evidence.restingHeartRateBaseline, format: beatsPerMinute)
        case .sleep:
            evidenceRow("Calculation Basis") {
                Text("Reference duration \(duration(CalculateTrainingReadinessUseCase.sleepTargetHours * 60))")
                if let deep = evidence.sleep.deepRatio, let rem = evidence.sleep.remRatio {
                    Text("Deep \(stagePercentage(deep)) and REM \(stagePercentage(rem))")
                        .foregroundStyle(.secondary)
                } else if let deep = evidence.sleep.deepRatio {
                    Text("Deep sleep \(stagePercentage(deep))")
                        .foregroundStyle(.secondary)
                } else if let rem = evidence.sleep.remRatio {
                    Text("REM sleep \(stagePercentage(rem))")
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("readiness-factor-sleep-basis")
        case .recovery:
            evidenceRow("Calculation Basis") { Text("Fatigue by muscle and time since training") }
        case .trend:
            evidenceRow("Calculation Basis") {
                Text("\(evidence.hrvTrend.count) days with HRV records")
            }
        }
    }

    private func baseline(_ baseline: TrainingReadiness.FactorEvidence.PersonalBaseline, format: (Double) -> String) -> some View {
        evidenceRow("Personal Baseline") {
            if let value = baseline.value { Text(format(value)) }
            Text("\(baseline.dayCount) days with records")
                .foregroundStyle(.secondary)
            if let period = baseline.period {
                Text(dateRange(period))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func evidenceRow<Content: View>(_ label: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            content()
                .font(.subheadline)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var recordLink: some View {
        if let category = factor.historyCategory {
            NavigationLink {
                AllDataView(category: category, readinessRecordPeriod: recordPeriod)
            } label: {
                Label("View Metric Records", systemImage: "list.bullet")
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("readiness-factor-records")
        } else if !fatigueStates.isEmpty {
            NavigationLink {
                MuscleMapDetailView(fatigueStates: fatigueStates)
            } label: {
                Label("View Muscle Map", systemImage: "figure.mixed.cardio")
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("readiness-factor-records")
        }
    }

    private var recordPeriod: String? {
        let date: Date
        switch factor {
        case .hrv: date = evidence.hrv.date
        case .rhr: date = evidence.restingHeartRate.date
        case .sleep: date = evidence.sleep.date
        case .recovery: return nil
        case .trend:
            guard let first = evidence.hrvTrend.first, let last = evidence.hrvTrend.last else { return nil }
            return dateRange(first.date...last.date)
        }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }

    private func dateRange(_ range: ClosedRange<Date>) -> String {
        Date.IntervalFormatStyle(date: .abbreviated, time: .omitted).format(range.lowerBound..<range.upperBound)
    }

    private func milliseconds(_ value: Double) -> String {
        "\(value.formattedWithSeparator()) ms"
    }

    private func beatsPerMinute(_ value: Double) -> String {
        "\(value.formattedWithSeparator()) bpm"
    }

    private func duration(_ minutes: Double) -> String {
        Duration.seconds((minutes * 60).rounded()).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    private func stagePercentage(_ ratio: Double) -> String {
        ratio.formatted(.percent.precision(.fractionLength(0)))
    }
}
