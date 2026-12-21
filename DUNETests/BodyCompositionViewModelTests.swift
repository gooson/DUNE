import Foundation
import Testing
@testable import DUNE

private actor BodyCompositionHistoryServiceMock: BodyCompositionQuerying {
    var requestedWeightStart: Date?
    var weights: [BodyCompositionSample]
    var bodyFats: [BodyCompositionSample]
    var leanMasses: [BodyCompositionSample]
    var bmis: [BodyCompositionSample]
    private var weightReadFails = false

    func failWeightRead() { weightReadFails = true }

    init(
        weights: [BodyCompositionSample] = [],
        bodyFats: [BodyCompositionSample] = [],
        leanMasses: [BodyCompositionSample] = [],
        bmis: [BodyCompositionSample] = []
    ) {
        self.weights = weights
        self.bodyFats = bodyFats
        self.leanMasses = leanMasses
        self.bmis = bmis
    }

    func fetchWeight(days: Int) async throws -> [BodyCompositionSample] { weights }
    func fetchBodyFat(days: Int) async throws -> [BodyCompositionSample] { bodyFats }
    func fetchLeanBodyMass(days: Int) async throws -> [BodyCompositionSample] { leanMasses }
    func fetchWeight(start: Date, end: Date) async throws -> [BodyCompositionSample] {
        requestedWeightStart = start
        if weightReadFails { throw CocoaError(.fileReadUnknown) }
        return weights.filter { $0.date >= start && $0.date <= end }
    }
    func fetchLatestWeight(withinDays days: Int) async throws -> (value: Double, date: Date)? { nil }
    func fetchBMI(for date: Date) async throws -> Double? { nil }
    func fetchLatestBMI(withinDays days: Int) async throws -> (value: Double, date: Date)? { nil }
    func fetchBMI(start: Date, end: Date) async throws -> [BodyCompositionSample] { bmis }
    func fetchBodyFat(start: Date, end: Date) async throws -> [BodyCompositionSample] { bodyFats }
    func fetchLeanBodyMass(start: Date, end: Date) async throws -> [BodyCompositionSample] { leanMasses }
    func fetchLatestBodyFat(withinDays days: Int) async throws -> (value: Double, date: Date)? { nil }
    func fetchLatestLeanBodyMass(withinDays days: Int) async throws -> (value: Double, date: Date)? { nil }
}

@Suite("BodyCompositionViewModel")
@MainActor
struct BodyCompositionViewModelTests {
    @Test("Full history includes 2011 and retains multiple measurements in the same day")
    func fullHistoryAndLatestMeasurement() async {
        let old = Date(timeIntervalSince1970: 1_293_840_000)
        let today = Calendar.current.startOfDay(for: Date())
        let service = BodyCompositionHistoryServiceMock(weights: [
            .init(value: 70, date: today.addingTimeInterval(2)),
            .init(value: 71, date: today.addingTimeInterval(1)),
            .init(value: 80, date: old)
        ])
        let vm = BodyCompositionViewModel(bodyCompositionService: service)
        await vm.loadHealthKitData()
        #expect(await service.requestedWeightStart == .distantPast)
        #expect(vm.healthKitItems.count == 3)
        #expect(vm.healthKitItems.first?.weight == 70)
        #expect(vm.healthKitItems.last?.date == old)
        #expect(!vm.isLoadingHealthKit)
    }

    @Test("An unsuccessful HealthKit read removes stale measurements and reports the failure")
    func unavailableHealthKitHistory() async {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let service = BodyCompositionHistoryServiceMock(weights: [.init(value: 70, date: date)],
            bmis: [.init(value: 23, date: date)])
        let vm = BodyCompositionViewModel(bodyCompositionService: service)
        await vm.loadHealthKitData()
        #expect(!vm.healthKitReadFailed)
        #expect(vm.historyEvents(manualRecords: [], reports: []).count == 2)
        await service.failWeightRead()
        await vm.loadHealthKitData()
        #expect(vm.healthKitReadFailed)
        let events = vm.historyEvents(manualRecords: [], reports: [])
        #expect(events.count == 1)
        #expect(events.first?.values[.measurement(.bodyMassIndex)] == 23)
    }

    @Test("Editing an existing record invalidates the unified event snapshot")
    func editedRecordInvalidatesHistory() {
        let vm = BodyCompositionViewModel(bodyCompositionService: BodyCompositionHistoryServiceMock())
        let body = BodyCompositionRecord(weight: 70)
        #expect(vm.historyEvents(manualRecords: [body], reports: []).first?.values[.measurement(.weight)] == 70)
        body.weight = 71
        #expect(vm.historyEvents(manualRecords: [body], reports: []).first?.values[.measurement(.weight)] == 71)
    }

    @Test("createValidatedRecord returns record with valid inputs")
    func validRecord() {
        let vm = BodyCompositionViewModel()
        vm.newWeight = "70.5"
        vm.newBodyFat = "15.0"
        vm.newMuscleMass = "30.0"
        vm.newMemo = "Test"

        let record = vm.createValidatedRecord()
        #expect(record != nil)
        #expect(record?.weight == 70.5)
        #expect(record?.bodyFatPercentage == 15.0)
        #expect(record?.muscleMass == 30.0)
        #expect(vm.validationError == nil)
    }

    @Test("createValidatedRecord returns nil for invalid weight")
    func invalidWeight() {
        let vm = BodyCompositionViewModel()
        vm.newWeight = "600"

        let record = vm.createValidatedRecord()
        #expect(record == nil)
        #expect(vm.validationError != nil)
    }

    @Test("createValidatedRecord returns nil for invalid body fat")
    func invalidBodyFat() {
        let vm = BodyCompositionViewModel()
        vm.newBodyFat = "101"

        let record = vm.createValidatedRecord()
        #expect(record == nil)
        #expect(vm.validationError != nil)
    }

    @Test("createValidatedRecord returns nil for invalid muscle mass")
    func invalidMuscleMass() {
        let vm = BodyCompositionViewModel()
        vm.newMuscleMass = "350"

        let record = vm.createValidatedRecord()
        #expect(record == nil)
        #expect(vm.validationError != nil)
    }

    @Test("createValidatedRecord requires at least one body measurement")
    func emptyOptionalFields() {
        let vm = BodyCompositionViewModel()
        let record = vm.createValidatedRecord()
        #expect(record == nil)
        #expect(vm.validationError != nil)
    }

    @Test("Memo is truncated to 500 characters")
    func memoTruncation() {
        let vm = BodyCompositionViewModel()
        vm.newWeight = "70"
        vm.newMemo = String(repeating: "a", count: 600)

        let record = vm.createValidatedRecord()
        #expect(record != nil)
        #expect(record?.memo.count == 500)
    }

    @Test("isSaving prevents duplicate creation")
    func isSavingGuard() {
        let vm = BodyCompositionViewModel()
        vm.isSaving = true

        let record = vm.createValidatedRecord()
        #expect(record == nil)
    }

    @Test("createValidatedRecord keeps saving state until save finishes")
    func savingLifecycle() {
        let vm = BodyCompositionViewModel()
        vm.newWeight = "70.0"

        let record = vm.createValidatedRecord()

        #expect(record != nil)
        #expect(vm.isSaving)

        vm.didFinishSaving()
        #expect(vm.isSaving == false)
    }

    @Test("resetForm clears all fields")
    func resetForm() {
        let vm = BodyCompositionViewModel()
        vm.newWeight = "70"
        vm.newBodyFat = "15"
        vm.newMuscleMass = "30"
        vm.newMemo = "test"
        vm.validationError = "error"

        vm.resetForm()
        #expect(vm.newWeight == "")
        #expect(vm.newBodyFat == "")
        #expect(vm.newMuscleMass == "")
        #expect(vm.newMemo == "")
        #expect(vm.validationError == nil)
    }

    // MARK: - Date Selection

    @Test("createValidatedRecord uses selectedDate")
    func usesSelectedDate() {
        let vm = BodyCompositionViewModel()
        vm.newWeight = "70.0"
        let pastDate = Calendar.current.date(byAdding: .day, value: -3, to: Date())!
        vm.selectedDate = pastDate

        let record = vm.createValidatedRecord()
        #expect(record != nil)
        #expect(record?.date == pastDate)
    }

    @Test("createValidatedRecord rejects future date")
    func rejectsFutureDate() {
        let vm = BodyCompositionViewModel()
        vm.newWeight = "70.0"
        vm.selectedDate = Calendar.current.date(byAdding: .day, value: 1, to: Date())!

        let record = vm.createValidatedRecord()
        #expect(record == nil)
        #expect(vm.validationError != nil)
    }

    @Test("resetForm resets selectedDate to now")
    func resetFormResetsDate() {
        let vm = BodyCompositionViewModel()
        vm.selectedDate = Calendar.current.date(byAdding: .day, value: -5, to: Date())!

        let before = Date()
        vm.resetForm()
        let after = Date()

        #expect(vm.selectedDate >= before)
        #expect(vm.selectedDate <= after)
    }

    @Test("startEditing restores record date")
    func startEditingRestoresDate() {
        let vm = BodyCompositionViewModel()
        let record = BodyCompositionRecord(
            date: Calendar.current.date(byAdding: .day, value: -2, to: Date())!,
            weight: 72.0
        )
        vm.startEditing(record)
        #expect(vm.selectedDate == record.date)
        #expect(vm.newWeight == "72.0")
    }

    @Test("history editing does not present a second sheet")
    func historyEditingUsesLocalPresentation() {
        let vm = BodyCompositionViewModel()
        let record = BodyCompositionRecord(weight: 72.0)
        vm.startEditing(record, presentsSheet: false)
        #expect(vm.editingRecord === record)
        #expect(vm.newWeight == "72.0")
        #expect(!vm.isShowingEditSheet)
        vm.startEditing(record)
        #expect(vm.isShowingEditSheet)
    }

    // MARK: - HealthKit + Manual Merge

    @Test("allItems merges and sorts by date descending")
    func allItemsMerge() {
        let vm = BodyCompositionViewModel()
        let now = Date()
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now)!

        // Simulate HealthKit items
        vm.healthKitItems = [
            BodyCompositionListItem(
                id: "hk-1",
                date: yesterday,
                weight: 68.0,
                bodyFatPercentage: nil,
                muscleMass: nil,
                memo: "",
                source: .healthKit
            )
        ]

        let manualRecord = BodyCompositionRecord(date: now, weight: 70.0)
        let items = vm.allItems(manualRecords: [manualRecord])

        #expect(items.count == 2)
        #expect(items.first?.source == .manual) // today manual is more recent
        #expect(items.last?.source == .healthKit)
    }

    @Test("latestValues returns first item")
    func latestValues() {
        let vm = BodyCompositionViewModel()
        let record = BodyCompositionRecord(date: Date(), weight: 70.0)
        let latest = vm.latestValues(manualRecords: [record])
        #expect(latest != nil)
        #expect(latest?.weight == 70.0)
    }

    @Test("A DUNE-managed sample without a local counterpart is still visible")
    func loadHealthKitDataKeepsOrphanedSyncSamples() async {
        let date = Date(timeIntervalSince1970: 12_345)
        let managedSyncIdentifier = BodyCompositionWriteInput.syncIdentifier(
            recordID: UUID(uuidString: "11111111-2222-3333-4444-555555555555")!,
            kind: .weight
        )
        let vm = BodyCompositionViewModel(
            bodyCompositionService: BodyCompositionHistoryServiceMock(
                weights: [
                    BodyCompositionSample(value: 72.0, date: date, syncIdentifier: managedSyncIdentifier)
                ],
                bodyFats: [
                    BodyCompositionSample(value: 18.5, date: date, syncIdentifier: nil)
                ]
            )
        )

        await vm.loadHealthKitData()

        #expect(vm.healthKitItems.count == 2)
        let events = vm.historyEvents(manualRecords: [], reports: [])
        #expect(events.count == 2)
        #expect(events.contains { $0.values[.measurement(.weight)] == 72 })
        #expect(events.contains { $0.values[.measurement(.bodyFatPercentage)] == 18.5 })
    }

    @Test("119 imported reports retain all metric history and distinguish genuine same-day measurements")
    func fullReportEventsAndSourceDeduplication() async throws {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let manual = BodyCompositionRecord(date: date.addingTimeInterval(-3600), weight: 72.9)
        let bodies = (0..<119).map { index in
            BodyCompositionRecord(date: date.addingTimeInterval(-86_400 * Double(index)), weight: 72.3, bodyFatPercentage: 20.2, muscleMass: 57.7)
        }
        let reports = try bodies.map { body in
            try InBodyMeasurementRecord(bodyRecordID: body.id, measurement: InBodyMeasurement(date: body.date,
                values: [.weight: 72.3, .bodyFatPercentage: 20.2, .skeletalMuscleMass: 32.1, .leanBodyMass: 57.7, .bodyMassIndex: 23.8],
                csvValues: [.wholeBodyPhaseAngle: 5.3], regionalMuscleMass: [.leftArm: 3.2]), source: .csv)
        }
        let mirror = BodyCompositionWriteInput.syncIdentifier(recordID: reports[0].id, kind: .weight)
        let vm = BodyCompositionViewModel(bodyCompositionService: BodyCompositionHistoryServiceMock(
            weights: [.init(value: 72.3, date: date, sourceName: "Scale", sourceBundleIdentifier: "scale"),
                .init(value: 72.3, date: date.addingTimeInterval(-120), syncIdentifier: mirror, sourceName: "DUNE"),
                .init(value: 72.1, date: date.addingTimeInterval(3600), sourceName: "Other Scale", sourceBundleIdentifier: "other.scale")],
            bmis: [.init(value: 23.8, date: date, sourceName: "Scale", sourceBundleIdentifier: "scale"),
                   .init(value: 23.3, date: date.addingTimeInterval(3600), sourceName: "Other Scale", sourceBundleIdentifier: "other.scale")]))
        await vm.loadHealthKitData()
        let events = vm.historyEvents(manualRecords: bodies + [manual], reports: reports)
        #expect(events.count == 122)
        #expect(events.filter { if case .inBody = $0.source { true } else { false } }.count == 119)
        #expect(BodyCompositionViewModel.metricPoints(events: events, metric: .measurement(.bodyMassIndex)).count == 120)
        #expect(BodyCompositionViewModel.metricPoints(events: events, metric: .measurement(.weight)).count == 121)
        #expect(BodyCompositionViewModel.metricPoints(events: events, metric: .measurement(.skeletalMuscleMass)).count == 119)
        #expect(BodyCompositionViewModel.metricPoints(events: events, metric: .regionalMuscle(.leftArm)).count == 119)
        #expect(BodyCompositionViewModel.metricPoints(events: events, metric: .extra(.wholeBodyPhaseAngle)).count == 119)
        let newest = try #require(events.first { $0.reportID == reports[0].id })
        #expect(Set(newest.matchedHealthKitSources) == Set(["Scale", "DUNE"]))
        let matchedBMI = try #require(BodyCompositionViewModel.metricPoints(events: events, metric: .measurement(.bodyMassIndex)).first { $0.reportID == reports[0].id })
        #expect(matchedBMI.matchedHealthKitSources == ["Scale"])
        let separate = try #require(events.first { $0.values[.measurement(.bodyMassIndex)] == 23.3 })
        #expect(separate.source == .healthKit(name: "Other Scale", bundleIdentifier: "other.scale"))
        #expect(separate.date == date.addingTimeInterval(3600))
    }
}
