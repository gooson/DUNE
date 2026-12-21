import Foundation

/// Builds the unified body-metric snapshot at the view boundary without passing SwiftData objects to background tasks.
@MainActor
enum InBodyLocalHistorySnapshot {
    static func make(records: [BodyCompositionRecord], reports: [InBodyMeasurementRecord]) -> InBodyUnifiedBodyHistory {
        var samples: [HealthMetric.Category: [BodyCompositionSample]] = [:]
        for event in BodyCompositionViewModel.localHistoryEvents(manualRecords: records, reports: reports) {
            for metric in event.values.keys {
                guard let category = metric.category, let sample = event.sample(for: metric) else { continue }
                samples[category, default: []].append(sample)
            }
        }
        return InBodyUnifiedBodyHistory(samples: samples)
    }

    static func cards(
        healthCards: [VitalCardData],
        comparisons: [HealthMetric.Category: WellnessBodyComparison],
        history: InBodyUnifiedBodyHistory,
        remoteSamples: [HealthMetric.Category: [BodyCompositionSample]] = [:],
        now: Date = .now
    ) -> (cards: [VitalCardData], comparisons: [HealthMetric.Category: WellnessBodyComparison]) {
        var result = healthCards
        var mergedComparisons = comparisons
        for category in [HealthMetric.Category.weight, .bodyFat, .leanBodyMass, .bmi] {
            let local = history.samples[category] ?? []
            var remote = remoteSamples[category] ?? []
            guard !local.isEmpty || !remote.isEmpty else { continue }
            let healthCard = healthCards.first { $0.category == category }
            // The summary can load before the full HealthKit history. Retain real,
            // dated measurements already observed by the existing summary query.
            // Never reconstruct dated points from the card's un-timestamped sparkline.
            func include(_ sample: BodyCompositionSample) {
                if !remote.contains(where: {
                    floor($0.date.timeIntervalSince1970 / 60) == floor(sample.date.timeIntervalSince1970 / 60)
                    && abs($0.value - sample.value) < 0.001
                }) {
                    remote.append(sample)
                }
            }
            if let healthCard { include(BodyCompositionSample(value: healthCard.metric.value, date: healthCard.lastUpdated)) }
            if let comparison = comparisons[category] {
                include(BodyCompositionSample(value: comparison.previousValue, date: comparison.previousDate))
            }
            guard case .measurement(let kind)? = BodyHistoryMetric.from(category: category) else { continue }
            let merged = InBodyUnifiedBodyHistory.merge(local: local, healthKit: remote).filter {
                $0.date <= now && kind.accepts($0.value)
            }
            guard let latest = merged.first else { continue }
            let unit = category == .bodyFat ? "%" : category == .bmi ? "kg/m²" : "kg"
            let comparison = WellnessBodyComparison.select(
                current: VitalSample(value: latest.value, date: latest.date), history: merged,
                validRange: kind.validRange, now: now
            )
            mergedComparisons[category] = comparison
            let metric = HealthMetric(id: category.rawValue, name: category.displayName, value: latest.value,
                                      unit: unit, change: comparison?.change, date: latest.date, category: category,
                                      isHistorical: !Calendar.current.isDate(latest.date, inSameDayAs: now))
            result.removeAll { $0.category == category }
            result.append(VitalCardData(
                id: category.rawValue, category: category, section: .physical, title: category.displayName,
                value: latest.value.formattedWithSeparator(fractionDigits: 1), unit: unit,
                change: nil, changeIsPositive: nil, sparklineData: Array(merged.prefix(14).reversed().map(\.value)),
                metric: metric, lastUpdated: latest.date, isStale: !Calendar.current.isDate(latest.date, inSameDayAs: now),
                baselineDetail: healthCard?.baselineDetail, inversePolarity: healthCard?.inversePolarity ?? false
            ))
        }
        return (result, mergedComparisons)
    }
}
