import SwiftUI
import UIKit

struct MealEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var record: MealRecord
    let store: MealStore
    @State private var searchRequest: SearchRequest?
    @State private var itemEditor: ItemEditorRequest?
    @State private var replacement: MealItem?
    @State private var pendingResult: MealCaptureReview?
    @State private var captureContexts: [UUID: MealItemCaptureContext] = [:]
    @State private var pendingItem: MealItem?
    @State private var chooseFoodAfterEdit = false
    @State private var captureMode: MealCaptureMode?
    @State private var confirmDelete = false
    @State private var confirmDiscard = false
    @State private var errorMessage: String?
    @State private var exportRequested = false
    @State private var barcodeChoices: [String] = []
    @State private var isSaving = false
    private let original: MealRecord

    /// Pair each nested sheet presentation with the exact data to display.
    private struct SearchRequest: Identifiable {
        let query: String
        let replacement: MealItem?
        let id = UUID()

        init(query: String, replacement: MealItem? = nil) {
            self.query = query
            self.replacement = replacement
        }
    }

    private struct ItemEditorRequest: Identifiable {
        let item: MealItem
        let captureContext: MealItemCaptureContext?
        var id: UUID { item.id }
    }

    private let onSave: (Date) -> Void

    init(record: MealRecord, store: MealStore, isDraft: Bool = false, onSave: @escaping (Date) -> Void = { _ in }) {
        self.onSave = onSave
        original = record
        isExisting = !isDraft && !record.items.isEmpty
        _record = State(initialValue: record)
        self.store = store
    }

    private let isExisting: Bool
    private var isImported: Bool { record.importedHealthID != nil }
    private var hasExport: Bool { (try? store.exportJob(for: record.id)) != nil }
    private var canExport: Bool { record.canExportToHealth }
    private var isDirty: Bool { record != original }
    private var canSave: Bool { record.isValid && record.items.allSatisfy { !$0.isEstimated } && record.consumedAt <= Date.now && !isSaving }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    MealMacroSummary(summary: MealNutritionSummary(records: [record]))
                }
                Section("Foods") {
                    ForEach(record.items) { item in
                        VStack(spacing: DS.Spacing.xs) {
                        Button {
                            editItem(item)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                    Text(verbatim: item.displayName)
                                        .font(.body.weight(.medium))
                                    if item.quantity != nil {
                                        Text(verbatim: MealDisplay.amount(item))
                                            .font(.caption).foregroundStyle(.secondary)
                                    } else {
                                        Text("Amount unknown").font(.caption).foregroundStyle(.secondary)
                                    }
                                    if item.isEstimated {
                                        Text("Review needed").font(.caption).foregroundStyle(.orange)
                                    }
                                    Text(verbatim: item.source).font(.caption2).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(verbatim: MealDisplay.energy(item.consumedNutrients.energyKcal))
                                    .foregroundStyle(.secondary)
                                Image(systemName: "chevron.right").font(.caption)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("meal-editor-item")
                        if let group = record.legacyBreadGroup(for: item), let weight = item.quantity {
                            Button {
                                record.items.removeAll { $0.id != item.id && group.ids.contains($0.id) }
                                upsert(group.combined)
                            } label: {
                                Text("Combine \(MealDisplay.value(Double(group.ids.count))) pieces · \(MealDisplay.value(weight)) g each")
                                    .frame(minHeight: 44)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityIdentifier("meal-editor-combine")
                        }
                        if !isImported, let count = item.pieceCount, let weight = item.gramsPerPiece {
                            HStack {
                                Button { editItem(item) } label: {
                                    Text("One piece · \(MealDisplay.value(weight)) g")
                                        .frame(minHeight: 44)
                                }
                                .accessibilityIdentifier("meal-editor-piece-weight")
                                Spacer()
                                PieceControls(count: count, canIncrease: item.withPieces(count + 1, grams: weight) != nil) { next in
                                    if let updated = item.withPieces(next, grams: weight) { upsert(updated) }
                                }
                            }
                            .buttonStyle(.borderless)
                        }
                        }
                        .swipeActions {
                            Button("Remove", role: .destructive) { remove(item.id) }
                        }
                    }
                    if !isImported {
                    Button("Find food", systemImage: "magnifyingglass") { replacement = nil; searchRequest = SearchRequest(query: "") }
                        .accessibilityIdentifier("meal-editor-search")
                    Button("Manual entry", systemImage: "square.and.pencil") { editItem(.manual()) }
                        .accessibilityIdentifier("meal-editor-manual")
                    Button("Meal Photo", systemImage: "camera") { captureMode = .food }
                        .accessibilityIdentifier("meal-editor-photo")
                    Button("Nutrition Label", systemImage: "text.viewfinder") { captureMode = .label }
                        .accessibilityIdentifier("meal-editor-label")
                    Button("Barcode", systemImage: "barcode.viewfinder") { captureMode = .barcode }
                        .accessibilityIdentifier("meal-editor-barcode")
                    }
                }
                Section("Meal time") {
                    Picker("Meal", selection: $record.kind) {
                        ForEach(MealKind.allCases) { kind in
                            Text(verbatim: kind.title).tag(kind)
                        }
                    }
                    .accessibilityIdentifier("meal-editor-kind")
                    DatePicker("Date and time", selection: $record.consumedAt, in: ...Date.now)
                        .accessibilityIdentifier("meal-editor-date")
                }
                .disabled(isImported)
                if record.importedHealthID == nil {
                    Section {
                        if hasExport {
                            Text("Changes to exported meals are queued for Health sync.").font(.caption).foregroundStyle(.secondary)
                        } else {
                            Toggle("Export to Health", isOn: $exportRequested)
                                .disabled(!canExport)
                                .accessibilityIdentifier("meal-editor-health-export")
                        }
                    }
                }
                if let errorMessage {
                    Section { Text(verbatim: errorMessage).foregroundStyle(.secondary) }
                }
                if isExisting {
                    Section {
                        Button("Delete meal", role: .destructive) { confirmDelete = true }
                            .accessibilityIdentifier("meal-editor-delete")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background { SheetWaveBackground() }
            .disabled(isSaving)
            .onChange(of: canExport) { _, allowed in if !allowed { exportRequested = false } }
            .navigationTitle(isExisting ? "Edit meal" : "Add meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if isDirty { confirmDiscard = true } else { dismiss() }
                    }
                    .disabled(isSaving)
                    .accessibilityIdentifier("meal-editor-cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(!canSave)
                        .accessibilityIdentifier("meal-editor-save")
                }
            }
            .confirmationDialog("Discard changes?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard", role: .destructive) { dismiss() }
            }
            .confirmationDialog("Delete this meal?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete meal", role: .destructive) { delete() }
            }
        }
        .interactiveDismissDisabled(isDirty || isSaving)
        .sheet(item: $searchRequest, onDismiss: {
            if let pendingItem {
                editItem(pendingItem); self.pendingItem = nil
            } else if let replacement { editItem(replacement) }
            replacement = nil
        }) { request in
            MealFoodSearchSheet(store: store, initialQuery: request.query) { item in
                if let replacement = request.replacement {
                    var item = item
                    item.id = replacement.id
                    item.quantity = replacement.unit == item.unit ? replacement.quantity : nil
                    item.gramsPerPiece = replacement.sourceID != nil && replacement.sourceID == item.sourceID
                        && replacement.unit == item.unit ? replacement.gramsPerPiece : nil
                    item.isEstimated = true
                    pendingItem = item
                } else {
                    let newItem = item.newItem()
                    pendingItem = newItem
                }
            }
        }
        .sheet(item: $itemEditor, onDismiss: {
            if chooseFoodAfterEdit {
                chooseFoodAfterEdit = false
                searchRequest = SearchRequest(query: replacement?.name ?? "", replacement: replacement)
            }
            discardUnusedCaptureContexts()
        }) { request in
            MealItemEditorSheet(item: request.item, saved: record.items.contains { $0.id == request.item.id }, store: store,
                                allowPieces: !isImported, captureContext: request.captureContext, onSave: upsert, onRemove: { remove(request.item.id) },
                                onChooseFood: { replacement = $0; chooseFoodAfterEdit = true })
        }
        .confirmationDialog("Choose barcode", isPresented: Binding(get: { !barcodeChoices.isEmpty }, set: { if !$0 { barcodeChoices = [] } })) {
            ForEach(barcodeChoices, id: \.self) { code in Button(code) { lookupCode(code) } }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(item: $captureMode, onDismiss: {
            if let pendingResult { self.pendingResult = nil; consumeCapture(pendingResult) }
        }) { mode in
            MealCaptureSheet(mode: mode, store: store, remainingItems: max(0, 100 - record.items.count)) {
                pendingResult = $0
            }
        }
    }

    private func editItem(_ item: MealItem, captureContext: MealItemCaptureContext? = nil) {
        itemEditor = ItemEditorRequest(item: item, captureContext: captureContext ?? captureContexts[item.id])
    }

    private func upsert(_ item: MealItem) {
        if let index = record.items.firstIndex(where: { $0.id == item.id }) { record.items[index] = item }
        else if let index = record.items.firstIndex(where: { $0.addingPieces(from: item) != nil }),
                let combined = record.items[index].addingPieces(from: item) {
            record.items[index] = combined
        } else { record.items.append(item) }
    }

    private func remove(_ id: UUID) {
        record.items.removeAll { $0.id == id }
        captureContexts.removeValue(forKey: id)
    }

    private func discardUnusedCaptureContexts() {
        let savedIDs = Set(record.items.map(\.id))
        captureContexts = captureContexts.filter { savedIDs.contains($0.key) || $0.key == replacement?.id }
    }

    private func consumeCapture(_ review: MealCaptureReview) {
        switch review.result {
        case .foods(let candidates):
            for candidate in candidates.prefix(max(0, 100 - record.items.count)) {
                let item = review.choices[candidate.id] ?? MealItem.fromPhoto(candidate)
                captureContexts[item.id] = MealItemCaptureContext(
                    previewData: review.previewData, content: .candidate(candidate)
                )
                upsert(item)
            }
        case .label(let label):
            let item = MealItem.fromLabel(label)
            let context = MealItemCaptureContext(
                previewData: review.previewData, content: .label(label.recognizedText)
            )
            captureContexts[item.id] = context
            editItem(item, captureContext: context)
        case .barcodes(let codes):
            if codes.count > 1 { barcodeChoices = codes }
            else if let code = codes.first { lookupCode(code) }
        }
    }

    private func lookupCode(_ code: String) {
        barcodeChoices = []
        Task {
            do {
                let matches = try await FoodCatalogStore.shared.lookup(barcode: code)
                if let first = matches.first, matches.count == 1 { editItem(.fromCatalog(first)) }
                else { replacement = nil; searchRequest = SearchRequest(query: code) }
            } catch { errorMessage = String(localized: "Food search is unavailable.") }
        }
    }

    private func save() async {
        guard canSave else { return }
        if isExisting && !isDirty && !exportRequested {
            dismiss()
            return
        }
        isSaving = true
        defer { isSaving = false }
        do {
            try store.save(record, exportRequested: exportRequested)
            onSave(record.consumedAt)
            if exportRequested {
                do {
                    try await MealHealthService.shared.requestWriteAccess()
                    try await store.syncPendingExports(ids: [record.id]) { job in
                        try await MealHealthService.shared.sync(previous: job.previous, current: job.target, version: job.version)
                    }
                } catch { /* The durable pending job is surfaced in Life for retry. */ }
            }
            dismiss()
        } catch {
            errorMessage = String(localized: "Could not save meal. Try again.")
        }
    }

    private func delete() {
        do { try store.delete(record.id); dismiss() }
        catch { errorMessage = String(localized: "Could not delete meal. Try again.") }
    }
}

extension MealCaptureMode: Identifiable, Hashable {
    var id: Self { self }
}

private struct PieceControls: View {
    let count: Double
    let canIncrease: Bool
    let change: (Double) -> Void

    var body: some View {
        HStack(spacing: DS.Spacing.xs) {
            Button { change(max(0.5, count - 1)) } label: {
                Image(systemName: "minus").frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .disabled(count <= 0.5)
            .accessibilityLabel("Decrease pieces")
            .accessibilityIdentifier("meal-piece-minus")
            Text("\(MealDisplay.value(count)) pcs")
                .monospacedDigit()
                .accessibilityIdentifier("meal-piece-count")
            Button { change(count + 1) } label: {
                Image(systemName: "plus").frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .disabled(!canIncrease)
            .accessibilityLabel("Increase pieces")
            .accessibilityIdentifier("meal-piece-plus")
        }
        .buttonStyle(.borderless)
        .background(.thinMaterial, in: Capsule())
    }
}

struct MealItemEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var item: MealItem
    let saved: Bool
    let store: MealStore
    let allowPieces: Bool
    let captureContext: MealItemCaptureContext?
    let onSave: (MealItem) -> Void
    let onRemove: () -> Void
    let onChooseFood: (MealItem) -> Void
    @FocusState private var textFocused: String?
    @State private var isFavorite = false
    @State private var error = false
    @State private var showReviewPhoto = false
    @State private var showRecognizedText = false
    @State private var pieceWeight: Double?
    @State private var usesPieces = false
    @State private var didLoadPortion = false
    @State private var pieces: Double?

    private var portion: MealItem? {
        guard usesPieces else { return item }
        guard let pieces, let pieceWeight else { return nil }
        return item.withPieces(pieces, grams: pieceWeight)
    }

    private func useWeight() {
        if let portion { item.quantity = portion.quantity }
        item.gramsPerPiece = nil
        usesPieces = false
        pieceWeight = nil
        pieces = nil
    }

    var body: some View {
        NavigationStack {
            Form {
                if let captureContext { captureReview(captureContext) }
                Section("Food") {
                    TextField("Food name", text: Binding(
                        get: { item.displayName },
                        set: { item.name = $0 }
                    ))
                        .focused($textFocused, equals: "name")
                        .disabled(item.hasAbsoluteNutrients == true)
                        .accessibilityIdentifier("meal-item-name")
                    if item.hasAbsoluteNutrients != true {
                    Button("Choose food from catalog", systemImage: "magnifyingglass") {
                        guard let portion else { return }
                        dismiss()
                        onChooseFood(portion)
                    }
                    .disabled(portion == nil)
                    .accessibilityIdentifier("meal-item-catalog")
                    Button(isFavorite ? "Remove favorite" : "Add favorite", systemImage: isFavorite ? "star.fill" : "star") {
                        guard let portion else { return }
                        do { try store.toggleFavorite(portion); isFavorite.toggle() } catch { self.error = true }
                    }
                    .disabled(portion?.isValid != true)
                    .accessibilityIdentifier("meal-item-favorite")
                    }
                    Text(verbatim: item.source)
                        .foregroundStyle(.secondary)
                    if let release = item.sourceRelease { Text(verbatim: release).font(.caption).foregroundStyle(.secondary) }
                    if let evidence = item.importedEvidence {
                        DisclosureGroup("Measurement source") {
                            Text(verbatim: evidence.name)
                            Text(verbatim: evidence.bundleIdentifier).font(.caption)
                            if let device = evidence.device { Text(verbatim: device).font(.caption) }
                            if let version = evidence.version { Text(verbatim: version).font(.caption) }
                            Text(verbatim: evidence.id.uuidString).font(.caption2)
                            ForEach(evidence.children, id: \.id) { child in
                                Text(verbatim: "\(child.name) · \(child.id.uuidString)").font(.caption2)
                            }
                        }
                        .accessibilityIdentifier("meal-item-import-source")
                    }
                }
                Section("Amount eaten") {
                    if item.hasAbsoluteNutrients == true {
                        Text("Amount unknown").foregroundStyle(.secondary)
                    } else {
                    if usesPieces {
                        HStack {
                            Text("Weight per piece (g)")
                            TextField("Weight per piece (g)", value: $pieceWeight, format: .number)
                                .multilineTextAlignment(.trailing)
                                .keyboardType(.decimalPad)
                                .focused($textFocused, equals: "pieceWeight")
                                .accessibilityIdentifier("meal-item-piece-weight")
                        }
                        HStack {
                            Text("Pieces")
                            TextField("Pieces", value: $pieces, format: .number)
                                .multilineTextAlignment(.trailing)
                                .keyboardType(.decimalPad)
                                .focused($textFocused, equals: "pieces")
                                .accessibilityIdentifier("meal-item-pieces")
                        }
                        if let portion, let count = portion.pieceCount, let weight = portion.gramsPerPiece {
                            PieceControls(count: count, canIncrease: portion.withPieces(count + 1, grams: weight) != nil) {
                                pieces = $0
                            }
                            LabeledContent("Amount", value: MealDisplay.amount(portion))
                            HStack {
                                Text("Energy")
                                Spacer()
                                Text(verbatim: MealDisplay.energy(portion.consumedNutrients.energyKcal))
                                    .foregroundStyle(.secondary)
                                    .accessibilityIdentifier("meal-item-piece-energy")
                            }
                        } else {
                            Text("Enter a positive weight and a count in half pieces.").foregroundStyle(.secondary)
                        }
                        Button("Enter weight") { useWeight() }
                            .accessibilityIdentifier("meal-item-use-weight")
                    } else {
                    if allowPieces && item.supportsPieces {
                        let weight = captureContext == nil && item.name.contains("빵") ? item.packageAmount ?? item.servingAmount ?? item.quantity : nil
                        Button {
                            usesPieces = true
                            pieceWeight = weight
                            if case .candidate(let candidate) = captureContext?.content {
                                pieces = Double(candidate.pieceCount ?? 1)
                            } else {
                                pieces = 1
                            }
                        } label: {
                            if let weight { Text("One piece · \(MealDisplay.value(weight)) g") }
                            else { Text("Enter pieces") }
                        }
                        .accessibilityIdentifier("meal-item-use-pieces")
                    }
                    TextField("Amount", value: $item.quantity, format: .number)
                        .keyboardType(.decimalPad)
                        .focused($textFocused, equals: "amount")
                        .accessibilityIdentifier("meal-item-amount")
                    Picker("Unit", selection: $item.unit) {
                        ForEach(MealQuantityUnit.allCases, id: \.self) {
                            Text(verbatim: $0.symbol).tag($0)
                        }
                    }
                    .disabled(item.sourceID != nil)
                    .accessibilityIdentifier("meal-item-unit")
                    if let serving = item.servingAmount {
                        Button {
                            item.quantity = serving
                        } label: {
                            Text("One serving · \(MealDisplay.value(serving)) \(item.unit.symbol)")
                        }
                        .accessibilityIdentifier("meal-item-serving")
                    }
                    if let package = item.packageAmount, package != item.servingAmount {
                        Button { item.quantity = package } label: {
                            Text("Listed amount · \(MealDisplay.value(package)) \(item.unit.symbol)")
                        }
                        .accessibilityIdentifier("meal-item-package")
                    }
                    Toggle("Amount unknown", isOn: Binding(
                        get: { item.quantity == nil },
                        set: { unknown in item.quantity = unknown ? nil : item.servingAmount ?? item.packageAmount ?? item.basisAmount }
                    ))
                    .accessibilityIdentifier("meal-item-unknown")
                    }
                    if item.isEstimated {
                        Text("Confirm the food and amount before saving.").font(.caption).foregroundStyle(.secondary)
                    }
                    }
                }
                Section("Nutrition values") {
                    if item.sourceID == nil && item.hasAbsoluteNutrients != true {
                        if item.requiresBasisConfirmation != nil {
                            Toggle("Confirm reference amount", isOn: Binding(get: { item.requiresBasisConfirmation == false }, set: { item.requiresBasisConfirmation = !$0 }))
                            .accessibilityIdentifier("meal-item-confirm-basis")
                        }
                        TextField("Reference amount", value: $item.basisAmount, format: .number)
                            .keyboardType(.decimalPad)
                        .focused($textFocused, equals: "basis")
                            .accessibilityIdentifier("meal-item-basis")
                        nutrientField("Energy (kcal)", value: $item.basisNutrients.energyKcal, id: "energy")
                        nutrientField("Carbohydrates (g)", value: $item.basisNutrients.carbohydratesG, id: "carbs")
                        nutrientField("Protein (g)", value: $item.basisNutrients.proteinG, id: "protein")
                        nutrientField("Fat (g)", value: $item.basisNutrients.fatG, id: "fat")
                        nutrientField("Sugar (g)", value: $item.basisNutrients.sugarG, id: "sugar")
                        nutrientField("Fiber (g)", value: $item.basisNutrients.fiberG, id: "fiber")
                        nutrientField("Sodium (mg)", value: $item.basisNutrients.sodiumMG, id: "sodium")
                        nutrientField("Saturated fat (g)", value: $item.basisNutrients.saturatedFatG, id: "saturated")
                    } else {
                        if item.hasAbsoluteNutrients == true { Text("Recorded nutrition").foregroundStyle(.secondary) }
                        else { Text("Per \(MealDisplay.value(item.basisAmount)) \(item.unit.symbol)").foregroundStyle(.secondary) }
                        LabeledContent("Energy", value: MealDisplay.energy(item.basisNutrients.energyKcal))
                        LabeledContent("Carbohydrates", value: MealDisplay.value(item.basisNutrients.carbohydratesG))
                        LabeledContent("Protein", value: MealDisplay.value(item.basisNutrients.proteinG))
                        LabeledContent("Fat", value: MealDisplay.value(item.basisNutrients.fatG))
                    }
                    Text("Leave unknown nutrition values blank.").font(.caption).foregroundStyle(.secondary)
                }
                if saved {
                    Section {
                        Button("Remove food", role: .destructive) { onRemove(); dismiss() }
                            .accessibilityIdentifier("meal-item-remove")
                    }
                }
                if error { Text("Could not save favorite. Try again.").foregroundStyle(.secondary) }
            }
            .scrollContentBackground(.hidden)
            .background { SheetWaveBackground() }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Food and amount")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.accessibilityIdentifier("meal-item-cancel") }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { textFocused = nil }.accessibilityIdentifier("meal-item-keyboard-done")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Confirm") {
                        guard var confirmed = portion else { return }
                        confirmed.name = confirmed.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        confirmed.isEstimated = false
                        onSave(confirmed)
                        dismiss()
                    }
                    .disabled(portion?.isValid != true)
                    .accessibilityIdentifier("meal-item-confirm")
                }
            }
            .onAppear {
                isFavorite = (try? store.favorites().contains { $0.favoriteKey == item.favoriteKey }) ?? false
                guard !didLoadPortion else { return }
                didLoadPortion = true
                usesPieces = item.gramsPerPiece != nil
                pieceWeight = item.gramsPerPiece
                pieces = item.pieceCount
            }
            .sheet(isPresented: $showReviewPhoto) {
                if let captureContext, let image = UIImage(data: captureContext.previewData) {
                    NavigationStack {
                        ScrollView([.horizontal, .vertical]) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 900)
                                .accessibilityLabel("Selected photo")
                        }
                        .background { SheetWaveBackground() }
                        .navigationTitle("Selected photo")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { showReviewPhoto = false }
                                    .accessibilityIdentifier("meal-item-review-photo-done")
                            }
                        }
                    }
                }
            }
        }
    }

    private func captureReview(_ context: MealItemCaptureContext) -> some View {
        Section("Photo review") {
            if let image = UIImage(data: context.previewData) {
                Button {
                    showReviewPhoto = true
                } label: {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: 140)
                            .accessibilityHidden(true)
                        Label("View photo", systemImage: "arrow.up.left.and.arrow.down.right")
                    }
                }
                .accessibilityIdentifier("meal-item-review-photo")
            }

            switch context.content {
            case .candidate(let candidate):
                MealPhotoDetails(candidate: candidate)
            case .label(let text):
                DisclosureGroup(isExpanded: $showRecognizedText) {
                    Text(verbatim: text)
                        .font(.caption)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("meal-item-review-label-text")
                } label: {
                    Text("Recognized label text")
                        .accessibilityIdentifier("meal-item-review-label-toggle")
                }
            }
        }
    }

    private func nutrientField(_ title: LocalizedStringKey, value: Binding<Double?>, id: String) -> some View {
        TextField(title, value: value, format: .number)
            .keyboardType(.decimalPad)
                        .focused($textFocused, equals: id)
            .accessibilityIdentifier("meal-item-\(id)")
    }
}
