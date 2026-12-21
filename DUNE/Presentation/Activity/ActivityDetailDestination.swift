import Foundation

/// Navigation destinations for Activity tab detail views.
enum ActivityDetailDestination: Hashable {
    case muscleMap
    case personalRecords(preselectedKind: ActivityPersonalRecord.Kind? = nil)
    case competition
    case competitionScore(event: CompetitionEvent)
    case competitionRanking(event: CompetitionEvent, scope: CompetitionScope, previous: Bool)
    case competitionSettings
    case competitionRankDetail(CompetitionRankRoute)
    case consistency
    case exerciseMix
    case trainingReadiness
    case workoutLoadDetail
    case weeklyStats
    case injuryRisk
    case weeklyReport
}

/// A window's navigation path must never retain a player's nickname or score.
/// Row identifiers are local to a ranking and can recur after a different account signs in.
struct CompetitionRankRoute: Hashable {
    let generation: UUID
    let entryID: String
    let event: CompetitionEvent
    let scope: CompetitionScope
    let previous: Bool
    let week: CompetitionWeek

    @MainActor
    func resolve(in model: CompetitionModel) -> CompetitionRank? {
        guard generation == model.generation, model.connection == .connected,
              !model.publicationAvailable || model.enabledEvents.contains(event),
              let ranking = model.ranking(event: event, scope: scope, previous: previous),
              ranking.week == week else { return nil }
        if let mine = ranking.localEntry, mine.id == entryID { return mine }
        return ranking.entries.first { $0.id == entryID }
    }
}
