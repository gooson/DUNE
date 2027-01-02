import Foundation

enum QuickStartSupport {
    static func resolveExerciseDefinition(
        by id: String,
        library: ExerciseLibraryQuerying,
        customDefinitions: [ExerciseDefinition]
    ) -> ExerciseDefinition? {
        library.representativeExercise(byID: id)
            ?? customDefinitions.first { $0.id == id }
    }

    static func uniqueByID(_ exercises: [ExerciseDefinition]) -> [ExerciseDefinition] {
        var seen = Set<String>()
        return exercises.filter { seen.insert($0.id).inserted }
    }

    static func uniqueByCanonical(_ exercises: [ExerciseDefinition]) -> [ExerciseDefinition] {
        var seen = Set<String>()
        return exercises.filter { exercise in
            let key = canonicalKey(for: exercise)
            return seen.insert(key).inserted
        }
    }

    static func canonicalKey(for exercise: ExerciseDefinition) -> String {
        QuickStartCanonicalService.canonicalKey(
            exerciseID: exercise.id,
            exerciseName: exercise.localizedName
        ) ?? exercise.id
    }

    static func sortQuickStartExercises(
        _ exercises: [ExerciseDefinition],
        priorityIDs: [String]
    ) -> [ExerciseDefinition] {
        let priority = Dictionary(
            uniqueKeysWithValues: dedupedIDs(priorityIDs).enumerated().map { ($1, $0) }
        )

        return exercises.sorted { lhs, rhs in
            let lhsPriority = priority[lhs.id]
            let rhsPriority = priority[rhs.id]

            switch (lhsPriority, rhsPriority) {
            case let (.some(l), .some(r)):
                if l != r { return l < r }
            case (.some, .none):
                return true
            case (.none, .some):
                return false
            case (.none, .none):
                break
            }

            return lhs.localizedName.localizedCaseInsensitiveCompare(rhs.localizedName) == .orderedAscending
        }
    }

    static func mergedSearchResults(
        for query: String,
        library: ExerciseLibraryQuerying
    ) -> [ExerciseDefinition] {
        library.search(query: query)
    }

    static func matchesSearchQuery(_ query: String, in exercise: ExerciseDefinition) -> Bool {
        ExerciseSearchIndex(exercise).matches(.init(query))
    }

    private static func dedupedIDs(_ ids: [String]) -> [String] {
        var seen = Set<String>()
        return ids.filter { seen.insert($0).inserted }
    }
}
