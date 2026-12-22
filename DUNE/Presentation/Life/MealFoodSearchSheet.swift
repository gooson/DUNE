import SwiftUI

struct MealFoodSearchSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: MealStore
    @State private var query: String
    let onSelection: (MealItem) -> Void
    @State private var results: [FoodCatalogEntry] = []
    @State private var recents: [MealItem] = []
    @State private var favorites: [MealItem] = []
    @State private var isSearching = true
    @State private var failed = false
    @State private var showPacks = false

    init(store: MealStore, initialQuery: String = "", onSelection: @escaping (MealItem) -> Void) {
        self.store = store
        _query = State(initialValue: initialQuery)
        self.onSelection = onSelection
    }

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty {
                    if !favorites.isEmpty {
                        Section("Favorites") { ForEach(favorites) { item in itemRow(item, identifier: "meal-search-favorite") } }
                    }
                    if !recents.isEmpty {
                        Section("Recent foods") { ForEach(recents) { item in itemRow(item, identifier: "meal-search-recent") } }
                    }
                }
                Section(query.isEmpty ? "Food catalog" : "Search results") {
                    if isSearching { ProgressView().accessibilityIdentifier("meal-search-loading") }
                    else if failed { Text("Food search is unavailable.").foregroundStyle(.secondary) }
                    else if results.isEmpty {
                        Text("No matching food. Try a different name or enter it manually.")
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("meal-search-empty")
                    }
                    if !isSearching && !failed { ForEach(results) { entry in
                        Button {
                            onSelection(.fromCatalog(entry))
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                Text(verbatim: entry.name).font(.body.weight(.medium))
                                if let detail = entry.brand ?? entry.preparation { Text(verbatim: detail).font(.caption) }
                                Text(verbatim: "\(entry.source) · \(MealDisplay.value(entry.basisAmount)) \(entry.basisUnit.symbol) · \(MealDisplay.energy(entry.nutrients.energyKcal))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("meal-search-result")
                    } }
                }
            }
            .searchable(text: $query, prompt: "Food name or barcode")
            .scrollContentBackground(.hidden)
            .background { SheetWaveBackground() }
            .navigationTitle("Find food")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("Food databases", systemImage: "externaldrive") { showPacks = true }
                        .accessibilityIdentifier("meal-search-packs")
                }
            }
            .sheet(isPresented: $showPacks, onDismiss: { Task { await search(query) } }) { MealCatalogPacksSheet() }
            .task(id: query) { await search(query) }
            .onAppear {
                recents = (try? store.recentItems()) ?? []
                favorites = (try? store.favorites()) ?? []
            }
        }
    }

    private func itemRow(_ item: MealItem, identifier: String) -> some View {
        Button {
            onSelection(item.newItem())
            dismiss()
        } label: {
            VStack(alignment: .leading) {
                Text(verbatim: item.name)
                Text(verbatim: item.source).font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    private func search(_ query: String) async {
        isSearching = true
        failed = false
        do {
            try await Task.sleep(for: .milliseconds(180))
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            let matches: [FoodCatalogEntry]
            if !trimmed.isEmpty && trimmed.allSatisfy(\.isNumber) {
                matches = try await FoodCatalogStore.shared.lookup(barcode: trimmed)
            } else {
                matches = try await FoodCatalogStore.shared.search(trimmed)
            }
            try Task.checkCancellation()
            results = matches
            isSearching = false
        } catch is CancellationError {
            return
        } catch {
            results = []
            failed = true
            isSearching = false
        }
    }
}

struct MealCatalogPacksSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var installed: Set<FoodCatalogPack> = []
    @State private var working: FoodCatalogPack?
    @State private var failed = false
    var body: some View {
        NavigationStack {
            List {
                Section("Food databases") {
                    LabeledContent("Korean foods and ingredients", value: String(localized: "Included"))
                    ForEach(FoodCatalogPack.allCases, id: \.self) { pack in
                        Button {
                            Task { await toggle(pack) }
                        } label: {
                            HStack {
                                Text(pack == .processedKR ? "Korean packaged foods" : "USDA foods")
                                Spacer()
                                if working == pack { ProgressView() }
                                else { Text(installed.contains(pack) ? "Remove" : "Install").font(.subheadline) }
                            }
                        }
                        .disabled(working != nil)
                        .accessibilityIdentifier("meal-pack-\(pack.rawValue)")
                    }
                }
                if failed { Text("Could not update food database. Try again.").foregroundStyle(.secondary) }
            }
            .scrollContentBackground(.hidden)
            .background { SheetWaveBackground() }
            .navigationTitle("Food databases")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task { await refresh() }
        }
    }

    private func refresh() async {
        do { installed = try await FoodCatalogStore.shared.installedPacks(); failed = false }
        catch { failed = true }
    }

    private func toggle(_ pack: FoodCatalogPack) async {
        working = pack; defer { working = nil }
        do {
            try await FoodCatalogStore.shared.setInstalled(!installed.contains(pack), pack: pack)
            await refresh()
        } catch { failed = true }
    }
}
