import SwiftUI

/// Instructions for system pairing and a fresh lookup of confirmed HealthKit workouts.
struct GymKitGuideView: View {
    static func confirmedWorkouts(
        from workouts: [WorkoutSummary], start: Date, end: Date
    ) -> [WorkoutSummary] {
        workouts.filter { $0.isGymKitWorkout == true && $0.date >= start && $0.date < end }
            .sorted { $0.date > $1.date }
    }

    private enum LookupState {
        case pending
        case checking
        case ready([WorkoutSummary])
        case failed
    }

    private let workoutService: any WorkoutQuerying
    @State private var lookupState: LookupState = .pending

    init(workoutService: any WorkoutQuerying = WorkoutQueryService(manager: .shared)) {
        self.workoutService = workoutService
    }

    var body: some View {
        List {
            Section("iPhone (iOS 27 or later)") {
                Text("In Fitness, go to Summary → Profile → GymKit and turn on Detect Gym Equipment.")
                    .accessibilityIdentifier("workout-gymkit-iphone-steps")
                Text("Hold iPhone near the equipment reader, tap Continue, and choose a workout.")
                Text("Press Start on the machine. To finish on iPhone, swipe up in Fitness and tap End Workout.")
                    .accessibilityIdentifier("workout-gymkit-iphone-finish")
            }

            Section("Apple Watch") {
                Text("In Settings, open Workout and turn on Detect Gym Equipment.")
                    .accessibilityIdentifier("workout-gymkit-watch-steps")
                Text("Hold Apple Watch near the equipment reader until you feel a tap and hear a tone.")
                Text("Use Start and Stop on the machine to begin and end the workout.")
                    .accessibilityIdentifier("workout-gymkit-watch-finish")
            }

            Section("GymKit Workouts") {
                Text("After the workout syncs to Apple Health, check again here.")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("workout-gymkit-record-note")

                Button {
                    Task { await recheck() }
                } label: {
                    Label("Check Again", systemImage: "arrow.clockwise")
                }
                .disabled(isChecking)
                .accessibilityIdentifier("workout-gymkit-recheck")

                switch lookupState {
                case .pending:
                    Text("Check for a finished GymKit workout.")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("workout-gymkit-pending")
                case .checking:
                    ProgressView("Checking Apple Health…")
                        .accessibilityIdentifier("workout-gymkit-checking")
                case .ready(let workouts):
                    if workouts.isEmpty {
                        Text("No confirmed GymKit workout found yet.")
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("workout-gymkit-empty")
                    } else {
                        ForEach(workouts, id: \.id) { workout in
                            NavigationLink {
                                HealthKitWorkoutDetailView(workout: workout)
                            } label: {
                                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                                    Text(workout.localizedTitle)
                                    Text(workout.date, format: .dateTime.month().day().hour().minute())
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .frame(minHeight: 44, alignment: .leading)
                            }
                            .accessibilityIdentifier("workout-gymkit-record-\(workout.id)")
                        }
                    }
                case .failed:
                    Text("Could not check Apple Health. Try again.")
                        .foregroundStyle(DS.Color.negative)
                        .accessibilityIdentifier("workout-gymkit-error")
                }
            }
        }
        .navigationTitle("GymKit")
        .accessibilityIdentifier("workout-gymkit-guide")
    }

    private var isChecking: Bool {
        if case .checking = lookupState { return true }
        return false
    }

    @MainActor
    private func recheck() async {
        guard !isChecking else { return }
        lookupState = .checking
        do {
            let end = Date.now.addingTimeInterval(1)
            let start = Calendar.current.date(byAdding: .day, value: -7, to: end) ?? end
            let workouts = try await queryWorkouts(start: start, end: end)
            lookupState = .ready(Self.confirmedWorkouts(from: workouts, start: start, end: end))
        } catch {
            lookupState = .failed
        }
    }

    private func queryWorkouts(start: Date, end: Date) async throws -> [WorkoutSummary] {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "--gymkit-recheck-fixture"),
           arguments.indices.contains(index + 1),
           let workoutID = UUID(uuidString: arguments[index + 1]) {
            return [.init(id: workoutID.uuidString, type: "Stair Climber",
                          activityType: .stairClimbing, duration: 1_200, calories: 190, distance: nil,
                          date: end.addingTimeInterval(-1_800), isGymKitWorkout: true)]
        }
        #endif
        return try await workoutService.fetchWorkouts(start: start, end: end)
    }
}
