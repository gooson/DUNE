import Foundation
import UIKit
import SwiftUI

extension WatchSeasonalMissionSnapshot {
    @MainActor
    static func make(from model: SeasonalMissionModel) -> Self {
        let now = model.referenceDate
        let year = model.currentEditionYear
        let occurrences = [year - 1, year, year + 1].flatMap { model.occurrences(year: $0) }
            .filter { occurrence in
                occurrence.definition.regionCode.map { model.interestRegions.contains($0) } ?? true
            }
        let recentlyEarned = occurrences.filter {
            guard let award = model.awards[$0.id] else { return false }
            return now.timeIntervalSince(award.earnedAt) >= 0 && now.timeIntervalSince(award.earnedAt) < 86_400
        }.max { (model.awards[$0.id]?.earnedAt ?? .distantPast) < (model.awards[$1.id]?.earnedAt ?? .distantPast) }
        let workoutMetrics: Set<SeasonalMissionMetric> = [.workoutMinutes, .workoutMeters, .workoutDays]
        let current = occurrences.filter {
            $0.start <= now && now < $0.end && model.awards[$0.id] == nil
        }.sorted { $0.end == $1.end ? $0.id < $1.id : $0.end < $1.end }
        let actionable = current.first { occurrence in
            let goal = model.progressByID[occurrence.id]?.goal ?? occurrence.definition.goals.first
            return goal.map { workoutMetrics.contains($0.metric) } == true
        }
        let grace = occurrences.first { model.status(for: $0) == .checking }
        let upcoming = occurrences.filter {
            $0.start >= now && $0.start.timeIntervalSince(now) <= 7 * 86_400
        }.min { $0.start < $1.start }
        guard let occurrence = actionable ?? recentlyEarned ?? current.first ?? grace ?? upcoming else {
            return Self(generatedAt: now, event: nil)
        }
        let status = model.status(for: occurrence)
        let displayStatus: Status
        switch status {
        case .upcoming: displayStatus = .upcoming
        case .active: displayStatus = .active
        case .checking: displayStatus = .checking
        case .earned: displayStatus = .earned
        case .ended: displayStatus = .ended
        }
        let progress = model.progressByID[occurrence.id]
        let award = model.awards[occurrence.id]
        let goal = progress?.goal ?? occurrence.definition.goals.first
        let canStart = (displayStatus == .active || displayStatus == .checking)
            && now >= occurrence.start && now < occurrence.end
            && goal.map { workoutMetrics.contains($0.metric) } == true
        let activity = goal?.activityTypes.count == 1 ? goal?.activityTypes.first?.rawValue : nil
        let event = Event(
            id: occurrence.id,
            title: occurrence.definition.title.localized,
            requirement: occurrence.definition.missionText.localized,
            start: occurrence.start,
            end: occurrence.end,
            status: displayStatus,
            currentValue: award?.value ?? progress?.value,
            targetValue: award?.target ?? goal?.target,
            unit: award?.metric.unitLabel ?? goal?.metric.unitLabel,
            suggestedActivityRawValue: activity,
            canStartWorkout: canStart,
            artworkData: thumbnail(for: occurrence, artworkVersion: award?.artworkVersion)
        )
        return Self(generatedAt: now, event: event)
    }

    /// Keep only the latest rendered edition; snapshot refreshes normally reuse it.
    @MainActor private static var cachedThumbnail: (key: String, data: Data)?

    @MainActor
    private static func thumbnail(for occurrence: SeasonalMissionOccurrence, artworkVersion: Int?) -> Data? {
        let version = artworkVersion ?? occurrence.artwork.version
        let key = "\(occurrence.definition.assetName):\(occurrence.id):\(version)"
        if let cachedThumbnail, cachedThumbnail.key == key { return cachedThumbnail.data }
        // Use the exact phone artwork, including the persisted annual recipe.
        // Smaller fallbacks keep the Watch context below its 48 KB image limit.
        for side in [128.0, 96.0, 64.0] {
            let artwork = SeasonalMissionArtworkView(occurrence: occurrence, artworkVersion: version)
                .frame(width: side, height: side)
                .environment(\.colorScheme, .dark)
            let renderer = ImageRenderer(content: artwork)
            renderer.scale = 1
            renderer.isOpaque = false
            if let data = renderer.uiImage?.pngData(), data.count <= 48_000 {
                cachedThumbnail = (key, data)
                return data
            }
        }
        return nil
    }
}
