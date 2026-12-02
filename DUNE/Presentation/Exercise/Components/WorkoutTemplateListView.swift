import SwiftUI
import SwiftData

struct WorkoutTemplateListView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query(sort: \WorkoutTemplate.updatedAt, order: .reverse) private var templates: [WorkoutTemplate]

    @State private var showingCreateSheet = false
    @State private var showingWeeklyPlan = false
    @State private var templateToEdit: WorkoutTemplate?
    @State private var templateToDelete: WorkoutTemplate?
    let onStartTemplate: (WorkoutTemplate) -> Void
    let onStartPlannedRoutine: ((WorkoutMenuRoutine, UUID) -> Void)?
    let onStartPlannedTemplate: ((WorkoutTemplate, UUID) -> Void)?

    init(onStartTemplate: @escaping (WorkoutTemplate) -> Void,
         onStartPlannedRoutine: ((WorkoutMenuRoutine, UUID) -> Void)? = nil,
         onStartPlannedTemplate: ((WorkoutTemplate, UUID) -> Void)? = nil) {
        self.onStartTemplate = onStartTemplate
        self.onStartPlannedRoutine = onStartPlannedRoutine
        self.onStartPlannedTemplate = onStartPlannedTemplate
    }

    var body: some View {
        Group {
            if templates.isEmpty {
                emptyState
            } else {
                templateList
            }
        }
        .englishNavigationTitle("Templates")
        .navigationBarTitleDisplayMode(.inline)
        .background { DetailWaveBackground() }
        .navigationDestination(isPresented: $showingWeeklyPlan) {
            WeeklyWorkoutPlanView(onStartTemplate: onStartTemplate,
                                  onStartRoutine: onStartPlannedRoutine,
                                  onStartPlannedTemplate: onStartPlannedTemplate)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showingWeeklyPlan = true } label: {
                    Label("Weekly Workout Plan", systemImage: "calendar")
                }
                .accessibilityIdentifier("workout-weekly-plan-open")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingCreateSheet = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityIdentifier("workout-template-list-add")
            }
        }
        .sheet(isPresented: $showingCreateSheet) {
            TemplateFormView()
        }
        .sheet(item: $templateToEdit) { template in
            TemplateFormView(template: template)
        }
        .confirmationDialog(
            "Delete Template?",
            isPresented: .init(
                get: { templateToDelete != nil },
                set: { if !$0 { templateToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let template = templateToDelete {
                    let id = template.id
                    modelContext.delete(template)
                    ExerciseLibraryBackup.didDelete(templateID: id, in: modelContext)
                    templateToDelete = nil
                }
            }
            Button("Cancel", role: .cancel) {
                templateToDelete = nil
            }
        } message: {
            Text("This will permanently remove the template from all devices.")
        }
        .onAppear {
            syncTemplatesToWatch()
        }
        .onChange(of: templates.count) { _, _ in
            syncTemplatesToWatch()
        }
        .onChange(of: templates.map(\.updatedAt)) { _, _ in
            syncTemplatesToWatch()
        }
    }

    private var emptyState: some View {
        VStack(spacing: DS.Spacing.md) {
            Image(systemName: "list.clipboard")
                .font(.system(size: 48))
                .foregroundStyle(.tertiary)
            Text("No Templates")
                .font(.headline)
            Text("Create templates for your workout routines")
                .font(.subheadline)
                .foregroundStyle(DS.Color.textSecondary)
            Button {
                showingCreateSheet = true
            } label: {
                Label("Create Template", systemImage: "plus.circle.fill")
            }
            .buttonStyle(.borderedProminent)
            .foregroundStyle(DS.Color.onActivity)
            .tint(DS.Color.activity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("workout-template-list-screen")
    }

    private var templateList: some View {
        List {
            ForEach(templates) { template in
                Button {
                    onStartTemplate(template)
                } label: {
                    templateRow(template)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(templateRowAccessibilityIdentifier(for: template))
                .swipeActions(edge: .leading, allowsFullSwipe: false) {
                    Button {
                        templateToEdit = template
                    } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                    .tint(.orange)
                    .accessibilityIdentifier(templateEditAccessibilityIdentifier(for: template))
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        templateToDelete = template
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .accessibilityIdentifier("workout-template-list-screen")
    }

    private func templateRow(_ template: WorkoutTemplate) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            HStack {
                Text(template.name)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Image(systemName: "play.circle.fill")
                    .font(.title3)
                    .foregroundStyle(DS.Color.activity)
            }

            let detailLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
                : AnyLayout(HStackLayout(spacing: DS.Spacing.xs))
            detailLayout {
                Text("\(template.exerciseEntries.count) exercises")
                    .font(.caption)
                    .foregroundStyle(DS.Color.textSecondary)

                if !template.exerciseEntries.isEmpty {
                    if !dynamicTypeSize.isAccessibilitySize {
                        Text("\u{00B7}")
                            .foregroundStyle(.tertiary)
                    }
                    Text(template.exerciseEntries.map(\.exerciseName).prefix(3).joined(separator: ", "))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                        .fixedSize(horizontal: false, vertical: dynamicTypeSize.isAccessibilitySize)
                }
            }
        }
        .padding(.vertical, DS.Spacing.xxs)
    }

    private func templateRowAccessibilityIdentifier(for template: WorkoutTemplate) -> String {
        let slug = templateAccessibilitySlug(for: template)

        if slug.isEmpty {
            return "workout-template-row-\(template.id.uuidString.lowercased())"
        }

        return "workout-template-row-\(slug)"
    }

    private func templateEditAccessibilityIdentifier(for template: WorkoutTemplate) -> String {
        let slug = templateAccessibilitySlug(for: template)

        if slug.isEmpty {
            return "workout-template-edit-\(template.id.uuidString.lowercased())"
        }

        return "workout-template-edit-\(slug)"
    }

    private func templateAccessibilitySlug(for template: WorkoutTemplate) -> String {
        template.name
            .lowercased()
            .replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }

    private func syncTemplatesToWatch() {
        WatchSessionManager.shared.syncWorkoutTemplatesToWatch(using: modelContext)
    }
}
