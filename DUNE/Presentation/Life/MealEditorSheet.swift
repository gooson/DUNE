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
                                    if let reference = item.nutritionReferenceName {
                                        Label(reference, systemImage: "link")
                                            .font(.caption).foregroundStyle(.secondary)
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
                let recognized = MealItem.fromPhoto(candidate)
                let item = review.choices[candidate.id].map {
                    recognized.linkingNutrition(from: $0, usePhotoEstimate: true)
                } ?? recognized
                captureContexts[item.id] = MealItemCaptureContext(
                    previewData: review.previewData, content: .candidate(candidate)
                )
                if review.opensSingleEditor { editItem(item) }
                else { upsert(item) }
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
    @State private var searchingNutrition = false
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
                if let captureContext, !item.isRecognizedFood { captureReview(captureContext) }
                Section(item.isRecognizedFood ? "Food name" : "Food") {
                    HStack {
                        TextField("Food name", text: Binding(
                            get: { item.displayName },
                            set: { item.name = String($0.prefix(160)) }
                        ), axis: item.isRecognizedFood ? .vertical : .horizontal)
                            .font(item.isRecognizedFood ? .title3.weight(.semibold) : .body)
                            .focused($textFocused, equals: "name")
                            .disabled(item.hasAbsoluteNutrients == true)
                            .accessibilityIdentifier("meal-item-name")
                        if item.isRecognizedFood, textFocused == "name", !item.name.isEmpty {
                            Button {
                                item.name = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Clear food name")
                            .accessibilityIdentifier("meal-item-name-clear")
                        }
                    }
                    if !item.isRecognizedFood {
                        if item.hasAbsoluteNutrients != true {
                            Button("Choose food from catalog", systemImage: "magnifyingglass") {
                                guard let portion else { return }
                                dismiss()
                                onChooseFood(portion)
                            }
                            .disabled(portion == nil)
                            .accessibilityIdentifier("meal-item-catalog")
                            favoriteButton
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
                }
                if item.isRecognizedFood {
                    MealNutritionReferenceSection(item: portion ?? item, store: store, candidate: photoCandidate,
                                                  onSearch: { searchingNutrition = true }, onChange: updateReference)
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
                            if let candidate = photoCandidate, candidate.recordedName == item.name {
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
                    .disabled(item.sourceID != nil || item.nutritionReferenceName != nil)
                    .accessibilityIdentifier("meal-item-unit")
                    if item.nutritionReferenceName != nil, let base = item.servingAmount ?? item.packageAmount {
                        Text("Listed amount · \(MealDisplay.value(base)) \(item.unit.symbol)")
                            .font(.caption).foregroundStyle(.secondary)
                        HStack(spacing: DS.Spacing.sm) {
                            portionButton("Quarter", amount: base / 4, id: "quarter")
                            portionButton("Half amount", amount: base / 2, id: "half")
                            portionButton("Full amount", amount: base, id: "full")
                        }
                    } else {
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
                    }
                    Toggle("Amount unknown", isOn: Binding(
                        get: { item.quantity == nil },
                        set: { unknown in item.quantity = unknown ? nil : item.servingAmount ?? item.packageAmount ?? item.basisAmount }
                    ))
                    .accessibilityIdentifier("meal-item-unknown")
                    }
                    if item.isRecognizedFood {
                        nutritionPreview
                    } else if item.isEstimated {
                        Text("Confirm the food and amount before saving.").font(.caption).foregroundStyle(.secondary)
                    }
                    }
                }
                if item.isRecognizedFood, let captureContext { captureReview(captureContext) }
                if item.isRecognizedFood {
                    Section {
                        favoriteButton
                        if let release = item.sourceRelease { Text(verbatim: release).font(.caption).foregroundStyle(.secondary) }
                    }
                }
                Section("Nutrition values") {
                    if item.sourceID == nil && item.nutritionReferenceName == nil && item.hasAbsoluteNutrients != true {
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
            .navigationTitle(nameOnly ? "Food" : "Food and amount")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.accessibilityIdentifier("meal-item-cancel") }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { textFocused = nil }.accessibilityIdentifier("meal-item-keyboard-done")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(nameOnly ? "Record name only" : "Confirm") {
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
            .onChange(of: item.favoriteKey, initial: true) {
                isFavorite = (try? store.favorites().contains { $0.favoriteKey == item.favoriteKey }) ?? false
            }
            .onAppear {
                guard !didLoadPortion else { return }
                didLoadPortion = true
                usesPieces = item.gramsPerPiece != nil
                pieceWeight = item.gramsPerPiece
                pieces = item.pieceCount
            }
            .sheet(isPresented: $searchingNutrition) {
                MealFoodSearchSheet(store: store, nutritionOnly: true) { food in
                    updateReference((portion ?? item).linkingNutrition(from: food))
                }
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

    private var nameOnly: Bool {
        item.isRecognizedFood && item.nutritionReferenceName == nil && item.quantity == nil &&
            !item.basisNutrients.hasKnownValue && !usesPieces
    }

    private var favoriteButton: some View {
        Button(isFavorite ? "Remove favorite" : "Add favorite", systemImage: isFavorite ? "star.fill" : "star") {
            guard let portion else { return }
            var favorite = portion
            favorite.name = favorite.name.trimmingCharacters(in: .whitespacesAndNewlines)
            do { try store.toggleFavorite(favorite); isFavorite.toggle() } catch { self.error = true }
        }
        .disabled(portion?.isValid != true)
        .accessibilityIdentifier("meal-item-favorite")
    }

    private var photoCandidate: MealPhotoCandidate? {
        guard case .candidate(let candidate) = captureContext?.content else { return nil }
        return candidate
    }

    private func updateReference(_ updated: MealItem) {
        textFocused = nil
        item = updated
        usesPieces = updated.gramsPerPiece != nil
        pieceWeight = updated.gramsPerPiece
        pieces = updated.pieceCount
    }

    private func portionButton(_ title: LocalizedStringKey, amount: Double, id: String) -> some View {
        Button {
            textFocused = nil
            item.quantity = amount
        } label: {
            VStack(spacing: DS.Spacing.xs) {
                Text(title).font(.subheadline.weight(.medium))
                Text(verbatim: "\(MealDisplay.value(amount)) \(item.unit.symbol)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(.tint.opacity(item.quantity == amount ? 0.18 : 0.06),
                        in: RoundedRectangle(cornerRadius: DS.Radius.sm))
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityAddTraits(item.quantity == amount ? .isSelected : [])
        .accessibilityIdentifier("meal-item-portion-\(id)")
    }

    @ViewBuilder
    private var nutritionPreview: some View {
        if let portion, portion.consumedNutrients.hasKnownValue {
            let nutrients = portion.consumedNutrients
            LabeledContent("Estimated energy", value: MealDisplay.energy(nutrients.energyKcal))
                .accessibilityIdentifier("meal-item-estimated-energy")
            HStack {
                macro("Carbohydrates", nutrients.carbohydratesG)
                macro("Protein", nutrients.proteinG)
                macro("Fat", nutrients.fatG)
            }
        } else if item.nutritionReferenceName != nil {
            Text("Enter the amount you ate to calculate nutrition.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func macro(_ title: LocalizedStringKey, _ value: Double?) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(verbatim: value.map { MealDisplay.value($0) + " g" } ?? "—")
                .font(.subheadline).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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

/// A selection changes the nutrient snapshot in the draft. Only the editor's
/// confirmation writes it back to the meal.
private struct MealNutritionReferenceSection: View {
    let item: MealItem
    let store: MealStore
    let candidate: MealPhotoCandidate?
    let onSearch: () -> Void
    let onChange: (MealItem) -> Void
    @State private var changing = false
    @State private var options: [MealItem] = []
    @State private var loadedName: String?

    private var showOptions: Bool { changing || item.nutritionReferenceName == nil }

    var body: some View {
        Section {
            if let reference = item.nutritionReferenceName {
                HStack {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint)
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        Text(verbatim: reference).font(.headline)
                            .accessibilityIdentifier("meal-item-reference")
                        Text(verbatim: item.source).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(changing ? "Cancel" : "Change") { changing.toggle() }
                        .buttonStyle(.borderless)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("meal-item-change-reference")
                }
            }
            if showOptions {
                Text("Link nutrition only. The food name stays the same.")
                    .font(.subheadline).foregroundStyle(.secondary)
                if loadedName != item.name {
                    ProgressView()
                } else if options.isEmpty {
                    Text("No suggestions for this name.")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("meal-item-no-suggestions")
                } else {
                    ForEach(Array(options.enumerated()), id: \.element.id) { index, food in
                        option(food, index: index)
                    }
                }
            }
            Button("Find another food", systemImage: "magnifyingglass") {
                changing = false
                onSearch()
            }
                .accessibilityIdentifier("meal-item-catalog")
            if item.nutritionReferenceName != nil {
                Button("Unlink nutrition", systemImage: "xmark.circle") {
                    changing = false
                    onChange(item.unlinkingNutrition())
                }
                .accessibilityIdentifier("meal-item-unlink")
            }
        } header: {
            Text(showOptions ? "Nutrition suggestions" : "Linked nutrition")
        }
        .task(id: showOptions ? item.name : nil) {
            guard showOptions else { return }
            await loadOptions(for: item.name)
        }
    }

    private func option(_ food: MealItem, index: Int) -> some View {
        Button {
            changing = false
            onChange(item.linkingNutrition(from: food))
        } label: {
            HStack(spacing: DS.Spacing.md) {
                Image(systemName: item.nutritionReferenceName == food.displayName && item.sourceID == food.sourceID
                      ? "checkmark.circle.fill" : "circle").foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text(verbatim: food.displayName).font(.headline)
                    Text(verbatim: food.source).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: DS.Spacing.xs) {
                    Text(verbatim: MealDisplay.energy(food.basisNutrients.energyKcal))
                    Text("Per \(MealDisplay.value(food.basisAmount)) \(food.unit.symbol)")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("meal-item-suggestion-\(index)")
    }

    private func loadOptions(for name: String) async {
        guard loadedName != name else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 160 else {
            options = []
            loadedName = name
            return
        }
        let input: MealPhotoCandidate
        if let candidate, candidate.recordedName == name {
            input = candidate
        } else {
            input = MealPhotoCandidate(name: trimmed, evidence: "", estimatedAmount: nil,
                                       isReceiptItem: candidate?.isReceiptItem ?? true)
        }
        do {
            try await Task.sleep(for: .milliseconds(200))
            let history = ((try? store.photoHistory()) ?? []) + ((try? store.favorites()) ?? [])
            let result = try await MealPhotoSuggestions.load([input], history: history)
            try Task.checkCancellation()
            options = result[input.id] ?? []
            loadedName = name
        } catch is CancellationError {
            return
        } catch {
            options = []
            loadedName = name
        }
    }
}
