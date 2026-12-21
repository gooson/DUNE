#if !os(visionOS)
import AVFoundation
import SwiftData
import SwiftUI

/// A report is always rendered from the decoded observations, including after reopening.
struct ExerciseFormReportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var report: FormVideoReport
    @State private var saved: SavedExerciseFormReport?
    @State private var previous: SavedExerciseFormReport?
    @State private var videoURL: URL?
    @State private var showSave = false
    @State private var showCalibration = false
    @State private var showDelete = false
    @State private var calibrationProgress: Double?
    @State private var calibrationTask: Task<Void, Never>?
    @State private var calibrationJobID = UUID()
    @State private var isCommittingCalibration = false
    @State private var message: String?

    init(report: FormVideoReport, videoURL: URL?) {
        _report = State(initialValue: report)
        _videoURL = State(initialValue: videoURL)
        _saved = State(initialValue: nil)
    }

    init(saved: SavedExerciseFormReport) {
        _report = State(initialValue: saved.report)
        _saved = State(initialValue: saved)
        _videoURL = State(initialValue: ExerciseFormReportStore.shared.videoURL(for: saved))
    }

    private enum Destination: Hashable {
        case replay(Int), barbell, comparison
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                    titleSection
                    summary
                    if let suggestion = report.suggestedExerciseID, suggestion != report.exerciseID, saved == nil {
                        StandardCard {
                            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                                Label("Possible exercise variation", systemImage: "figure.strengthtraining.traditional")
                                    .font(.headline)
                                Text(formExerciseName(suggestion)).font(.title3.bold())
                                Button("Use this exercise") { chooseExercise(suggestion) }
                                    .buttonStyle(.bordered)
                                    .accessibilityIdentifier("form-report-suggested-exercise")
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    repeatSection
                    coachingSection
                    NavigationLink(value: Destination.barbell) {
                        navigationRow("Barbell path and speed", icon: "point.topleft.down.to.point.bottomright.curvepath", detail: report.meanAscentVelocity.map { formNumber($0, digits: 2) + " m/s" })
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("form-report-barbell")
                    NavigationLink(value: Destination.comparison) {
                        navigationRow("Previous analysis", icon: "chart.line.uptrend.xyaxis", detail: previous.map { $0.report.createdAt.formatted(date: .abbreviated, time: .omitted) })
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("form-report-compare")
                    measurementSection
                }
                .padding(DS.Spacing.lg)
                .frame(maxWidth: 820)
                .frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("form-report-summary")
            .background { DetailWaveBackground() }
            .navigationTitle("Set Analysis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                if saved != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(role: .destructive) { showDelete = true } label: { Image(systemName: "trash") }
                            .accessibilityLabel("Delete analysis")
                            .accessibilityIdentifier("form-report-delete")
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if saved == nil {
                    Button { showSave = true } label: {
                        Label("Save Analysis", systemImage: "square.and.arrow.down")
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(.borderedProminent)
                    .padding(.horizontal, DS.Spacing.lg)
                    .padding(.vertical, DS.Spacing.sm)
                    .background(.regularMaterial)
                    .accessibilityIdentifier("form-report-save")
                } else {
                    HStack {
                        Label("Analysis saved on this device", systemImage: "checkmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("form-report-saved")
                        Spacer()
                        Button("Done") { dismiss() }.buttonStyle(.borderedProminent)
                            .accessibilityIdentifier("form-report-done")
                    }
                    .padding(DS.Spacing.lg)
                    .background(.regularMaterial)
                }
            }
            .navigationDestination(for: Destination.self) { destination in
                switch destination {
                case .replay(let number):
                    FormRepReplayView(report: report, videoURL: videoURL, initialRep: number)
                case .barbell: barbellDetail
                case .comparison: comparisonDetail
                }
            }
            .sheet(isPresented: $showSave) {
                FormReportLinkSheet(report: report, videoURL: videoURL) { result in
                    saved = result
                    videoURL = ExerciseFormReportStore.shared.videoURL(for: result)
                    showSave = false
                }
            }
            .sheet(isPresented: $showCalibration) {
                if let videoURL {
                    FormBarbellCalibrationSheet(videoURL: videoURL) { calibration in
                        showCalibration = false
                        calibrate(calibration, url: videoURL)
                    }
                }
            }
            .confirmationDialog("Delete this analysis?", isPresented: $showDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { deleteReport() }
                Button("Cancel", role: .cancel) { }
            }
            .alert("Form Analysis", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK") { message = nil }
            } message: { Text(message ?? "") }
            .task(id: report.exerciseID) { previous = await ExerciseFormReportStore.shared.previousAsync(exerciseID: report.exerciseID, excluding: report.id) }
        }
        .onDisappear { calibrationTask?.cancel() }
    }

    private var titleSection: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text(report.createdAt.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                Text(formExerciseName(report.exerciseID)).font(.title2.bold()).accessibilityIdentifier("form-report-exercise")
            }
            Spacer()
            if saved == nil {
                Menu {
                    ForEach(ExerciseFormRule.allBuiltIn) { rule in
                        Button(LocalizedStringKey(rule.displayName)) { chooseExercise(rule.exerciseID) }
                            .accessibilityIdentifier("form-report-exercise-\(rule.exerciseID)")
                    }
                } label: {
                    Image(systemName: "pencil.circle.fill").font(.title)
                }
                .accessibilityLabel("Change exercise")
                .accessibilityIdentifier("form-report-change-exercise")
            }
        }
    }

    private var summary: some View {
        HeroCard(tintColor: theme.accentColor) {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.md))
                    : AnyLayout(HStackLayout(alignment: .center, spacing: DS.Spacing.lg))
                layout {
                    scoreRing
                    scoreText.frame(maxWidth: .infinity, alignment: .leading)
                }
                Divider()
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: DS.Spacing.lg) { summaryValues }
                    VStack(alignment: .leading, spacing: DS.Spacing.md) { summaryValues }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var scoreRing: some View {
        ZStack {
            Circle().stroke(theme.accentColor.opacity(0.15), lineWidth: 9)
            if let score = report.averageScore {
                Circle().trim(from: 0, to: CGFloat(score) / 100)
                    .stroke(theme.accentColor, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            Text(report.averageScore.map(String.init) ?? "—")
                .font(DS.Typography.heroScore).monospacedDigit()
                .accessibilityIdentifier("form-report-score")
        }
        .frame(width: 104, height: 104)
    }

    private var scoreText: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text("Average Form Score").font(.subheadline).foregroundStyle(.secondary)
            if report.repetitions.isEmpty {
                Text("No complete repetitions detected").font(.headline)
            } else if report.averageScore == nil {
                Text("More visible joints are needed").font(.headline)
            } else {
                Text("Review your repetitions").font(.headline)
            }
            let scored = report.repetitions.filter { $0.score != nil }.count
            if scored < report.repetitions.count {
                Text("Scored repetitions: \(scored) / \(report.repetitions.count)").font(.caption).foregroundStyle(.secondary)
            }
            Text("Video-based estimates").font(.caption).foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var summaryValues: some View {
        metric("Repetitions", value: report.repetitions.count.formattedWithSeparator, id: "form-report-reps")
        metric("Average ascent speed", value: report.meanAscentVelocity.map { formNumber($0, digits: 2) + " m/s" } ?? "—", id: "form-report-velocity")
        let lowering = report.repetitions.compactMap(\.loweringDuration)
        metric("Lowering time", value: lowering.isEmpty ? "—" : formNumber(lowering.reduce(0, +) / Double(lowering.count)) + " s")
    }

    private var repeatSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            Text("Repetition Replay").font(DS.Typography.sectionTitle)
            if report.repetitions.isEmpty {
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        Image(systemName: "figure.strengthtraining.traditional").foregroundStyle(theme.accentColor)
                        Text("The video may lack a full movement or visible joints.")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: DS.Spacing.sm)], spacing: DS.Spacing.sm) {
                    ForEach(report.repetitions) { repetition in
                        NavigationLink(value: Destination.replay(repetition.number)) {
                            repCard(repetition)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("form-report-rep-\(repetition.number)")
                    }
                }
            }
        }
    }

    private func repCard(_ rep: FormVideoRep) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text("Rep \(rep.number)").font(.caption).foregroundStyle(.secondary)
            GeometryReader { proxy in
                Capsule().fill(theme.accentColor.opacity(0.12))
                    .overlay(alignment: .leading) {
                        Capsule().fill(theme.accentColor).frame(width: proxy.size.width * CGFloat(rep.score ?? 0) / 100)
                    }
            }
            .frame(height: 5)
            Text(rep.score.map(String.init) ?? "—").font(.title2.bold().monospacedDigit())
            Text(rep.loweringDuration.map { formNumber($0) + " s" } ?? "—").font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
    }

    @ViewBuilder private var coachingSection: some View {
        if let rep = report.repetitions.first(where: { $0.checkpoints.contains { $0.status == .warning || $0.status == .caution } }),
           let checkpoint = rep.checkpoints.first(where: { $0.status == .warning || $0.status == .caution }) {
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    Label("Next set", systemImage: "figure.strengthtraining.traditional").font(.headline).foregroundStyle(theme.accentColor)
                    Text("Rep \(rep.number)").font(.caption).foregroundStyle(.secondary)
                    Text(LocalizedStringKey(checkpoint.name)).font(.headline)
                    if let rule = ExerciseFormRule.allBuiltIn.first(where: { $0.exerciseID == report.exerciseID }),
                       let cue = rule.checkpoints.first(where: { $0.name == checkpoint.name })?.coachingCue, !cue.isEmpty {
                        Text(LocalizedStringKey(cue))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var measurementSection: some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Text("Measurement Details").font(.headline)
                Text("Frames with detected joints: \(report.detectedFrameCount) / \(report.frames.count)")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .accessibilityIdentifier("form-report-coverage")
                Text("Angles and movement are estimated from the video. Occluded joints may be unavailable.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func navigationRow(_ title: LocalizedStringKey, icon: String, detail: String?) -> some View {
        StandardCard {
            HStack {
                Image(systemName: icon).foregroundStyle(theme.accentColor).font(.title2)
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text(title).font(.headline)
                    if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .contentShape(Rectangle())
    }

    private var barbellDetail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                if !report.frames.compactMap(\.barbellCenter).isEmpty {
                    FormBarbellTraceView(frames: report.frames)
                        .frame(height: 280)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
                }
                HeroCard(tintColor: theme.accentColor) {
                    VStack(alignment: .leading, spacing: DS.Spacing.md) {
                        metric("Average ascent speed", value: report.meanAscentVelocity.map { formNumber($0, digits: 2) + " m/s" } ?? "—")
                        metric("Peak speed decrease", value: report.peakVelocityLossPercent.map { formNumber($0, digits: 0) + "%" } ?? "—")
                        Text(report.meanAscentVelocity == nil ? "Speed is unavailable without a tracked and calibrated barbell." : "Speed is an estimate in the video plane.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if videoURL != nil {
                    Button("Calibrate Barbell") { showCalibration = true }
                        .buttonStyle(.borderedProminent)
                        .disabled(calibrationProgress != nil)
                        .accessibilityIdentifier("form-report-calibrate")
                }
                if let calibrationProgress {
                    ProgressView(value: calibrationProgress)
                    Button("Cancel") { calibrationJobID = UUID(); calibrationTask?.cancel(); self.calibrationProgress = nil }
                        .buttonStyle(.bordered)
                        .disabled(isCommittingCalibration)
                        .accessibilityIdentifier("form-report-cancel-calibration")
                }
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
        }
        .background { DetailWaveBackground() }
        .navigationTitle("Barbell Path")
        .accessibilityIdentifier("form-report-path")
    }

    private var comparisonDetail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                if let prior = previous?.report {
                    StandardCard {
                        VStack(alignment: .leading, spacing: DS.Spacing.md) {
                            Text(prior.createdAt.formatted(date: .abbreviated, time: .omitted)).foregroundStyle(.secondary)
                            Text("Comparing saved analyses of this exercise.").font(.caption).foregroundStyle(.secondary)
                            comparisonRow("Average Form Score", prior: prior.averageScore.map(String.init), current: report.averageScore.map(String.init))
                            Divider()
                            comparisonRow("Repetitions", prior: prior.repetitions.count.formattedWithSeparator, current: report.repetitions.count.formattedWithSeparator)
                            Divider()
                            comparisonRow("Average ascent speed", prior: prior.meanAscentVelocity.map { formNumber($0, digits: 2) + " m/s" }, current: report.meanAscentVelocity.map { formNumber($0, digits: 2) + " m/s" })
                        }
                    }
                } else {
                    ContentUnavailableView("No previous set", systemImage: "chart.line.uptrend.xyaxis", description: Text("Save an analysis of this exercise to compare future sets."))
                }
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Previous Set")
        .background { DetailWaveBackground() }
        .accessibilityIdentifier("form-report-comparison")
    }

    private func comparisonRow(_ title: LocalizedStringKey, prior: String?, current: String?) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text(title).font(.headline)
            HStack { metric("Previous", value: prior ?? "—"); Image(systemName: "arrow.right").foregroundStyle(.secondary); metric("Current", value: current ?? "—") }
        }
    }

    private func metric(_ title: LocalizedStringKey, value: String, id: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text(value).font(.headline.monospacedDigit())
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(value == "—" ? Text("Unable to measure") : Text(value))
        .accessibilityIdentifier(id ?? "")
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func chooseExercise(_ exerciseID: String) {
        report = ExerciseFormVideoAnalyzer().analyze(frames: report.frames, duration: report.duration, exerciseID: exerciseID,
                                                     calibration: report.calibration, id: report.id, createdAt: report.createdAt)
    }

    private func calibrate(_ calibration: FormBarbellCalibration, url: URL) {
        calibrationTask?.cancel()
        calibrationProgress = 0
        let jobID = UUID()
        calibrationJobID = jobID
        let original = report
        calibrationTask = Task {
            do {
                let sample = try await ExerciseFormVideoService().sample(url: url, calibration: calibration) { progress in
                    Task { @MainActor in
                        if calibrationJobID == jobID { calibrationProgress = progress }
                    }
                }
                try Task.checkCancellation()
                let worker = Task.detached(priority: .userInitiated) {
                    ExerciseFormVideoAnalyzer().analyze(frames: sample.frames, duration: sample.duration,
                        exerciseID: original.exerciseID, calibration: calibration, id: original.id, createdAt: original.createdAt)
                }
                let updated = await withTaskCancellationHandler { await worker.value } onCancel: { worker.cancel() }
                try Task.checkCancellation()
                guard calibrationJobID == jobID else { return }
                if saved != nil {
                    isCommittingCalibration = true
                    let stored = try await ExerciseFormReportStore.shared.replaceAnalysisAsync(updated)
                    guard calibrationJobID == jobID, !Task.isCancelled else { return }
                    saved = stored
                }
                report = updated
            } catch is CancellationError { }
            catch { if calibrationJobID == jobID { message = String(localized: "Could not track the barbell. Try a clearer starting frame.") } }
            if calibrationJobID == jobID { calibrationProgress = nil; isCommittingCalibration = false }
        }
    }

    private func deleteReport() {
        guard let saved else { return }
        do { try ExerciseFormReportStore.shared.delete(id: saved.id); dismiss() }
        catch { message = String(localized: "Could not delete the analysis") }
    }
}

struct FormReportLibraryView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var records: [ExerciseRecord]
    @State private var reports: [SavedExerciseFormReport] = []
    @State private var selection: SavedExerciseFormReport?

    var body: some View {
        NavigationStack {
            List {
                if reports.isEmpty {
                    ContentUnavailableView("No form analyses saved", systemImage: "figure.strengthtraining.traditional")
                }
                ForEach(reports) { saved in
                    Button { selection = saved } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                Text(formExerciseName(saved.report.exerciseID)).font(.headline)
                                Text(saved.report.createdAt.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                                if let recordID = saved.recordID {
                                    if let record = records.first(where: { $0.id == recordID }) {
                                        Text(record.exerciseType).font(.caption).foregroundStyle(.secondary)
                                        if let set = record.completedSets.first(where: { $0.id == saved.setID }) {
                                            Text("Set \(set.setNumber)").font(.caption).foregroundStyle(.secondary)
                                        }
                                    } else { Text("Linked workout unavailable").font(.caption).foregroundStyle(.secondary) }
                                }
                                Label(saved.hasVideo ? "Video retained" : "Analysis only", systemImage: saved.hasVideo ? "film" : "doc.text")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(saved.report.averageScore.map(String.init) ?? "—").font(.title2.bold().monospacedDigit())
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("form-library-report-\(saved.id.uuidString)")
                }
            }
            .accessibilityIdentifier("form-coach-report-library")
            .navigationTitle("Form Analysis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .task { await reload() }
            .sheet(item: $selection, onDismiss: { Task { await reload() } }) { saved in
                ExerciseFormReportView(saved: saved).presentationSizing(.page)
            }
        }
    }

    private func reload() async { reports = await ExerciseFormReportStore.shared.listAsync() }
}

private struct FormReportLinkSheet: View {
    let report: FormVideoReport
    let videoURL: URL?
    let onSaved: (SavedExerciseFormReport) -> Void
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \ExerciseRecord.date, order: .reverse) private var records: [ExerciseRecord]
    @State private var recordID: UUID?
    @State private var setID: UUID?
    @State private var keepVideo = true
    @State private var errorMessage: String?
    @State private var isSaving = false
    private var selectedRecord: ExerciseRecord? { records.first { $0.id == recordID } }
    private var compatibleRecords: [ExerciseRecord] {
        records.filter { !$0.completedSets.isEmpty && isCompatible($0) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Connect to Workout") {
                    Picker("Workout Record", selection: $recordID) {
                        Text("Analysis only").tag(Optional<UUID>.none)
                        ForEach(compatibleRecords) { record in
                            Text("\(record.exerciseType) · \(record.date.formatted(date: .abbreviated, time: .omitted))")
                                .tag(Optional(record.id))
                        }
                    }
                    .accessibilityIdentifier("form-link-record")
                    .onChange(of: recordID) { _, _ in setID = nil }
                    if compatibleRecords.isEmpty {
                        Text("No matching workout records").font(.footnote).foregroundStyle(.secondary)
                    }
                    if let selectedRecord {
                        Picker("Set", selection: $setID) {
                            Text("Entire workout").tag(Optional<UUID>.none)
                            ForEach(selectedRecord.completedSets) { set in
                                Text("Set \(set.setNumber)").tag(Optional(set.id))
                            }
                        }
                        .accessibilityIdentifier("form-link-set")
                    }
                }
                if videoURL != nil {
                    Section {
                        Toggle("Keep video on this device", isOn: $keepVideo)
                            .accessibilityIdentifier("form-link-keep-video")
                    } footer: { Text("You can keep the analysis without storing the video.") }
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(.secondary) }
            }
            .navigationTitle("Save Analysis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .accessibilityIdentifier("form-link-save")
                        .disabled(isSaving)
                }
            }
            .interactiveDismissDisabled(isSaving)
            .disabled(isSaving)
        }
    }

    private func save() {
        guard !isSaving else { return }
        guard recordID == nil || selectedRecord.map(isCompatible) == true,
              setID == nil || selectedRecord?.completedSets.contains(where: { $0.id == setID }) == true else {
            errorMessage = String(localized: "Choose an available workout set.")
            return
        }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                let saved = try await ExerciseFormReportStore.shared.saveAsync(report: report, videoURL: keepVideo ? videoURL : nil, recordID: recordID, setID: setID)
                onSaved(saved)
            } catch { errorMessage = String(localized: "Could not save the analysis") }
        }
    }

    private func isCompatible(_ record: ExerciseRecord) -> Bool {
        FormWorkoutLinkPolicy.matches(exerciseID: report.exerciseID, definitionID: record.exerciseDefinitionID,
                                      exerciseName: record.exerciseType)
    }
}

enum FormWorkoutLinkPolicy {
    static func matches(exerciseID: String, definitionID: String?, exerciseName: String) -> Bool {
        guard ExerciseFormRule.allBuiltIn.contains(where: { $0.exerciseID == exerciseID }) else { return false }
        // The existing catalog stores leg-assisted presses under overhead press and lunges under walking lunge.
        let identifiers: Set<String>
        switch exerciseID {
        case "push-press": identifiers = ["push-press", "overhead-press"]
        case "lunge": identifiers = ["lunge", "walking-lunge"]
        default: identifiers = [exerciseID]
        }
        if let definitionID, !definitionID.isEmpty { return identifiers.contains(definitionID) }
        let names = ExerciseFormRule.allBuiltIn.filter { identifiers.contains($0.exerciseID) }
            .flatMap { [$0.displayName, formExerciseName($0.exerciseID)] }
        return names.contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).localizedCaseInsensitiveCompare(exerciseName.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame }
    }
}

func formExerciseName(_ id: String) -> String {
    guard let rule = ExerciseFormRule.allBuiltIn.first(where: { $0.exerciseID == id }) else { return String(localized: "Unknown exercise") }
    return String(localized: String.LocalizationValue(rule.displayName))
}

func formNumber(_ value: Double, digits: Int = 1) -> String {
    value.formatted(.number.precision(.fractionLength(digits)))
}
#endif
