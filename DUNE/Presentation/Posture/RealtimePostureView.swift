#if !os(visionOS)
import AVFoundation
import PhotosUI
import SwiftUI

/// Realtime posture analysis view with continuous skeleton + angle overlay.
struct RealtimePostureView: View {
    @State private var viewModel: RealtimePostureViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedVideo: PhotosPickerItem?
    @State private var importTask: Task<Void, Never>?
    @State private var isImporting = false
    @State private var showWatch = false
    @State private var showLibrary = false
    @State private var confirmDiscard = false
    @State private var closeAfterDiscard = false

    private var palette: ScoreHeroPalette { ScoreHeroPalette(theme: theme, colorScheme: colorScheme) }

    init() {
        #if DEBUG
        _viewModel = State(initialValue: RealtimePostureViewModel(videoService: FormCoachUITestFixture.videoService()))
        #else
        _viewModel = State(initialValue: RealtimePostureViewModel())
        #endif
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                // Camera preview
                if viewModel.isActive {
                    CameraPreviewView(
                        session: viewModel.captureSession,
                        captureDevice: viewModel.captureServiceDevice,
                        isMirrored: viewModel.cameraPosition == .front,
                        deviceOrientation: viewModel.deviceOrientation,
                        onPreviewRotationAngleChange: viewModel.updatePreviewRotationAngle
                    )
                    .ignoresSafeArea()
                } else if viewModel.cameraFailed && !viewModel.isAnalyzing && !isImporting && viewModel.report == nil {
                    cameraUnavailable
                }

                // Skeleton overlay (reuse existing BodyGuideOverlay)
                if viewModel.isActive, !viewModel.skeletonKeypoints.isEmpty {
                    BodyGuideOverlay(
                        captureType: .front,
                        guidanceState: viewModel.guidanceState,
                        skeletonKeypoints: viewModel.skeletonKeypoints,
                        sourceImageSize: viewModel.skeletonImageSize,
                        isFrontCamera: viewModel.cameraPosition == .front
                    )
                }

                // Angle overlay
                if viewModel.isActive, !viewModel.currentAngles.isEmpty {
                    AngleOverlay(
                        angles: viewModel.currentAngles,
                        keypoints: viewModel.skeletonKeypoints,
                        isFrontCamera: viewModel.cameraPosition == .front
                    )
                }

                // Score badge (top-left) + exercise mode button (top-right area)
                VStack {
                    HStack(spacing: DS.Spacing.sm) {
                        if let startedAt = viewModel.recordingStartedAt {
                            TimelineView(.periodic(from: startedAt, by: 1)) { context in
                                Label(Duration.seconds(max(0, context.date.timeIntervalSince(startedAt))).formatted(.time(pattern: .minuteSecond)), systemImage: "record.circle.fill")
                                    .font(.headline.monospacedDigit())
                                    .foregroundStyle(.red)
                                    .padding(DS.Spacing.sm)
                                    .background(.black.opacity(0.75), in: Capsule())
                            }
                        } else if viewModel.isActive {
                            RealtimeScoreBadge(
                                score: viewModel.smoothedScore,
                                is3DActive: viewModel.is3DActive
                            )
                        }
                        Spacer()
                        watchConnectionButton
                        exerciseModeButton
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                    Spacer()

                    // Form check overlay (when exercise selected)
                    if viewModel.isActive, let formState = viewModel.formState,
                       let exercise = viewModel.selectedExercise {
                        FormCheckOverlay(
                            formState: formState,
                            exerciseName: LocalizedStringKey(exercise.displayName)
                        )
                    }

                    // Guidance hint when no body detected
                    if viewModel.isActive, let hint = viewModel.guidanceState.primaryHint {
                        Text(hint.displayMessage)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.9))
                            .padding(.horizontal, 32)
                            .padding(.vertical, 8)
                            .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
                    }
                    cameraActions
                }
                if viewModel.isAnalyzing || isImporting || viewModel.analysisError != nil {
                    analysisOverlay
                }
            }
            .navigationTitle("Realtime Analysis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.black, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Close")) { requestClose() }
                        .accessibilityIdentifier("realtime-posture-close")
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if viewModel.isActive, viewModel.isFormMode {
                        Button {
                            viewModel.toggleVoiceCoaching()
                        } label: {
                            Image(systemName: viewModel.isVoiceCoachingEnabled ? "speaker.wave.2.fill" : "speaker.slash")
                                .foregroundStyle(.primary)
                        }
                        .accessibilityLabel(Text("Voice coaching"))
                        .accessibilityIdentifier("form-coach-voice")
                    }

                    Button {
                        viewModel.switchCamera()
                    } label: {
                        Image(systemName: "camera.rotate")
                            .foregroundStyle(.primary)
                    }
                    .accessibilityLabel(Text("Switch camera"))
                    .disabled(!viewModel.isActive || viewModel.isRecording || viewModel.isPreparingRecording)
                    .accessibilityIdentifier("form-coach-flip")
                }
            }
            .task {
                viewModel.updateDeviceOrientation(UIDevice.current.orientation)
                viewModel.start()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
                viewModel.updateDeviceOrientation(UIDevice.current.orientation)
            }
            .onDisappear {
                importTask?.cancel()
                viewModel.cancelWork(restartCamera: false)
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background {
                    if viewModel.isRecording || viewModel.isPreparingRecording || viewModel.isAnalyzing || isImporting {
                        importTask?.cancel()
                        viewModel.cancelWork(restartCamera: false)
                    } else {
                        // A completed, unsaved report remains available when the user returns.
                        viewModel.stop()
                    }
                } else if phase == .active, !showWatch, !showLibrary, viewModel.report == nil {
                    viewModel.start()
                }
            }
            .onChange(of: selectedVideo) { _, item in
                guard let item else { return }
                importVideo(item)
            }
            .sheet(isPresented: $viewModel.showExercisePicker) {
                ExercisePickerSheet(
                    exercises: ExerciseFormRule.allBuiltIn,
                    selectedExerciseID: viewModel.selectedExercise?.exerciseID,
                    onSelect: viewModel.selectExercise
                )
            }
            .sheet(item: $viewModel.report, onDismiss: viewModel.closeReport) { report in
                ExerciseFormReportView(report: report, videoURL: viewModel.videoURL)
                    .presentationSizing(.page)
            }
            .sheet(isPresented: $showLibrary, onDismiss: viewModel.start) {
                FormReportLibraryView()
            }
            .sheet(isPresented: $showWatch, onDismiss: viewModel.start) {
                watchSheet
            }
            .confirmationDialog(viewModel.isRecording || viewModel.isPreparingRecording ? Text("Discard this recording?") : Text("Cancel this analysis?"), isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button(role: .destructive) {
                    importTask?.cancel()
                    isImporting = false
                    viewModel.cancelWork(restartCamera: !closeAfterDiscard)
                    if closeAfterDiscard { dismiss() }
                } label: { viewModel.isRecording || viewModel.isPreparingRecording ? Text("Discard") : Text("Cancel Analysis") }
                Button("Continue", role: .cancel) { closeAfterDiscard = false }
            }
        }
    }

    private var cameraActions: some View {
        HStack(spacing: DS.Spacing.xl) {
            if viewModel.isRecording {
                Button {
                    closeAfterDiscard = false
                    confirmDiscard = true
                } label: { Self.cameraAction("Cancel", systemImage: "xmark") }
                    .accessibilityIdentifier("form-coach-cancel-recording")
            } else {
                PhotosPicker(selection: $selectedVideo, matching: .videos) {
                    Self.cameraAction("Album", systemImage: "photo.on.rectangle")
                }
                .accessibilityIdentifier("form-coach-album")
            }
            Button {
                if viewModel.isRecording { viewModel.finishRecording() }
                else { viewModel.beginRecording() }
            } label: {
                ZStack {
                    Circle().strokeBorder(.white, lineWidth: 3).frame(width: 66, height: 66)
                    RoundedRectangle(cornerRadius: viewModel.isRecording ? 7 : 26)
                        .fill(.red)
                        .frame(width: viewModel.isRecording ? 26 : 52, height: viewModel.isRecording ? 26 : 52)
                    if viewModel.isPreparingRecording { ProgressView().tint(.white) }
                }
            }
            .accessibilityLabel(viewModel.isRecording ? Text("Stop Recording") : Text("Record Set"))
            .accessibilityIdentifier(viewModel.isRecording ? "form-coach-stop" : "form-coach-record")
            .disabled(!viewModel.isActive || viewModel.isPreparingRecording || isImporting)
            Button {
                viewModel.stop()
                showLibrary = true
            } label: { Self.cameraAction("Reports", systemImage: "list.bullet.rectangle") }
            .accessibilityIdentifier("form-coach-library")
            .disabled(viewModel.isRecording || viewModel.isPreparingRecording)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: 320)
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.vertical, DS.Spacing.sm)
        .frame(maxWidth: .infinity)
        .background(.black.opacity(0.86))
        .disabled(viewModel.isAnalyzing || isImporting)
    }

    private nonisolated static func cameraAction(_ title: LocalizedStringKey, systemImage: String) -> some View {
        VStack(spacing: DS.Spacing.xs) {
            Image(systemName: systemImage).font(.title3)
            Text(title)
                .font(.caption)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 66)
        .contentShape(Rectangle())
    }

    private var watchConnectionButton: some View {
        Button {
            viewModel.stop()
            showWatch = true
        } label: {
            Image(systemName: "applewatch")
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.black.opacity(0.75), in: Circle())
                .overlay { Circle().strokeBorder(.white.opacity(0.2), lineWidth: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Apple Watch"))
        .accessibilityIdentifier("form-coach-watch")
        .disabled(viewModel.isRecording || viewModel.isPreparingRecording || viewModel.isAnalyzing || isImporting)
    }

    private var analysisOverlay: some View {
        VStack(spacing: DS.Spacing.lg) {
            if let error = viewModel.analysisError {
                Image(systemName: "exclamationmark.circle").font(.largeTitle)
                Text(error).font(.headline).multilineTextAlignment(.center)
                if viewModel.canRetryAnalysis {
                    Button("Try Again", action: viewModel.retryAnalysis)
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("form-coach-retry")
                }
            } else {
                Image(systemName: "figure.strengthtraining.traditional").font(.largeTitle)
                Text(isImporting ? "Opening video" : "Analyzing your set")
                    .font(.headline)
                    .accessibilityIdentifier("form-coach-analyzing")
                if isImporting { ProgressView() }
                else { ProgressView(value: viewModel.analysisProgress) }
            }
            Button("Cancel") {
                importTask?.cancel()
                isImporting = false
                viewModel.cancelWork()
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("form-coach-cancel-analysis")
        }
        .padding(DS.Spacing.xxl)
        .frame(maxWidth: 440)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: DS.Radius.xxl))
        .foregroundStyle(palette.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.8))
    }

    private var watchSheet: some View {
        NavigationStack {
            VStack(spacing: DS.Spacing.lg) {
                Image(systemName: "applewatch").font(.system(size: 60))
                    .foregroundStyle(theme.accentColor)
                Text(WatchSessionManager.shared.isReachable ? "Apple Watch connected" : "Open DUNE on Apple Watch")
                    .font(.title3.bold())
                    .multilineTextAlignment(.center)
                Text("Open the workout menu on Apple Watch and request Form Coach.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Continue on iPhone") { showWatch = false }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("form-coach-watch-continue")
            }
            .padding(DS.Spacing.xxl)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { DetailWaveBackground() }
            .navigationTitle("Apple Watch")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }

    private func importVideo(_ item: PhotosPickerItem) {
        importTask?.cancel()
        isImporting = true
        viewModel.stop()
        importTask = Task {
            defer { isImporting = false; selectedVideo = nil }
            do {
                guard let imported = try await item.loadTransferable(type: FormVideoImport.self) else {
                    viewModel.reportImportFailure()
                    return
                }
                if Task.isCancelled {
                    try? FileManager.default.removeItem(at: imported.url)
                    return
                }
                viewModel.analyzeVideo(imported.url)
            } catch is CancellationError { }
            catch { viewModel.reportImportFailure() }
        }
    }

    private func requestClose() {
        if viewModel.isRecording || viewModel.isPreparingRecording || viewModel.isAnalyzing || isImporting {
            closeAfterDiscard = true
            confirmDiscard = true
        } else { dismiss() }
    }

    private var cameraUnavailable: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack {
                    Spacer(minLength: 88)

                    VStack(spacing: DS.Spacing.xl) {
                        Image(systemName: "camera.fill")
                            .font(.largeTitle)
                            .foregroundStyle(palette.heroAccent)
                            .accessibilityHidden(true)

                        Text("Camera is not available")
                            .font(.headline)
                            .foregroundStyle(palette.ink)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("realtime-camera-unavailable")

                        Button("Try Again") {
                            viewModel.stop()
                            viewModel.start()
                        }
                        .buttonStyle(.borderedProminent)
                        .foregroundStyle(theme.prominentButtonForegroundColor(for: colorScheme))
                        .controlSize(.large)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("realtime-camera-retry")
                    }
                    .frame(maxWidth: .infinity)
                    .padding(DS.Spacing.xxl)
                    .background(palette.surface, in: RoundedRectangle(cornerRadius: DS.Radius.xxl))
                    .overlay {
                        RoundedRectangle(cornerRadius: DS.Radius.xxl)
                            .strokeBorder(palette.border, lineWidth: 1)
                    }
                    .frame(maxWidth: 460)

                    Spacer(minLength: DS.Spacing.xxl)
                }
                .padding(DS.Spacing.lg)
                .frame(maxWidth: .infinity)
                .frame(minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var exerciseModeButton: some View {
        Button {
            viewModel.showExercisePicker = true
        } label: {
            HStack(spacing: DS.Spacing.sm) {
                Image(systemName: viewModel.isFormMode ? "figure.strengthtraining.traditional" : "figure.stand")
                Text(LocalizedStringKey(viewModel.selectedExercise?.displayName ?? "Select Exercise"))
                    .font(.subheadline)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, DS.Spacing.md)
            .frame(minHeight: 44)
            .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: DS.Radius.lg))
        }
        .accessibilityIdentifier("realtime-exercise-picker-button")
        .accessibilityValue(viewModel.selectedExercise?.exerciseID ?? "general")
        .disabled(viewModel.isRecording || viewModel.isPreparingRecording || viewModel.isAnalyzing)
    }
}
#endif
