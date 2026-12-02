import SwiftUI

struct WatchWorkoutAdjustmentView: View {
    let adjustmentID: UUID
    @Environment(WatchConnectivityManager.self) private var connectivity
    @State private var errorMessage: String?
    @State private var resolved = false

    private var adjustment: WorkoutPlanAdjustment? {
        connectivity.weeklyWorkoutPlan.adjustments.first { $0.id == adjustmentID }
    }

    var body: some View {
        List {
            if resolved {
                Label("Plan updated", systemImage: "checkmark.circle.fill")
            } else if let adjustment,
                      adjustment.isActionable(in: connectivity.weeklyWorkoutPlan) {
                Section("Original Plan") {
                    Text(adjustment.originalRoutine.title)
                    Text("\(adjustment.originalRoutine.minutes) min")
                    if let sets = adjustment.originalRoutine.setsPerExercise {
                        Text("\(sets * adjustment.originalRoutine.exerciseIDs.count) sets")
                    }
                }
                Section("Suggested Plan") {
                    Text(adjustment.proposedRoutine.title)
                    Text("\(adjustment.proposedRoutine.minutes) min")
                    if let sets = adjustment.proposedRoutine.setsPerExercise {
                        Text("\(sets * adjustment.proposedRoutine.exerciseIDs.count) sets")
                    }
                }
                Button("Use Suggestion") { resolve(accept: true) }
                    .accessibilityIdentifier("watch-adjustment-accept")
                Button("Keep Original") { resolve(accept: false) }
                    .accessibilityIdentifier("watch-adjustment-keep")
            } else {
                Text("This suggestion is no longer available.")
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Workout Adjustment")
        .accessibilityIdentifier("watch-workout-adjustment")
        .alert("Could not update plan", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }

    private func resolve(accept: Bool) {
        do {
            try connectivity.resolveWorkoutAdjustment(adjustmentID, accept: accept)
            resolved = true
        } catch {
            errorMessage = String(localized: "This suggestion is no longer available.")
        }
    }
}
