import SwiftUI

struct MealFoodSearchSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: MealStore
    let nutritionOnly: Bool
    @State private var query: String
    let onSelection: (MealItem) -> Void
    @State private var results: [FoodCatalogEntry] = []
    @State private var recents: [RecentMealFood] = []
    @State private var showAllRecents = false
    @State private var resultQuery = ""
    @State private var favorites: [MealItem] = []
    @State private var isSearching = true
    @State private var failed = false
    @State private var showPacks = false

    init(store: MealStore, initialQuery: String = "", nutritionOnly: Bool = false, onSelection: @escaping (MealItem) -> Void) {
        self.store = store
        self.nutritionOnly = nutritionOnly
        _query = State(initialValue: initialQuery)
        self.onSelection = onSelection
    }

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    var body: some View {
        let recent = recents.filter { $0.matches(trimmedQuery) }
        let visibleRecents = recent.prefix(showAllRecents || !trimmedQuery.isEmpty ? 20 : 3)
        let recentIDs = Set(visibleRecents.compactMap { $0.item.sourceID })
        let catalogMatches = results.filter {
            !recentIDs.contains($0.id) && (!nutritionOnly || $0.nutrients.hasKnownValue)
        }
        NavigationStack {
            List {
                if !recent.isEmpty {
                    Section {
                        ForEach(visibleRecents) { food in
                            itemRow(food.item, date: food.consumedAt, identifier: "meal-search-recent")
                        }
                    } header: {
                        HStack {
                            Text("Recent foods")
                            Spacer()
                            if trimmedQuery.isEmpty && recent.count > 3 {
                                Button(showAllRecents ? "Less" : "More") { showAllRecents.toggle() }
                                    .frame(minHeight: 44)
                                    .accessibilityIdentifier("meal-search-more")
                            }
                        }
                        .padding(.horizontal, DS.Spacing.sm)
                        .frame(minHeight: 44)
                        .background(.regularMaterial, in: Capsule())
                    }
                }
                if trimmedQuery.isEmpty && !favorites.isEmpty {
                    Section("Favorites") {
                        ForEach(favorites, id: \.favoriteKey) { item in
                            itemRow(item, identifier: "meal-search-favorite")
                        }
                    }
                }
                Section(trimmedQuery.isEmpty ? "Food catalog" : "Search results") {
                    if isSearching || resultQuery != query { ProgressView().accessibilityIdentifier("meal-search-loading") }
                    else if failed { Text("Food search is unavailable.").foregroundStyle(.secondary) }
                    else if catalogMatches.isEmpty && recent.isEmpty {
                        Text(nutritionOnly ? "No suggestions for this name." : "No matching food. Try a different name or enter it manually.")
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("meal-search-empty")
                    }
                    else { ForEach(catalogMatches) { entry in
                        Button {
                            onSelection(.fromCatalog(entry))
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                Text(verbatim: MealDisplay.name(entry.name)).font(.body.weight(.medium))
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
                recents = (try? store.recentFoods()) ?? []
                favorites = (try? store.favorites()) ?? []
                if nutritionOnly {
                    recents.removeAll { !$0.item.basisNutrients.hasKnownValue }
                    favorites.removeAll { !$0.basisNutrients.hasKnownValue }
                }
            }
        }
    }

    private func itemRow(_ item: MealItem, date: Date? = nil, identifier: String) -> some View {
        Button {
            onSelection(item.newItem())
            dismiss()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text(verbatim: item.displayName).font(.body.weight(.medium))
                    if let reference = item.nutritionReferenceName {
                        Label(reference, systemImage: "link").font(.caption)
                    }
                    Text(verbatim: item.source).font(.caption).foregroundStyle(.secondary)
                    if let date {
                        Text(verbatim: date.formatted(.dateTime.month().day().hour().minute()) + " · " + MealDisplay.amount(item))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Text(verbatim: MealDisplay.energy(item.consumedNutrients.energyKcal))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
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
            resultQuery = query
            results = matches
            isSearching = false
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            resultQuery = query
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
