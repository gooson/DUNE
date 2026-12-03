import SwiftUI

/// Targets guide the user; only manual level changes become recorded machine levels.
struct WatchStairIntervalPage: View {
    @Environment(WorkoutManager.self) private var workoutManager
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    var body: some View {
        TimelineView(.periodic(from: .now, by: isLuminanceReduced ? 10 : 1)) { context in
            ScrollView {
                if let program = workoutManager.activeStairProgram {
                    if let phase = program.phase(at: workoutManager.activeElapsedTime(at: context.date)) {
                        VStack(spacing: DS.Spacing.xs) {
                            Text(phase.title)
                                .font(.headline)
                            Text(Duration.seconds(phase.remainingSeconds).formatted(.time(pattern: .minuteSecond)))
                                .font(.system(size: 36, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .accessibilityIdentifier("watch-stair-remaining")
                            Text("Target level \(phase.targetLevel)")
                                .foregroundStyle(.secondary)
                            Text("Current level \(workoutManager.currentMachineLevel ?? 0)")
                                .accessibilityIdentifier("watch-stair-current-level")
                            HStack {
                                Button { workoutManager.adjustMachineLevel(by: -1) } label: {
                                    Image(systemName: "minus")
                                }
                                Button { workoutManager.adjustMachineLevel(by: 1) } label: {
                                    Image(systemName: "plus")
                                }
                            }
                            .buttonStyle(.bordered)
                            Text("Heart rate \(Int(workoutManager.heartRate)) bpm")
                                .foregroundStyle(.secondary)
                            if workoutManager.isPaused {
                                Text("Paused").foregroundStyle(.orange)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        VStack(spacing: DS.Spacing.sm) {
                            Label("Intervals complete", systemImage: "checkmark.circle.fill")
                            Text("End the workout from Controls to save it.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .accessibilityIdentifier("watch-stair-interval-page")
    }
}
