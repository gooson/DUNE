import Foundation
import SwiftData

/// Reusable exercise guidance, separate from the reflection on an individual workout.
/// This additive entity preserves deployed exercise schema checksums.
@Model
final class ExerciseNoteRecord {
    // Default values keep this entity compatible with CloudKit-backed configurations.
    var id: UUID = UUID()
    var exerciseDefinitionID: String = ""
    var text: String = ""
    var updatedAt: Date = Date()

    init(exerciseDefinitionID: String, text: String = "") {
        self.exerciseDefinitionID = exerciseDefinitionID
        self.text = WorkoutNotePolicy.normalized(text)
    }

    enum ValidationError: Error {
        case emptyExerciseID
    }

    /// Newest-first; a stable identity breaks ties without relying on fetch order.
    @MainActor
    static func latest(for exerciseID: String, in context: ModelContext) throws -> ExerciseNoteRecord? {
        guard !exerciseID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ValidationError.emptyExerciseID
        }
        let predicate = #Predicate<ExerciseNoteRecord> { $0.exerciseDefinitionID == exerciseID }
        return try context.fetch(FetchDescriptor(predicate: predicate)).max {
            if $0.updatedAt != $1.updatedAt { return $0.updatedAt < $1.updatedAt }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    /// Stages changes only; the caller owns the save/rollback transaction.
    /// Call only when the normalized editor draft differs from its loaded baseline.
    /// Rewriting an unchanged stale draft could overwrite a newer edit from another view.
    @MainActor
    static func set(_ text: String, for exerciseID: String, in context: ModelContext) throws {
        let normalized = WorkoutNotePolicy.normalized(text)
        if let record = try latest(for: exerciseID, in: context) {
            guard record.text != normalized else { return }
            // Preserve an empty newest row so older duplicate notes cannot reappear.
            record.text = normalized
            record.updatedAt = max(Date(), record.updatedAt)
        } else if !normalized.isEmpty {
            context.insert(ExerciseNoteRecord(exerciseDefinitionID: exerciseID, text: normalized))
        }
    }
}
