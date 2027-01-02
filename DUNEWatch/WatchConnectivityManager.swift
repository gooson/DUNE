import Foundation
import HealthKit
import SwiftData
@preconcurrency import WatchConnectivity
import Observation
import UserNotifications
import OSLog

/// Sync status for exercise library data from iPhone.
enum SyncStatus: Equatable {
    case syncing
    case synced(Date)
    case failed(String)
    case notConnected
}

/// Pure helpers for watch exercise-library sync state/request policy.
enum WatchLibrarySyncRequestPolicy {
    enum RequestKind {
        case exerciseLibrary
        case workoutTemplates
    }

    static let minimumInterval: TimeInterval = 8

    static func statusWhenLibraryMissing(isReachable: Bool) -> SyncStatus {
        isReachable ? .syncing : .notConnected
    }

    static func shouldUseInteractiveMessage(for requestKind: RequestKind) -> Bool {
        switch requestKind {
        case .exerciseLibrary:
            true
        case .workoutTemplates:
            false
        }
    }

    static func shouldRequest(
        lastRequestAt: Date?,
        now: Date,
        force: Bool,
        minimumInterval: TimeInterval = minimumInterval
    ) -> Bool {
        if force { return true }
        guard let lastRequestAt else { return true }
        return now.timeIntervalSince(lastRequestAt) >= minimumInterval
    }
}

/// Pure helpers for delete-workout command deduplication to avoid accidental repeated deletes.
enum WatchDeleteRequestPolicy {
    static let dedupeWindow: TimeInterval = 30

    static func shouldProcess(
        workoutUUID: UUID,
        at now: Date,
        processedAtByWorkoutID: inout [UUID: Date],
        dedupeWindow: TimeInterval = dedupeWindow
    ) -> Bool {
        processedAtByWorkoutID = processedAtByWorkoutID.filter {
            now.timeIntervalSince($0.value) <= dedupeWindow
        }

        if let processedAt = processedAtByWorkoutID[workoutUUID],
           now.timeIntervalSince(processedAt) < dedupeWindow {
            return false
        }

        processedAtByWorkoutID[workoutUUID] = now
        return true
    }
}

/// Watch-side WatchConnectivity manager.
/// Receives workout state from iPhone and sends completed sets back.
@Observable
@MainActor
final class WatchConnectivityManager: NSObject {
    private enum UITestScenario: String {
        case empty = "empty"
        case defaultSeeded = "default-seeded"
        case responsiveLayout = "responsive-layout"
    }

    static let shared = WatchConnectivityManager()
    nonisolated private static let logger = Logger(subsystem: "com.raftel.dailve", category: "WatchConnectivity")
    nonisolated private static func makeWCErrorHandler(_ message: String) -> @Sendable (Error) -> Void {
        { error in
            logger.error("\(message, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Reachability state — reads directly from WCSession (per correction #46).
    var isReachable: Bool {
        // Observe the delegate's reachability changes while reading the current session value.
        _ = lastReachability
        return WCSession.isSupported() ? WCSession.default.isReachable : false
    }

    private(set) var formCoachRequestStatus: FormCoachRequestStatus = .idle

    enum FormCoachRequestStatus {
        case idle, sending, received, failed
    }

    func requestNextSet(
        _ request: NextSetRequest, completion: @escaping @MainActor @Sendable (NextSetReply?) -> Void
    ) {
#if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--uitesting-watch"), arguments.contains("--ui-watch-next-set-coach") {
            let previous = NextSetRequest.SetResult(ProgressionSetInput(
                weight: request.current.actual.kg, reps: request.plan.reps, plannedReps: request.plan.reps,
                rpe: 8, rpeSourceRaw: "user", setType: .working, isCompleted: true
            ))
            guard let target = request.options.last else { return completion(nil) }
            completion(NextSetReply(id: request.id, target: target, previous: previous))
            return
        }
#endif
        guard WCSession.isSupported(), WCSession.default.activationState == .activated, isReachable,
              let data = try? JSONEncoder().encode(request) else {
            completion(nil)
            return
        }
        WCSession.default.sendMessage(
            [NextSetRequest.messageKey: data],
            replyHandler: { @Sendable response in
                let reply = (response[NextSetRequest.messageKey] as? Data).flatMap {
                    $0.count <= 2048 ? try? JSONDecoder().decode(NextSetReply.self, from: $0) : nil
                }
                Task { @MainActor in completion(reply) }
            },
            errorHandler: { @Sendable _ in Task { @MainActor in completion(nil) } }
        )
    }

    func requestFormCoachOnPhone() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated, isReachable else {
            formCoachRequestStatus = .failed
            return
        }
        formCoachRequestStatus = .sending
        WCSession.default.sendMessage(
            ["requestFormCoach": true],
            replyHandler: { @Sendable reply in
                let received = reply["formCoachRequestReceived"] as? Bool == true
                Task { @MainActor in
                    self.formCoachRequestStatus = received ? .received : .failed
                }
            },
            errorHandler: { @Sendable _ in
                Task { @MainActor in self.formCoachRequestStatus = .failed }
            }
        )
    }

    func requestRunningVoice(
        _ cue: WatchRunningVoiceCue, completion: @escaping @MainActor @Sendable (Bool) -> Void
    ) -> Bool {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated, isReachable,
              let data = try? JSONEncoder().encode(cue) else { return false }
        WCSession.default.sendMessage(
            [WatchRunningVoiceCue.messageKey: data],
            replyHandler: { @Sendable reply in
                let accepted = reply[WatchRunningVoiceCue.acceptedKey] as? Bool ?? false
                Task { @MainActor in completion(accepted) }
            },
            errorHandler: { @Sendable error in
                // A failed reply does not establish that playback failed on the phone.
                let code = (error as? WCError)?.code
                let mayHavePlayed = code != .notReachable && code != .sessionNotActivated
                Task { @MainActor in completion(mayHavePlayed) }
            }
        )
        return true
    }

    func cancelRunningVoice(_ id: UUID) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated, isReachable else { return }
        WCSession.default.sendMessage(
            [WatchRunningVoiceCue.cancelKey: id.uuidString],
            replyHandler: nil,
            errorHandler: nil
        )
    }

    func sendRunningVoicePreference(_ preference: RunningVoicePreference) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated,
              let data = preference.encoded() else { return }
        let session = WCSession.default
        let payload = [RunningVoicePreference.messageKey: data]
        if session.isReachable { session.sendMessage(payload, replyHandler: nil, errorHandler: nil) }
        do {
            var context = session.applicationContext
            context[RunningVoicePreference.messageKey] = data
            try session.updateApplicationContext(context)
        } catch {
            if !session.outstandingUserInfoTransfers.contains(where: {
                $0.userInfo[RunningVoicePreference.messageKey] as? Data == data
            }) {
                session.transferUserInfo(payload)
            }
            Self.logger.error("Voice preference sync failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func receiveRunningVoicePreference(_ data: Data?) {
        guard let preference = RunningVoicePreference.decode(data) else { return }
        WorkoutManager.shared.applyRunningVoicePreference(preference)
    }

    private(set) var seasonalMissionSnapshot: WatchSeasonalMissionSnapshot?
    private(set) var competitionSnapshot: WatchCompetitionSnapshot?
    private static let competitionWithdrawalKey = "watch.competition.lastWithdrawal.v1"

    private var lastReachability = false
    private var expectedExerciseLibraryDigest: String?
    private var appliedExerciseLibraryDigest: String?
    private var pendingExerciseLibraryFiles: [String: Data] = [:]

    private func observeReachability(_ reachable: Bool) {
        let becameReachable = !lastReachability && reachable
        lastReachability = reachable
        if becameReachable {
            WorkoutManager.shared.phoneDidReconnect()
        }
    }

    private(set) var pendingWorkoutAdjustment: WorkoutPlanAdjustment?
    private(set) var workoutAdjustmentNavigationID: UUID?
    private var schedulingAdjustmentIDs: Set<UUID> = []
    private var pendingNotificationAdjustmentID: UUID?
    private static let pendingNotificationKey = "workout.plan.pendingNotification.v1"

    var weeklyWorkoutPlan: WeeklyWorkoutPlan { WeeklyWorkoutPlanStore.shared.plan }

    func consumeWorkoutAdjustmentNavigation() {
        workoutAdjustmentNavigationID = nil
        pendingNotificationAdjustmentID = nil
        UserDefaults.standard.removeObject(forKey: Self.pendingNotificationKey)
    }

    func handleWorkoutAdjustmentNotification(id: UUID) {
        pendingNotificationAdjustmentID = id
        UserDefaults.standard.set(id.uuidString, forKey: Self.pendingNotificationKey)
        refreshWorkoutAdjustments()
    }

    func resolveWorkoutAdjustment(_ id: UUID, accept: Bool) throws {
        try WeeklyWorkoutPlanStore.shared.resolveAdjustment(id, accept: accept)
        consumeWorkoutAdjustmentNavigation()
        refreshWorkoutAdjustments()
    }

    /// Call from an explicit plan action while the app is foregrounded.
    func requestWorkoutPlanNotificationAuthorization() async {
        do {
            _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            refreshWorkoutAdjustments()
        } catch { Self.logger.error("Plan alert authorization failed: \(error.localizedDescription, privacy: .public)") }
    }

    private func transferWeeklyWorkoutPlan(_ data: Data) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        let session = WCSession.default
        if data.count > 40_000 {
            let digest = WorkoutPlanTransferFile.digest(data)
            guard !session.outstandingFileTransfers.contains(where: { ($0.file.metadata?[WorkoutPlanTransferFile.metadataKey] as? String) == digest }) else { return }
            do {
                let file = try WorkoutPlanTransferFile.prepare(data, digest: digest)
                session.transferFile(file, metadata: [WorkoutPlanTransferFile.metadataKey: digest])
            } catch { Self.logger.error("Plan transfer pending: \(error.localizedDescription, privacy: .public)") }
            return
        }
        do {
            var context = session.applicationContext
            context["weeklyWorkoutPlan"] = data
            try session.updateApplicationContext(context)
        } catch { Self.logger.error("Plan transfer pending: \(error.localizedDescription, privacy: .public)") }
        // A context-size error must not prevent the independent durable data delivery.
        if !session.outstandingUserInfoTransfers.contains(where: { ($0.userInfo["weeklyWorkoutPlan"] as? Data) == data }) {
            session.transferUserInfo(["weeklyWorkoutPlan": data])
        }
    }

    private func receiveWeeklyWorkoutPlan(_ data: Data?) {
        guard let data else { return }
        do {
            try WeeklyWorkoutPlanStore.shared.merge(data)
            WorkoutPlanCompletionCoordinator.shared.retry()
            refreshWorkoutAdjustments()
        }
        catch { Self.logger.error("Could not save paired workout plan: \(error.localizedDescription, privacy: .public)") }
    }

    private func refreshWorkoutAdjustments() {
        let plan = weeklyWorkoutPlan
        let actionable = plan.adjustments.filter { $0.isActionable(in: plan) }
        pendingWorkoutAdjustment = actionable.max { $0.evaluatedAt < $1.evaluatedAt }
        if let tappedID = pendingNotificationAdjustmentID,
           let tapped = plan.adjustments.first(where: { $0.id == tappedID }) {
            if tapped.isActionable(in: plan) {
                pendingWorkoutAdjustment = tapped
                workoutAdjustmentNavigationID = tappedID
            } else { consumeWorkoutAdjustmentNavigation() }
        }
        let center = UNUserNotificationCenter.current()
        let obsolete = plan.adjustments.filter { !$0.isActionable(in: plan) }.map { "workout-plan-" + $0.id.uuidString }
        center.removePendingNotificationRequests(withIdentifiers: obsolete)
        center.removeDeliveredNotifications(withIdentifiers: obsolete)
        // Retain IDs across launch/replay; permission-denied events are not marked delivered.
        let ledgerKey = "workout.plan.notified.v1"
        let notified = Set(UserDefaults.standard.stringArray(forKey: ledgerKey) ?? [])
        for adjustment in actionable where !notified.contains(adjustment.id.uuidString) && !schedulingAdjustmentIDs.contains(adjustment.id) {
            schedulingAdjustmentIDs.insert(adjustment.id)
            Task { @MainActor [weak self] in
                guard let self else { return }
                defer { schedulingAdjustmentIDs.remove(adjustment.id) }
                let settings = await center.notificationSettings()
                guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional,
                      adjustment.isActionable(in: weeklyWorkoutPlan),
                      !WorkoutManager.shared.isActive else { return }
                let content = Self.workoutAdjustmentNotificationContent(for: adjustment)
                let request = UNNotificationRequest(identifier: "workout-plan-" + adjustment.id.uuidString, content: content, trigger: nil)
                do {
                    try await center.add(request)
                    if !adjustment.isActionable(in: weeklyWorkoutPlan) || WorkoutManager.shared.isActive {
                        center.removePendingNotificationRequests(withIdentifiers: [request.identifier])
                        center.removeDeliveredNotifications(withIdentifiers: [request.identifier])
                    }
                    var ledger = UserDefaults.standard.stringArray(forKey: ledgerKey) ?? []
                    ledger.append(adjustment.id.uuidString)
                    UserDefaults.standard.set(Array(ledger.suffix(1_000)), forKey: ledgerKey)
                } catch { Self.logger.error("Could not schedule plan alert: \(error.localizedDescription, privacy: .public)") }
            }
        }
    }

    static func workoutAdjustmentNotificationContent(for adjustment: WorkoutPlanAdjustment) -> UNMutableNotificationContent {
        let original = adjustment.originalRoutine
        let proposed = adjustment.proposedRoutine
        let originalTitle = original.title
        let proposedTitle = proposed.title
        let content = UNMutableNotificationContent()

        if originalTitle == proposedTitle,
           let originalSets = original.setsPerExercise,
           let proposedSets = proposed.setsPerExercise,
           originalSets != proposedSets {
            content.title = String(localized: "Proposed set change")
            let previousTotal = originalSets * original.exerciseIDs.count
            let proposedTotal = proposedSets * proposed.exerciseIDs.count
            content.body = String(localized: "\(proposedTitle) · \(previousTotal) → \(proposedTotal) sets")
        } else if originalTitle == proposedTitle, original.minutes != proposed.minutes {
            content.title = String(localized: "Proposed duration change")
            content.body = String(localized: "\(proposedTitle) · \(original.minutes) → \(proposed.minutes) min")
        } else if original != proposed {
            content.title = AdaptiveNotificationCopy.choose(
                String(localized: "A new workout proposal"),
                alternatives: [String(localized: "A workout alternative"), String(localized: "Review your workout plan")],
                on: adjustment.evaluatedAt
            )
            content.body = String(localized: "\(originalTitle) · \(original.minutes) min → \(proposedTitle) · \(proposed.minutes) min")
        } else {
            content.title = String(localized: "Review your workout plan")
            content.body = String(localized: "Open your plan to review the recommendation.")
        }
        content.sound = .default
        content.userInfo = ["workoutPlanAdjustmentID": adjustment.id.uuidString]
        return content
    }

    /// Active workout state received from iPhone
    private(set) var activeWorkout: WatchWorkoutState?

    /// Last accepted FTMS snapshot. The view also checks the active Watch workout start date.
    private(set) var fitnessMachineWorkout: WatchFitnessMachineWorkout?

    func fitnessMachineWorkout(for startedAt: Date?, at now: Date) -> WatchFitnessMachineWorkout? {
        guard let startedAt, let fitnessMachineWorkout,
              fitnessMachineWorkout.isCurrent(for: startedAt, at: now) else { return nil }
        return fitnessMachineWorkout
    }

    func reconnectFitnessMachine(for startedAt: Date) {
        guard WorkoutManager.shared.isStairMachineWorkout,
              let currentStart = WorkoutManager.shared.startDate,
              WatchFitnessMachineWorkout.isSameSession(currentStart, startedAt),
              WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable,
              let data = try? JSONEncoder().encode(WatchFitnessMachineReconnectRequest(startedAt: startedAt)) else { return }
        session.sendMessage(
            [WatchFitnessMachineWorkout.reconnectKey: data], replyHandler: nil,
            errorHandler: Self.makeWCErrorHandler("Failed to request fitness machine reconnect")
        )
    }

    /// Exercise library transferred from iPhone
    private(set) var exerciseLibrary: [WatchExerciseInfo] = []
    /// WatchExerciseInfo equality compares IDs only. Also invalidate open lists on alias-only syncs.
    private(set) var exerciseLibraryRevision = 0
    /// Cached exact-ID lookup for routine cards and preview resolution.
    private(set) var exerciseLibraryByID: [String: WatchExerciseInfo] = [:]
    /// Workout templates transferred from iPhone (fallback path when CloudKit is delayed/disabled).
    private(set) var receivedTemplateSnapshot = false
    private(set) var workoutTemplates: [WatchWorkoutTemplateInfo] = []

    /// Global rest time (seconds) synced from iPhone settings.
    /// Fallback to 90s if never synced (matches iOS WorkoutSettingsStore default).
    private(set) var globalRestSeconds: TimeInterval = 90
    private(set) var workoutBodyWeightKg = CalorieEstimationService.defaultBodyWeightKg

    /// Theme raw value synced from iPhone. DUNEWatchApp resolves to AppTheme.
    private(set) var syncedThemeRawValue: String = AppTheme.resolvedTheme(
        fromPersistedRawValue: UserDefaults.standard.string(forKey: AppTheme.storageKey)
    )?.rawValue ?? AppTheme.desertWarm.rawValue

    /// Sync status for UI display
    private(set) var syncStatus: SyncStatus = .notConnected

    /// ModelContainer for local SwiftData access (bulk sync).
    var registeredModelContainer: ModelContainer?

    private static let bulkSyncThrottleInterval: TimeInterval = 60
    private var lastExerciseLibrarySyncRequestAt: Date?
    private var lastWorkoutTemplateSyncRequestAt: Date?
    private var deleteRequestProcessedAtByWorkoutID: [UUID: Date] = [:]
    private var lastBulkSyncProcessedAt: Date?
    private var exerciseLibraryByCanonicalID: [String: WatchExerciseInfo] = [:]

    private override init() {
        super.init()
    }

    func activate() {
        if let raw = UserDefaults.standard.string(forKey: Self.pendingNotificationKey) {
            pendingNotificationAdjustmentID = UUID(uuidString: raw)
        }
        WeeklyWorkoutPlanStore.shared.didChange = { [weak self] data in
            self?.transferWeeklyWorkoutPlan(data)
            self?.refreshWorkoutAdjustments()
        }
        refreshWorkoutAdjustments()
        if applyUITestFixturesIfNeeded() {
            return
        }
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    /// Allows watch UI to trigger exercise-library re-sync explicitly.
    func requestExerciseLibrarySync(force: Bool = false) {
        if ProcessInfo.processInfo.arguments.contains("--uitesting-watch"),
           ProcessInfo.processInfo.arguments.contains("--ui-watch-sync-failed") {
            syncStatus = .failed("Sync failed")
            return
        }
        requestExerciseLibrarySyncIfNeeded(force: force)
    }

    /// UI-test-only fixture path to make Watch flows deterministic without WC/iPhone dependency.
    @discardableResult
    private func applyUITestFixturesIfNeeded() -> Bool {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--uitesting-watch") else {
            return false
        }

#if DEBUG
        if let themeIndex = arguments.firstIndex(of: "--ui-theme"),
           arguments.indices.contains(themeIndex + 1),
           let theme = AppTheme.resolvedTheme(fromPersistedRawValue: arguments[themeIndex + 1]) {
            syncedThemeRawValue = theme.rawValue
        }
#endif

        switch resolvedUITestScenario {
        case .empty:
            setExerciseLibrary([])
            workoutTemplates = []
            activeWorkout = nil
        case .defaultSeeded, .responsiveLayout:
            // Opt-in canonical ID for exercising the production workout symbol mapping.
            let canonicalSymbols = arguments.contains("--ui-watch-symbol-catalog")
            let squatID = canonicalSymbols ? "barbell-squat" : "ui-test-squat"
            let squatName = canonicalSymbols ? "Barbell Squat" : "UI Test Squat"
            var exercises = [
                WatchExerciseInfo(
                    id: squatID,
                    name: squatName,
                    inputType: "setsRepsWeight",
                    defaultSets: 3,
                    defaultReps: 8,
                    defaultWeightKg: 40,
                    lastUsedAt: arguments.contains("--ui-watch-recent-card") ? Date() : nil,
                    equipment: "barbell",
                    cardioSecondaryUnit: nil,
                    exerciseNote: arguments.contains("--ui-watch-exercise-note")
                        ? (Array(repeating: "Keep the bar close and brace before each rep.", count: 10).joined(separator: "\n")
                            + "\nFinish with full range.")
                        : nil
                ),
                WatchExerciseInfo(
                    id: "plank",
                    name: "Plank",
                    inputType: "durationIntensity",
                    defaultSets: 3,
                    defaultReps: nil,
                    defaultWeightKg: nil,
                    equipment: "bodyweight",
                    cardioSecondaryUnit: nil
                ),
                WatchExerciseInfo(
                    id: "crunch",
                    name: "Crunch",
                    inputType: "setsReps",
                    defaultSets: 3,
                    defaultReps: 10,
                    defaultWeightKg: nil,
                    equipment: "bodyweight",
                    cardioSecondaryUnit: nil
                )
            ]
            if arguments.contains("--ui-watch-machine-search") {
                exercises.append(WatchExerciseInfo(
                    id: "preacher-curl-machine", name: "프리처 컬 머신", inputType: "setsRepsWeight",
                    defaultSets: 3, defaultReps: 10, defaultWeightKg: nil, equipment: "machine",
                    cardioSecondaryUnit: nil, aliases: ["암 컬", "Biceps Curl Machine"]
                ))
            }
            if resolvedUITestScenario == .responsiveLayout {
                if arguments.contains("--ui-watch-treadmill-walking") {
                    exercises.append(WatchExerciseInfo(
                        id: "walking", name: "Walking", inputType: "durationDistance",
                        defaultSets: 1, defaultReps: nil, defaultWeightKg: nil,
                        isPreferred: true, equipment: "treadmill", cardioSecondaryUnit: "km"
                    ))
                }
                exercises.append(contentsOf: [
                    WatchExerciseInfo(
                        id: "stair-climber", name: "Stair Climber", inputType: "durationDistance",
                        defaultSets: 1, defaultReps: nil, defaultWeightKg: nil,
                        isPreferred: true, equipment: "stair-climber", cardioSecondaryUnit: "floors"
                    ),
                    WatchExerciseInfo(
                        id: "elliptical", name: "Elliptical", inputType: "durationDistance",
                        defaultSets: 1, defaultReps: nil, defaultWeightKg: nil,
                        isPreferred: true, equipment: "elliptical", cardioSecondaryUnit: "none"
                    ),
                    WatchExerciseInfo(
                        id: "running", name: "Running", inputType: "durationDistance",
                        defaultSets: 1, defaultReps: nil, defaultWeightKg: nil,
                        isPreferred: true, equipment: "treadmill", cardioSecondaryUnit: "km"
                    ),
                    WatchExerciseInfo(
                        id: "cycling", name: "Cycling", inputType: "durationDistance",
                        defaultSets: 1, defaultReps: nil, defaultWeightKg: nil,
                        isPreferred: true, equipment: "stationary-bike", cardioSecondaryUnit: "km"
                    ),
                    WatchExerciseInfo(
                        id: "swimming", name: "Swimming", inputType: "durationDistance",
                        defaultSets: 1, defaultReps: nil, defaultWeightKg: nil,
                        equipment: "pool", cardioSecondaryUnit: "meters"
                    ),
                    WatchExerciseInfo(
                        id: "mixedCardio", name: "Mixed Cardio", inputType: "durationDistance",
                        defaultSets: 1, defaultReps: nil, defaultWeightKg: nil,
                        equipment: "bodyweight", cardioSecondaryUnit: "none"
                    ),
                    WatchExerciseInfo(
                        id: "circuit", name: "Circuit", inputType: "roundsBased",
                        defaultSets: 3, defaultReps: 5, defaultWeightKg: nil,
                        isPreferred: true, equipment: "bodyweight", cardioSecondaryUnit: nil
                    )
                ])
            }
            setExerciseLibrary(exercises)
            if arguments.contains("--ui-watch-design-routine") {
                workoutTemplates = [WatchWorkoutTemplateInfo(
                    id: UUID(uuidString: "00000000-0000-4000-8000-000000000001")!,
                    name: "Strength Duo",
                    entries: [
                        TemplateEntry(exerciseDefinitionID: squatID, exerciseName: squatName,
                                      defaultSets: 3, defaultReps: 8, defaultWeightKg: 40,
                                      inputTypeRaw: "setsRepsWeight"),
                        TemplateEntry(exerciseDefinitionID: "crunch", exerciseName: "Crunch",
                                      defaultSets: 3, defaultReps: 10, inputTypeRaw: "setsReps")
                    ],
                    updatedAt: Date()
                )]
            }
            activeWorkout = nil
        }

        syncStatus = arguments.contains("--ui-watch-sync-failed")
            ? .failed("Sync failed") : .synced(Date())
        return true
    }

    private var resolvedUITestScenario: UITestScenario {
        let arguments = ProcessInfo.processInfo.arguments
        let shouldSeedMockData = arguments.contains("--seed-mock")

        guard let index = arguments.firstIndex(of: "--ui-scenario"),
              arguments.indices.contains(index + 1),
              let scenario = UITestScenario(rawValue: arguments[index + 1]) else {
            return shouldSeedMockData ? .defaultSeeded : .empty
        }

        return scenario
    }

    /// Load any previously-received applicationContext (e.g. exerciseLibrary, globalRestSeconds).
    /// `didReceiveApplicationContext` only fires on *new* updates,
    /// so we must read the cached context after activation completes.
    private func loadCachedContext() {
        let context = WCSession.default.receivedApplicationContext
        let parsed = ParsedWatchContext(from: context)
        handleParsedContext(parsed)
        if let data = context[IntakeConnectivityKey.snapshot] as? Data { receiveIntakeSnapshot(data) }
        if let data = context[WatchSeasonalMissionSnapshot.contextKey] as? Data { receiveSeasonalMissionSnapshot(data) }
        if let data = context[WatchCompetitionSnapshot.contextKey] as? Data { receiveCompetitionSnapshot(data) }
    }

    func flushIntakeCommands(includeFailed: Bool = false) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        let pendingIDs = Set(session.outstandingUserInfoTransfers.compactMap {
            $0.userInfo["intakeCommandID"] as? String
        })
        let store = WatchIntakeStore.shared
        for command in store.commandsToSend(includeFailed: includeFailed) {
            let id = command.id.uuidString
            guard !pendingIDs.contains(id), let data = try? JSONEncoder().encode(command) else { continue }
            session.transferUserInfo([IntakeConnectivityKey.command: data, "intakeCommandID": id])
            store.markEnqueued(command.id)
        }
    }

    func requestIntakeSnapshot() {
        guard WatchIntakeStore.shared.allowsConnectivity, WCSession.isSupported(),
              WCSession.default.activationState == .activated, WCSession.default.isReachable else {
            return
        }
        WCSession.default.sendMessage([IntakeConnectivityKey.refresh: true], replyHandler: nil, errorHandler: nil)
    }

    private func receiveSeasonalMissionSnapshot(_ data: Data) {
        guard data.count <= 65_536,
              let snapshot = try? JSONDecoder().decode(WatchSeasonalMissionSnapshot.self, from: data),
              snapshot.shouldReplace(seasonalMissionSnapshot) else { return }
        seasonalMissionSnapshot = snapshot
    }

    private func receiveCompetitionSnapshot(_ data: Data) {
        let lastWithdrawal = UserDefaults.standard.object(forKey: Self.competitionWithdrawalKey) as? Date
        guard data.count <= 1024,
              let snapshot = try? JSONDecoder().decode(WatchCompetitionSnapshot.self, from: data),
              snapshot.canRestore(after: lastWithdrawal),
              snapshot.shouldReplace(competitionSnapshot) else { return }
        if snapshot.record == nil, lastWithdrawal.map({ snapshot.generatedAt > $0 }) ?? true {
            UserDefaults.standard.set(snapshot.generatedAt, forKey: Self.competitionWithdrawalKey)
        }
        competitionSnapshot = snapshot
    }

    private func receiveIntakeSnapshot(_ data: Data) {
        if let snapshot = try? JSONDecoder().decode(IntakeSnapshot.self, from: data) {
            WatchIntakeStore.shared.receive(snapshot)
        }
    }

    /// Notify iPhone that a workout has started on Watch.
    func sendWorkoutStarted(templateName: String) {
        updatePhoneWorkoutLifecycleContext(isActive: true, templateName: templateName)
    }

    /// Notify iPhone that a workout has ended on Watch.
    func sendWorkoutEnded(snapshot: WatchWorkoutSnapshot? = nil) {
        updatePhoneWorkoutLifecycleContext(isActive: false, templateName: nil, endedSnapshot: snapshot)
    }

    /// Send completed set data back to iPhone.
    /// Uses sendMessage for immediate delivery + transferUserInfo as background fallback.
    func sendSetCompletion(_ setData: WatchSetData, exerciseID: String, exerciseName: String) {
        let session = WCSession.default
        guard session.activationState == .activated else { return }

        let update = WatchWorkoutUpdate(
            exerciseID: exerciseID,
            exerciseName: exerciseName,
            completedSets: [setData],
            startTime: Date(),
            endTime: nil,
            heartRateSamples: [],
            rpe: nil
        )

        do {
            let data = try JSONEncoder().encode(update)
            let message: [String: Any] = ["setCompleted": data]

            if session.isReachable {
                session.sendMessage(
                    message,
                    replyHandler: nil,
                    errorHandler: Self.makeWCErrorHandler("Failed to send set completion")
                )
            } else {
                session.transferUserInfo(message)
            }
        } catch {
            Self.logger.error("Failed to encode set completion: \(error.localizedDescription, privacy: .public)")
        }
    }

    private let completionOutbox = WatchCompletionOutbox()

    /// The Watch database owns the values. The outbox contains only identities and delivery tickets.
    func queueWorkoutCompletion(recordID: UUID, includesEffortEdit: Bool = true) throws {
        try completionOutbox.enqueue(recordID, includesEffortEdit: includesEffortEdit)
    }

    func flushWorkoutCompletions() {
        let session = WCSession.default
        guard session.activationState == .activated, let container = registeredModelContainer else { return }
        let outstanding = Set(session.outstandingUserInfoTransfers.compactMap { $0.userInfo["completionTicket"] as? String })
        let context = ModelContext(container)
        let entries: [String: String]
        do { entries = try completionOutbox.pending() } catch {
            Self.logger.error("Could not load pending workout deliveries: \(error.localizedDescription)")
            return
        }
        for (key, ticket) in entries where !outstanding.contains(ticket) {
            guard let id = UUID(uuidString: key) else { continue }
            var query = FetchDescriptor<ExerciseRecord>(predicate: #Predicate { $0.id == id })
            query.fetchLimit = 1
            do {
                guard let record = try context.fetch(query).first else { continue }
                var update = WatchWorkoutRecordBuilder.makeUpdate(from: record)
                if update.cardio != nil {
                    var places = FetchDescriptor<WorkoutLocationRecord>(predicate: #Predicate { $0.localRecordID == id })
                    places.fetchLimit = 1
                    let location = try context.fetch(places).first?.payload
                    update.cardio?.isIndoor = location?.isIndoor
                    update.cardio?.place = location?.place
                }
                let data = try JSONEncoder().encode(update)
                session.transferUserInfo([
                    "workoutComplete": data,
                    "completionTicket": ticket,
                    "includesEffortEdit": WatchCompletionOutbox.includesEffortEdit(ticket: ticket),
                ])
            } catch {
                Self.logger.error("Workout transfer pending: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// Send daily posture summary to iPhone for display in Wellness tab.
    /// Uses sendMessage for immediate delivery + transferUserInfo for background fallback.
    func sendPostureSummary(_ summary: DailyPostureSummary) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default

        do {
            let data = try JSONEncoder().encode(summary)
            let payload: [String: Any] = ["postureSummary": data]

            if session.isReachable {
                session.sendMessage(
                    payload,
                    replyHandler: nil,
                    errorHandler: Self.makeWCErrorHandler("Failed to send posture summary")
                )
            }

            if session.activationState == .activated {
                session.transferUserInfo(payload)
            }
        } catch {
            Self.logger.error("Failed to encode posture summary: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func updatePhoneWorkoutLifecycleContext(
        isActive: Bool,
        templateName: String?,
        endedSnapshot: WatchWorkoutSnapshot? = nil
    ) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }

        var context = session.applicationContext
        context["watchWorkoutActive"] = isActive
        context["watchWorkoutUpdatedAt"] = Date().timeIntervalSince1970

        if isActive, WorkoutManager.shared.isStairMachineWorkout,
           let startedAt = WorkoutManager.shared.startDate {
            context["watchWorkoutStartedAt"] = startedAt.timeIntervalSince1970
        } else {
            context.removeValue(forKey: "watchWorkoutStartedAt")
            fitnessMachineWorkout = nil
        }

        if let templateName, !templateName.isEmpty {
            context["watchWorkoutTemplateName"] = templateName
        } else {
            context.removeValue(forKey: "watchWorkoutTemplateName")
        }

        context.removeValue(forKey: "watchWorkoutEndedSnapshot")
        if !isActive, let endedSnapshot, endedSnapshot.phase == .ended, endedSnapshot.isValid {
            do {
                let data = try JSONEncoder().encode(endedSnapshot)
                if data.count <= 4_096 {
                    context["watchWorkoutEndedSnapshot"] = data
                } else {
                    Self.logger.error("Watch workout ended snapshot exceeds WC size limit")
                }
            } catch {
                Self.logger.error("Failed to encode watch workout ended snapshot: \(error.localizedDescription, privacy: .public)")
            }
        }

        do {
            try session.updateApplicationContext(context)
        } catch {
            Self.logger.error("Failed to update watch workout lifecycle context: \(error.localizedDescription, privacy: .public)")
        }

        if session.isReachable {
            var message: [String: Any] = ["watchWorkoutActive": isActive]
            message["watchWorkoutUpdatedAt"] = context["watchWorkoutUpdatedAt"]
            if let startedAt = context["watchWorkoutStartedAt"] {
                message["watchWorkoutStartedAt"] = startedAt
            }
            if let templateName = context["watchWorkoutTemplateName"] {
                message["watchWorkoutTemplateName"] = templateName
            }
            if let endedSnapshot = context["watchWorkoutEndedSnapshot"] {
                message["watchWorkoutEndedSnapshot"] = endedSnapshot
            }
            session.sendMessage(
                message,
                replyHandler: nil,
                errorHandler: Self.makeWCErrorHandler("Failed to send watch workout lifecycle")
            )
        }
    }
}

// MARK: - WCSessionDelegate

extension WatchConnectivityManager: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, didReceive file: WCSessionFile) {
        if let digest = file.metadata?[WatchExerciseLibraryTransferFile.metadataKey] as? String {
            do {
                let size = try file.fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= WatchExerciseLibraryTransferCache.maximumBytes else { return }
                let data = try Data(contentsOf: file.fileURL)
                guard WatchExerciseLibraryTransferFile.digest(data) == digest else { return }
                // Stale file deliveries must not replace the latest offline cache.
                if (session.receivedApplicationContext["exerciseLibraryDigest"] as? String) == digest {
                    do { try WatchExerciseLibraryTransferCache.save(data, digest: digest) }
                    catch { Self.logger.error("Could not cache exercise library: \(error.localizedDescription, privacy: .public)") }
                }
                Task { @MainActor in receiveExerciseLibraryFile(data, digest: digest) }
            } catch { Self.logger.error("Exercise library transfer pending: \(error.localizedDescription, privacy: .public)") }
            return
        }
        guard let digest = file.metadata?[WorkoutPlanTransferFile.metadataKey] as? String else { return }
        // WC removes its temporary received file after this delegate call returns.
        do {
            let size = try file.fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size <= 1_000_000 else { return }
            let data = try Data(contentsOf: file.fileURL)
            guard WorkoutPlanTransferFile.digest(data) == digest else { return }
            Task { @MainActor in receiveWeeklyWorkoutPlan(data) }
        } catch { Self.logger.error("Plan transfer pending: \(error.localizedDescription, privacy: .public)") }
    }

    nonisolated func session(_ session: WCSession, didFinish fileTransfer: WCSessionFileTransfer, error: Error?) {
        if fileTransfer.file.metadata?[WatchExerciseLibraryTransferFile.metadataKey] != nil {
            WatchExerciseLibraryTransferFile.cleanup(fileTransfer.file.fileURL)
            return
        }
        guard fileTransfer.file.metadata?[WorkoutPlanTransferFile.metadataKey] != nil else { return }
        WorkoutPlanTransferFile.cleanup(fileTransfer.file.fileURL)
        // The authoritative saved snapshot is sent again at the next activation/reconnection.
    }

    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        if let error {
            Self.logger.error("WCSession activation failed: \(error.localizedDescription, privacy: .public)")
            Task { @MainActor in
                syncStatus = .failed(error.localizedDescription)
            }
            return
        }
        if activationState == .activated {
            Task { @MainActor in
                lastReachability = session.isReachable
                syncStatus = .syncing
                loadCachedContext()
                if let preference = RunningVoicePreference.read() { sendRunningVoicePreference(preference) }
                flushIntakeCommands()
                do { transferWeeklyWorkoutPlan(try WeeklyWorkoutPlanStore.shared.encodedPlan()) }
                catch { Self.logger.error("Could not encode workout plan: \(error.localizedDescription, privacy: .public)") }
                flushWorkoutCompletions()
                if exerciseLibrary.isEmpty {
                    requestExerciseLibrarySyncIfNeeded(force: false)
                }
                if workoutTemplates.isEmpty {
                    requestWorkoutTemplateSyncIfNeeded(force: false)
                }
            }
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.isReachable
        Task { @MainActor in
            observeReachability(reachable)
            if reachable {
                if let preference = RunningVoicePreference.read() { sendRunningVoicePreference(preference) }
                flushIntakeCommands()
                requestIntakeSnapshot()
                flushWorkoutCompletions()
                do { transferWeeklyWorkoutPlan(try WeeklyWorkoutPlanStore.shared.encodedPlan()) }
                catch { Self.logger.error("Could not encode workout plan: \(error.localizedDescription, privacy: .public)") }
            }
            let needsLibrary = exerciseLibrary.isEmpty
            let needsTemplates = workoutTemplates.isEmpty
            guard needsLibrary || needsTemplates else { return }
            if reachable {
                if needsLibrary {
                    syncStatus = .syncing
                    requestExerciseLibrarySyncIfNeeded(force: false)
                }
                if needsTemplates {
                    requestWorkoutTemplateSyncIfNeeded(force: false)
                }
            } else {
                if needsLibrary {
                    syncStatus = .notConnected
                }
            }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        let parsed = ParsedWatchMessage(from: message)
        Task { @MainActor in
            handleParsedMessage(parsed)
        }
    }

    nonisolated func session(
        _ session: WCSession,
        didReceiveMessage message: [String: Any],
        replyHandler: @escaping @Sendable ([String: Any]) -> Void
    ) {
        if let payload = message[SiriDiagnosticNotificationService.messageKey] {
            guard let data = payload as? Data, data.count <= 4096 else {
                replyHandler([SiriDiagnosticNotificationService.replyKey: Data(#"{"error":"invalidRequest"}"#.utf8)])
                return
            }
            Task { @MainActor in
                let reply: SiriDiagnosticReply
                do {
                    let command = try JSONDecoder().decode(SiriDiagnosticCommand.self, from: data)
                    reply = await SiriDiagnosticNotificationService.shared.handle(command)
                } catch {
                    reply = SiriDiagnosticReply(error: .invalidRequest)
                }
                do {
                    let result = try JSONEncoder().encode(reply)
                    replyHandler([SiriDiagnosticNotificationService.replyKey: result])
                } catch {
                    replyHandler([SiriDiagnosticNotificationService.replyKey: Data(#"{"error":"invalidRequest"}"#.utf8)])
                }
            }
            return
        }
        let parsed = ParsedWatchMessage(from: message)
        replyHandler(["status": "received"])
        Task { @MainActor in
            handleParsedMessage(parsed)
        }
    }

    nonisolated func session(_ session: WCSession, didFinish userInfoTransfer: WCSessionUserInfoTransfer, error: Error?) {
        guard error != nil, let data = userInfoTransfer.userInfo[IntakeConnectivityKey.command] as? Data,
              let command = try? JSONDecoder().decode(IntakeCommand.self, from: data) else { return }
        Task { @MainActor in WatchIntakeStore.shared.markFailed(command.id) }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        if let data = userInfo[WatchCompetitionSnapshot.contextKey] as? Data {
            Task { @MainActor in receiveCompetitionSnapshot(data) }
            return
        }
        if let data = userInfo[IntakeConnectivityKey.receipt] as? Data {
            Task { @MainActor in
                if let receipt = try? JSONDecoder().decode(IntakeReceipt.self, from: data) {
                    WatchIntakeStore.shared.receive(receipt)
                }
            }
            return
        }
        let parsed = ParsedWatchMessage(from: userInfo)
        Task { @MainActor in
            handleParsedMessage(parsed)
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        let parsed = ParsedWatchContext(from: applicationContext)
        let intake = applicationContext[IntakeConnectivityKey.snapshot] as? Data
        let seasonalMission = applicationContext[WatchSeasonalMissionSnapshot.contextKey] as? Data
        let competition = applicationContext[WatchCompetitionSnapshot.contextKey] as? Data
        Task { @MainActor in
            handleParsedContext(parsed)
            if let intake { receiveIntakeSnapshot(intake) }
            if let seasonalMission { receiveSeasonalMissionSnapshot(seasonalMission) }
            if let competition { receiveCompetitionSnapshot(competition) }
        }
    }
}

// MARK: - Sendable Message Wrappers

/// Extracts Sendable fields from a WCSession message in a nonisolated context.
private struct ParsedWatchMessage: Sendable {
    let weeklyWorkoutPlanData: Data?
    let completedRecordID: String?
    let completionTicket: String?
    let workoutStateData: Data?
    let fitnessMachineWorkoutData: Data?
    let globalRestSeconds: Double?
    let workoutBodyWeightKg: Double?
    let appTheme: String?
    let deleteWorkoutUUID: String?
    let runningVoicePreferenceData: Data?

    let requestBulkSyncSince: TimeInterval?

    init(from message: [String: Any]) {
        weeklyWorkoutPlanData = message["weeklyWorkoutPlan"] as? Data
        completedRecordID = message["completedRecordID"] as? String
        completionTicket = message["completionTicket"] as? String
        workoutStateData = message["workoutState"] as? Data
        fitnessMachineWorkoutData = message[WatchFitnessMachineWorkout.messageKey] as? Data
        globalRestSeconds = message["globalRestSeconds"] as? Double
        workoutBodyWeightKg = message["workoutBodyWeightKg"] as? Double
        appTheme = message["appTheme"] as? String
        deleteWorkoutUUID = message["deleteWorkoutUUID"] as? String
        runningVoicePreferenceData = message[RunningVoicePreference.messageKey] as? Data
        requestBulkSyncSince = message["requestWorkoutBulkSync"] as? TimeInterval
    }
}

/// Extracts Sendable fields from a WCSession applicationContext in a nonisolated context.
private struct ParsedWatchContext: Sendable {
    let weeklyWorkoutPlanData: Data?
    let exerciseLibraryData: Data?
    let exerciseLibraryDigest: String?
    let workoutTemplatesData: Data?
    let fitnessMachineWorkoutData: Data?
    let globalRestSeconds: Double?
    let workoutBodyWeightKg: Double?
    let appTheme: String?
    let runningVoicePreferenceData: Data?

    init(from context: [String: Any]) {
        weeklyWorkoutPlanData = context["weeklyWorkoutPlan"] as? Data
        exerciseLibraryData = context["exerciseLibrary"] as? Data
        exerciseLibraryDigest = context["exerciseLibraryDigest"] as? String
        workoutTemplatesData = context["workoutTemplates"] as? Data
        fitnessMachineWorkoutData = context[WatchFitnessMachineWorkout.messageKey] as? Data
        globalRestSeconds = context["globalRestSeconds"] as? Double
        workoutBodyWeightKg = context["workoutBodyWeightKg"] as? Double
        appTheme = context["appTheme"] as? String
        runningVoicePreferenceData = context[RunningVoicePreference.messageKey] as? Data
    }
}

// MARK: - Message Handling

extension WatchConnectivityManager {
    private func receiveFitnessMachineWorkout(_ data: Data?) {
        guard let data,
              let snapshot = try? JSONDecoder().decode(WatchFitnessMachineWorkout.self, from: data),
              WorkoutManager.shared.isStairMachineWorkout,
              let startedAt = WorkoutManager.shared.startDate,
              WatchFitnessMachineWorkout.isSameSession(snapshot.startedAt, startedAt),
              snapshot.shouldReplace(fitnessMachineWorkout, at: .now) else { return }
        fitnessMachineWorkout = snapshot
    }

    private func restoreExerciseLibraryFromCache(digest: String) {
        Task { [weak self] in
            let data = await Task.detached(priority: .utility) {
                WatchExerciseLibraryTransferCache.load(digest: digest)
            }.value
            guard let self, self.expectedExerciseLibraryDigest == digest,
                  self.appliedExerciseLibraryDigest != digest else { return }
            if let data {
                self.applyExerciseLibrary(data, digest: digest)
            } else {
                self.requestExerciseLibrarySyncIfNeeded(force: false)
            }
        }
    }

    private func receiveExerciseLibraryFile(_ data: Data, digest: String) {
        let current = ParsedWatchContext(from: WCSession.default.receivedApplicationContext)
        if let latest = current.exerciseLibraryDigest { expectedExerciseLibraryDigest = latest }
        guard expectedExerciseLibraryDigest == digest else {
            // A file may arrive before its applicationContext; retain a bounded set.
            if pendingExerciseLibraryFiles.count >= 4, let stale = pendingExerciseLibraryFiles.keys.first {
                pendingExerciseLibraryFiles.removeValue(forKey: stale)
            }
            pendingExerciseLibraryFiles[digest] = data
            return
        }
        applyExerciseLibrary(data, digest: digest)
    }

    private func cachePendingExerciseLibrary(_ data: Data, digest: String) {
        do { try WatchExerciseLibraryTransferCache.save(data, digest: digest) }
        catch { Self.logger.error("Could not cache exercise library: \(error.localizedDescription, privacy: .public)") }
    }

    private func applyExerciseLibrary(_ data: Data, digest: String?) {
        guard digest == nil || WatchExerciseLibraryTransferFile.digest(data) == digest else { return }
        do {
            setExerciseLibrary(try JSONDecoder().decode([WatchExerciseInfo].self, from: data))
            appliedExerciseLibraryDigest = digest
            syncStatus = .synced(Date())
        } catch {
            Self.logger.error("Failed to decode exercise library: \(error.localizedDescription, privacy: .public)")
            syncStatus = .failed(String(localized: "Decode error"))
        }
    }

    func exerciseInfo(for exerciseID: String) -> WatchExerciseInfo? {
        guard !exerciseID.isEmpty else { return nil }
        if let exact = exerciseLibraryByID[exerciseID] {
            return exact
        }
        let canonicalID = RecentExerciseTracker.canonicalExerciseID(exerciseID: exerciseID)
        return exerciseLibraryByCanonicalID[canonicalID]
    }

    private func setExerciseLibrary(_ exercises: [WatchExerciseInfo]) {
        exerciseLibrary = exercises
        exerciseLibraryRevision &+= 1
        exerciseLibraryByID = Dictionary(
            exercises.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        var canonicalLookup: [String: WatchExerciseInfo] = [:]
        for exercise in exercises {
            let canonicalID = RecentExerciseTracker.canonicalExerciseID(exerciseID: exercise.id)
            canonicalLookup[canonicalID] = canonicalLookup[canonicalID] ?? exercise
        }
        exerciseLibraryByCanonicalID = canonicalLookup
    }

    private func handleParsedMessage(_ parsed: ParsedWatchMessage) {
        receiveRunningVoicePreference(parsed.runningVoicePreferenceData)
        receiveWeeklyWorkoutPlan(parsed.weeklyWorkoutPlanData)
        receiveFitnessMachineWorkout(parsed.fitnessMachineWorkoutData)
        if let id = parsed.completedRecordID, let ticket = parsed.completionTicket {
            do { try completionOutbox.acknowledge(recordID: id, ticket: ticket) } catch {
                Self.logger.error("Could not record workout delivery: \(error.localizedDescription)")
            }
        }
        if let data = parsed.workoutStateData {
            do {
                let state = try JSONDecoder().decode(WatchWorkoutState.self, from: data)
                activeWorkout = state.isActive ? state : nil
            } catch {
                Self.logger.error("Failed to decode workout state: \(error.localizedDescription, privacy: .public)")
            }
        }

        // Immediate rest time update from iPhone settings change
        if let restSeconds = parsed.globalRestSeconds,
           restSeconds.isFinite, (15...600).contains(restSeconds) {
            globalRestSeconds = restSeconds
        }
        if let weight = parsed.workoutBodyWeightKg, CalorieEstimationService.bodyWeightRange.contains(weight) {
            workoutBodyWeightKg = weight
        }

        // Theme from iPhone settings change
        if let themeRaw = parsed.appTheme, !themeRaw.isEmpty {
            updateSyncedTheme(themeRaw)
        }

        if let workoutUUIDString = parsed.deleteWorkoutUUID,
           let workoutUUID = UUID(uuidString: workoutUUIDString) {
            let now = Date()
            guard WatchDeleteRequestPolicy.shouldProcess(
                workoutUUID: workoutUUID,
                at: now,
                processedAtByWorkoutID: &deleteRequestProcessedAtByWorkoutID
            ) else {
                Self.logger.info("Ignored duplicated delete request for workout UUID: \(workoutUUIDString, privacy: .public)")
                return
            }

            Task {
                await deleteWorkoutFromHealthKit(uuid: workoutUUID)
            }
        } else if let workoutUUIDString = parsed.deleteWorkoutUUID, !workoutUUIDString.isEmpty {
            Self.logger.error("Ignored invalid deleteWorkoutUUID payload: \(workoutUUIDString, privacy: .public)")
        }

        // Handle bulk sync request from iPhone
        if let sinceTimestamp = parsed.requestBulkSyncSince {
            let since = Date(timeIntervalSince1970: sinceTimestamp)
            Task { await handleBulkSyncRequest(since: since) }
        }
    }

    private func handleBulkSyncRequest(since: Date) async {
        let now = Date()
        if let last = lastBulkSyncProcessedAt,
           now.timeIntervalSince(last) < Self.bulkSyncThrottleInterval {
            Self.logger.debug("[BulkSync] Throttled — last sync was \(Int(now.timeIntervalSince(last)))s ago")
            return
        }

        guard let container = registeredModelContainer else {
            Self.logger.error("[BulkSync] No ModelContainer registered")
            return
        }

        let context = ModelContext(container)
        var descriptor = FetchDescriptor<ExerciseRecord>(
            predicate: #Predicate { $0.date >= since },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        descriptor.fetchLimit = 100

        let records: [ExerciseRecord]
        do {
            records = try context.fetch(descriptor)
        } catch {
            Self.logger.error("[BulkSync] Failed to fetch records: \(error.localizedDescription, privacy: .public)")
            return
        }

        guard !records.isEmpty else {
            Self.logger.info("[BulkSync] No records found since \(since)")
            return
        }

        let updates: [WatchWorkoutUpdate] = records.compactMap { record in
            let update = WatchWorkoutRecordBuilder.makeUpdate(from: record)
            guard !update.completedSets.isEmpty || record.duration > 0 else { return nil }
            return update
        }

        guard !updates.isEmpty else { return }

        do {
            let data = try JSONEncoder().encode(updates)
            let message: [String: Any] = ["bulkWorkouts": data]
            WCSession.default.transferUserInfo(message)
            lastBulkSyncProcessedAt = now
            Self.logger.debug("[BulkSync] Sent \(updates.count) workouts to iPhone")
        } catch {
            Self.logger.error("[BulkSync] Failed to encode bulk workouts: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func handleParsedContext(_ parsed: ParsedWatchContext) {
        receiveRunningVoicePreference(parsed.runningVoicePreferenceData)
        receiveWeeklyWorkoutPlan(parsed.weeklyWorkoutPlanData)
        receiveFitnessMachineWorkout(parsed.fitnessMachineWorkoutData)
        expectedExerciseLibraryDigest = parsed.exerciseLibraryDigest
        if let data = parsed.exerciseLibraryData {
            let isFullSnapshot = parsed.exerciseLibraryDigest == nil
                || WatchExerciseLibraryTransferFile.digest(data) == parsed.exerciseLibraryDigest
            if isFullSnapshot {
                applyExerciseLibrary(data, digest: parsed.exerciseLibraryDigest)
            } else {
                // Compatibility snapshot: retain newer full notes if already applied.
                if appliedExerciseLibraryDigest != parsed.exerciseLibraryDigest, exerciseLibrary.isEmpty {
                    applyExerciseLibrary(data, digest: nil)
                }
                if let digest = parsed.exerciseLibraryDigest,
                   let pending = pendingExerciseLibraryFiles.removeValue(forKey: digest) {
                    applyExerciseLibrary(pending, digest: digest)
                    cachePendingExerciseLibrary(pending, digest: digest)
                }
                if appliedExerciseLibraryDigest != parsed.exerciseLibraryDigest {
                    syncStatus = .syncing
                    if let digest = parsed.exerciseLibraryDigest {
                        restoreExerciseLibraryFromCache(digest: digest)
                    }
                }
            }
        } else if let digest = parsed.exerciseLibraryDigest {
            if let pending = pendingExerciseLibraryFiles.removeValue(forKey: digest) {
                applyExerciseLibrary(pending, digest: digest)
                cachePendingExerciseLibrary(pending, digest: digest)
            }
            if appliedExerciseLibraryDigest != digest {
                syncStatus = .syncing
                restoreExerciseLibraryFromCache(digest: digest)
            }
        } else {
            if exerciseLibrary.isEmpty {
                syncStatus = WatchLibrarySyncRequestPolicy.statusWhenLibraryMissing(isReachable: isReachable)
                requestExerciseLibrarySyncIfNeeded(force: false)
            } else {
                syncStatus = .synced(Date())
            }
        }

        if let data = parsed.workoutTemplatesData {
            do {
                workoutTemplates = try JSONDecoder().decode([WatchWorkoutTemplateInfo].self, from: data)
                receivedTemplateSnapshot = true
            } catch {
                Self.logger.error("Failed to decode workout templates: \(error.localizedDescription, privacy: .public)")
            }
        } else if workoutTemplates.isEmpty {
            requestWorkoutTemplateSyncIfNeeded(force: false)
        }

        // Global rest time from iPhone settings
        if let restSeconds = parsed.globalRestSeconds,
           restSeconds.isFinite, (15...600).contains(restSeconds) {
            globalRestSeconds = restSeconds
        }
        if let weight = parsed.workoutBodyWeightKg, CalorieEstimationService.bodyWeightRange.contains(weight) {
            workoutBodyWeightKg = weight
        }

        // Theme from iPhone settings
        if let themeRaw = parsed.appTheme, !themeRaw.isEmpty {
            updateSyncedTheme(themeRaw)
        }
    }

    private func updateSyncedTheme(_ rawValue: String) {
        guard let theme = AppTheme.resolvedTheme(fromPersistedRawValue: rawValue) else { return }
        syncedThemeRawValue = theme.rawValue
        UserDefaults.standard.set(theme.rawValue, forKey: AppTheme.storageKey)
    }

    private func requestExerciseLibrarySyncIfNeeded(force: Bool) {
        guard WCSession.isSupported() else { return }

        let now = Date()
        guard WatchLibrarySyncRequestPolicy.shouldRequest(
            lastRequestAt: lastExerciseLibrarySyncRequestAt,
            now: now,
            force: force
        ) else {
            return
        }
        lastExerciseLibrarySyncRequestAt = now

        let payload: [String: Any] = ["requestExerciseLibrarySync": true]
        let session = WCSession.default
        var requested = false

        if session.isReachable,
           WatchLibrarySyncRequestPolicy.shouldUseInteractiveMessage(for: .exerciseLibrary) {
            session.sendMessage(
                payload,
                replyHandler: nil,
                errorHandler: Self.makeWCErrorHandler("Failed to request exercise library sync")
            )
            requested = true
        }

        if session.activationState == .activated {
            session.transferUserInfo(payload)
            requested = true
        }

        syncStatus = requested
            ? .syncing
            : WatchLibrarySyncRequestPolicy.statusWhenLibraryMissing(isReachable: false)
    }

    private func requestWorkoutTemplateSyncIfNeeded(force: Bool) {
        guard WCSession.isSupported() else { return }

        let now = Date()
        guard WatchLibrarySyncRequestPolicy.shouldRequest(
            lastRequestAt: lastWorkoutTemplateSyncRequestAt,
            now: now,
            force: force
        ) else {
            return
        }
        lastWorkoutTemplateSyncRequestAt = now

        let payload: [String: Any] = ["requestWorkoutTemplateSync": true]
        let session = WCSession.default

        if session.activationState == .activated {
            session.transferUserInfo(payload)
        }
    }

    private func deleteWorkoutFromHealthKit(uuid: UUID) async {
        let store = HKHealthStore()
        let predicate = HKQuery.predicateForObject(with: uuid)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)],
            sortDescriptors: [],
            limit: 1
        )

        do {
            let workouts = try await descriptor.result(for: store)
            guard let workout = workouts.first else { return }
            try await store.delete(workout)
        } catch {
            Self.logger.error("Watch workout delete failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}

// MARK: - Watch-only extensions

extension WatchExerciseInfo: Hashable {
    // Hashable uses id only to match Identifiable semantics (Correction Log #26)
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id
    }
}

/// Contains opaque IDs only. A late receipt must never acknowledge a newer edit.
@MainActor
struct WatchCompletionOutbox {
    private let directory: URL

    init(directory: URL = URL.applicationSupportDirectory.appending(path: "WatchWorkoutDelivery", directoryHint: .isDirectory)) {
        self.directory = directory
    }

    private var file: URL { directory.appending(path: "pending.json") }

    func pending() throws -> [String: String] {
        do {
            return try JSONDecoder().decode([String: String].self, from: Data(contentsOf: file))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return [:]
        }
    }

    private static let floorCorrectionPrefix = "floor-correction:"

    static func includesEffortEdit(ticket: String) -> Bool {
        !ticket.hasPrefix(floorCorrectionPrefix)
    }

    func enqueue(_ recordID: UUID, includesEffortEdit: Bool = true) throws {
        var entries = try pending()
        let key = recordID.uuidString
        let existingIncludesEffort = entries[key].map(Self.includesEffortEdit(ticket:)) ?? false
        let prefix = includesEffortEdit || existingIncludesEffort ? "" : Self.floorCorrectionPrefix
        entries[key] = prefix + UUID().uuidString
        try write(entries)
    }

    func acknowledge(recordID: String, ticket: String) throws {
        var entries = try pending()
        guard entries[recordID] == ticket else { return }
        entries.removeValue(forKey: recordID)
        try write(entries)
    }

    private func write(_ entries: [String: String]) throws {
        var destination = directory
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        var attributes = URLResourceValues()
        attributes.isExcludedFromBackup = true
        try destination.setResourceValues(attributes)
        try JSONEncoder().encode(entries).write(to: file, options: .atomic)
    }
}
