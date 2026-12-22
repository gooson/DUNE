import SwiftUI

struct MealHealthImportSheet: View {
    @Environment(\.dismiss) private var dismiss
    let date: Date
    let store: MealStore
    @State private var foods: [MealHealthFood] = []
    @State private var localRecords: [MealRecord] = []
    @State private var loaded = false
    @State private var loading = false
    @State private var failed = false
    @State private var candidate: MealHealthFood?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if loading { ProgressView() }
                    else if failed { Text("Could not load Health records. Try again.").foregroundStyle(.secondary) }
                    else if loaded && foods.isEmpty {
                        Text("No nutrition records received from Health.").foregroundStyle(.secondary)
                    }
                    Button("Load nutrition from Health", systemImage: "heart.text.clipboard") { Task { await load() } }
                        .disabled(loading)
                        .accessibilityIdentifier("meal-health-load")
                }
                ForEach(foods) { food in
                    Section {
                        Text(verbatim: food.name ?? String(localized: "Nutrition record"))
                            .font(.headline)
                        Text(verbatim: "\(food.date.formatted(date: .omitted, time: .shortened)) · \(MealDisplay.energy(food.nutrients.energyKcal))")
                            .font(.subheadline)
                        Text(verbatim: food.source.name + (food.source.device.map { " · \($0)" } ?? ""))
                            .font(.caption).foregroundStyle(.secondary)
                        DisclosureGroup("Measurement source") {
                            Text(verbatim: food.source.bundleIdentifier).font(.caption)
                            Text(verbatim: food.id.uuidString).font(.caption2)
                        }
                        if localRecords.contains(where: { $0.importedHealthID == food.id }) {
                            Label("Already imported", systemImage: "checkmark.circle").foregroundStyle(.secondary)
                        } else if isDuplicateCandidate(food) {
                            Label("Possible duplicate", systemImage: "doc.on.doc")
                                .font(.caption).foregroundStyle(.orange)
                            Button("Review duplicate") { candidate = food }
                                .accessibilityIdentifier("meal-health-duplicate")
                        } else {
                            Button("Import meal") { importFood(food) }
                                .accessibilityIdentifier("meal-health-import")
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background { SheetWaveBackground() }
            .navigationTitle("Health nutrition")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog("Similar meal records found", isPresented: Binding(get: { candidate != nil }, set: { if !$0 { candidate = nil } }), presenting: candidate) { food in
                Button("Import as separate meal") { importFood(food) }
                Button("Cancel", role: .cancel) {}
            } message: { food in
                Text(verbatim: comparisonText(food))
            }
        }
    }

    private func comparisonText(_ food: MealHealthFood) -> String {
        let newValue = "\(food.date.formatted(date: .omitted, time: .shortened)) · \(food.source.name) · \(MealDisplay.energy(food.nutrients.energyKcal))"
        let local = localRecords.filter { food.resembles($0) }.map { "\($0.consumedAt.formatted(date: .omitted, time: .shortened)) · DUNE · \(MealDisplay.energy($0.nutrients.energyKcal))" }
        let external = foods.filter { food.resembles($0) }.map { "\($0.date.formatted(date: .omitted, time: .shortened)) · \($0.source.name) · \(MealDisplay.energy($0.nutrients.energyKcal))" }
        return ([newValue] + local + external).joined(separator: "\n")
    }

    private func isDuplicateCandidate(_ food: MealHealthFood) -> Bool {
        localRecords.contains { food.resembles($0) } || foods.contains { food.resembles($0) }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            guard let interval = Calendar.current.dateInterval(of: .day, for: date) else { return }
            localRecords = try store.records(on: date)
            let exclude = Set(localRecords.map(\.id) + (try store.pendingExports().map(\.id)))
            try await MealHealthService.shared.requestReadAccess()
            foods = try await MealHealthService.shared.nutrition(in: interval, excludingMealIDs: exclude)
            loaded = true
            failed = false
        } catch { failed = true }
    }

    private func evidence(_ source: MealHealthSource, children: [MealSourceEvidence] = []) -> MealSourceEvidence {
        MealSourceEvidence(id: source.id, name: source.name, bundleIdentifier: source.bundleIdentifier,
                           version: source.version, device: source.device, syncIdentifier: source.syncIdentifier,
                           syncVersion: source.syncVersion, productType: source.productType,
                           operatingSystem: source.operatingSystem, deviceIdentifier: source.deviceIdentifier, children: children)
    }

    private func importFood(_ food: MealHealthFood) {
        do {
            let name = food.name ?? String(localized: "Nutrition record")
            let item = MealItem(name: name, quantity: nil, unit: .grams, basisAmount: 1,
                                basisNutrients: food.nutrients, source: food.source.name,
                                sourceID: food.id.uuidString, hasAbsoluteNutrients: true,
                                importedEvidence: evidence(food.source, children: food.samples.map { evidence($0) }))
            let record = MealRecord(consumedAt: food.date, kind: .at(food.date),
                                    items: [item], importedHealthID: food.id)
            try store.save(record)
            localRecords = try store.records(on: date)
            candidate = nil
        } catch { failed = true }
    }
}

struct MealHealthSyncSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: MealStore
    @State private var pending: [MealExportJob] = []
    @State private var failed = false
    @State private var complete = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(pending) { job in
                        VStack(alignment: .leading) {
                            Text(job.target == nil ? "Deletion pending" : "Export pending")
                            if let record = job.target ?? job.previous {
                                Text(verbatim: record.items.map(\.name).joined(separator: " · ")).font(.caption)
                            }
                        }
                    }
                    if complete { Label("Health sync complete", systemImage: "checkmark.circle") }
                    if failed { Text("Health sync is incomplete. Check permissions and retry.").foregroundStyle(.secondary) }
                    Button("Sync with Health") { Task { await sync() } }
                        .disabled(store.isExporting || pending.isEmpty)
                        .accessibilityIdentifier("meal-health-sync")
                }
            }
            .scrollContentBackground(.hidden)
            .background { SheetWaveBackground() }
            .navigationTitle("Health sync")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task { refresh() }
        }
    }

    private func sync() async {
        do {
            try await MealHealthService.shared.requestWriteAccess()
            try await store.syncPendingExports { job in
                try await MealHealthService.shared.sync(previous: job.previous, current: job.target, version: job.version)
            }
            complete = true
            failed = false
        } catch { failed = true }
        refresh()
    }

    private func refresh() {
        do { pending = try store.pendingExports() } catch { failed = true }
    }
}
