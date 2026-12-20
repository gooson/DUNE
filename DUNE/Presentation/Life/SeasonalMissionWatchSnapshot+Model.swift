import Foundation
import UIKit

extension WatchSeasonalMissionSnapshot {
    @MainActor
    static func make(from model: SeasonalMissionModel) -> Self {
        let now = model.referenceDate
        let year = Calendar(identifier: .gregorian).component(.year, from: now)
        let occurrences = [year - 1, year, year + 1].flatMap { model.occurrences(year: $0) }
            .filter { occurrence in
                occurrence.definition.regionCode.map { model.interestRegions.contains($0) } ?? true
            }
        let recentlyEarned = occurrences.filter {
            guard let award = model.awards[$0.id] else { return false }
            return now.timeIntervalSince(award.earnedAt) >= 0 && now.timeIntervalSince(award.earnedAt) < 86_400
        }.max { (model.awards[$0.id]?.earnedAt ?? .distantPast) < (model.awards[$1.id]?.earnedAt ?? .distantPast) }
        let active = occurrences.first {
            let status = model.status(for: $0)
            return status == .active || status == .checking
        }
        let upcoming = occurrences.filter {
            $0.start >= now && $0.start.timeIntervalSince(now) <= 7 * 86_400
        }.min { $0.start < $1.start }
        guard let occurrence = recentlyEarned ?? active ?? upcoming else {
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
        let workoutMetrics: Set<SeasonalMissionMetric> = [.workoutMinutes, .workoutMeters, .workoutDays]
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
            artworkData: occurrence.year == 2027 ? thumbnail(named: occurrence.definition.assetName) : nil
        )
        return Self(generatedAt: now, event: event)
    }

    @MainActor
    private static func thumbnail(named assetName: String) -> Data? {
        guard let image = UIImage(named: assetName) else { return nil }
        let size = CGSize(width: 128, height: 128)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let data = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }.pngData()
        return data.flatMap { $0.count <= 48_000 ? $0 : nil }
    }
}
