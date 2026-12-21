import Foundation

extension WorkoutActivityType {
    var workoutSymbol: WorkoutSymbol {
        WorkoutSymbolCatalog.activity(self)
    }

    /// Preserve a valid system-symbol identifier for transport and system APIs.
    /// In-app workout views use workoutSymbol so custom sport artwork is rendered.
    var iconName: String {
        if case .system(let name) = workoutSymbol.resolved() {
            return name
        }
        switch self {
        case .swimBikeRun: return "figure.mixed.cardio"
        case .underwaterDiving: return "water.waves"
        default: return "figure.stand"
        }
    }
}
