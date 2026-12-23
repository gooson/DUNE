import Foundation
import Observation
import OSLog

/// ViewModel for MetricDetailView — loads period-based chart data and summary stats.
/// Uses `import Observation` only (no SwiftUI per layer rules).
@Observable
@MainActor
final class MetricDetailViewModel {
    var selectedPeriod: TimePeriod = .week {
        didSet {
            if oldValue != selectedPeriod {
                if selectedPeriod != .month { showTrendComparison = false }
                cancelHistoryPrefetch()
                loadedHistoryRange = nil
                clearVisibleSummarySource()
                resetScrollPosition()
                if !isConfiguring { triggerReload() }
            }
        }
    }
    var scrollPosition: Date = .now {
        didSet {
            if isConfiguring { return }
            scheduleHistoryPrefetch()
            scrollDebounceTask?.cancel()
            scrollDebounceTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }
                invalidateScrollCache()
            }
        }
    }
    var showTrendLine: Bool = false
    var showTrendComparison: Bool = false

    func toggleTrendComparison() {
        showTrendComparison.toggle()
        guard showTrendComparison else { return }
        showTrendLine = false
        if selectedPeriod == .month {
            resetScrollPosition()
            invalidateScrollCache()
        } else {
            selectedPeriod = .month
        }
    }
    private(set) var trendComparison: HealthTrendComparison?
    private var pinnedTrendReferenceDate: Date?
    private var isConfiguring = false
    var chartData: [ChartDataPoint] = [] {
        didSet {
            invalidateScrollCache()
            if let minimum = chartData.map(\.value).min(), let maximum = chartData.map(\.value).max() {
                let padding = max((maximum - minimum) * 0.15, 2)
                let candidate = (minimum - padding)...(maximum + padding)
                if expandingHistoryYDomain, hasHistoryYDomain {
                    weightYDomain = min(weightYDomain.lowerBound, candidate.lowerBound)...max(weightYDomain.upperBound, candidate.upperBound)
                } else {
                    weightYDomain = candidate
                }
                hasHistoryYDomain = true
            }
        }
    }
    // Data is bounded at query time for every metric, including weight.
    var visibleWeightChartData: [ChartDataPoint] { trendChartData }
    private var expandingHistoryYDomain = false
    private var hasHistoryYDomain = false
    private(set) var weightYDomain: ClosedRange<Double> = 0...100
    private(set) var earliestHistoryDate: Date?
    private(set) var limitedHistoryStartDate: Date?
    private var historyBoundsLoaded = false
    private var historyReferenceDate = Date()
    private var loadedHistoryRange: (start: Date, end: Date)?
    private var requestedHistoryRange: (start: Date, end: Date)?
    private let historyService: any MetricHistoryQuerying

    var rangeData: [RangeDataPoint] = []
    var stackedData: [StackedDataPoint] = []
    var summaryStats: MetricSummary?
    /// Separate from the legacy header: only accepted, covered viewport source rows.
    private(set) var visibleSummary: MetricVisibleSummary?
    private var visibleSummarySource: VisibleSummarySource?
    private var pendingVisibleSummarySource: (requestID: Int, source: VisibleSummarySource)?

    var highlights: [Highlight] = []
    var isLoading = false
    var errorMessage: String?

    /// Raw workouts for the current period (stored for scroll-based totals recalculation).
    private var loadedWorkouts: [WorkoutSummary] = []

    /// Query-series unit, independent of the incoming headline quantity/unit.
    /// Body mass queries use kg; each accepted exercise window resolves km or min.
    var metricUnit: String = ""

    private(set) var category: HealthMetric.Category = .hrv
    private(set) var currentValue: Double = 0
    private(set) var hasConfiguredValue = false
    private(set) var lastUpdated: Date?
    private(set) var workoutTypeName: String?

    private let hrvService: HRVQuerying
    private let sleepService: SleepQuerying
    private let stepsService: StepsQuerying
    private let workoutService: WorkoutQuerying
    private let bodyService: BodyCompositionQuerying
    private let heartRateService: HeartRateQuerying
    private let vitalsService: VitalsQuerying
    private let breathingDisturbanceService: BreathingDisturbanceQuerying

    init(
        hrvService: HRVQuerying? = nil,
        sleepService: SleepQuerying? = nil,
        stepsService: StepsQuerying? = nil,
        workoutService: WorkoutQuerying? = nil,
        bodyService: BodyCompositionQuerying? = nil,
        heartRateService: HeartRateQuerying? = nil,
        vitalsService: VitalsQuerying? = nil,
        breathingDisturbanceService: BreathingDisturbanceQuerying? = nil,
        historyService: (any MetricHistoryQuerying)? = nil,
        healthKitManager: HealthKitManager = .shared
    ) {
        self.historyService = historyService ?? MetricHistoryQueryService(manager: healthKitManager)
        self.hrvService = hrvService ?? HRVQueryService(manager: healthKitManager)
        self.sleepService = sleepService ?? SleepQueryService(manager: healthKitManager)
        self.stepsService = stepsService ?? StepsQueryService(manager: healthKitManager)
        self.workoutService = workoutService ?? WorkoutQueryService(manager: healthKitManager)
        self.bodyService = bodyService ?? BodyCompositionQueryService(manager: healthKitManager)
        self.heartRateService = heartRateService ?? HeartRateQueryService(manager: healthKitManager)
        self.vitalsService = vitalsService ?? VitalsQueryService(manager: healthKitManager)
        self.breathingDisturbanceService = breathingDisturbanceService ?? BreathingDisturbanceQueryService(manager: healthKitManager)
    }

    func configure(
        category: HealthMetric.Category,
        currentValue: Double,
        lastUpdated: Date?,
        workoutTypeName: String? = nil,
        metricUnit: String? = nil,
        trendReferenceDate: Date? = nil,
        preferTrendComparison: Bool = false
    ) {
        isConfiguring = true
        defer { isConfiguring = false }
        invalidateReloadRequests()
        cancelHistoryPrefetch()
        scrollDebounceTask?.cancel()
        loadedHistoryRange = nil
        clearVisibleSummarySource()
        requestedHistoryRange = nil
        historyBoundsLoaded = false
        earliestHistoryDate = nil
        limitedHistoryStartDate = nil
        self.category = category
        pinnedTrendReferenceDate = trendReferenceDate
        historyReferenceDate = trendReferenceDate ?? Date()
        self.currentValue = currentValue
        self.hasConfiguredValue = true
        self.lastUpdated = lastUpdated
        self.workoutTypeName = workoutTypeName
        switch category {
        case .weight, .leanBodyMass:
            self.metricUnit = "kg"
        default:
            self.metricUnit = metricUnit ?? ""
        }
        if (trendReferenceDate != nil || preferTrendComparison), HealthTrendMetric(category: category) != nil {
            selectedPeriod = .month
            showTrendComparison = true
            showTrendLine = false
        }
        resetScrollPosition()
    }

    func loadData(historyNavigation: Bool = false) async {
        let requestID = beginReloadRequest()
        expandingHistoryYDomain = historyNavigation
        if !historyNavigation {
            hasHistoryYDomain = false
            cancelHistoryPrefetch()
            loadedHistoryRange = nil
            // Keep the matching accepted chart/source until a loader stages replacement.
            // Configure and period changes already clear incompatible source snapshots.
            historyReferenceDate = pinnedTrendReferenceDate ?? Date()
        }
        let currentSummary = summaryStats
        let headlineValue = currentValue
        requestedHistoryRange = historyNavigation ? historyWindow(around: scrollPosition) : initialHistoryRange
        let range = extendedRange
        isLoading = true
        errorMessage = nil
        defer { finishReloadRequest(requestID) }

        do {
            switch category {
            case .hrv:               try await loadHRVData(requestID: requestID)
            case .rhr:               try await loadRHRData(requestID: requestID)
            case .heartRate:         try await loadHeartRateData(requestID: requestID)
            case .sleep:             try await loadSleepData(requestID: requestID)
            case .steps:             try await loadStepsData(requestID: requestID)
            case .exercise:          try await loadExerciseData(requestID: requestID)
            case .weight:            try await loadWeightData(requestID: requestID)
            case .bmi:               try await loadBMIData(requestID: requestID)
            case .bodyFat:           try await loadBodyFatData(requestID: requestID)
            case .leanBodyMass:      try await loadLeanBodyMassData(requestID: requestID)
            case .spo2:              try await loadVitalsData(.oxygenSaturation, requestID: requestID)
            case .respiratoryRate:   try await loadVitalsData(.respiratoryRate, requestID: requestID)
            case .vo2Max:            try await loadVitalsData(.vo2Max, requestID: requestID)
            case .heartRateRecovery: try await loadVitalsData(.heartRateRecovery, requestID: requestID)
            case .wristTemperature:  try await loadVitalsData(.wristTemperature, requestID: requestID)
            case .breathingDisturbances: try await loadBreathingDisturbancesData(requestID: requestID)
            }
            guard isCurrentReloadRequest(requestID) else { return }
            let limitedStart = await historyService.limitedReadStartDate(for: category)
            guard isCurrentReloadRequest(requestID) else { return }
            limitedHistoryStartDate = limitedStart
            if historyNavigation {
                summaryStats = currentSummary
                currentValue = headlineValue
            }
            loadedHistoryRange = range
            if let pending = pendingVisibleSummarySource, pending.requestID == requestID {
                visibleSummarySource = pending.source
                pendingVisibleSummarySource = nil
            }
            invalidateScrollCache()
            if !historyBoundsLoaded || !historyNavigation {
                do {
                    let earliest = try await historyService.earliestDate(for: category)
                    guard isCurrentReloadRequest(requestID) else { return }
                    earliestHistoryDate = earliest
                    historyBoundsLoaded = true
                } catch {
                    // Keep already loaded data usable if the date-only query fails.
                    AppLogger.ui.error("Metric history bounds failed: \(error.localizedDescription)")
                }
            }
            guard isCurrentReloadRequest(requestID) else { return }
            if !historyNavigation {
                buildHighlights()
                scheduleHistoryPrefetch()
                // A detail opened from a historical trend has its own completed-day
                // range. Today's sleep environment and recovery cards are irrelevant
                // to that range. For regular sleep detail, publish the chart first.
                if category == .sleep, pinnedTrendReferenceDate == nil, !hasLoadedSleepInsightCards {
                    await loadSleepInsightCards(requestID: requestID)
                }
            }
        } catch {
            guard isCurrentReloadRequest(requestID) else { return }
            AppLogger.ui.error("MetricDetail load failed for \(self.category.rawValue): \(error.localizedDescription)")
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Cached Scroll-Reactive Properties (correction log #8)

    /// Exercise totals for the currently visible scroll range.
    private(set) var exerciseTotals: ExerciseTotals?

    /// Sleep deficit analysis (only populated for sleep category).
    private(set) var deficitAnalysis: SleepDeficitAnalysis?

    /// Average sleep start time across recent completed nights.
    private(set) var averageBedtime: DateComponents?

    /// WASO analysis for the most recent sleep session.
    private(set) var wasoAnalysis: WakeAfterSleepOnset?

    /// Breathing disturbance 30-day analysis.
    private(set) var breathingAnalysis: BreathingDisturbanceAnalysis?

    /// Sleep quality vs exercise intensity correlation.
    private(set) var exerciseCorrelation: SleepExerciseCorrelation?

    /// Overnight vital signs for the most recent sleep session.
    private(set) var nocturnalVitals: NocturnalVitalsSnapshot?

    /// Nap detection analysis (14-day window).
    private(set) var napAnalysis: NapAnalysis?

    /// Sleep debt recovery prediction (derived from deficitAnalysis).
    private(set) var debtRecoveryPrediction: SleepDebtRecoveryPrediction?

    /// Sleep regularity index (bedtime/wake consistency).
    private(set) var sleepRegularity: SleepRegularityIndex?

    /// 30-day vitals timeline with anomaly detection.
    private(set) var vitalsTimeline: VitalsTimelineAnalysis?

    /// Sleep environment analysis (weather correlation).
    private(set) var sleepEnvironment: SleepEnvironmentAnalysis?

    /// Trend line data points (linear regression) for the visible chart data.
    private(set) var cachedTrendLine: [ChartDataPoint]?

    /// Label showing the currently visible date range, like Health app.
    var visibleRangeLabel: String {
        if showTrendComparison, let comparison = trendComparison {
            let lastDay = comparison.recentInterval.end.addingTimeInterval(-1)
            return comparison.baselineInterval.start.formatted(.dateTime.month(.abbreviated).day()) +
                " – " + lastDay.formatted(.dateTime.month(.abbreviated).day())
        }
        return selectedPeriod.visibleRangeLabel(from: scrollPosition)
    }

    /// Public accessor for trend line (respects showTrendLine toggle).
    var trendLineData: [ChartDataPoint]? {
        guard showTrendLine else { return nil }
        return cachedTrendLine
    }

    /// Freeze the accepted viewport when the card's share button is tapped.
    func periodShareSnapshot(title: String) -> PeriodShareSnapshot? {
        invalidateScrollCache()
        guard !isLoading, let source = visibleSummarySource else { return nil }
        let activeComparison = showTrendComparison ? trendComparison : nil
        let start = activeComparison?.baselineInterval.start ?? scrollPosition
        let end = activeComparison?.recentInterval.end ?? start.addingTimeInterval(selectedPeriod.visibleDomainSeconds)
        guard let summary = MetricVisibleSummary.make(
            points: source.points, start: start, duration: end.timeIntervalSince(start),
            coverage: source.coverage, referenceDate: source.referenceDate, limitedStart: limitedHistoryStartDate,
            basis: source.basis, unit: source.unit, isAdditive: category == .steps || category == .exercise
        ) else { return nil }
        let chartEnd = end
        let calendar = Calendar.current
        let observed = source.points.filter { $0.date >= start && $0.date < chartEnd }
        guard !observed.isEmpty else { return nil }
        let unit = category == .sleep ? "min" : (source.unit.isEmpty ? category.unitLabel : source.unit)
        let formatter = MetricDetailValueFormatter(category: category, unitOverride: unit)
        let stats = summary.statistics
        let total = summary.total
        let mainLabel = total == nil ? String(localized: "Avg") : String(localized: "Total")
        let mainValue = formatter.string(from: total ?? stats.average)
        var facts = [
            HeroShareSnapshot.Fact(title: String(localized: "Avg"), value: formatter.string(from: stats.average)),
            HeroShareSnapshot.Fact(title: String(localized: "Min"), value: formatter.string(from: stats.min)),
            HeroShareSnapshot.Fact(title: String(localized: "Max"), value: formatter.string(from: stats.max))
        ]
        let kind: PeriodShareSnapshot.Kind
        let input: [ChartDataPoint]
        switch category {
        case .sleep, .steps:
            kind = .bar; input = trendBarChartData
        case .exercise:
            kind = .bar; input = chartData
        case .rhr, .heartRate:
            kind = rangeData.isEmpty ? .line : .range
            input = trendChartData
        case .weight, .bmi, .bodyFat, .leanBodyMass, .respiratoryRate, .wristTemperature:
            kind = .area; input = trendChartData
        default:
            kind = .line; input = trendChartData
        }
        // The chart buffers neighboring windows; a gap-filled bar is not an observed zero.
        let bucket = selectedPeriod.aggregationUnit
        let observedBuckets = Set(observed.compactMap { calendar.dateInterval(of: bucket, for: $0.date)?.start })
        let visible = input.filter { point in
            guard point.date >= start, point.date < chartEnd else { return false }
            guard kind == .bar, point.value == 0 else { return true }
            return calendar.dateInterval(of: bucket, for: point.date).map { observedBuckets.contains($0.start) } ?? false
        }
        // Oxygen saturation is stored as a fraction but shown in percent.
        let scale: Double = category == .spo2 ? 100 : 1
        func scaled(_ points: [ChartDataPoint]) -> [ChartDataPoint] {
            points.map { ChartDataPoint(date: $0.date, value: $0.value * scale, displayDate: $0.displayDate) }
        }
        let ranges = (category == .rhr ? trendRangeChartData : rangeData)
            .filter { $0.date >= start && $0.date < chartEnd }
        var series = [PeriodShareSnapshot.Series(label: title, kind: kind, points: scaled(visible),
                                                 ranges: kind == .range ? ranges : [], category: category)]
        if showTrendLine, let trend = Self.computeTrendLine(from: visible, period: selectedPeriod, scrollPosition: start) {
            series.append(.init(label: String(localized: "Trend"), kind: .line, points: scaled(trend), isOverlay: true, category: category))
        }
        var comparison: String?
        if showTrendComparison, let trendComparison, trendComparison.isReady {
            for segment in trendAverageSegments {
                let label = segment.isRecent ? String(localized: "Recent average") : String(localized: "Previous average")
                series.append(.init(label: label, kind: .line, points: scaled([
                    ChartDataPoint(date: segment.start, value: segment.value),
                    ChartDataPoint(date: segment.end, value: segment.value)
                ]), isOverlay: true, category: category))
            }
            facts += [
                .init(title: String(localized: "Previous average"), value: trendComparison.baselineAverage.map { formatter.string(from: $0) } ?? "—"),
                .init(title: String(localized: "Recent average"), value: trendComparison.recentAverage.map { formatter.string(from: $0) } ?? "—")
            ]
            if let delta = trendComparison.delta, delta.isFinite {
                comparison = String(localized: "Average difference") + " · " + formatter.string(from: abs(delta))
            }
        } else if !showTrendComparison, let change = stats.changePercentage, change.isFinite {
            comparison = PeriodShareSnapshot.averageChangeText(change)
        }
        let displayUnit: String
        if category == .sleep { displayUnit = "" }
        else if unit == "steps" { displayUnit = String(localized: "steps") }
        else if unit == "min" { displayUnit = String(localized: "min") }
        else { displayUnit = unit }
        let sourceLabel: String? = [.weight, .bmi, .bodyFat, .leanBodyMass].contains(category)
            ? nil : String(localized: "Apple Health")
        let notice: String?
        if let limitedHistoryStartDate, start < limitedHistoryStartDate {
            notice = String(localized: "Earlier health data is outside this app's access. Trends use only available data.")
        } else if showTrendComparison, activeComparison?.isReady != true {
            notice = String(localized: "Collecting records")
        } else { notice = nil }
        let preset: WavePreset = category == .exercise ? .train : .today
        return PeriodShareSnapshot(title: title, rangeLabel: visibleRangeLabel, basis: summary.basis.displayName,
                                   primaryLabel: mainLabel, primaryValue: mainValue, unit: displayUnit,
                                   start: start, end: end, series: series, facts: facts, comparison: comparison,
                                   source: sourceLabel, notice: notice, preset: preset)
    }

    /// Invalidates cached values that depend on scrollPosition or chartData.
    private func invalidateScrollCache() {
        recomputeExerciseTotals()
        recomputeTrendLine()
        recomputeVisibleSummary()
    }

    private struct VisibleSummarySource {
        let points: [ChartDataPoint]
        let basis: MetricVisibleSummary.Basis
        let unit: String
        let coverage: DateInterval
        let referenceDate: Date
    }

    private func clearVisibleSummarySource() {
        visibleSummary = nil
        trendComparison = nil
        visibleSummarySource = nil
        pendingVisibleSummarySource = nil
    }

    /// Stage one bounded replacement; final load publication also validates coverage.
    private func captureVisibleSummarySource(
        _ points: [ChartDataPoint], requestID: Int, unit: String? = nil
    ) {
        guard isCurrentReloadRequest(requestID) else { return }
        let range = extendedRange
        // The loader publishes new chart rows immediately after staging. Discard the
        // old accepted source now so didSet/debounce cannot pair it with those rows.
        // A failure before this point keeps both the old chart and its source intact.
        visibleSummarySource = nil
        visibleSummary = nil
        pendingVisibleSummarySource = (requestID, VisibleSummarySource(
            points: points.filter { $0.value.isFinite && $0.date >= range.start && $0.date < range.end },
            basis: MetricVisibleSummary.Basis.resolve(category: category, period: selectedPeriod),
            unit: unit ?? metricUnit,
            coverage: DateInterval(start: range.start, end: range.end),
            referenceDate: historyReferenceDate
        ))
    }

    private func recomputeVisibleSummary() {
        guard let source = visibleSummarySource else {
            visibleSummary = nil
            trendComparison = nil
            return
        }
        visibleSummary = MetricVisibleSummary.make(
            points: source.points, start: scrollPosition,
            duration: selectedPeriod.visibleDomainSeconds, coverage: source.coverage,
            referenceDate: source.referenceDate, limitedStart: limitedHistoryStartDate,
            basis: source.basis, unit: source.unit,
            isAdditive: category == .steps || category == .exercise
        )
        guard selectedPeriod == .month, let metric = HealthTrendMetric(category: category) else {
            trendComparison = nil
            return
        }
        let calendar = Calendar.current
        let comparisonEnd = Self.healthTrendReferenceDate(
            scrollPosition: scrollPosition, referenceDate: source.referenceDate, calendar: calendar
        )
        guard let comparisonStart = calendar.date(byAdding: .day, value: -31, to: comparisonEnd),
              source.coverage.start <= comparisonStart,
              source.coverage.end >= comparisonEnd else {
            trendComparison = nil
            return
        }
        let sourceDays = source.points.map { HealthTrendDay(date: $0.date, value: $0.value) }
        let days = metric == .weight
            ? EvaluateHealthTrendUseCase.dailyWeightAverages(sourceDays, calendar: calendar)
            : sourceDays
        trendComparison = EvaluateHealthTrendUseCase.evaluate(
            metric: metric, days: days, referenceDate: comparisonEnd, calendar: calendar
        )
    }

    var trendAverageSegments: [TrendAverageSegment] {
        guard showTrendComparison, let comparison = trendComparison, comparison.isReady else { return [] }
        return [("baseline", comparison.baselineInterval, comparison.baselineAverage, false),
                ("recent", comparison.recentInterval, comparison.recentAverage, true)].compactMap { segment in
            let (id, interval, value, recent) = segment
            guard let value else { return nil }
            return TrendAverageSegment(id: id, start: interval.start,
                                       end: interval.end.addingTimeInterval(-1), value: value, isRecent: recent)
        }
    }

    static func healthTrendReferenceDate(scrollPosition: Date, referenceDate: Date, calendar: Calendar) -> Date {
        let start = calendar.startOfDay(for: scrollPosition)
        let windowEnd = calendar.date(byAdding: .day, value: EvaluateHealthTrendUseCase.historyDays, to: start) ?? start
        return min(windowEnd, calendar.startOfDay(for: referenceDate))
    }

    /// Prevent observations outside the completed-day comparison from affecting
    /// the visible line interpolation or bar at the right edge.
    var trendChartData: [ChartDataPoint] {
        guard showTrendComparison, let end = trendComparison?.referenceDate else { return chartData }
        return chartData.filter { $0.date < end }
    }

    var trendRangeChartData: [RangeDataPoint] {
        guard showTrendComparison, let end = trendComparison?.referenceDate else { return rangeData }
        return rangeData.filter { $0.date < end }
    }

    /// Keep dates without an observation empty in the comparison chart. The legacy
    /// chart may fill empty bar slots with zero for its original history display.
    var trendBarChartData: [ChartDataPoint] {
        guard showTrendComparison, selectedPeriod == .month,
              let source = visibleSummarySource, let metric = HealthTrendMetric(category: category) else {
            return chartData
        }
        let daily = EvaluateHealthTrendUseCase.validDailyValues(
            metric: metric, days: source.points.map { .init(date: $0.date, value: $0.value) }, calendar: .current
        )
        let completedEnd = trendComparison?.referenceDate ?? Calendar.current.startOfDay(for: source.referenceDate)
        return daily.filter { $0.key < completedEnd }
            .map { ChartDataPoint(date: $0.key, value: $0.value) }.sorted { $0.date < $1.date }
    }

    private func recomputeExerciseTotals() {
        guard category == .exercise, !loadedWorkouts.isEmpty else {
            exerciseTotals = nil
            return
        }
        let visibleEnd = scrollPosition.addingTimeInterval(selectedPeriod.visibleDomainSeconds)
        let visible = loadedWorkouts.filter { $0.date >= scrollPosition && $0.date <= visibleEnd }
        exerciseTotals = buildExerciseTotals(from: visible)
    }

    private func recomputeTrendLine() {
        cachedTrendLine = Self.computeTrendLine(
            from: chartData, period: selectedPeriod, scrollPosition: scrollPosition
        )
    }

    /// Resets scroll position to show the current period (latest data at the right edge).
    private func resetScrollPosition() {
        if selectedPeriod == .month, showTrendComparison,
           let start = Calendar.current.date(byAdding: .day, value: -31,
                                             to: Calendar.current.startOfDay(for: historyReferenceDate)) {
            scrollPosition = start
            return
        }
        let range = selectedPeriod.dateRange(offset: 0, referenceDate: historyReferenceDate)
        scrollPosition = range.start
    }

    // MARK: - Extended Range

    private var initialHistoryRange: (start: Date, end: Date) {
        let current = selectedPeriod.dateRange(offset: 0, referenceDate: historyReferenceDate)
        let buffer = selectedPeriod.dateRange(offset: -selectedPeriod.scrollBufferPeriods, referenceDate: historyReferenceDate)
        return (buffer.start, current.end)
    }

    private var extendedRange: (start: Date, end: Date) {
        requestedHistoryRange ?? initialHistoryRange
    }

    /// The scroll domain describes all history; queries cover only a few screens.
    var scrollDomain: ClosedRange<Date> {
        let range = initialHistoryRange
        let earliest = earliestHistoryDate ?? chartData.first?.date ?? range.start
        let start = min(Calendar.current.startOfDay(for: earliest), range.start)
        return start...max(range.end, selectedPeriod.scrollDomainUpperBound(referenceDate: range.end))
    }

    /// Page starts use the frozen query clock, not the chart's padded upper bound.
    var canStepBackward: Bool {
        scrollPosition.addingTimeInterval(-selectedPeriod.visibleDomainSeconds) >= scrollDomain.lowerBound
    }

    var canStepForward: Bool {
        let currentStart = selectedPeriod.dateRange(offset: 0, referenceDate: historyReferenceDate).start
        return scrollPosition.addingTimeInterval(selectedPeriod.visibleDomainSeconds) <= currentStart
    }

    func stepVisiblePeriod(by direction: Int) {
        guard direction == -1 || direction == 1 else { return }
        guard direction == -1 ? canStepBackward : canStepForward else { return }
        if selectedPeriod == .month && showTrendComparison,
           let stepped = Calendar.current.date(byAdding: .day, value: direction * 31, to: scrollPosition) {
            scrollPosition = stepped
        } else {
            scrollPosition = scrollPosition.addingTimeInterval(
                Double(direction) * selectedPeriod.visibleDomainSeconds
            )
        }
    }

    private func historyWindow(around position: Date) -> (start: Date, end: Date) {
        let span = selectedPeriod.visibleDomainSeconds
        let calendar = Calendar.current
        // Align aggregate buckets so adjacent windows retain identical dates.
        let unit = selectedPeriod.aggregationUnit
        let start = calendar.dateInterval(of: unit, for: position.addingTimeInterval(-span * 2))?.start
            ?? calendar.startOfDay(for: position.addingTimeInterval(-span * 2))
        let end = calendar.dateInterval(of: unit, for: position.addingTimeInterval(span * 3))?.end
            ?? position.addingTimeInterval(span * 3)
        return (start, min(initialHistoryRange.end, end))
    }

    private var historyPrefetchTask: Task<Void, Never>?
    private var historyPrefetchID = 0

    private var needsHistoryPrefetch: Bool {
        guard let loaded = loadedHistoryRange else { return false }
        let span = selectedPeriod.visibleDomainSeconds
        let lower = max(scrollDomain.lowerBound, scrollPosition.addingTimeInterval(-span))
        let upper = min(initialHistoryRange.end, scrollPosition.addingTimeInterval(span * 2))
        return lower < loaded.start || upper > loaded.end
    }

    /// Start before the viewport reaches the loaded edge. Continued dragging must
    /// not cancel a useful query or wait for the trailing scroll debounce.
    private func scheduleHistoryPrefetch() {
        guard historyPrefetchTask == nil, needsHistoryPrefetch else { return }
        historyPrefetchID += 1
        let id = historyPrefetchID
        historyPrefetchTask = Task { @MainActor in
            repeat {
                await loadData(historyNavigation: true)
                guard id == historyPrefetchID, !Task.isCancelled else { return }
                // Retry on a later scroll event, never spin on a failed query.
                guard errorMessage == nil else { break }
            } while needsHistoryPrefetch
            if id == historyPrefetchID { historyPrefetchTask = nil }
        }
    }

    private func cancelHistoryPrefetch() {
        historyPrefetchID += 1
        historyPrefetchTask?.cancel()
        historyPrefetchTask = nil
    }

    func loadVisibleHistoryIfNeeded() async {
        scheduleHistoryPrefetch()
        await historyPrefetchTask?.value
    }

    // MARK: - Private Reload Trigger

    private var scrollDebounceTask: Task<Void, Never>?
    private var reloadTask: Task<Void, Never>?
    private var reloadRequestID = 0
    private var hasLoadedSleepInsightCards = false

    private func triggerReload() {
        invalidateReloadRequests()
        reloadTask?.cancel()
        isLoading = false
        reloadTask = Task { await loadData() }
    }

    private func beginReloadRequest() -> Int {
        reloadRequestID += 1
        return reloadRequestID
    }

    private func invalidateReloadRequests() {
        reloadRequestID += 1
    }

    private func isCurrentReloadRequest(_ requestID: Int) -> Bool {
        requestID == reloadRequestID && !Task.isCancelled
    }

    private func finishReloadRequest(_ requestID: Int) {
        if pendingVisibleSummarySource?.requestID == requestID {
            // Cancelled/stale staged rows must not become an accepted summary later.
            pendingVisibleSummarySource = nil
        }
        if requestID == reloadRequestID {
            isLoading = false
        }
    }

    // MARK: - HRV

    private func loadHRVData(requestID: Int) async throws {
        let range = extendedRange
        let interval = HealthDataAggregator.intervalComponents(for: selectedPeriod)

        async let currentData = hrvService.fetchHRVCollection(
            start: range.start, end: range.end, interval: interval
        )
        let prevRange = HealthDataAggregator.previousPeriodRange(for: selectedPeriod, offset: 0)
        async let prevData = hrvService.fetchHRVCollection(
            start: prevRange.start, end: prevRange.end, interval: interval
        )

        let current = try await currentData
        let previous = try await prevData

        guard isCurrentReloadRequest(requestID) else { return }
        captureVisibleSummarySource(current.map { ChartDataPoint(date: $0.date, value: $0.average) }, requestID: requestID)
        chartData = current.map { ChartDataPoint(date: $0.date, value: $0.average) }
        summaryStats = HealthDataAggregator.computeSummary(
            from: currentPeriodValues(),
            previousPeriodValues: previous.map(\.average)
        )
    }

    // MARK: - RHR

    private func loadRHRData(requestID: Int) async throws {
        let range = extendedRange
        let interval = HealthDataAggregator.intervalComponents(for: selectedPeriod)

        async let currentData = hrvService.fetchRHRCollection(
            start: range.start, end: range.end, interval: interval
        )
        let prevRange = HealthDataAggregator.previousPeriodRange(for: selectedPeriod, offset: 0)
        async let prevData = hrvService.fetchRHRCollection(
            start: prevRange.start, end: prevRange.end, interval: interval
        )

        let current = try await currentData
        let previous = try await prevData

        guard isCurrentReloadRequest(requestID) else { return }
        captureVisibleSummarySource(current.map { ChartDataPoint(date: $0.date, value: $0.average) }, requestID: requestID)
        rangeData = current.map {
            RangeDataPoint(date: $0.date, min: $0.min, max: $0.max, average: $0.average)
        }
        chartData = current.map { ChartDataPoint(date: $0.date, value: $0.average) }

        // Aggregate range data for longer periods
        if selectedPeriod == .sixMonths || selectedPeriod == .year {
            rangeData = HealthDataAggregator.aggregateRangeData(
                rangeData, unit: selectedPeriod.aggregationUnit
            )
        }

        summaryStats = HealthDataAggregator.computeSummary(
            from: currentPeriodValues(),
            previousPeriodValues: previous.map(\.average)
        )
    }

    // MARK: - Sleep

    private enum SleepDetailConstants {
        static let bedtimeLookbackDays = 7
        static let recentDeficitDays = 14
        static let longTermDeficitDays = 90
    }

    private let deficitUseCase = CalculateSleepDeficitUseCase()
    private let averageBedtimeUseCase = CalculateAverageBedtimeUseCase()
    private let wasoUseCase = AnalyzeWASOUseCase()
    private let sleepScoreUseCase: SleepScoreCalculating = CalculateSleepScoreUseCase()
    private let correlationUseCase = CorrelateSleepExerciseUseCase()
    private let nocturnalVitalsUseCase = AggregateNocturnalVitalsUseCase()
    private let napDetectionUseCase = DetectNapsUseCase()
    private let debtRecoveryUseCase = PredictSleepDebtRecoveryUseCase()
    private let regularityUseCase = CalculateSleepRegularityUseCase()
    private let vitalsTimelineUseCase = AnalyzeVitalsTimelineUseCase()
    private let environmentUseCase = AnalyzeSleepEnvironmentUseCase()
    private let historicalWeatherService: HistoricalWeatherFetching = OpenMeteoArchiveService()
    private let locationService = LocationService()

    private func loadSleepData(requestID: Int) async throws {
        let range = extendedRange

        do {
            // Week+ mode: daily sleep with stage breakdown
            async let currentSleep = sleepService.fetchDailySleepDurations(
                start: range.start, end: range.end
            )
            let prevRange = HealthDataAggregator.previousPeriodRange(for: selectedPeriod, offset: 0)
            async let prevSleep = sleepService.fetchDailySleepDurations(
                start: prevRange.start, end: prevRange.end
            )

            let current = try await currentSleep
            let previous = try await prevSleep

            // Build chart data (total minutes)
            guard isCurrentReloadRequest(requestID) else { return }
            captureVisibleSummarySource(current.map { ChartDataPoint(date: $0.date, value: $0.totalMinutes) }, requestID: requestID)
            chartData = current.map {
                ChartDataPoint(date: $0.date, value: $0.totalMinutes)
            }

            // Build stacked data for stage breakdown
            stackedData = current.map { day in
                var segments: [StackedDataPoint.Segment] = [
                    .init(category: "Deep", value: day.stageBreakdown[.deep] ?? 0),
                    .init(category: "Core", value: day.stageBreakdown[.core] ?? 0),
                ]
                let unspecifiedMinutes = day.stageBreakdown[.unspecified] ?? 0
                if unspecifiedMinutes > 0 {
                    segments.append(.init(category: "Asleep", value: unspecifiedMinutes))
                }
                segments.append(.init(category: "REM", value: day.stageBreakdown[.rem] ?? 0))
                return StackedDataPoint(
                    id: day.date.ISO8601Format(),
                    date: day.date,
                    segments: segments
                )
            }

            // Aggregate for longer periods
            if selectedPeriod == .sixMonths || selectedPeriod == .year {
                chartData = HealthDataAggregator.aggregateByAverage(
                    chartData, unit: selectedPeriod.aggregationUnit
                )
            }

            // Summary uses actual data only (before gap fill)
            summaryStats = HealthDataAggregator.computeSummary(
                from: currentPeriodValues(from: current.map(\.totalMinutes), dates: current.map(\.date)),
                previousPeriodValues: previous.map(\.totalMinutes)
            )

            // Fill date gaps so chart shows all dates (like Health app)
            chartData = HealthDataAggregator.fillDateGaps(
                chartData, period: selectedPeriod, start: range.start, end: range.end
            )
        }
    }

    private func loadSleepInsightCards(requestID: Int) async {
        let calendar = Calendar.current
        let today = Date()

        if ProcessInfo.processInfo.arguments.contains("--ui-design-map-sleep-insights") {
            let fixture = SleepDeficitAnalysis(
                shortTermAverage: 420,
                longTermAverage: 450,
                weeklyDeficit: 180,
                dailyDeficits: (0..<7).map { day in
                    .init(date: calendar.date(byAdding: .day, value: -day, to: today) ?? today,
                          actualMinutes: 420, deficitMinutes: 30)
                },
                level: .mild,
                dataPointCount: 7
            )
            deficitAnalysis = fixture
            debtRecoveryPrediction = debtRecoveryUseCase.execute(deficit: fixture)
            hasLoadedSleepInsightCards = true
            return
        }

        async let deficitTask = fetchDeficitAnalysis(today: today, calendar: calendar)
        async let bedtimeTask = fetchAverageBedtime(today: today, calendar: calendar)

        let deficit = await deficitTask
        let bedtime = await bedtimeTask
        guard isCurrentReloadRequest(requestID) else { return }
        deficitAnalysis = deficit
        averageBedtime = bedtime
        if let deficit = deficitAnalysis {
            debtRecoveryPrediction = debtRecoveryUseCase.execute(deficit: deficit)
        }
        hasLoadedSleepInsightCards = true

        // Load enhanced sleep insights (each can fail independently)
        await loadSleepEnhancedInsights(today: today, calendar: calendar, requestID: requestID)
    }

    private func loadSleepEnhancedInsights(today: Date, calendar: Calendar, requestID: Int) async {
        // Run independent insight loads in parallel
        async let wasoTask: Void = loadWASOAndNocturnalVitals(today: today, requestID: requestID)
        async let breathingTask: Void = loadBreathingDisturbances(requestID: requestID)
        async let correlationTask: Void = loadSleepExerciseCorrelation(today: today, calendar: calendar, requestID: requestID)
        async let napTask: Void = loadNapAndRegularity(today: today, calendar: calendar, requestID: requestID)
        async let vitalsTimelineTask: Void = loadVitalsTimeline(today: today, calendar: calendar, requestID: requestID)
        async let environmentTask: Void = loadSleepEnvironment(today: today, calendar: calendar, requestID: requestID)
        _ = await (wasoTask, breathingTask, correlationTask, napTask, vitalsTimelineTask, environmentTask)
    }

    private func loadWASOAndNocturnalVitals(today: Date, requestID: Int) async {
        do {
            let todayStages = try await sleepService.fetchSleepStages(for: today)
            guard isCurrentReloadRequest(requestID) else { return }
            wasoAnalysis = wasoUseCase.execute(stages: todayStages)

            // Nocturnal vitals from sleep window (use full stage range including awake bookends)
            let allDates = todayStages.flatMap { [$0.startDate, $0.endDate] }
            if let sleepStart = allDates.min(), let sleepEnd = allDates.max() {
                await loadNocturnalVitals(sleepStart: sleepStart, sleepEnd: sleepEnd, requestID: requestID)
            }
        } catch {
            AppLogger.ui.error("[Sleep] WASO/stages fetch failed: \(error, privacy: .private)")
        }
    }

    private func loadBreathingDisturbances(requestID: Int) async {
        do {
            let samples = try await breathingDisturbanceService.fetchNightlyDisturbances(days: 30)
            guard isCurrentReloadRequest(requestID) else { return }
            breathingAnalysis = breathingDisturbanceService.analyze(samples: samples)
        } catch {
            AppLogger.ui.error("[Sleep] Breathing disturbances fetch failed: \(error, privacy: .private)")
        }
    }

    private func loadNocturnalVitals(sleepStart: Date, sleepEnd: Date, requestID: Int) async {
        do {
            async let hrTask = heartRateService.fetchHeartRateHistory(start: sleepStart, end: sleepEnd, interval: DateComponents(minute: 5))
            async let rrTask = vitalsService.fetchRespiratoryRateCollection(start: sleepStart, end: sleepEnd)
            async let tempTask = vitalsService.fetchWristTemperatureCollection(start: sleepStart, end: sleepEnd)
            async let spo2Task = vitalsService.fetchSpO2Collection(start: sleepStart, end: sleepEnd)
            async let baselineTask = vitalsService.fetchWristTemperatureBaseline(days: 14)

            let hr = (try? await hrTask) ?? []
            let rr = (try? await rrTask) ?? []
            let temp = (try? await tempTask) ?? []
            let spo2 = (try? await spo2Task) ?? []
            let baseline = try? await baselineTask

            guard isCurrentReloadRequest(requestID) else { return }

            let input = AggregateNocturnalVitalsUseCase.Input(
                sleepStart: sleepStart,
                sleepEnd: sleepEnd,
                heartRateSamples: hr.map { .init(date: $0.date, value: $0.value) },
                respiratoryRateSamples: rr.map { .init(date: $0.date, value: $0.value) },
                wristTemperatureSamples: temp.map { .init(date: $0.date, value: $0.value) },
                spO2Samples: spo2.map { .init(date: $0.date, value: $0.value) },
                wristTemperatureBaseline: baseline
            )
            nocturnalVitals = nocturnalVitalsUseCase.execute(input: input)
        } catch {
            AppLogger.ui.error("[Sleep] Nocturnal vitals fetch failed: \(error, privacy: .private)")
        }
    }

    private func loadSleepExerciseCorrelation(today: Date, calendar: Calendar, requestID: Int) async {
        let correlationDays = 30
        let start = calendar.date(byAdding: .day, value: -correlationDays, to: today) ?? today
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? today

        do {
            let sleepDurations = try await sleepService.fetchDailySleepDurations(start: start, end: end)
            let workouts = try await workoutService.fetchWorkouts(start: start, end: end)
            guard isCurrentReloadRequest(requestID) else { return }

            // Build sleep days using sleepScoreUseCase for consistent scoring
            let sleepDays: [CorrelateSleepExerciseUseCase.Input.SleepDay] = try await withThrowingTaskGroup(
                of: CorrelateSleepExerciseUseCase.Input.SleepDay?.self
            ) { [sleepService, sleepScoreUseCase] group in
                for day in sleepDurations where day.totalMinutes > 0 {
                    group.addTask {
                        let stages = try await sleepService.fetchSleepStages(for: day.date)
                        guard !stages.isEmpty else { return nil }
                        let output = sleepScoreUseCase.execute(input: .init(stages: stages))
                        let deepRatio = day.stageBreakdown[.deep, default: 0] / day.totalMinutes
                        return .init(
                            date: day.date,
                            score: output.score,
                            deepRatio: deepRatio,
                            efficiency: output.efficiency
                        )
                    }
                }
                var results: [CorrelateSleepExerciseUseCase.Input.SleepDay] = []
                for try await result in group {
                    if let result { results.append(result) }
                }
                return results
            }

            // Build exercise days from workouts
            let exerciseDays: [CorrelateSleepExerciseUseCase.Input.ExerciseDay] = workouts.map { workout in
                let durationMinutes = workout.duration / 60.0
                let intensity = workout.effortScore.map { $0 / 10.0 } ?? min(1.0, durationMinutes / 60.0 * 0.5)
                return .init(date: workout.date, maxIntensity: intensity)
            }

            exerciseCorrelation = correlationUseCase.execute(input: .init(
                sleepByDate: sleepDays,
                exerciseByDate: exerciseDays
            ))
        } catch {
            AppLogger.ui.error("[Sleep] Exercise correlation fetch failed: \(error, privacy: .private)")
        }
    }

    /// Loads nap detection and sleep regularity (share 14-day stage data).
    private func loadNapAndRegularity(today: Date, calendar: Calendar, requestID: Int) async {
        let analysisDays = 14
        let start = calendar.date(byAdding: .day, value: -analysisDays, to: today) ?? today
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? today

        do {
            let durations = try await sleepService.fetchDailySleepDurations(start: start, end: end)
            guard isCurrentReloadRequest(requestID) else { return }

            // Fetch stages per day for both nap detection and regularity
            let stagesByDay: [[SleepStage]] = try await withThrowingTaskGroup(of: [SleepStage].self) { [sleepService] group in
                for day in durations where day.totalMinutes > 0 {
                    group.addTask {
                        try await sleepService.fetchSleepStages(for: day.date)
                    }
                }
                var results: [[SleepStage]] = []
                for try await stages in group {
                    if !stages.isEmpty { results.append(stages) }
                }
                return results
            }

            guard isCurrentReloadRequest(requestID) else { return }

            napAnalysis = napDetectionUseCase.execute(input: .init(
                sleepStagesByDay: stagesByDay,
                calendar: calendar,
                analysisDays: analysisDays
            ))

            sleepRegularity = regularityUseCase.execute(input: .init(
                sleepStagesByDay: stagesByDay,
                calendar: calendar
            ))
        } catch {
            AppLogger.ui.error("[Sleep] Nap/regularity analysis failed: \(error, privacy: .private)")
        }
    }

    /// Loads 30-day vitals timeline for multi-track overview.
    private func loadVitalsTimeline(today: Date, calendar: Calendar, requestID: Int) async {
        let days = 30
        let start = calendar.date(byAdding: .day, value: -days, to: today) ?? today
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? today

        do {
            async let hrTask = heartRateService.fetchHeartRateHistory(start: start, end: end, interval: DateComponents(day: 1))
            async let rrTask = vitalsService.fetchRespiratoryRateCollection(start: start, end: end)
            async let tempTask = vitalsService.fetchWristTemperatureCollection(start: start, end: end)
            async let spo2Task = vitalsService.fetchSpO2Collection(start: start, end: end)

            let hr = (try? await hrTask) ?? []
            let rr = (try? await rrTask) ?? []
            let temp = (try? await tempTask) ?? []
            let spo2 = (try? await spo2Task) ?? []

            guard isCurrentReloadRequest(requestID) else { return }

            let input = AnalyzeVitalsTimelineUseCase.Input(
                heartRateSamples: groupByDay(hr, calendar: calendar),
                respiratoryRateSamples: groupByDay(rr, calendar: calendar),
                wristTemperatureSamples: groupByDay(temp, calendar: calendar),
                spO2Samples: groupByDay(spo2, calendar: calendar)
            )
            vitalsTimeline = vitalsTimelineUseCase.execute(input: input)
        } catch {
            AppLogger.ui.error("[Sleep] Vitals timeline fetch failed: \(error, privacy: .private)")
        }
    }

    /// Groups VitalSample array into per-day sample arrays.
    private func groupByDay(
        _ samples: [VitalSample],
        calendar: Calendar
    ) -> [AnalyzeVitalsTimelineUseCase.Input.DaySample] {
        let grouped = Dictionary(grouping: samples) { sample in
            calendar.startOfDay(for: sample.date)
        }
        return grouped.map { date, daySamples in
            .init(date: date, values: daySamples.map(\.value))
        }.sorted { $0.date < $1.date }
    }

    /// Loads sleep environment analysis (weather correlation).
    /// Requires location authorization — silently skips if unavailable.
    private func loadSleepEnvironment(today: Date, calendar: Calendar, requestID: Int) async {
        let days = 30
        let start = calendar.date(byAdding: .day, value: -days, to: today) ?? today
        let end = today

        do {
            guard locationService.isAuthorized else { return }
            let location = try await locationService.requestLocation()
            let latitude = location.coordinate.latitude
            let longitude = location.coordinate.longitude

            let durations = try await sleepService.fetchDailySleepDurations(start: start, end: end)
            guard isCurrentReloadRequest(requestID) else { return }

            // Compute sleep scores per day
            let scoredDays: [(date: Date, score: Int)] = try await withThrowingTaskGroup(
                of: (Date, Int)?.self
            ) { [sleepService, sleepScoreUseCase] group in
                for day in durations where day.totalMinutes > 0 {
                    group.addTask {
                        let stages = try await sleepService.fetchSleepStages(for: day.date)
                        guard !stages.isEmpty else { return nil }
                        let output = sleepScoreUseCase.execute(input: .init(stages: stages))
                        return (day.date, output.score)
                    }
                }
                var results: [(Date, Int)] = []
                for try await result in group {
                    if let result { results.append(result) }
                }
                return results
            }

            let weatherRecords = try await historicalWeatherService.fetchDailyWeather(
                latitude: latitude,
                longitude: longitude,
                start: start,
                end: end
            )
            guard isCurrentReloadRequest(requestID) else { return }

            // Pair weather with sleep scores by date
            let weatherByDate = Dictionary(weatherRecords.map { record in
                (calendar.startOfDay(for: record.date), record)
            }, uniquingKeysWith: { _, latest in latest })

            let pairs: [AnalyzeSleepEnvironmentUseCase.Input.DayPair] = scoredDays.compactMap { day in
                let dayStart = calendar.startOfDay(for: day.date)
                guard let weather = weatherByDate[dayStart] else { return nil }
                return .init(
                    date: day.date,
                    sleepScore: day.score,
                    avgTemperatureCelsius: weather.temperatureAvgCelsius,
                    avgHumidityPercent: weather.humidityAvgPercent
                )
            }

            sleepEnvironment = environmentUseCase.execute(input: .init(pairs: pairs))
        } catch {
            AppLogger.ui.error("[Sleep] Environment analysis failed: \(error, privacy: .private)")
        }
    }

    private func fetchDeficitAnalysis(today: Date, calendar: Calendar) async -> SleepDeficitAnalysis? {
        let start = calendar.date(byAdding: .day, value: -SleepDetailConstants.longTermDeficitDays, to: today) ?? today
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? today

        do {
            let durations = try await sleepService.fetchDailySleepDurations(start: start, end: end)
            let fourteenDaysAgo = calendar.date(byAdding: .day, value: -SleepDetailConstants.recentDeficitDays, to: today) ?? today

            let recent14 = durations.filter { $0.date >= fourteenDaysAgo }.map(CalculateSleepDeficitUseCase.Input.DayDuration.init(from:))
            let longTerm90 = durations.map(CalculateSleepDeficitUseCase.Input.DayDuration.init(from:))

            return deficitUseCase.execute(input: .init(
                recentDurations: recent14,
                longTermDurations: longTerm90
            ))
        } catch {
            AppLogger.ui.error("[Sleep] Deficit analysis failed: \(error.localizedDescription)")
            return nil
        }
    }

    private func fetchAverageBedtime(today: Date, calendar: Calendar) async -> DateComponents? {
        let recentStages: [[SleepStage]] = await withTaskGroup(of: (Int, [SleepStage])?.self) { [sleepService] group in
            for offset in 0..<SleepDetailConstants.bedtimeLookbackDays {
                guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
                group.addTask {
                    do {
                        let stages = try await sleepService.fetchSleepStages(for: date)
                        return stages.isEmpty ? nil : (offset, stages)
                    } catch {
                        AppLogger.ui.error("[Sleep] Average bedtime fetch failed for day offset \(offset): \(error.localizedDescription)")
                        return nil
                    }
                }
            }

            var results: [(Int, [SleepStage])] = []
            for await result in group {
                if let result { results.append(result) }
            }
            return results.sorted { $0.0 < $1.0 }.map(\.1)
        }

        return averageBedtimeUseCase.execute(input: .init(
            sleepStagesByDay: recentStages,
            calendar: calendar
        ))
    }

    // MARK: - Steps

    private func loadStepsData(requestID: Int) async throws {
        let range = extendedRange
        let interval = HealthDataAggregator.intervalComponents(for: selectedPeriod)

        async let currentData = stepsService.fetchStepsCollection(
            start: range.start, end: range.end, interval: interval
        )
        let prevRange = HealthDataAggregator.previousPeriodRange(for: selectedPeriod, offset: 0)
        async let prevData = stepsService.fetchStepsCollection(
            start: prevRange.start, end: prevRange.end, interval: interval
        )

        let current = try await currentData
        let previous = try await prevData

        let raw = current.map { ChartDataPoint(date: $0.date, value: $0.sum) }
        guard isCurrentReloadRequest(requestID) else { return }
        captureVisibleSummarySource(raw, requestID: requestID)

        // For 6M/Y, aggregate sums by week/month
        if selectedPeriod == .sixMonths || selectedPeriod == .year {
            chartData = HealthDataAggregator.aggregateBySum(
                raw, unit: selectedPeriod.aggregationUnit
            )
        } else {
            chartData = raw
        }

        // Summary uses actual data only (before gap fill)
        summaryStats = HealthDataAggregator.computeSummary(
            from: currentPeriodValues(),
            previousPeriodValues: previous.map(\.sum)
        )

        // Fill date gaps so chart shows all dates (like Health app)
        chartData = HealthDataAggregator.fillDateGaps(
            chartData, period: selectedPeriod, start: range.start, end: range.end
        )
        if range.end >= initialHistoryRange.end { updateStepsCurrentValue(from: raw) }
    }

    private func updateStepsCurrentValue(from raw: [ChartDataPoint]) {
        let currentRange = selectedPeriod.dateRange(offset: 0, referenceDate: historyReferenceDate)

        let resolvedValue: Double
        switch selectedPeriod {
        case .day:
            let currentPoints = raw.filter { $0.date >= currentRange.start && $0.date <= currentRange.end }
            resolvedValue = currentPoints.map(\.value).reduce(0, +)
        case .week, .month, .sixMonths, .year:
            let currentPoints = chartData.filter { $0.date >= currentRange.start && $0.date <= currentRange.end }
            resolvedValue = currentPoints.last?.value ?? 0
        }

        currentValue = resolvedValue
    }

    // MARK: - Exercise

    private func loadExerciseData(requestID: Int) async throws {
        let range = extendedRange

        async let currentWorkouts = workoutService.fetchWorkouts(start: range.start, end: range.end)
        let prevRange = HealthDataAggregator.previousPeriodRange(for: selectedPeriod, offset: 0)
        async let prevWorkouts = workoutService.fetchWorkouts(start: prevRange.start, end: prevRange.end)

        var current = try await currentWorkouts
        var previous = try await prevWorkouts

        // Filter by workout type if viewing a specific type
        if let typeName = workoutTypeName {
            current = current.filter { $0.type == typeName }
            previous = previous.filter { $0.type == typeName }
        }

        // Group by day — distance (km) for distance-based types, duration (min) otherwise
        let currentPoints = groupWorkoutsByDay(current)
        let previousPoints = groupWorkoutsByDay(previous)

        // Update metric unit based on actual chart data type
        let useDistance = isDistanceBased && current.contains(where: { $0.distance != nil && $0.distance! > 0 })
        guard isCurrentReloadRequest(requestID) else { return }
        metricUnit = useDistance ? "km" : "min"
        let finiteWorkouts = current.filter {
            useDistance ? ($0.distance ?? 0).isFinite : $0.duration.isFinite
        }
        let summaryPoints = groupWorkoutsByDay(finiteWorkouts, useDistance: useDistance)
        captureVisibleSummarySource(summaryPoints, requestID: requestID, unit: metricUnit)
        // Aggregate for longer periods
        if selectedPeriod == .sixMonths || selectedPeriod == .year {
            chartData = HealthDataAggregator.aggregateBySum(
                currentPoints, unit: selectedPeriod.aggregationUnit
            )
        } else {
            chartData = currentPoints
        }

        // Summary uses actual data only (before gap fill)
        summaryStats = HealthDataAggregator.computeSummary(
            from: currentPeriodValues(),
            previousPeriodValues: previousPoints.map(\.value)
        )

        // Fill date gaps so chart shows all dates (like Health app)
        chartData = HealthDataAggregator.fillDateGaps(
            chartData, period: selectedPeriod, start: range.start, end: range.end
        )

        // Store workouts for scroll-reactive totals (computed property uses scrollPosition)
        loadedWorkouts = current
    }

    // MARK: - Body Composition (Weight, BMI, Body Fat, Lean Body Mass)

    private func loadBodyCompositionData(
        requestID: Int,
        fetch: @Sendable (Date, Date) async throws -> [BodyCompositionSample]
    ) async throws {
        let range = extendedRange
        let prevRange = HealthDataAggregator.previousPeriodRange(for: selectedPeriod, offset: 0)

        async let currentSamples = fetch(range.start, range.end)
        async let prevSamples = fetch(prevRange.start, prevRange.end)

        let current = try await currentSamples
        let previous = try await prevSamples

        let period = selectedPeriod
        let aggregated = await Task.detached(priority: .userInitiated) {
            let raw = current
                .map { ChartDataPoint(date: $0.date, value: $0.value) }
                .sorted { $0.date < $1.date }
            if period == .day { return raw }
            return HealthDataAggregator.aggregateByAverage(
                raw,
                unit: period == .sixMonths || period == .year ? period.aggregationUnit : .day
            )
        }.value

        // Compute from local `aggregated` rather than `self.chartData` to use
        // consistent data within this load cycle
        let currentRange = selectedPeriod.dateRange(offset: 0, referenceDate: historyReferenceDate)
        let currentValues = aggregated
            .filter { $0.date >= currentRange.start && $0.date <= currentRange.end }
            .map(\.value)

        guard isCurrentReloadRequest(requestID) else { return }
        captureVisibleSummarySource(current.map { ChartDataPoint(date: $0.date, value: $0.value) }, requestID: requestID)
        chartData = aggregated
        summaryStats = HealthDataAggregator.computeSummary(
            from: currentValues,
            previousPeriodValues: previous.map(\.value)
        )
    }

    private func loadWeightData(requestID: Int) async throws {
        try await loadBodyCompositionData(requestID: requestID, fetch: bodyService.fetchWeight)
    }

    private func loadBMIData(requestID: Int) async throws {
        try await loadBodyCompositionData(requestID: requestID, fetch: bodyService.fetchBMI)
    }

    // MARK: - Vitals (SpO2, Respiratory Rate, VO2 Max, HR Recovery, Wrist Temp)

    private enum VitalType {
        case oxygenSaturation, respiratoryRate, vo2Max, heartRateRecovery, wristTemperature
    }

    private func loadVitalsData(_ type: VitalType, requestID: Int) async throws {
        let range = extendedRange
        let samples: [VitalSample]
        switch type {
        case .oxygenSaturation:  samples = try await vitalsService.fetchSpO2Collection(start: range.start, end: range.end)
        case .respiratoryRate:   samples = try await vitalsService.fetchRespiratoryRateCollection(start: range.start, end: range.end)
        case .vo2Max:            samples = try await vitalsService.fetchVO2MaxHistory(start: range.start, end: range.end)
        case .heartRateRecovery: samples = try await vitalsService.fetchHeartRateRecoveryHistory(start: range.start, end: range.end)
        case .wristTemperature:  samples = try await vitalsService.fetchWristTemperatureCollection(start: range.start, end: range.end)
        }

        let period = selectedPeriod
        let points = await Task.detached(priority: .userInitiated) {
            let raw = samples.map { ChartDataPoint(date: $0.date, value: $0.value) }.sorted { $0.date < $1.date }
            return period == .sixMonths || period == .year
                ? HealthDataAggregator.aggregateByAverage(raw, unit: period.aggregationUnit) : raw
        }.value
        guard isCurrentReloadRequest(requestID) else { return }
        captureVisibleSummarySource(samples.map { ChartDataPoint(date: $0.date, value: $0.value) }, requestID: requestID)
        chartData = points
        summaryStats = HealthDataAggregator.computeSummary(from: currentPeriodValues())
    }

    private func loadBreathingDisturbancesData(requestID: Int) async throws {
        let range = extendedRange
        let allSamples = try await breathingDisturbanceService.fetchNightlyDisturbances(start: range.start, end: range.end)
        guard isCurrentReloadRequest(requestID) else { return }
        captureVisibleSummarySource(allSamples.map { ChartDataPoint(date: $0.date, value: $0.value) }, requestID: requestID)
        chartData = allSamples
            .filter { $0.date >= range.start && $0.date <= range.end }
            .map { ChartDataPoint(date: $0.date, value: $0.value) }
        summaryStats = HealthDataAggregator.computeSummary(from: currentPeriodValues())
    }

    private func loadHeartRateData(requestID: Int) async throws {
        let range = extendedRange
        let interval = HealthDataAggregator.intervalComponents(for: selectedPeriod)
        let samples = try await heartRateService.fetchHeartRateHistory(
            start: range.start,
            end: range.end,
            interval: interval
        )
        let period = selectedPeriod
        let points = await Task.detached(priority: .userInitiated) {
            let raw = samples.map { ChartDataPoint(date: $0.date, value: $0.value) }.sorted { $0.date < $1.date }
            return period == .sixMonths || period == .year
                ? HealthDataAggregator.aggregateByAverage(raw, unit: period.aggregationUnit) : raw
        }.value
        guard isCurrentReloadRequest(requestID) else { return }
        captureVisibleSummarySource(samples.map { ChartDataPoint(date: $0.date, value: $0.value) }, requestID: requestID)
        chartData = points
        summaryStats = HealthDataAggregator.computeSummary(from: currentPeriodValues())
    }

    private func loadBodyFatData(requestID: Int) async throws {
        try await loadBodyCompositionData(requestID: requestID, fetch: bodyService.fetchBodyFat)
    }

    private func loadLeanBodyMassData(requestID: Int) async throws {
        try await loadBodyCompositionData(requestID: requestID, fetch: bodyService.fetchLeanBodyMass)
    }

    // MARK: - Helpers

    /// Extracts values only from the current (offset=0) period for summary stats.
    private func currentPeriodValues() -> [Double] {
        let currentRange = selectedPeriod.dateRange(offset: 0, referenceDate: historyReferenceDate)
        return chartData
            .filter { $0.date >= currentRange.start && $0.date <= currentRange.end }
            .map(\.value)
    }

    /// Extracts values from the current period using raw values and dates (for sleep).
    private func currentPeriodValues(from values: [Double], dates: [Date]) -> [Double] {
        let currentRange = selectedPeriod.dateRange(offset: 0, referenceDate: historyReferenceDate)
        return zip(values, dates)
            .filter { $0.1 >= currentRange.start && $0.1 <= currentRange.end }
            .map(\.0)
    }

    /// Groups workouts by day, summing either distance (km) or duration (min) based on workout type.
    private func groupWorkoutsByDay(_ workouts: [WorkoutSummary], useDistance override: Bool? = nil) -> [ChartDataPoint] {
        let calendar = Calendar.current
        let useDistance = override ?? (isDistanceBased && workouts.contains(where: { $0.distance != nil && $0.distance! > 0 }))

        var dailyValues: [Date: Double] = [:]
        for workout in workouts {
            let dayStart = calendar.startOfDay(for: workout.date)
            if useDistance {
                let km = (workout.distance ?? 0) / 1000.0
                dailyValues[dayStart, default: 0] += km
            } else {
                dailyValues[dayStart, default: 0] += workout.duration / 60.0
            }
        }
        return dailyValues
            .map { ChartDataPoint(date: $0.key, value: $0.value) }
            .sorted { $0.date < $1.date }
    }

    /// Whether the current workout type is distance-based.
    private var isDistanceBased: Bool {
        guard let typeName = workoutTypeName else { return false }
        return WorkoutSummary.isDistanceBasedType(typeName.lowercased())
    }

    private func buildExerciseTotals(from workouts: [WorkoutSummary]) -> ExerciseTotals? {
        guard !workouts.isEmpty else { return nil }
        let totalDuration = workouts.map(\.duration).reduce(0, +)
        let totalCalories = workouts.compactMap(\.calories).reduce(0, +)
        let totalDistance = workouts.compactMap(\.distance).reduce(0, +)
        return ExerciseTotals(
            workoutCount: workouts.count,
            totalDuration: totalDuration,
            totalCalories: totalCalories > 0 ? totalCalories : nil,
            totalDistanceMeters: totalDistance > 0 ? totalDistance : nil
        )
    }

    // MARK: - Highlights

    private func buildHighlights() {
        highlights = HighlightBuilder.buildHighlights(from: currentPeriodChartData())
    }

    /// Returns chart data filtered to the current period only (for highlights).
    private func currentPeriodChartData() -> [ChartDataPoint] {
        let currentRange = selectedPeriod.dateRange(offset: 0, referenceDate: historyReferenceDate)
        return chartData.filter { $0.date >= currentRange.start && $0.date <= currentRange.end }
    }

    // MARK: - Trend Line (Linear Regression)

    /// Computes a linear regression trend line for data visible in the current scroll window.
    /// Returns nil if fewer than 3 points or if the regression is degenerate.
    static func computeTrendLine(
        from data: [ChartDataPoint],
        period: TimePeriod,
        scrollPosition: Date
    ) -> [ChartDataPoint]? {
        let visibleEnd = scrollPosition.addingTimeInterval(period.visibleDomainSeconds)
        let visible = data.filter { $0.date >= scrollPosition && $0.date <= visibleEnd }
        guard visible.count >= 3 else { return nil }

        // Linear regression: y = mx + b
        let n = Double(visible.count)
        let referenceTime = visible.first!.date.timeIntervalSince1970

        let xs = visible.map { $0.date.timeIntervalSince1970 - referenceTime }
        let ys = visible.map(\.value)

        let sumX = xs.reduce(0, +)
        let sumY = ys.reduce(0, +)
        let sumXY = zip(xs, ys).reduce(0) { $0 + $1.0 * $1.1 }
        let sumX2 = xs.reduce(0) { $0 + $1 * $1 }

        let denominator = n * sumX2 - sumX * sumX
        guard abs(denominator) > 1e-10 else { return nil }

        let m = (n * sumXY - sumX * sumY) / denominator
        let b = (sumY - m * sumX) / n

        guard !m.isNaN && !m.isInfinite && !b.isNaN && !b.isInfinite else { return nil }

        // Generate two end points for the trend line
        guard let firstDate = visible.first?.date,
              let lastDate = visible.last?.date else { return nil }

        let x1 = firstDate.timeIntervalSince1970 - referenceTime
        let x2 = lastDate.timeIntervalSince1970 - referenceTime
        let y1 = m * x1 + b
        let y2 = m * x2 + b

        guard !y1.isNaN && !y1.isInfinite && !y2.isNaN && !y2.isInfinite else { return nil }

        return [
            ChartDataPoint(date: firstDate, value: y1),
            ChartDataPoint(date: lastDate, value: y2),
        ]
    }
}
