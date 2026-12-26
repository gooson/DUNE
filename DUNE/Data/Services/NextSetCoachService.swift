import Foundation
import FoundationModels
import SwiftData

@Generable
private struct NextSetDecision {
    @Guide(description: "Index of the best next target in the supplied list, starting at zero.")
    var option: Int
    @Guide(description: "Index of the most relevant previous workout, starting at zero. Use -1 if none.")
    var comparison: Int
}

/// The model selects a target and a comparison. The app renders the actual numbers
/// from the selected records in the user's language, including the RPE source.
struct NextSetCoachService {
    typealias Result = NextSetRequest.SetResult

    @MainActor
    static func history(for request: NextSetRequest, in context: ModelContext, before: Date) -> [Result] {
        let exerciseID = request.exerciseID
        var descriptor = FetchDescriptor<ExerciseRecord>(
            predicate: #Predicate { $0.exerciseDefinitionID == exerciseID && $0.date < before },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        descriptor.fetchLimit = 8
        guard let records = try? context.fetch(descriptor) else { return [] }
        return records.compactMap { record in
            guard let set = record.completedSets.first(where: {
                $0.setNumber == request.setNumber && $0.setType == .working
            }) else { return nil }
            let result = Result(ProgressionSetInput(
                weight: set.weight, reps: set.reps, plannedReps: set.plannedReps,
                rpe: set.rpe, rpeSourceRaw: set.rpeSourceRaw, setType: .working, isCompleted: true
            ))
            return result.isValid ? result : nil
        }
    }

    static func recommend(_ request: NextSetRequest, history: [Result]) async -> NextSetReply? {
#if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--uitesting"), arguments.contains("--ui-next-set-coach"),
           let target = request.options.last {
            return NextSetReply(id: request.id, target: target, previous: nil)
        }
#endif
        guard request.isValid, SystemLanguageModel.default.isAvailable, !Task.isCancelled else { return nil }
        let options = request.options
        let records = Array(history.filter { $0.isValid }.prefix(8))
        let comparisons = records.filter { $0.actual.kg == request.current.actual.kg }
        let session = LanguageModelSession(instructions: """
        Choose the next working set for the same exercise. Prefer keeping the plan if it was met
        comfortably. If the user missed reps, compare prior performance at the same load.
        Prefer fewer reps if the load was previously manageable, or lighter weight to preserve
        the rep goal if the load was repeatedly difficult. With confirmed RPE 9 or higher and
        missed reps, prefer reducing both when possible. Estimated RPE is uncertain. Never assume missing
        ratings. Select a supplied option and the most relevant same-load comparison by index.
        """)
        let prompt = """
        Set \(request.setNumber), target next: \(describe(request.plan)).
        Earlier today: \(request.earlier.map(describe) ?? "none").
        Just finished: \(describe(request.current)).
        Recent workouts, same set number, newest first: \(records.map(describe)).
        Same-load comparisons: \(comparisons.enumerated().map { "\($0.offset): \(describe($0.element))" }).
        Allowed next targets: \(options.enumerated().map { "\($0.offset): \(describe($0.element))" }).
        """
        do {
            let decision = try await session.respond(to: prompt, generating: NextSetDecision.self).content
            guard !Task.isCancelled, options.indices.contains(decision.option),
                  decision.comparison == -1 || comparisons.indices.contains(decision.comparison) else { return nil }
            let previous = decision.comparison == -1 ? comparisons.first : comparisons[decision.comparison]
            return NextSetReply(id: request.id, target: options[decision.option], previous: previous)
        } catch {
            return nil
        }
    }

    private static func describe(_ target: NextSetRequest.Target) -> String {
        "\(target.kg) kg x \(target.reps)"
    }

    private static func describe(_ result: Result) -> String {
        let effort = result.rpe.map { "\($0) \(result.estimated ? "estimated" : "confirmed")" } ?? "unknown"
        return "\(describe(result.actual)), goal \(result.plannedReps.map(String.init) ?? "unknown"), RPE \(effort)"
    }
}
