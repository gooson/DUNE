import SwiftUI
import SwiftData

/// Single-exercise workout session — Watch-style one-set-at-a-time flow.
/// Flow: Input (weight/reps) → Complete Set → Rest → Input → ... → Finish
///
/// In template mode (`onExerciseCompleted` is set), saving advances to
/// the next exercise instead of showing the share sheet.
struct WorkoutSessionView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openWindow) private var openWindow
    @Environment(\.supportsMultipleWindows) private var supportsMultipleWindows

    @ScaledMetric(relativeTo: .largeTitle) private var inputFontSize = 48
    @ScaledMetric(relativeTo: .largeTitle) private var timerDiameter = 180

    @AppStorage(WeightUnit.storageKey) private var weightUnitRaw = WeightUnit.kg.rawValue
    @State private var viewModel: WorkoutSessionViewModel
    @State private var elapsedSeconds: TimeInterval = 0
    @State private var sessionTimerTask: Task<Void, Never>?
    @State private var shareData: WorkoutShareData?
    @State private var showingShareSheet = false
    @State private var savedRecord: ExerciseRecord?
    @State private var effortSuggestion: EffortSuggestion?
    @State private var didPrepareSession = false
    @State private var showingInsights = false
    @State private var windowSession: UISceneSession?
    @FocusState private var isInputFieldFocused: Bool

    // Set-by-set flow state
    @State private var currentSetIndex = 0
    @State private var showRestTimer = false
    @State private var coachRequest: NextSetRequest?
    @State private var coachReply: NextSetReply?
    @State private var coachTask: Task<Void, Never>?
    @State private var coachChoice: NextSetRequest.Target?
    @State private var didCommitWorkout = false
    @State private var showLastSetOptions = false
    @State private var showEndConfirmation = false
    @State private var restTimerCompleted = 0
    @State private var setCompleteCount = 0
    @State private var addedWeightSetIDs: Set<UUID> = []

    @Query private var exerciseRecords: [ExerciseRecord]

    private var weightUnit: WeightUnit {
        WeightUnit(rawValue: weightUnitRaw) ?? .kg
    }

    let exercise: ExerciseDefinition
    private let draftToRestore: WorkoutSessionDraft?
    let templateEntry: TemplateEntry?

    /// Template context — nil when used standalone.
    let templateInfo: TemplateExerciseInfo?
    /// Called after saving the current exercise in template mode. nil for last exercise or standalone.
    let onExerciseCompleted: (() -> Void)?
    let onRecordSaved: ((UUID) -> Void)?
    let onWorkoutFinished: (() -> Void)?

    /// True when this exercise is an intermediate step in a template workout.
    private var isTemplateIntermediate: Bool { onExerciseCompleted != nil }

    private var totalSets: Int { viewModel.sets.count }
    /// Max dots before truncating the progress indicator (UI width limit)
    private let maxProgressDots = 12

    init(
        exercise: ExerciseDefinition,
        defaultSetCount: Int? = nil,
        templateEntry: TemplateEntry? = nil,
        templateInfo: TemplateExerciseInfo? = nil,
        onExerciseCompleted: (() -> Void)? = nil,
        onRecordSaved: ((UUID) -> Void)? = nil,
        onWorkoutFinished: (() -> Void)? = nil
    ) {
        self.exercise = exercise
        self.templateEntry = templateEntry
        self.templateInfo = templateInfo
        self.onExerciseCompleted = onExerciseCompleted
        self.onRecordSaved = onRecordSaved
        self.onWorkoutFinished = onWorkoutFinished

        // Draft restoration only in standalone mode
        if onExerciseCompleted == nil && templateInfo == nil {
            let draft = WorkoutSessionDraft.load()
            if let draft, draft.exerciseDefinition.id == exercise.id {
                let vm = WorkoutSessionViewModel(exercise: exercise)
                vm.restoreFromDraft(draft)
                self._viewModel = State(initialValue: vm)
                self.draftToRestore = draft
                return
            }
        }
        let setCount = defaultSetCount ?? WorkoutDefaults.setCount
        self._viewModel = State(initialValue: WorkoutSessionViewModel(exercise: exercise, defaultSetCount: setCount))
        self.draftToRestore = nil
    }

    var body: some View {
        GeometryReader { geometry in
            // Keep room for both values when large-text header/footer would squeeze the inputs.
            let scrollsChrome = dynamicTypeSize.isAccessibilitySize && geometry.size.height < 700
            VStack(spacing: 0) {
                if !scrollsChrome { topBar }
                if geometry.size.width >= 700 && !dynamicTypeSize.isAccessibilitySize {
                    HStack(alignment: .top, spacing: DS.Spacing.md) {
                        ScrollView { sessionOverview }
                            .frame(width: geometry.size.width * 0.35)
                        sessionControls(showsOverview: false)
                    }
                } else {
                    sessionControls(showsOverview: true, scrollsChrome: scrollsChrome)
                }
            }
        }
        .background { DetailWaveBackground() }
        .background {
            AppWindowSceneReader(kind: nil) { windowSession = $0 }
        }
        .sensoryFeedback(.success, trigger: setCompleteCount)
        .sensoryFeedback(.success, trigger: restTimerCompleted)
        .englishNavigationTitle(exercise.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Workout Insights", systemImage: "chart.bar.xaxis") {
                    // The phone scene APIs reject activation/destruction even
                    // when SwiftUI reports multiple-window support on Duo.
                    // Keep insights in the workout's scene so dismissal can
                    // preserve the active draft and rest timer.
                    if supportsMultipleWindows && UIDevice.current.userInterfaceIdiom != .phone
                        && !ProcessInfo.processInfo.arguments.contains("--ui-design-map-insights-sheet") {
                        if !AppWindowRouter.shared.openInsights(from: windowSession, openWindow: openWindow) {
                            showingInsights = true
                        }
                    } else {
                        showingInsights = true
                    }
                }
                .accessibilityIdentifier("workout-session-insights")
            }
            if viewModel.supportsWeight {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        let newUnit: WeightUnit = weightUnit == .kg ? .lb : .kg
                        viewModel.convertWeightUnit(from: weightUnit, to: newUnit)
                        weightUnitRaw = newUnit.rawValue
                        coachTask?.cancel()
                        coachRequest = nil
                        coachReply = nil
                    } label: {
                        Text(weightUnit.displayName.uppercased())
                            .font(.caption.weight(.bold))
                    }
                    .accessibilityIdentifier("workout-weight-unit-button")
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { saveWorkout() }
                    .disabled(viewModel.completedSetCount == 0)
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("workout-session-done")
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if isInputFieldFocused {
                keyboardDismissBar
            }
        }
        .onAppear {
            if !didPrepareSession {
                viewModel.loadPreviousSets(from: exerciseRecords, weightUnit: weightUnit)
                if let templateEntry {
                    viewModel.applyTemplateDefaults(templateEntry, weightUnit: weightUnit)
                }
                skipToFirstIncompleteSet()
                if let draft = draftToRestore,
                   let endDate = draft.restEndDate,
                   endDate.timeIntervalSince1970.isFinite,
                   let duration = draft.restTotalDuration, (0...3600).contains(duration),
                   let index = draft.restingSetIndex,
                   viewModel.sets.indices.contains(index), viewModel.sets[index].isCompleted {
                    currentSetIndex = index
                    showRestTimer = true
                    let setID = viewModel.sets[index].id
                    restTimer.restore(endDate: endDate, totalDuration: duration) { [viewModel] elapsed in
                        viewModel.recordActualRest(after: setID, seconds: elapsed)
                    }
                }
                didPrepareSession = true
            }
            startSessionTimer()
            if showRestTimer { startRestActivity() }
        }
        .onDisappear {
            coachTask?.cancel()
            sessionTimerTask?.cancel()
            sessionTimerTask = nil
            restActivity.end(sessionStartedAt: viewModel.sessionStartTime)
        }
        .onChange(of: restTimer.completionCount) { _, _ in
            finishRest()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active { restTimer.refresh() }
            if newPhase == .background || newPhase == .inactive {
                persistSessionDraft()
            }
        }
        .onChange(of: viewModel.sets) { _, _ in persistSessionDraft() }
        .onChange(of: viewModel.memo) { _, _ in persistSessionDraft() }
        .onChange(of: restTimer.endDate) { _, _ in persistSessionDraft() }
        .onChange(of: showRestTimer) { _, _ in persistSessionDraft() }
        .confirmationDialog(
            isTemplateIntermediate ? "End Exercise?" : "End Workout?",
            isPresented: $showEndConfirmation,
            titleVisibility: .visible
        ) {
            Button(isTemplateIntermediate ? "End Exercise" : "End Workout", role: .destructive) {
                saveWorkout()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(isTemplateIntermediate
                 ? "Save completed sets and move to next exercise?"
                 : "Save and finish this workout?")
        }
        .sheet(isPresented: $showLastSetOptions) {
            allSetsDoneSheet
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .interactiveDismissDisabled()
        }
        .alert("Validation Error", isPresented: .init(
            get: { viewModel.validationError != nil },
            set: { if !$0 { viewModel.validationError = nil } }
        )) {
            Button("OK") { viewModel.validationError = nil }
        } message: {
            Text(viewModel.validationError ?? "")
        }
        .sheet(isPresented: $showingShareSheet, onDismiss: {
            if let onWorkoutFinished { onWorkoutFinished() }
            else { dismiss() }
        }) {
            WorkoutCompletionSheet(
                shareData: shareData,
                weightUnit: weightUnit,
                exerciseName: exercise.localizedName,
                setCount: viewModel.completedSetCount,
                effortSuggestion: effortSuggestion,
                records: savedRecord.map { [$0] } ?? [],
                onDismiss: { selectedEffort in
                    if let effort = selectedEffort, (1...10).contains(effort) {
                        savedRecord?.applyUserEffort(effort)
                        savedRecord?.refreshAutoIntensity(exerciseType: exercise.inputType, history: exerciseRecords)
                    }
                    showingShareSheet = false
                }
            )
            .presentationDetents([.large])
        }
        .sheet(isPresented: $showingInsights) {
            NavigationStack {
                WeeklyStatsDetailView()
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close", systemImage: "xmark") { showingInsights = false }
                                .labelStyle(.iconOnly)
                                .accessibilityIdentifier("workout-insights-close")
                        }
                    }
            }
            .presentationDetents([.large])
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        VStack(spacing: DS.Spacing.sm) {
            // Template exercise progress
            if let info = templateInfo {
                HStack(spacing: DS.Spacing.xs) {
                    Text("Exercise \(info.exerciseNumber) of \(info.totalExercises)")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    // Exercise progress dots
                    HStack(spacing: 4) {
                        ForEach(0..<info.totalExercises, id: \.self) { i in
                            Circle()
                                .fill(i < info.exerciseNumber ? DS.Color.activity : Color.gray.opacity(0.3))
                                .frame(width: 6, height: 6)
                        }
                    }
                }
                .foregroundStyle(DS.Color.textSecondary)
                .padding(.horizontal, DS.Spacing.lg)
                .padding(.top, DS.Spacing.sm)
            }

            // Set progress dots
            HStack(spacing: 6) {
                ForEach(0..<totalSets, id: \.self) { i in
                    Circle()
                        .fill(dotColor(for: i))
                        .frame(width: 10, height: 10)
                }

                // Animated extra dot placeholder
                if totalSets < maxProgressDots {
                    Circle()
                        .strokeBorder(.tertiary, lineWidth: 1)
                        .frame(width: 10, height: 10)
                }
            }
            .padding(.top, templateInfo == nil ? DS.Spacing.sm : 0)

            HStack {
                Text("Set \((currentSetIndex + 1).formattedWithSeparator) of \(totalSets.formattedWithSeparator)")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(DS.Color.textSecondary)

                Spacer()

                Text(formattedElapsedTime)
                    .font(.caption.weight(.medium).monospacedDigit())
                    .foregroundStyle(DS.Color.textSecondary)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, DS.Spacing.lg)

            Divider()
        }
        .accessibilityIdentifier("workout-session-screen")
    }

    private func dotColor(for index: Int) -> Color {
        if viewModel.sets.indices.contains(index), viewModel.sets[index].isCompleted {
            return DS.Color.activity
        } else if index == currentSetIndex {
            return DS.Color.activity.opacity(0.4)
        } else {
            return .gray.opacity(0.2)
        }
    }

    // MARK: - Set Input Content

    private func sessionControls(showsOverview: Bool, scrollsChrome: Bool = false) -> some View {
        VStack(spacing: 0) {
            ScrollViewReader { scrollProxy in
                ScrollView {
                    VStack(spacing: DS.Spacing.lg) {
                        if scrollsChrome { topBar }
                        if showRestTimer {
                            restTimerContent
                        } else {
                            setInputContent
                        }
                        if scrollsChrome && !isInputFieldFocused { bottomAction }
                        if showsOverview && !isInputFieldFocused {
                            sessionOverview
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .contentShape(Rectangle())
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("workout-session-controls")
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: showRestTimer) { wasResting, isResting in
                    if wasResting && !isResting && dynamicTypeSize.isAccessibilitySize
                        && exercise.inputType == .setsRepsWeight
                        && viewModel.sets.indices.contains(currentSetIndex) {
                        var transaction = Transaction(animation: nil)
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            scrollProxy.scrollTo("workout-paired-inputs", anchor: .top)
                        }
                    }
                }
            }
            if !scrollsChrome || isInputFieldFocused {
                bottomAction.background(.regularMaterial)
            }
        }
        .animation(reduceMotion ? nil : DS.Animation.standard, value: showRestTimer)
    }

    private var sessionOverview: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            Label { Text(exercise.localizedName) } icon: {
                WorkoutSymbolView(symbol: exercise.workoutSymbol, size: 24)
            }
                .font(.title2.bold())
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("Previous Workout")
                .font(DS.Typography.sectionTitle)
            WorkoutNoteSection(exerciseID: exercise.id)
            if viewModel.previousSets.isEmpty {
                Text("No previous sets for this exercise")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(viewModel.previousSets.enumerated()), id: \.offset) { index, previous in
                    HStack {
                        Text("Set \(index + 1)")
                            .font(.subheadline)
                        Spacer()
                        previousBadge(previous)
                    }
                    .padding(.vertical, DS.Spacing.sm)
                }

            }
        }
        .padding(DS.Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("workout-session-overview")
    }

    private var setInputContent: some View {
        VStack(spacing: DS.Spacing.xl) {
            currentSetInputFields
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.vertical, DS.Spacing.md)
    }

    @ViewBuilder
    private func previousBadge(_ prev: PreviousSetInfo) -> some View {
        HStack(spacing: DS.Spacing.xs) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.caption2)
            if viewModel.supportsWeight, let w = prev.weight, w > 0, let r = prev.reps {
                Text("\(weightUnit.fromKg(w), specifier: "%.1f")\(weightUnit.displayName) × \(r.formattedWithSeparator)")
                    .font(.caption)
            } else if let r = prev.reps {
                Text("\(r.formattedWithSeparator) reps")
                    .font(.caption)
            }
            if let duration = prev.duration, duration.isFinite, duration >= 0 {
                Text(Duration.seconds(duration).formatted(.time(pattern: .minuteSecond)))
                    .font(.caption.monospacedDigit())
            }
            if let distance = prev.distance, distance.isFinite, distance >= 0 {
                Text(Measurement(value: distance, unit: UnitLength.kilometers).formatted())
                    .font(.caption)
            }
        }
        .foregroundStyle(DS.Color.textSecondary)
        .padding(.horizontal, DS.Spacing.md)
        .padding(.vertical, DS.Spacing.xs)
        .background(.ultraThinMaterial, in: Capsule())
    }

    @ViewBuilder
    private var currentSetInputFields: some View {
        if viewModel.sets.indices.contains(currentSetIndex) {
            let setBinding = $viewModel.sets[currentSetIndex]
            let setID = setBinding.wrappedValue.id
            let showsAddedWeight = addedWeightSetIDs.contains(setID) || !setBinding.wrappedValue.weight.isEmpty

            VStack(spacing: DS.Spacing.lg) {
                if let target = setBinding.wrappedValue.plannedReps {
                    Stepper(value: Binding(
                        get: { setBinding.wrappedValue.plannedReps ?? target },
                        set: { setBinding.wrappedValue.plannedReps = $0 }
                    ), in: 1...1000) {
                        Text("Planned reps: \(target)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityIdentifier("workout-session-planned-reps")
                    .accessibilityLabel(Text("Planned reps: \(target)"))
                }
                if let request = coachRequest, request.setNumber == currentSetIndex,
                   let reply = coachReply, coachChoice == nil,
                   viewModel.coachRequest(after: currentSetIndex - 1, unit: weightUnit, id: request.id) == request {
                    coachCard(request, reply: reply)
                } else if viewModel.recommendationSetIndex == currentSetIndex,
                   let recommendation = viewModel.pendingWeightRecommendation {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        Text(recommendation.reason.displayName)
                            .font(.caption)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("workout-session-recommendation-reason")
                        let weight = weightUnit.fromKg(recommendation.weight)
                            .formatted(.number.precision(.fractionLength(0...1)))
                        let enteredWeight = Double(setBinding.wrappedValue.weight).map { weightUnit.toKg($0) }
                        if enteredWeight.map({ abs($0 - recommendation.weight) > 0.01 }) ?? true {
                            Button("Apply \(weight) \(weightUnit.displayName)") {
                                _ = viewModel.applyWeightRecommendation(weightUnit: weightUnit)
                            }
                            .buttonStyle(.bordered)
                            .accessibilityIdentifier("workout-session-apply-recommendation")
                        }
                    }
                    .padding(DS.Spacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
                }
                switch exercise.inputType {
                case .setsRepsWeight:
                    weightRepsInput(set: setBinding)
                case .setsReps:
                    Button(showsAddedWeight ? String(localized: "Remove Weight") : String(localized: "Add Weight")) {
                        if showsAddedWeight {
                            addedWeightSetIDs.remove(setID)
                            setBinding.wrappedValue.weight = ""
                        } else {
                            addedWeightSetIDs.insert(setID)
                        }
                    }
                    .accessibilityIdentifier("workout-session-toggle-weight")
                    if !showsAddedWeight {
                        repsOnlyInput(set: setBinding)
                    } else {
                        Text("Added Weight")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        weightRepsInput(set: setBinding)
                    }
                case .durationDistance:
                    durationDistanceInput(set: setBinding)
                case .durationIntensity:
                    durationIntensityInput(set: setBinding)
                case .roundsBased:
                    roundsBasedInput(set: setBinding)
                }

                SetRPEPickerView(rpe: Binding(
                    get: { setBinding.wrappedValue.rpe },
                    set: {
                        setBinding.wrappedValue.rpe = $0
                        setBinding.wrappedValue.rpeSourceRaw = $0 == nil ? nil : "user"
                    }
                ))
                    .id(setID)
                    .padding(.horizontal, DS.Spacing.md)
            }
            .onChange(of: setBinding.wrappedValue.weight, initial: true) { _, weight in
                if !weight.isEmpty { addedWeightSetIDs.insert(setID) }
            }
            .onChange(of: setID) { _, newID in
                if !setBinding.wrappedValue.weight.isEmpty { addedWeightSetIDs.insert(newID) }
            }
        }
    }

    // MARK: - Input Fields (by type)

    private func weightRepsInput(set: Binding<EditableSet>) -> some View {
        VStack(spacing: DS.Spacing.lg) {
            // Weight section — large display + ± buttons
            stepperField(
                label: weightUnit.displayName.uppercased(),
                value: set.weight,
                placeholder: "0",
                keyboardType: .decimalPad,
                stepButtons: [
                    ("-2.5", { adjustDecimalValue(set.weight, by: -2.5, min: 0, max: weightUnit.fromKg(500)) }),
                    ("+2.5", { adjustDecimalValue(set.weight, by: 2.5, min: 0, max: weightUnit.fromKg(500)) })
                ]
            )

            Divider()
                .padding(.horizontal, DS.Spacing.xl)

            // Reps section — large display + ± buttons
            stepperField(
                label: "REPS",
                value: set.reps,
                placeholder: "0",
                keyboardType: .numberPad,
                stepButtons: [
                    ("-1", { adjustIntValue(set.reps, by: -1, min: 1, max: 100) }),
                    ("+1", { adjustIntValue(set.reps, by: 1, min: 1, max: 100) })
                ]
            )

            Divider()
                .padding(.horizontal, DS.Spacing.xl)
        }
        .id("workout-paired-inputs")
    }

    private func repsOnlyInput(set: Binding<EditableSet>) -> some View {
        VStack(spacing: DS.Spacing.lg) {
            stepperField(
                label: "REPS",
                value: set.reps,
                placeholder: "0",
                keyboardType: .numberPad,
                stepButtons: [
                    ("-1", { adjustIntValue(set.reps, by: -1, min: 1, max: 100) }),
                    ("+1", { adjustIntValue(set.reps, by: 1, min: 1, max: 100) })
                ]
            )

            Divider()
                .padding(.horizontal, DS.Spacing.xl)
        }
    }

    private func durationDistanceInput(set: Binding<EditableSet>) -> some View {
        let unit = viewModel.exercise.cardioSecondaryUnit ?? .km
        return VStack(spacing: DS.Spacing.lg) {
            stepperField(
                label: "MINUTES",
                value: set.duration,
                placeholder: "0",
                keyboardType: .numberPad,
                stepButtons: [
                    ("-1", { adjustIntValue(set.duration, by: -1, min: 0, max: 480) }),
                    ("+1", { adjustIntValue(set.duration, by: 1, min: 0, max: 480) })
                ]
            )

            if let config = unit.stepperConfig {
                Divider()
                    .padding(.horizontal, DS.Spacing.xl)

                if unit.usesDistanceField {
                    stepperField(
                        label: config.label,
                        value: set.distance,
                        placeholder: "0",
                        keyboardType: unit.keyboardType,
                        stepButtons: [
                            ("-\(config.step.formatted())", { adjustDecimalValue(set.distance, by: -config.step, min: config.min, max: config.max) }),
                            ("+\(config.step.formatted())", { adjustDecimalValue(set.distance, by: config.step, min: config.min, max: config.max) })
                        ]
                    )
                } else if unit.usesRepsField {
                    stepperField(
                        label: config.label,
                        value: set.reps,
                        placeholder: "0",
                        keyboardType: .numberPad,
                        stepButtons: [
                            ("-\(Int(config.step))", { adjustIntValue(set.reps, by: -Int(config.step), min: Int(config.min), max: Int(config.max)) }),
                            ("+\(Int(config.step))", { adjustIntValue(set.reps, by: Int(config.step), min: Int(config.min), max: Int(config.max)) })
                        ]
                    )
                }
            }

            Divider()
                .padding(.horizontal, DS.Spacing.xl)
        }
    }

    private func durationIntensityInput(set: Binding<EditableSet>) -> some View {
        VStack(spacing: DS.Spacing.lg) {
            VStack(spacing: DS.Spacing.sm) {
                Text(set.wrappedValue.isCompleted
                     ? String(localized: "COMPLETED")
                     : String(localized: "ELAPSED"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .tracking(1.2)

                if set.wrappedValue.isCompleted {
                    // Show recorded duration for completed sets (stored as seconds)
                    let totalSecs = Int(set.wrappedValue.duration) ?? 0
                    Text(String(format: "%d:%02d", totalSecs / 60, totalSecs % 60))
                        .font(.system(size: inputFontSize, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(DS.Color.primaryText)
                } else if let startDate = viewModel.setTimerStarts[set.wrappedValue.id] {
                    // Live count-up timer — capture startDate outside TimelineView
                    // to avoid observation dependency on the entire dictionary.
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let elapsed = Int(context.date.timeIntervalSince(startDate))
                        let mins = elapsed / 60
                        let secs = elapsed % 60
                        Text(String(format: "%d:%02d", mins, secs))
                            .font(.system(size: inputFontSize, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(DS.Color.primaryText)
                            .contentTransition(.numericText())
                    }
                } else {
                    Text("0:00")
                        .font(.system(size: inputFontSize, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(DS.Color.primaryText)
                }
            }
            .frame(maxWidth: .infinity)

            Divider()
                .padding(.horizontal, DS.Spacing.xl)
        }
    }

    private func roundsBasedInput(set: Binding<EditableSet>) -> some View {
        VStack(spacing: DS.Spacing.lg) {
            stepperField(
                label: "ROUNDS",
                value: set.reps,
                placeholder: "0",
                keyboardType: .numberPad,
                stepButtons: [
                    ("-1", { adjustIntValue(set.reps, by: -1, min: 1, max: 100) }),
                    ("+1", { adjustIntValue(set.reps, by: 1, min: 1, max: 100) })
                ]
            )

            Divider()
                .padding(.horizontal, DS.Spacing.xl)

            stepperField(
                label: "SECONDS",
                value: set.duration,
                placeholder: "0",
                keyboardType: .numberPad,
                stepButtons: [
                    ("-10", { adjustIntValue(set.duration, by: -10, min: 0, max: 3600) }),
                    ("+10", { adjustIntValue(set.duration, by: 10, min: 0, max: 3600) })
                ]
            )

            Divider()
                .padding(.horizontal, DS.Spacing.xl)
        }
    }

    // MARK: - Stepper Field

    private func stepperField(
        label: String,
        value: Binding<String>,
        placeholder: String,
        keyboardType: UIKeyboardType,
        stepButtons: [(String, () -> Void)]
    ) -> some View {
        let fieldIdentifier = "workout-session-field-\(label.lowercased().replacingOccurrences(of: " ", with: "-"))"
        return VStack(spacing: DS.Spacing.sm) {
            Text(label)
                .font(.caption.weight(.bold))
                .foregroundStyle(DS.Color.textSecondary)

            TextField(placeholder, text: value)
                .font(.system(size: inputFontSize, weight: .bold, design: .rounded))
                .multilineTextAlignment(.center)
                .keyboardType(keyboardType)
                .submitLabel(.done)
                .focused($isInputFieldFocused)
                .onSubmit { isInputFieldFocused = false }
                .foregroundStyle(DS.Color.activity)
                .accessibilityIdentifier(fieldIdentifier)

            HStack(spacing: DS.Spacing.sm) {
                ForEach(Array(stepButtons.enumerated()), id: \.offset) { _, button in
                    Button(action: button.1) {
                        Text(button.0)
                            .font(.body.weight(.medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity, minHeight: 40)
                    }
                    .buttonStyle(.bordered)
                    .tint(.secondary)
                }
            }
            .padding(.horizontal, DS.Spacing.xxl)
        }
    }

    // MARK: - Value Adjusters

    private func adjustDecimalValue(_ binding: Binding<String>, by delta: Double, min minVal: Double, max maxVal: Double) {
        let trimmed = binding.wrappedValue.trimmingCharacters(in: .whitespaces)
        let current = trimmed.isEmpty ? 0 : (Double(trimmed) ?? 0)
        let newValue = Swift.max(minVal, Swift.min(maxVal, current + delta))
        // Remove trailing .0 for whole numbers
        if newValue.truncatingRemainder(dividingBy: 1) == 0 {
            binding.wrappedValue = String(format: "%.0f", newValue)
        } else {
            binding.wrappedValue = String(format: "%.1f", newValue)
        }
    }

    private func adjustIntValue(_ binding: Binding<String>, by delta: Int, min minVal: Int, max maxVal: Int) {
        let trimmed = binding.wrappedValue.trimmingCharacters(in: .whitespaces)
        let current = trimmed.isEmpty ? 0 : (Int(trimmed) ?? 0)
        let newValue = Swift.max(minVal, Swift.min(maxVal, current + delta))
        binding.wrappedValue = String(newValue)
    }

    // MARK: - Rest Timer Content

    private var restTimerContent: some View {
        VStack(spacing: DS.Spacing.xxl) {
            Spacer()

            Text("Rest")
                .font(.title3.weight(.medium))
                .foregroundStyle(DS.Color.textSecondary)

            // Completed set summary
            if viewModel.sets.indices.contains(currentSetIndex),
               viewModel.sets[currentSetIndex].isCompleted {
                completedSetSummary
            }

            // Circular timer
            circularTimer

            if let request = coachRequest, let reply = coachReply {
                coachCard(request, reply: reply)
            }

            // Controls
            restControls

            Spacer()
        }
    }

    private func coachPair(_ target: NextSetRequest.Target) -> String {
        let value = weightUnit.fromKg(target.kg).formatted(.number.precision(.fractionLength(0...2)))
        let reps = String(localized: "\(target.reps) reps")
        return target.kg > 0 ? "\(value) \(weightUnit.displayName) × \(reps)" : reps
    }

    private func coachCard(_ request: NextSetRequest, reply: NextSetReply) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text("AI suggestion").font(.caption.bold()).foregroundStyle(Color.accentColor)
            Text(coachPair(coachChoice ?? reply.target)).font(.title2.bold()).monospacedDigit()
            Text("Plan \(coachPair(request.plan))").font(.caption).foregroundStyle(.secondary)
            Text(request.reason(for: reply)).font(.subheadline)
            Text("Today").font(.caption)
            Text(coachPair(request.current.actual) + effortLabel(request.current)).font(.caption)
            if let previous = reply.previous {
                Text("Previous workout").font(.caption)
                Text(coachPair(previous.actual) + effortLabel(previous))
                    .font(.caption)
            }
            if coachChoice == nil {
                HStack {
                    Button("Keep") { chooseCoachTarget(request.plan, request: request) }
                        .accessibilityIdentifier("workout-next-set-keep")
                    if reply.target != request.plan {
                        Button("Apply") { chooseCoachTarget(reply.target, request: request) }
                            .buttonStyle(.borderedProminent)
                            .accessibilityIdentifier("workout-next-set-apply")
                    }
                }
            } else {
                Text("Selected").font(.caption)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.md)
        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: DS.Radius.md))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("workout-next-set-coach")
    }

    private func effortLabel(_ result: NextSetRequest.SetResult) -> String {
        guard let rpe = result.rpe else { return "" }
        let value = RPELevel.format(rpe)
        return result.estimated ? String(localized: " · Estimated RPE \(value)") : " · RPE \(value)"
    }

    private func chooseCoachTarget(_ target: NextSetRequest.Target, request: NextSetRequest) {
        let selected = NextSetReply(id: request.id, target: target, previous: coachReply?.previous)
        if viewModel.applyCoach(selected, request: request, unit: weightUnit) {
            coachChoice = target
            viewModel.dismissWeightRecommendation()
            persistSessionDraft()
        } else {
            coachReply = nil
        }
    }

    @State private var restTimer = RestTimerViewModel()
    @State private var restActivity = WorkoutRestActivity()
    private var restSecondsRemaining: Int { restTimer.secondsRemaining }
    private var restTotalSeconds: Int { restTimer.defaultDuration }

    private var completedSetSummary: some View {
        let set = viewModel.sets[currentSetIndex]
        let formattedReps = Int(set.reps).map(\.formattedWithSeparator) ?? set.reps
        return HStack(spacing: DS.Spacing.sm) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(DS.Color.activity)
            if viewModel.supportsWeight, let weight = Double(set.weight), weight > 0, !set.reps.isEmpty {
                Text("\(set.weight)\(weightUnit.displayName) × \(formattedReps) reps")
                    .font(.headline)
            } else if !set.reps.isEmpty {
                Text("\(formattedReps) reps")
                    .font(.headline)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("workout-session-completed-set-summary")
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.vertical, DS.Spacing.md)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.sm))
    }

    private var circularTimer: some View {
        ZStack {
            Circle()
                .stroke(.tertiary, lineWidth: 8)

            Circle()
                .trim(from: 0, to: restProgress)
                .stroke(DS.Color.activity, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .linear(duration: 1), value: restSecondsRemaining)

            VStack(spacing: DS.Spacing.xxs) {
                Text(restTimeString)
                    .accessibilityIdentifier("workout-session-rest-countdown")
                    .font(.system(size: inputFontSize, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
        }
        .frame(width: min(timerDiameter, 320), height: min(timerDiameter, 320))
    }

    private var restProgress: Double {
        guard restTotalSeconds > 0 else { return 0 }
        return Double(restSecondsRemaining) / Double(restTotalSeconds)
    }

    private var restTimeString: String {
        let mins = restSecondsRemaining / 60
        let secs = restSecondsRemaining % 60
        return String(format: "%d:%02d", mins, secs)
    }

    private var restControls: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: DS.Spacing.md))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.md))
        return layout {
            Button {
                let maxRestSeconds = 3600 // 1 hour cap
                guard restTotalSeconds + 30 <= maxRestSeconds else { return }
                restTimer.addTime(30)
                if let endDate = restTimer.endDate {
                    restActivity.update(endDate: endDate, totalDuration: restTotalSeconds)
                }
            } label: {
                Text("+30s")
                    .font(.body.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.bordered)
            .tint(.secondary)
            .accessibilityIdentifier("workout-session-add-rest")

            Button {
                finishRest()
            } label: {
                Text("Skip")
                    .font(.body.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.borderedProminent)
            .foregroundStyle(DS.Color.onActivity)
            .tint(DS.Color.activity)
            .accessibilityIdentifier("workout-session-skip-rest")

            Button {
                showEndConfirmation = true
            } label: {
                Text("End")
                    .font(.body.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.bordered)
            .tint(.red)
        }
        .padding(.horizontal, DS.Spacing.xl)
    }

    // MARK: - Bottom Action

    private var bottomAction: some View {
        VStack(spacing: 0) {
            Divider()
            if !showRestTimer {
                Button {
                    completeCurrentSet()
                } label: {
                    HStack(spacing: DS.Spacing.sm) {
                        Image(systemName: "checkmark.circle.fill")
                        Text("Complete Set")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, DS.Spacing.lg)
                }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(DS.Color.onActivity)
                .tint(DS.Color.activity)
                .accessibilityIdentifier("workout-session-complete-set")
                .padding(.horizontal, DS.Spacing.lg)
                .padding(.vertical, DS.Spacing.md)
            }
        }
    }

    private var keyboardDismissBar: some View {
        HStack {
            Spacer()
            Button("Done") {
                isInputFieldFocused = false
            }
            .font(.body.weight(.semibold))
            .accessibilityIdentifier("workout-keyboard-done-button")
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.top, DS.Spacing.sm)
        .padding(.bottom, DS.Spacing.sm)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) {
            Divider()
        }
    }

    // MARK: - All Sets Done Sheet

    private var allSetsDoneSheet: some View {
        ScrollView {
            allSetsDoneContent
        }
        .scrollBounceBehavior(.basedOnSize)
        .accessibilityIdentifier("workout-session-last-set-sheet")
    }

    private var allSetsDoneContent: some View {
        VStack(spacing: DS.Spacing.lg) {
            VStack(spacing: DS.Spacing.xs) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title)
                    .foregroundStyle(DS.Color.activity)

                Text("All Sets Done")
                    .font(.headline)
            }
            .padding(.top, DS.Spacing.md)

            if viewModel.shouldSuggestLevelUp {
                HStack(spacing: DS.Spacing.sm) {
                    Image(systemName: "star.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.mint)
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Text("Level Up!")
                            .font(.subheadline.weight(.semibold))
                        Text("Great progress! Consider increasing weight next time.")
                            .font(.caption)
                            .foregroundStyle(DS.Color.textSecondary)
                    }
                }
                .padding(DS.Spacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.mint.opacity(0.1), in: RoundedRectangle(cornerRadius: DS.Radius.md))
                .padding(.horizontal, DS.Spacing.lg)
            }

            VStack(spacing: DS.Spacing.sm) {
                Button {
                    showLastSetOptions = false
                    addExtraSet()
                } label: {
                    HStack {
                        Image(systemName: "plus.circle.fill")
                        Text("+1 Set")
                    }
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .tint(DS.Color.activity)
                .accessibilityIdentifier("workout-session-add-set")

                if let info = templateInfo, info.nextExerciseName != nil {
                    // Template intermediate: advance to next exercise
                    Button {
                        showLastSetOptions = false
                        saveWorkout()
                    } label: {
                        HStack {
                            Text("Next Exercise")
                            Image(systemName: "arrow.right")
                        }
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .foregroundStyle(DS.Color.onActivity)
                    .tint(DS.Color.activity)
                    .accessibilityIdentifier("workout-session-finish")
                } else {
                    // Standalone or last exercise in template
                    Button {
                        showLastSetOptions = false
                        saveWorkout()
                    } label: {
                        Text("Finish Workout")
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(DS.Color.negative)
                    .foregroundStyle(DS.Color.onBrightAction)
                    .accessibilityIdentifier("workout-session-finish")
                }
            }
            .padding(.horizontal, DS.Spacing.lg)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, DS.Spacing.lg)
    }

    // MARK: - Actions

    private func completeCurrentSet() {
        isInputFieldFocused = false
        guard viewModel.sets.indices.contains(currentSetIndex) else { return }

        // For durationIntensity: stop timer and record elapsed seconds before validation
        if viewModel.exercise.inputType == .durationIntensity {
            if let elapsed = viewModel.stopTimer(for: viewModel.sets[currentSetIndex]) {
                let secs = max(1, Int(elapsed.rounded()))
                viewModel.sets[currentSetIndex].duration = "\(secs)"
            } else if viewModel.sets[currentSetIndex].duration.isEmpty {
                viewModel.validationError = String(localized: "Hold the plank for at least 1 second")
                return
            }
        }

        guard viewModel.validateSetForCompletion(at: currentSetIndex, weightUnit: weightUnit) else { return }

        // Mark set as completed
        viewModel.sets[currentSetIndex].isCompleted = true
        viewModel.prepareNextSetRecommendation(afterCompletingSetAt: currentSetIndex, weightUnit: weightUnit)
        setCompleteCount += 1

        let isLast = currentSetIndex >= totalSets - 1

        if isLast {
            showLastSetOptions = true
        } else {
            startRest()
        }
    }

    private func startRest() {
        coachTask?.cancel()
        coachReply = nil
        coachChoice = nil
        coachRequest = viewModel.coachRequest(after: currentSetIndex, unit: weightUnit, id: UUID())
        if let request = coachRequest {
            let history = NextSetCoachService.history(for: request, in: modelContext, before: viewModel.sessionStartTime)
            coachTask = Task {
                let reply = await NextSetCoachService.recommend(request, history: history)
                guard !Task.isCancelled, coachRequest?.id == request.id,
                      showRestTimer,
                      viewModel.coachRequest(after: request.setNumber - 1, unit: weightUnit, id: request.id) == request
                else { return }
                coachReply = reply
            }
        }
        let seconds = Int(viewModel.resolveRestDuration(forSetAt: currentSetIndex))
        showRestTimer = true
        let setID = viewModel.sets[currentSetIndex].id
        restTimer.start(seconds: seconds) { [viewModel] elapsed in
            viewModel.recordActualRest(after: setID, seconds: elapsed)
        }
        startRestActivity()
    }

    private func startRestActivity() {
        guard restTimer.isRunning, let endDate = restTimer.endDate else { return }
        restActivity.start(sessionStartedAt: viewModel.sessionStartTime, exerciseName: exercise.localizedName, setNumber: currentSetIndex + 1,
                           endDate: endDate, totalDuration: restTotalSeconds)
    }

    private func finishRest() {
        guard showRestTimer else { return }
        coachTask?.cancel()
        let completedSetIndex = currentSetIndex
        restTimer.stop()
        restActivity.end(sessionStartedAt: viewModel.sessionStartTime)
        showRestTimer = false
        restTimerCompleted += 1

        // Capture rest timer total for the completed set (before advancing)
        if viewModel.sets.indices.contains(completedSetIndex) {
            viewModel.sets[completedSetIndex].restDuration = TimeInterval(restTotalSeconds)
        }

        // Advance to next set
        currentSetIndex += 1

        // Prefill from previous set's values
        prefillCurrentSet()
        viewModel.prepareNextSetRecommendation(afterCompletingSetAt: completedSetIndex, weightUnit: weightUnit)
        if coachChoice != nil { viewModel.dismissWeightRecommendation() }
    }

    private func addExtraSet() {
        viewModel.addSet(weightUnit: weightUnit)
        startRest()
    }

    private func prefillCurrentSet() {
        guard viewModel.sets.indices.contains(currentSetIndex) else { return }

        // If set already has values from previous session, keep them
        let set = viewModel.sets[currentSetIndex]
        if !set.weight.isEmpty || !set.reps.isEmpty || !set.duration.isEmpty || !set.distance.isEmpty { return }

        // Otherwise copy from last completed set
        if let lastCompleted = viewModel.sets.prefix(currentSetIndex).last(where: \.isCompleted) {
            viewModel.sets[currentSetIndex].weight = lastCompleted.weight
            viewModel.sets[currentSetIndex].reps = lastCompleted.reps
            viewModel.sets[currentSetIndex].duration = lastCompleted.duration
            viewModel.sets[currentSetIndex].distance = lastCompleted.distance
        }
    }

    private func skipToFirstIncompleteSet() {
        if let idx = viewModel.sets.firstIndex(where: { !$0.isCompleted }) {
            currentSetIndex = idx
        }
    }

    // MARK: - Save

    private func persistSessionDraft() {
        // Scene transitions can be delayed or omitted when another display is
        // active. Save edited inputs too, and retain resumed drafts until commit.
        guard didPrepareSession, templateInfo == nil, !didCommitWorkout else { return }
        viewModel.saveDraft(
            restEndDate: showRestTimer ? restTimer.endDate : nil,
            restTotalDuration: showRestTimer ? restTotalSeconds : nil,
            restingSetIndex: showRestTimer ? currentSetIndex : nil
        )
    }

    private func saveWorkout() {
        isInputFieldFocused = false
        guard let record = viewModel.createValidatedRecord(
            weightUnit: weightUnit, usesLiveDuration: templateInfo != nil
        ) else { return }
        // Auto intensity — called BEFORE modelContext.insert so @Query history excludes this record
        let intensityService = WorkoutIntensityService()
        record.applySetBasedRPE(using: intensityService)
        let intensityResult = record.refreshAutoIntensity(
            exerciseType: exercise.inputType, history: exerciseRecords, using: intensityService
        )

        modelContext.insert(record)
        do {
            try modelContext.save()
        } catch {
            modelContext.delete(record)
            viewModel.validationError = String(localized: "Could not save the workout. Please try again.")
            return
        }
        didCommitWorkout = true
        restTimer.stop()
        restActivity.end(sessionStartedAt: viewModel.sessionStartTime)
        savedRecord = record
        onRecordSaved?(record.id)
        viewModel.didFinishSaving()
        WorkoutSessionViewModel.clearDraft()

        // Fire-and-forget HealthKit write
        WorkoutHealthKitWriter.write(record: record, exercise: exercise)

        // Template intermediate: advance to next exercise without share sheet
        if let onComplete = onExerciseCompleted {
            onComplete()
            return
        }

        // Standalone / last exercise: show effort + share sheet
        let recentEfforts = exerciseRecords
            .filter { $0.id != record.id && $0.exerciseDefinitionID == exercise.id && $0.rpe != nil }
            .sorted { $0.date > $1.date }
            .prefix(5)
            .compactMap(\.rpe)
        effortSuggestion = intensityService.suggestEffort(
            autoIntensityRaw: intensityResult?.rawScore,
            recentEfforts: recentEfforts
        )

        let shareData = buildShareData(from: record)
        self.shareData = shareData

        showingShareSheet = true
    }

    private func buildShareData(from record: ExerciseRecord) -> WorkoutShareData {
        let input = ExerciseRecordShareInput(
            exerciseType: record.exerciseType,
            date: record.date,
            duration: elapsedSeconds,
            bestCalories: record.bestCalories,
            completedSets: record.completedSets.map { set in
                ExerciseRecordShareInput.SetInput(
                    setNumber: set.setNumber,
                    weight: set.weight,
                    reps: set.reps,
                    duration: set.duration,
                    distance: set.distance,
                    setType: set.setType
                )
            }
        )
        return WorkoutShareService.buildShareData(from: input)
    }

    private var formattedElapsedTime: String {
        let mins = Int(elapsedSeconds) / 60
        let secs = Int(elapsedSeconds) % 60
        return String(format: "%d:%02d", mins, secs)
    }

    private func startSessionTimer() {
        sessionTimerTask?.cancel()
        sessionTimerTask = Task {
            while !Task.isCancelled {
                elapsedSeconds = Date().timeIntervalSince(viewModel.sessionStartTime)
                do {
                    try await Task.sleep(for: .seconds(1))
                } catch { break }
            }
        }
    }
}
