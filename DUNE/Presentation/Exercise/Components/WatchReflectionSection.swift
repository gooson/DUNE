import SwiftData
import SwiftUI

/// The HealthKit archive may arrive before its matching WatchConnectivity record.
struct WatchReflectionSection: View {
    let recordID: UUID
    let workoutID: String
    let record: ExerciseRecord?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.workoutRecordIsReadOnly) private var isReadOnly
    @Query private var drafts: [PendingWorkoutReflection]
    @State private var isEditing = false
    @State private var text = ""
    @State private var originalMemo = ""
    @State private var pendingWrite: Task<Void, Never>?
    @State private var failure: String?

    init(recordID: UUID, workoutID: String, record: ExerciseRecord?) {
        self.recordID = recordID
        self.workoutID = workoutID
        self.record = record
        _drafts = Query(filter: #Predicate<PendingWorkoutReflection> { $0.id == recordID && $0.healthKitWorkoutID == workoutID })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text("Workout Reflection").font(.headline)
            if record == nil {
                Label("Waiting for the Watch workout", systemImage: "applewatch")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("workout-reflection-waiting")
            }
            if isEditing {
                TextField("Workout Reflection", text: $text, axis: .vertical)
                    .lineLimit(2...6)
                    .accessibilityIdentifier("watch-reflection-input")
                    .onChange(of: text) { _, value in
                        if value.count > 500 { text = String(value.prefix(500)) }
                        else { scheduleDraft(value) }
                    }
                Button("Save Reflection") { submit() }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("watch-reflection-save")
                Button("Skip Reflection") { finishWithoutDraft() }
                    .accessibilityIdentifier("watch-reflection-skip")
            } else {
                if let memo = record?.memo, !memo.isEmpty {
                    Text(verbatim: memo).accessibilityIdentifier("workout-reflection-value")
                }
                if let draft = drafts.first, !draft.text.isEmpty {
                    Text("Saved on this iPhone").font(.caption).foregroundStyle(.secondary)
                    Text(verbatim: draft.text).accessibilityIdentifier("watch-reflection-draft")
                }
                if !isReadOnly {
                    Button("Edit Reflection") {
                        originalMemo = record?.memo ?? ""
                        text = drafts.first?.text ?? originalMemo
                        isEditing = true
                    }
                    .accessibilityIdentifier("watch-reflection-edit")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.lg)
        .workoutSummarySurface(cornerRadius: DS.Radius.md)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { flushDraft() }
        }
        .onDisappear { flushDraft() }
        .alert("Could not save the reflection", isPresented: Binding(
            get: { failure != nil }, set: { if !$0 { failure = nil } }
        )) { Button("OK") { failure = nil } } message: { Text(failure ?? "") }
    }

    private func draft(in context: ModelContext) throws -> PendingWorkoutReflection? {
        let id = recordID
        let hkID = workoutID
        return try context.fetch(FetchDescriptor<PendingWorkoutReflection>(predicate: #Predicate {
            $0.id == id && $0.healthKitWorkoutID == hkID
        })).first
    }

    private func stage(_ value: String, submitted: Bool, in context: ModelContext) throws {
        let existing = try draft(in: context)
        if value.isEmpty {
            if let existing { context.delete(existing) }
            return
        }
        let pending = existing ?? PendingWorkoutReflection(id: recordID, healthKitWorkoutID: workoutID)
        if existing == nil { context.insert(pending) }
        pending.text = value
        pending.isSubmitted = submitted
    }

    private func scheduleDraft(_ value: String) {
        pendingWrite?.cancel()
        pendingWrite = Task { @MainActor in
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            persistDraft(value)
            pendingWrite = nil
        }
    }

    private func flushDraft() {
        guard pendingWrite != nil else { return }
        pendingWrite?.cancel()
        pendingWrite = nil
        persistDraft(text)
    }

    private func persistDraft(_ value: String) {
        guard isEditing else { return }
        do {
            let context = ModelContext(modelContext.container)
            // Opening an editor initializes the field and must preserve a previously submitted draft.
            let existing = try draft(in: context)
            guard value != (existing?.text ?? originalMemo) else { return }
            try stage(value, submitted: false, in: context)
            try context.save()
        } catch { failure = error.localizedDescription }
    }

    private func submit() {
        flushDraft()
        let value = WorkoutNotePolicy.normalized(text)
        do {
            let context = ModelContext(modelContext.container)
            let id = recordID
            let saved = try context.fetch(FetchDescriptor<ExerciseRecord>(predicate: #Predicate { $0.id == id })).first
            if let saved {
                guard saved.memo == originalMemo || saved.memo == value else {
                    originalMemo = saved.memo
                    failure = String(localized: "The saved reflection changed. Review it before saving your draft.")
                    isEditing = false
                    return
                }
                saved.memo = value
                try stage("", submitted: false, in: context)
            } else {
                try stage(value, submitted: true, in: context)
            }
            try context.save()
            isEditing = false
        } catch { failure = error.localizedDescription }
    }

    private func finishWithoutDraft() {
        pendingWrite?.cancel()
        pendingWrite = nil
        do {
            let context = ModelContext(modelContext.container)
            try stage("", submitted: false, in: context)
            try context.save()
            isEditing = false
        } catch { failure = error.localizedDescription }
    }
}
