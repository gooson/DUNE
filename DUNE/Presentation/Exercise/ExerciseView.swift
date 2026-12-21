import SwiftUI
import SwiftData

private struct ExerciseStartConfig: Identifiable {
    let id = UUID()
    let exercise: ExerciseDefinition
    let templateEntry: TemplateEntry?
    var routine: WorkoutMenuRoutine? = nil
    var planEntryID: UUID? = nil
}

struct ExerciseView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var viewModel = ExerciseViewModel()
    @State private var showingExercisePicker = false
    @State private var exerciseStartConfig: ExerciseStartConfig?
    @State private var pendingDraft: WorkoutSessionDraft?
    @State private var showingTemplates = false
    @State private var showingCategories = false
    @State private var workoutSuggestion: WorkoutSuggestion?
    @State private var showingCompoundSetup = false
    @State private var compoundSetupDraft = CompoundWorkoutSetupDraft()
    @State private var compoundConfig: CompoundWorkoutConfig?
    @State private var templateConfig: TemplateWorkoutConfig?
    @State private var workoutReview = WorkoutReviewFlow()
    @State private var templatePlanLink = WorkoutTemplatePlanLink()
    @State private var templateLaunchError: String?
    @State private var completionCoordinator = WorkoutPlanCompletionCoordinator.shared
    @State private var recordToDelete: ExerciseRecord?
    @State private var healthKitWorkoutToDelete: WorkoutSummary?
    @State private var recordsByID: [UUID: ExerciseRecord] = [:]
    @State private var inspectedExercise: ExerciseListItem.Selection?
    @State private var sheetExercise: ExerciseListItem?
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ExerciseRecord.date, order: .reverse) private var manualRecords: [ExerciseRecord]
    @Query(sort: \CustomExercise.createdAt, order: .reverse) private var customExercises: [CustomExercise]
    @Query(sort: \ExerciseDefaultRecord.lastUsedDate, order: .reverse) private var exerciseDefaults: [ExerciseDefaultRecord]

    private let library: ExerciseLibraryQuerying = ExerciseLibraryService.shared
    private let recommendationService: WorkoutRecommending = WorkoutRecommendationService()

    var body: some View {
        let base = contentView

        return base
            .navigationDestination(isPresented: $showingTemplates) {
                WorkoutTemplateListView(
                    onStartTemplate: startFromTemplate,
                    onStartPlannedRoutine: startPlannedRoutine,
                    onStartPlannedTemplate: startPlannedTemplate
                )
                .fullScreenCover(item: $templateConfig, onDismiss: templateDidDismiss) { config in
                    plannedTemplateContainer(config)
                }
            }
            .navigationDestination(isPresented: $showingCategories) {
                UserCategoryManagementView()
            }
            .toolbar { toolbarContent }
            .workoutReviewHost(workoutReview)
            .sheet(isPresented: $showingExercisePicker) { exercisePickerSheet }
            .alert("Plan Update Pending", isPresented: Binding(
                get: { completionCoordinator.errorMessage != nil },
                set: { if !$0 { completionCoordinator.errorMessage = nil } }
            )) {
                Button("Retry Plan Update") { completionCoordinator.retry() }
                Button("Close", role: .cancel) {}
            } message: { Text(completionCoordinator.errorMessage ?? "") }
            .alert("Template Unavailable", isPresented: Binding(
                get: { templateLaunchError != nil },
                set: { if !$0 { templateLaunchError = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: { Text(templateLaunchError ?? "") }
            .sheet(item: $exerciseStartConfig, onDismiss: {
                pendingDraft = WorkoutSessionDraft.load()
                workoutReview.didDismiss()
            }) { config in
                exerciseStartSheet(config: config)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.hidden)
            }
            .sheet(isPresented: $showingCompoundSetup) {
                CompoundWorkoutSetupView(
                    library: library,
                    recentExerciseIDs: recentExerciseIDs,
                    onStart: { config in
                        compoundConfig = config
                    },
                    draft: $compoundSetupDraft
                )
            }
            .navigationDestination(item: $compoundConfig) { config in
                WorkoutHealthAccessGate(workoutName: String(localized: "Compound Workout")) {
                    CompoundWorkoutView(config: config, onWorkoutSaved: workoutReview.recordCompletion)
                }
            }
            .onChange(of: compoundConfig?.id) { oldValue, newValue in
                if oldValue != nil, newValue == nil { workoutReview.didDismiss() }
            }
            .task {
                completionCoordinator.retry()
                pendingDraft = WorkoutSessionDraft.load()
                rebuildRecordIndex()
                WorkoutTypeCorrectionStore.shared.backfillTitles(from: manualRecords)
                viewModel.manualRecords = manualRecords
                updateSuggestion()
                await viewModel.loadHealthKitWorkouts()
            }
            .onReceive(NotificationCenter.default.mainThreadPublisher(for: .appHealthDataDidRefresh)) { _ in
                Task { await viewModel.loadHealthKitWorkouts(preservingLoadedPages: true) }
            }
            .onChange(of: viewModel.allExercises.map(\.id)) { _, _ in
                inspectedExercise = inspectedExercise?.resolve(in: viewModel.allExercises).map(ExerciseListItem.Selection.init)
                if let sheetExercise, ExerciseListItem.Selection(sheetExercise).resolve(in: viewModel.allExercises) == nil {
                    self.sheetExercise = nil
                }
            }
            .onChange(of: manualRecords) { _, newValue in
                rebuildRecordIndex()
                WorkoutTypeCorrectionStore.shared.backfillTitles(from: newValue)
                viewModel.manualRecords = newValue
                updateSuggestion()
            }
            .waveRefreshable(
                color: DS.Color.activity
            ) {
                await viewModel.loadHealthKitWorkouts()
            }
            .background { DetailWaveBackground() }
            .englishNavigationTitle("Exercise")
            .alert(
                "Delete Exercise?",
                isPresented: Binding(
                    get: { healthKitWorkoutToDelete != nil },
                    set: { if !$0 { healthKitWorkoutToDelete = nil } }
                ),
                presenting: healthKitWorkoutToDelete
            ) { workout in
                Button("Delete", role: .destructive) {
                    deleteHealthKitWorkout(workout)
                }
                Button("Cancel", role: .cancel) {
                    healthKitWorkoutToDelete = nil
                }
            } message: { workout in
                Text("\(workout.localizedTitle) on \(workout.date.formatted(date: .abbreviated, time: .omitted)) will be permanently deleted from all your devices.")
            }
            .confirmDeleteRecord($recordToDelete, context: modelContext)
            .sheet(item: $sheetExercise) { selected in
                // The sheet owns its item until dismissal, including a cancelled drag.
                let item = ExerciseListItem.Selection(selected).resolve(in: viewModel.allExercises) ?? selected
                NavigationStack {
                    exerciseDetail(item)
                        .id(item.id)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Close", systemImage: "xmark") { sheetExercise = nil }
                                    .labelStyle(.iconOnly)
                                    .accessibilityIdentifier("exercise-inspector-close")
                            }
                        }
                }
            }
            .inspector(isPresented: Binding(
                get: { inspectedExercise != nil },
                set: { if !$0 { inspectedExercise = nil } }
            )) {
                workoutInspector(for: inspectedExercise?.resolve(in: viewModel.allExercises)) {
                    inspectedExercise = nil
                }
                .inspectorColumnWidth(min: 320, ideal: 420, max: 540)
            }
    }

    private func workoutInspector(
        for item: ExerciseListItem?,
        close: @escaping () -> Void
    ) -> some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let item {
                    exerciseDetail(item)
                        .id(item.id)
                }
                HStack {
                    Spacer()
                    Button("Done", action: close)
                        .accessibilityIdentifier("exercise-inspector-close")
                }
                .padding()
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if UIDevice.current.userInterfaceIdiom == .pad {
            ToolbarItem(placement: .topBarLeading) {
                Menu {
                    Button { showingTemplates = true } label: {
                        Label("Templates", systemImage: "list.clipboard")
                    }
                    .accessibilityIdentifier("exercise-toolbar-templates")
                    Button { showingCategories = true } label: {
                        Label("Categories", systemImage: "tag")
                    }
                    .accessibilityIdentifier("exercise-toolbar-categories")
                } label: {
                    Image(systemName: "ellipsis")
                        .accessibilityLabel("More")
                }
                .accessibilityIdentifier("exercise-toolbar-secondary")
            }
        } else {
            ToolbarItemGroup(placement: .topBarLeading) {
                NavigationLink {
                    WorkoutTemplateListView(
                        onStartTemplate: startFromTemplate,
                        onStartPlannedRoutine: startPlannedRoutine,
                        onStartPlannedTemplate: startPlannedTemplate
                    )
                    .fullScreenCover(item: $templateConfig, onDismiss: templateDidDismiss) { config in
                        plannedTemplateContainer(config)
                    }
                } label: {
                    Image(systemName: "list.clipboard")
                }
                .accessibilityIdentifier("exercise-toolbar-templates")

                NavigationLink {
                    UserCategoryManagementView()
                } label: {
                    Image(systemName: "tag")
                }
                .accessibilityIdentifier("exercise-toolbar-categories")
            }
        }

        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button {
                    showingExercisePicker = true
                } label: {
                    Label("Single Exercise", systemImage: "figure.run")
                }
                .accessibilityIdentifier("exercise-menu-single")
                Button {
                    compoundSetupDraft = CompoundWorkoutSetupDraft()
                    showingCompoundSetup = true
                } label: {
                    Label("Superset / Circuit", systemImage: "arrow.triangle.2.circlepath")
                }
                .accessibilityIdentifier("exercise-menu-compound")
            } label: {
                Image(systemName: "plus")
            }
            .accessibilityIdentifier("exercise-toolbar-add")
        }
    }

    private var exercisePickerSheet: some View {
        ExercisePickerView(
            library: library,
            recentExerciseIDs: recentExerciseIDs,
            popularExerciseIDs: popularExerciseIDs,
            mode: .quickStart
        ) { exercise in
            startExerciseFromPicker(exercise)
        }
    }

    private func exerciseStartSheet(config: ExerciseStartConfig) -> some View {
        ExerciseStartView(
            exercise: config.exercise,
            templateEntry: config.templateEntry,
            stairProgram: config.routine?.stairProgram,
            onRecordSaved: { id in
                workoutReview.recordCompletion()
                guard let entryID = config.planEntryID else { return }
                completionCoordinator.submit(entryID: entryID, recordIDs: [id])
            }
        )
        .interactiveDismissDisabled()
    }

    @ViewBuilder
    private var contentView: some View {
        Group {
            if viewModel.isLoading && viewModel.allExercises.isEmpty {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityIdentifier("exercise-view-screen")
            } else if viewModel.allExercises.isEmpty && !viewModel.isLoading {
                EmptyStateView(
                    icon: "figure.run",
                    title: "No Exercises",
                    message: "Record your workouts or sync from Apple Health to track activity.",
                    actionTitle: "Add Exercise",
                    action: { showingExercisePicker = true }
                )
                .accessibilityIdentifier("exercise-view-screen")
            } else {
                List {
                    // Draft recovery banner
                    if let draft = pendingDraft {
                        draftBanner(draft)
                    }

                    // AI workout suggestion
                    if let suggestion = workoutSuggestion, !suggestion.exercises.isEmpty {
                        Section {
                            SuggestedWorkoutCard(suggestion: suggestion) { exercise in
                                presentExerciseStart(exercise)
                            }
                            .listRowInsets(EdgeInsets())
                        }
                    }

                    ForEach(viewModel.allExercises) { item in
                        Group {
                            if (item.source == .manual && findRecord(for: item) != nil)
                                || (item.source == .healthKit && item.workoutSummary != nil) {
                                Button {
                                    if horizontalSizeClass == .compact {
                                        sheetExercise = item
                                    } else {
                                        inspectedExercise = ExerciseListItem.Selection(item)
                                    }
                                } label: {
                                    UnifiedWorkoutRow(item: item, style: .full)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier(exerciseRowIdentifier(for: item))
                            } else {
                                UnifiedWorkoutRow(item: item, style: .full)
                                    .accessibilityIdentifier(exerciseRowIdentifier(for: item))
                            }
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            if item.source == .manual {
                                Button {
                                    recordToDelete = findRecord(for: item)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                                .tint(.red)
                            } else if item.source == .healthKit,
                                      !ProcessInfo.processInfo.isiOSAppOnMac,
                                      let summary = item.workoutSummary,
                                      summary.isFromThisApp {
                                Button {
                                    healthKitWorkoutToDelete = summary
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                                .tint(.red)
                            }
                        }
                        .onAppear {
                            // Trigger pagination when near the bottom
                            if item.id == viewModel.allExercises.last?.id {
                                Task {
                                    await viewModel.loadMoreWorkouts()
                                }
                            }
                        }
                    }

                    // Loading more indicator
                    if viewModel.isLoadingMore {
                        HStack {
                            Spacer()
                            ProgressView()
                            Spacer()
                        }
                        .listRowSeparator(.hidden)
                    }
                }
                .accessibilityIdentifier("exercise-view-screen")
                .scrollContentBackground(.hidden)
            }
        }
    }

    @ViewBuilder
    private func exerciseDetail(_ item: ExerciseListItem) -> some View {
        if item.source == .manual, let record = findRecord(for: item) {
            ExerciseSessionDetailView(
                record: record,
                activityType: item.activityType,
                displayName: item.displayName,
                equipment: item.equipment,
                presentsHistoryFromInspector: true
            )
        } else if let summary = item.workoutSummary {
            HealthKitWorkoutDetailView(workout: summary)
        } else {
            ContentUnavailableView("No Data", systemImage: "list.clipboard")
        }
    }

    private func startFromTemplate(_ template: WorkoutTemplate) {
        clearTemplatePlanLink()
        templateConfig = nil
        let entries = template.exerciseEntries
        guard !entries.isEmpty else { return }

        // Single exercise: use existing single-exercise flow
        if entries.count == 1 {
            if let definition = resolveExercise(from: entries[0]) {
                presentExerciseStart(definition, templateEntry: entries[0])
            } else {
                templateLaunchError = String(localized: "This template exercise is unavailable. Check the template before starting.")
            }
            return
        }

        // Multi-exercise: resolve all and use template container
        let exercises = entries.compactMap { resolveExercise(from: $0) }
        guard exercises.count == entries.count else {
            templateLaunchError = String(localized: "Some template exercises are unavailable. Check the template before starting.")
            return
        }

        templateConfig = TemplateWorkoutConfig(
            templateName: template.name,
            exercises: exercises,
            templateEntries: entries
        )
    }

    private func startPlannedTemplate(_ template: WorkoutTemplate, entryID: UUID) {
        let activeEntryID = WeeklyWorkoutPlanStore.shared.plan.activeTemplateEntryID(entryID, expectedTemplateID: template.id)
        let entries = template.exerciseEntries
        guard !entries.isEmpty else { return }
        if entries.count == 1 {
            guard let exercise = resolveExercise(from: entries[0]) else {
                templateLaunchError = String(localized: "This template exercise is unavailable. Check the template before starting.")
                return
            }
            presentExerciseStart(exercise, templateEntry: entries[0], planEntryID: activeEntryID)
            return
        }
        startFromTemplate(template)
        if let templateConfig {
            if let activeEntryID { templatePlanLink.register(configID: templateConfig.id, entryID: activeEntryID) }
        }
    }

    private func startPlannedRoutine(_ routine: WorkoutMenuRoutine, entryID: UUID) {
        let activeEntryID = WeeklyWorkoutPlanStore.shared.plan.activeRoutineEntryID(entryID, expectedRoutine: routine)
        let exercises = routine.exerciseIDs.compactMap { library.exercise(byID: $0) }
        guard exercises.count == routine.exerciseIDs.count, !exercises.isEmpty else {
            templateLaunchError = String(localized: "Some workout exercises are unavailable. Choose another workout.")
            return
        }
        if exercises.count == 1 {
            presentExerciseStart(exercises[0], routine: routine, planEntryID: activeEntryID)
            return
        }
        let entries = exercises.map { exercise in
            TemplateEntry(exerciseDefinitionID: exercise.id, exerciseName: exercise.name,
                          defaultSets: routine.setsPerExercise ?? WorkoutDefaults.setCount,
                          equipment: exercise.equipment.rawValue,
                          inputTypeRaw: exercise.inputType.rawValue,
                          cardioSecondaryUnitRaw: exercise.cardioSecondaryUnit?.rawValue)
        }
        let config = TemplateWorkoutConfig(templateName: routine.title,
                                           exercises: exercises, templateEntries: entries)
        if let activeEntryID { templatePlanLink.register(configID: config.id, entryID: activeEntryID) }
        templateConfig = config
    }

    private func plannedTemplateContainer(_ config: TemplateWorkoutConfig) -> some View {
        TemplateWorkoutContainerView(config: config) { recordID, isLast in
            if isLast { workoutReview.recordCompletion() }
            if let completion = templatePlanLink.saved(configID: config.id, recordID: recordID, isLast: isLast) {
                completionCoordinator.submit(entryID: completion.entryID, recordIDs: completion.recordIDs)
            }
        }
    }

    private func clearTemplatePlanLink() {
        templatePlanLink.forgetAll()
    }

    private func templateDidDismiss() {
        clearTemplatePlanLink()
        workoutReview.didDismiss()
    }

    private func exerciseRowIdentifier(for item: ExerciseListItem) -> String {
        if let exerciseDefinitionID = item.exerciseDefinitionID, !exerciseDefinitionID.isEmpty {
            return "exercise-row-\(exerciseDefinitionID)"
        }
        return "exercise-row-\(item.id)"
    }

    private func resolveExercise(from entry: TemplateEntry) -> ExerciseDefinition? {
        TemplateExerciseResolver.resolveExercise(
            for: entry,
            library: library,
            customExercises: customExercises
        )
    }

    private func updateSuggestion() {
        let snapshots = manualRecords.map { record -> ExerciseRecordSnapshot in
            var primary = record.primaryMuscles
            var secondary = record.secondaryMuscles

            // Backfill muscles from library for V1-migrated records with empty muscle data
            if primary.isEmpty, let defID = record.exerciseDefinitionID,
               let definition = library.exercise(byID: defID) {
                primary = definition.primaryMuscles
                secondary = definition.secondaryMuscles
            }

            return ExerciseRecordSnapshot(
                date: record.date,
                exerciseDefinitionID: record.exerciseDefinitionID,
                primaryMuscles: primary,
                secondaryMuscles: secondary,
                completedSetCount: record.completedSets.count
            )
        }
        workoutSuggestion = recommendationService.recommend(from: snapshots, library: library)
    }

    private func rebuildRecordIndex() {
        recordsByID = Dictionary(manualRecords.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
    }

    private func findRecord(for item: ExerciseListItem) -> ExerciseRecord? {
        guard let uuid = UUID(uuidString: item.id) else { return nil }
        return recordsByID[uuid]
    }

    private func presentExerciseStart(
        _ exercise: ExerciseDefinition,
        templateEntry: TemplateEntry? = nil,
        routine: WorkoutMenuRoutine? = nil,
        planEntryID: UUID? = nil
    ) {
        exerciseStartConfig = ExerciseStartConfig(
            exercise: exercise,
            templateEntry: templateEntry,
            routine: routine,
            planEntryID: planEntryID
        )
    }

    private func startExerciseFromPicker(_ exercise: ExerciseDefinition) {
        showingExercisePicker = false
        schedulePickerAction {
            presentExerciseStart(exercise)
        }
    }

    private func schedulePickerAction(_ action: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            while showingExercisePicker {
                await Task.yield()
            }
            await Task.yield()
            action()
        }
    }

    private var recentExerciseIDs: [String] {
        var seen = Set<String>()
        return manualRecords.compactMap { record in
            guard let id = record.exerciseDefinitionID, !seen.contains(id) else { return nil }
            seen.insert(id)
            return id
        }
    }

    private var popularExerciseIDs: [String] {
        let usages: [QuickStartPopularityService.Usage] = manualRecords.compactMap { record in
            guard let id = record.exerciseDefinitionID else { return nil }
            return .init(exerciseDefinitionID: id, date: record.date)
        }
        let historyBased = QuickStartPopularityService.popularExerciseIDs(
            from: usages,
            limit: 10,
            canonicalize: QuickStartCanonicalService.canonicalExerciseID(for:)
        )
        // Correction #189: fallback to curated defaults when history is insufficient
        guard !historyBased.isEmpty else {
            return QuickStartPopularityService.defaultPopularExerciseIDs
        }
        return historyBased
    }

    private var preferredExerciseIDs: [String] {
        var seen = Set<String>()
        return exerciseDefaults.compactMap { record in
            guard record.isPreferred else { return nil }
            let representativeID = library.representativeExercise(byID: record.exerciseDefinitionID)?.id
                ?? record.exerciseDefinitionID
            guard !representativeID.isEmpty else { return nil }
            let canonicalID = QuickStartCanonicalService.canonicalExerciseID(for: representativeID)
            guard seen.insert(canonicalID).inserted else { return nil }
            return representativeID
        }
    }

    private func deleteHealthKitWorkout(_ workout: WorkoutSummary) {
        healthKitWorkoutToDelete = nil

        Task { @MainActor in
            let deleteService = WorkoutDeleteService(manager: .shared)
            do {
                try await deleteService.deleteWorkout(uuid: workout.id)
            } catch {
                AppLogger.healthKit.error("HealthKit-only workout delete failed: \(error.localizedDescription)")
                WatchSessionManager.shared.requestWatchWorkoutDeletion(workoutUUID: workout.id)
            }

            let linkedRecords = manualRecords.filter { $0.healthKitWorkoutID == workout.id }
            do {
                // The existing Watch fallback also removes local aliases after an HK failure.
                // Remove their precise location metadata in the same local save in both paths.
                try WorkoutLocationRecordCleanup.delete(
                    localRecordIDs: linkedRecords.map(\.id), healthKitWorkoutID: workout.id, from: modelContext
                )
                withAnimation {
                    for record in linkedRecords {
                        modelContext.delete(record)
                    }
                }
                try modelContext.save()
            } catch {
                AppLogger.data.error("Workout and location cleanup failed: \(error.localizedDescription)")
            }

            await viewModel.loadHealthKitWorkouts()
        }
    }

    private func draftBanner(_ draft: WorkoutSessionDraft) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.sm))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
        return layout {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text("Unfinished Workout")
                    .font(.subheadline.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(draft.exerciseDefinition.localizedName) - \(draft.sets.filter(\.isCompleted).count.formattedWithSeparator) sets")
                    .font(.caption)
                    .foregroundStyle(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !dynamicTypeSize.isAccessibilitySize { Spacer() }
            HStack(spacing: DS.Spacing.sm) {
                Button("Resume") {
                    presentExerciseStart(draft.exerciseDefinition)
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.borderedProminent)
                .foregroundStyle(DS.Color.onActivity)
                .tint(DS.Color.activity)
                .accessibilityIdentifier("exercise-resume-draft")

                Button {
                    WorkoutSessionViewModel.clearDraft()
                    pendingDraft = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                        .foregroundStyle(DS.Color.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("exercise-discard-draft")
            }
        }
        .padding(DS.Spacing.md)
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.orange.opacity(0.08))
    }
}

#Preview {
    ExerciseView()
        .modelContainer(for: [ExerciseRecord.self, WorkoutSet.self], inMemory: true)
}
