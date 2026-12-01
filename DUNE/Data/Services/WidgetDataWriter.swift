import Foundation
import WidgetKit

/// Writes score data to an App Group file for the widget extension to read.
/// Each ViewModel updates its own score fields, preserving the others.
/// All callers are @MainActor, so read-modify-write is serialized.
@MainActor
enum WidgetDataWriter {
    static let themeDefaultsKey = "com.raftel.dailve.app_theme"
    private static let pendingInvalidationKey = "com.raftel.dailve.widget_pending_health_invalidation"
    // Debounce reloadAllTimelines to coalesce rapid writes from multiple VMs.
    private static var reloadWorkItem: DispatchWorkItem?

    private static func loadExisting() -> WidgetScoreData? {
        WidgetScoreData.loadSharedData()
    }

    private static func save(_ data: WidgetScoreData) -> Bool {
        do {
            try WidgetScoreData.saveSharedData(data)
            scheduleReload()
            return true
        } catch {
            AppLogger.data.error("[WidgetDataWriter] Failed to encode widget data: \(error)")
            return false
        }
    }

    private static func scheduleReload() {
        reloadWorkItem?.cancel()
        let item = DispatchWorkItem { WidgetCenter.shared.reloadAllTimelines() }
        reloadWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: item)
    }

    static func writeTheme(_ theme: AppTheme) {
        guard let defaults = WidgetScoreData.sharedDefaults() else { return }
        guard defaults.string(forKey: themeDefaultsKey) != theme.rawValue else { return }
        defaults.set(theme.rawValue, forKey: themeDefaultsKey)
        scheduleReload()
    }

    @discardableResult
    private static func update(_ mutation: (inout WidgetScoreData) -> Void) -> Bool {
        var data = loadOrEmpty()
        // No score mutation can pass an outstanding failed privacy write.
        guard flushPendingInvalidation(into: &data) else { return false }
        mutation(&data)
        data.updatedAt = Date()
        return save(data)
    }

    private static func loadOrEmpty() -> WidgetScoreData {
        loadExisting() ?? WidgetScoreData(
            conditionScore: nil, conditionStatusRaw: nil, conditionMessage: nil,
            readinessScore: nil, readinessStatusRaw: nil, readinessMessage: nil,
            wellnessScore: nil, wellnessStatusRaw: nil, wellnessMessage: nil,
            updatedAt: Date()
        )
    }

    static func writeConditionScore(_ score: ConditionScore?, sourceReadStartedAt: Date) {
        update { data in
            data.updateMetric(.condition, snapshot: conditionSnapshot(score), now: Date(), sourceReadStartedAt: sourceReadStartedAt)
        }
    }

    static func writeReadinessScore(_ score: TrainingReadiness?, sourceReadStartedAt: Date) {
        update { data in
            data.updateMetric(.readiness, snapshot: readinessSnapshot(score), now: Date(), sourceReadStartedAt: sourceReadStartedAt)
        }
    }

    static func writeWellnessScore(_ score: WellnessScore?, sourceReadStartedAt: Date) {
        update { data in
            data.updateMetric(.wellness, snapshot: wellnessSnapshot(score), now: Date(), sourceReadStartedAt: sourceReadStartedAt)
        }
    }

    /// Preserve independently unaffected scores when one HealthKit source changes.
    @discardableResult
    static func invalidateHealthScores(_ metrics: [WidgetSurfaceMetric] = WidgetSurfaceMetric.allCases) -> Bool {
        var pending = pendingInvalidationDates()
        let now = Date()
        for metric in metrics { pending[metric.rawValue] = now }
        UserDefaults.standard.set(pending, forKey: pendingInvalidationKey)
        return retryPendingHealthInvalidation()
    }

    @discardableResult
    static func retryPendingHealthInvalidation() -> Bool {
        var data = loadOrEmpty()
        return flushPendingInvalidation(into: &data)
    }

    private static func flushPendingInvalidation(into data: inout WidgetScoreData) -> Bool {
        let pending = pendingInvalidationDates()
        guard !pending.isEmpty else { return true }
        for (rawValue, invalidatedAt) in pending {
            guard let metric = WidgetSurfaceMetric(rawValue: rawValue) else { continue }
            data.invalidateMetrics([metric], now: invalidatedAt)
        }
        guard save(data) else { return false }
        UserDefaults.standard.removeObject(forKey: pendingInvalidationKey)
        return true
    }

    private static func pendingInvalidationDates() -> [String: Date] {
        let saved = UserDefaults.standard.object(forKey: pendingInvalidationKey)
        if let dates = saved as? [String: Date] { return dates }
        // Preserve an outstanding clear written by the previous all-metric representation.
        if let date = saved as? Date {
            return Dictionary(uniqueKeysWithValues: WidgetSurfaceMetric.allCases.map { ($0.rawValue, date) })
        }
        return [:]
    }

    static func conditionSnapshot(_ score: ConditionScore?) -> WidgetMetricSnapshot {
        WidgetMetricSnapshot(
            score: score?.score,
            statusRaw: score?.status.rawValue,
            message: score?.narrativeMessage,
            date: score?.detail?.evaluationDate ?? score?.date
        )
    }

    static func readinessSnapshot(_ score: TrainingReadiness?) -> WidgetMetricSnapshot {
        WidgetMetricSnapshot(
            score: score?.score,
            statusRaw: score?.status.rawValue,
            message: score?.narrativeMessage,
            date: score?.evaluationDate
        )
    }

    static func wellnessSnapshot(_ score: WellnessScore?) -> WidgetMetricSnapshot {
        WidgetMetricSnapshot(
            score: score?.score,
            statusRaw: score?.status.rawValue,
            message: score?.narrativeMessage,
            date: score?.evaluationDate
        )
    }
}
