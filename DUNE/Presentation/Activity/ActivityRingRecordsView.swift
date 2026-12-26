import SwiftUI

private extension ActivityRingDay {
    var status: LocalizedStringKey {
        if paused { return "Rings paused" }
        if partial { return "Partial records" }
        return complete ? "All three rings closed" : "In progress"
    }
}

private struct RingReadings: View {
    let day: ActivityRingDay?
    let compact: Bool
    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = ActivityRingPalette(theme, scheme: scheme)
        let names: [LocalizedStringKey] = ["Move", "Exercise", "Stand"]
        let units: [LocalizedStringKey] = [day?.moveInMinutes == true ? "min" : "kcal", "min", "hr"]
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            ForEach(0..<3, id: \.self) { index in
                let reading = day?.readings[index]
                let layout = compact ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                                     : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
                layout {
                    HStack(spacing: 5) {
                        Circle().fill(palette.ink[index]).frame(width: 7, height: 7)
                        Text(names[index]).font(.subheadline.weight(.semibold))
                            .foregroundStyle(compact ? palette.ink[index] : Color.primary)
                    }
                    if !compact { Spacer(minLength: 0) }
                    if let reading {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(reading.value, format: .number.precision(.fractionLength(0...1)))
                                .font(compact ? .title2.bold() : .headline)
                            Text(verbatim: "/")
                            Text(reading.goal, format: .number.precision(.fractionLength(0...1)))
                            Text(units[index])
                            if !compact {
                                Text(reading.displayFraction, format: .percent.precision(.fractionLength(0)))
                                    .font(.caption.weight(.semibold))
                                    .frame(minWidth: 44, alignment: .trailing)
                            }
                        }
                        .font(.caption).monospacedDigit().minimumScaleFactor(0.8)
                    } else {
                        Text("No records").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct ActivityRingCard: View {
    let canRead: Bool
    let refreshSignal: Int
    private let model = BadgeUniverseModel.shared
    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @State private var deferred = false
    @State private var checkingSettings = false

    private var currentDate: Date {
        model.ringHistory?.today ?? Calendar.current.startOfDay(for: Date())
    }

    var body: some View {
        StandardCard {
            VStack(spacing: DS.Spacing.md) {
                HStack {
                    Text("Activity Rings").font(.headline)
                        .accessibilityIdentifier("activity-rings-title")
                    Spacer(minLength: 0)
                    if let history = model.ringHistory {
                        NavigationLink(value: ActivityDetailDestination.rings(history.today)) {
                            HStack(spacing: 5) {
                                dateLabel
                                Image(systemName: "chevron.right")
                            }
                            .foregroundStyle(theme.accentColor)
                            .frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("activity-rings-today")
                    } else {
                        dateLabel.foregroundStyle(.secondary).frame(minHeight: 44)
                    }
                }
                content
                    .disabled(model.ringRefreshing)
                if model.ringRefreshing {
                    ProgressView().accessibilityIdentifier("activity-rings-loading")
                }
                NavigationLink(value: ActivityDetailDestination.ringBadges) {
                    HStack {
                        Image(systemName: "medal.fill")
                        Text("Activity Ring Badges")
                        Spacer()
                        Image(systemName: "chevron.right")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.accentColor)
                    .frame(minHeight: 44)
                }
                .accessibilityIdentifier("activity-rings-gallery")
            }
        }
        .task(id: refreshSignal) { await model.refreshRings(canRead: canRead) }
        .onChange(of: canRead) { _, allowed in
            if allowed { Task { await model.refreshRings(canRead: true) } }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.refreshRings(canRead: canRead) } }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            Task { await model.refreshRings(canRead: canRead) }
        }
    }

    private var dateLabel: some View {
        HStack(spacing: 5) {
            Text("Today")
            Text(currentDate, format: .dateTime.month().day())
        }
        .font(.subheadline.weight(.semibold))
    }

    @ViewBuilder
    private var content: some View {
        switch model.ringState {
        case .loading:
            Text("Loading activity rings…").font(.subheadline)
        case .failed:
            Text("Could not load activity rings").font(.subheadline)
            Button("Try Again") { refresh() }
                .frame(minHeight: 44)
                .accessibilityIdentifier("activity-rings-retry")
        case .connect:
            if deferred {
                resume("Connect to Health")
            } else {
                preview
                action("Connect to Health", id: "activity-rings-access") {
                    Task { await model.refreshRings(canRead: canRead, requestAccess: true) }
                }
                later
            }
        case .empty:
            if deferred {
                resume("Check Health connection")
            } else {
                Text("No activity ring records yet").font(.headline)
                    .accessibilityIdentifier("activity-rings-empty")
                settings
                later
            }
        case .records(let history):
            if let day = history.days[history.today] {
                ringAndReadings(day)
                Text(day.status).font(.subheadline.bold()).foregroundStyle(theme.accentColor)
            } else {
                Text("No records for today yet").font(.headline)
                    .accessibilityIdentifier("activity-rings-missing-today")
                if let yesterday = history.calendar.date(byAdding: .day, value: -1, to: history.today),
                   let day = history.days[yesterday] {
                    Text("Yesterday").font(.subheadline.weight(.semibold))
                    RingReadings(day: day, compact: false)
                }
                if checkingSettings {
                    settings
                    Button("View past records") { checkingSettings = false }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("activity-rings-back")
                } else {
                    Button("Check Health connection") { checkingSettings = true }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("activity-rings-settings")
                }
            }
            Divider()
            week(history)
        }
    }

    private var layout: AnyLayout {
        typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12))
                                     : AnyLayout(HStackLayout(spacing: 14))
    }

    private func ringAndReadings(_ day: ActivityRingDay) -> some View {
        layout {
            ActivityRingDial(day: day, large: true)
                .frame(maxWidth: 170)
                .shadow(color: .black.opacity(0.15), radius: 4, y: 3)
            RingReadings(day: day, compact: true)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("activity-rings-readings")
        }
    }

    private var preview: some View {
        VStack(spacing: DS.Spacing.sm) {
            layout {
                Image("ActivityDial-\(theme.rawValue)")
                    .resizable().scaledToFit().frame(maxWidth: 132).opacity(0.74)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    Text("Today’s activity at a glance").font(.headline)
                    Text("See how close you are to your Move, Exercise and Stand goals.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Text("Ring preview · Reads activity summaries from Health.")
                .font(.caption).foregroundStyle(.secondary)
                .accessibilityIdentifier("activity-rings-preview")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text("If Fitness shows records, check DUNE’s read access.")
                .font(.subheadline).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text("Health → Profile → Apps and Services → DUNE").font(.subheadline.bold())
                Text("Turn on Activity under Read Access, then return to DUNE.").font(.subheadline)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DS.Spacing.md)
            .background(.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
            action("Check records again", id: "activity-rings-recheck") { refresh() }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func action(_ title: LocalizedStringKey, id: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Text(title)
                .font(.body.weight(.semibold))
                .foregroundStyle(theme.prominentButtonForegroundColor(for: colorScheme))
                .frame(maxWidth: .infinity, minHeight: 48)
        }
        .buttonStyle(.borderedProminent)
        .tint(theme.accentColor)
        .accessibilityIdentifier(id)
    }

    private var later: some View {
        Button("Later") { deferred = true }
            .frame(minHeight: 44)
            .accessibilityIdentifier("activity-rings-later")
    }

    private func resume(_ title: LocalizedStringKey) -> some View {
        Button(title) { deferred = false }
            .frame(minHeight: 44)
            .accessibilityIdentifier("activity-rings-resume")
    }

    private func refresh() {
        Task {
            await model.refreshRings(canRead: canRead, retry: true)
            checkingSettings = false
        }
    }

    private func week(_ history: ActivityRingHistory) -> some View {
        HStack(spacing: 0) {
            ForEach(-6...0, id: \.self) { offset in
                if let date = history.calendar.date(byAdding: .day, value: offset, to: history.today) {
                    NavigationLink(value: ActivityDetailDestination.rings(date)) {
                        VStack(spacing: 5) {
                            ActivityRingDial(day: history.days[date]).frame(maxWidth: 38)
                            if offset == 0 {
                                Text("Today").foregroundStyle(theme.accentColor)
                            } else {
                                Text(date, format: .dateTime.day())
                            }
                        }
                        .font(.caption).frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel(Text("\(date, format: .dateTime.month().day()) \(Text(history.days[date]?.status ?? "No records"))"))
                    .accessibilityIdentifier("activity-rings-week-\(history.calendar.component(.day, from: date))")
                }
            }
        }
    }
}

struct ActivityRingRecordsView: View {
    private let model = BadgeUniverseModel.shared
    @State private var selected: Date
    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var sizeClass

    init(date: Date) {
        _selected = State(initialValue: Calendar.current.startOfDay(for: date))
    }

    var body: some View {
        ScrollView {
            if let history = model.ringHistory {
                let layout = sizeClass == .regular && !typeSize.isAccessibilitySize
                    ? AnyLayout(HStackLayout(alignment: .top, spacing: 16)) : AnyLayout(VStackLayout(spacing: 16))
                layout {
                    calendar(history)
                    detail(history)
                }
                .padding().frame(maxWidth: 880).frame(maxWidth: .infinity)
            } else {
                ContentUnavailableView("No records", systemImage: "calendar")
            }
        }
        .background { DetailWaveBackground() }
        .navigationTitle("Activity Rings")
        .onChange(of: model.ringHistory?.today, initial: true) { _, _ in
            if let history = model.ringHistory {
                selected = history.calendar.startOfDay(for: selected)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private func calendar(_ history: ActivityRingHistory) -> some View {
        let cal = history.calendar
        let dates = history.month(containing: selected)
        let count = dates.filter { history.days[$0]?.complete == true }.count
        let start = dates.first ?? selected
        let leading = (cal.component(.weekday, from: start) - cal.firstWeekday + 7) % 7
        let columns = Array(repeating: GridItem(.flexible(), spacing: 1), count: 7)
        return StandardCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(selected, format: .dateTime.year().month(.wide))
                        .font(.title3.bold()).accessibilityIdentifier("activity-rings-month")
                    Spacer()
                    monthButton(-1, history: history)
                    monthButton(1, history: history)
                }
                HStack {
                    Text("Days with all three rings closed").font(.subheadline)
                    Text(count, format: .number).font(.title2.bold()).foregroundStyle(theme.accentColor)
                }
                LazyVGrid(columns: columns, spacing: 4) {
                    ForEach(0..<7, id: \.self) { index in
                        Text(cal.veryShortStandaloneWeekdaySymbols[(index + cal.firstWeekday - 1) % 7])
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(0..<leading, id: \.self) { _ in Color.clear.frame(height: 1) }
                    ForEach(dates, id: \.self) { date in
                        let day = history.days[date]
                        Button { selected = date } label: {
                            VStack(spacing: 3) {
                                if date <= history.today {
                                    ActivityRingDial(day: day).frame(maxWidth: 38)
                                } else {
                                    Color.clear.frame(height: 32)
                                }
                                Text(date, format: .dateTime.day()).font(.caption.bold())
                            }
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .contentShape(Rectangle())
                            .background(selected == date ? theme.accentColor.opacity(0.18) : .clear,
                                        in: RoundedRectangle(cornerRadius: 12))
                            .overlay {
                                if selected == date {
                                    RoundedRectangle(cornerRadius: 12).stroke(theme.accentColor, lineWidth: 1.5)
                                }
                            }
                        }
                        .buttonStyle(.plain).disabled(date > history.today)
                        .accessibilityLabel(Text("\(date, format: .dateTime.month().day()) \(Text(day?.status ?? "No records"))"))
                        .accessibilityAddTraits(selected == date ? .isSelected : [])
                        .accessibilityIdentifier("activity-rings-day-\(cal.component(.day, from: date))")
                    }
                }
                HStack(spacing: 10) {
                    legend("All closed", day: history.completedExample, fallback: "checkmark.circle.fill")
                    legend("Partial records", day: history.partialExample, fallback: "circle.dashed")
                    legend("No records", day: nil, fallback: nil)
                }
                .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private func legend(_ text: LocalizedStringKey, day: ActivityRingDay?, fallback: String?) -> some View {
        HStack(spacing: 4) {
            if day == nil, let fallback {
                Image(systemName: fallback)
            } else {
                ActivityRingDial(day: day).frame(width: 18)
            }
            Text(text)
        }
    }

    private func monthButton(_ offset: Int, history: ActivityRingHistory) -> some View {
        let cal = history.calendar
        let next = cal.date(byAdding: .month, value: offset, to: selected) ?? selected
        let start = cal.dateInterval(of: .month, for: next)?.start ?? next
        let first = history.firstDay
        return Button {
            selected = cal.startOfDay(for: min(history.today, max(first, next)))
        } label: {
            Image(systemName: offset < 0 ? "chevron.left" : "chevron.right")
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .disabled(start > history.today || cal.isDate(next, equalTo: selected, toGranularity: .month)
                  || (offset < 0 && !cal.isDate(first, equalTo: next, toGranularity: .month) && first > next))
        .accessibilityLabel(offset < 0 ? "Previous month" : "Next month")
        .accessibilityIdentifier(offset < 0 ? "activity-rings-prev" : "activity-rings-next")
    }

    private func detail(_ history: ActivityRingHistory) -> some View {
        let day = history.days[selected]
        let badges = model.ringDefinitions.filter { definition in
            guard let award = model.award(for: definition) else { return false }
            return history.calendar.isDate(award.earnedAt, inSameDayAs: selected)
        }
        return StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                HStack {
                    Text(selected, format: .dateTime.month().day().weekday(.wide))
                        .font(.headline).accessibilityIdentifier("activity-rings-detail")
                    Spacer()
                    Text(day?.status ?? "No records").font(.subheadline.bold()).foregroundStyle(theme.accentColor)
                }
                RingReadings(day: day, compact: false)
                ForEach(badges) { badge in
                    Divider()
                    NavigationLink {
                        BadgeUniverseDetailView(model: model, definition: badge, year: nil)
                    } label: {
                        HStack {
                            BadgeUniverseArtwork(model: model, definition: badge, year: nil, unlocked: true)
                                .frame(width: 52, height: 52)
                            VStack(alignment: .leading) {
                                Text(badge.titleForDisplay).bold().accessibilityIdentifier("activity-rings-detail-badge")
                                Text("Badge earned that day").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                        }
                    }
                    .accessibilityIdentifier("activity-rings-prize")
                }
                if day?.partial == true {
                    Text("All three records are needed to confirm your rings.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}
