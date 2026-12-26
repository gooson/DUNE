import AVFoundation
import Foundation
import Observation
import SwiftData
@preconcurrency import WatchConnectivity

/// Manages WatchConnectivity session for syncing workout data with Apple Watch
@Observable
@MainActor
final class WatchSessionManager: NSObject {
    static let shared = WatchSessionManager()
    nonisolated private static func makeWCErrorHandler(_ message: String) -> @Sendable (Error) -> Void {
        { error in
            AppLogger.ui.error("\(message): \(error.localizedDescription)")
        }
    }

    private(set) var isReachable = false
    private(set) var isPaired = false
    private(set) var isWatchAppInstalled = false
    private(set) var isWatchWorkoutActive = false
    private(set) var watchWorkoutStartedAt: Date?
    /// Validated terminal signal for the current app process; never persisted as a workout.
    private(set) var latestEndedWorkout: WatchWorkoutSnapshot?
    private(set) var fitnessMachineReconnectRequest: WatchFitnessMachineReconnectRequest?
    private(set) var activeWatchWorkoutTemplateName: String?
    /// A Watch request is surfaced in the phone UI; it never starts camera capture by itself.
    private(set) var pendingFormCoachRequestAt: Date?

    func consumeFormCoachRequest() -> Bool {
        guard pendingFormCoachRequestAt != nil else { return false }
        pendingFormCoachRequestAt = nil
        return true
    }

    /// Latest workout data received from Watch
    private(set) var receivedWorkoutUpdate: WatchWorkoutUpdate?

    /// Latest daily posture summary received from Watch
    private(set) var receivedPostureSummary: DailyPostureSummary?

    /// Callback for when Watch sends a completed workout
    var onWorkoutReceived: ((WatchWorkoutUpdate, Bool) -> Bool)?

    /// Terminal state is independent of HealthKit mirroring and record synchronization.
    var onWorkoutEnded: ((WatchWorkoutSnapshot) -> Void)?
    private var workoutLifecycleOrdering = WatchWorkoutLifecycleOrdering()
    @ObservationIgnored private lazy var runningVoiceSpeaker = AVRunningVoiceSpeaker()
    @ObservationIgnored private var playingRunningVoiceID: UUID?
    @ObservationIgnored private var runningVoiceCancellations = WatchRunningVoiceCancellations()

    /// Serializes delegate message handling — cancel-before-spawn
    /// Last template snapshot pushed to Watch (used to respond to pull-requests).
    private var cachedWorkoutTemplates: [WatchWorkoutTemplateInfo]?
    /// Last exercise library snapshot pushed to Watch (used for cache fallback).
    private var cachedExerciseLibrary: [WatchExerciseInfo] = []
    /// Persistent source for watch re-sync requests after reinstall/background relaunch.
    private var registeredModelContainer: ModelContainer?
    @ObservationIgnored private var nextSetTask: Task<Void, Never>?
    /// Coalesces repeated refresh requests while a full rebuild is already running.
    private var exerciseLibrarySyncTask: Task<Void, Never>?
    private var exerciseLibrarySyncGeneration = 0
    /// Pending bulk sync date when Watch was unreachable at request time.
    private var pendingBulkSyncSince: Date?
    @ObservationIgnored private var cachedSeasonalMissionSnapshot: WatchSeasonalMissionSnapshot?
    @ObservationIgnored private var cachedCompetitionSnapshot: WatchCompetitionSnapshot?

    private override init() {
        super.init()
    }

    func activate() {
        WeeklyWorkoutPlanStore.shared.didChange = { [weak self] data in self?.transferWeeklyWorkoutPlan(data) }
        guard WCSession.isSupported() else {
            AppLogger.ui.info("WatchConnectivity not supported on this device")
            return
        }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    func updateRunningVoiceStyle(_ style: RunningVoiceStyle) {
        let preference = RunningVoicePreference.select(style)
        sendRunningVoicePreference(preference)
    }

    private func sendRunningVoicePreference(_ preference: RunningVoicePreference) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated,
              WCSession.default.isWatchAppInstalled, let data = preference.encoded() else { return }
        let session = WCSession.default
        let payload = [RunningVoicePreference.messageKey: data]
        if session.isReachable { session.sendMessage(payload, replyHandler: nil, errorHandler: nil) }
        do {
            var context = session.applicationContext
            context[RunningVoicePreference.messageKey] = data
            try writeApplicationContext(context, using: session)
        } catch {
            if !session.outstandingUserInfoTransfers.contains(where: {
                $0.userInfo[RunningVoicePreference.messageKey] as? Data == data
            }) {
                session.transferUserInfo(payload)
            }
            AppLogger.ui.error("Voice preference sync failed: \(error.localizedDescription)")
        }
    }

    private func receiveRunningVoicePreference(_ data: Data?) {
        guard let preference = RunningVoicePreference.decode(data) else { return }
        if RunningVoicePreference.apply(preference) { sendRunningVoicePreference(preference) }
    }

    private func playRunningVoice(_ cue: WatchRunningVoiceCue, onFinish: @escaping @MainActor () -> Void) -> Bool {
        let now = Date()
        guard !runningVoiceCancellations.contains(cue.id, at: now),
              playingRunningVoiceID == nil, cue.canPlay(at: now),
              AVAudioSession.sharedInstance().isOtherAudioPlaying else { return false }
        let started = runningVoiceSpeaker.play(
            cue.text, language: cue.language, volume: cue.volume, requiresHeadphones: true,
            recording: cue.recording
        ) { [weak self] in
            self?.playingRunningVoiceID = nil
            onFinish()
        }
        if started { playingRunningVoiceID = cue.id }
        return started
    }

    private func cancelRunningVoice(_ id: UUID) {
        runningVoiceCancellations.record(id, at: Date())
        guard playingRunningVoiceID == id else { return }
        runningVoiceSpeaker.stop(notifyCompletion: true)
    }

    /// Full snapshots are independently mergeable; data delivery survives disconnection.
    private func transferWeeklyWorkoutPlan(_ data: Data) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated,
              WCSession.default.isWatchAppInstalled else { return }
        let session = WCSession.default
        if data.count > 40_000 {
            let digest = WorkoutPlanTransferFile.digest(data)
            guard !session.outstandingFileTransfers.contains(where: { ($0.file.metadata?[WorkoutPlanTransferFile.metadataKey] as? String) == digest }) else { return }
            do {
                let file = try WorkoutPlanTransferFile.prepare(data, digest: digest)
                session.transferFile(file, metadata: [WorkoutPlanTransferFile.metadataKey: digest])
            } catch { AppLogger.data.error("Plan transfer pending: \(error.localizedDescription)") }
            return
        }
        do {
            var context = session.applicationContext
            context["weeklyWorkoutPlan"] = data
            try writeApplicationContext(context, using: session)
        } catch { AppLogger.data.error("Plan transfer pending: \(error.localizedDescription)") }
        // A context-size error must not prevent the independent durable data delivery.
        if !session.outstandingUserInfoTransfers.contains(where: { ($0.userInfo["weeklyWorkoutPlan"] as? Data) == data }) {
            session.transferUserInfo(["weeklyWorkoutPlan": data])
        }
    }

    private func receiveWeeklyWorkoutPlan(_ data: Data?) {
        guard let data else { return }
        do { try WeeklyWorkoutPlanStore.shared.merge(data) }
        catch { AppLogger.data.error("Could not save paired workout plan: \(error.localizedDescription)") }
    }

    func registerModelContainer(_ modelContainer: ModelContainer) {
        registeredModelContainer = modelContainer
    }

    /// Request Watch to re-send all recent workout records (bulk recovery).
    /// Only sends via sendMessage when Watch is reachable — no transferUserInfo fallback
    /// to prevent persistent queue buildup across iPhone app launches.
    /// - Returns: `true` if the request was sent, `false` if deferred or skipped.
    @discardableResult
    func requestWorkoutBulkSync(since: Date = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()) -> Bool {
        let session = WCSession.default
        guard session.activationState == .activated else {
            AppLogger.data.warning("[WatchSync] Session not activated for bulk sync request")
            return false
        }
        guard session.isReachable else {
            pendingBulkSyncSince = since
            AppLogger.data.debug("[WatchSync] Watch not reachable, deferring bulk sync request")
            return false
        }
        pendingBulkSyncSince = nil
        let sinceTimestamp = since.timeIntervalSince1970
        let message: [String: Any] = ["requestWorkoutBulkSync": sinceTimestamp]

        session.sendMessage(
            message,
            replyHandler: nil,
            errorHandler: Self.makeWCErrorHandler("Failed to send bulk sync request")
        )
        AppLogger.data.debug("[WatchSync] Requested bulk workout sync since \(since)")
        return true
    }

    /// Send current workout state to Watch for display
    func sendWorkoutState(_ state: WatchWorkoutState) {
        guard WCSession.default.isReachable else { return }

        do {
            let data = try JSONEncoder().encode(state)
            let message: [String: Any] = ["workoutState": data]
            WCSession.default.sendMessage(
                message,
                replyHandler: nil,
                errorHandler: Self.makeWCErrorHandler("Failed to send workout state to Watch")
            )
        } catch {
            AppLogger.ui.error("Failed to encode workout state: \(error.localizedDescription)")
        }
    }

    func sendFitnessMachineWorkout(_ workout: WatchFitnessMachineWorkout?, updateContext: Bool) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        let session = WCSession.default
        do {
            if let workout {
                let data = try JSONEncoder().encode(workout)
                if session.isReachable {
                    session.sendMessage([WatchFitnessMachineWorkout.messageKey: data], replyHandler: nil, errorHandler: nil)
                }
                if updateContext {
                    var context = session.applicationContext
                    context[WatchFitnessMachineWorkout.messageKey] = data
                    try writeApplicationContext(context, using: session)
                }
            } else if session.applicationContext[WatchFitnessMachineWorkout.messageKey] != nil {
                var context = session.applicationContext
                context.removeValue(forKey: WatchFitnessMachineWorkout.messageKey)
                try writeApplicationContext(context, using: session)
            }
        } catch {
            AppLogger.ui.error("Could not send equipment data: \(error.localizedDescription)")
        }
    }

    func consumeFitnessMachineReconnect(for startedAt: Date) -> Bool {
        guard let request = fitnessMachineReconnectRequest,
              WatchFitnessMachineWorkout.isSameSession(request.startedAt, startedAt) else { return false }
        fitnessMachineReconnectRequest = nil
        return true
    }

    private func loadCachedWatchContext() {
        let parsed = ParsedWatchIncomingContext(from: WCSession.default.receivedApplicationContext)
        handleDecodedContext(parsed)
    }

    /// Requests the Watch app to delete a specific HKWorkout UUID.
    /// Used as a fallback when iPhone-side HealthKit deletion fails.
    func requestWatchWorkoutDeletion(workoutUUID: String) {
        guard !workoutUUID.isEmpty else { return }
        guard WCSession.isSupported() else { return }

        let payload: [String: Any] = ["deleteWorkoutUUID": workoutUUID]
        let session = WCSession.default

        if session.isReachable {
            session.sendMessage(
                payload,
                replyHandler: nil,
                errorHandler: Self.makeWCErrorHandler("Failed to request watch workout deletion")
            )
        }

        // Queue background delivery when watch is not reachable.
        if session.activationState == .activated {
            session.transferUserInfo(payload)
        }
    }

    /// Send exercise library subset to Watch for offline use.
    /// Also includes global workout settings (rest time) in the same context.
    func transferExerciseLibrary(_ exercises: [WatchExerciseInfo]) {
        cachedExerciseLibrary = exercises
        guard WCSession.default.activationState == .activated else { return }

        do {
            let data = try JSONEncoder().encode(exercises)
            let digest = WatchExerciseLibraryTransferFile.digest(data)
            let session = WCSession.default
            if data.count > 40_000 {
                // Older Watch builds receive the note-free library when it fits.
                let compatibleData = try JSONEncoder().encode(exercises.map(\.withoutExerciseNote))
                if compatibleData.count <= 40_000 {
                    do {
                        try updateApplicationContext(exerciseLibraryData: compatibleData, exerciseLibraryDigest: digest)
                    } catch {
                        // Other context keys may make the combined payload too large.
                        try updateApplicationContext(exerciseLibraryDigest: digest)
                    }
                } else {
                    try updateApplicationContext(exerciseLibraryDigest: digest)
                }
                try queueExerciseLibraryFile(data, digest: digest, session: session)
            } else {
                do {
                    try updateApplicationContext(exerciseLibraryData: data, exerciseLibraryDigest: digest)
                } catch {
                    try updateApplicationContext(exerciseLibraryDigest: digest)
                    try queueExerciseLibraryFile(data, digest: digest, session: session)
                }
            }
        } catch {
            AppLogger.ui.error("Failed to transfer exercise library: \(error.localizedDescription)")
        }
    }

    private func queueExerciseLibraryFile(_ data: Data, digest: String, session: WCSession) throws {
        guard !session.outstandingFileTransfers.contains(where: {
            ($0.file.metadata?[WatchExerciseLibraryTransferFile.metadataKey] as? String) == digest
        }) else { return }
        let file = try WatchExerciseLibraryTransferFile.prepare(data, digest: digest)
        session.transferFile(file, metadata: [WatchExerciseLibraryTransferFile.metadataKey: digest])
    }

    /// Send workout templates to Watch so routines are available even when CloudKit sync is delayed/disabled.
    func transferWorkoutTemplates(_ templates: [WatchWorkoutTemplateInfo]) {
        cachedWorkoutTemplates = templates
        guard WCSession.default.activationState == .activated else { return }

        do {
            let data = try JSONEncoder().encode(templates)
            try updateApplicationContext(workoutTemplatesData: data)
        } catch {
            AppLogger.ui.error("Failed to transfer workout templates: \(error.localizedDescription)")
        }
    }

    /// Fetches latest templates from SwiftData and transfers them to Watch.
    func syncWorkoutTemplatesToWatch(using modelContext: ModelContext) {
        if let payload = Self.makeWorkoutTemplatePayload(using: modelContext) { transferWorkoutTemplates(payload) }
    }

    /// Fetches latest templates off the main actor and transfers them to Watch.
    func syncWorkoutTemplatesToWatch(using modelContainer: ModelContainer) {
        Task(priority: .utility) {
            let payload = await Self.makeWorkoutTemplatePayload(using: modelContainer)
            guard !Task.isCancelled, let payload else { return }
            transferWorkoutTemplates(payload)
        }
    }

    private nonisolated static func makeWorkoutTemplatePayload(using modelContainer: ModelContainer) async -> [WatchWorkoutTemplateInfo]? {
        let context = ModelContext(modelContainer)
        return makeWorkoutTemplatePayload(using: context)
    }

    private nonisolated static func makeWorkoutTemplatePayload(using modelContext: ModelContext) -> [WatchWorkoutTemplateInfo]? {
        let descriptor = FetchDescriptor<WorkoutTemplate>(
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )
        do {
            let templates = try modelContext.fetch(descriptor)
            let customExercises = (try? modelContext.fetch(FetchDescriptor<CustomExercise>())) ?? []
            let exerciseLibrary = ExerciseLibraryService.shared
            let customExercisesByID = Dictionary(
                customExercises.map { ("custom-\($0.id.uuidString)", $0) },
                uniquingKeysWith: { first, _ in first }
            )

            return templates.map { template in
                let entries = template.exerciseEntries.map { entry in
                    var hydratedEntry = entry
                    if let exercise = exerciseLibrary.exercise(byID: entry.exerciseDefinitionID) {
                        hydratedEntry.applyExerciseMetadata(from: exercise)
                    } else if let customExercise = customExercisesByID[entry.exerciseDefinitionID] {
                        hydratedEntry.applyExerciseMetadata(from: customExercise.toDefinition())
                    } else {
                        hydratedEntry.normalizeStoredMetadata()
                    }
                    return hydratedEntry
                }

                return WatchWorkoutTemplateInfo(
                    id: template.id,
                    name: template.name,
                    entries: entries,
                    updatedAt: template.updatedAt
                )
            }
        } catch {
            AppLogger.ui.error("Failed to fetch workout templates for Watch sync: \(error.localizedDescription)")
            return nil
        }
    }

    /// Send updated workout settings to Watch immediately (if reachable).
    /// Writes the latest values into the cached application context on the main actor.
    func syncWorkoutSettingsToWatch() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        let restSeconds = WorkoutSettingsStore.shared.restSeconds

        // Immediate message if reachable
        if WCSession.default.isReachable {
            let message: [String: Any] = [
                "globalRestSeconds": restSeconds,
                "workoutBodyWeightKg": WorkoutSettingsStore.shared.bodyWeightKg,
                "appTheme": currentThemeRawValue
            ]
            WCSession.default.sendMessage(
                message,
                replyHandler: nil,
                errorHandler: Self.makeWCErrorHandler("Failed to send workout settings")
            )
        }

        do {
            try updateApplicationContext()
        } catch {
            AppLogger.ui.error("Failed to update Watch workout settings: \(error.localizedDescription)")
        }
    }

    /// Refreshes preferred exercise snapshot from SwiftData, then syncs full exercise library.
    func syncExerciseLibraryToWatch(using modelContext: ModelContext) {
        exerciseLibrarySyncTask?.cancel()
        exerciseLibrarySyncGeneration += 1
        exerciseLibrarySyncTask = nil
        guard let payload = Self.makeExerciseLibraryPayload(using: modelContext) else { return }
        transferExerciseLibrary(payload)
    }

    /// Refreshes preferred exercise snapshot off the main actor, then syncs full exercise library.
    func syncExerciseLibraryToWatch(using modelContainer: ModelContainer) {
        exerciseLibrarySyncTask?.cancel()
        exerciseLibrarySyncGeneration += 1
        let syncGeneration = exerciseLibrarySyncGeneration
        let task = Task(priority: .utility) { [weak self] in
            let payload = await Self.makeExerciseLibraryPayload(using: modelContainer)
            await MainActor.run {
                guard let self else { return }
                guard self.exerciseLibrarySyncGeneration == syncGeneration else { return }
                self.exerciseLibrarySyncTask = nil
                guard let payload else { return }
                self.transferExerciseLibrary(payload)
            }
        }
        exerciseLibrarySyncTask = task
    }

    /// Refreshes only defaults/preference metadata and reuses cached usage stats.
    func syncExerciseLibraryDefaultsToWatch(using modelContext: ModelContext) {
        exerciseLibrarySyncTask?.cancel()
        exerciseLibrarySyncGeneration += 1
        exerciseLibrarySyncTask = nil
        transferExerciseLibrary(
            Self.makeExerciseLibraryDefaultsPayload(
                using: modelContext,
                existingPayload: cachedExerciseLibrary
            )
        )
    }

    func syncExerciseLibraryToWatch() {
        if cachedExerciseLibrary.isEmpty {
            if exerciseLibrarySyncTask != nil {
                return
            }
            if let registeredModelContainer {
                syncExerciseLibraryToWatch(using: registeredModelContainer)
                return
            }
            transferExerciseLibrary(Self.makeFallbackExerciseLibraryPayload())
            return
        }

        transferExerciseLibrary(cachedExerciseLibrary)
    }

    private nonisolated static func makeExerciseLibraryPayload(using modelContainer: ModelContainer) async -> [WatchExerciseInfo]? {
        let context = ModelContext(modelContainer)
        return makeExerciseLibraryPayload(using: context)
    }

    private nonisolated static func makeExerciseLibraryPayload(using modelContext: ModelContext) -> [WatchExerciseInfo]? {
        let defaultDescriptor = FetchDescriptor<ExerciseDefaultRecord>()
        let exerciseRecordDescriptor = FetchDescriptor<ExerciseRecord>()
        let noteDescriptor = FetchDescriptor<ExerciseNoteRecord>()

        do {
            let defaultRecords = try modelContext.fetch(defaultDescriptor)
            let exerciseRecords = try modelContext.fetch(exerciseRecordDescriptor)
            let noteRecords = try modelContext.fetch(noteDescriptor)
            return WatchExerciseLibraryPayloadBuilder.makePayload(
                definitions: ExerciseLibraryService.shared.allExercises(),
                defaultRecords: defaultRecords,
                exerciseRecords: exerciseRecords,
                noteRecords: noteRecords,
                library: ExerciseLibraryService.shared
            )
        } catch {
            AppLogger.ui.error("Failed to fetch exercise library metadata for Watch sync: \(error.localizedDescription)")
            return nil
        }
    }

    private nonisolated static func makeExerciseLibraryDefaultsPayload(
        using modelContext: ModelContext,
        existingPayload: [WatchExerciseInfo]
    ) -> [WatchExerciseInfo] {
        let defaultDescriptor = FetchDescriptor<ExerciseDefaultRecord>()

        do {
            let defaultRecords = try modelContext.fetch(defaultDescriptor)
            return WatchExerciseLibraryPayloadBuilder.makePayload(
                definitions: ExerciseLibraryService.shared.allExercises(),
                defaultRecords: defaultRecords,
                retaining: existingPayload,
                library: ExerciseLibraryService.shared
            )
        } catch {
            AppLogger.ui.error("Failed to fetch exercise defaults for Watch sync: \(error.localizedDescription)")
            return existingPayload.isEmpty ? makeFallbackExerciseLibraryPayload() : existingPayload
        }
    }

    private nonisolated static func makeFallbackExerciseLibraryPayload() -> [WatchExerciseInfo] {
        WatchExerciseLibraryPayloadBuilder.makePayload(
            definitions: ExerciseLibraryService.shared.allExercises(),
            defaultRecords: [],
            exerciseRecords: [],
            library: ExerciseLibraryService.shared
        )
    }

    private var currentThemeRawValue: String {
        let persistedRawValue = UserDefaults.standard.string(forKey: AppTheme.storageKey)
        if let normalized = AppTheme.normalizedRawValue(fromPersistedRawValue: persistedRawValue) {
            return normalized
        }
        if let persistedRawValue, !persistedRawValue.isEmpty {
            return persistedRawValue
        }
        return AppTheme.desertWarm.rawValue
    }

    func publishSeasonalMissionSnapshot(_ snapshot: WatchSeasonalMissionSnapshot) {
        guard snapshot.shouldReplace(cachedSeasonalMissionSnapshot) else { return }
        cachedSeasonalMissionSnapshot = snapshot
        flushSeasonalMissionSnapshot()
    }

    func publishCompetitionSnapshot(_ snapshot: WatchCompetitionSnapshot) {
        guard snapshot.shouldReplace(cachedCompetitionSnapshot) else { return }
        cachedCompetitionSnapshot = snapshot
        flushCompetitionSnapshot()
    }

    private func flushCompetitionSnapshot() {
        guard WCSession.isSupported(), let snapshot = cachedCompetitionSnapshot else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isWatchAppInstalled else { return }
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        do {
            let context = session.applicationContext
            guard context[WatchCompetitionSnapshot.contextKey] as? Data != data else { return }
            try writeApplicationContext(context, using: session)
        } catch {
            AppLogger.data.error("Could not publish competition snapshot")
            // A context-size or connectivity failure must not indefinitely retain a withdrawn score.
            if snapshot.record == nil, !session.outstandingUserInfoTransfers.contains(where: {
                $0.userInfo[WatchCompetitionSnapshot.contextKey] as? Data == data
            }) {
                session.transferUserInfo([WatchCompetitionSnapshot.contextKey: data])
            }
        }
    }

    private func writeApplicationContext(_ context: [String: Any], using session: WCSession) throws {
        var merged = context
        if let snapshot = cachedCompetitionSnapshot {
            merged[WatchCompetitionSnapshot.contextKey] = try JSONEncoder().encode(snapshot)
        }
        try session.updateApplicationContext(merged)
    }

    private func flushSeasonalMissionSnapshot() {
        guard WCSession.isSupported(), let snapshot = cachedSeasonalMissionSnapshot else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isWatchAppInstalled else { return }
        do {
            var context = session.applicationContext
            let data = try JSONEncoder().encode(snapshot)
            guard context[WatchSeasonalMissionSnapshot.contextKey] as? Data != data else { return }
            context[WatchSeasonalMissionSnapshot.contextKey] = data
            try writeApplicationContext(context, using: session)
        } catch {
            AppLogger.data.error("Could not publish Seasonal Mission snapshot")
        }
    }

    func publishIntakeSnapshot() {
        guard WCSession.isSupported(), let snapshot = IntakePhoneStore.shared.snapshot() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isWatchAppInstalled else { return }
        publishIntakeSnapshot(snapshot, using: session)
    }

    private func publishIntakeSnapshot(_ snapshot: IntakeSnapshot, using session: WCSession) {
        do {
            var context = session.applicationContext
            context[IntakeConnectivityKey.snapshot] = try JSONEncoder().encode(snapshot)
            try writeApplicationContext(context, using: session)
        } catch {
            AppLogger.data.error("Could not publish intake state")
        }
    }

    private func receiveIntakeCommand(_ data: Data, using session: WCSession) {
        guard IntakePhoneStore.shared.allowsConnectivity else { return }
        guard let command = try? JSONDecoder().decode(IntakeCommand.self, from: data) else { return }

        let snapshot: IntakeSnapshot?
        do {
            try IntakePhoneStore.shared.receive(command)
            snapshot = IntakePhoneStore.shared.snapshot()
        } catch {
            snapshot = nil
            AppLogger.data.error("Could not save a Watch intake operation")
        }

        guard session.activationState == .activated, session.isWatchAppInstalled else { return }
        let receipt = IntakeReceipt(commandID: command.id, snapshot: snapshot)
        if let data = try? JSONEncoder().encode(receipt) {
            session.transferUserInfo([IntakeConnectivityKey.receipt: data])
        }
        if let snapshot { publishIntakeSnapshot(snapshot, using: session) }
    }

    private func updateApplicationContext(
        exerciseLibraryData: Data? = nil,
        exerciseLibraryDigest: String? = nil,
        workoutTemplatesData: Data? = nil
    ) throws {
        var context = WCSession.default.applicationContext
        if let exerciseLibraryDigest {
            context["exerciseLibraryDigest"] = exerciseLibraryDigest
            context.removeValue(forKey: "exerciseLibrary")
        }
        if let exerciseLibraryData {
            context["exerciseLibrary"] = exerciseLibraryData
        }
        if let workoutTemplatesData {
            context["workoutTemplates"] = workoutTemplatesData
        }
        context["globalRestSeconds"] = WorkoutSettingsStore.shared.restSeconds
        context["workoutBodyWeightKg"] = WorkoutSettingsStore.shared.bodyWeightKg
        context["appTheme"] = currentThemeRawValue
        try writeApplicationContext(context, using: WCSession.default)
    }
}

// MARK: - WCSessionDelegate

extension WatchSessionManager: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, didReceive file: WCSessionFile) {
        guard let digest = file.metadata?[WorkoutPlanTransferFile.metadataKey] as? String else { return }
        // WC removes its temporary received file after this delegate call returns.
        do {
            let size = try file.fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size <= 1_000_000 else { return }
            let data = try Data(contentsOf: file.fileURL)
            guard WorkoutPlanTransferFile.digest(data) == digest else { return }
            Task { @MainActor in receiveWeeklyWorkoutPlan(data) }
        } catch { AppLogger.data.error("Plan transfer pending: \(error.localizedDescription)") }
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
        Task { @MainActor in
            isPaired = session.isPaired
            isWatchAppInstalled = session.isWatchAppInstalled
            if let error {
                AppLogger.ui.error("WCSession activation failed: \(error.localizedDescription)")
            }
            // Auto-sync exercise library to Watch on successful activation
            if activationState == .activated, session.isWatchAppInstalled {
                loadCachedWatchContext()
                if let preference = RunningVoicePreference.read() { sendRunningVoicePreference(preference) }
                publishIntakeSnapshot()
                flushSeasonalMissionSnapshot()
                flushCompetitionSnapshot()
                do { transferWeeklyWorkoutPlan(try WeeklyWorkoutPlanStore.shared.encodedPlan()) }
                catch { AppLogger.data.error("Could not encode workout plan: \(error.localizedDescription)") }
                if let registeredModelContainer {
                    syncExerciseLibraryToWatch(using: registeredModelContainer)
                } else {
                    syncExerciseLibraryToWatch()
                }
                if let registeredModelContainer {
                    syncWorkoutTemplatesToWatch(using: registeredModelContainer)
                } else if let cachedWorkoutTemplates {
                    transferWorkoutTemplates(cachedWorkoutTemplates)
                }
            }
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {
        // Required for iOS
    }

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        // Reactivate after deactivation (e.g., watch switch)
        session.activate()
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in
            isReachable = session.isReachable
            if session.isReachable {
                if let preference = RunningVoicePreference.read() { sendRunningVoicePreference(preference) }
                flushCompetitionSnapshot()
                do { transferWeeklyWorkoutPlan(try WeeklyWorkoutPlanStore.shared.encodedPlan()) }
                catch { AppLogger.data.error("Could not encode workout plan: \(error.localizedDescription)") }
                syncExerciseLibraryToWatch()
            }
            if session.isReachable, let since = pendingBulkSyncSince {
                requestWorkoutBulkSync(since: since)
            }
        }
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in
            isPaired = session.isPaired
            isWatchAppInstalled = session.isWatchAppInstalled
            if session.isWatchAppInstalled {
                flushCompetitionSnapshot()
                if let preference = RunningVoicePreference.read() { sendRunningVoicePreference(preference) }
            }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        if message[IntakeConnectivityKey.refresh] as? Bool == true {
            Task { @MainActor in publishIntakeSnapshot() }
            return
        }
        if let value = message[WatchRunningVoiceCue.cancelKey] as? String, let id = UUID(uuidString: value) {
            Task { @MainActor in cancelRunningVoice(id) }
            return
        }
        let messageCopy = ParsedWatchIncomingMessage(from: message)
        Task { @MainActor in
            handleDecodedMessage(messageCopy)
        }
    }

    nonisolated func session(
        _ session: WCSession,
        didReceiveMessage message: [String: Any],
        replyHandler: @escaping @Sendable ([String: Any]) -> Void
    ) {
        if let data = message[NextSetRequest.messageKey] as? Data {
            guard data.count <= 2048, let request = try? JSONDecoder().decode(NextSetRequest.self, from: data),
                  request.isValid else {
                replyHandler([:])
                return
            }
            Task { @MainActor in
                nextSetTask?.cancel()
                nextSetTask = Task { @MainActor in
                    let history = registeredModelContainer.map {
                        NextSetCoachService.history(for: request, in: $0.mainContext, before: watchWorkoutStartedAt ?? .now)
                    } ?? []
                    guard let reply = await NextSetCoachService.recommend(request, history: history),
                          let encoded = try? JSONEncoder().encode(reply) else {
                        replyHandler([:])
                        return
                    }
                    replyHandler([NextSetRequest.messageKey: encoded])
                }
            }
            return
        }
        if message["requestFormCoach"] as? Bool == true {
            Task { @MainActor in
                pendingFormCoachRequestAt = Date()
                replyHandler(["formCoachRequestReceived": true])
            }
            return
        }
        if let data = message[WatchRunningVoiceCue.messageKey] as? Data {
            let cue = data.count <= 2_048 ? try? JSONDecoder().decode(WatchRunningVoiceCue.self, from: data) : nil
            Task { @MainActor in
                if let cue, playRunningVoice(cue, onFinish: {
                    replyHandler([WatchRunningVoiceCue.acceptedKey: true])
                }) { return }
                replyHandler([WatchRunningVoiceCue.acceptedKey: false])
            }
            return
        }
        let messageCopy = ParsedWatchIncomingMessage(from: message)
        replyHandler(["status": "received"])
        Task { @MainActor in
            handleDecodedMessage(messageCopy)
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        if let data = userInfo[IntakeConnectivityKey.command] as? Data {
            Task { @MainActor in receiveIntakeCommand(data, using: session) }
            return
        }
        let messageCopy = ParsedWatchIncomingMessage(from: userInfo)
        Task { @MainActor in
            handleDecodedMessage(messageCopy)
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        let contextCopy = ParsedWatchIncomingContext(from: applicationContext)
        Task { @MainActor in
            handleDecodedContext(contextCopy)
        }
    }
}

// MARK: - Message Handling

extension WatchSessionManager {
    private func handleDecodedContext(_ context: ParsedWatchIncomingContext) {
        receiveRunningVoicePreference(context.runningVoicePreferenceData)
        receiveWeeklyWorkoutPlan(context.weeklyWorkoutPlanData)
        if let snapshot = context.watchWorkoutEndedSnapshot {
            if (latestEndedWorkout?.updatedAt ?? .distantPast) <= snapshot.updatedAt {
                latestEndedWorkout = snapshot
            }
            onWorkoutEnded?(snapshot)
        }
        if let isActive = context.watchWorkoutActive {
            guard workoutLifecycleOrdering.accept(context.watchWorkoutUpdatedAt) else { return }
            isWatchWorkoutActive = isActive
            watchWorkoutStartedAt = isActive ? context.watchWorkoutStartedAt : nil
            if let request = fitnessMachineReconnectRequest,
               watchWorkoutStartedAt.map({ WatchFitnessMachineWorkout.isSameSession(request.startedAt, $0) }) != true {
                fitnessMachineReconnectRequest = nil
            }
            if isActive {
                activeWatchWorkoutTemplateName = context.watchWorkoutTemplateName
            } else {
                activeWatchWorkoutTemplateName = nil
            }
            return
        }

        if let templateName = context.watchWorkoutTemplateName, !templateName.isEmpty {
            activeWatchWorkoutTemplateName = templateName
        }
    }

    private func handleDecodedMessage(_ message: ParsedWatchIncomingMessage) {
        handleDecodedContext(message.workoutContext)
        if let data = message.fitnessMachineReconnectData, data.count <= 256,
           let request = try? JSONDecoder().decode(WatchFitnessMachineReconnectRequest.self, from: data),
           let watchWorkoutStartedAt,
           WatchFitnessMachineWorkout.isSameSession(request.startedAt, watchWorkoutStartedAt) {
            fitnessMachineReconnectRequest = request
        }
        if message.requestExerciseLibrarySync {
            syncExerciseLibraryToWatch()
        }
        if message.requestWorkoutTemplateSync {
            if let registeredModelContainer {
                syncWorkoutTemplatesToWatch(using: registeredModelContainer)
            } else if let cachedWorkoutTemplates {
                transferWorkoutTemplates(cachedWorkoutTemplates)
            }
        }

        // Handle posture summary from Watch
        if let data = message.postureSummaryData {
            do {
                var summary = try JSONDecoder().decode(DailyPostureSummary.self, from: data)
                // Validate gait score range (0-100)
                if let score = summary.averageGaitScore, !(0...100).contains(score) {
                    summary = DailyPostureSummary(
                        sedentaryMinutes: summary.sedentaryMinutes,
                        walkingMinutes: summary.walkingMinutes,
                        averageGaitScore: nil,
                        stretchRemindersTriggered: summary.stretchRemindersTriggered,
                        date: summary.date,
                        isMonitoringEnabled: summary.isMonitoringEnabled
                    )
                }
                // Only accept if summary is from today
                if Calendar.current.isDateInToday(summary.date) {
                    receivedPostureSummary = summary
                }
            } catch {
                AppLogger.ui.error("Failed to decode posture summary: \(error.localizedDescription)")
            }
        }

        // Handle workout completion from Watch
        if let data = message.workoutCompleteData {
            do {
                var update = try JSONDecoder().decode(WatchWorkoutUpdate.self, from: data)
                update = update.validated()
                receivedWorkoutUpdate = update
                let includesEffort = message.completionTicket != nil && message.includesEffortEdit
                if onWorkoutReceived?(update, includesEffort) == true, let id = update.recordID,
                   let ticket = message.completionTicket {
                    WCSession.default.transferUserInfo(["completedRecordID": id.uuidString, "completionTicket": ticket])
                }
            } catch {
                AppLogger.ui.error("Failed to decode Watch workout: \(error.localizedDescription)")
            }
        }

        // Handle set completion from Watch
        if let data = message.setCompletedData {
            do {
                var update = try JSONDecoder().decode(WatchWorkoutUpdate.self, from: data)
                update = update.validated()
                receivedWorkoutUpdate = update
            } catch {
                AppLogger.ui.error("Failed to decode Watch set update: \(error.localizedDescription)")
            }
        }

        // Handle bulk workout sync from Watch (recovery)
        if let data = message.bulkWorkoutsData {
            do {
                let updates = try JSONDecoder().decode([WatchWorkoutUpdate].self, from: data)
                AppLogger.data.debug("[WatchSync] Received bulk sync: \(updates.count) workouts")
                for var update in updates {
                    update = update.validated()
                    _ = onWorkoutReceived?(update, false)
                }
            } catch {
                AppLogger.data.error("[WatchSync] Failed to decode bulk workouts: \(error.localizedDescription)")
            }
        }
    }
}

struct ParsedWatchIncomingMessage: Sendable {
    let workoutContext: ParsedWatchIncomingContext
    let completionTicket: String?
    let includesEffortEdit: Bool
    let workoutCompleteData: Data?
    let setCompletedData: Data?
    let postureSummaryData: Data?
    let bulkWorkoutsData: Data?
    let requestExerciseLibrarySync: Bool
    let requestWorkoutTemplateSync: Bool
    let fitnessMachineReconnectData: Data?
    var runningVoicePreferenceData: Data? { workoutContext.runningVoicePreferenceData }

    init(from message: [String: Any]) {
        workoutContext = ParsedWatchIncomingContext(from: message)
        completionTicket = message["completionTicket"] as? String
        includesEffortEdit = message["includesEffortEdit"] as? Bool ?? true
        workoutCompleteData = message["workoutComplete"] as? Data
        setCompletedData = message["setCompleted"] as? Data
        postureSummaryData = message["postureSummary"] as? Data
        bulkWorkoutsData = message["bulkWorkouts"] as? Data
        requestExerciseLibrarySync = (message["requestExerciseLibrarySync"] as? Bool) == true
        requestWorkoutTemplateSync = (message["requestWorkoutTemplateSync"] as? Bool) == true
        fitnessMachineReconnectData = message[WatchFitnessMachineWorkout.reconnectKey] as? Data
    }
}

struct ParsedWatchIncomingContext: Sendable {
    let weeklyWorkoutPlanData: Data?
    let watchWorkoutActive: Bool?
    let watchWorkoutTemplateName: String?
    let watchWorkoutEndedSnapshot: WatchWorkoutSnapshot?
    let watchWorkoutUpdatedAt: Date?
    let watchWorkoutStartedAt: Date?
    let runningVoicePreferenceData: Data?

    init(from context: [String: Any]) {
        weeklyWorkoutPlanData = context["weeklyWorkoutPlan"] as? Data
        runningVoicePreferenceData = context[RunningVoicePreference.messageKey] as? Data
        watchWorkoutActive = context["watchWorkoutActive"] as? Bool
        watchWorkoutTemplateName = context["watchWorkoutTemplateName"] as? String
        if let timestamp = context["watchWorkoutUpdatedAt"] as? Double,
           timestamp.isFinite, timestamp > 0 {
            watchWorkoutUpdatedAt = Date(timeIntervalSince1970: timestamp)
        } else {
            watchWorkoutUpdatedAt = nil
        }
        if let timestamp = context["watchWorkoutStartedAt"] as? Double, timestamp.isFinite, timestamp > 0 {
            watchWorkoutStartedAt = Date(timeIntervalSince1970: timestamp)
        } else {
            watchWorkoutStartedAt = nil
        }
        // Invalid or oversized lifecycle data must never dismiss an unrelated activity.
        if watchWorkoutActive == false,
           let data = context["watchWorkoutEndedSnapshot"] as? Data, data.count <= 4_096,
           let snapshot = try? JSONDecoder().decode(WatchWorkoutSnapshot.self, from: data),
           snapshot.isValid, snapshot.phase == .ended {
            watchWorkoutEndedSnapshot = snapshot
        } else {
            watchWorkoutEndedSnapshot = nil
        }
    }
}

// MARK: - Validation extensions

extension WatchWorkoutUpdate {
    /// Returns a copy with invalid heart rate samples and set data filtered out
    func validated() -> WatchWorkoutUpdate {
        var copy = self
        copy.heartRateSamples = heartRateSamples.filter(\.isValid)
        copy.completedSets = completedSets.filter(\.isValid)
        if let rpe = rpe, !(1...10).contains(rpe) {
            copy.rpe = nil
        }
        if let count = copy.plannedSetCount, !(1...1000).contains(count) {
            copy.plannedSetCount = nil
        }
        if let source = copy.effortSourceRaw, !["user", "setAverage"].contains(source) {
            copy.effortSourceRaw = nil
        }
        if let id = healthKitWorkoutID, id.isEmpty || UUID(uuidString: id) == nil {
            copy.healthKitWorkoutID = nil
        }
        return copy
    }
}

extension WatchSetData {
    var isValid: Bool {
        if let weight, !(0...500).contains(weight) { return false }
        if let reps, !(0...1000).contains(reps) { return false }
        if let duration, !(0...28800).contains(duration) { return false }
        if let restDuration, !(0...3600).contains(restDuration) { return false }
        if let rpe, RPELevel.validate(rpe) == nil { return false }
        if let plannedReps, !(1...1000).contains(plannedReps) { return false }
        return true
    }
}

extension WatchHeartRateSample {
    /// Valid physiological heart rate range (bpm)
    static let validRange: ClosedRange<Double> = 20...300

    var isValid: Bool {
        Self.validRange.contains(bpm)
    }
}
