import SwiftUI
import SwiftData
import WatchKit

/// Post-workout summary showing total time, volume, sets, and HR.
struct SessionSummaryView: View {
    @Environment(WorkoutManager.self) private var workoutManager
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Query private var exerciseRecords: [ExerciseRecord]
    @State private var completionCoordinator = WorkoutPlanCompletionCoordinator.shared

    let startDate: Date
    let endDate: Date
    let completedSetsData: [[CompletedSetData]]
    let averageHR: Double
    let maxHR: Double
    let activeCalories: Double

    @State private var hasSaved = false
    @State private var isSaving = false
    @State private var didStartAutomaticSave = false
    @State private var saveError: String?
    @State private var planCompletionError: String?
    @State private var finishedWithoutRecord = false
    @State private var didCreateRecords = false
    @State private var savedRecords: [ExerciseRecord] = []
    @State private var savedEffort: Int?
    @State private var didSendCompletionUpdate = false
    @State private var effort: Int = WatchEffortInputPolicy.defaultEffort
    @State private var didInitializeEffort = false
    @State private var lastEffortHapticDate: Date = .distantPast
    @State private var showEffortInput = false
    @State private var showInclineHistory = false
    @State private var showStairFloorInput = false
    @State private var stairFloorText = ""
    @State private var stairFloorSaveFailed = false
    @State private var didPresentEffortInput = false
    @State private var effortInputAutoCloseTask: Task<Void, Never>?
    @AccessibilityFocusState private var isSaveErrorFocused: Bool
    #if DEBUG
    @State private var didInjectUITestSaveFailure = false
    #endif

    /// Auto-dismiss effort input after a short period of inactivity.
    private let effortInputAutoCloseDelay: Duration = .seconds(12)

    private var summaryScroll: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                HStack(spacing: DS.Spacing.sm) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(DS.Color.positive)
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Text("Workout Complete")
                            .font(DS.Typography.exerciseName)
                        if saveError != nil {
                            Text("Save Error")
                                .foregroundStyle(DS.Color.negative)
                                .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.sessionSummarySaveStatus)
                        } else if hasSaved {
                            Text("Saved")
                                .foregroundStyle(DS.Color.positive)
                                .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.sessionSummarySaveStatus)
                        } else if finishedWithoutRecord {
                            Text("No activity recorded")
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.sessionSummarySaveStatus)
                        } else if isSaving || workoutManager.isFinalizingWorkout {
                            Text("Saving...")
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.sessionSummarySaveStatus)
                        }
                    }
                    .font(.caption2)
                }

                if workoutManager.isStairMachineWorkout {
                    stairFloorSummary
                }

                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(formattedDuration)
                        .font(DS.Typography.primaryMetric)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .accessibilityIdentifier("watch-session-summary-duration-value")
                    Text("Duration")
                        .font(DS.Typography.metricLabel)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("watch-session-summary-duration-label")
                }
                .padding(.vertical, DS.Spacing.xs)

                if summarySegments.count > 1 {
                    environmentSummary
                }

                if let saveError {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        Label("Save Error", systemImage: "exclamationmark.circle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(DS.Color.negative)
                        Text(saveError)
                            .font(DS.Typography.metricLabel)
                            .foregroundStyle(.secondary)
                        if hasSaved {
                            Button("Done") { workoutManager.reset() }
                                .buttonStyle(.bordered)
                        } else {
                            Button("Dismiss Without Saving") { workoutManager.reset() }
                                .buttonStyle(.bordered)
                        }
                    }
                    .padding(DS.Spacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(DS.Color.negative.opacity(DS.Opacity.medium), in: RoundedRectangle(cornerRadius: DS.Radius.md))
                }
                if let planCompletionError {
                    Text(planCompletionError)
                        .font(.caption)
                        .foregroundStyle(.orange)
                    Button("Retry Plan Update") { completePlannedEntryIfNeeded() }
                        .accessibilityIdentifier("watch-summary-retry-plan")
                }

                // Stats grid
                statsGrid

                if workoutManager.isCardioMode, !workoutManager.machineLevelChanges.isEmpty {
                    LazyVStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        Text("Level History")
                            .font(DS.Typography.tileTitle)
                        ForEach(workoutManager.machineLevelChanges.enumerated(), id: \.offset) { index, change in
                            let elapsed = change.formattedElapsed
                            let rowLayout = dynamicTypeSize.isAccessibilitySize
                                ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
                                : AnyLayout(HStackLayout(spacing: DS.Spacing.xs))
                            rowLayout {
                                Text(elapsed)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                                if !dynamicTypeSize.isAccessibilitySize {
                                    Spacer(minLength: DS.Spacing.xs)
                                }
                                Text("Level")
                                Text(change.level.formatted())
                                    .fontWeight(.semibold)
                            }
                            .font(DS.Typography.metricLabel)
                            .accessibilityElement(children: .combine)
                            .accessibilityLabel(
                                Text("Elapsed Time: \(elapsed), Level \(change.level)")
                            )
                            .accessibilityIdentifier("watch-level-history-row-\(index)")
                        }
                    }
                    .accessibilityIdentifier("watch-level-history")
                }

                Button {
                    showEffortInput = true
                } label: {
                    effortSummaryRow
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.sessionSummaryEffortButton)

                if !workoutManager.isCardioMode {
                    // Exercise breakdown (strength only)
                    exerciseBreakdown
                }

            }
            .padding(.horizontal, DS.Spacing.xs)
        }
    }

    @ViewBuilder
    private var summaryLayout: some View {
        if workoutManager.isStairMachineWorkout {
            VStack(spacing: DS.Spacing.xs) {
                summaryScroll.clipped()
                summaryActions
            }
        } else {
            summaryScroll.safeAreaInset(edge: .bottom, spacing: DS.Spacing.lg) {
                summaryActions
            }
        }
    }

    private var summarySegments: [CardioEnvironmentSegment] {
        guard workoutManager.isCardioMode else { return [] }
        if hasSaved, let record = savedRecords.first { return record.environmentSegments }
        return workoutManager.environmentSegments
    }

    private var environmentSummary: some View {
        let segments = summarySegments
        return VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text("Workout segments")
                .font(DS.Typography.tileTitle)
                .accessibilityValue(Text(segments.count.formatted()))
                .accessibilityIdentifier("watch-cardio-environment-summary")
            ForEach(segments.enumerated(), id: \.offset) { index, segment in
                let duration = Duration.seconds(segment.duration).formatted(.time(pattern: .minuteSecond))
                let distance = (segment.distanceMeters / 1_000).formatted(.number.precision(.fractionLength(2)))
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    HStack {
                        Text(segment.isOutdoor ? String(localized: "Outdoor") : String(localized: "Indoor"))
                            .foregroundStyle(segment.isOutdoor ? DS.Color.positive : DS.Color.warmGlow)
                        Spacer(minLength: DS.Spacing.xs)
                        Text(duration).monospacedDigit()
                    }
                    Text(verbatim: "\(distance) km")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .font(.caption.weight(.semibold))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("watch-cardio-environment-segment-\(index)")
            }
        }
    }

    private var summaryActions: some View {
        HStack(spacing: DS.Spacing.xs) {
            if workoutManager.treadmillIncline != nil || summarySegments.contains(where: { $0.incline != nil }) {
                Button {
                    showInclineHistory = true
                } label: {
                    Label("Incline", systemImage: "mountain.2")
                        .labelStyle(.iconOnly)
                        .frame(minWidth: 26, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Incline History")
                .accessibilityIdentifier("watch-incline-history-open")
            }
            summaryDoneButton
        }
        .padding(.horizontal, DS.Spacing.xs)
    }

    var body: some View {
        summaryLayout
        .background { WatchWaveBackground() }
        .navigationBarBackButtonHidden()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.sessionSummaryScreen)
        .sheet(isPresented: $showStairFloorInput) {
            ScrollView {
                VStack(spacing: DS.Spacing.sm) {
                    Text("Console Floors")
                        .font(DS.Typography.tileTitle)
                    TextField("Floors Climbed", text: $stairFloorText)
                        .accessibilityIdentifier("watch-stair-floor-input")
                    if stairFloorSaveFailed {
                        Text("Could not save floors")
                            .font(.caption2)
                            .foregroundStyle(DS.Color.negative)
                    }
                    Button("Save") { saveStairFloorCorrection() }
                        .disabled(stairFloorInput == nil)
                        .accessibilityIdentifier("watch-stair-floor-save")
                }
                .padding(.horizontal, DS.Spacing.sm)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .sheet(isPresented: $showInclineHistory) {
            ScrollView {
                if let incline = workoutManager.treadmillIncline {
                    TreadmillInclineHistoryView(
                        incline: incline, duration: workoutManager.activeElapsedTime(at: endDate),
                        estimatedAscentMeters: workoutManager.treadmillAscentMeters, showsCalories: false
                    )
                    .padding()
                } else {
                    ForEach(summarySegments.enumerated(), id: \.offset) { index, segment in
                        if let incline = segment.incline {
                            Text("Segment \(index + 1)")
                                .font(.caption)
                            TreadmillInclineHistoryView(
                                incline: incline, duration: segment.duration, showsCalories: false
                            )
                            .padding()
                        }
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .sheet(isPresented: $showEffortInput) {
            SessionEffortInputSheet(
                effort: Binding(
                    get: { effort },
                    set: { newValue in
                        updateEffort(newValue)
                    }
                ),
                suggestion: effortSuggestion,
                onClose: {
                    cancelEffortInputAutoCloseTimer()
                    showEffortInput = false
                }
            )
        }
        .onAppear {
            initializeSuggestedEffortIfNeeded()
            if !didStartAutomaticSave {
                didStartAutomaticSave = true
                startSaving()
            }
        }
        .onChange(of: hasSaved) { _, saved in
            if saved, !didPresentEffortInput {
                didPresentEffortInput = true
                showEffortInput = true
            }
        }
        .onChange(of: effortSuggestion?.suggestedEffort) { _, _ in
            initializeSuggestedEffortIfNeeded()
        }
        .onChange(of: showEffortInput) { _, isPresented in
            if isPresented {
                startEffortInputAutoCloseTimer()
            } else {
                cancelEffortInputAutoCloseTimer()
                if persistEffortIfNeeded() { sendCompletionUpdateIfNeeded() }
                if saveError != nil { isSaveErrorFocused = true }
            }
        }
        .onChange(of: saveError) { _, error in
            guard error != nil else { return }
            WKInterfaceDevice.current().play(.failure)
            if showEffortInput {
                showEffortInput = false
            } else {
                isSaveErrorFocused = true
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                if persistEffortIfNeeded() { sendCompletionUpdateIfNeeded() }
            }
        }
        .onDisappear {
            cancelEffortInputAutoCloseTimer()
        }
    }

    // MARK: - Stats

    private var summaryDoneButton: some View {
        Button {
            if saveError != nil { retrySave() } else { finishSummary() }
        } label: {
            Text(saveError != nil ? "Retry" : "Done")
                .font(DS.Typography.tileTitle)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .tint(saveError != nil ? DS.Color.negative : DS.Color.positive)
        .disabled(isSaving || workoutManager.isFinalizingWorkout)
        .accessibilityFocused($isSaveErrorFocused)
        .accessibilityIdentifier(
            saveError != nil ? "watch-session-summary-save-retry-button" : WatchWorkoutSurfaceAccessibility.sessionSummaryDoneButton
        )
    }

    private var statsGrid: some View {
        LazyVGrid(columns: [
            GridItem(.flexible()),
            GridItem(.flexible())
        ], spacing: DS.Spacing.md) {
            if workoutManager.isCardioMode {
                if workoutManager.supportsMachineLevel {
                    statItem(title: "Avg Level", value: workoutManager.formattedAverageMachineLevel)
                    statItem(title: "Max Level", value: workoutManager.formattedMaxMachineLevel)
                    if isStairMode && !workoutManager.isStairMachineWorkout {
                        statItem(title: "Floors Climbed", value: formattedFloors)
                    }
                } else if isStairMode {
                    if !workoutManager.isStairMachineWorkout {
                        statItem(title: "Floors Climbed", value: formattedFloors)
                    }
                } else {
                    statItem(title: "Distance", value: formattedDistance)
                    statItem(title: "Avg Pace", value: workoutManager.formattedPace)
                    if case .cardio(let activityType, _) = workoutManager.workoutMode,
                       activityType.isStepCountRelevant {
                        statItem(
                            title: "Steps",
                            value: workoutManager.steps > 0
                                ? Int(workoutManager.steps).formattedWithSeparator
                                : "--"
                        )
                    }
                }
            } else {
                statItem(title: "Volume", value: formattedVolume)
                statItem(title: "Sets", value: totalSets.formattedWithSeparator)
            }

            statItem(
                title: workoutManager.treadmillActiveCalories == nil ? "Calories" : "Estimated Active Calories",
                value: formattedCalories
            )
            statItem(title: "Avg HR", value: averageHR > 0 ? Int(averageHR).formattedWithSeparator : "--")
        }
        .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.sessionSummaryStatsGrid)
    }

    private var isStairMode: Bool {
        guard case .cardio(let type, _) = workoutManager.workoutMode else { return false }
        return type.isStairBased
    }

    private var stairFloorSummary: some View {
        let correction = savedRecords.first?.stairFloorCorrection
        let count = workoutManager.stairMachineFloorCount(at: endDate, correction: correction)
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.xs))
        let title = count?.watchTitle ?? LocalizedStringKey("Floors Climbed")
        let value = count?.watchValue ?? String(localized: "No floors recorded")
        return VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            layout {
                Text(title)
                    .font(DS.Typography.metricLabel)
                    .foregroundStyle(.secondary)
                if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                Text(value)
                    .font(DS.Typography.secondaryMetric)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(title))
            .accessibilityValue(Text(value))
            .accessibilityIdentifier("watch-summary-stair-floor-count")
            if let source = count?.watchEstimateSource {
                Text(source)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            if hasSaved, savedRecords.count == 1 {
                Button {
                    stairFloorText = correction.map { String($0.floors) } ?? ""
                    stairFloorSaveFailed = false
                    showStairFloorInput = true
                } label: {
                    Text(count == nil ? LocalizedStringKey("Enter Floors") : LocalizedStringKey("Edit Floors"))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("watch-summary-stair-floor-edit")
            }
        }
    }

    private var stairFloorInput: Int? {
        guard let value = Int(stairFloorText.trimmingCharacters(in: .whitespacesAndNewlines)),
              (1...9_999).contains(value) else { return nil }
        return value
    }

    private func saveStairFloorCorrection() {
        guard let value = stairFloorInput, let record = savedRecords.first else { return }
        let previous = record.stairFloorCorrection
        record.stairFloorCorrection = StairMachineFloorCorrection(floors: value, editedAt: .now)
        do {
            try WatchConnectivityManager.shared.queueWorkoutCompletion(recordID: record.id, includesEffortEdit: false)
            try modelContext.save()
            WatchConnectivityManager.shared.flushWorkoutCompletions()
            showStairFloorInput = false
        } catch {
            record.stairFloorCorrection = previous
            stairFloorSaveFailed = true
        }
    }

    private var formattedDistance: String {
        let km = workoutManager.distanceKm
        guard km > 0 else { return "--" }
        return String(format: "%.2f km", km)
    }

    private var formattedFloors: String {
        let floors = Int(workoutManager.floorsClimbed)
        guard floors > 0 else { return "--" }
        return "\(floors.formattedWithSeparator)"
    }

    private var formattedCalories: String {
        if let estimate = workoutManager.treadmillActiveCalories {
            return "\(Int(estimate).formattedWithSeparator) kcal"
        }
        if let sensorCalories = validSensorCalories {
            return "\(Int(sensorCalories).formattedWithSeparator) kcal"
        }
        let estimatedTotal = strengthAllocations().values.compactMap(\.calories).reduce(0, +)
        if estimatedTotal > 0 {
            return "~\(Int(estimatedTotal).formattedWithSeparator) kcal"
        }
        return "--"
    }

    private func statItem(title: LocalizedStringKey, value: String) -> some View {
        VStack(spacing: DS.Spacing.xxs) {
            Text(value)
                .font(DS.Typography.secondaryMetric)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(DS.Typography.metricLabel)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 50)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
    }

    private var effortSummaryRow: some View {
        HStack(spacing: DS.Spacing.xs) {
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text("Workout Intensity")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text("\(effort)/10 · \(WatchEffortInputPolicy.descriptor(for: effort))")
                    .font(DS.Typography.tinyLabel)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            Text("\(effort)")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(DS.Color.positive)

            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.md)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
        .contentShape(RoundedRectangle(cornerRadius: DS.Radius.md))
    }

    private func updateEffort(_ newEffort: Int) {
        restartEffortInputAutoCloseTimerIfNeeded()
        guard newEffort != effort else { return }
        effort = newEffort
        didInitializeEffort = true
        playEffortHapticIfNeeded()
    }

    private func restartEffortInputAutoCloseTimerIfNeeded() {
        guard showEffortInput else { return }
        startEffortInputAutoCloseTimer()
    }

    private func startEffortInputAutoCloseTimer() {
        cancelEffortInputAutoCloseTimer()
        effortInputAutoCloseTask = Task { @MainActor in
            try? await Task.sleep(for: effortInputAutoCloseDelay)
            guard !Task.isCancelled, showEffortInput else { return }
            showEffortInput = false
        }
    }

    private func cancelEffortInputAutoCloseTimer() {
        effortInputAutoCloseTask?.cancel()
        effortInputAutoCloseTask = nil
    }

    private func playEffortHapticIfNeeded() {
        let now = Date()
        guard WatchEffortInputPolicy.shouldPlayHaptic(lastHapticDate: lastEffortHapticDate, now: now) else {
            return
        }
        lastEffortHapticDate = now
        WKInterfaceDevice.current().play(.click)
    }

    // MARK: - Exercise Breakdown

    private var exerciseBreakdown: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            ForEach(Array(completedSetsData.enumerated()), id: \.offset) { index, sets in
                if !sets.isEmpty,
                   let template = workoutManager.templateSnapshot,
                   index < template.entries.count {
                    let entry = template.entries[index]
                    let volume = exerciseVolume(sets: sets)
                    let totalDuration = exerciseTotalDuration(sets: sets)
                    HStack(spacing: DS.Spacing.sm) {
                        EquipmentIconView(equipment: entry.equipment, size: 16, exerciseID: entry.exerciseDefinitionID)
                            .frame(width: 16, height: 16)

                        VStack(alignment: .leading, spacing: 0) {
                            Text(entry.exerciseName)
                                .font(.caption2)
                                .lineLimit(1)
                            Text(exerciseSummaryText(
                                setCount: sets.count,
                                volume: volume,
                                totalDurationMinutes: totalDuration
                            ))
                                .font(DS.Typography.tinyLabel)
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.sessionSummaryExerciseBreakdown)
    }

    /// Calculates total volume (weight × reps) for a set of completed sets.
    /// Capped at 50,000kg per Correction #85 (session-level physical upper bound).
    private func exerciseVolume(sets: [CompletedSetData]) -> Int {
        let vol = sets.reduce(0.0) { total, set in
            let w = set.weight ?? 0
            let r = Double(set.reps ?? 0)
            return total + (w * r)
        }
        guard vol.isFinite else { return 0 }
        return min(Int(vol.rounded()), 50_000)
    }

    /// Calculates total duration in minutes for duration-based exercises.
    private func exerciseTotalDuration(sets: [CompletedSetData]) -> Int {
        let totalSeconds = sets.reduce(0.0) { total, set in
            total + (set.duration ?? 0)
        }
        return Int((totalSeconds / 60).rounded())
    }

    /// Builds summary text for exercise breakdown: prefers duration for duration-based, volume for weight-based.
    private func exerciseSummaryText(setCount: Int, volume: Int, totalDurationMinutes: Int) -> String {
        if totalDurationMinutes > 0 {
            return String(localized: "\(setCount) sets · \(totalDurationMinutes)min")
        } else if volume > 0 {
            return String(localized: "\(setCount) sets · \(volume.formattedWithSeparator)kg")
        } else {
            return String(localized: "\(setCount) sets")
        }
    }

    // MARK: - Save

    private func finishSummary() {
        if finishedWithoutRecord {
            workoutManager.reset()
            return
        }
        if hasSaved {
            completePlannedEntryIfNeeded()
            if persistEffortIfNeeded(), planCompletionError == nil {
                sendCompletionUpdateIfNeeded()
                workoutManager.reset()
            }
            return
        }
        startSaving(dismissOnSuccess: true)
    }

    private func retrySave() {
        saveError = nil
        if hasSaved {
            _ = persistEffortIfNeeded()
            completePlannedEntryIfNeeded()
        } else {
            startSaving()
        }
    }

    private func startSaving(dismissOnSuccess: Bool = false) {
        guard !isSaving, !hasSaved else { return }
        saveError = nil
        isSaving = true
        Task {
            await saveSession(dismissOnSuccess: dismissOnSuccess)
        }
    }

    @MainActor
    private func saveSession(dismissOnSuccess: Bool) async {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--uitesting-watch"),
           ProcessInfo.processInfo.arguments.contains("--ui-watch-save-delay") {
            try? await Task.sleep(nanoseconds: 10_000_000_000)
        }
        if ProcessInfo.processInfo.arguments.contains("--ui-force-session-save-error"),
           !didInjectUITestSaveFailure {
            didInjectUITestSaveFailure = true
            saveError = String(localized: "Failed to save workout data. Please try again.")
            isSaving = false
            return
        }
        #endif
        if workoutManager.isEmptyMenuWorkout {
            await workoutManager.waitForWorkoutFinalization()
            finishedWithoutRecord = true
            isSaving = false
            if dismissOnSuccess { workoutManager.reset() }
            return
        }
        // Cardio HKWorkout is finalized by HKLiveWorkoutBuilder before its record is saved.
        if workoutManager.isCardioMode {
            await workoutManager.waitForWorkoutFinalization()
            if !didCreateRecords {
                savedRecords = [saveCardioRecord(healthKitWorkoutID: workoutManager.healthKitWorkoutUUID)]
                didCreateRecords = true
            }
            savedRecords.forEach { $0.rpe = effort }
            do {
                for record in savedRecords { try WatchConnectivityManager.shared.queueWorkoutCompletion(recordID: record.id) }
                try modelContext.save()
            } catch {
                saveError = String(localized: "Failed to save workout data. Please try again.")
                isSaving = false
                return
            }
            hasSaved = true
            completePlannedEntryIfNeeded()
            sendCompletionUpdateIfNeeded()
            savedEffort = effort
            saveError = nil
            isSaving = false
            if dismissOnSuccess && planCompletionError == nil { workoutManager.reset() }
            return
        }

        guard workoutManager.templateSnapshot != nil else {
            isSaving = false
            saveError = String(localized: "Workout data could not be recovered. Sets cannot be saved.")
            return
        }

        // Wait for HKWorkout finalization (builder discard for strength).
        await workoutManager.waitForWorkoutFinalization()

        if !didCreateRecords {
            // Cache the created workouts and records so a SwiftData retry cannot duplicate them.
            savedRecords = makeWorkoutRecords(allocations: strengthAllocations())
            if workoutManager.workoutMode == .strength {
                let workoutIDs = await saveIndividualHealthKitWorkouts(records: savedRecords)
                for record in savedRecords {
                    record.healthKitWorkoutID = workoutIDs[record.id]
                    if record.healthKitWorkoutID == nil { WorkoutBackupWarning.record() }
                }
            }
            for record in savedRecords { modelContext.insert(record) }
            didCreateRecords = true
        }
        savedRecords.forEach { $0.rpe = effort }

        // Explicit save before reset — reset() triggers view transition
        // which can prevent SwiftData auto-save from flushing.
        do {
            for record in savedRecords { try WatchConnectivityManager.shared.queueWorkoutCompletion(recordID: record.id) }
            try modelContext.save()
        } catch {
            saveError = String(localized: "Failed to save workout data. Please try again.")
            isSaving = false
            return
        }

        recordExerciseUsage()

        hasSaved = true
        completePlannedEntryIfNeeded()
        savedEffort = effort
        saveError = nil
        isSaving = false
        if !showEffortInput || scenePhase == .background {
            sendCompletionUpdateIfNeeded()
        }
        if dismissOnSuccess && planCompletionError == nil { workoutManager.reset() }
    }

    private func completePlannedEntryIfNeeded() {
        guard let entryID = workoutManager.planEntryID, !savedRecords.isEmpty else { return }
        guard !workoutManager.isCardioMode || workoutManager.activeElapsedTime(at: endDate) >= 1 else { return }
        let recordIDs = savedRecords.map(\.id)
        completionCoordinator.submit(entryID: entryID, recordIDs: recordIDs)
        let entry = WeeklyWorkoutPlanStore.shared.plan.entries.first { $0.id == entryID && !$0.isDeleted }
        let linked = entry.map { Set(recordIDs).isSubset(of: $0.completedRecordIDs) } ?? false
        planCompletionError = linked ? nil : completionCoordinator.errorMessage
            ?? String(localized: "Workout saved, but the plan could not be updated.")
    }

    /// Send the first backup after the effort prompt closes, so it includes the chosen rating.
    private func sendCompletionUpdateIfNeeded() {
        guard hasSaved, !didSendCompletionUpdate else { return }
        WatchConnectivityManager.shared.flushWorkoutCompletions()
        didSendCompletionUpdate = true
    }

    /// An effort edit may happen after automatic save; keep the persisted record in sync.
    @discardableResult
    private func persistEffortIfNeeded() -> Bool {
        guard hasSaved, savedEffort != effort else { return true }
        savedRecords.forEach { $0.rpe = effort }
        do {
            for record in savedRecords { try WatchConnectivityManager.shared.queueWorkoutCompletion(recordID: record.id) }
            try modelContext.save()
        } catch {
            saveError = String(localized: "Failed to save workout data. Please try again.")
            return false
        }
        savedEffort = effort
        saveError = nil
        WatchConnectivityManager.shared.flushWorkoutCompletions()
        didSendCompletionUpdate = true
        return true
    }

    private var validSensorCalories: Double? {
        activeCalories > 0 && activeCalories < 10_000 ? activeCalories : nil
    }

    private func strengthAllocations() -> [Int: StrengthExerciseEnergy.Allocation] {
        guard let entries = workoutManager.templateSnapshot?.entries else { return [:] }
        let indices = completedSetsData.indices.filter { entries.indices.contains($0) && !completedSetsData[$0].isEmpty }
        let exercises = indices.map { index in
            let sets = completedSetsData[index]
            let timedDurations = sets.compactMap(\.duration)
            return StrengthExerciseEnergy(
                duration: workoutManager.strengthExerciseDuration(at: index, endDate: endDate),
                timedWork: timedDurations.count == sets.count ? timedDurations.reduce(0, +) : nil,
                recordedRest: sets.dropLast().compactMap { $0.actualRestSeconds ?? $0.restDuration }
                    .filter { (0...3600).contains($0) }.reduce(0, +),
                metValue: WatchConnectivityManager.shared.exerciseInfo(for: entries[index].exerciseDefinitionID)?.metValue
            )
        }
        let allocations = StrengthExerciseEnergy.allocate(
            exercises,
            sessionDuration: max(workoutManager.activeElapsedTime(at: endDate), 1),
            sensorCalories: validSensorCalories,
            bodyWeightKg: workoutManager.strengthBodyWeightKg
        )
        return Dictionary(zip(indices, allocations), uniquingKeysWith: { first, _ in first })
    }

    /// Creates individual HKWorkout per exercise via non-live HKWorkoutBuilder (parallel).
    /// Each exercise gets a sequential, non-overlapping time window to avoid HealthKit dedup.
    private func saveIndividualHealthKitWorkouts(records: [ExerciseRecord]) async -> [UUID: String] {
        let healthStore = workoutManager.healthStore
        return await withTaskGroup(of: (UUID, String?).self) { group in
            for record in records {
                let id = record.id
                let name = record.exerciseType
                let duration = record.duration
                let start = record.date
                let calories = record.bestCalories
                let archive = WorkoutStrengthArchive(record: record)
                group.addTask {
                    let uuid = await WatchWorkoutWriter.saveIndividualWorkout(
                        healthStore: healthStore, exerciseName: name, startDate: start,
                        duration: duration, calories: calories, strengthArchive: archive
                    )
                    return (id, uuid)
                }
            }
            var ids: [UUID: String] = [:]
            for await (id, uuid) in group { ids[id] = uuid }
            return ids
        }
    }

    /// Prepare stable record and set identities before saving the same exercise to HealthKit.
    private func makeWorkoutRecords(
        allocations: [Int: StrengthExerciseEnergy.Allocation]
    ) -> [ExerciseRecord] {
        guard let template = workoutManager.templateSnapshot else { return [] }
        var records: [ExerciseRecord] = []
        var nextStart = startDate
        for (exerciseIndex, setsData) in completedSetsData.enumerated() {
            guard exerciseIndex < template.entries.count,
                  let allocation = allocations[exerciseIndex] else { continue }
            let entry = template.entries[exerciseIndex]
            let calorieSource: CalorieSource = if allocation.calories == nil {
                .manual
            } else if validSensorCalories != nil {
                .healthKit
            } else {
                .met
            }
            let record = WatchWorkoutRecordBuilder.makeRecord(
                exerciseName: entry.exerciseName,
                exerciseDefinitionID: entry.exerciseDefinitionID,
                sets: setsData,
                startDate: nextStart,
                duration: allocation.duration,
                calories: allocation.calories,
                calorieSource: calorieSource,
                effort: effort,
                inputType: WatchConnectivityManager.shared.exerciseInfo(for: entry.exerciseDefinitionID)
                    .flatMap { ExerciseInputType(rawValue: $0.inputType) }
                    ?? TemplateExerciseProfile.normalizedInputTypeRaw(entry.inputTypeRaw)
                        .flatMap(ExerciseInputType.init(rawValue:))
                    ?? .setsRepsWeight,
                history: exerciseRecords,
                plannedSetCount: workoutManager.plannedSetCount(for: exerciseIndex),
                healthKitWorkoutID: nil
            )
            nextStart = nextStart.addingTimeInterval(allocation.duration)
            records.append(record)
        }
        return records
    }

    private func saveCardioRecord(healthKitWorkoutID: String?) -> ExerciseRecord {
        let sessionDuration = Swift.max(workoutManager.activeElapsedTime(at: endDate), 1)
        let distanceKm = workoutManager.distanceKm

        var exerciseType = "Cardio"
        var exerciseDefinitionID: String?
        var primaryMuscles: [MuscleGroup] = []
        var secondaryMuscles: [MuscleGroup] = []

        if case .cardio(let activityType, _) = workoutManager.workoutMode {
            exerciseType = activityType.typeName
            exerciseDefinitionID = activityType.rawValue
            primaryMuscles = activityType.primaryMuscles
            secondaryMuscles = activityType.secondaryMuscles
        }

        let steps = workoutManager.steps
        let pace = workoutManager.currentPace
        let floors = workoutManager.recordedFloorsClimbed
        let inclineCalories = workoutManager.treadmillActiveCalories
        let record = ExerciseRecord(
            date: startDate,
            exerciseType: exerciseType,
            duration: sessionDuration,
            calories: validSensorCalories,
            distance: distanceKm > 0 ? distanceKm : nil,
            stepCount: steps > 0 ? Int(steps) : nil,
            averagePaceSecondsPerKm: pace > 0 ? pace : nil,
            elevationGainMeters: workoutManager.treadmillAscentMeters,
            floorsAscended: floors > 0 ? floors : nil,
            cardioMachineLevelAverage: workoutManager.averageMachineLevel,
            cardioMachineLevelMax: workoutManager.maxMachineLevel,
            cardioMachineLevelChanges: workoutManager.machineLevelChanges,
            treadmillIncline: workoutManager.treadmillIncline,
            isFromHealthKit: true,
            healthKitWorkoutID: healthKitWorkoutID,
            exerciseDefinitionID: exerciseDefinitionID,
            primaryMuscles: primaryMuscles,
            secondaryMuscles: secondaryMuscles,
            estimatedCalories: inclineCalories,
            calorieSource: inclineCalories != nil ? .met : (validSensorCalories != nil ? .healthKit : .manual),
            rpe: effort,
            autoIntensityRaw: workoutManager.cardioMachineAutoIntensityRaw
        )
        record.environmentSegments = workoutManager.environmentSegments
        record.stairFloorEstimate = workoutManager.stairFloorEstimate
        modelContext.insert(record)
        if let place = workoutManager.completedPlace, case let .cardio(_, isOutdoor) = workoutManager.workoutMode {
            let location = WorkoutLocationRecord(
                localRecordID: record.id,
                healthKitWorkoutID: healthKitWorkoutID,
                payload: WorkoutLocationPayload(isIndoor: !isOutdoor, place: place)
            )
            modelContext.insert(location)
        }
        if healthKitWorkoutID == nil { WorkoutBackupWarning.record() }
        return record
    }

    /// Record usage for personalization in Quick Start popular ranking.
    private func recordExerciseUsage() {
        guard let template = workoutManager.templateSnapshot else { return }

        for (exerciseIndex, setsData) in completedSetsData.enumerated() {
            guard exerciseIndex < template.entries.count, !setsData.isEmpty else { continue }
            let entry = template.entries[exerciseIndex]
            RecentExerciseTracker.recordUsage(exerciseID: entry.exerciseDefinitionID)
            if let lastSet = setsData.last {
                RecentExerciseTracker.recordLatestSet(
                    exerciseID: entry.exerciseDefinitionID,
                    weight: lastSet.weight,
                    reps: lastSet.reps
                )
            }
            RecentExerciseTracker.recordLatestProcedure(
                exerciseID: entry.exerciseDefinitionID,
                sets: setsData.map {
                    WatchProcedureSetSnapshot(
                        setNumber: $0.setNumber,
                        weight: $0.weight,
                        reps: $0.reps,
                        plannedReps: $0.plannedReps,
                        rpe: $0.rpe,
                        rpeSourceRaw: $0.rpeSourceRaw,
                        setTypeRaw: $0.setTypeRaw ?? SetType.working.rawValue,
                        plannedSetCount: workoutManager.plannedSetCount(for: exerciseIndex)
                    )
                }
            )
        }
    }

    // MARK: - Computed

    private var formattedDuration: String {
        let interval = workoutManager.activeElapsedTime(at: endDate)
        let totalMinutes = Int(interval) / 60
        if totalMinutes >= 60 {
            let hours = totalMinutes / 60
            let mins = totalMinutes % 60
            return String(localized: "\(hours)h \(mins)min")
        }
        return String(localized: "\(totalMinutes)min")
    }

    private var totalSets: Int {
        completedSetsData.reduce(0) { $0 + $1.count }
    }

    private var formattedVolume: String {
        let volume = completedSetsData.flatMap { $0 }.reduce(0.0) { total, set in
            let w = set.weight ?? 0
            let r = Double(set.reps ?? 0)
            return total + (w * r)
        }
        return "\(Int(volume.rounded()).formattedWithSeparator) kg"
    }

    private var currentExerciseIDs: Set<String> {
        guard let template = workoutManager.templateSnapshot else { return [] }
        var ids = Set<String>()
        for (index, sets) in completedSetsData.enumerated() where !sets.isEmpty {
            guard index < template.entries.count else { continue }
            ids.insert(template.entries[index].exerciseDefinitionID)
        }
        return ids
    }

    private var effortSuggestion: WatchEffortSuggestion? {
        let recentEfforts = recentEffortHistory
        guard let last = recentEfforts.first else { return nil }

        let average = Double(recentEfforts.reduce(0, +)) / Double(recentEfforts.count)
        let suggested: Int
        if recentEfforts.count >= 3, average.isFinite {
            suggested = Swift.max(1, Swift.min(10, Int(round(average))))
        } else {
            suggested = last
        }

        return WatchEffortSuggestion(
            suggestedEffort: suggested,
            recentEfforts: recentEfforts,
            averageEffort: average.isFinite ? average : nil
        )
    }

    private var recentEffortHistory: [Int] {
        let ids = currentExerciseIDs
        let scopedRecords = exerciseRecords.filter { record in
            guard let effort = record.rpe, (1...10).contains(effort) else { return false }
            if ids.isEmpty {
                // Cardio sessions have no template IDs. Prefer activity-matched history,
                // then gracefully fallback for recovered/unknown sessions.
                guard case .cardio(let activityType, _) = workoutManager.workoutMode else { return true }
                let cardioID = activityType.rawValue
                let cardioName = activityType.typeName
                if let definitionID = record.exerciseDefinitionID {
                    return definitionID == cardioID
                }
                return record.exerciseType == cardioID || record.exerciseType == cardioName
            }
            guard let id = record.exerciseDefinitionID else { return false }
            return ids.contains(id)
        }

        return Array(
            scopedRecords
                .sorted { $0.date > $1.date }
                .compactMap(\.rpe)
                .prefix(5)
        )
    }

    private func initializeSuggestedEffortIfNeeded() {
        guard !didInitializeEffort, let suggested = effortSuggestion?.suggestedEffort else { return }
        effort = WatchEffortInputPolicy.clampedEffort(suggested)
        didInitializeEffort = true
    }
}

private struct WatchEffortSuggestion {
    let suggestedEffort: Int
    let recentEfforts: [Int]
    let averageEffort: Double?
}

private struct SessionEffortInputSheet: View {
    @Binding var effort: Int
    let suggestion: WatchEffortSuggestion?
    var onClose: () -> Void

    @FocusState private var isCrownFocused: Bool
    @State private var crownFocusTask: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            HStack(spacing: DS.Spacing.xs) {
                Image(systemName: "flame.fill")
                    .font(.caption)
                    .foregroundStyle(DS.Color.positive)
                Text("Workout Intensity")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            if let suggestion {
                Text("Recommended \(suggestion.suggestedEffort)/10 from recent history")
                    .font(DS.Typography.tinyLabel)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: DS.Spacing.sm) {
                Text("\(effort)")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text("/10")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Text(WatchEffortInputPolicy.descriptor(for: effort))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Slider(
                value: Binding(
                    get: { Double(effort) },
                    set: { newValue in
                        let clamped = WatchEffortInputPolicy.clampedEffort(Int(round(newValue)))
                        effort = clamped
                    }
                ),
                in: Double(WatchEffortInputPolicy.minimumEffort)...Double(WatchEffortInputPolicy.maximumEffort),
                step: 1
            )
            .tint(DS.Color.positive)

            if let suggestion, !suggestion.recentEfforts.isEmpty {
                HStack(spacing: DS.Spacing.xs) {
                    Text("Recent")
                        .font(DS.Typography.tinyLabel)
                        .foregroundStyle(.secondary)
                    ForEach(Array(suggestion.recentEfforts.prefix(5).enumerated()), id: \.offset) { index, value in
                        let isLatest = index == 0
                        Text("\(value)")
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .foregroundStyle(isLatest ? DS.Color.positive : .secondary)
                    }
                }
            }
        }
        .padding(.horizontal, DS.Spacing.md)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .focusable(true)
        .focused($isCrownFocused)
        .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.sessionSummaryEffortSheet)
        .digitalCrownRotation(
            Binding(
                get: { Double(effort) },
                set: { newValue in
                    let clamped = WatchEffortInputPolicy.clampedEffort(Int(round(newValue)))
                    effort = clamped
                }
            ),
            from: Double(WatchEffortInputPolicy.minimumEffort),
            through: Double(WatchEffortInputPolicy.maximumEffort),
            by: 1,
            sensitivity: .medium,
            isContinuous: false,
            isHapticFeedbackEnabled: false
        )
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") {
                    onClose()
                }
                .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.sessionSummaryEffortDoneButton)
            }
        }
        .onAppear {
            crownFocusTask?.cancel()
            crownFocusTask = Task { @MainActor in
                await Task.yield()
                guard !Task.isCancelled else { return }
                isCrownFocused = true
            }
        }
        .onDisappear {
            crownFocusTask?.cancel()
            crownFocusTask = nil
            isCrownFocused = false
        }
    }
}


private enum WatchFormatterCache {
    static let integerFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        formatter.maximumFractionDigits = 0
        formatter.minimumFractionDigits = 0
        return formatter
    }()

    static let weightFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        formatter.maximumFractionDigits = 1
        formatter.minimumFractionDigits = 1
        return formatter
    }()
}

extension Int {
    var formattedWithSeparator: String {
        WatchFormatterCache.integerFormatter.string(from: NSNumber(value: self)) ?? "\(self)"
    }
}

extension Double {
    /// Formats weight with 1 decimal and thousand separator (e.g. "1,234.5").
    var formattedWeight: String {
        WatchFormatterCache.weightFormatter.string(from: NSNumber(value: self)) ?? String(format: "%.1f", self)
    }
}

extension StairMachineFloorCount {
    var watchTitle: LocalizedStringKey {
        switch self {
        case .measured: "Floors Climbed"
        case .estimated, .levelEstimated: "Estimated Floors"
        case .console: "Console Floors"
        }
    }

    var watchValue: String {
        switch self {
        case .measured(let value): Int(value).formattedWithSeparator
        case .estimated(0), .levelEstimated(0): String(localized: "Below One Floor")
        case .estimated(let value), .levelEstimated(let value): "≈\(value.formattedWithSeparator)"
        case .console(let value): value.formattedWithSeparator
        }
    }

    var watchEstimateSource: LocalizedStringKey? {
        switch self {
        case .estimated: "Watch steps · 16 per floor"
        case .levelEstimated: "PowerMill levels"
        case .measured, .console: nil
        }
    }
}
