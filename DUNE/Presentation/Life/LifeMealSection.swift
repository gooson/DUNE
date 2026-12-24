import SwiftUI

struct LifeMealSection: View {
    @Binding var selectedDate: Date
    @State private var store = MealStore.shared
    @State private var records: [MealRecord] = []
    @State private var failed = false
    @State private var hasPending = false
    @State private var editor: MealRecord?
    @State private var showImports = false
    @State private var showPending = false

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            HStack {
                Label("Meals", systemImage: "fork.knife")
                    .font(DS.Typography.sectionTitle)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Add meal", systemImage: "plus") {
                    let date = initialTime
                    editor = MealRecord(consumedAt: date, kind: .at(date), items: [])
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("life-meal-add")
                .disabled(failed)
            }
            if failed {
                Text("Meal records are unavailable.").foregroundStyle(.secondary)
                Button("Retry") {
                    do { try store.retryOpen(); load() } catch { failed = true }
                }
            } else {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    MealMacroSummary(summary: MealNutritionSummary(records: records))
                    if records.isEmpty {
                        Text("No meals recorded.").font(.subheadline).foregroundStyle(.secondary)
                            .accessibilityIdentifier("life-meal-empty")
                    }
                    ForEach(records) { record in
                        Divider()
                        Button {
                            editor = record
                        } label: {
                            HStack(alignment: .center) {
                                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                    Text(verbatim: "\(record.kind.title) · \(record.consumedAt.formatted(date: .omitted, time: .shortened))")
                                        .font(.subheadline.weight(.semibold))
                                    Text(verbatim: record.groupedItems.map { MealDisplay.name($0.name) }.joined(separator: " · "))
                                        .font(.caption).foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                                Spacer(minLength: DS.Spacing.sm)
                                Text(verbatim: MealDisplay.energy(record.nutrients.energyKcal))
                                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("life-meal-record")
                    }
                }
                .padding(DS.Spacing.lg)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
                Button("Import meals from Health", systemImage: "heart.text.clipboard") { showImports = true }
                    .font(.subheadline)
                    .accessibilityIdentifier("life-meal-import")
                if hasPending {
                    Button("Health sync pending", systemImage: "arrow.trianglehead.clockwise.rotate.90") { showPending = true }
                        .font(.subheadline)
                        .accessibilityIdentifier("life-meal-pending")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("life-meal-section")
        .task(id: LoadKey(date: selectedDate, revision: store.revision)) { load() }
        .sheet(item: $editor) { record in
            MealEditorSheet(record: record, store: store)
        }
        .sheet(isPresented: $showImports) {
            MealHealthImportSheet(date: selectedDate, store: store)
        }
        .sheet(isPresented: $showPending) {
            MealHealthSyncSheet(store: store)
        }
    }

    private var initialTime: Date {
        if Calendar.current.isDateInToday(selectedDate) { return .now }
        return Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: selectedDate) ?? selectedDate
    }

    private func load() {
        do {
            records = try store.records(on: selectedDate)
            hasPending = try store.hasPendingExports()
            failed = false
        } catch {
            records = []
            failed = true
        }
    }

    private struct LoadKey: Equatable { let date: Date; let revision: Int }
}
