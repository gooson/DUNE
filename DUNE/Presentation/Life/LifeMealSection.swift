import SwiftUI

struct LifeMealSection: View {
    @Binding var selectedDate: Date
    @State private var store = MealStore.shared
    @State private var history: MealHistory?
    @State private var selectedDay: Date?
    @State private var end: Date?
    @State private var span = 7
    @State private var metric = Metric.energy
    @State private var failed = false
    @State private var hasPending = false
    @State private var editor: EditorRequest?
    @State private var showImports = false
    @State private var showPending = false
    @State private var showHistory = false
    @State private var showCalendar = false
    @Environment(\.calendar) private var calendar

    private struct EditorRequest: Identifiable {
        let record: MealRecord
        let isDraft: Bool
        var id: UUID { record.id }
    }

    private enum Metric: Int, CaseIterable {
        case energy, carbs, protein, fat

        var title: LocalizedStringKey {
            switch self {
            case .energy: "Calories"
            case .carbs: "Carbohydrates"
            case .protein: "Protein"
            case .fat: "Fat"
            }
        }

        var key: KeyPath<MealNutrients, Double?> {
            switch self {
            case .energy: \.energyKcal
            case .carbs: \.carbohydratesG
            case .protein: \.proteinG
            case .fat: \.fatG
            }
        }

        var color: Color {
            switch self {
            case .energy: .accentColor
            case .carbs: .orange
            case .protein: .teal
            case .fat: .purple
            }
        }

        func format(_ value: Double?) -> String {
            guard let value else { return "—" }
            return self == .energy ? MealDisplay.energy(value) : MealDisplay.value(value) + " g"
        }
    }

    private var anchor: Date { calendar.startOfDay(for: selectedDate) }
    private var today: Date { calendar.startOfDay(for: .now) }
    private var day: MealHistory.Day? { history?.days.first { $0.id == selectedDay } }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            HStack {
                Label("Meals", systemImage: "fork.knife")
                    .font(DS.Typography.sectionTitle)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button { add(on: anchor) } label: {
                    if day?.id != anchor && anchor == today {
                        Label("Add today’s meal", systemImage: "plus")
                    } else if day?.id != anchor {
                        Label {
                            HStack { Text("Add meal"); Text(anchor, format: .dateTime.month().day()) }
                        } icon: { Image(systemName: "plus") }
                    } else {
                        Label("Add meal", systemImage: "plus")
                    }
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("life-meal-add")
                .disabled(failed || anchor > today)
            }
            if failed {
                Text("Meal records are unavailable.").foregroundStyle(.secondary)
                Button("Retry") {
                    do { try store.retryOpen(); load() } catch { failed = true }
                }
            } else if let history, let day {
                if day.id != anchor, anchor == today, history.days.first(where: { $0.id == anchor })?.records.isEmpty == true {
                    Text("No meals recorded today.").font(.subheadline).foregroundStyle(.secondary)
                }
                trend(history)
                navigation(day)
                if showHistory { archive(history) }
                daily(day)
                Button { showImports = true } label: {
                    Label {
                        HStack { Text("Import meals from Health"); Text(anchor, format: .dateTime.month().day()) }
                    } icon: { Image(systemName: "heart.text.clipboard") }
                }
                    .font(.subheadline)
                    .accessibilityIdentifier("life-meal-import")
                if hasPending {
                    Button("Health sync pending", systemImage: "arrow.trianglehead.clockwise.rotate.90") { showPending = true }
                        .font(.subheadline)
                        .accessibilityIdentifier("life-meal-pending")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("life-meal-section")
        .task(id: LoadKey(date: anchor, revision: store.revision, span: span, end: end)) { load() }
        .onChange(of: anchor) {
            end = nil
            selectedDay = nil
            showHistory = false
        }
        .sheet(item: $editor) { request in
            MealEditorSheet(record: request.record, store: store, isDraft: request.isDraft, onSave: select)
        }
        .sheet(isPresented: $showImports) {
            MealHealthImportSheet(date: selectedDate, store: store)
        }
        .sheet(isPresented: $showPending) {
            MealHealthSyncSheet(store: store)
        }
        .sheet(isPresented: $showCalendar) {
            NavigationStack {
                DatePicker("Meal date", selection: Binding(
                    get: { selectedDay ?? anchor },
                    set: { select($0) }
                ), in: ...Date.now, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .padding()
                .navigationTitle("Meal history")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showCalendar = false }
                    }
                }
            }
            .presentationDetents([.large])
        }
    }

    private func trend(_ history: MealHistory) -> some View {
        let average = history.average(metric.key)
        let maximum = history.days.compactMap { $0.summary.nutrients[keyPath: metric.key] }.max() ?? 0
        return VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            ViewThatFits(in: .horizontal) {
                HStack { averageLabel(average); Spacer(); periods }
                VStack(alignment: .leading) { averageLabel(average); periods }
            }
            bars(history, maximum: maximum)
                .id(span)
                .transition(.opacity)
            if history.days.count == 30 {
                Slider(value: Binding(
                    get: { Double(history.days.firstIndex { $0.id == selectedDay } ?? 29) },
                    set: { value in
                        let index = Int(value.rounded())
                        if history.days.indices.contains(index) { select(history.days[index].id) }
                    }
                ), in: 0...29, step: 1)
                .accessibilityLabel("Meal date")
                .accessibilityValue(Text(selectedDay ?? anchor, format: .dateTime.month().day()))
                .accessibilityIdentifier("life-meal-day-slider")
                .frame(minHeight: 44)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 0) { metricButtons }
                VStack(spacing: 0) { metricButtons }
            }
        }
        .padding(DS.Spacing.md)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
    }

    private func bars(_ history: MealHistory, maximum: Double) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(history.days.enumerated()), id: \.element.id) { index, item in
                let value = item.summary.nutrients[keyPath: metric.key]
                Button { select(item.id) } label: {
                    VStack(spacing: DS.Spacing.xs) {
                        ZStack(alignment: .bottom) {
                            if let value {
                                bar(item, value: value, maximum: maximum)
                            } else {
                                Text("–").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 88, maxHeight: 88, alignment: .bottom)
                        if span == 7 || index.isMultiple(of: 5) || index == 29 {
                            Text(item.id, format: .dateTime.day())
                                .font(.caption2).fontWeight(item.id == selectedDay ? .bold : .regular)
                                .fixedSize()
                        } else {
                            Text(" ").font(.caption2)
                        }
                    }
                    .frame(minWidth: 0, maxWidth: .infinity)
                    .padding(.vertical, DS.Spacing.xs)
                    .background(item.id == selectedDay ? Color.accentColor.opacity(0.18) : .clear,
                                in: RoundedRectangle(cornerRadius: DS.Radius.sm))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .id(item.id)
                .accessibilityLabel(Text(verbatim: item.id.formatted(.dateTime.month().day()) + " · " + metric.format(value)))
                .accessibilityAddTraits(item.id == selectedDay ? .isSelected : [])
                .accessibilityIdentifier("life-meal-day-\(history.days.count - 1 - index)")
            }
        }
    }

    private func averageLabel(_ average: (value: Double?, count: Int)) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text("Daily average").font(.caption).foregroundStyle(.secondary)
            Text(verbatim: metric.format(average.value))
                .font(DS.Typography.cardScore).monospacedDigit()
                .accessibilityIdentifier("life-meal-average")
            if average.count == 1 {
                Text("1 recorded day").font(.caption).foregroundStyle(.secondary)
            } else {
                Text("\(average.count) recorded days").font(.caption).foregroundStyle(.secondary)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var periods: some View {
        HStack(spacing: DS.Spacing.xs) {
            ForEach([7, 30], id: \.self) { count in
                Button { span = count } label: {
                    Text("\(count) days").frame(minHeight: 32)
                }
                .buttonStyle(.bordered)
                .tint(span == count ? .accentColor : .secondary)
                .accessibilityAddTraits(span == count ? .isSelected : [])
                .accessibilityIdentifier("life-meal-span-\(count)")
            }
        }
    }

    private var metricButtons: some View {
        ForEach(Metric.allCases, id: \.self) { option in
            Button { metric = option } label: {
                Text(option.title).font(.caption).fontWeight(metric == option ? .bold : .regular)
                    .foregroundStyle(metric == option ? option.color : .secondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(metric == option ? option.color.opacity(0.14) : .clear, in: Capsule())
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(metric == option ? .isSelected : [])
            .accessibilityIdentifier("life-meal-metric-\(option.rawValue)")
        }
    }

    private func bar(_ day: MealHistory.Day, value: Double, maximum: Double) -> some View {
        let height = max(2, maximum > 0 ? 88 * value / maximum : 0)
        let nutrients = day.summary.nutrients
        let parts = [nutrients.carbohydratesG, nutrients.proteinG, nutrients.fatG]
        let energy = parts.enumerated().map { ($0.element ?? 0) * ($0.offset == 2 ? 9 : 4) }
        let sum = energy.reduce(0, +)
        return VStack(spacing: 0) {
            if metric == .energy, nutrients.hasCompleteMacros, sum > 0 {
                ForEach(energy.indices.reversed(), id: \.self) { index in
                    Rectangle().fill(Metric.allCases[index + 1].color)
                        .frame(height: height * energy[index] / sum)
                }
            } else {
                Rectangle().fill(metric.color).frame(height: height)
            }
        }
        .frame(maxWidth: span == 7 ? 24 : 7)
        .clipShape(RoundedRectangle(cornerRadius: 5))
    }

    private func navigation(_ day: MealHistory.Day) -> some View {
        VStack(spacing: DS.Spacing.xs) {
            HStack {
                Button { move(-1) } label: {
                    Image(systemName: "chevron.left").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Previous day")
                .accessibilityIdentifier("life-meal-previous")
                Spacer()
                Text(day.id, format: .dateTime.month().day().weekday())
                    .font(.headline)
                    .accessibilityIdentifier("life-meal-selected-date")
                Spacer()
                Button { move(1) } label: {
                    Image(systemName: "chevron.right").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Next day")
                .accessibilityIdentifier("life-meal-next")
                .disabled(day.id >= today)
            }
            HStack {
                Button("Meal history", systemImage: "clock.arrow.circlepath") { showHistory.toggle() }
                    .accessibilityIdentifier("life-meal-history")
                    .accessibilityAddTraits(showHistory ? .isSelected : [])
                Spacer()
                Button { showCalendar = true } label: {
                    Image(systemName: "calendar").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Meal date")
                .accessibilityIdentifier("life-meal-calendar")
            }
            .font(.subheadline)
        }
    }

    private func archive(_ history: MealHistory) -> some View {
        VStack(spacing: DS.Spacing.xs) {
            ForEach(history.days.reversed()) { item in
                Button { select(item.id); showHistory = false } label: {
                    HStack {
                        Text(item.id, format: .dateTime.month().day().weekday())
                        Spacer()
                        Text(verbatim: MealDisplay.energy(item.summary.nutrients.energyKcal))
                            .monospacedDigit()
                        Image(systemName: "chevron.right")
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(item.id == selectedDay ? .isSelected : [])
                .accessibilityIdentifier("life-meal-archive-\(calendar.dateComponents([.day], from: item.id, to: history.days.last?.id ?? item.id).day ?? 0)")
            }
        }
        .font(.subheadline)
        .padding(.horizontal, DS.Spacing.md)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
    }

    private func daily(_ day: MealHistory.Day) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            if day.id != anchor {
                Button { add(on: day.id) } label: {
                    Label {
                        HStack { Text("Add meal"); Text(day.id, format: .dateTime.month().day()) }
                    } icon: { Image(systemName: "plus") }
                }
                .accessibilityIdentifier("life-meal-add-selected")
                .disabled(day.id > today)
            }
            if day.records.isEmpty {
                Text("No meals recorded.").font(.subheadline).foregroundStyle(.secondary)
                    .accessibilityIdentifier("life-meal-empty")
            } else {
                MealMacroSummary(summary: day.summary)
                ForEach(day.records) { record in
                    Divider()
                    Button {
                        editor = EditorRequest(record: record, isDraft: false)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                Text(verbatim: "\(record.kind.title) · \(record.consumedAt.formatted(date: .omitted, time: .shortened))")
                                    .font(.subheadline.weight(.semibold))
                                Text(verbatim: record.items.map(\.displayName).joined(separator: " · "))
                                    .font(.caption).foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                            Spacer(minLength: DS.Spacing.sm)
                            Text(verbatim: MealDisplay.energy(record.nutrients.energyKcal))
                                .font(.subheadline.weight(.semibold)).monospacedDigit()
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("life-meal-record")
                    if record.importedHealthID == nil && record.items.allSatisfy(\.isReusable) {
                        Button("Record again", systemImage: "plus") {
                            if let draft = record.repeatDraft(at: .now) {
                                editor = EditorRequest(record: draft, isDraft: true)
                            }
                        }
                        .font(.subheadline)
                        .accessibilityIdentifier("life-meal-repeat")
                    }
                }
            }
        }
        .padding(DS.Spacing.lg)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
    }

    private func add(on date: Date) {
        let time = date == today ? Date.now : calendar.date(bySettingHour: 12, minute: 0, second: 0, of: date) ?? date
        let draft = MealRecord(consumedAt: time, kind: .at(time), items: [])
        editor = EditorRequest(record: draft, isDraft: true)
    }

    private func move(_ offset: Int) {
        guard let selectedDay, let date = calendar.date(byAdding: .day, value: offset, to: selectedDay) else { return }
        select(date)
    }

    private func select(_ date: Date) {
        let target = calendar.startOfDay(for: date)
        selectedDay = target
        if history?.days.contains(where: { $0.id == target }) != true {
            end = min(today, target)
        }
    }

    private func load() {
        let last = end ?? anchor
        guard let start = calendar.date(byAdding: .day, value: 1 - span, to: last),
              let limit = calendar.date(byAdding: .day, value: 1, to: last) else {
            failed = true
            return
        }
        do {
            let records = try store.records(in: DateInterval(start: calendar.startOfDay(for: start), end: calendar.startOfDay(for: limit)))
            let result = MealHistory(records: records, endingOn: last, count: span, calendar: calendar)
            hasPending = try store.hasPendingExports()
            history = result
            if selectedDay == nil {
                selectedDay = last == today ? result.days.last(where: { !$0.records.isEmpty })?.id ?? last : last
            } else if !result.days.contains(where: { $0.id == selectedDay }) {
                selectedDay = last
            }
            failed = false
        } catch {
            history = nil
            failed = true
        }
    }

    private struct LoadKey: Equatable {
        let date: Date
        let revision: Int
        let span: Int
        let end: Date?
    }
}
