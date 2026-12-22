import SwiftUI

enum LifeDurationRecentInput {
    static let key = "life.journal.recentDurationAdditions"

    static func amount(for id: UUID, in data: Data) -> Double? {
        let values = (try? JSONDecoder().decode([String: Double].self, from: data)) ?? [:]
        guard let amount = values[id.uuidString], amount.isFinite, amount > 0, amount <= 1_440 else { return nil }
        return amount
    }

    static func storing(_ amount: Double, for id: UUID, in data: Data) -> Data {
        guard amount.isFinite, amount > 0, amount <= 1_440 else { return data }
        var values = (try? JSONDecoder().decode([String: Double].self, from: data)) ?? [:]
        values[id.uuidString] = amount
        return (try? JSONEncoder().encode(values)) ?? data
    }
}

@MainActor
struct LifeQuickRecordReceipt {
    let habitID: UUID
    let originDay: Date
    let day: Date
    let cleared: Bool
    let value: Double
    let explicitNotDone: Bool

    init(habit: HabitDefinition, originDay: Date, day: Date, value: Double, explicitNotDone: Bool) {
        habitID = habit.id
        self.originDay = originDay
        self.day = day
        self.value = value
        self.explicitNotDone = explicitNotDone
        cleared = value == 0 && !explicitNotDone
    }

    func matches(_ habit: HabitDefinition, including logs: [HabitLog]) -> Bool {
        let current = LifeQuickRecordSheet.manualLogs(for: habit, including: logs, on: day)
        return current.reduce(0) { $0 + $1.value } == value
            && current.contains(where: HabitLogResolution.isExplicitlyNotDone) == explicitNotDone
    }

    func label(for habit: HabitDefinition, isToday: Bool = false, open: @escaping () -> Void) -> some View {
        StandardCard {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Spacing.md) {
                    receiptText(for: habit, isToday: isToday)
                    openButton(isToday: isToday, open: open)
                }
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    receiptText(for: habit, isToday: isToday)
                    openButton(isToday: isToday, open: open)
                }
            }
        }
    }

    private func receiptText(for habit: HabitDefinition, isToday: Bool) -> some View {
        let valueLabel = LifeQuickRecordSheet.valueLabel(for: habit, value: value, explicitNotDone: explicitNotDone)
        return VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text(verbatim: "\(day.formatted(.dateTime.month().day())) · \(habit.name) \(valueLabel)")
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(isToday ? "dashboard-quick-record-receipt" : "life-quick-record-receipt")
            Text(cleared ? "Removed from Life Quick Journal." : "Saved to Life Quick Journal.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func openButton(isToday: Bool, open: @escaping () -> Void) -> some View {
        Button("Open record", action: open)
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: 44)
            .accessibilityIdentifier(isToday ? "dashboard-quick-record-open" : "life-quick-record-open")
    }
}

/// A single habit's manual daily record. The save closure owns persistence and validation.
struct LifeQuickRecordSheet: View {
    let habit: HabitDefinition
    let additionalLogs: [HabitLog]
    let onSave: (Date, Double, Bool) -> Bool

    @Environment(\.dismiss) private var dismiss
    @AppStorage(LifeDurationRecentInput.key) private var recentDurationAdditions = Data()
    @State private var selectedDate: Date
    @State private var result: Result
    @State private var entryMode: EntryMode = .add
    @State private var amountInput = ""
    @FocusState private var isAmountFocused: Bool
    @AccessibilityFocusState private var errorFocused: Bool
    @State private var validationError: String?
    @State private var saveFailed = false
    @State private var recordChanged = false
    @State private var baseline: Set<LogVersion>
    @State private var isSaving = false

    init(
        habit: HabitDefinition,
        additionalLogs: [HabitLog] = [],
        initialDate: Date = Date(),
        initialAddition: Double? = nil,
        onSave: @escaping (Date, Double, Bool) -> Bool
    ) {
        self.habit = habit
        self.additionalLogs = additionalLogs
        self.onSave = onSave
        let calendar = Calendar.current
        let selectedDay = min(
            max(calendar.startOfDay(for: initialDate), calendar.startOfDay(for: habit.createdAt)),
            calendar.startOfDay(for: Date())
        )
        _selectedDate = State(initialValue: selectedDay)
        let logs = Self.manualLogs(for: habit, including: additionalLogs, on: selectedDay)
        let validAddition: Double? = initialAddition.flatMap { amount in
            habit.habitType == .duration && amount.isFinite && amount > 0 && amount <= 1_440 ? amount : nil
        }
        _result = State(initialValue: validAddition == nil ? Self.recordResult(for: logs) : .done)
        _amountInput = State(initialValue: validAddition?.formatted(.number.grouping(.never).precision(.significantDigits(1...17))) ?? "")
        _baseline = State(initialValue: Set(logs.map(LogVersion.init)))
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                Form {
                    Section {
                        hero
                            .listRowInsets(EdgeInsets(top: DS.Spacing.sm, leading: DS.Spacing.lg, bottom: DS.Spacing.sm, trailing: DS.Spacing.lg))
                            .listRowBackground(Color.clear)
                    }

                    if earliestDate <= latestDate {
                        Section("Record Date") {
                            DatePicker("Date", selection: $selectedDate, in: earliestDate...latestDate, displayedComponents: .date)
                                .accessibilityIdentifier("life-quick-record-date")
                        }
                        Section("Record") {
                            Picker("Result", selection: $result) {
                                Text(habit.habitType == .check ? "Done" : "Record amount").tag(Result.done)
                                if habit.habitType == .check {
                                    Text("Did not do").tag(Result.notDone)
                                }
                                Text("Not recorded").tag(Result.unrecorded)
                            }
                            .pickerStyle(.segmented)
                            .accessibilityIdentifier("life-quick-record-result")

                            if habit.habitType != .check, result == .done {
                                amountSection
                            }
                            if result == .unrecorded, !baseline.isEmpty,
                               Self.recordResult(for: existingLogs) != .unrecorded {
                                Text("Saving clears the record for this day.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } else {
                        Section {
                            Text("This habit has no dates available yet.")
                                .foregroundStyle(.secondary)
                        }
                    }

                    if let validationError {
                        Section {
                            Text(validationError)
                                .font(.caption)
                                .foregroundStyle(DS.Color.negative)
                                .accessibilityIdentifier("life-quick-record-error")
                                .accessibilityFocused($errorFocused)
                                .id(RecordField.error)
                            if recordChanged {
                                Button("Reload record") { loadDate() }
                            }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
                .background { SheetWaveBackground() }
                .onChange(of: isAmountFocused) { _, focused in
                    if focused {
                        withAnimation(DS.Animation.standard) {
                            scroll.scrollTo(RecordField.amount, anchor: .center)
                        }
                    }
                }
                .onChange(of: validationError) { _, error in
                    guard error != nil else { return }
                    withAnimation(DS.Animation.standard) {
                        scroll.scrollTo(RecordField.error, anchor: .bottom)
                    }
                    errorFocused = true
                }
            }
            .englishNavigationTitle("Quick Record")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("life-quick-record-cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saveFailed ? "Try Again" : "Save") { save() }
                        .fontWeight(.semibold)
                        .disabled(isSaving || recordChanged || isUnchanged || earliestDate > latestDate || !LifeJournalPins.isEligible(habit))
                        .accessibilityIdentifier("life-quick-record-save")
                }
            }
        }
        .presentationDetents(habit.habitType == .check ? [.medium, .large] : [.large])
        .onChange(of: selectedDate) { _, _ in loadDate() }
        .onChange(of: entryMode) { _, _ in
            amountInput = entryMode == .total ? editableAmount(existingTotal) : ""
            clearSaveError()
        }
        .onChange(of: amountInput) { _, _ in clearSaveError() }
        .onChange(of: result) { _, _ in clearSaveError() }
    }

    private var hero: some View {
        HeroCard(tintColor: habit.iconCategory.themeColor) {
            HStack(alignment: .top, spacing: DS.Spacing.md) {
                Image(systemName: habit.iconCategory.iconName)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(habit.iconCategory.themeColor)
                    .frame(minWidth: 48, minHeight: 48)
                    .background(habit.iconCategory.themeColor.opacity(0.14), in: RoundedRectangle(cornerRadius: DS.Radius.md))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text(habit.name)
                        .font(.title3.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(selectedDate, format: .dateTime.year().month().day())
                        .font(.subheadline)
                        .foregroundStyle(DS.Color.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityIdentifier("life-quick-record-hero")
    }

    @ViewBuilder
    private var amountSection: some View {
        LabeledContent("Current total") {
            Text(formattedAmount(existingTotal))
                .accessibilityIdentifier("life-quick-record-current-total")
        }
        Picker("Amount entry", selection: $entryMode) {
            Text("Add amount").tag(EntryMode.add)
            Text("Set daily total").tag(EntryMode.total)
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("life-quick-record-entry-mode")

        HStack {
            TextField(entryMode == .add ? "Amount to add" : "Daily total", text: $amountInput)
                .keyboardType(.decimalPad)
                .focused($isAmountFocused)
                .accessibilityIdentifier("life-quick-record-amount")
            if habit.habitType == .duration {
                Text("min").foregroundStyle(.secondary)
            } else if let unit = habit.goalUnit, !unit.isEmpty {
                Text(unit).foregroundStyle(.secondary)
            }
        }
        .id(RecordField.amount)
        if let amount = parsedAmount(), amount > 0 {
            let total = entryMode == .add ? existingTotal + amount : amount
            if total.isFinite, total <= maximumAmount {
                Text("Daily total after saving: \(Self.valueLabel(for: habit, value: total, explicitNotDone: false))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } else if entryMode == .add {
            Text("The amount is added to this day's total.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var earliestDate: Date {
        let calendar = Calendar.current
        let created = calendar.startOfDay(for: habit.createdAt)
        guard habit.frequency.intervalDays != nil else { return created }
        return max(created, calendar.startOfDay(for: habit.recurringStartConfiguredAt ?? habit.createdAt))
    }

    private var latestDate: Date { Calendar.current.startOfDay(for: Date()) }

    private var existingLogs: [HabitLog] {
        Self.manualLogs(for: habit, including: additionalLogs, on: selectedDate)
    }

    static func manualLogs(for habit: HabitDefinition, including additionalLogs: [HabitLog], on date: Date) -> [HabitLog] {
        let calendar = Calendar.current
        let dayLogs = ((habit.logs ?? []) + additionalLogs.filter { $0.habitDefinition?.id == habit.id }).filter {
            !$0.isAutoCompleted && calendar.isDate($0.date, inSameDayAs: date)
        }
        let unique = Dictionary(dayLogs.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        return HabitLogResolution.resolve(Array(unique.values), habitID: habit.id)
    }

    private var existingTotal: Double {
        existingLogs.reduce(0) { $0 + $1.value }
    }

    private func loadDate() {
        validationError = nil
        recordChanged = false
        saveFailed = false
        entryMode = .add
        amountInput = ""
        result = Self.recordResult(for: existingLogs)
        baseline = Set(existingLogs.map(LogVersion.init))
    }

    private func clearSaveError() {
        guard !recordChanged else { return }
        saveFailed = false
        validationError = nil
    }

    static func valueLabel(for habit: HabitDefinition, value: Double, explicitNotDone: Bool) -> String {
        if explicitNotDone { return String(localized: "Did not do") }
        if value <= 0 { return String(localized: "Not recorded") }
        if habit.habitType == .check { return String(localized: "Done") }
        let amount = value.formatted(.number.precision(.fractionLength(0...2)))
        let unit = habit.habitType == .duration ? String(localized: "min") : habit.goalUnit
        return [amount, unit].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
    }

    private static func recordResult(for logs: [HabitLog]) -> Result {
        if logs.contains(where: HabitLogResolution.isExplicitlyNotDone) { return .notDone }
        return logs.contains(where: { $0.value > 0 }) ? .done : .unrecorded
    }

    private func formattedAmount(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)))
    }

    private func editableAmount(_ value: Double) -> String {
        guard value.isFinite, value > 0 else { return "" }
        return value.formatted(.number.grouping(.never).precision(.significantDigits(1...17)))
    }

    private func parsedAmount() -> Double? {
        let text = amountInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let decimalSeparator = Locale.current.decimalSeparator ?? "."
        let parts = text.components(separatedBy: decimalSeparator)
        let digits = text.replacingOccurrences(of: decimalSeparator, with: "")
        guard !digits.isEmpty, parts.count <= 2,
              digits.unicodeScalars.allSatisfy(CharacterSet.decimalDigits.contains),
              let decimal = Decimal(string: text, locale: .current) else { return nil }
        let value = NSDecimalNumber(decimal: decimal).doubleValue
        return value.isFinite ? value : nil
    }

    private var maximumAmount: Double {
        habit.habitType == .duration ? 1440 : LifeViewModel.maximumCountValue(for: habit.goalUnit)
    }

    private var isUnchanged: Bool {
        guard result == Self.recordResult(for: existingLogs) else { return false }
        if habit.habitType == .check || result == .unrecorded { return true }
        return entryMode == .add ? amountInput.isEmpty : parsedAmount() == existingTotal
    }

    private func save() {
        guard !isSaving, !recordChanged, !isUnchanged, earliestDate <= selectedDate, selectedDate <= latestDate,
              LifeJournalPins.isEligible(habit) else { return }
        validationError = nil
        guard baseline == Set(existingLogs.map(LogVersion.init)) else {
            recordChanged = true
            validationError = String(localized: "This record changed.")
            return
        }

        let value: Double
        switch result {
        case .unrecorded, .notDone:
            value = 0
        case .done where habit.habitType == .check:
            value = 1
        case .done:
            guard let amount = parsedAmount(), amount > 0 else {
                validationError = String(localized: "Enter an amount greater than 0")
                return
            }
            value = entryMode == .add ? existingTotal + amount : amount
            let maximum = maximumAmount
            guard value.isFinite, value <= maximum else {
                validationError = habit.habitType == .duration
                    ? String(localized: "Duration must be between 1 and 1440 minutes")
                    : String(localized: "Count must be between 1 and \(Int(maximum))")
                return
            }
        }

        isSaving = true
        if onSave(selectedDate, value, result == .notDone) {
            if habit.habitType == .duration, result == .done, entryMode == .add, let amount = parsedAmount() {
                recentDurationAdditions = LifeDurationRecentInput.storing(amount, for: habit.id, in: recentDurationAdditions)
            }
            dismiss()
        } else {
            isSaving = false
            isAmountFocused = false
            saveFailed = true
            validationError = String(localized: "Could not save the habit record.")
        }
    }

    private struct LogVersion: Hashable {
        let id: UUID
        let value: Double
        let memo: String?
        let completedAt: Date?

        init(_ log: HabitLog) {
            id = log.id
            value = log.value
            memo = log.memo
            completedAt = log.completedAt
        }
    }

    private enum RecordField: Hashable { case amount, error }

    private enum Result: Hashable {
        case done
        case notDone
        case unrecorded
    }

    private enum EntryMode: Hashable {
        case add
        case total
    }
}
