import Foundation
import Observation

// MARK: - WellnessViewModel

@Observable
@MainActor
final class WellnessViewModel {
    // MARK: - Published State

    var wellnessScore: WellnessScore?
    var physicalCards: [VitalCardData] = []
    var activeCards: [VitalCardData] = []
    private(set) var bodyComparisons: [HealthMetric.Category: WellnessBodyComparison] = [:]
    private(set) var healthTrendComparisons: [HealthMetric.Category: HealthTrendComparison] = [:]
    private var healthTrendQuery: any HealthTrendQuerying = HealthTrendQueryService()

    var isLoading = false
    var partialFailureMessage: String?
    private(set) var isMirroredReadOnlyMode = false

    // Sleep sub-state (consumed by hero card)
    var sleepScore: Int?
    var conditionScore: Int?
    var bodyScore: Int?
    var bodyScoreDetail: BodyScoreDetail?
    var postureScore: Int? {
        didSet {
            if let score = postureScore {
                let clamped = max(0, min(100, score))
                if clamped != score {
                    postureScore = clamped  // only recurses once; recursive call hits clamped==score path
                    return
                }
            }
            if postureScore != oldValue { recalculateWellnessScore() }
        }
    }

    // Full condition score for detail navigation
    var conditionScoreFull: ConditionScore?

    // Trend inputs for wellness detail charts
    var sleepDetailTrend: [SleepDailySample] = []
    var hrvDetailTrend: [DailySample] = []
    var rhrDetailTrend: [DailySample] = []

    // Sleep prediction
    var sleepPrediction: SleepQualityPrediction?

    // Watch posture summary (received via WatchConnectivity)
    var watchPostureSummary: DailyPostureSummary?

    // MARK: - Dependencies

    private let healthKitManager: HealthKitManager
    private let sleepService: SleepQuerying
    private let bodyService: BodyCompositionQuerying
    private let hrvService: HRVQuerying
    private let vitalsService: VitalsQuerying
    private let heartRateService: HeartRateQuerying
    private let wellnessScoreUseCase: WellnessScoreCalculating
    private let sleepScoreUseCase: SleepScoreCalculating
    private let conditionScoreUseCase: ConditionScoreCalculating
    private let sleepPredictionUseCase: SleepQualityPredicting
    private let trendAnalysisService: TrendAnalysisService
    private let sharedHealthDataService: SharedHealthDataService?
    private let scoreRefreshService: ScoreRefreshService?

    /// Hourly sparkline data for the wellness hero card.
    /// Stored (not computed read-through to ScoreRefreshService) to avoid cross-observable
    /// observation chain that causes NavigationStack layout feedback loops.
    private(set) var wellnessSparkline: HourlySparklineData = .empty

    // MARK: - Internal State

    private var loadTask: Task<Void, Never>?
    private static let staleDays = 3
    private var loadRequestID = 0
    private var wellnessSourceReadStartedAt: Date?

    // MARK: - Init

    init(
        sleepService: SleepQuerying? = nil,
        bodyService: BodyCompositionQuerying? = nil,
        hrvService: HRVQuerying? = nil,
        vitalsService: VitalsQuerying? = nil,
        heartRateService: HeartRateQuerying? = nil,
        healthKitManager: HealthKitManager = .shared,
        wellnessScoreUseCase: WellnessScoreCalculating? = nil,
        sleepScoreUseCase: SleepScoreCalculating? = nil,
        conditionScoreUseCase: ConditionScoreCalculating? = nil,
        sleepPredictionUseCase: SleepQualityPredicting = PredictSleepQualityUseCase(),
        trendAnalysisService: TrendAnalysisService = TrendAnalysisService(),
        sharedHealthDataService: SharedHealthDataService? = nil,
        scoreRefreshService: ScoreRefreshService? = nil
    ) {
        self.healthKitManager = healthKitManager
        self.sleepService = sleepService ?? SleepQueryService(manager: healthKitManager)
        self.bodyService = bodyService ?? BodyCompositionQueryService(manager: healthKitManager)
        self.hrvService = hrvService ?? HRVQueryService(manager: healthKitManager)
        self.vitalsService = vitalsService ?? VitalsQueryService(manager: healthKitManager)
        self.heartRateService = heartRateService ?? HeartRateQueryService(manager: healthKitManager)
        self.wellnessScoreUseCase = wellnessScoreUseCase ?? CalculateWellnessScoreUseCase()
        self.sleepScoreUseCase = sleepScoreUseCase ?? CalculateSleepScoreUseCase()
        self.conditionScoreUseCase = conditionScoreUseCase ?? CalculateConditionScoreUseCase()
        self.sleepPredictionUseCase = sleepPredictionUseCase
        self.trendAnalysisService = trendAnalysisService
        self.sharedHealthDataService = sharedHealthDataService
        self.scoreRefreshService = scoreRefreshService
    }

    // MARK: - Public

    func loadData() {
        // Cancel-before-spawn (Correction #16)
        invalidateLoadRequests()
        loadTask?.cancel()
        loadTask = Task { await performLoad() }

        // Refresh Watch posture summary
        watchPostureSummary = WatchSessionManager.shared.receivedPostureSummary
    }

    /// Re-run wellness score calculation with current cached inputs.
    /// Called when `postureScore` arrives asynchronously after initial load.
    func recalculateWellnessScore() {
        let bodyTrend: CalculateWellnessScoreUseCase.BodyTrend? = bodyScoreDetail.map {
            .init(weightChange: $0.weightChange)
        }
        wellnessScore = wellnessScoreUseCase.execute(input: .init(
            sleepScore: sleepScore,
            conditionScore: conditionScore,
            bodyTrend: bodyTrend,
            postureScore: postureScore
        ))
        if !isLoading, let wellnessSourceReadStartedAt {
            WidgetDataWriter.writeWellnessScore(wellnessScore, sourceReadStartedAt: wellnessSourceReadStartedAt)
        }
    }

    /// Async entry point for `.refreshable` — awaits load completion so spinner persists.
    func performRefresh() async {
        invalidateLoadRequests()
        loadTask?.cancel()
        let task = Task { await performLoad() }
        loadTask = task
        await task.value
    }

    /// Recomputes tonight's sleep quality prediction from available data.
    /// Call after loadData completes, or when relevant inputs change.
    func recomputeSleepPrediction(todayWorkoutIntensity: Double = 0) {
        if ProcessInfo.processInfo.arguments.contains("--ui-design-map-sleep-prediction") {
            let environment = ProcessInfo.processInfo.environment
            let isUITesting = ProcessInfo.processInfo.arguments.contains("--uitesting")
            if isUITesting, environment["DUNE_UI_SLEEP_PREDICTION_SCORE"] == "none" {
                sleepPrediction = nil
                return
            }
            let fixtureScore = isUITesting ? Int(environment["DUNE_UI_SLEEP_PREDICTION_SCORE"] ?? "") : nil
            let fixtureConfidence = isUITesting
                ? SleepQualityPrediction.Confidence(rawValue: environment["DUNE_UI_SLEEP_PREDICTION_CONFIDENCE"] ?? "") : nil
            sleepPrediction = SleepQualityPrediction(
                predictedScore: fixtureScore ?? 78,
                confidence: fixtureConfidence ?? .medium,
                factors: [
                    .init(type: .recentSleepPattern, impact: .positive,
                          detail: "Recent sleep has been consistent"),
                    .init(type: .conditionLevel, impact: .neutral,
                          detail: "Today's condition is steady")
                ],
                tips: ["Keep a regular bedtime tonight"]
            )
            return
        }
        guard !sleepDetailTrend.isEmpty else {
            sleepPrediction = nil
            return
        }

        // Recent sleep scores from sleepDetailTrend (convert minutes to rough 0-100 score)
        let recentSleepScores = sleepDetailTrend
            .sorted { $0.date > $1.date }
            .prefix(14)
            .map { sample -> Int in
                // Normalize: 480 min (8h) = 100
                min(100, max(0, Int(sample.minutes / 480.0 * 100.0)))
            }

        // HRV trend from hrvDetailTrend
        let hrvTrend: TrendDirection
        if hrvDetailTrend.count >= 3 {
            let analysis = trendAnalysisService.analyzeTrend(
                values: hrvDetailTrend.map { (date: $0.date, value: $0.value) }
            )
            hrvTrend = analysis.direction
        } else {
            hrvTrend = .insufficient
        }

        // Sleep duration variance (proxy for bedtime consistency)
        let sleepDurationVariance: Double
        if sleepDetailTrend.count >= 3 {
            let durations = sleepDetailTrend.map(\.minutes)
            let mean = durations.reduce(0, +) / Double(durations.count)
            let variance = durations.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(durations.count)
            sleepDurationVariance = variance > 0 ? variance.squareRoot() : 0
        } else {
            sleepDurationVariance = 0
        }

        let input = PredictSleepQualityUseCase.Input(
            recentSleepScores: recentSleepScores,
            todayWorkoutIntensity: todayWorkoutIntensity,
            hrvTrend: hrvTrend,
            bedtimeVarianceMinutes: sleepDurationVariance,
            conditionScore: conditionScore,
            dataAvailableDays: sleepDetailTrend.filter { $0.minutes > 0 }.count
        )
        sleepPrediction = sleepPredictionUseCase.execute(input: input)
    }

    // MARK: - Loading

    private func performLoad() async {
        let sourceReadStartedAt = Date()
        let requestID = beginLoadRequest()
        isLoading = true
        partialFailureMessage = nil
        defer { finishLoadRequest(requestID) }
        let healthKitAvailable = healthKitManager.isAvailable
        isMirroredReadOnlyMode = !healthKitAvailable

        // Collect results using TaskGroup for 10+ parallel queries (Correction #5)
        let results = await fetchAllData(canQueryHealthKit: healthKitAvailable)

        guard isCurrentLoadRequest(requestID) else { return } // Correction #17
        // Keep trend inputs for wellness detail charts
        sleepDetailTrend = results.sleepWeekly
            .sorted { $0.date < $1.date }
            .map { SleepDailySample(date: $0.date, minutes: $0.totalMinutes) }
        hrvDetailTrend = results.hrvWeekly
            .sorted { $0.date < $1.date }
            .map { DailySample(date: $0.date, value: $0.value) }
        rhrDetailTrend = results.rhrWeekly
            .sorted { $0.date < $1.date }
            .map { DailySample(date: $0.date, value: $0.value) }

        // Build cards from results
        var cards: [VitalCardData] = []

        // --- Sleep ---
        if let sleep = results.sleep {
            sleepScore = sleep.score
            let sparkline = results.sleepWeekly.map(\.totalMinutes)
            cards.append(buildCard(
                category: .sleep,
                title: String(localized: "Sleep"),
                rawValue: sleep.totalMinutes,
                formattedValue: Self.formatSleepMinutes(sleep.totalMinutes),
                unit: "",
                change: nil,
                sparkline: sparkline,
                date: results.sleepDate ?? Date(),
                isHistorical: results.sleepIsHistorical
            ))
        } else {
            sleepScore = nil
        }

        // --- Condition (HRV/RHR) ---
        if let condition = results.condition {
            conditionScore = condition.score
            conditionScoreFull = condition
        } else {
            conditionScore = nil
            conditionScoreFull = nil
        }

        // --- HRV ---
        if let hrv = results.latestHRV {
            let sparkline = results.hrvWeekly.map(\.value)
            cards.append(buildCard(
                category: .hrv,
                title: String(localized: "HRV"),
                rawValue: hrv.value,
                formattedValue: hrv.value.formattedWithSeparator(),
                unit: "ms",
                change: nil,
                sparkline: sparkline,
                date: hrv.date,
                isHistorical: false
            ))
        }

        // --- RHR ---
        if let rhr = results.latestRHR {
            let sparkline = results.rhrWeekly.map(\.value)
            cards.append(buildCard(
                category: .rhr,
                title: String(localized: "Resting HR"),
                rawValue: rhr.value,
                formattedValue: rhr.value.formattedWithSeparator(),
                unit: "bpm",
                change: nil,
                sparkline: sparkline,
                date: rhr.date,
                isHistorical: false
            ))
        }

        // --- Body Composition (Weight) ---
        if let weight = results.latestWeight {
            let change = results.weightWeekAgo.map { weight.value - $0 }
            let sparkline = results.weightHistory.sorted { $0.date < $1.date }.map(\.value)
            cards.append(buildCard(
                category: .weight,
                title: String(localized: "Weight"),
                rawValue: weight.value,
                formattedValue: weight.value.formattedWithSeparator(fractionDigits: 1),
                unit: "kg",
                change: change,
                sparkline: sparkline,
                date: weight.date,
                isHistorical: false
            ))
        }

        // --- BMI ---
        if let bmi = results.latestBMI {
            cards.append(buildCard(
                category: .bmi,
                title: String(localized: "BMI"),
                rawValue: bmi.value,
                formattedValue: bmi.value.formattedWithSeparator(fractionDigits: 1),
                unit: "",
                change: nil,
                sparkline: [],
                date: bmi.date,
                isHistorical: false
            ))
        }

        // --- Body Fat ---
        if let bf = results.latestBodyFat {
            let sparkline = results.bodyFatHistory.sorted { $0.date < $1.date }.map(\.value)
            cards.append(buildCard(
                category: .bodyFat,
                title: String(localized: "Body Fat"),
                rawValue: bf.value,
                formattedValue: bf.value.formattedWithSeparator(fractionDigits: 1),
                unit: "%",
                change: nil,
                sparkline: sparkline,
                date: bf.date,
                isHistorical: false
            ))
        }

        // --- Lean Body Mass ---
        if let lbm = results.latestLeanBodyMass {
            cards.append(buildCard(
                category: .leanBodyMass,
                title: String(localized: "Lean Body Mass"),
                rawValue: lbm.value,
                formattedValue: lbm.value.formattedWithSeparator(fractionDigits: 1),
                unit: "kg",
                change: nil,
                sparkline: [],
                date: lbm.date,
                isHistorical: false
            ))
        }

        // --- Heart Rate (general) ---
        if let hr = results.latestHeartRate {
            let sparkline = results.heartRateHistory.map(\.value)
            cards.append(buildCard(
                category: .heartRate,
                title: String(localized: "Heart Rate"),
                rawValue: hr.value,
                formattedValue: hr.value.formattedWithSeparator(),
                unit: "bpm",
                change: nil,
                sparkline: sparkline,
                date: hr.date,
                isHistorical: false
            ))
        }

        // --- SpO2 (HealthKit returns decimal fraction: 0.98 = 98%) ---
        if let spo2 = results.latestSpO2 {
            let displayValue = spo2.value * 100
            let sparkline = results.spo2History.map { $0.value * 100 }
            cards.append(buildCard(
                category: .spo2,
                title: String(localized: "Blood Oxygen"),
                rawValue: displayValue,
                formattedValue: displayValue.formattedWithSeparator(),
                unit: "%",
                change: nil,
                sparkline: sparkline,
                date: spo2.date,
                isHistorical: false
            ))
        }

        // --- Respiratory Rate ---
        if let resp = results.latestRespRate {
            let sparkline = results.respRateHistory.map(\.value)
            cards.append(buildCard(
                category: .respiratoryRate,
                title: String(localized: "Respiratory Rate"),
                rawValue: resp.value,
                formattedValue: resp.value.formattedWithSeparator(),
                unit: "breaths/min",
                change: nil,
                sparkline: sparkline,
                date: resp.date,
                isHistorical: false
            ))
        }

        // --- VO2 Max ---
        if let vo2 = selectFreshestSample(primary: results.latestVO2Max, from: results.vo2MaxHistory) {
            let sparkline = results.vo2MaxHistory.map(\.value)
            cards.append(buildCard(
                category: .vo2Max,
                title: String(localized: "VO2 Max"),
                rawValue: vo2.value,
                formattedValue: vo2.value.formattedWithSeparator(fractionDigits: 1),
                unit: "ml/kg/min",
                change: nil,
                sparkline: sparkline,
                date: vo2.date,
                isHistorical: false
            ))
        }

        // --- HR Recovery ---
        if let hrr = results.latestHRRecovery {
            let sparkline = results.hrRecoveryHistory.map(\.value)
            cards.append(buildCard(
                category: .heartRateRecovery,
                title: String(localized: "HR Recovery"),
                rawValue: hrr.value,
                formattedValue: hrr.value.formattedWithSeparator(),
                unit: "bpm",
                change: nil,
                sparkline: sparkline,
                date: hrr.date,
                isHistorical: false
            ))
        }

        // --- Wrist Temperature ---
        if let temp = results.latestWristTemp, let baseline = results.wristTempBaseline {
            let delta = temp.value - baseline
            let sparkline = results.wristTempHistory.map { $0.value - baseline }
            cards.append(buildCard(
                category: .wristTemperature,
                title: String(localized: "Wrist Temp"),
                rawValue: delta,
                formattedValue: delta.formattedWithSeparator(fractionDigits: 1, alwaysShowSign: true),
                unit: "°C",
                change: nil,
                sparkline: sparkline,
                date: temp.date,
                isHistorical: false
            ))
        }

        guard isCurrentLoadRequest(requestID) else { return }

        // Keep measured comparison dates in a separate observable value. VitalCardData
        // deliberately retains its existing change and equality behavior.
        let comparisonInputs: [(HealthMetric.Category, VitalSample?, [BodyCompositionSample], ClosedRange<Double>)] = [
            (.weight, results.latestWeight, results.weightComparisonHistory, 0.000001...500),
            (.bmi, results.latestBMI, results.bmiComparisonHistory, 0.000001...100),
            (.bodyFat, results.latestBodyFat, results.bodyFatComparisonHistory, 0.000001...100),
            (.leanBodyMass, results.latestLeanBodyMass, results.leanComparisonHistory, 0.000001...300)
        ]
        bodyComparisons = Dictionary(uniqueKeysWithValues: comparisonInputs.compactMap { item in
            WellnessBodyComparison.select(current: item.1, history: item.2, validRange: item.3)
                .map { (item.0, $0) }
        })

        // --- Body Trend for Wellness Score ---
        let bodyTrend = buildBodyTrend(results: results)
        let computedBodyDetail = bodyTrend?.detail
        bodyScoreDetail = computedBodyDetail
        bodyScore = computedBodyDetail?.finalScore

        // --- Compute Wellness Score ---
        wellnessScore = wellnessScoreUseCase.execute(input: .init(
            sleepScore: sleepScore,
            conditionScore: conditionScore,
            bodyTrend: bodyTrend,
            postureScore: postureScore
        ))
        wellnessSourceReadStartedAt = sourceReadStartedAt
        WidgetDataWriter.writeWellnessScore(wellnessScore, sourceReadStartedAt: sourceReadStartedAt)

        // Persist hourly score snapshot for sparkline tracking
        if let service = scoreRefreshService, let wellness = wellnessScore {
            await service.recordSnapshot(
                conditionScore: nil,
                wellnessScore: wellness.score,
                readinessScore: nil
            )
            await service.loadTodaySparklines()
        }
        wellnessSparkline = scoreRefreshService?.wellnessSparkline ?? .empty
        guard isCurrentLoadRequest(requestID) else { return }

        // Sort and split into sections (Correction #88: atomic update)
        let sortedCards = cards.sorted { a, b in
            if a.isStale != b.isStale { return !a.isStale }
            return a.lastUpdated > b.lastUpdated
        }
        physicalCards = sortedCards.filter { $0.section == .physical }
        activeCards = sortedCards.filter { $0.section == .active }

        // Partial failure message (Correction #25) — only for actual fetch errors, not missing data
        let primarySources: Set<FetchKey> = [.sleep, .condition, .weight, .heartRate, .spo2, .respRate, .vo2Max, .hrRecovery, .wristTemp]
        let failedSources = results.errorKeys.intersection(primarySources)
        if !failedSources.isEmpty, failedSources.count < primarySources.count {
            partialFailureMessage = String(
                localized: "Some data could not be loaded (\(failedSources.count) of \(primarySources.count) sources)"
            )
        } else {
            let comparisonSources: Set<FetchKey> = [.weightComparison, .bmiComparison, .bodyFatComparison, .leanComparison]
            let failedComparisons = results.errorKeys.intersection(comparisonSources)
            if !failedComparisons.isEmpty {
                partialFailureMessage = String(
                    localized: "Some data could not be loaded (\(failedComparisons.count) of \(comparisonSources.count) sources)"
                )
            }
        }

        recomputeSleepPrediction()
        await loadHealthTrendComparisons(requestID: requestID)
    }

    private func loadHealthTrendComparisons(requestID: Int) async {
        let arguments = ProcessInfo.processInfo.arguments
        let fixture = arguments.contains("--ui-health-trend-fixture") || arguments.contains("--ui-health-trend-gap")
        guard healthKitManager.isAvailable || fixture,
              !arguments.contains("--uitesting") || fixture else {
            healthTrendComparisons = [:]
            return
        }
        let referenceDate = Date()
        let query = healthTrendQuery
        let next = await withTaskGroup(of: (HealthMetric.Category, HealthTrendComparison?).self,
                                       returning: [HealthMetric.Category: HealthTrendComparison].self) { group in
            for metric in HealthTrendMetric.allCases {
                group.addTask {
                    do {
                        let days = try await query.fetchDays(for: metric, referenceDate: referenceDate, calendar: .current)
                        return (metric.category, EvaluateHealthTrendUseCase.evaluate(metric: metric, days: days, referenceDate: referenceDate))
                    } catch { return (metric.category, nil) }
                }
            }
            var result: [HealthMetric.Category: HealthTrendComparison] = [:]
            for await (category, comparison) in group { if let comparison { result[category] = comparison } }
            return result
        }
        guard isCurrentLoadRequest(requestID) else { return }
        healthTrendComparisons = next
    }

    private func beginLoadRequest() -> Int {
        loadRequestID += 1
        return loadRequestID
    }

    private func invalidateLoadRequests() {
        loadRequestID += 1
    }

    private func isCurrentLoadRequest(_ requestID: Int) -> Bool {
        requestID == loadRequestID && !Task.isCancelled
    }

    private func finishLoadRequest(_ requestID: Int) {
        if requestID == loadRequestID {
            isLoading = false
        }
    }

    // MARK: - Parallel Fetch

    private struct FetchResults: Sendable {
        // Error tracking: only actual fetch errors, not "no data available"
        var errorKeys: Set<FetchKey> = []
        // Sleep
        var sleep: CalculateSleepScoreUseCase.Output?
        var sleepDate: Date?
        var sleepIsHistorical: Bool = false
        var sleepWeekly: [DailySleep] = []
        // Condition
        var condition: ConditionScore?
        // HRV / RHR (raw values for individual cards)
        var latestHRV: VitalSample?
        var latestRHR: VitalSample?
        var hrvWeekly: [VitalSample] = []
        var rhrWeekly: [VitalSample] = []
        // Heart Rate (general, non-workout)
        var latestHeartRate: VitalSample?
        var heartRateHistory: [VitalSample] = []
        // Body
        var latestWeight: VitalSample?
        var weightWeekAgo: Double?
        var weightHistory: [BodyCompositionSample] = []
        var latestBMI: VitalSample?
        var latestBodyFat: VitalSample?
        var bodyFatHistory: [BodyCompositionSample] = []
        var latestLeanBodyMass: VitalSample?
        var weightComparisonHistory: [BodyCompositionSample] = []
        var bmiComparisonHistory: [BodyCompositionSample] = []
        var bodyFatComparisonHistory: [BodyCompositionSample] = []
        var leanComparisonHistory: [BodyCompositionSample] = []
        // Vitals
        var latestSpO2: VitalSample?
        var spo2History: [VitalSample] = []
        var latestRespRate: VitalSample?
        var respRateHistory: [VitalSample] = []
        var latestVO2Max: VitalSample?
        var vo2MaxHistory: [VitalSample] = []
        var latestHRRecovery: VitalSample?
        var hrRecoveryHistory: [VitalSample] = []
        var latestWristTemp: VitalSample?
        var wristTempBaseline: Double?
        var wristTempHistory: [VitalSample] = []
    }

    private enum FetchKey: Sendable {
        case sleep
        case sleepWeekly
        case condition
        case hrvWeekly
        case rhrWeekly
        case heartRate
        case heartRateHistory
        case weight
        case weightHistory
        case bmi
        case bodyFat
        case bodyFatHistory
        case leanBodyMass
        case weightComparison
        case bmiComparison
        case bodyFatComparison
        case leanComparison
        case spo2
        case spo2History
        case respRate
        case respRateHistory
        case vo2Max
        case vo2MaxHistory
        case hrRecovery
        case hrRecoveryHistory
        case wristTemp
        case wristTempBaseline
        case wristTempHistory
    }

    private enum FetchValue: Sendable {
        case sleepResult(output: CalculateSleepScoreUseCase.Output?, date: Date?, isHistorical: Bool)
        case sleepWeekly([DailySleep])
        case conditionResult(score: ConditionScore?, latestHRV: VitalSample?, latestRHR: VitalSample?)
        case hrvWeeklyResult([VitalSample])
        case rhrWeeklyResult([VitalSample])
        case vitalSample(VitalSample?)
        case vitalHistory([VitalSample])
        case weightHistoryResult([BodyCompositionSample])
        case bodyCompositionHistory([BodyCompositionSample])
        case baselineResult(Double?)
        case empty
        case fetchError
    }

    private func fetchAllData(canQueryHealthKit: Bool) async -> FetchResults {
        var results = FetchResults()
        let sharedSnapshotTask = Task { [sharedHealthDataService] in
            await sharedHealthDataService?.fetchSnapshot()
        }
        defer { sharedSnapshotTask.cancel() }

        guard canQueryHealthKit else {
            if let sharedSnapshot = await sharedSnapshotTask.value {
                applySharedSnapshot(sharedSnapshot, to: &results)
            }
            return results
        }

        let now = Date()
        let todayStart = Calendar.current.startOfDay(for: now)
        let comparisonStart = Calendar.current.date(byAdding: .day, value: -40, to: todayStart) ?? todayStart

        await withTaskGroup(of: (FetchKey, FetchValue).self) { [
            sleepService, bodyService, hrvService, vitalsService, heartRateService,
            sleepScoreUseCase, conditionScoreUseCase, todayStart, comparisonStart, now
        ] group in
            // --- Weight ---
            group.addTask {
                guard !Task.isCancelled else { return (.weight, .empty) }
                do {
                    if let todayWeight = try await bodyService.fetchWeight(start: todayStart, end: now)
                        .filter({ $0.value.isFinite && $0.value > 0 && $0.value <= 500 && $0.date <= now })
                        .max(by: { $0.date < $1.date }) {
                        return (.weight, .vitalSample(VitalSample(value: todayWeight.value, date: todayWeight.date)))
                    }
                    if let w = try await bodyService.fetchLatestWeight(withinDays: 30),
                       w.value.isFinite, w.value > 0, w.value <= 500, w.date <= now {
                        return (.weight, .vitalSample(VitalSample(value: w.value, date: w.date)))
                    }
                    return (.weight, .empty)
                } catch {
                    AppLogger.ui.error("[Wellness] weight fetch failed: \(error.localizedDescription)")
                    return (.weight, .fetchError)
                }
            }

            // One bounded range query per metric supplies measured comparison dates.
            group.addTask {
                guard !Task.isCancelled else { return (.weightComparison, .empty) }
                do {
                    return (.weightComparison, .bodyCompositionHistory(try await bodyService.fetchWeight(start: comparisonStart, end: now)))
                } catch {
                    AppLogger.ui.error("[Wellness] weightComparison fetch failed: \(error.localizedDescription)")
                    return (.weightComparison, .fetchError)
                }
            }
            group.addTask {
                guard !Task.isCancelled else { return (.bmiComparison, .empty) }
                do {
                    return (.bmiComparison, .bodyCompositionHistory(try await bodyService.fetchBMI(start: comparisonStart, end: now)))
                } catch {
                    AppLogger.ui.error("[Wellness] bmiComparison fetch failed: \(error.localizedDescription)")
                    return (.bmiComparison, .fetchError)
                }
            }
            group.addTask {
                guard !Task.isCancelled else { return (.bodyFatComparison, .empty) }
                do {
                    return (.bodyFatComparison, .bodyCompositionHistory(try await bodyService.fetchBodyFat(start: comparisonStart, end: now)))
                } catch {
                    AppLogger.ui.error("[Wellness] bodyFatComparison fetch failed: \(error.localizedDescription)")
                    return (.bodyFatComparison, .fetchError)
                }
            }
            group.addTask {
                guard !Task.isCancelled else { return (.leanComparison, .empty) }
                do {
                    return (.leanComparison, .bodyCompositionHistory(try await bodyService.fetchLeanBodyMass(start: comparisonStart, end: now)))
                } catch {
                    AppLogger.ui.error("[Wellness] leanComparison fetch failed: \(error.localizedDescription)")
                    return (.leanComparison, .fetchError)
                }
            }

            // --- Weight History (sparkline) ---
            group.addTask {
                guard !Task.isCancelled else { return (.weightHistory, .empty) }
                do {
                    let history = try await bodyService.fetchWeight(days: 14)
                    return (.weightHistory, .weightHistoryResult(history))
                } catch {
                    AppLogger.ui.error("[Wellness] weightHistory fetch failed: \(error.localizedDescription)")
                    return (.weightHistory, .fetchError)
                }
            }

            // --- BMI ---
            group.addTask {
                guard !Task.isCancelled else { return (.bmi, .empty) }
                do {
                    if let todayBMI = try await bodyService.fetchBMI(start: todayStart, end: now)
                        .filter({ $0.value.isFinite && $0.value > 0 && $0.value <= 100 && $0.date <= now })
                        .max(by: { $0.date < $1.date }) {
                        return (.bmi, .vitalSample(VitalSample(value: todayBMI.value, date: todayBMI.date)))
                    }
                    if let b = try await bodyService.fetchLatestBMI(withinDays: 30),
                       b.value.isFinite, b.value > 0, b.value <= 100, b.date <= now {
                        return (.bmi, .vitalSample(VitalSample(value: b.value, date: b.date)))
                    }
                    return (.bmi, .empty)
                } catch {
                    AppLogger.ui.error("[Wellness] bmi fetch failed: \(error.localizedDescription)")
                    return (.bmi, .fetchError)
                }
            }

            // --- Body Fat ---
            group.addTask {
                guard !Task.isCancelled else { return (.bodyFat, .empty) }
                do {
                    if let todayBodyFat = try await bodyService.fetchBodyFat(start: todayStart, end: now)
                        .filter({ $0.value.isFinite && $0.value > 0 && $0.value <= 100 && $0.date <= now })
                        .max(by: { $0.date < $1.date }) {
                        return (.bodyFat, .vitalSample(VitalSample(value: todayBodyFat.value, date: todayBodyFat.date)))
                    }
                    if let latest = try await bodyService.fetchLatestBodyFat(withinDays: 30),
                       latest.value.isFinite, latest.value > 0, latest.value <= 100, latest.date <= now {
                        return (.bodyFat, .vitalSample(VitalSample(value: latest.value, date: latest.date)))
                    }
                    return (.bodyFat, .empty)
                } catch {
                    AppLogger.ui.error("[Wellness] bodyFat fetch failed: \(error.localizedDescription)")
                    return (.bodyFat, .fetchError)
                }
            }

            // --- Body Fat History (sparkline) ---
            group.addTask {
                guard !Task.isCancelled else { return (.bodyFatHistory, .empty) }
                do {
                    let history = try await bodyService.fetchBodyFat(days: 30)
                    return (.bodyFatHistory, .bodyCompositionHistory(history))
                } catch {
                    AppLogger.ui.error("[Wellness] bodyFatHistory fetch failed: \(error.localizedDescription)")
                    return (.bodyFatHistory, .fetchError)
                }
            }

            // --- Lean Body Mass ---
            group.addTask {
                guard !Task.isCancelled else { return (.leanBodyMass, .empty) }
                do {
                    if let todayLeanBodyMass = try await bodyService.fetchLeanBodyMass(start: todayStart, end: now)
                        .filter({ $0.value.isFinite && $0.value > 0 && $0.value <= 300 && $0.date <= now })
                        .max(by: { $0.date < $1.date }) {
                        return (.leanBodyMass, .vitalSample(VitalSample(value: todayLeanBodyMass.value, date: todayLeanBodyMass.date)))
                    }
                    if let lbm = try await bodyService.fetchLatestLeanBodyMass(withinDays: 30),
                       lbm.value.isFinite, lbm.value > 0, lbm.value <= 300, lbm.date <= now {
                        return (.leanBodyMass, .vitalSample(VitalSample(value: lbm.value, date: lbm.date)))
                    }
                    return (.leanBodyMass, .empty)
                } catch {
                    AppLogger.ui.error("[Wellness] leanBodyMass fetch failed: \(error.localizedDescription)")
                    return (.leanBodyMass, .fetchError)
                }
            }

            // --- Heart Rate (general) ---
            group.addTask {
                guard !Task.isCancelled else { return (.heartRate, .empty) }
                do {
                    let sample = try await heartRateService.fetchLatestHeartRate(withinDays: 1)
                    return (.heartRate, .vitalSample(sample))
                } catch {
                    AppLogger.ui.error("[Wellness] heartRate fetch failed: \(error.localizedDescription)")
                    return (.heartRate, .fetchError)
                }
            }

            // --- Heart Rate History (sparkline) ---
            group.addTask {
                guard !Task.isCancelled else { return (.heartRateHistory, .empty) }
                do {
                    let history = try await heartRateService.fetchHeartRateHistory(days: 7)
                    return (.heartRateHistory, .vitalHistory(history))
                } catch {
                    AppLogger.ui.error("[Wellness] heartRateHistory fetch failed: \(error.localizedDescription)")
                    return (.heartRateHistory, .fetchError)
                }
            }

            // --- SpO2 (value is decimal fraction, e.g. 0.98 = 98%) ---
            group.addTask {
                guard !Task.isCancelled else { return (.spo2, .empty) }
                do {
                    let sample = try await vitalsService.fetchLatestSpO2(withinDays: 7)
                    return (.spo2, .vitalSample(sample))
                } catch {
                    AppLogger.ui.error("[Wellness] spo2 fetch failed: \(error.localizedDescription)")
                    return (.spo2, .fetchError)
                }
            }

            // --- SpO2 History ---
            group.addTask {
                guard !Task.isCancelled else { return (.spo2History, .empty) }
                do {
                    let history = try await vitalsService.fetchSpO2Collection(days: 7)
                    return (.spo2History, .vitalHistory(history))
                } catch {
                    AppLogger.ui.error("[Wellness] spo2History fetch failed: \(error.localizedDescription)")
                    return (.spo2History, .fetchError)
                }
            }

            // --- Respiratory Rate ---
            group.addTask {
                guard !Task.isCancelled else { return (.respRate, .empty) }
                do {
                    let sample = try await vitalsService.fetchLatestRespiratoryRate(withinDays: 7)
                    return (.respRate, .vitalSample(sample))
                } catch {
                    AppLogger.ui.error("[Wellness] respRate fetch failed: \(error.localizedDescription)")
                    return (.respRate, .fetchError)
                }
            }

            // --- Respiratory Rate History ---
            group.addTask {
                guard !Task.isCancelled else { return (.respRateHistory, .empty) }
                do {
                    let history = try await vitalsService.fetchRespiratoryRateCollection(days: 7)
                    return (.respRateHistory, .vitalHistory(history))
                } catch {
                    AppLogger.ui.error("[Wellness] respRateHistory fetch failed: \(error.localizedDescription)")
                    return (.respRateHistory, .fetchError)
                }
            }

            // --- VO2 Max ---
            group.addTask {
                guard !Task.isCancelled else { return (.vo2Max, .empty) }
                do {
                    let sample = try await vitalsService.fetchLatestVO2Max(withinDays: 180)
                    return (.vo2Max, .vitalSample(sample))
                } catch {
                    AppLogger.ui.error("[Wellness] vo2Max fetch failed: \(error.localizedDescription)")
                    return (.vo2Max, .fetchError)
                }
            }

            // --- VO2 Max History ---
            group.addTask {
                guard !Task.isCancelled else { return (.vo2MaxHistory, .empty) }
                do {
                    let history = try await vitalsService.fetchVO2MaxHistory(days: 90)
                    return (.vo2MaxHistory, .vitalHistory(history))
                } catch {
                    AppLogger.ui.error("[Wellness] vo2MaxHistory fetch failed: \(error.localizedDescription)")
                    return (.vo2MaxHistory, .fetchError)
                }
            }

            // --- HR Recovery ---
            group.addTask {
                guard !Task.isCancelled else { return (.hrRecovery, .empty) }
                do {
                    let sample = try await vitalsService.fetchLatestHeartRateRecovery(withinDays: 30)
                    return (.hrRecovery, .vitalSample(sample))
                } catch {
                    AppLogger.ui.error("[Wellness] hrRecovery fetch failed: \(error.localizedDescription)")
                    return (.hrRecovery, .fetchError)
                }
            }

            // --- HR Recovery History ---
            group.addTask {
                guard !Task.isCancelled else { return (.hrRecoveryHistory, .empty) }
                do {
                    let history = try await vitalsService.fetchHeartRateRecoveryHistory(days: 90)
                    return (.hrRecoveryHistory, .vitalHistory(history))
                } catch {
                    AppLogger.ui.error("[Wellness] hrRecoveryHistory fetch failed: \(error.localizedDescription)")
                    return (.hrRecoveryHistory, .fetchError)
                }
            }

            // --- Wrist Temperature ---
            group.addTask {
                guard !Task.isCancelled else { return (.wristTemp, .empty) }
                do {
                    let sample = try await vitalsService.fetchLatestWristTemperature(withinDays: 7)
                    return (.wristTemp, .vitalSample(sample))
                } catch {
                    AppLogger.ui.error("[Wellness] wristTemp fetch failed: \(error.localizedDescription)")
                    return (.wristTemp, .fetchError)
                }
            }

            // --- Wrist Temperature Baseline ---
            group.addTask {
                guard !Task.isCancelled else { return (.wristTempBaseline, .empty) }
                do {
                    let baseline = try await vitalsService.fetchWristTemperatureBaseline(days: 14)
                    return (.wristTempBaseline, .baselineResult(baseline))
                } catch {
                    AppLogger.ui.error("[Wellness] wristTempBaseline fetch failed: \(error.localizedDescription)")
                    return (.wristTempBaseline, .fetchError)
                }
            }

            // --- Wrist Temperature History ---
            group.addTask {
                guard !Task.isCancelled else { return (.wristTempHistory, .empty) }
                do {
                    let history = try await vitalsService.fetchWristTemperatureCollection(days: 7)
                    return (.wristTempHistory, .vitalHistory(history))
                } catch {
                    AppLogger.ui.error("[Wellness] wristTempHistory fetch failed: \(error.localizedDescription)")
                    return (.wristTempHistory, .fetchError)
                }
            }

            let sharedSnapshot = await sharedSnapshotTask.value
            if let sharedSnapshot {
                applySharedSnapshot(sharedSnapshot, to: &results)
            } else {
                // --- Sleep ---
                group.addTask {
                    guard !Task.isCancelled else { return (.sleep, .empty) }
                    do {
                        let today = Date()
                        var stages = try await sleepService.fetchSleepStages(for: today)
                        var sleepDate: Date? = today
                        var isHistorical = false

                        if stages.isEmpty {
                            if let latest = try await sleepService.fetchLatestSleepStages(withinDays: 7) {
                                stages = latest.stages
                                sleepDate = latest.date
                                isHistorical = true
                            } else {
                                sleepDate = nil
                            }
                        }

                        let output = stages.isEmpty ? nil : sleepScoreUseCase.execute(input: .init(stages: stages))
                        return (.sleep, .sleepResult(output: output, date: sleepDate, isHistorical: isHistorical))
                    } catch {
                        AppLogger.ui.error("[Wellness] sleep fetch failed: \(error.localizedDescription)")
                        return (.sleep, .fetchError)
                    }
                }

                // --- Sleep Weekly ---
                group.addTask {
                    guard !Task.isCancelled else { return (.sleepWeekly, .empty) }
                    do {
                        let calendar = Calendar.current
                        let today = Date()

                        let dailyData = try await withThrowingTaskGroup(of: DailySleep?.self) { inner in
                            for dayOffset in 0..<7 {
                                inner.addTask { [sleepService] in
                                    guard let date = calendar.date(byAdding: .day, value: -dayOffset, to: today) else { return nil }
                                    let stages = try await sleepService.fetchSleepStages(for: date)
                                    let totalMinutes = stages.filter { $0.stage != .awake }.map(\.duration).reduce(0, +) / 60.0
                                    return DailySleep(date: date, totalMinutes: totalMinutes)
                                }
                            }
                            var collected: [DailySleep] = []
                            for try await item in inner {
                                if let item { collected.append(item) }
                            }
                            return collected
                        }
                        return (.sleepWeekly, .sleepWeekly(dailyData.sorted { $0.date < $1.date }))
                    } catch {
                        AppLogger.ui.error("[Wellness] sleepWeekly fetch failed: \(error.localizedDescription)")
                        return (.sleepWeekly, .fetchError)
                    }
                }

                // --- Condition (HRV + RHR) ---
                group.addTask {
                    guard !Task.isCancelled else { return (.condition, .empty) }
                    do {
                        let calendar = Calendar.current
                        let today = Date()
                        let rhrCollectionStart = calendar.date(
                            byAdding: .day,
                            value: -CalculateConditionScoreUseCase.conditionWindowDays,
                            to: today
                        ) ?? today
                        async let hrvSamplesTask = hrvService.fetchHRVSamples(days: 14)
                        async let latestRHRSampleTask = hrvService.fetchLatestRestingHeartRate(withinDays: 1)
                        async let rhrCollectionTask = hrvService.fetchRHRCollection(
                            start: rhrCollectionStart,
                            end: today,
                            interval: DateComponents(day: 1)
                        )
                        let hrvSamples = try await hrvSamplesTask
                        let latestRHRSample = try await latestRHRSampleTask
                        let rhrCollection = try await rhrCollectionTask
                        let todayRHR: Double? = latestRHRSample?.value
                        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
                        let yesterdayRHR = try await hrvService.fetchRestingHeartRate(for: yesterday)

                        let output = conditionScoreUseCase.execute(input: .init(
                            hrvSamples: hrvSamples,
                            rhrDailyAverages: rhrCollection.map { .init(date: $0.date, value: $0.average) },
                            todayRHR: todayRHR,
                            yesterdayRHR: yesterdayRHR
                        ))

                        // Extract latest HRV/RHR raw values for individual cards (Correction #22: range validation)
                        let latestHRV: VitalSample? = hrvSamples.first.flatMap { sample in
                            sample.value > 0 && sample.value <= 500 ? VitalSample(value: sample.value, date: sample.date) : nil
                        }
                        let latestRHRVital: VitalSample? = latestRHRSample.flatMap { sample in
                            sample.value >= 20 && sample.value <= 300 ? VitalSample(value: sample.value, date: sample.date) : nil
                        }

                        return (.condition, .conditionResult(score: output.score, latestHRV: latestHRV, latestRHR: latestRHRVital))
                    } catch {
                        AppLogger.ui.error("[Wellness] condition fetch failed: \(error.localizedDescription)")
                        return (.condition, .fetchError)
                    }
                }

                // --- HRV Weekly (sparkline) ---
                group.addTask {
                    guard !Task.isCancelled else { return (.hrvWeekly, .empty) }
                    do {
                        let calendar = Calendar.current
                        let end = Date()
                        let start = calendar.date(byAdding: .day, value: -7, to: end) ?? end
                        let history = try await hrvService.fetchHRVCollection(
                            start: start, end: end, interval: DateComponents(day: 1)
                        )
                        return (.hrvWeekly, .hrvWeeklyResult(history.map { VitalSample(value: $0.average, date: $0.date) }))
                    } catch {
                        AppLogger.ui.error("[Wellness] hrvWeekly fetch failed: \(error.localizedDescription)")
                        return (.hrvWeekly, .fetchError)
                    }
                }

                // --- RHR Weekly (sparkline) ---
                group.addTask {
                    guard !Task.isCancelled else { return (.rhrWeekly, .empty) }
                    do {
                        let calendar = Calendar.current
                        let end = Date()
                        let start = calendar.date(byAdding: .day, value: -7, to: end) ?? end
                        let history = try await hrvService.fetchRHRCollection(
                            start: start, end: end, interval: DateComponents(day: 1)
                        )
                        return (.rhrWeekly, .rhrWeeklyResult(history.map { VitalSample(value: $0.average, date: $0.date) }))
                    } catch {
                        AppLogger.ui.error("[Wellness] rhrWeekly fetch failed: \(error.localizedDescription)")
                        return (.rhrWeekly, .fetchError)
                    }
                }
            }

            // Collect all results
            for await (key, value) in group {
                if case .fetchError = value {
                    results.errorKeys.insert(key)
                    continue
                }
                switch (key, value) {
                case let (.sleep, .sleepResult(output, date, isHistorical)):
                    results.sleep = output
                    results.sleepDate = date
                    results.sleepIsHistorical = isHistorical
                case let (.sleepWeekly, .sleepWeekly(weekly)):
                    results.sleepWeekly = weekly
                case let (.condition, .conditionResult(score, latestHRV, latestRHR)):
                    results.condition = score
                    results.latestHRV = latestHRV
                    results.latestRHR = latestRHR
                case let (.hrvWeekly, .hrvWeeklyResult(history)):
                    results.hrvWeekly = history
                case let (.rhrWeekly, .rhrWeeklyResult(history)):
                    results.rhrWeekly = history
                case let (.weight, .vitalSample(sample)):
                    results.latestWeight = sample
                case let (.weightHistory, .weightHistoryResult(history)):
                    results.weightHistory = history
                case let (.bmi, .vitalSample(sample)):
                    results.latestBMI = sample
                case let (.bodyFat, .vitalSample(sample)):
                    results.latestBodyFat = sample
                case let (.bodyFatHistory, .bodyCompositionHistory(history)):
                    results.bodyFatHistory = history
                case let (.leanBodyMass, .vitalSample(sample)):
                    results.latestLeanBodyMass = sample
                case let (.weightComparison, .bodyCompositionHistory(history)):
                    results.weightComparisonHistory = history
                case let (.bmiComparison, .bodyCompositionHistory(history)):
                    results.bmiComparisonHistory = history
                case let (.bodyFatComparison, .bodyCompositionHistory(history)):
                    results.bodyFatComparisonHistory = history
                case let (.leanComparison, .bodyCompositionHistory(history)):
                    results.leanComparisonHistory = history
                case let (.heartRate, .vitalSample(sample)):
                    results.latestHeartRate = sample
                case let (.heartRateHistory, .vitalHistory(history)):
                    results.heartRateHistory = history
                case let (.spo2, .vitalSample(sample)):
                    results.latestSpO2 = sample
                case let (.spo2History, .vitalHistory(history)):
                    results.spo2History = history
                case let (.respRate, .vitalSample(sample)):
                    results.latestRespRate = sample
                case let (.respRateHistory, .vitalHistory(history)):
                    results.respRateHistory = history
                case let (.vo2Max, .vitalSample(sample)):
                    results.latestVO2Max = sample
                case let (.vo2MaxHistory, .vitalHistory(history)):
                    results.vo2MaxHistory = history
                case let (.hrRecovery, .vitalSample(sample)):
                    results.latestHRRecovery = sample
                case let (.hrRecoveryHistory, .vitalHistory(history)):
                    results.hrRecoveryHistory = history
                case let (.wristTemp, .vitalSample(sample)):
                    results.latestWristTemp = sample
                case let (.wristTempBaseline, .baselineResult(baseline)):
                    results.wristTempBaseline = baseline
                case let (.wristTempHistory, .vitalHistory(history)):
                    results.wristTempHistory = history
                default:
                    break
                }
            }
        }

        // Compute weight week-ago for change calculation
        if let latestWeight = results.latestWeight {
            let weekAgoWeight = results.weightHistory
                .filter { Calendar.current.dateComponents([.day], from: $0.date, to: latestWeight.date).day ?? 0 >= 6 }
                .last
            results.weightWeekAgo = weekAgoWeight?.value
        }

        return results
    }

    private func applySharedSnapshot(_ snapshot: SharedHealthSnapshot, to results: inout FetchResults) {
        if let sleepInput = snapshot.sleepScoreInput {
            results.sleep = sleepScoreUseCase.execute(input: .init(stages: sleepInput.stages))
            results.sleepDate = sleepInput.date
            results.sleepIsHistorical = sleepInput.isHistorical
        }

        results.sleepWeekly = buildSleepWeeklySeries(from: snapshot)

        results.condition = snapshot.conditionScore

        results.latestHRV = snapshot.hrvSamples.first.flatMap { sample in
            sample.value > 0 && sample.value <= 500 && sample.value.isFinite
                ? VitalSample(value: sample.value, date: sample.date)
                : nil
        }
        results.latestRHR = snapshot.effectiveRHR.flatMap { rhr in
            rhr.value >= 20 && rhr.value <= 300 && rhr.value.isFinite
                ? VitalSample(value: rhr.value, date: rhr.date)
                : nil
        }

        results.hrvWeekly = buildHRVWeeklyHistory(from: snapshot.hrvSamples)
        results.rhrWeekly = snapshot.rhrCollection
            .filter { $0.average > 0 && $0.average.isFinite }
            .sorted { $0.date < $1.date }
            .suffix(7)
            .map { VitalSample(value: $0.average, date: $0.date) }

        let sleepSources: Set<SharedHealthSnapshot.Source> = [.todaySleepStages, .yesterdaySleepStages, .latestSleepStages]
        if !snapshot.failedSources.isDisjoint(with: sleepSources) {
            results.errorKeys.insert(.sleep)
        }
        if snapshot.failedSources.contains(.sleepDailyDurations) {
            results.errorKeys.insert(.sleepWeekly)
        }

        let conditionSources: Set<SharedHealthSnapshot.Source> = [.hrvSamples, .todayRHR, .yesterdayRHR, .latestRHR]
        if !snapshot.failedSources.isDisjoint(with: conditionSources) {
            results.errorKeys.insert(.condition)
        }
        if snapshot.failedSources.contains(.hrvSamples) {
            results.errorKeys.insert(.hrvWeekly)
        }
        if snapshot.failedSources.contains(.rhrCollection) {
            results.errorKeys.insert(.rhrWeekly)
        }
    }

    private func buildHRVWeeklyHistory(from samples: [HRVSample]) -> [VitalSample] {
        let calendar = Calendar.current
        let endDate = Date()
        let startDate = calendar.date(byAdding: .day, value: -7, to: endDate) ?? endDate

        let grouped = Dictionary(grouping: samples) { sample in
            calendar.startOfDay(for: sample.date)
        }

        return grouped.compactMap { date, daySamples in
            guard date >= startDate else { return nil }
            let validValues = daySamples
                .map(\.value)
                .filter { $0 > 0 && $0 <= 500 && $0.isFinite }
            guard !validValues.isEmpty else { return nil }
            let average = validValues.reduce(0, +) / Double(validValues.count)
            return VitalSample(value: average, date: date)
        }
        .sorted { $0.date < $1.date }
    }

    private func buildSleepWeeklySeries(from snapshot: SharedHealthSnapshot) -> [DailySleep] {
        let calendar = Calendar.current
        let totalsByDay = snapshot.sleepDailyDurations.reduce(into: [Date: Double]()) { partialResult, item in
            partialResult[calendar.startOfDay(for: item.date)] = item.totalMinutes
        }

        return (0..<7).reversed().compactMap { dayOffset in
            guard let date = calendar.date(byAdding: .day, value: -dayOffset, to: snapshot.fetchedAt) else {
                return nil
            }
            let day = calendar.startOfDay(for: date)
            return DailySleep(date: day, totalMinutes: totalsByDay[day] ?? 0)
        }
    }

    // MARK: - Helpers

    private func buildCard(
        category: HealthMetric.Category,
        title: String,
        rawValue: Double,
        formattedValue: String,
        unit: String,
        change: Double?,
        sparkline: [Double],
        date: Date,
        isHistorical: Bool
    ) -> VitalCardData {
        let daysSince = Calendar.current.dateComponents([.day], from: date, to: Date()).day ?? 0
        let isStale = daysSince >= Self.staleDays

        let metric = HealthMetric(
            id: category.rawValue,
            name: title,
            value: rawValue,
            unit: unit,
            change: isHistorical ? nil : change,
            date: date,
            category: category,
            isHistorical: isHistorical
        )

        let fractionDigits = metric.changeFractionDigits

        var changeStr: String?
        var changePositive: Bool? // Note: true means numerically positive, not necessarily "good" (e.g. weight increase)
        if let change, !isHistorical { // Correction #24: skip change for historical data
            let absChange = abs(change)
            if absChange >= 0.1 {
                changeStr = change.formattedWithSeparator(fractionDigits: fractionDigits, alwaysShowSign: true)
                changePositive = change > 0
            }
        }

        return VitalCardData(
            id: category.rawValue,
            category: category,
            section: CardSection.section(for: category),
            title: title,
            value: formattedValue,
            unit: unit,
            change: changeStr,
            changeIsPositive: changePositive,
            sparklineData: sparkline,
            metric: metric,
            lastUpdated: date,
            isStale: isStale
        )
    }

    private func buildBodyTrend(results: FetchResults) -> CalculateWellnessScoreUseCase.BodyTrend? {
        let weightChange: Double?
        if let current = results.latestWeight, let weekAgo = results.weightWeekAgo {
            weightChange = current.value - weekAgo
        } else {
            weightChange = nil
        }

        guard weightChange != nil else { return nil }

        return CalculateWellnessScoreUseCase.BodyTrend(
            weightChange: weightChange
        )
    }

    private static func formatSleepMinutes(_ minutes: Double) -> String {
        let hours = Int(minutes) / 60
        let mins = Int(minutes) % 60
        if hours > 0 {
            return "\(hours)h \(mins)m"
        }
        return "\(mins)m"
    }

    private func selectFreshestSample(primary: VitalSample?, from history: [VitalSample]) -> VitalSample? {
        guard let newestFromHistory = history.max(by: { $0.date < $1.date }) else {
            return primary
        }

        guard let primary else {
            return newestFromHistory
        }

        return newestFromHistory.date > primary.date ? newestFromHistory : primary
    }
}
