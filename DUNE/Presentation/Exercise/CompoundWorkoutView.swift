import SwiftUI
import SwiftData

struct CompoundWorkoutView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @AppStorage(WeightUnit.storageKey) private var weightUnitRaw = WeightUnit.kg.rawValue
    @State private var viewModel: CompoundWorkoutViewModel
    @State private var transitionTimer = RestTimerViewModel()
    @State private var setTimer = RestTimerViewModel()
    @State private var saveCount = 0
    @State private var elapsedSeconds: TimeInterval = 0
    @State private var sessionTimerTask: Task<Void, Never>?
    @State private var showingShareSheet = false
    @State private var shareData: WorkoutShareData?
    @State private var savedRecords: [ExerciseRecord] = []
    @State private var effortSuggestion: EffortSuggestion?

    @Query private var exerciseRecords: [ExerciseRecord]

    private var weightUnit: WeightUnit {
        WeightUnit(rawValue: weightUnitRaw) ?? .kg
    }

    let config: CompoundWorkoutConfig
    let onWorkoutSaved: () -> Void

    init(config: CompoundWorkoutConfig, onWorkoutSaved: @escaping () -> Void = {}) {
        self.config = config
        self.onWorkoutSaved = onWorkoutSaved
        self._viewModel = State(initialValue: CompoundWorkoutViewModel(config: config))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                roundIndicator
                exerciseTabs
                currentExerciseSection
                    .allowsHitTesting(!viewModel.isTransitioning)
                    .accessibilityHidden(viewModel.isTransitioning)
                actionButtons
                workoutSummary
                if dynamicTypeSize.isAccessibilitySize {
                    timerPanels
                }
            }
            .padding(.horizontal, DS.Spacing.lg)
            .padding(.bottom, DS.Spacing.lg)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !dynamicTypeSize.isAccessibilitySize {
                timerPanels
            }
        }
        .accessibilityIdentifier("compound-workout-screen")
        .background { DetailWaveBackground() }
        .animation(DS.Animation.snappy, value: setTimer.isRunning)
        .animation(DS.Animation.snappy, value: viewModel.isTransitioning)
        .sensoryFeedback(.success, trigger: saveCount)
        .sensoryFeedback(.success, trigger: setTimer.completionCount)
        .englishNavigationTitle(config.mode.rawValue.capitalized)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if viewModel.exerciseViewModels.contains(where: { $0.supportsWeight }) {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        let newUnit: WeightUnit = weightUnit == .kg ? .lb : .kg
                        for session in viewModel.exerciseViewModels {
                            session.convertWeightUnit(from: weightUnit, to: newUnit)
                        }
                        weightUnitRaw = newUnit.rawValue
                    } label: {
                        Text(weightUnit.displayName.uppercased())
                            .font(.caption.weight(.bold))
                    }
                    .accessibilityIdentifier("workout-weight-unit-button")
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Finish") {
                    saveAll()
                }
                .disabled(viewModel.totalCompletedSets == 0)
                .fontWeight(.semibold)
                .accessibilityIdentifier("compound-workout-finish")
            }
        }
        .onAppear {
            restoreFromDraftIfNeeded()
            viewModel.loadPreviousSets(from: exerciseRecords)
            startSessionTimer()
        }
        .onDisappear {
            sessionTimerTask?.cancel()
            sessionTimerTask = nil
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background {
                viewModel.saveDraft()
            }
        }
        .alert("Validation Error", isPresented: .init(
            get: { viewModel.validationError != nil },
            set: { if !$0 { viewModel.validationError = nil } }
        )) {
            Button("OK") { viewModel.validationError = nil }
        } message: {
            Text(viewModel.validationError ?? "")
        }
        .sheet(isPresented: $showingShareSheet, onDismiss: { dismiss() }) {
            WorkoutCompletionSheet(
                shareData: shareData,
                weightUnit: weightUnit,
                exerciseName: config.mode.displayName,
                setCount: viewModel.totalCompletedSets,
                effortSuggestion: effortSuggestion,
                records: savedRecords,
                onDismiss: { effort in
                    if let effort, (1...10).contains(effort) {
                        for record in savedRecords {
                            record.applyUserEffort(effort)
                            if let exercise = config.exercises.first(where: { $0.id == record.exerciseDefinitionID }) {
                                record.refreshAutoIntensity(exerciseType: exercise.inputType, history: exerciseRecords)
                            }
                        }
                    }
                    showingShareSheet = false
                }
            )
            .presentationDetents([.large])
        }
    }

    // Keep large text panels in the same scrollable region as the inputs.
    private var timerPanels: some View {
        VStack(spacing: 0) {
            // Rest timer overlay
            if setTimer.isRunning {
                RestTimerView(timer: setTimer)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Transition timer overlay (between exercises)
            if viewModel.isTransitioning {
                transitionOverlay
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    // MARK: - Round Indicator

    private var roundIndicator: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.sm))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
        return layout {
            Image(systemName: config.mode == .superset ? "arrow.triangle.2.circlepath" : "repeat")
                .foregroundStyle(DS.Color.activity)

            Text("Round \(viewModel.currentRound) / \(config.totalRounds)")
                .font(.subheadline.weight(.semibold))

            if !dynamicTypeSize.isAccessibilitySize { Spacer() }

            // Session elapsed time
            Text(formattedElapsedTime)
                .font(.caption.weight(.medium).monospacedDigit())
                .foregroundStyle(DS.Color.textSecondary)
                .contentTransition(.numericText())
        }
        .padding(DS.Spacing.md)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.sm))
    }

    // MARK: - Exercise Tabs

    private var exerciseTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DS.Spacing.sm) {
                ForEach(config.exercises.indices, id: \.self) { index in
                    exerciseTab(index: index)
                }
            }
        }
    }

    private func exerciseTab(index: Int) -> some View {
        let exercise = config.exercises[index]
        let isCurrent = index == viewModel.currentExerciseIndex
        let vm = viewModel.exerciseViewModels[index]
        let completed = vm.completedSetCount

        return Button {
            withAnimation(DS.Animation.snappy) {
                guard index != viewModel.currentExerciseIndex else { return }
                setTimer.stop()
                transitionTimer.stop()
                viewModel.goToExercise(at: index)
            }
        } label: {
            VStack(spacing: DS.Spacing.xxs) {
                Text(exercise.localizedName)
                    .font(.caption.weight(isCurrent ? .bold : .regular))
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                    .fixedSize(horizontal: false, vertical: true)
                if completed > 0 {
                    Text("\(completed.formattedWithSeparator) sets")
                        .font(dynamicTypeSize.isAccessibilitySize ? .caption2 : .system(size: 9))
                        .foregroundStyle(DS.Color.textSecondary)
                }
            }
            .padding(.horizontal, DS.Spacing.md)
            .padding(.vertical, DS.Spacing.sm)
            .frame(minHeight: dynamicTypeSize.isAccessibilitySize ? 44 : nil)
            .background(
                isCurrent ? DS.Color.activity.opacity(0.15) : Color.secondary.opacity(0.08),
                in: RoundedRectangle(cornerRadius: DS.Radius.sm)
            )
            .foregroundStyle(isCurrent ? DS.Color.activity : theme.sandColor)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Current Exercise Section

    private var currentExerciseSection: some View {
        let vm = viewModel.currentViewModel
        let exercise = viewModel.currentExercise

        return VStack(alignment: .leading, spacing: DS.Spacing.md) {
            // Exercise header
            let headerLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.sm))
                : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
            headerLayout {
                Image(systemName: exercise.resolvedActivityType.iconName)
                    .font(.title2)
                    .foregroundStyle(exercise.resolvedActivityType.color)
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(exercise.localizedName)
                        .font(.title3.weight(.semibold))
                    let muscleLayout = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
                        : AnyLayout(HStackLayout(spacing: DS.Spacing.xs))
                    muscleLayout {
                        ForEach(exercise.primaryMuscles, id: \.self) { muscle in
                            Text(muscle.displayName)
                                .font(.caption2.weight(.medium))
                                .padding(.horizontal, DS.Spacing.sm)
                                .padding(.vertical, DS.Spacing.xxs)
                                .background(DS.Color.activity.opacity(0.15), in: Capsule())
                                .foregroundStyle(DS.Color.activity)
                        }
                    }
                }
                if !dynamicTypeSize.isAccessibilitySize { Spacer() }
            }

            // Set list for current exercise
            setListFor(vm: vm, exercise: exercise)
        }
    }

    private func setListFor(vm: WorkoutSessionViewModel, exercise: ExerciseDefinition) -> some View {
        VStack(spacing: 0) {
            if !dynamicTypeSize.isAccessibilitySize {
                // Column headers
                HStack(spacing: DS.Spacing.sm) {
                    Text("SET")
                        .frame(width: 24)
                    Text("PREV")
                        .frame(width: 56, alignment: .leading)
                    ExerciseSetColumnHeaders(exercise: exercise, weightUnit: weightUnit)
                    Spacer()
                    Text("")
                        .frame(width: 28)
                }
                .font(.caption2.weight(.bold))
                .foregroundStyle(DS.Color.textSecondary)
                .padding(.horizontal, DS.Spacing.sm)
                .padding(.bottom, DS.Spacing.xs)
            }

            ForEach(vm.sets.indices, id: \.self) { index in
                SetRowView(
                    editableSet: Binding(
                        get: { vm.sets[index] },
                        set: { vm.sets[index] = $0 }
                    ),
                    inputType: exercise.inputType,
                    previousSet: vm.previousSetInfo(for: vm.sets[index].setNumber),
                    weightUnit: weightUnit,
                    cardioUnit: exercise.cardioSecondaryUnit,
                    onComplete: {
                        if !vm.sets[index].isCompleted,
                           !vm.validateSetForCompletion(at: index, weightUnit: weightUnit) {
                            viewModel.validationError = vm.validationError
                            return
                        }
                        let completed = vm.toggleSetCompletion(at: index)
                        if completed {
                            let setID = vm.sets[index].id
                            setTimer.start(seconds: Int(vm.resolveRestDuration(forSetAt: index))) { elapsed in
                                vm.recordActualRest(after: setID, seconds: elapsed)
                            }
                        }
                    },
                    onFillFromPrevious: vm.previousSetInfo(for: vm.sets[index].setNumber) != nil ? {
                        vm.fillSetFromPrevious(at: index, weightUnit: weightUnit)
                    } : nil
                )
                .contextMenu {
                    Button(role: .destructive) {
                        withAnimation(DS.Animation.snappy) {
                            vm.removeSet(at: index)
                        }
                    } label: {
                        Label("Delete Set", systemImage: "trash")
                    }
                }

                if let target = vm.sets[index].plannedReps {
                    Stepper(value: Binding(
                        get: { vm.sets[index].plannedReps ?? target },
                        set: { vm.sets[index].plannedReps = $0 }
                    ), in: 1...1000) {
                        Text("Planned reps: \(target)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .disabled(vm.sets[index].isCompleted)
                }
                if vm.sets[index].isCompleted {
                    SetRPEPickerView(rpe: Binding(
                        get: { vm.sets[index].rpe },
                        set: {
                            vm.sets[index].rpe = $0
                            vm.sets[index].rpeSourceRaw = $0 == nil ? nil : "user"
                        }
                    ))
                    .id(vm.sets[index].id)
                    .padding(.horizontal, DS.Spacing.sm)
                    .padding(.bottom, DS.Spacing.xs)
                }
            }
        }
    }

    // MARK: - Action Buttons

    private var actionButtons: some View {
        VStack(spacing: DS.Spacing.sm) {
            // Add set to current exercise
            Button {
                withAnimation(DS.Animation.snappy) {
                    viewModel.currentViewModel.addSet(weightUnit: weightUnit)
                }
            } label: {
                Label("Add Set", systemImage: "plus.circle.fill")
                    .font(.body.weight(.medium))
                    .foregroundStyle(DS.Color.activity)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, DS.Spacing.md)
                    .background(
                        DS.Color.activity.opacity(0.08),
                        in: RoundedRectangle(cornerRadius: DS.Radius.sm)
                    )
            }
            .buttonStyle(.plain)

            // Next exercise button
            if !viewModel.isComplete {
                Button {
                    withAnimation(DS.Animation.snappy) {
                        guard !viewModel.isTransitioning else { return }
                        setTimer.stop()
                        viewModel.advanceToNextExercise()
                        if config.restBetweenExercises > 0 {
                            transitionTimer.start(seconds: config.restBetweenExercises)
                        } else {
                            viewModel.finishTransition()
                        }
                    }
                } label: {
                    let nextLabel = viewModel.isLastExerciseInRound
                        ? "Next Round →"
                        : "Next Exercise →"
                    Label(nextLabel, systemImage: "arrow.right.circle.fill")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, DS.Spacing.md)
                        .background(DS.Color.activity, in: RoundedRectangle(cornerRadius: DS.Radius.sm))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Workout Summary

    private var workoutSummary: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text("Summary")
                .font(.caption.weight(.medium))
                .foregroundStyle(DS.Color.textSecondary)

            ForEach(config.exercises.indices, id: \.self) { index in
                let exercise = config.exercises[index]
                let vm = viewModel.exerciseViewModels[index]
                let rowLayout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
                    : AnyLayout(HStackLayout())
                rowLayout {
                    Text(exercise.localizedName)
                        .font(.subheadline)
                    if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                    Text("\(vm.completedSetCount.formattedWithSeparator) sets")
                        .font(.caption)
                        .foregroundStyle(DS.Color.textSecondary)
                }
            }
        }
        .padding(DS.Spacing.md)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.sm))
    }

    // MARK: - Transition Overlay

    private var transitionOverlay: some View {
        VStack(spacing: DS.Spacing.md) {
            Text("Up Next")
                .font(.caption)
                .foregroundStyle(DS.Color.textSecondary)

            Text(viewModel.currentExercise.localizedName)
                .font(.title3.weight(.semibold))

            if transitionTimer.isRunning {
                Text(transitionTimer.formattedTime)
                    .font(DS.Typography.cardScore)
                    .foregroundStyle(theme.heroTextGradient)
                    .monospacedDigit()
                    .contentTransition(.numericText())

                ProgressView(value: transitionTimer.progress)
                    .tint(DS.Color.activity)
            }

            let controlLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.sm))
                : AnyLayout(HStackLayout(spacing: DS.Spacing.lg))
            controlLayout {
                if transitionTimer.isRunning {
                    Button {
                        transitionTimer.addTime(30)
                    } label: {
                        Text("+30s")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .tint(.secondary)
                }

                Button {
                    transitionTimer.stop()
                    viewModel.finishTransition()
                } label: {
                    Text("Start")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(DS.Color.onActivity)
                .tint(DS.Color.activity)
            }
        }
        .padding(DS.Spacing.lg)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.bottom, DS.Spacing.sm)
    }

    // MARK: - Save

    private func saveAll() {
        let records = viewModel.createAllRecords(weightUnit: weightUnit)
        guard !records.isEmpty else { return }
        // Build share data from the first (primary) record
        if let primary = records.first {
            let input = ExerciseRecordShareInput(
                exerciseType: config.mode.displayName,
                date: primary.date,
                duration: elapsedSeconds,
                bestCalories: records.compactMap(\.bestCalories).reduce(0, +),
                completedSets: records.flatMap { record in
                    record.completedSets.map { set in
                        ExerciseRecordShareInput.SetInput(
                            setNumber: set.setNumber,
                            weight: set.weight,
                            reps: set.reps,
                            duration: set.duration,
                            distance: set.distance,
                            setType: set.setType
                        )
                    }
                }
            )
            let data = WorkoutShareService.buildShareData(from: input)
            shareData = data
        }

        for record in records {
            modelContext.insert(record)
        }
        // Auto-compute session effort from per-set RPE
        for record in records {
            record.applySetBasedRPE()
            if let exercise = config.exercises.first(where: { $0.id == record.exerciseDefinitionID }) {
                record.refreshAutoIntensity(exerciseType: exercise.inputType, history: exerciseRecords)
            }
        }

        do {
            try modelContext.save()
        } catch {
            for record in records { modelContext.delete(record) }
            viewModel.didFinishSaving()
            viewModel.validationError = String(localized: "Could not save the workout. Please try again.")
            return
        }

        setTimer.stop()
        savedRecords = records
        CompoundWorkoutViewModel.clearDraft()
        onWorkoutSaved()

        let exerciseIDs = Set(records.compactMap(\.exerciseDefinitionID))
        let recentEfforts = exerciseRecords
            .filter { record in
                guard let id = record.exerciseDefinitionID else { return false }
                return !records.contains(where: { $0.id == record.id }) && exerciseIDs.contains(id) && record.rpe != nil
            }
            .sorted { $0.date > $1.date }
            .prefix(5)
            .compactMap(\.rpe)
        effortSuggestion = WorkoutIntensityService().suggestEffort(
            autoIntensityRaw: nil,
            recentEfforts: recentEfforts
        )

        viewModel.didFinishSaving()
        saveCount += 1

        // Fire-and-forget HealthKit write per record (non-blocking)
        for record in records {
            if let exercise = config.exercises.first(where: { $0.id == record.exerciseDefinitionID }) {
                WorkoutHealthKitWriter.write(record: record, exercise: exercise)
            }
        }

        showingShareSheet = true
    }

    // MARK: - Timer

    private var formattedElapsedTime: String {
        let mins = Int(elapsedSeconds) / 60
        let secs = Int(elapsedSeconds) % 60
        return String(format: "%d:%02d", mins, secs)
    }

    private func restoreFromDraftIfNeeded() {
        guard let draft = CompoundWorkoutDraft.load() else { return }
        guard viewModel.restoreFromDraft(draft) else {
            CompoundWorkoutDraft.clear()
            return
        }
    }

    private func startSessionTimer() {
        sessionTimerTask?.cancel()
        sessionTimerTask = Task {
            while !Task.isCancelled {
                elapsedSeconds = Date().timeIntervalSince(viewModel.sessionStartTime)
                do {
                    try await Task.sleep(for: .seconds(1))
                } catch {
                    break
                }
            }
        }
    }
}
