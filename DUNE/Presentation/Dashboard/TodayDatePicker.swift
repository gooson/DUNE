import SwiftUI
import SwiftData

struct TodayDatePicker: View {
    let canReadHealth: Bool
    let onSelect: (Date, TodayHistory?) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.calendar) private var calendar
    @Environment(\.modelContext) private var context
    @Environment(\.appTheme) private var theme
    @State private var month: Date
    @State private var selection: Date
    @State private var history: TodayHistory?
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    init(date: Date, canReadHealth: Bool, onSelect: @escaping (Date, TodayHistory?) -> Void) {
        _month = State(initialValue: date)
        _selection = State(initialValue: date)
        self.canReadHealth = canReadHealth
        self.onSelect = onSelect
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let interval = calendar.dateInterval(of: .month, for: month),
                   let range = calendar.range(of: .day, in: .month, for: month) {
                    VStack(spacing: DS.Spacing.md) {
                        HStack {
                            monthButton(-1)
                            Text(month, format: .dateTime.year().month(.wide))
                                .font(.headline).frame(maxWidth: .infinity)
                            monthButton(1)
                                .disabled(calendar.isDate(month, equalTo: .now, toGranularity: .month))
                        }
                        LazyVGrid(columns: columns, spacing: DS.Spacing.xs) {
                            ForEach(0..<7, id: \.self) { offset in
                                Text(calendar.veryShortStandaloneWeekdaySymbols[(calendar.firstWeekday - 1 + offset) % 7])
                                    .font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
                            }
                            let padding = (calendar.component(.weekday, from: interval.start) - calendar.firstWeekday + 7) % 7
                            ForEach(0..<padding, id: \.self) { _ in Color.clear.accessibilityHidden(true) }
                            ForEach(Array(range), id: \.self) { number in
                                if let day = calendar.date(byAdding: .day, value: number - range.lowerBound, to: interval.start) {
                                    dayButton(day, number: number)
                                }
                            }
                        }
                        HStack(spacing: DS.Spacing.xs) {
                            if history == nil { ProgressView().controlSize(.small) }
                            Circle().fill(theme.accentColor).frame(width: 6, height: 6)
                            Text("Days with records")
                        }
                        .font(.caption).foregroundStyle(.secondary)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier(history == nil ? "today-date-calendar-loading" : "today-date-calendar-ready")
                        if history?.healthUnavailable == true {
                            Text("Health data unavailable").font(.caption).foregroundStyle(.secondary)
                        }
                        if let history, history.workoutsUnavailable || history.sleepUnavailable || history.scoresUnavailable {
                            Text("Some records could not be loaded.").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, DS.Spacing.xs)
                    .padding(.vertical)
                    .frame(maxWidth: 500)
                    .frame(maxWidth: .infinity)
                    .task(id: interval) {
                        history = nil
                        let result = await TodayHistory.load(interval: interval, calendar: calendar, context: context, canReadHealth: canReadHealth)
                        if !Task.isCancelled { history = result }
                    }
                }
            }
            .navigationTitle("Select date")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("View date") {
                        onSelect(selection, history)
                        dismiss()
                    }
                        .disabled(!calendar.isDate(selection, equalTo: month, toGranularity: .month))
                        .accessibilityIdentifier("today-date-apply")
                }
            }
        }
        .presentationDetents([.height(500), .large])
    }

    private func monthButton(_ direction: Int) -> some View {
        Button {
            if let first = calendar.dateInterval(of: .month, for: month)?.start,
               let next = calendar.date(byAdding: .month, value: direction, to: first) {
                history = nil
                month = next
            }
        } label: {
            Image(systemName: direction < 0 ? "chevron.backward" : "chevron.forward")
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(direction < 0 ? Text("Previous month") : Text("Next month"))
        .accessibilityIdentifier(direction < 0 ? "today-date-previous-month" : "today-date-next-month")
    }

    private func dayButton(_ day: Date, number: Int) -> some View {
        let selected = calendar.isDate(day, inSameDayAs: selection)
        let recorded = history?.hasRecords(on: calendar.startOfDay(for: day)) == true
        var identifierStyle = Date.ISO8601FormatStyle().year().month().day()
        identifierStyle.timeZone = calendar.timeZone
        let availability: Text
        if let history {
            if recorded {
                availability = Text("Recorded")
            } else if history.healthUnavailable || history.scoresUnavailable || history.workoutsUnavailable || history.sleepUnavailable {
                availability = Text("Unavailable")
            } else {
                availability = Text("No record")
            }
        } else {
            availability = Text("Loading recorded history")
        }
        return Button {
            selection = day
        } label: {
            Text(number.formatted()).font(.body.monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.65)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background { if selected { Capsule().fill(theme.accentColor.opacity(0.18))
                        .overlay { Capsule().strokeBorder(theme.accentColor, lineWidth: 1.5) } } }
                .overlay(alignment: .bottom) {
                    if recorded { Circle().fill(theme.accentColor).frame(width: 6, height: 6).padding(.bottom, 3) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(day > .now)
        .accessibilityLabel(Text(day, format: .dateTime.year().month(.wide).day().weekday(.wide)))
        .accessibilityValue(availability)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("today-date-day-" + day.formatted(identifierStyle))
    }
}
