#if !os(visionOS)
import AVFoundation
import Foundation
import Observation
import UIKit

// MARK: - ViewModel

@Observable
@MainActor
final class RealtimePostureViewModel {

    // MARK: - State

    var isActive: Bool = false
    private(set) var cameraFailed = false
    var currentAngles: [RealtimeAngle] = []
    var smoothedScore: Int = 0
    var skeletonKeypoints: [(String, CGPoint)] = []
    var skeletonImageSize: CGSize = .zero
    var guidanceState = GuidanceState()
    var is3DActive: Bool = false
    var cameraPosition: CameraPosition = .front
    var deviceOrientation: UIDeviceOrientation = .portrait

    // Form check mode
    var selectedExercise: ExerciseFormRule?
    var formState: ExerciseFormState?
    var showExercisePicker: Bool = false
    var isFormMode: Bool { selectedExercise != nil }

    // Voice coaching
    var isVoiceCoachingEnabled: Bool = false

    private(set) var recordingStartedAt: Date?
    private(set) var isPreparingRecording = false
    private(set) var isAnalyzing = false
    private(set) var analysisProgress: Double = 0
    private(set) var videoURL: URL?
    var report: FormVideoReport?
    var analysisError: String?
    var isRecording: Bool { recordingStartedAt != nil }
    var canRetryAnalysis: Bool { videoURL != nil && !isAnalyzing }

    @ObservationIgnored private var operation: Task<Void, Never>?
    @ObservationIgnored private var operationID = UUID()
    @ObservationIgnored private var recordingURL: URL?
    @ObservationIgnored private var wantsCamera = false

    // MARK: - Dependencies

    private let captureService = PostureCaptureService()
    private let tracker: RealtimePoseTracker
    private let voiceCoach = FormVoiceCoach()
    private let videoService: ExerciseFormVideoService

    var captureSession: AVCaptureSession { captureService.captureSession }
    var captureServiceDevice: AVCaptureDevice? { captureService.currentDevice }

    // MARK: - Init

    init(videoService: ExerciseFormVideoService = ExerciseFormVideoService()) {
        self.videoService = videoService
        self.tracker = RealtimePoseTracker(captureService: captureService)
        captureService.enablesSetRecording = true
        captureService.onSetRecordingAutoFinished = { [weak self] in
            Task { @MainActor in self?.finishRecording() }
        }
    }

    // MARK: - Lifecycle

    func start() {
        wantsCamera = true
        guard !isActive, !isAnalyzing, !isPreparingRecording, report == nil, analysisError == nil else { return }
        cameraFailed = false
        do {
            let position: AVCaptureDevice.Position = cameraPosition == .front ? .front : .back
            try captureService.setupCamera(position: position)
            captureService.updateDeviceOrientation(deviceOrientation)

            // Setup guidance callbacks (same as capture mode)
            captureService.onFrameUpdate = { [weak self] state, _, imageSize in
                Task { @MainActor [weak self] in
                    self?.guidanceState = state
                    self?.skeletonImageSize = imageSize
                }
            }

            captureService.startSession()

            // Start dual pipeline
            tracker.onStateUpdate = { [weak self] state in
                Task { @MainActor [weak self] in
                    self?.applyState(state)
                }
            }
            tracker.start()
            isActive = true
        } catch {
            AppLogger.data.error("[RealtimePostureViewModel] Camera setup failed: \(error.localizedDescription)")
            isActive = false
            cameraFailed = true
        }
    }

    func stop() {
        wantsCamera = false
        tracker.stop()
        voiceCoach.stop()
        isVoiceCoachingEnabled = false
        captureService.onFrameUpdate = nil
        captureService.stopSession()
        isActive = false
    }

    func beginRecording() {
        guard isActive, !isRecording, !isPreparingRecording, !isAnalyzing else { return }
        let url = FormVideoImport.ownedTemporaryURL(extension: "mov")
        let id = UUID()
        operationID = id
        recordingURL = url
        isPreparingRecording = true
        analysisError = nil
        operation = Task { [weak self] in
            guard let self else { return }
            do {
                try await captureService.startSetRecording(to: url)
                guard operationID == id, !Task.isCancelled else { return }
                recordingStartedAt = .now
            } catch {
                guard operationID == id else { return }
                discardFile(url)
                recordingURL = nil
                analysisError = String(localized: "Could not record the set")
            }
            guard operationID == id else { return }
            isPreparingRecording = false
            operation = nil
        }
    }

    func finishRecording() {
        guard isRecording, !isPreparingRecording else { return }
        let id = UUID()
        operationID = id
        isPreparingRecording = true
        operation = Task { [weak self] in
            guard let self else { return }
            do {
                let url = try await captureService.finishSetRecording()
                guard operationID == id, !Task.isCancelled else {
                    discardFile(url)
                    return
                }
                recordingURL = nil
                recordingStartedAt = nil
                isPreparingRecording = false
                analyzeVideo(url)
            } catch {
                guard operationID == id else { return }
                discardFile(recordingURL)
                recordingURL = nil
                recordingStartedAt = nil
                isPreparingRecording = false
                analysisError = String(localized: "Could not finish the recording")
            }
        }
    }

    func analyzeVideo(_ url: URL) {
        guard !isAnalyzing, !isRecording else { discardFile(url); return }
        if videoURL != url { discardFile(videoURL) }
        videoURL = url
        report = nil
        analysisError = nil
        analysisProgress = 0
        isAnalyzing = true
        wantsCamera = false
        let exerciseID = selectedExercise?.exerciseID
        let id = UUID()
        operationID = id
        tracker.stop()
        voiceCoach.stop()
        isVoiceCoachingEnabled = false
        captureService.onFrameUpdate = nil
        isActive = false
        operation = Task { [weak self] in
            guard let self else { return }
            await captureService.stopSessionForAnalysis()
            do {
                try Task.checkCancellation()
                let sample = try await videoService.sample(url: url) { [weak self] progress in
                    Task { @MainActor in
                        guard let self, self.operationID == id else { return }
                        self.analysisProgress = progress
                    }
                }
                try Task.checkCancellation()
                let worker = Task.detached(priority: .userInitiated) {
                    ExerciseFormVideoAnalyzer().analyze(frames: sample.frames, duration: sample.duration, exerciseID: exerciseID)
                }
                let result = await withTaskCancellationHandler { await worker.value } onCancel: { worker.cancel() }
                guard operationID == id, !Task.isCancelled else { return }
                report = result
            } catch is CancellationError {
                // Cancellation is owned by cancelWork(), which restores camera state.
            } catch {
                guard operationID == id else { return }
                analysisError = String(localized: "Could not analyze the video")
            }
            guard operationID == id else { return }
            isAnalyzing = false
            operation = nil
        }
    }

    func retryAnalysis() {
        guard let videoURL, canRetryAnalysis else { return }
        analyzeVideo(videoURL)
    }

    func cancelWork(restartCamera: Bool = true) {
        wantsCamera = restartCamera
        operationID = UUID()
        operation?.cancel()
        operation = nil
        let hadRecording = recordingURL != nil || isRecording || isPreparingRecording
        let pendingRecording = recordingURL
        recordingStartedAt = nil
        recordingURL = nil
        isPreparingRecording = false
        isAnalyzing = false
        analysisError = nil
        report = nil
        discardFile(videoURL)
        videoURL = nil
        if hadRecording {
            isPreparingRecording = true
            let id = operationID
            Task { [weak self] in
                guard let self else { return }
                await captureService.cancelSetRecording()
                discardFile(pendingRecording)
                guard operationID == id else { return }
                isPreparingRecording = false
                if wantsCamera { start() } else { stop() }
            }
        } else if restartCamera {
            start()
        } else {
            stop()
        }
    }

    func closeReport() {
        report = nil
        discardFile(videoURL)
        videoURL = nil
        start()
    }

    func reportImportFailure() {
        analysisError = String(localized: "Could not open the video")
    }

    private func discardFile(_ url: URL?) {
        guard let url, FileManager.default.fileExists(atPath: url.path) else { return }
        do { try FileManager.default.removeItem(at: url) }
        catch { AppLogger.data.error("Could not remove temporary form video: \(error.localizedDescription, privacy: .private)") }
    }

    func switchCamera() {
        guard !isRecording, !isPreparingRecording, !isAnalyzing else { return }
        tracker.stop()
        cameraPosition = cameraPosition == .front ? .back : .front
        do {
            try captureService.switchCamera()
            tracker.start()
        } catch {
            AppLogger.data.error("[RealtimePostureViewModel] Camera switch failed: \(error.localizedDescription)")
            isActive = false
            cameraFailed = true
        }
    }

    func selectExercise(_ rule: ExerciseFormRule?) {
        selectedExercise = rule
        tracker.setExercise(rule)
        // Reset voice coaching on any exercise change (including switch between exercises)
        voiceCoach.setEnabled(false)
        isVoiceCoachingEnabled = false
    }

    func toggleVoiceCoaching() {
        isVoiceCoachingEnabled.toggle()
        voiceCoach.setEnabled(isVoiceCoachingEnabled)
    }

    func updateDeviceOrientation(_ orientation: UIDeviceOrientation) {
        guard orientation.isValidInterfaceOrientation else { return }
        deviceOrientation = orientation
        captureService.updateDeviceOrientation(orientation)
    }

    func updatePreviewRotationAngle(_ angle: CGFloat) {
        captureService.updatePreviewRotationAngle(angle)
    }

    // MARK: - State Application

    private func applyState(_ state: RealtimePoseState) {
        currentAngles = state.currentAngles
        smoothedScore = state.smoothedScore
        skeletonKeypoints = state.skeletonKeypoints
        is3DActive = state.is3DActive
        formState = state.formState

        // Feed form state to voice coach (guard isEnabled to avoid struct copy on every frame)
        if voiceCoach.isEnabled, let formState = state.formState, let rule = selectedExercise {
            voiceCoach.processFormState(formState, rule: rule)
        }
    }
}

private extension UIDeviceOrientation {
    var isValidInterfaceOrientation: Bool {
        switch self {
        case .portrait, .portraitUpsideDown, .landscapeLeft, .landscapeRight:
            return true
        default:
            return false
        }
    }
}
#endif
