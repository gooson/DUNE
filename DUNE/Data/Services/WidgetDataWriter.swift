import Foundation
import WidgetKit

/// Writes score data to an App Group file for the widget extension to read.
/// Each ViewModel updates its own score fields, preserving the others.
/// All callers are @MainActor, so read-modify-write is serialized.
@MainActor
enum WidgetDataWriter {
    static let themeDefaultsKey = "com.raftel.dailve.app_theme"
    // Debounce reloadAllTimelines to coalesce rapid writes from multiple VMs.
    private static var reloadWorkItem: DispatchWorkItem?

    private static func loadExisting() -> WidgetScoreData? {
        WidgetScoreData.loadSharedData()
    }

    private static func save(_ data: WidgetScoreData) {
        do {
            try WidgetScoreData.saveSharedData(data)
            scheduleReload()
        } catch {
            AppLogger.data.error("[WidgetDataWriter] Failed to encode widget data: \(error)")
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

    private static func update(_ mutation: (inout WidgetScoreData) -> Void) {
        var data = loadExisting() ?? WidgetScoreData(
            conditionScore: nil, conditionStatusRaw: nil, conditionMessage: nil,
            readinessScore: nil, readinessStatusRaw: nil, readinessMessage: nil,
            wellnessScore: nil, wellnessStatusRaw: nil, wellnessMessage: nil,
            updatedAt: Date()
        )
        mutation(&data)
        data.updatedAt = Date()
        save(data)
    }

    static func writeConditionScore(_ score: ConditionScore?) {
        update { data in
            data.updateMetric(.condition, snapshot: conditionSnapshot(score), now: Date())
        }
    }

    static func writeReadinessScore(_ score: TrainingReadiness?) {
        update { data in
            data.updateMetric(.readiness, snapshot: readinessSnapshot(score), now: Date())
        }
    }

    static func writeWellnessScore(_ score: WellnessScore?) {
        update { data in
            data.updateMetric(.wellness, snapshot: wellnessSnapshot(score), now: Date())
        }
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
