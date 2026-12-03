import Foundation

struct WorkoutPlanAdjustment: Codable, Equatable, Identifiable, Sendable {
    enum Resolution: String, Codable, Sendable { case pending, accepted, kept, superseded }
    let id: UUID
    let entryID: UUID
    let baseRevision: UUID
    let originalRoutine: WorkoutMenuRoutine
    let proposedRoutine: WorkoutMenuRoutine
    let evaluatedAt: Date
    let expiresAt: Date
    var resolution: Resolution = .pending
    var updatedAt: Date

    func isActionable(in plan: WeeklyWorkoutPlan, now: Date = .now) -> Bool {
        resolution == .pending && evaluatedAt <= now && now < expiresAt
            && plan.entries.contains { $0.id == entryID && $0.revision == baseRevision && !$0.isDeleted && !$0.isCompleted && !$0.isRestDay }
    }
}

/// Paired-device preview of the measured recommendation, not a health-data export.
struct WorkoutPlanRecommendation: Codable, Equatable, Sendable {
    let proposedRoutine: WorkoutMenuRoutine?
    let evaluatedAt: Date
}
