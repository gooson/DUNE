import Foundation
import Observation

enum BodyHistoryMetric: Hashable, Sendable, Identifiable {
    case measurement(InBodyMetric)
    case extra(InBodyCSVMetric)
    case regionalMuscle(InBodyRegion)
    case regionalFat(InBodyRegion)
    case regionalWaterRatio(InBodyRegion)
    case impedance(Int, InBodyRegion)
    case exerciseCalories(String)

    static var all: [Self] {
        let base: [InBodyMetric] = [.weight, .bodyFatPercentage, .leanBodyMass, .bodyMassIndex, .skeletalMuscleMass]
        return base.map(Self.measurement)
            + InBodyMetric.allCases.filter { !base.contains($0) }.map(Self.measurement)
            + InBodyCSVMetric.allCases.map(Self.extra)
            + InBodyRegion.allCases.map(Self.regionalMuscle)
            + InBodyRegion.allCases.map(Self.regionalFat)
            + InBodyRegion.allCases.map(Self.regionalWaterRatio)
            + InBodyMeasurement.frequencies.flatMap { frequency in
                InBodyRegion.allCases.map { Self.impedance(frequency, $0) }
            }
            + InBodyMeasurement.exercises.map(Self.exerciseCalories)
    }

    var id: String {
        switch self {
        case .measurement(let metric): metric.rawValue
        case .extra(let metric): "csv-\(metric.rawValue)"
        case .regionalMuscle(let region): "muscle-\(region.rawValue)"
        case .regionalFat(let region): "fat-\(region.rawValue)"
        case .regionalWaterRatio(let region): "water-ratio-\(region.rawValue)"
        case .impedance(let frequency, let region): "impedance-\(frequency)-\(region.rawValue)"
        case .exerciseCalories(let exercise): "exercise-\(exercise)"
        }
    }

    var label: String {
        switch self {
        case .measurement(let metric): metric.label
        case .extra(let metric): metric.label
        case .regionalMuscle(let region): "\(region.label) · \(InBodyCSVMetric.muscleMass.label)"
        case .regionalFat(let region): "\(region.label) · \(InBodyMetric.bodyFatMass.label)"
        case .regionalWaterRatio(let region): "\(region.label) · \(InBodyCSVMetric.extracellularWaterRatio.label)"
        case .impedance(let frequency, let region): "\(region.label) · \(frequency) kHz"
        case .exerciseCalories(let exercise): "\(InBodyExerciseLabel.label(exercise)) · \(String(localized: "Exercise Calories · 30 min"))"
        }
    }

    var unit: String {
        switch self {
        case .measurement(let metric): metric.unit
        case .extra(let metric): metric.unit
        case .regionalMuscle, .regionalFat: "kg"
        case .regionalWaterRatio: ""
        case .impedance: "Ω"
        case .exerciseCalories: "kcal"
        }
    }

    var isShared: Bool { healthKitKind != nil }

    var category: HealthMetric.Category? {
        switch self {
        case .measurement(.weight): .weight
        case .measurement(.bodyFatPercentage): .bodyFat
        case .measurement(.leanBodyMass): .leanBodyMass
        case .measurement(.bodyMassIndex): .bmi
        default: nil
        }
    }

    var healthKitKind: BodyCompositionSampleKind? {
        switch self {
        case .measurement(.weight): .weight
        case .measurement(.bodyFatPercentage): .bodyFatPercentage
        case .measurement(.leanBodyMass): .leanBodyMass
        case .measurement(.bodyMassIndex): .bodyMassIndex
        case .measurement(.height): .height
        default: nil
        }
    }

    var isCategoricalCode: Bool {
        switch self {
        case .extra(.upperLowerBalance), .extra(.upperLeftRightBalance), .extra(.lowerLeftRightBalance): true
        default: false
        }
    }

    static func from(category: HealthMetric.Category) -> Self? {
        switch category {
        case .weight: .measurement(.weight)
        case .bodyFat: .measurement(.bodyFatPercentage)
        case .leanBodyMass: .measurement(.leanBodyMass)
        case .bmi: .measurement(.bodyMassIndex)
        default: nil
        }
    }
}

enum BodyHistorySource: Hashable, Sendable {
    case inBody(InBodyImportSource)
    case manual
    case healthKit(name: String?, bundleIdentifier: String?)
}

struct BodyHistoryEvent: Identifiable, Sendable {
    let id: String
    let date: Date
    let source: BodyHistorySource
    var values: [BodyHistoryMetric: Double]
    let reportID: UUID?
    let bodyRecordID: UUID?
    let memo: String
    var matchedHealthKitSources: [String]
    let deviceModel: String?
    var matchedHealthKitByMetric: [BodyHistoryMetric: [String]] = [:]
    // Includes both local record IDs when a report linked an existing body record.
    var syncRecordIDs: [UUID] = []

    func sample(for metric: BodyHistoryMetric) -> BodyCompositionSample? {
        guard let value = values[metric] else { return nil }
        let identifiers = metric.healthKitKind.map { kind in
            syncRecordIDs.map { BodyCompositionWriteInput.syncIdentifier(recordID: $0, kind: kind) }
        } ?? []
        return BodyCompositionSample(value: value, date: date, syncIdentifier: identifiers.first,
                                     relatedSyncIdentifiers: Array(identifiers.dropFirst()))
    }
}

struct BodyHistoryPoint: Identifiable, Sendable {
    let id: String
    let eventID: String
    let date: Date
    let metric: BodyHistoryMetric
    let value: Double
    let source: BodyHistorySource
    let reportID: UUID?
    let bodyRecordID: UUID?
    let matchedHealthKitSources: [String]
}

struct BodyCompositionListItem: Identifiable, Sendable {
    let id: String
    let date: Date
    let weight: Double?
    let bodyFatPercentage: Double?
    let muscleMass: Double?
    let memo: String
    let source: Source

    enum Source: Sendable {
        case manual
        case healthKit
    }
}

struct BodyCompositionFormDraft: Sendable {
    let date: Date
    let weight: Double?
    let bodyFatPercentage: Double?
    let muscleMass: Double?
    let memo: String

    var writeInput: BodyCompositionWriteInput {
        BodyCompositionWriteInput(
            date: date,
            weight: weight,
            bodyFatPercentage: bodyFatPercentage,
            leanBodyMass: muscleMass
        )
    }

    func makeRecord() -> BodyCompositionRecord {
        BodyCompositionRecord(
            date: date,
            weight: weight,
            bodyFatPercentage: bodyFatPercentage,
            muscleMass: muscleMass,
            memo: memo
        )
    }

    func apply(to record: BodyCompositionRecord) {
        record.date = date
        record.weight = weight
        record.bodyFatPercentage = bodyFatPercentage
        record.muscleMass = muscleMass
        record.memo = memo
    }
}

@Observable
@MainActor
final class BodyCompositionViewModel {
    private let maxWeight = 500.0
    private let maxBodyFat = 100.0
    private let maxMuscleMass = 300.0
    private let maxMemoLength = 500

    var isShowingAddSheet = false
    var isShowingEditSheet = false
    var editingRecord: BodyCompositionRecord?

    // HealthKit data
    var healthKitItems: [BodyCompositionListItem] = []
    private(set) var healthKitSamples: [HealthMetric.Category: [BodyCompositionSample]] = [:]
    private(set) var healthKitHeightSamples: [BodyCompositionSample] = []
    var isLoadingHealthKit = false
    private(set) var healthKitReadFailed = false

    // Form fields
    var newWeight: String = ""
    var newBodyFat: String = ""
    var newMuscleMass: String = ""
    var newMemo: String = ""
    var selectedDate: Date = Date() { didSet { validationError = nil } }
    var validationError: String?
    var isSaving = false

    private let bodyCompositionService: BodyCompositionQuerying

    init(bodyCompositionService: BodyCompositionQuerying? = nil) {
        self.bodyCompositionService = bodyCompositionService ?? BodyCompositionQueryService(manager: .shared)
    }

    private var healthKitRequestID = 0

    func loadHealthKitData() async {
        healthKitRequestID += 1
        let requestID = healthKitRequestID
        isLoadingHealthKit = true
        defer {
            if requestID == healthKitRequestID { isLoadingHealthKit = false }
        }
        let end = Date()
        let service = bodyCompositionService
        // Independent fetches keep readable metrics available when one permission is denied.
        async let weightTask = Self.read { try await service.fetchWeight(start: .distantPast, end: end) }
        async let bodyFatTask = Self.read { try await service.fetchBodyFat(start: .distantPast, end: end) }
        async let leanBodyMassTask = Self.read { try await service.fetchLeanBodyMass(start: .distantPast, end: end) }
        async let bmiTask = Self.read { try await service.fetchBMI(start: .distantPast, end: end) }
        async let heightTask = Self.read { try await service.fetchHeight(start: .distantPast, end: end) }
        let (weights, bodyFats, leanBodyMasses, bmi, height) = await (weightTask, bodyFatTask, leanBodyMassTask, bmiTask, heightTask)
        guard !Task.isCancelled, requestID == healthKitRequestID else { return }
        healthKitReadFailed = weights == nil || bodyFats == nil || leanBodyMasses == nil || bmi == nil || height == nil
        for (category, fetched) in [(HealthMetric.Category.weight, weights), (.bodyFat, bodyFats),
                                    (.leanBodyMass, leanBodyMasses), (.bmi, bmi)] {
            healthKitSamples[category] = fetched
        }
        healthKitHeightSamples = height ?? []
        let retained = healthKitSamples
        let items = await Task.detached(priority: .userInitiated) {
            Self.mergeHistory(weights: retained[.weight] ?? [], bodyFats: retained[.bodyFat] ?? [],
                              leanBodyMasses: retained[.leanBodyMass] ?? [])
        }.value
        guard !Task.isCancelled, requestID == healthKitRequestID else { return }
        healthKitItems = items
    }

    nonisolated private static func read(_ fetch: @Sendable () async throws -> [BodyCompositionSample]) async -> [BodyCompositionSample]? {
        do { return try await fetch() }
        catch is CancellationError { return nil }
        catch {
            AppLogger.ui.error("Body composition HK load failed: \(error.localizedDescription)")
            return nil
        }
    }

    nonisolated static func mergeHistory(
        weights: [BodyCompositionSample],
        bodyFats: [BodyCompositionSample],
        leanBodyMasses: [BodyCompositionSample]
    ) -> [BodyCompositionListItem] {
        // Legacy list adapters still use the old item type. Preserve the actual
        // individual HealthKit sample date and identity for each item.
        let groups: [(InBodyMetric, [BodyCompositionSample])] = [(.weight, weights),
            (.bodyFatPercentage, bodyFats), (.leanBodyMass, leanBodyMasses)]
        return groups.flatMap { metric, values in
            InBodyUnifiedBodyHistory.deduplicatedRemoteSamples(values).enumerated().map { index, sample in
                BodyCompositionListItem(id: sample.uuid?.uuidString ?? "hk-\(metric.rawValue)-\(index)",
                    date: sample.date, weight: metric == .weight ? sample.value : nil,
                    bodyFatPercentage: metric == .bodyFatPercentage ? sample.value : nil,
                    muscleMass: metric == .leanBodyMass ? sample.value : nil, memo: "", source: .healthKit)
            }
        }.sorted { $0.date > $1.date }
    }

    func allItems(manualRecords: [BodyCompositionRecord]) -> [BodyCompositionListItem] {
        let manualItems = manualRecords.map { record in
            BodyCompositionListItem(
                id: record.id.uuidString,
                date: record.date,
                weight: record.weight,
                bodyFatPercentage: record.bodyFatPercentage,
                muscleMass: record.muscleMass,
                memo: record.memo,
                source: .manual
            )
        }
        let manualByMinute = Dictionary(grouping: manualItems) { floor($0.date.timeIntervalSince1970 / 60) }
        let unmatchedHealthKit = healthKitItems.filter { item in
            !(manualByMinute[floor(item.date.timeIntervalSince1970 / 60)] ?? []).contains { local in
                let pairs = [(item.weight, local.weight), (item.bodyFatPercentage, local.bodyFatPercentage), (item.muscleMass, local.muscleMass)]
                return pairs.allSatisfy { remote, recorded in
                    guard let remote else { return true }
                    return recorded.map { abs($0 - remote) < 0.001 } ?? false
                }
            }
        }
        return (manualItems + unmatchedHealthKit).sorted { $0.date > $1.date }
    }

    func latestValues(manualRecords: [BodyCompositionRecord]) -> BodyCompositionListItem? {
        allItems(manualRecords: manualRecords).first
    }

    /// Common event identity for H06 and the existing H01 / metric-detail snapshot.
    /// Report payload values remain attached to the original report timestamp.
    static func localHistoryEvents(manualRecords: [BodyCompositionRecord], reports: [InBodyMeasurementRecord]) -> [BodyHistoryEvent] {
        let byID = Dictionary(manualRecords.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var linkedIDs = Set<UUID>()
        var events: [BodyHistoryEvent] = []
        var reportFields: [UUID: Set<BodyHistoryMetric>] = [:]
        for report in reports {
            guard let measurement = report.measurement else { continue }
            linkedIDs.insert(report.bodyRecordID)
            var values: [BodyHistoryMetric: Double] = [:]
            for (metric, value) in measurement.values where metric.accepts(value) { values[.measurement(metric)] = value }
            for (metric, value) in measurement.csvValues ?? [:] where metric.accepts(value) { values[.extra(metric)] = value }
            for (region, value) in measurement.regionalMuscleMass ?? [:] where (0...500).contains(value) { values[.regionalMuscle(region)] = value }
            for (region, value) in measurement.regionalFatMass ?? [:] where (0...500).contains(value) { values[.regionalFat(region)] = value }
            for (region, value) in measurement.regionalWaterRatio ?? [:] where (0...1).contains(value) { values[.regionalWaterRatio(region)] = value }
            for frequency in InBodyMeasurement.frequencies {
                for region in InBodyRegion.allCases {
                    if let value = measurement.impedance[InBodyMeasurement.impedanceKey(frequency: frequency, region: region)], (1...2000).contains(value) {
                        values[.impedance(frequency, region)] = value
                    }
                }
            }
            for exercise in InBodyMeasurement.exercises {
                if let value = measurement.exerciseCalories[exercise], (1...2000).contains(value) {
                    values[.exerciseCalories(exercise)] = value
                }
            }
            guard !values.isEmpty else { continue }
            let body = byID[report.bodyRecordID]
            events.append(BodyHistoryEvent(id: "report-\(report.id.uuidString)", date: report.date, source: .inBody(report.source),
                values: values, reportID: report.id, bodyRecordID: report.bodyRecordID, memo: body?.memo ?? "",
                matchedHealthKitSources: [], deviceModel: measurement.deviceModel, syncRecordIDs: [report.id, report.bodyRecordID]))
            reportFields[report.bodyRecordID, default: []].formUnion(values.keys)
        }

        for body in manualRecords {
            let fields = [InBodyMetric.weight: body.weight, .bodyFatPercentage: body.bodyFatPercentage, .leanBodyMass: body.muscleMass]
            var values: [BodyHistoryMetric: Double] = [:]
            for (metric, value) in fields {
                guard let value, metric.accepts(value) else { continue }
                let key = BodyHistoryMetric.measurement(metric)
                if reportFields[body.id]?.contains(key) != true { values[key] = value }
            }
            guard !values.isEmpty else { continue }
            // A linked body record can include a manually entered measurement that
            // is absent from the result. Preserve that measurement as its own source.
            events.append(BodyHistoryEvent(id: "manual-\(body.id.uuidString)", date: body.date, source: .manual,
                values: values, reportID: nil, bodyRecordID: linkedIDs.contains(body.id) ? nil : body.id,
                memo: body.memo, matchedHealthKitSources: [], deviceModel: nil, syncRecordIDs: [body.id]))
        }
        return events.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date > $1.date }
    }

    private struct ManualHistoryKey: Equatable {
        let id: UUID
        let date: Date
        let weight: Double?
        let bodyFat: Double?
        let leanMass: Double?
        let memo: String
    }

    private struct ReportHistoryKey: Equatable {
        let id: UUID
        let bodyRecordID: UUID
        let date: Date
        let source: String
        let payload: Data
    }

    private struct HistoryKey: Equatable {
        let manual: [ManualHistoryKey]
        let reports: [ReportHistoryKey]
        let healthKit: [HealthMetric.Category: [BodyCompositionSample]]
        let height: [BodyCompositionSample]
    }

    @ObservationIgnored private var historyCache: (key: HistoryKey, events: [BodyHistoryEvent])?

    func historyEvents(manualRecords: [BodyCompositionRecord], reports: [InBodyMeasurementRecord]) -> [BodyHistoryEvent] {
        let key = HistoryKey(
            manual: manualRecords.map { ManualHistoryKey(id: $0.id, date: $0.date, weight: $0.weight,
                bodyFat: $0.bodyFatPercentage, leanMass: $0.muscleMass, memo: $0.memo) },
            reports: reports.map { ReportHistoryKey(id: $0.id, bodyRecordID: $0.bodyRecordID,
                date: $0.date, source: $0.sourceRawValue, payload: $0.payload) },
            healthKit: healthKitSamples, height: healthKitHeightSamples
        )
        if let historyCache, historyCache.key == key { return historyCache.events }
        var events = Self.localHistoryEvents(manualRecords: manualRecords, reports: reports)
        let localCount = events.count
        var remoteByMetric: [BodyHistoryMetric: [BodyCompositionSample]] = [:]
        for (category, samples) in healthKitSamples {
            guard let metric = BodyHistoryMetric.from(category: category) else { continue }
            remoteByMetric[metric] = samples
        }
        remoteByMetric[.measurement(.height)] = healthKitHeightSamples
        for (metric, samples) in remoteByMetric {
            let remote = InBodyUnifiedBodyHistory.deduplicatedRemoteSamples(samples)
            let local = events.prefix(localCount).enumerated().compactMap { index, event in
                event.sample(for: metric).map { (index, $0) }
            }
            let matches = InBodyUnifiedBodyHistory.remoteMatches(local: local.map(\.1), healthKit: remote)
            for (remoteIndex, sample) in remote.enumerated() {
                if let localIndex = matches[remoteIndex] {
                    let eventIndex = local[localIndex].0
                    let name = sample.sourceName ?? sample.sourceBundleIdentifier ?? String(localized: "Health App")
                    if !events[eventIndex].matchedHealthKitSources.contains(name) {
                        events[eventIndex].matchedHealthKitSources.append(name)
                    }
                    if events[eventIndex].matchedHealthKitByMetric[metric]?.contains(name) != true {
                        events[eventIndex].matchedHealthKitByMetric[metric, default: []].append(name)
                    }
                } else {
                    let id = sample.uuid?.uuidString ?? "\(sample.date.timeIntervalSince1970)-\(remoteIndex)"
                    events.append(BodyHistoryEvent(id: "health-\(metric.id)-\(id)", date: sample.date,
                        source: .healthKit(name: sample.sourceName, bundleIdentifier: sample.sourceBundleIdentifier),
                        values: [metric: sample.value], reportID: nil, bodyRecordID: nil, memo: "",
                        matchedHealthKitSources: [], deviceModel: nil))
                }
            }
        }
        let sorted = events.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date > $1.date }
        historyCache = (key, sorted)
        return sorted
    }

    static func metricPoints(events: [BodyHistoryEvent], metric: BodyHistoryMetric) -> [BodyHistoryPoint] {
        events.compactMap { event in
            guard let value = event.values[metric] else { return nil }
            return BodyHistoryPoint(id: "\(event.id)-\(metric.id)", eventID: event.id, date: event.date, metric: metric, value: value,
                source: event.source, reportID: event.reportID, bodyRecordID: event.bodyRecordID,
                matchedHealthKitSources: event.matchedHealthKitByMetric[metric] ?? [])
        }.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date > $1.date }
    }

    func createValidatedDraft() -> BodyCompositionFormDraft? {
        guard !isSaving else { return nil }

        if selectedDate.isFuture {
            validationError = String(localized: "Future dates are not allowed")
            return nil
        }

        guard let validated = validateInputs() else { return nil }
        isSaving = true
        return BodyCompositionFormDraft(
            date: selectedDate,
            weight: validated.weight,
            bodyFatPercentage: validated.bodyFat,
            muscleMass: validated.muscleMass,
            memo: String(newMemo.prefix(maxMemoLength))
        )
    }

    func createValidatedRecord() -> BodyCompositionRecord? {
        createValidatedDraft()?.makeRecord()
    }

    func didFinishSaving() {
        isSaving = false
    }

    func apply(_ draft: BodyCompositionFormDraft, to record: BodyCompositionRecord) {
        draft.apply(to: record)
    }

    private func validateInputs() -> (weight: Double?, bodyFat: Double?, muscleMass: Double?)? {
        validationError = nil

        if newWeight.isEmpty && newBodyFat.isEmpty && newMuscleMass.isEmpty {
            validationError = String(localized: "Enter at least one body measurement")
            return nil
        }

        let weight: Double? = newWeight.isEmpty ? nil : Double(newWeight)
        if !newWeight.isEmpty {
            guard let w = weight, w > 0, w < maxWeight else {
                validationError = String(localized: "Weight must be between 0 and \(Int(maxWeight)) kg")
                return nil
            }
        }

        let bodyFat: Double? = newBodyFat.isEmpty ? nil : Double(newBodyFat)
        if !newBodyFat.isEmpty {
            guard let bf = bodyFat, bf >= 0, bf <= maxBodyFat else {
                validationError = String(localized: "Body fat must be between \(0.formatted(.percent)) and \(Int(maxBodyFat).formatted(.percent))")
                return nil
            }
        }

        let muscleMass: Double? = newMuscleMass.isEmpty ? nil : Double(newMuscleMass)
        if !newMuscleMass.isEmpty {
            guard let mm = muscleMass, mm > 0, mm < maxMuscleMass else {
                validationError = String(localized: "Lean body mass must be between 0 and \(Int(maxMuscleMass)) kg")
                return nil
            }
        }

        return (weight: weight, bodyFat: bodyFat, muscleMass: muscleMass)
    }

    func startEditing(_ record: BodyCompositionRecord, presentsSheet: Bool = true) {
        editingRecord = record
        newWeight = record.weight.map { String(format: "%.1f", $0) } ?? ""
        newBodyFat = record.bodyFatPercentage.map { String(format: "%.1f", $0) } ?? ""
        newMuscleMass = record.muscleMass.map { String(format: "%.1f", $0) } ?? ""
        newMemo = record.memo
        selectedDate = record.date
        isShowingEditSheet = presentsSheet
    }

    func resetForm() {
        newWeight = ""
        newBodyFat = ""
        newMuscleMass = ""
        newMemo = ""
        selectedDate = Date()
        validationError = nil
        editingRecord = nil
    }

}
