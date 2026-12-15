import SwiftData
import SwiftUI
import WatchKit

/// Pre-workout confirmation screen.
/// Strength: shows exercise list + Start button.
/// Cardio (single durationDistance exercise): shows cardio session start choices.
struct WorkoutPreviewView: View {
    @State private var initialIncline: Double?
    let snapshot: WorkoutSessionTemplate
    @Environment(\.modelContext) private var modelContext
    @Environment(WorkoutManager.self) private var workoutManager
    @Environment(WatchConnectivityManager.self) private var connectivity
    @Environment(\.appTheme) private var theme

    @State private var isStarting = false
    @State private var isReordering = false
    @State private var errorMessage: String?
    @State private var lastCardioWasOutdoor = false
    #if DEBUG
    @State private var didInjectUITestCardioStartFailure = false
    #endif
    @State private var selectedLevel: Int = 5
    @State private var didLoadStairClimberLevel = false
    @FocusState private var levelFocused: Bool
    /// Mutable copy of entries for pre-workout reordering (original template unchanged).
    @State private var reorderedEntries: [TemplateEntry]

    private var activePlanEntryID: UUID? {
        let plan = WeeklyWorkoutPlanStore.shared.plan
        if let routine = snapshot.routine {
            return plan.activeRoutineEntryID(snapshot.planEntryID, expectedRoutine: routine)
        }
        return plan.activeTemplateEntryID(snapshot.planEntryID)
    }

    init(snapshot: WorkoutSessionTemplate) {
        self.snapshot = snapshot
        _reorderedEntries = State(initialValue: snapshot.entries)
    }

    var body: some View {
        VStack(spacing: 0) {
            if let cardioConfiguration {
                cardioStartContent(configuration: cardioConfiguration)
            } else {
                strengthStartContent
            }
        }
        .background { WatchWaveBackground() }
        .navigationTitle(snapshot.name)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.workoutPreviewScreen)
        .toolbar {
            if cardioConfiguration == nil && reorderedEntries.count > 1 {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isReordering.toggle()
                    } label: {
                        Image(systemName: isReordering ? "checkmark" : "arrow.up.arrow.down")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isReordering ? String(localized: "Done") : String(localized: "Reorder Exercises"))
                    .accessibilityIdentifier("watch-workout-preview-reorder")
                }
            }
        }
    }

    // MARK: - Cardio Type Resolution

    private var cardioConfiguration: WatchCardioStartConfiguration? {
        WatchCardioStartConfiguration(
            entries: snapshot.entries,
            exercise: snapshot.entries.first.flatMap { connectivity.exerciseInfo(for: $0.exerciseDefinitionID) }
        )
    }

    // MARK: - Cardio Start

    private func cardioStartContent(configuration: WatchCardioStartConfiguration) -> some View {
        let activityType = configuration.activityType
        let cardioUnit = configuration.secondaryUnit

        return VStack(spacing: DS.Spacing.sm) {
            ScrollView {
                VStack(spacing: activityType == .stairClimbing ? DS.Spacing.xs : DS.Spacing.md) {
                    cardioHeader(activityType: activityType)

                    if let errorMessage {
                        startErrorNotice(errorMessage)
                            .padding(.horizontal, DS.Spacing.lg)
                    }

                    if let cardioUnit, cardioUnit.supportsMachineLevel,
                       let range = cardioUnit.machineLevelRange {
                        machineLevelPicker(range: range)
                            .padding(.horizontal, DS.Spacing.lg)
                            .onAppear {
                                guard activityType == .stairClimbing, !didLoadStairClimberLevel else { return }
                                didLoadStairClimberLevel = true
                                if let savedLevel = try? Self.lastStairClimberLevel(in: modelContext) {
                                    selectedLevel = savedLevel
                                }
                            }
                    }
                    if activityType.supportsTreadmillIncline, cardioUnit?.usesDistanceField == true {
                        TreadmillInclineButton(percent: initialIncline) { initialIncline = $0 }
                            .padding(.horizontal, DS.Spacing.sm)
                    }
                }
                .padding(.vertical, DS.Spacing.xs)
            }
            .scrollBounceBehavior(.basedOnSize)

            cardioActionButtons(
                activityType: activityType,
                cardioUnit: cardioUnit,
                supportsOutdoor: configuration.supportsOutdoor
            )
            .padding(.horizontal, DS.Spacing.lg)
            .padding(.bottom, DS.Spacing.xs)
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.workoutPreviewCardio)
    }

    private func cardioHeader(activityType: WorkoutActivityType) -> some View {
        let compact = activityType == .stairClimbing
        return HStack(spacing: DS.Spacing.md) {
            Image(systemName: activityType.iconName)
                .font(.system(size: compact ? 20 : 28))
                .foregroundStyle(theme.sandColor)
                .frame(width: compact ? 26 : 36, height: compact ? 26 : 40)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: DS.Radius.sm))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(LocalizedStringKey(activityType.typeName))
                    .font(DS.Typography.exerciseName)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                if errorMessage != nil {
                    Text(lastCardioWasOutdoor ? String(localized: "Outdoor") : String(localized: "Indoor"))
                        .font(DS.Typography.metricLabel)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, DS.Spacing.lg)
    }

    private func cardioActionButtons(
        activityType: WorkoutActivityType,
        cardioUnit: CardioSecondaryUnit?,
        supportsOutdoor: Bool
    ) -> some View {
        VStack(spacing: DS.Spacing.xs) {
            if supportsOutdoor {
                Button {
                    startCardio(activityType: activityType, isOutdoor: false, secondaryUnit: cardioUnit)
                } label: {
                    cardioButtonLabel(
                        errorMessage != nil && !lastCardioWasOutdoor
                            ? String(localized: "Retry") : String(localized: "Indoor"),
                        systemImage: errorMessage != nil && !lastCardioWasOutdoor
                            ? "arrow.clockwise" : "building.fill"
                    )
                }
                .buttonStyle(.bordered)
                .disabled(isStarting)
                .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.workoutPreviewCardioIndoorButton)
            } else {
                Button {
                    startCardio(activityType: activityType, isOutdoor: false, secondaryUnit: cardioUnit)
                } label: {
                    cardioButtonLabel(
                        errorMessage != nil ? String(localized: "Retry") : String(localized: "Indoor"),
                        systemImage: errorMessage != nil ? "arrow.clockwise" : "building.fill"
                    )
                }
                .buttonStyle(.borderedProminent)
                .tint(theme.accentColor)
                .disabled(isStarting)
                .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.workoutPreviewCardioIndoorButton)
            }

            if supportsOutdoor {
                Button {
                    startCardio(activityType: activityType, isOutdoor: true, secondaryUnit: cardioUnit)
                } label: {
                    Label(
                        errorMessage != nil && lastCardioWasOutdoor
                            ? String(localized: "Retry") : String(localized: "Outdoor"),
                        systemImage: errorMessage != nil && lastCardioWasOutdoor
                            ? "arrow.clockwise" : "sun.max.fill"
                    )
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(theme.accentColor)
                .disabled(isStarting)
                .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.workoutPreviewCardioOutdoorButton)
            }
        }
    }

    private func cardioButtonLabel(_ title: String, systemImage: String) -> some View {
        HStack {
            if isStarting {
                ProgressView()
                    .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.workoutPreviewStarting)
            } else {
                Image(systemName: systemImage)
            }
            Text(title)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
    }

    private func startCardio(
        activityType: WorkoutActivityType,
        isOutdoor: Bool,
        secondaryUnit: CardioSecondaryUnit?
    ) {
        guard !isStarting else { return }
        isStarting = true
        errorMessage = nil
        lastCardioWasOutdoor = isOutdoor

        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-force-cardio-start-error"),
           !didInjectUITestCardioStartFailure {
            didInjectUITestCardioStartFailure = true
            isStarting = false
            errorMessage = String(localized: "Could not start workout. Please try again.")
            return
        }
        #endif

        let level: Int? = secondaryUnit?.supportsMachineLevel == true ? selectedLevel : nil

        Task {
            do {
                try await workoutManager.requestAuthorization()
                try await workoutManager.startCardioSession(
                    activityType: activityType,
                    isOutdoor: isOutdoor,
                    secondaryUnit: secondaryUnit,
                    initialLevel: level,
                    initialIncline: isOutdoor ? nil : initialIncline,
                    stairProgram: snapshot.routine?.stairProgram,
                    menuRoutine: snapshot.routine,
                    planEntryID: activePlanEntryID
                )
                WKInterfaceDevice.current().play(.success)
                isStarting = false
            } catch {
                isStarting = false
                presentStartError(error)
                WKInterfaceDevice.current().play(.failure)
            }
        }
    }

    // MARK: - Machine Level Picker

    static func lastStairClimberLevel(in context: ModelContext) throws -> Int? {
        // Watch saves the activity ID; imported library records can carry the exercise definition ID.
        let watchID = WorkoutActivityType.stairClimbing.rawValue
        let libraryID = "stair-climber"
        let definitionIDs: [String?] = [watchID, libraryID]
        let legacyNames = [watchID, libraryID, WorkoutActivityType.stairClimbing.typeName]
        let matchesStairClimber = #Predicate<ExerciseRecord> { record in
            record.cardioMachineLevelChangesData != nil &&
            (definitionIDs.contains(record.exerciseDefinitionID) ||
             (record.exerciseDefinitionID == nil && legacyNames.contains(record.exerciseType)))
        }
        var descriptor = FetchDescriptor(
            predicate: matchesStairClimber,
            sortBy: [SortDescriptor(\.date, order: .reverse), SortDescriptor(\.createdAt, order: .reverse)]
        )
        descriptor.includePendingChanges = false
        let pageSize = 8
        descriptor.fetchLimit = pageSize
        while true {
            let records = try context.fetch(descriptor)
            for record in records {
                if let level = record.cardioMachineLevelChanges.last?.level { return level }
            }
            guard records.count == pageSize else { return nil }
            descriptor.fetchOffset = (descriptor.fetchOffset ?? 0) + pageSize
        }
    }

    private func machineLevelPicker(range: ClosedRange<Int>) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            Button {
                if selectedLevel > range.lowerBound {
                    selectedLevel -= 1
                }
            } label: {
                Image(systemName: "minus")
                    .font(.title3.weight(.bold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .disabled(selectedLevel <= range.lowerBound)
            .accessibilityLabel("Decrease Level")
            .accessibilityIdentifier("watch-workout-preview-level-decrease")

            VStack(spacing: 0) {
                Text("Level")
                    .font(DS.Typography.metricLabel)
                    .foregroundStyle(.secondary)

                Text("\(selectedLevel)")
                    .font(DS.Typography.secondaryMetric)
                    .foregroundStyle(DS.Color.activity)
                    .contentTransition(.numericText())
                    .accessibilityIdentifier("watch-workout-preview-level-value")
            }
            .frame(minWidth: 36)

            Button {
                if selectedLevel < range.upperBound {
                    selectedLevel += 1
                }
            } label: {
                Image(systemName: "plus")
                    .font(.title3.weight(.bold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(theme.accentColor)
            .disabled(selectedLevel >= range.upperBound)
            .accessibilityLabel("Increase Level")
            .accessibilityIdentifier("watch-workout-preview-level-increase")
        }
        .focusable(true)
        .focused($levelFocused)
        .digitalCrownRotation(
            detent: $selectedLevel,
            from: range.lowerBound,
            through: range.upperBound,
            by: 1,
            sensitivity: .low,
            isContinuous: false,
            isHapticFeedbackEnabled: true
        )
        .onAppear {
            levelFocused = true
        }
    }

    // MARK: - Strength Start

    private var strengthStartContent: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                List {
                    if let errorMessage {
                        startErrorNotice(errorMessage)
                            .listRowBackground(Color.clear)
                            .id("start-error")
                    }
                    Section {
                        ForEach(Array(reorderedEntries.enumerated()), id: \.element.id) { index, entry in
                            let resolvedEntry = resolvedWatchEntry(
                                entry,
                                exercise: connectivity.exerciseInfo(for: entry.exerciseDefinitionID)
                            )
                            VStack(spacing: DS.Spacing.xs) {
                                HStack(spacing: DS.Spacing.sm) {
                                    WorkoutExerciseIcon(
                                        exerciseID: entry.exerciseDefinitionID,
                                        name: entry.exerciseName,
                                        inputType: resolvedEntry.inputTypeRaw,
                                        equipment: entry.equipment,
                                        size: 24
                                    )
                                    .padding(DS.Spacing.xs)
                                    .background(.quaternary, in: RoundedRectangle(cornerRadius: DS.Radius.sm))

                                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                                        Text(entry.exerciseName)
                                            .font(DS.Typography.tileSubtitle.weight(.semibold))
                                            .lineLimit(2)

                                        let profile = TemplateExerciseProfile(
                                            inputTypeRaw: resolvedEntry.inputTypeRaw,
                                            cardioSecondaryUnitRaw: resolvedEntry.cardioSecondaryUnitRaw
                                        )

                                        HStack(spacing: DS.Spacing.xs) {
                                            if profile.showsStrengthDefaultsEditor {
                                                Text("\(entry.defaultSets)\u{00d7}\(entry.defaultReps)")
                                                if resolvedEntry.inputTypeRaw != ExerciseInputType.roundsBased.rawValue,
                                                   let kg = entry.defaultWeightKg, kg > 0 {
                                                    Text("\u{00b7} \(kg, specifier: "%.1f")kg")
                                                }
                                            } else {
                                                Text(profile.primarySummaryLabel)
                                                if let secondary = profile.secondarySummaryLabel {
                                                    Text("\u{00b7} \(secondary)")
                                                }
                                            }
                                        }
                                        .font(DS.Typography.metricLabel)
                                        .foregroundStyle(.secondary)
                                    }
                                }

                                if isReordering && reorderedEntries.count > 1 {
                                    HStack(spacing: DS.Spacing.sm) {
                                        Button {
                                            guard index > 0 else { return }
                                            reorderedEntries.swapAt(index, index - 1)
                                        } label: {
                                            Image(systemName: "arrow.up")
                                                .font(.caption2)
                                                .frame(maxWidth: .infinity, minHeight: 44)
                                        }
                                        .buttonStyle(.bordered)
                                        .disabled(index == 0)
                                        .accessibilityLabel("Move Up")
                                        .accessibilityIdentifier("watch-workout-preview-move-up-\(index)")

                                        Button {
                                            guard index + 1 < reorderedEntries.count else { return }
                                            reorderedEntries.swapAt(index, index + 1)
                                        } label: {
                                            Image(systemName: "arrow.down")
                                                .font(.caption2)
                                                .frame(maxWidth: .infinity, minHeight: 44)
                                        }
                                        .buttonStyle(.bordered)
                                        .disabled(index == reorderedEntries.count - 1)
                                        .accessibilityLabel("Move Down")
                                        .accessibilityIdentifier("watch-workout-preview-move-down-\(index)")
                                    }
                                }
                            }
                        }
                    } header: {
                        Text(
                            String(
                                format: String(localized: "%@ exercises"),
                                locale: Locale.current,
                                reorderedEntries.count.formattedWithSeparator
                            )
                        )
                    }
                }
                .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.workoutPreviewStrengthList)
                .scrollContentBackground(.hidden)
                .onChange(of: errorMessage) { _, newValue in
                    if newValue != nil {
                        proxy.scrollTo("start-error", anchor: .top)
                    }
                }
            }

            Button {
                startStrengthWorkout()
            } label: {
                HStack {
                    if isStarting {
                        ProgressView()
                            .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.workoutPreviewStarting)
                            .tint(.black)
                    } else {
                        Image(systemName: errorMessage == nil ? "play.fill" : "arrow.clockwise")
                    }
                    Text(errorMessage == nil ? String(localized: "Start") : String(localized: "Retry"))
                        .font(.headline)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(theme.accentColor)
            .disabled(isStarting)
            .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.workoutPreviewStartButton)
            .padding(.horizontal, DS.Spacing.lg)
            .padding(.bottom, DS.Spacing.xs)
        }
    }

    private func startStrengthWorkout() {
        guard !isStarting else { return }
        isStarting = true
        errorMessage = nil

        Task {
            do {
                try await workoutManager.requestAuthorization()
                let reorderedSnapshot = WorkoutSessionTemplate(
                    name: snapshot.name,
                    entries: reorderedEntries.map {
                        resolvedWatchEntry($0, exercise: connectivity.exerciseInfo(for: $0.exerciseDefinitionID))
                    },
                    procedureSetsByExerciseID: snapshot.procedureSetsByExerciseID,
                    routine: snapshot.routine,
                    planEntryID: activePlanEntryID
                )
                try await workoutManager.startQuickWorkout(with: reorderedSnapshot)
                WKInterfaceDevice.current().play(.success)
                isStarting = false
            } catch {
                isStarting = false
                presentStartError(error)
                WKInterfaceDevice.current().play(.failure)
            }
        }
    }

    private func startErrorNotice(_ message: String) -> some View {
        HStack(alignment: .top, spacing: DS.Spacing.sm) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(DS.Color.negative)
                .accessibilityHidden(true)
            Text(message)
                .font(DS.Typography.metricLabel)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(DS.Spacing.md)
        .background(DS.Color.negative.opacity(DS.Opacity.border), in: RoundedRectangle(cornerRadius: DS.Radius.md))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("watch-workout-preview-start-error")
    }

    private func presentStartError(_ error: Error) {
        if let startupError = error as? WorkoutStartupError,
           let description = startupError.errorDescription,
           !description.isEmpty {
            errorMessage = description
            return
        }
        errorMessage = String(localized: "Could not start workout. Please try again.")
    }
}
