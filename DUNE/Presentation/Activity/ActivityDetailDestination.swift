import Foundation

/// Navigation destinations for Activity tab detail views.
enum ActivityDetailDestination: Hashable {
    case muscleMap
    case personalRecords(preselectedKind: ActivityPersonalRecord.Kind? = nil)
    case consistency
    case exerciseMix
    case trainingReadiness
    case workoutLoadDetail
    case weeklyStats
    case injuryRisk
    case weeklyReport
    case rings(Date)
    case ringBadges
}
