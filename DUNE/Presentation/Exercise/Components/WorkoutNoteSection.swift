import SwiftUI
import SwiftData

/// The reusable exercise note is separate from a completed record's reflection.
struct WorkoutNoteSection: View {
    let exerciseID: String?
    var reflection: String = ""
    var record: ExerciseRecord? = nil

    @Environment(\.modelContext) private var modelContext
    @Environment(\.workoutRecordIsReadOnly) private var isReadOnly
    @State private var note = ""
    @State private var editing = false
    @State private var editingReflection = false
    @State private var displayedReflection = ""
    @State private var errorMessage: String?

    private var hasExerciseID: Bool {
        guard let exerciseID else { return false }
        return !exerciseID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    @ViewBuilder
    var body: some View {
        if hasExerciseID || !reflection.isEmpty || !displayedReflection.isEmpty || record != nil {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            if hasExerciseID {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text("Exercise Note").font(.headline)
                    Text(note.isEmpty ? String(localized: "No exercise note yet") : note)
                        .foregroundStyle(note.isEmpty ? .secondary : .primary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("workout-exercise-note-value")
                    if !isReadOnly {
                        Button("Edit Exercise Note") { editing = true }
                            .accessibilityIdentifier("workout-exercise-note-edit")
                    }
                }
            }
            if !displayedReflection.isEmpty || record != nil {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text("Workout Reflection").font(.headline)
                    Text(displayedReflection.isEmpty ? String(localized: "No reflection recorded") : displayedReflection)
                        .foregroundStyle(displayedReflection.isEmpty ? .secondary : .primary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("workout-reflection-value")
                    if let record, !isReadOnly {
                        Button("Edit Reflection") { editingReflection = true }
                            .accessibilityIdentifier("workout-reflection-edit")
                            .sheet(isPresented: $editingReflection) {
                                WorkoutReflectionEditor(record: record) { displayedReflection = $0 }
                            }
                    }
                }
            }
        }
        .padding(DS.Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
        .task(id: exerciseID) { reload(); displayedReflection = record?.memo ?? reflection }
        .onChange(of: record?.memo) { _, latest in
            displayedReflection = latest ?? reflection
        }
        .onChange(of: reflection) { _, latest in
            if record == nil { displayedReflection = latest }
        }
        .sheet(isPresented: $editing) {
            if let exerciseID {
                WorkoutExerciseNoteEditor(exerciseID: exerciseID) { reload() }
            }
        }
        .alert("Could not load the exercise note", isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) { Button("OK") { errorMessage = nil } } message: { Text(errorMessage ?? "") }
        }
    }

    private func reload() {
        guard hasExerciseID, let exerciseID else { return }
        do {
            let readContext = ModelContext(modelContext.container)
            note = try ExerciseNoteRecord.latest(for: exerciseID, in: readContext)?.text ?? ""
        }
        catch { errorMessage = error.localizedDescription }
    }
}

struct WorkoutExerciseNoteEditor: View {
    let exerciseID: String
    var onSave: (() -> Void)? = nil

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var baseline = ""
    @State private var loaded = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Shown next time you do this exercise") {
                    TextField("Exercise Note", text: $text, axis: .vertical)
                        .lineLimit(3...8)
                        .accessibilityIdentifier("workout-exercise-note-input")
                }
            }
            .navigationTitle("Exercise Note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!loaded)
                        .accessibilityIdentifier("workout-exercise-note-save")
                }
            }
            .task {
                guard !loaded else { return }
                do {
                    baseline = try ExerciseNoteRecord.latest(for: exerciseID, in: modelContext)?.text ?? ""
                    text = baseline
                    loaded = true
                } catch { errorMessage = error.localizedDescription }
            }
            .alert("Could not save the exercise note", isPresented: Binding(
                get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
            )) { Button("OK") { errorMessage = nil } } message: { Text(errorMessage ?? "") }
        }
    }

    private func save() {
        do {
            let editContext = ModelContext(modelContext.container)
            let current = try ExerciseNoteRecord.latest(for: exerciseID, in: editContext)?.text ?? ""
            guard current == baseline else {
                errorMessage = String(localized: "This exercise note changed on another device. Reopen it to review the latest note.")
                return
            }
            let normalized = WorkoutNotePolicy.normalized(text)
            if normalized != baseline {
                try ExerciseNoteRecord.set(normalized, for: exerciseID, in: editContext)
                try editContext.save()
                WatchSessionManager.shared.syncExerciseLibraryToWatch(using: modelContext.container)
            }
            onSave?()
            dismiss()
        } catch { errorMessage = error.localizedDescription }
    }
}

struct WorkoutReflectionEditor: View {
    let record: ExerciseRecord
    var onSave: ((String) -> Void)? = nil

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var baseline = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Only for this workout") {
                    TextField("Workout Reflection", text: $text, axis: .vertical)
                        .lineLimit(3...8)
                        .accessibilityIdentifier("workout-reflection-edit-input")
                }
            }
            .navigationTitle("Workout Reflection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .accessibilityIdentifier("workout-reflection-edit-save")
                }
            }
            .onAppear { baseline = record.memo; text = baseline }
            .alert("Could not save the reflection", isPresented: Binding(
                get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
            )) { Button("OK") { errorMessage = nil } } message: { Text(errorMessage ?? "") }
        }
    }

    private func save() {
        do {
            let editContext = ModelContext(modelContext.container)
            let recordID = record.id
            let query = FetchDescriptor<ExerciseRecord>(predicate: #Predicate { $0.id == recordID })
            guard let editable = try editContext.fetch(query).first else {
                errorMessage = String(localized: "Could not find the saved workout. Reopen the record and try again.")
                return
            }
            guard editable.memo == baseline else {
                errorMessage = String(localized: "This reflection changed on another device. Reopen it to review the latest text.")
                return
            }
            let normalized = WorkoutNotePolicy.normalized(text)
            editable.memo = normalized
            try editContext.save()
            onSave?(normalized)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
