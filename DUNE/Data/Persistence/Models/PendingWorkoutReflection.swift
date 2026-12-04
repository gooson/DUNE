import Foundation
import SwiftData

/// A phone draft tied to the stable record identifier embedded in a DUNE strength workout.
@Model
final class PendingWorkoutReflection {
    var id: UUID = UUID()
    var healthKitWorkoutID: String = ""
    var text: String = ""
    var isSubmitted: Bool = false

    init(id: UUID = UUID(), healthKitWorkoutID: String = "", text: String = "", isSubmitted: Bool = false) {
        self.id = id
        self.healthKitWorkoutID = healthKitWorkoutID
        self.text = text
        self.isSubmitted = isSubmitted
    }

    /// The receiver commits the promoted memo and removal together with the workout.
    static func promote(to record: ExerciseRecord, in context: ModelContext) throws {
        let recordID = record.id
        let descriptor = FetchDescriptor<PendingWorkoutReflection>(predicate: #Predicate { $0.id == recordID })
        let drafts = try context.fetch(descriptor)
        guard drafts.count == 1, let draft = drafts.first, draft.isSubmitted,
              record.healthKitWorkoutID == nil || record.healthKitWorkoutID == draft.healthKitWorkoutID,
              record.memo.isEmpty || record.memo == draft.text else { return }
        record.memo = draft.text
        context.delete(draft)
    }
}
