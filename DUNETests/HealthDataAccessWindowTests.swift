import Foundation
import HealthKit
import Testing
@testable import DUNE

@Suite("HealthDataAccessWindow")
struct HealthDataAccessWindowTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let boundary = Date(timeIntervalSince1970: 1_800_086_400)
    private let hrvIdentifier = HKQuantityType(.heartRateVariabilitySDNN).identifier
    private let rhrIdentifier = HKQuantityType(.restingHeartRate).identifier

    @Test("Limited access is specific to each HealthKit data type")
    func typeSpecificBoundary() {
        let window = HealthDataAccessWindow(limitedStartDates: [hrvIdentifier: boundary])

        #expect(window.limitedStartDate(for: hrvIdentifier) == boundary)
        #expect(window.limitedStartDate(for: rhrIdentifier) == nil)
    }

    @Test("A missing boundary never narrows a point-sample query")
    func absentBoundary() {
        let window = HealthDataAccessWindow()

        #expect(window.pointSampleQueryStart(for: "hrv", intendedStart: start) == start)
    }

    @Test("Point-sample queries start at the later of requested and authorized dates")
    func queryStart() {
        let window = HealthDataAccessWindow(limitedStartDates: ["hrv": boundary])
        let later = boundary.addingTimeInterval(3_600)

        #expect(window.pointSampleQueryStart(for: "hrv", intendedStart: start) == boundary)
        #expect(window.pointSampleQueryStart(for: "hrv", intendedStart: later) == later)
    }

    @Test("Any condition boundary change invalidates visible derived history")
    func changedConditionHistory() {
        let full = HealthDataAccessWindow()
        let limited = HealthDataAccessWindow(limitedStartDates: [hrvIdentifier: start])
        let narrower = HealthDataAccessWindow(limitedStartDates: [hrvIdentifier: boundary])
        let unrelated = HealthDataAccessWindow(limitedStartDates: ["steps": boundary])

        #expect(limited.changesConditionAccess(comparedTo: full, for: [hrvIdentifier, rhrIdentifier]))
        #expect(narrower.changesConditionAccess(comparedTo: limited, for: [hrvIdentifier, rhrIdentifier]))
        #expect(limited.changesConditionAccess(comparedTo: narrower, for: [hrvIdentifier, rhrIdentifier]))
        #expect(full.changesConditionAccess(comparedTo: limited, for: [hrvIdentifier, rhrIdentifier]))
        #expect(!unrelated.changesConditionAccess(comparedTo: full, for: [hrvIdentifier, rhrIdentifier]))
    }

    @Test("A limited boundary survives persistence for cold-launch comparison")
    func persistedWindow() throws {
        let saved = HealthDataAccessWindow(limitedStartDates: [hrvIdentifier: start])
        let restored = try JSONDecoder().decode(
            HealthDataAccessWindow.self,
            from: JSONEncoder().encode(saved)
        )
        let narrowed = HealthDataAccessWindow(limitedStartDates: [hrvIdentifier: boundary])

        #expect(restored == saved)
        #expect(narrowed.changesConditionAccess(comparedTo: restored, for: [hrvIdentifier]))
    }

    @Test("Unrelated HealthKit boundaries do not erase widget score history")
    func unrelatedWidgetSourceChange() {
        let previous = HealthDataAccessWindow(limitedStartDates: [hrvIdentifier: start])
        let current = HealthDataAccessWindow(limitedStartDates: [
            hrvIdentifier: start,
            HKQuantityType(.stepCount).identifier: boundary,
            HKQuantityType(.oxygenSaturation).identifier: boundary,
            HKQuantityType(.activeEnergyBurned).identifier: boundary
        ])
        #expect(HealthKitManager.affectedWidgetMetrics(previous: previous, current: current).isEmpty)
    }

    @Test("Only actual score consumers are invalidated for each changed source")
    func relevantWidgetSourceChange() {
        let cases: [(String, [WidgetSurfaceMetric])] = [
            (hrvIdentifier, [.condition, .readiness, .wellness]),
            (rhrIdentifier, [.condition, .readiness, .wellness]),
            (HKCategoryType(.sleepAnalysis).identifier, [.readiness, .wellness]),
            (HKObjectType.workoutType().identifier, [.readiness]),
            (HKQuantityType(.bodyMass).identifier, [.wellness])
        ]
        for (identifier, expected) in cases {
            let current = HealthDataAccessWindow(limitedStartDates: [identifier: boundary])
            #expect(HealthKitManager.affectedWidgetMetrics(previous: .init(), current: current) == expected)
            #expect(HealthKitManager.affectedWidgetMetrics(previous: current, current: .init()) == expected)
        }
    }

    @Test("A later unrelated or narrower change preserves all previously pending metrics")
    func mergePendingWidgetChanges() {
        #expect(HealthKitManager.mergingWidgetMetrics([.wellness], with: []) == [.wellness])
        #expect(HealthKitManager.mergingWidgetMetrics([.wellness], with: [.readiness]) == [.readiness, .wellness])
        #expect(HealthKitManager.mergingWidgetMetrics([.readiness, .wellness], with: [.wellness]) == [.readiness, .wellness])
    }

    @Test("Body mass access changes preserve condition and readiness histories")
    func preserveIndependentWidgetHistory() {
        var data = WidgetScoreData(
            conditionScore: nil, conditionStatusRaw: nil, conditionMessage: nil,
            readinessScore: nil, readinessStatusRaw: nil, readinessMessage: nil,
            wellnessScore: nil, wellnessStatusRaw: nil, wellnessMessage: nil,
            updatedAt: boundary
        )
        for metric in WidgetSurfaceMetric.allCases {
            data.updateMetric(metric, snapshot: .init(score: 70, statusRaw: nil, message: nil, date: boundary), now: boundary)
        }
        let affected = HealthKitManager.affectedWidgetMetrics(previous: .init(), current: .init(
            limitedStartDates: [HKQuantityType(.bodyMass).identifier: boundary]
        ))
        data.invalidateMetrics(affected, now: boundary)
        #expect(data.conditionScore == 70)
        #expect(data.readinessScore == 70)
        #expect(data.wellnessScore == nil)
        #expect(data.scoreHistory?.map(\.metricRaw) == ["condition", "readiness"])
    }
}
