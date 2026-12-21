import SwiftUI
import SwiftData

/// A single PR achieved during this workout session.
struct WorkoutPRAchievement: Sendable, Identifiable {
    let id: String
    let exerciseName: String
    let kind: ActivityPersonalRecord.Kind
    let value: Double
    let previousValue: Double?
}

private struct SavedWorkoutDetailLink: View {
    @Query private var savedRecords: [ExerciseRecord]

    init(recordID: UUID) {
        _savedRecords = Query(filter: #Predicate<ExerciseRecord> { $0.id == recordID })
    }

    var body: some View {
        if let record = savedRecords.first {
            ExerciseSessionDetailView(record: record)
        } else {
            ContentUnavailableView("Workout unavailable", systemImage: "figure.strengthtraining.traditional")
        }
    }
}

/// Sheet displayed after saving a workout with effort input and share option.
struct WorkoutCompletionSheet: View {
    private struct SavedResult {
        struct ExerciseNote: Identifiable {
            let id: String
            let name: String
            let text: String
        }
        let exerciseNotes: [ExerciseNote]
        let reflection: String
    }

    let shareData: WorkoutShareData?
    let weightUnit: WeightUnit
    let exerciseName: String
    let setCount: Int
    let effortSuggestion: EffortSuggestion?
    let prAchievements: [WorkoutPRAchievement]
    let records: [ExerciseRecord]
    let onDismiss: (Int?) -> Void

    init(
        shareData: WorkoutShareData? = nil,
        weightUnit: WeightUnit = .kg,
        exerciseName: String,
        setCount: Int,
        effortSuggestion: EffortSuggestion?,
        prAchievements: [WorkoutPRAchievement] = [],
        records: [ExerciseRecord] = [],
        onDismiss: @escaping (Int?) -> Void
    ) {
        self.shareData = shareData
        self.weightUnit = weightUnit
        self.exerciseName = exerciseName
        self.setCount = setCount
        self.effortSuggestion = effortSuggestion
        self.prAchievements = prAchievements
        self.records = records
        self.onDismiss = onDismiss
    }

    @State private var showImagePreview = false
    @State private var previewImage: UIImage?
    @State private var showCelebration = false
    @State private var celebrationTrigger = 0
    @State private var effort: Int?
    @State private var exerciseNotes: [String: String] = [:]
    @State private var noteBaselines: [String: String] = [:]
    @State private var reflection = ""
    @State private var reflectionBaselines: [UUID: String] = [:]
    @State private var notesLoaded = false
    @State private var noteError: String?
    @State private var savedResult: SavedResult?
    private let competition = CompetitionModel.shared
    @Environment(\.modelContext) private var modelContext
    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        NavigationStack {
            ScrollView {
                if let savedResult {
                    savedResultContent(savedResult)
                } else {
                VStack(spacing: DS.Spacing.xl) {
                    // Celebration header
                    VStack(spacing: DS.Spacing.md) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 56))
                            .foregroundStyle(DS.Color.activity)
                            .scaleEffect(showCelebration ? 1.0 : 0.5)
                            .opacity(showCelebration ? 1.0 : 0)

                        Text("Workout Complete!")
                            .font(.title2.weight(.bold))

                        Group {
                            if setCount == 1 {
                                Text("\(exerciseName) \u{00B7} \(setCount.formattedWithSeparator) set")
                            } else {
                                Text("\(exerciseName) \u{00B7} \(setCount.formattedWithSeparator) sets")
                            }
                        }
                            .font(.subheadline)
                            .foregroundStyle(DS.Color.textSecondary)
                    }
                    .padding(.top, DS.Spacing.lg)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("workout-completion-sheet")

                    // PR achievements section
                    if !prAchievements.isEmpty {
                        prSection
                    }


                    if competition.hasSavedConsent {
                        StandardCard {
                            CompetitionEngagementSummary(model: competition, week: .containing(.now))
                        }
                        .padding(.horizontal, DS.Spacing.lg)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("workout-completion-competition")
                    }

                    // Effort slider (replaces IntensityBadge + RPEInput)
                    EffortSliderView(
                        effort: $effort,
                        suggestion: effortSuggestion
                    )
                    .padding(.horizontal, DS.Spacing.lg)

                    if !records.isEmpty { notesSection }


                    // Share card preview
                    if let image = previewImage {
                        Image(uiImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(maxHeight: 180)
                            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md))
                            .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
                    }

                    // Action buttons
                    VStack(spacing: DS.Spacing.sm) {
                        if shareData != nil {
                            Button { showImagePreview = true } label: {
                                Label("Share Image", systemImage: "square.and.arrow.up")
                                    .frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(DS.Color.activity)
                            .accessibilityIdentifier("workout-completion-share")
                        }

                        Button {
                            finish(skipReflection: false)
                        } label: {
                            Text("Save Notes and Finish")
                                .font(.body.weight(.medium))
                                .foregroundStyle(DS.Color.textSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, DS.Spacing.md)
                        }
                        .accessibilityIdentifier("workout-completion-done")
                        Button("Skip Reflection") { finish(skipReflection: true) }
                            .accessibilityIdentifier("workout-reflection-skip")
                    }
                    .padding(.horizontal, DS.Spacing.lg)
                    .padding(.bottom, DS.Spacing.lg)
                }
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
                }
            }
            .accessibilityIdentifier("workout-completion-scroll")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                if competition.hasSavedConsent { await competition.refreshIfParticipating() }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        if savedResult != nil { onDismiss(effort) }
                        else { closeWithoutNotes() }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(DS.Color.textSecondary)
                    }
                    .accessibilityLabel(savedResult == nil ? "Close without saving notes" : "Close")
                    .accessibilityIdentifier(savedResult == nil
                        ? "workout-completion-close-without-notes" : "workout-notes-result-toolbar-close")
                }
            }
            .sheet(isPresented: $showImagePreview) {
                if let shareData {
                    ShareImageSheet(source: .workout(shareData, weightUnit),
                                    title: exerciseName)
                }
            }
            .task { loadNotes() }
            .task(id: "\(theme.rawValue)|\(colorScheme)") {
                if let shareData {
                    previewImage = WorkoutShareService.renderPoster(
                        data: shareData, weightUnit: weightUnit, format: .feed,
                        theme: theme, scheme: colorScheme, showsDate: false)
                }
            }
            .alert("Could not save workout notes", isPresented: Binding(
                get: { noteError != nil }, set: { if !$0 { noteError = nil } }
            )) { Button("OK") { noteError = nil } } message: { Text(noteError ?? "") }
        }
        .confetti(trigger: celebrationTrigger)
        .sensoryFeedback(.success, trigger: celebrationTrigger)
        .task {
            withAnimation(DS.Animation.emphasize) {
                showCelebration = true
            }
            if !prAchievements.isEmpty {
                celebrationTrigger += 1
            }
        }
        .interactiveDismissDisabled(!records.isEmpty)
        .background { SheetWaveBackground() }
    }

    private func savedResultContent(_ result: SavedResult) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            Label("Workout Notes Saved", systemImage: "checkmark.circle.fill")
                .font(.title2.weight(.bold))
                .foregroundStyle(DS.Color.activity)
            if !result.exerciseNotes.isEmpty {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    Text("Exercise Notes").font(.headline)
                    Text("Shown next time you do this exercise")
                        .font(.caption).foregroundStyle(.secondary)
                    ForEach(result.exerciseNotes) { note in
                        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                            Text(note.name).font(.subheadline.weight(.semibold))
                            Text(note.text)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("workout-notes-result-note-\(note.id)")
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text("Workout Reflection").font(.headline)
                Text("Only for this workout").font(.caption).foregroundStyle(.secondary)
                Text(result.reflection.isEmpty ? String(localized: "No reflection recorded") : result.reflection)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("workout-notes-result-reflection")
            }
            ForEach(records, id: \.id) { record in
                NavigationLink {
                    SavedWorkoutDetailLink(recordID: record.id)
                } label: {
                    Label(record.exerciseType, systemImage: "arrow.up.right.square")
                }
                .accessibilityIdentifier("workout-notes-result-record-\(record.id.uuidString)")
            }
            Button("Close") { onDismiss(effort) }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("workout-notes-result-close")
        }
        .padding(DS.Spacing.lg)
        .frame(maxWidth: 640, alignment: .leading)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("workout-notes-result")
    }

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            ForEach(noteRecords, id: \.id) { record in
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    Text(record.exerciseType).font(.headline)
                    if let exerciseID = record.exerciseDefinitionID, !exerciseID.isEmpty {
                        Text("Exercise Note").font(.subheadline.weight(.semibold))
                        TextField("Shown next time you do this exercise", text: Binding(
                            get: { exerciseNotes[exerciseID] ?? "" },
                            set: { exerciseNotes[exerciseID] = $0 }
                        ), axis: .vertical)
                        .lineLimit(2...5)
                        .accessibilityIdentifier("workout-completion-exercise-note-\(exerciseID)")
                    }
                }
                .padding(DS.Spacing.md)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
            }
            Text("Workout Reflection").font(.headline)
            TextField("How did this workout go?", text: $reflection, axis: .vertical)
                .lineLimit(3...8)
                .accessibilityIdentifier("workout-completion-reflection")
        }
        .padding(.horizontal, DS.Spacing.lg)
    }

    private var noteRecords: [ExerciseRecord] {
        records.reduce(into: [ExerciseRecord]()) { selected, record in
            guard let exerciseID = record.exerciseDefinitionID, !exerciseID.isEmpty,
                  !selected.contains(where: { $0.exerciseDefinitionID == exerciseID }) else { return }
            selected.append(record)
        }
    }

    private func loadNotes() {
        guard !notesLoaded else { return }
        do {
            for record in records {
                reflectionBaselines[record.id] = record.memo
                guard let exerciseID = record.exerciseDefinitionID, !exerciseID.isEmpty,
                      noteBaselines[exerciseID] == nil else { continue }
                let current = try ExerciseNoteRecord.latest(for: exerciseID, in: modelContext)?.text ?? ""
                noteBaselines[exerciseID] = current
                exerciseNotes[exerciseID] = current
            }
            reflection = records.first?.memo ?? ""
            notesLoaded = true
        } catch { noteError = error.localizedDescription }
    }

    private func finish(skipReflection: Bool) {
        guard notesLoaded || records.isEmpty else { loadNotes(); return }
        do {
            // Template and compound flows may still have inserted workout records pending.
            // Commit those records first, then edit notes in an isolated transaction.
            try modelContext.save()
            let editContext = ModelContext(modelContext.container)
            for (exerciseID, draft) in exerciseNotes {
                let normalized = WorkoutNotePolicy.normalized(draft)
                guard normalized != noteBaselines[exerciseID] else { continue }
                let current = try ExerciseNoteRecord.latest(for: exerciseID, in: editContext)?.text ?? ""
                guard current == noteBaselines[exerciseID] else {
                    noteError = String(localized: "This exercise note changed on another device. Reopen it to review the latest note.")
                    return
                }
            }
            let changedNoteIDs = exerciseNotes.keys.filter {
                WorkoutNotePolicy.normalized(exerciseNotes[$0] ?? "") != noteBaselines[$0]
            }
            for (exerciseID, draft) in exerciseNotes {
                let normalized = WorkoutNotePolicy.normalized(draft)
                if normalized != noteBaselines[exerciseID] {
                    try ExerciseNoteRecord.set(normalized, for: exerciseID, in: editContext)
                }
            }
            let normalizedReflection = WorkoutNotePolicy.normalized(reflection)
            let reflectionChanged = !skipReflection && !normalizedReflection.isEmpty
                && records.contains { normalizedReflection != reflectionBaselines[$0.id] }
            if !skipReflection && !normalizedReflection.isEmpty {
                for record in records where normalizedReflection != reflectionBaselines[record.id] {
                    let recordID = record.id
                    let query = FetchDescriptor<ExerciseRecord>(predicate: #Predicate { $0.id == recordID })
                    guard let editable = try editContext.fetch(query).first else {
                        noteError = String(localized: "Could not find the saved workout. Reopen the record and try again.")
                        return
                    }
                    guard editable.memo == reflectionBaselines[record.id] else {
                        noteError = String(localized: "This reflection changed on another device. Reopen it to review the latest text.")
                        return
                    }
                    editable.memo = normalizedReflection
                }
            }
            let result: SavedResult?
            if !changedNoteIDs.isEmpty || reflectionChanged {
                let savedNotes = try noteRecords.compactMap { record -> SavedResult.ExerciseNote? in
                    guard let id = record.exerciseDefinitionID,
                          let text = try ExerciseNoteRecord.latest(for: id, in: editContext)?.text,
                          !text.isEmpty else { return nil }
                    return SavedResult.ExerciseNote(id: id, name: record.exerciseType, text: text)
                }
                let firstRecordID = records.first?.id
                let savedReflection: String
                if let firstRecordID {
                    let query = FetchDescriptor<ExerciseRecord>(predicate: #Predicate { $0.id == firstRecordID })
                    savedReflection = try editContext.fetch(query).first?.memo ?? ""
                } else { savedReflection = "" }
                result = SavedResult(exerciseNotes: savedNotes, reflection: savedReflection)
            } else { result = nil }
            try editContext.save()
            if !changedNoteIDs.isEmpty {
                WatchSessionManager.shared.syncExerciseLibraryToWatch(using: modelContext.container)
            }
            if let result { savedResult = result }
            else { onDismiss(effort) }
        } catch {
            noteError = error.localizedDescription
        }
    }

    private func closeWithoutNotes() {
        do {
            try modelContext.save()
            onDismiss(nil)
        } catch { noteError = error.localizedDescription }
    }

    // MARK: - PR Section

    private var prSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            HStack(spacing: DS.Spacing.xs) {
                Image(systemName: "trophy.fill")
                    .foregroundStyle(.yellow)
                Text(String(localized: "New PR!"))
                    .font(.headline.weight(.bold))
            }

            ForEach(prAchievements) { pr in
                prRow(pr)
            }
        }
        .padding(DS.Spacing.md)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
        .padding(.horizontal, DS.Spacing.lg)
        .accessibilityIdentifier("workout-completion-pr-section")
    }

    private func prRow(_ pr: WorkoutPRAchievement) -> some View {
        let rowLayout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.sm))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
        return rowLayout {
            Image(systemName: pr.kind.iconName)
                .font(.caption)
                .foregroundStyle(pr.kind.tintColor)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 2) {
                Text(pr.exerciseName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(DS.Color.textSecondary)
                Text(pr.kind.displayName)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }

            VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                Text(pr.value.formattedWithSeparator() + " kg")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(theme.heroTextGradient)
                if let prev = pr.previousValue, prev > 0 {
                    let delta = pr.value - prev
                    if delta > 0 {
                        Text("+\(delta.formattedWithSeparator()) kg")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(DS.Color.activity)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}
