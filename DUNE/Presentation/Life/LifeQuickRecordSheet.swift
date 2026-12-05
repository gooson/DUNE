import SwiftUI

/// A single habit's manual daily record. The save closure owns persistence and validation.
struct LifeQuickRecordSheet: View {
    let habit: HabitDefinition
    let additionalLogs: [HabitLog]
    let onSave: (Date, Double, Bool) -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var selectedDate: Date
    @State private var result: Result
    @State private var entryMode: EntryMode = .add
    @State private var amountInput = ""
    @FocusState private var isAmountFocused: Bool
    @State private var validationError: String?
    @State private var isSaving = false

    init(
        habit: HabitDefinition,
        additionalLogs: [HabitLog] = [],
        initialDate: Date = Date(),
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
        _result = State(initialValue: Self.recordResult(
            for: Self.manualLogs(for: habit, including: additionalLogs, on: selectedDay)
        ))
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
            }
            .englishNavigationTitle("Quick Record")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("life-quick-record-cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .fontWeight(.semibold)
                        .disabled(isSaving || earliestDate > latestDate || habit.isArchived || habit.isAutoLinked || habit.frequency.intervalDays != nil)
                        .accessibilityIdentifier("life-quick-record-save")
                }
            }
        }
        .presentationDetents(habit.habitType == .check ? [.medium, .large] : [.large])
        .onChange(of: selectedDate) { _, _ in loadDate() }
        .onChange(of: entryMode) { _, _ in
            amountInput = entryMode == .total ? editableAmount(existingTotal) : ""
            validationError = nil
        }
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
        if entryMode == .add {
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

    private static func manualLogs(for habit: HabitDefinition, including additionalLogs: [HabitLog], on date: Date) -> [HabitLog] {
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
        entryMode = .add
        amountInput = ""
        result = Self.recordResult(for: existingLogs)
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

    private func save() {
        guard !isSaving, earliestDate <= selectedDate, selectedDate <= latestDate,
              !habit.isArchived, !habit.isAutoLinked, habit.frequency.intervalDays == nil else { return }
        validationError = nil

        let value: Double
        switch result {
        case .unrecorded, .notDone:
            value = 0
        case .done where habit.habitType == .check:
            value = 1
        case .done:
            if entryMode == .add && amountInput.isEmpty && existingTotal > 0 {
                dismiss()
                return
            }
            guard let amount = parsedAmount(), amount > 0 else {
                validationError = String(localized: "Enter an amount greater than 0")
                return
            }
            value = entryMode == .add ? existingTotal + amount : amount
            let maximum = habit.habitType == .duration
                ? 1440.0 : LifeViewModel.maximumCountValue(for: habit.goalUnit)
            guard value.isFinite, value <= maximum else {
                validationError = habit.habitType == .duration
                    ? String(localized: "Duration must be between 1 and 1440 minutes")
                    : String(localized: "Count must be between 1 and \(Int(maximum))")
                return
            }
        }

        isSaving = true
        if onSave(selectedDate, value, result == .notDone) {
            dismiss()
        } else {
            isSaving = false
            validationError = String(localized: "Could not save this record")
        }
    }

    private enum RecordField: Hashable { case amount }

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
