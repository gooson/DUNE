import SwiftUI

/// Type-safe navigation routes for Watch app (correction #61).
enum WatchRoute: Hashable {
    case quickStartAll
    case workoutPreview(WorkoutSessionTemplate)
    case workoutMenu
    case workoutRoutine(WorkoutMenuRoutine, UUID?)
    case recentWorkouts
    case workoutRecord(UUID)
    case completedPlan(UUID)
    case workoutAdjustment(UUID)
    case postureSettings
    case intake
    case celebration(CelebrationSnapshot)
    case celebrationAlert(CelebrationSnapshot?)
}

// WorkoutSessionTemplate needs Hashable for navigation value
extension WorkoutSessionTemplate: Hashable {
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.name == rhs.name && lhs.entries.map(\.id) == rhs.entries.map(\.id)
            && lhs.routine == rhs.routine && lhs.planEntryID == rhs.planEntryID
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(name)
        hasher.combine(entries.map(\.id))
        hasher.combine(routine)
        hasher.combine(planEntryID)
    }
}

/// Root view: routes between CarouselHome (idle), SessionPaging (active), and Summary (ended).
struct ContentView: View {
    private struct NavigationObserverState: Equatable {
        let isActive: Bool
        let isSessionEnded: Bool
    }

    @Environment(WatchConnectivityManager.self) private var connectivity
    @State private var workoutManager = WorkoutManager.shared
    @State private var celebrationNavigation = WatchCelebrationNavigation.shared
#if DEBUG && targetEnvironment(simulator)
    @State private var celebrationNotificationScheduled = false
#endif

    /// Captured once when session ends to avoid stale Date() on every body recompute.
    @State private var sessionEndDate: Date?

    /// Explicit path so we can pop pushed views when the root switches
    /// to SessionPagingView (correction #57).
    @State private var navigationPath: [WatchRoute] = []

    private var navigationObserverState: NavigationObserverState {
        NavigationObserverState(
            isActive: workoutManager.isActive,
            isSessionEnded: workoutManager.isSessionEnded
        )
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            Group {
                if workoutManager.isSessionEnded, let endDate = sessionEndDate {
                    SessionSummaryView(
                        startDate: workoutManager.startDate ?? endDate,
                        endDate: endDate,
                        completedSetsData: workoutManager.completedSetsData,
                        averageHR: workoutManager.averageHeartRate,
                        maxHR: workoutManager.maxHeartRate,
                        activeCalories: workoutManager.activeCalories
                    )
                } else if workoutManager.isActive {
                    SessionPagingView(isCardioMode: workoutManager.isCardioMode)
                } else {
                    CarouselHomeView()
                }
            }
            .navigationDestination(for: WatchRoute.self) { route in
                switch route {
                case .quickStartAll:
                    QuickStartAllExercisesView()
                case .workoutPreview(let snapshot):
                    WorkoutPreviewView(snapshot: snapshot)
                case .workoutMenu:
                    WatchWorkoutMenuView()
                case .workoutRoutine(let routine, let planEntryID):
                    WatchRoutinePreparationView(routine: routine, planEntryID: planEntryID)
                case .recentWorkouts:
                    WatchRecentWorkoutsView()
                case .workoutRecord(let id):
                    WatchWorkoutRecordView(recordID: id)
                case .completedPlan(let id):
                    WatchCompletedPlanView(entryID: id)
                case .workoutAdjustment(let id):
                    WatchWorkoutAdjustmentView(adjustmentID: id)
                case .postureSettings:
                    PostureMonitorSettingsView()
                case .intake:
                    WatchIntakeView()
                case .celebration(let snapshot):
                    celebrationReveal(for: snapshot)
                case .celebrationAlert(let snapshot):
                    ScrollView {
                        WatchCelebrationNotificationBody(snapshot: snapshot,
                                                         fallbackTitle: String(localized: "Achievement"),
                                                         fallbackBody: String(localized: "Your progress is ready."))
                    }
                    .accessibilityIdentifier("watch.celebration.alert-preview-scroll")
                }
            }
        }
        .environment(workoutManager)
#if DEBUG && targetEnvironment(simulator)
        .overlay(alignment: .top) {
            if celebrationNotificationScheduled && navigationPath.isEmpty {
                Text(verbatim: "Scheduled").font(.caption2)
                    .accessibilityIdentifier("watch.celebration.system.scheduled")
            }
        }
#endif
        .onChange(of: navigationObserverState) { old, new in
            let startedWorkout = !old.isActive && new.isActive
            let endedWorkout = !old.isSessionEnded && new.isSessionEnded

            if endedWorkout {
                sessionEndDate = Date()
            }

            // Avoid repeated NavigationStack updates in the same frame.
            guard startedWorkout || endedWorkout else { return }
            guard !navigationPath.isEmpty else { return }
            navigationPath = []
        }
        .onChange(of: workoutManager.isSessionEnded) { _, ended in
            if !ended {
                sessionEndDate = nil
                routePendingAdjustmentIfPossible()
                routePendingCelebrationIfPossible()
            }
        }
        .onChange(of: workoutManager.isActive) { _, active in
            if !active { routePendingCelebrationIfPossible() }
        }
        .onChange(of: connectivity.workoutAdjustmentNavigationID) { _, _ in
            routePendingAdjustmentIfPossible()
        }
        .onChange(of: celebrationNavigation.pending?.id) { _, _ in
            routePendingCelebrationIfPossible()
        }
        .onChange(of: navigationPath) { _, _ in
            routePendingCelebrationIfPossible()
        }
        .task {
            await workoutManager.recoverSession()
            routePendingAdjustmentIfPossible()
            routePendingCelebrationIfPossible()
#if DEBUG && targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("--ui-watch-direct-running") ||
               ProcessInfo.processInfo.arguments.contains("--ui-watch-direct-outdoor-running"),
               !workoutManager.isActive {
                // The simulator fixture surfaces startup failure as a missing session in UI tests.
                let outdoor = ProcessInfo.processInfo.arguments.contains("--ui-watch-direct-outdoor-running")
                try? await workoutManager.startCardioSession(activityType: .running, isOutdoor: outdoor)
            }
            if let fixture = WatchCelebrationFixture.from(arguments: ProcessInfo.processInfo.arguments, prefix: "--ui-watch-celebration=") {
                celebrationNavigation.enqueue(fixture)
                routePendingCelebrationIfPossible()
            } else if let fixture = WatchCelebrationFixture.from(arguments: ProcessInfo.processInfo.arguments, prefix: "--ui-watch-celebration-from-intake=") {
                navigationPath.append(.intake)
                celebrationNavigation.enqueue(fixture)
                routePendingCelebrationIfPossible()
            } else if let fixture = WatchCelebrationFixture.from(arguments: ProcessInfo.processInfo.arguments, prefix: "--ui-watch-celebration-alert=") {
                navigationPath.append(WatchRoute.celebrationAlert(fixture))
            } else if ProcessInfo.processInfo.arguments.contains("--ui-watch-celebration-alert-fallback") {
                navigationPath.append(WatchRoute.celebrationAlert(nil))
            }
            if ProcessInfo.processInfo.arguments.contains("--ui-watch-celebration-system-notification") {
                celebrationNotificationScheduled = await WatchCelebrationFixture.scheduleSystemNotification()
            }
#endif
        }
    }

    private func routePendingAdjustmentIfPossible() {
        guard !workoutManager.isActive, !workoutManager.isSessionEnded,
              let id = connectivity.workoutAdjustmentNavigationID else { return }
        navigationPath = []
        navigationPath.append(WatchRoute.workoutAdjustment(id))
        connectivity.consumeWorkoutAdjustmentNavigation()
    }

    private func routePendingCelebrationIfPossible() {
        guard !workoutManager.isActive, !workoutManager.isSessionEnded,
              connectivity.workoutAdjustmentNavigationID == nil else { return }
        if let top = navigationPath.last {
            switch top {
            case .celebration, .celebrationAlert, .workoutAdjustment:
                return
            default:
                break
            }
        }
        guard let snapshot = celebrationNavigation.consume() else { return }
        navigationPath.append(WatchRoute.celebration(snapshot))
    }

    @ViewBuilder
    private func celebrationReveal(for snapshot: CelebrationSnapshot) -> some View {
#if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--ui-watch-celebration-accessibility") {
            WatchCelebrationRevealView(snapshot: snapshot, forceReducedMotion: true)
                .dynamicTypeSize(.accessibility3)
        } else {
            WatchCelebrationRevealView(snapshot: snapshot)
        }
#else
        WatchCelebrationRevealView(snapshot: snapshot)
#endif
    }
}
