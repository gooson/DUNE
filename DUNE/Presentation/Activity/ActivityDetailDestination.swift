import Foundation

/// Navigation destinations for Activity tab detail views.
enum ActivityDetailDestination: Hashable {
    case muscleMap
    case personalRecords(preselectedKind: ActivityPersonalRecord.Kind? = nil)
    case competition
    case competitionScore(event: CompetitionEvent)
    case competitionRanking(event: CompetitionEvent, scope: CompetitionScope, previous: Bool)
    case competitionSettings
    case competitionRankDetail(entry: CompetitionRank, event: CompetitionEvent, scope: CompetitionScope, week: CompetitionWeek)
    case consistency
    case exerciseMix
    case trainingReadiness
    case workoutLoadDetail
    case weeklyStats
    case injuryRisk
    case weeklyReport
}
