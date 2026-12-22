import SwiftUI

extension EnvironmentValues {
    @Entry var requestWorkoutHealthAccess: WorkoutHealthAccessAction? = nil
}

struct WorkoutHealthAccessAction: Equatable {
    let runtimeID: UUID
    let scenePhase: ScenePhase
    let request: @MainActor () async -> WorkoutHealthAccessResult

    // The app supplies the same action while its runtime and captured scene phase are current.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.runtimeID == rhs.runtimeID && lhs.scenePhase == rhs.scenePhase
    }

    @MainActor
    func callAsFunction() async -> WorkoutHealthAccessResult {
        await request()
    }
}

enum WorkoutHealthAccessResult {
    case completed(canSaveWorkouts: Bool)
    case failed
}

enum WorkoutHealthAccessPreference {
    static let skippedOfferKey = "hasSkippedWorkoutHealthAccessOffer"
}

struct WorkoutHealthAccessGate<Content: View>: View {
    let workoutName: String
    var onCancel: (() -> Void)? = nil
    @ViewBuilder let content: () -> Content

    @Environment(\.requestWorkoutHealthAccess) private var requestAccess
    @AppStorage(WorkoutHealthAccessPreference.skippedOfferKey) private var skippedOffer = false
    @State private var didStart = false
    @State private var isRequesting = false
    @State private var canSaveWorkouts: Bool?
    @State private var requestFailed = false

    var body: some View {
        if didStart || (!isRequesting && canSaveWorkouts == nil && (skippedOffer || requestAccess == nil)) {
            content()
        } else {
            preparation
        }
    }

    private var preparation: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                Text(workoutName)
                    .font(.title2.bold())
                if let canSaveWorkouts {
                    if !canSaveWorkouts {
                        Text("Workout saving to Apple Health is off. You can still record in DUNE.")
                            .foregroundStyle(.secondary)
                    }
                    Button("Start Workout") { didStart = true }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("workout-health-start")
                } else if let requestAccess {
                    StandardCard {
                        VStack(alignment: .leading, spacing: DS.Spacing.md) {
                            Label("Workout Sync", systemImage: "heart.text.clipboard")
                                .font(.headline)
                            Text("Save workouts to Apple Health and use health records for readiness and wellness.")
                                .foregroundStyle(.secondary)
                            Text("You can choose which activity, sleep, body, and vital records DUNE can access.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            if requestFailed {
                                Text("Could not connect to Apple Health. Try again.")
                                    .foregroundStyle(.secondary)
                            }
                            Button("Connect Apple Health") {
                                isRequesting = true
                                Task {
                                    switch await requestAccess() {
                                    case .completed(let allowed):
                                        canSaveWorkouts = allowed
                                        requestFailed = false
                                    case .failed:
                                        requestFailed = true
                                    }
                                    isRequesting = false
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .accessibilityIdentifier("workout-health-connect")
                            Button("Start Without Connecting") {
                                skippedOffer = true
                                didStart = true
                            }
                            .accessibilityIdentifier("workout-health-skip")
                        }
                        .disabled(isRequesting)
                        .opacity(isRequesting ? 0.6 : 1)
                    }
                }
                if isRequesting {
                    ProgressView()
                }
            }
            .frame(maxWidth: 480, alignment: .leading)
            .padding(DS.Spacing.lg)
            .frame(maxWidth: .infinity)
        }
        .background { DetailWaveBackground() }
        .navigationTitle("Workout Preparation")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let onCancel {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                        .disabled(isRequesting)
                        .accessibilityIdentifier("workout-health-cancel")
                }
            }
        }
        .accessibilityIdentifier("workout-health-preparation")
    }
}

struct AppleHealthConnectionButton: View {
    let request: WorkoutHealthAccessAction

    @State private var isRequesting = false
    @State private var requestFailed = false

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Button("Connect Apple Health") {
                isRequesting = true
                Task {
                    if case .failed = await request() {
                        requestFailed = true
                    } else {
                        requestFailed = false
                    }
                    isRequesting = false
                }
            }
            .buttonStyle(.bordered)
            .disabled(isRequesting)
            .accessibilityIdentifier("health-data-connect")

            if isRequesting {
                ProgressView()
            } else if requestFailed {
                Text("Could not connect to Apple Health. Try again.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
