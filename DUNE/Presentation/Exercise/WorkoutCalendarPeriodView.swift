import SwiftUI

struct WorkoutCalendarPeriodView: View {
    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var preferredDay: Int?
    @Binding var selectedDate: Date
    let interval: DateInterval
    @Binding var showsMonth: Bool
    let calendar: Calendar
    let entries: [String: [WeeklyWorkoutPlan.Entry]]
    let actualDays: Set<Date>
    let assignTemplate: (UUID, Date) -> Bool

    private var days: [Date] {
        let count = calendar.dateComponents([.day], from: interval.start, to: interval.end).day ?? 0
        return (0..<count).compactMap { calendar.date(byAdding: .day, value: $0, to: interval.start) }
    }

    var body: some View {
        VStack(spacing: DS.Spacing.sm) {
            HStack {
                periodArrow(-1)
                Spacer()
                if showsMonth {
                    Text(selectedDate.formatted(.dateTime.year().month(.wide)))
                        .accessibilityIdentifier("weekly-workout-plan")
                } else {
                    Text(interval.start..<interval.end.addingTimeInterval(-1), format: .interval.month().day())
                        .accessibilityIdentifier("weekly-workout-plan")
                }
                Spacer()
                periodArrow(1)
            }
            .font(.headline)
            Button {
                showsMonth.toggle()
                preferredDay = nil
            } label: {
                Label(showsMonth ? LocalizedStringKey("Week View") : LocalizedStringKey("Month View"),
                      systemImage: "calendar")
                    .frame(minHeight: 44)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilityIdentifier("calendar-month-toggle")
            if dynamicType.isAccessibilitySize {
                ForEach(days, id: \.self) { day in dayButton(day, expanded: true) }
            } else {
                let weekdays = calendar.veryShortStandaloneWeekdaySymbols
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                    ForEach(0..<7, id: \.self) { index in
                        Text(weekdays[(calendar.firstWeekday - 1 + index) % 7])
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                    if showsMonth {
                        let offset = (calendar.component(.weekday, from: interval.start) - calendar.firstWeekday + 7) % 7
                        ForEach(0..<offset, id: \.self) { _ in Color.clear.frame(height: 1) }
                    }
                    ForEach(days, id: \.self) { day in dayButton(day, expanded: false) }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(showsMonth ? "calendar-month-grid" : "calendar-week-grid")
            }
        }
        .padding(DS.Spacing.md)
        .background(DS.Color.surfacePrimary.opacity(0.6), in: RoundedRectangle(cornerRadius: DS.Radius.lg))
    }

    private func periodArrow(_ offset: Int) -> some View {
        let label: LocalizedStringKey = showsMonth
            ? (offset < 0 ? "Previous Month" : "Next Month")
            : (offset < 0 ? "Previous Week" : "Next Week")
        return Button {
            if showsMonth {
                let day = preferredDay ?? calendar.component(.day, from: selectedDate)
                guard let nextMonth = calendar.date(byAdding: .month, value: offset, to: interval.start),
                      let range = calendar.range(of: .day, in: .month, for: nextMonth),
                      let target = calendar.date(byAdding: .day, value: min(day, range.count) - 1, to: nextMonth)
                else { return }
                preferredDay = day
                selectedDate = target
            } else if let target = calendar.date(byAdding: .weekOfYear, value: offset, to: selectedDate) {
                preferredDay = nil
                selectedDate = target
            }
        } label: {
            Image(systemName: offset < 0 ? "chevron.backward" : "chevron.forward")
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel(label)
        .accessibilityIdentifier(offset < 0 ? "calendar-previous-period" : "calendar-next-period")
    }

    private func dayButton(_ day: Date, expanded: Bool) -> some View {
        let key = WeeklyWorkoutPlan.dayKey(day, calendar: calendar)
        let plans = entries[key] ?? []
        let selected = calendar.isDate(day, inSameDayAs: selectedDate)
        let rest = plans.contains(where: \.isRestDay)
        let planned = plans.contains { !$0.isRestDay && !$0.isCompleted }
        let completed = plans.contains(where: \.isCompleted) || actualDays.contains(calendar.startOfDay(for: day))
        let states = [
            planned ? String(localized: "Planned") : nil,
            completed ? String(localized: "Completed") : nil,
            rest ? String(localized: "Rest Day") : nil
        ].compactMap { $0 }
        return Button {
            preferredDay = nil
            selectedDate = day
        } label: {
            VStack(spacing: DS.Spacing.xxs) {
                Text(expanded ? day.formatted(.dateTime.weekday(.wide).day()) : day.formatted(.dateTime.day()))
                    .font(.body.weight(selected ? .bold : .regular))
                if expanded {
                    Text(states.joined(separator: " · ")).font(.caption)
                } else {
                    HStack(spacing: 2) {
                        if planned {
                            Image(systemName: "circle.fill").foregroundStyle(DS.Color.activity)
                        }
                        if completed {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(DS.Color.positive)
                        }
                        if rest {
                            Image(systemName: "moon.fill").foregroundStyle(DS.Color.textSecondary)
                        }
                    }
                    .font(.system(size: 10, weight: .bold))
                    .frame(height: 12)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(selected ? DS.Color.activity.opacity(0.2) : .clear, in: RoundedRectangle(cornerRadius: DS.Radius.sm))
            .overlay {
                RoundedRectangle(cornerRadius: DS.Radius.sm)
                    .strokeBorder(selected ? DS.Color.activity : .clear, lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
        .accessibilityValue(states.joined(separator: ", "))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("weekly-plan-day-\(key)")
        .dropDestination(for: String.self) { items, _ in
            guard let text = items.first, let id = UUID(uuidString: text) else { return false }
            return assignTemplate(id, day)
        }
    }
}
