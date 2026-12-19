import Foundation

/// Builds the unified body-metric snapshot at the view boundary without passing SwiftData objects to background tasks.
@MainActor
enum InBodyLocalHistorySnapshot {
    static func make(records: [BodyCompositionRecord], reports: [InBodyMeasurementRecord]) -> InBodyUnifiedBodyHistory {
        var samples: [HealthMetric.Category: [BodyCompositionSample]] = [:]
        func append(_ category: HealthMetric.Category, _ value: Double?, _ date: Date, _ range: ClosedRange<Double>) {
            guard let value, value.isFinite, range.contains(value) else { return }
            samples[category, default: []].append(BodyCompositionSample(value: value, date: date))
        }
        for record in records {
            append(.weight, record.weight, record.date, 0.001...500)
            append(.bodyFat, record.bodyFatPercentage, record.date, 0...100)
            append(.leanBodyMass, record.muscleMass, record.date, 0.001...300)
        }
        let linkedIDs = Set(records.map(\.id))
        for report in reports {
            guard let measurement = report.measurement else { continue }
            if !linkedIDs.contains(report.bodyRecordID) {
                append(.weight, measurement.values[.weight], report.date, 0.001...500)
                append(.bodyFat, measurement.values[.bodyFatPercentage], report.date, 0...100)
                append(.leanBodyMass, measurement.values[.leanBodyMass], report.date, 0.001...300)
            }
            append(.bmi, measurement.values[.bodyMassIndex], report.date, 0.001...100)
        }
        return InBodyUnifiedBodyHistory(samples: samples)
    }

    static func cards(
        healthCards: [VitalCardData],
        comparisons: [HealthMetric.Category: WellnessBodyComparison],
        history: InBodyUnifiedBodyHistory,
        now: Date = .now
    ) -> (cards: [VitalCardData], comparisons: [HealthMetric.Category: WellnessBodyComparison]) {
        var result = healthCards
        var mergedComparisons = comparisons
        for category in [HealthMetric.Category.weight, .bodyFat, .leanBodyMass, .bmi] {
            let local = (history.samples[category] ?? []).filter { $0.date <= now }.sorted { $0.date > $1.date }
            guard let latest = local.first else { continue }
            if let healthCard = healthCards.first(where: { $0.category == category }), healthCard.lastUpdated >= latest.date {
                continue
            }
            let unit = category == .bodyFat ? "%" : category == .bmi ? "kg/m²" : "kg"
            let comparison = WellnessBodyComparison.select(
                current: VitalSample(value: latest.value, date: latest.date), history: local,
                validRange: 0...500, now: now
            )
            mergedComparisons[category] = comparison
            let metric = HealthMetric(id: category.rawValue, name: category.displayName, value: latest.value,
                                      unit: unit, change: comparison?.change, date: latest.date, category: category,
                                      isHistorical: !Calendar.current.isDate(latest.date, inSameDayAs: now))
            result.removeAll { $0.category == category }
            result.append(VitalCardData(
                id: category.rawValue, category: category, section: .physical, title: category.displayName,
                value: latest.value.formattedWithSeparator(fractionDigits: 1), unit: unit,
                change: nil, changeIsPositive: nil, sparklineData: Array(local.prefix(14).reversed().map(\.value)),
                metric: metric, lastUpdated: latest.date, isStale: !Calendar.current.isDate(latest.date, inSameDayAs: now)
            ))
        }
        return (result, mergedComparisons)
    }
}
