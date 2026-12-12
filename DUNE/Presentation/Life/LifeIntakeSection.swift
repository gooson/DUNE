import SwiftUI

/// The selected-day intake ledger is separate from the existing water habit.
@MainActor
struct LifeIntakeSection: View {
    @Binding var selectedDate: Date

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var store = IntakePhoneStore.shared
    @State private var page: Page?
    @State private var addFromHistory = false
    @State private var kind: IntakeKind = .water
    @State private var amountInput = ""
    @State private var consumedAt = Date()
    @State private var useNow = true
    @State private var waterGoalInput = ""
    @State private var caffeineLimitInput = ""
    @State private var includedIDs = Set<UUID>()
    @State private var feedback: String?
    @State private var feedbackUndoToken: UUID?
    @State private var errorMessage: String?
    @State private var recordToDelete: IntakeRecord?

    private enum Page: Identifiable {
        case history
        case form(UUID?)
        case goals
        case compare(UUID)

        var id: String { "intake-sheet" }
    }

    private var dayRecords: [IntakeRecord] {
        store.records(on: selectedDate)
    }

    var body: some View {
        if store.isReadUnavailable {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Text("Water and Caffeine")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text("Could not load intake records.")
                    .foregroundStyle(.secondary)
                Button("Retry") { store.retryRead() }
                    .frame(minHeight: 44)
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
        } else {
            intakeCard
        }
    }

    private var intakeCard: some View {
        let records = dayRecords
        let summary = IntakeSummary(records: records)
        let goals = store.goals(on: selectedDate)
        return VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            adaptableRow {
                Text("Water intake")
                    .font(DS.Typography.sectionTitle)
                    .accessibilityAddTraits(.isHeader)
            } trailing: {
                Button(action: openGoals) {
                    Text("Goals & limit")
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("life-intake-goals")
            }
            WaterIntakeHero(
                summary: summary, goal: goals.water,
                isToday: Calendar.current.isDateInToday(selectedDate),
                addWater: logWater
            )
            feedbackView
            if let candidate = store.candidatePairs(on: selectedDate).first {
                Button {
                    openComparison(candidate)
                } label: {
                    Label("Compare nearby records", systemImage: "square.on.square")
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("life-intake-compare")
            }
            adaptableRow {
                Button {
                    openAdd()
                } label: {
                    Text("Manual entry")
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("life-intake-add")
            } trailing: {
                Button {
                    open(.history)
                } label: {
                    Text("View history")
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("life-intake-history")
            }
            .font(.subheadline.weight(.semibold))
            .tint(DS.Color.waterAction)
            Divider()
            caffeineRow(summary: summary, limit: goals.caffeine)
            if let latest = records.first {
                Divider()
                Text("Recent intake")
                    .font(.subheadline.weight(.semibold))
                recordRow(latest) { open(.history) }
            }
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.vertical, DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("life-intake-summary")
        .sheet(item: $page) { currentPage in
            NavigationStack {
                sheetContent(currentPage)
                    .englishNavigationTitle(navigationTitle(currentPage))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            if canReturnToHistory(from: currentPage) {
                                Button("Back") {
                                    errorMessage = nil
                                    page = .history
                                }
                            } else {
                                Button("Close") { page = nil }
                            }
                        }
                    }
            }
            .alert("Delete this intake?", isPresented: Binding(
                get: { recordToDelete != nil },
                set: { if !$0 { recordToDelete = nil } }
            )) {
                Button("Delete intake", role: .destructive) {
                    guard let record = recordToDelete else { return }
                    do {
                        try store.delete(id: record.id)
                        setFeedback(String(localized: "Intake deleted"))
                        errorMessage = nil
                        page = .history
                    } catch {
                        errorMessage = String(localized: "Could not delete intake.")
                    }
                    recordToDelete = nil
                }
                Button("Cancel", role: .cancel) { recordToDelete = nil }
            } message: {
                Text("You can undo this change.")
            }
            .presentationDetents([.large])
        }
    }

    private func adaptableRow<Leading: View, Trailing: View>(
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
        return layout {
            leading().frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
    }

    private func caffeineRow(summary: IntakeSummary, limit: Int?) -> some View {
        adaptableRow {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Label("Caffeine", systemImage: "cup.and.saucer.fill")
                    .font(.headline)
                if let amount = summary.caffeine, let last = summary.lastCaffeineAt {
                    Text(verbatim: "\(amount.formatted()) mg")
                        .font(.title3.bold())
                        .monospacedDigit()
                    Text("Last at \(last.formatted(date: .omitted, time: .shortened))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Text("No caffeine recorded")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if let limit {
                    Text("Personal limit: \(limit.formatted()) mg")
                        .font(.subheadline)
                    if let amount = summary.caffeine, amount > limit {
                        Text("Above your limit")
                            .font(.subheadline.weight(.semibold))
                    }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("life-intake-caffeine")
        } trailing: {
            Button {
                openAdd(kind: .caffeine)
            } label: {
                Text("Log caffeine")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, DS.Spacing.md)
                    .frame(minHeight: 44)
                    .background(DS.Color.desertBronze.opacity(DS.Opacity.border),
                                in: RoundedRectangle(cornerRadius: DS.Radius.md))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("life-intake-caffeine-add")
        }
    }

    @ViewBuilder
    private func sheetContent(_ page: Page) -> some View {
        switch page {
        case .history:
            historyPage
        case .form(let id):
            formPage(id: id)
        case .goals:
            goalsPage
        case .compare(let candidateID):
            comparisonPage(candidateID: candidateID)
        }
    }

    private func canReturnToHistory(from page: Page) -> Bool {
        switch page {
        case .form(let id): id != nil || addFromHistory
        case .compare: true
        default: false
        }
    }

    private func navigationTitle(_ page: Page) -> String {
        switch page {
        case .history: "Intake history"
        case .form(let id): id == nil ? "Add intake" : "Edit intake"
        case .goals: "Goals and limit"
        case .compare: "Compare intake"
        }
    }

    private var historyPage: some View {
        Form {
            Section {
                Text(selectedDate, format: .dateTime.year().month().day())
                    .font(.headline)
                if dayRecords.isEmpty {
                    Text("No intake recorded for this day.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(dayRecords, id: \.id) { record in
                        recordRow(record) { openEdit(record) }
                            .swipeActions {
                                Button("Delete", role: .destructive) { recordToDelete = record }
                                Button("Edit") { openEdit(record) }
                            }
                    }
                }
            } header: {
                Text("Intake")
            } footer: {
                Text("Records excluded from totals remain in history.")
            }

            if !store.candidatePairs(on: selectedDate).isEmpty {
                Section {
                    ForEach(store.candidatePairs(on: selectedDate)) { pair in
                        Button {
                            openComparison(pair)
                        } label: {
                            Label("Compare nearby records", systemImage: "square.on.square")
                        }
                        .accessibilityIdentifier("life-intake-compare-\(pair.id.uuidString)")
                    }
                } header: {
                    Text("Needs a decision")
                }
            }

            Section {
                Button {
                    openAdd()
                } label: {
                    Label("Add intake", systemImage: "plus")
                }
                .accessibilityIdentifier("life-intake-history-add")
            }
            feedbackView
        }
        .scrollContentBackground(.hidden)
        .background { SheetWaveBackground() }
        .accessibilityIdentifier("life-intake-history-list")
    }

    private func recordRow(_ record: IntakeRecord, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.sm) {
                        recordTimeAndType(record)
                        Spacer(minLength: 0)
                        recordQuantity(record)
                    }
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        recordTimeAndType(record)
                        recordQuantity(record)
                    }
                }
                .font(.subheadline.weight(.semibold))
                HStack(spacing: DS.Spacing.xs) {
                    Text(sourceName(record.source))
                    if record.inclusion == .pending {
                        Text("· Pending comparison")
                    } else if record.inclusion == .excluded {
                        Text("· Excluded from total")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("life-intake-record-\(record.id.uuidString)")
    }

    private func recordTimeAndType(_ record: IntakeRecord) -> some View {
        HStack(spacing: DS.Spacing.xs) {
            Text(record.consumedAt, format: .dateTime.hour().minute())
                .monospacedDigit()
            Text(record.kind == .water ? String(localized: "Water") : String(localized: "Caffeine"))
        }
    }

    private func sourceName(_ source: IntakeSource) -> String {
        switch source {
        case .phone: String(localized: "iPhone")
        case .tablet: String(localized: "iPad")
        case .watch: String(localized: "Apple Watch")
        }
    }

    private func recordQuantity(_ record: IntakeRecord) -> some View {
        HStack(spacing: DS.Spacing.xs) {
            Text(record.amount.formatted())
                .monospacedDigit()
            Text(record.kind.unit)
        }
    }

    private func formPage(id: UUID?) -> some View {
        Form {
            Section("Type") {
                Picker("Type", selection: $kind) {
                    Text("Water").tag(IntakeKind.water)
                    Text("Caffeine").tag(IntakeKind.caffeine)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("life-intake-kind")
            }
            Section {
                HStack {
                    TextField("Amount", text: $amountInput)
                        .keyboardType(.numberPad)
                        .accessibilityIdentifier("life-intake-amount")
                    Text(kind.unit)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text(kind == .water ? String(localized: "Water amount") : String(localized: "Caffeine amount"))
            }
            Section("Intake time") {
                Picker("Time", selection: $useNow) {
                    Text("Now").tag(true)
                    Text("Earlier").tag(false)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("life-intake-time-mode")
                if useNow {
                    Text("The time when you save this record.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    DatePicker("Date and time", selection: $consumedAt,
                               in: Self.earliestDate...Date(),
                               displayedComponents: [.date, .hourAndMinute])
                        .accessibilityIdentifier("life-intake-datetime")
                }
            }
            if let errorMessage {
                Section {
                    Text(errorMessage)
                        .foregroundStyle(DS.Color.negative)
                        .accessibilityIdentifier("life-intake-error")
                }
            }
            Section {
                Button {
                    save(id: id)
                } label: {
                    Text(id == nil ? String(localized: "Save intake") : String(localized: "Save changes"))
                }
                .fontWeight(.semibold)
                .accessibilityIdentifier("life-intake-save")
                if let id, let record = dayRecords.first(where: { $0.id == id }) {
                    Button("Delete intake", role: .destructive) {
                        recordToDelete = record
                    }
                    .accessibilityIdentifier("life-intake-delete")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background { SheetWaveBackground() }
    }

    private var goalsPage: some View {
        Form {
            Section {
                HStack {
                    TextField("Water goal", text: $waterGoalInput)
                        .keyboardType(.numberPad)
                        .accessibilityIdentifier("life-intake-water-goal")
                    Text("mL")
                }
            } header: {
                Text("Daily water goal")
            } footer: {
                Text("Leave blank to remove the goal.")
            }
            Section {
                HStack {
                    TextField("Caffeine limit", text: $caffeineLimitInput)
                        .keyboardType(.numberPad)
                        .accessibilityIdentifier("life-intake-caffeine-limit")
                    Text("mg")
                }
            } header: {
                Text("Daily caffeine limit")
            } footer: {
                Text("This is your own limit. You can still record intake above it.")
            }
            Section {
                Text("Changes apply from today.")
                    .foregroundStyle(.secondary)
                if let errorMessage {
                    Text(errorMessage)
                        .foregroundStyle(DS.Color.negative)
                        .accessibilityIdentifier("life-intake-error")
                }
                Button("Save settings") { saveGoals() }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("life-intake-save")
            }
        }
        .scrollContentBackground(.hidden)
        .background { SheetWaveBackground() }
    }

    @ViewBuilder
    private func comparisonPage(candidateID: UUID) -> some View {
        if let pair = store.candidatePairs(on: selectedDate).first(where: { $0.id == candidateID }) {
            Form {
                Section {
                    Text("Compare time, amount, and source. Select each record to include in totals.")
                        .foregroundStyle(.secondary)
                }
                Section("Include in totals") {
                    comparisonRow(pair.original)
                    comparisonRow(pair.candidate)
                }
                Section {
                    Text("Both records remain in history.")
                        .foregroundStyle(.secondary)
                    if let errorMessage {
                        Text(errorMessage)
                            .foregroundStyle(DS.Color.negative)
                    }
                    Button("Apply to totals") {
                        do {
                            try store.resolve(pair, include: includedIDs)
                            setFeedback(String(localized: "Totals updated"))
                            errorMessage = nil
                            page = .history
                        } catch {
                            errorMessage = String(localized: "Could not update totals.")
                        }
                    }
                    .accessibilityIdentifier("life-intake-compare-save")
                }
            }
            .scrollContentBackground(.hidden)
            .background { SheetWaveBackground() }
        } else {
            ContentUnavailableView("Comparison unavailable", systemImage: "square.on.square")
        }
    }

    private func comparisonRow(_ record: IntakeRecord) -> some View {
        Toggle(isOn: Binding(
            get: { includedIDs.contains(record.id) },
            set: { included in
                if included { includedIDs.insert(record.id) }
                else { includedIDs.remove(record.id) }
            }
        )) {
            VStack(alignment: .leading) {
                HStack(spacing: 3) {
                    Text(record.kind == .water ? String(localized: "Water") : String(localized: "Caffeine"))
                    Text(record.amount.formatted())
                    Text(record.kind.unit)
                }
                Text(record.consumedAt, format: .dateTime.month().day().hour().minute())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(sourceName(record.source))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("life-intake-include-\(record.id.uuidString)")
    }

    @ViewBuilder
    private var feedbackView: some View {
        if let feedback {
            HStack(spacing: DS.Spacing.sm) {
                Text(feedback)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if let feedbackUndoToken, feedbackUndoToken == store.undoToken {
                    Button {
                        do {
                            try store.undoLastChange(token: feedbackUndoToken)
                            setFeedback(String(localized: "Change undone"))
                            errorMessage = nil
                        } catch {
                            errorMessage = String(localized: "Could not undo change.")
                        }
                    } label: {
                        Text("Undo")
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("life-intake-undo")
                }
            }
        }
        if let errorMessage, page == nil {
            Text(errorMessage)
                .font(.caption)
                .foregroundStyle(DS.Color.negative)
                .accessibilityIdentifier("life-intake-error")
        }
    }

    private func setFeedback(_ message: String) {
        feedback = message
        feedbackUndoToken = store.undoToken
    }

    private static var earliestDate: Date {
        Calendar.current.date(from: DateComponents(year: 1900, month: 1, day: 1)) ?? .distantPast
    }

    private func open(_ page: Page) {
        errorMessage = nil
        self.page = page
    }

    private func logWater(_ amount: Int) {
        let now = Date()
        guard Calendar.current.isDate(selectedDate, inSameDayAs: now) else {
            openAdd(amount: amount)
            return
        }
        do {
            let record = try store.save(kind: .water, amount: amount, consumedAt: now)
            setFeedback(record.inclusion == .pending
                        ? String(localized: "Saved for comparison")
                        : String(localized: "Logged \(amount) mL of water"))
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Could not save intake.")
        }
    }

    private func openAdd(kind requestedKind: IntakeKind = .water, amount: Int? = nil) {
        if case .history? = page {
            addFromHistory = true
        } else {
            addFromHistory = false
        }
        kind = requestedKind
        amountInput = amount.map { String($0) } ?? ""
        useNow = Calendar.current.isDateInToday(selectedDate)
        consumedAt = min(Date(), Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: selectedDate) ?? selectedDate)
        open(.form(nil))
    }

    private func openEdit(_ record: IntakeRecord) {
        kind = record.kind
        amountInput = String(record.amount)
        consumedAt = record.consumedAt
        useNow = false
        page = .form(record.id)
        errorMessage = nil
    }

    private func openComparison(_ pair: IntakeCandidatePair) {
        includedIDs = [pair.original.id]
        open(.compare(pair.id))
    }

    private func openGoals() {
        let goals = store.goals(on: Date())
        waterGoalInput = goals.water.map(String.init) ?? ""
        caffeineLimitInput = goals.caffeine.map(String.init) ?? ""
        open(.goals)
    }

    private func save(id: UUID?) {
        guard let amount = Int(amountInput), IntakeRecord.amountRange.contains(amount) else {
            errorMessage = String(localized: "Enter an amount from 1 to 9,999.")
            return
        }
        let date = useNow ? Date() : consumedAt
        guard date <= Date(), date >= Self.earliestDate else {
            errorMessage = String(localized: "Choose a time that is not in the future.")
            return
        }
        do {
            _ = try store.save(id: id, kind: kind, amount: amount, consumedAt: date)
            selectedDate = Calendar.current.startOfDay(for: date)
            setFeedback(id == nil ? String(localized: "Intake saved") : String(localized: "Intake updated"))
            errorMessage = nil
            page = id != nil || addFromHistory ? .history : nil
        } catch {
            errorMessage = String(localized: "Could not save intake.")
        }
    }

    private func saveGoals() {
        func parsed(_ input: String) -> Int? {
            input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : Int(input)
        }
        let water = parsed(waterGoalInput)
        let caffeine = parsed(caffeineLimitInput)
        guard (waterGoalInput.isEmpty || water != nil),
              (caffeineLimitInput.isEmpty || caffeine != nil),
              water.map({ 1...9999 ~= $0 }) ?? true,
              caffeine.map({ 1...9999 ~= $0 }) ?? true else {
            errorMessage = String(localized: "Enter a value from 1 to 9,999 or leave it blank.")
            return
        }
        do {
            try store.setGoals(IntakeGoals(water: water, caffeine: caffeine))
            setFeedback(String(localized: "Settings saved"))
            errorMessage = nil
            page = nil
        } catch {
            errorMessage = String(localized: "Could not save settings.")
        }
    }
}
