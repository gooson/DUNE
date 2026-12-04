import Foundation

/// Shared limits for reusable exercise notes and session reflections.
enum WorkoutNotePolicy {
    static let maximumLength = 500

    static func normalized(_ text: String) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maximumLength))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
