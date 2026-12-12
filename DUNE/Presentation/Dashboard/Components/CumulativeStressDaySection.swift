import OSLog
import SwiftUI

struct CumulativeStressDaySection: View {
    let scoreRefreshService: ScoreRefreshService?

    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.appTheme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @State private var day: CumulativeStressDay?
    @State private var selectedIndex = 0
    @State private var page = 0
    @State private var reload = 0
    @State private var loadedRequest: Int?

    var body: some View {
        Group {
            if let day, day.hours.indices.contains(selectedIndex) {
                let selected = day.hours[selectedIndex]
                let layout = sizeClass == .regular && !dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(HStackLayout(alignment: .top, spacing: DS.Spacing.md))
                    : AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.md))
                layout {
                    timeline(day: day, selected: selected)
                        .frame(maxWidth: .infinity)
                    selection(day: day, hour: selected)
                        .frame(maxWidth: .infinity)
                }
            } else {
                StandardCard {
                    HStack {
                        Text("Saved Scores by Time").font(.headline)
                        Spacer()
                        ProgressView()
                    }
                }
            }
        }
        .task(id: reload) {
            let request = reload
            guard loadedRequest != request else { return }
            await load()
            if !Task.isCancelled { loadedRequest = request }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { reload += 1 }
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: .NSCalendarDayChanged)) { _ in
            reload += 1
        }
    }

    private func timeline(day: CumulativeStressDay, selected: CumulativeStressDay.Hour) -> some View {
        let window = day.window(page)
        return StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Text("Saved Scores by Time").font(.headline)
                Text(day.reference, format: .dateTime.month(.abbreviated).day())
                    .font(.caption)
                    .foregroundStyle(DS.Color.textSecondary)
                Text("Hourly records of the rolling 30-day score.")
                    .font(.footnote)
                    .foregroundStyle(DS.Color.textSecondary)
                if let first = window.first, let last = window.last {
                    HStack(spacing: DS.Spacing.xs) {
                        pageButton(-1, day: day)
                        Text(intervalLabel(DateInterval(start: first.interval.start, end: last.interval.end)))
                            .font(.subheadline.monospacedDigit().weight(.semibold))
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .accessibilityIdentifier("stress-day-period")
                        pageButton(1, day: day)
                    }
                    CumulativeStressDayChart(
                        day: day, hours: window, selected: selected,
                        interval: DateInterval(start: first.interval.start, end: last.interval.end)
                    ) { selectedIndex = $0.index }
                    chartLegend
                }
                if day.scores.didFail || day.workouts.didFail || day.hrv.didFail {
                    Button("Try Again") { reload += 1 }
                        .font(.subheadline)
                        .frame(minHeight: 44)
                }
                timeMenu(window: window, selected: selected, day: day)
            }
        }
    }

    private var chartLegend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: DS.Spacing.md) { legendLabels }
            VStack(alignment: .leading, spacing: DS.Spacing.xs) { legendLabels }
        }
        .font(.caption)
        .foregroundStyle(DS.Color.textSecondary)
    }

    @ViewBuilder private var legendLabels: some View {
        Label("No Saved Score", systemImage: "line.diagonal")
        Label {
            Text("Workout Records")
        } icon: {
            Image(systemName: "minus").foregroundStyle(DS.Color.activity)
        }
    }

    private func pageButton(_ direction: Int, day: CumulativeStressDay) -> some View {
        Button {
            page += direction
            if let first = day.window(page).first {
                selectedIndex = first.index
            }
        } label: {
            Image(systemName: direction < 0 ? "chevron.backward" : "chevron.forward")
                .font(.subheadline.weight(.semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(theme.accentColor)
        .accessibilityLabel(direction < 0 ? Text("Previous 6 Hours") : Text("Next 6 Hours"))
        .accessibilityIdentifier(direction < 0 ? "stress-day-previous" : "stress-day-next")
        .disabled(!(0..<day.windowCount).contains(page + direction))
    }

    private func timeMenu(
        window: ArraySlice<CumulativeStressDay.Hour>, selected: CumulativeStressDay.Hour, day: CumulativeStressDay
    ) -> some View {
        Menu {
            ForEach(window) { hour in
                Button {
                    selectedIndex = hour.index
                } label: {
                    let label = intervalLabel(hour.interval) + " · " + scoreLabel(hour, day: day)
                    if hour.id == selected.id {
                        Label { Text(verbatim: label) } icon: { Image(systemName: "checkmark") }
                    } else {
                        Text(verbatim: label)
                    }
                }
                .accessibilityIdentifier("stress-day-hour-\(hour.index * 3_600)")
            }
        } label: {
            HStack(spacing: DS.Spacing.sm) {
                Text("Select Time")
                Spacer(minLength: DS.Spacing.xs)
                Image(systemName: "chevron.up.chevron.down")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(theme.accentColor)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityValue(Text(verbatim: intervalLabel(selected.interval)))
        .accessibilityIdentifier("stress-day-entry")
    }

    private func selection(day: CumulativeStressDay, hour: CumulativeStressDay.Hour) -> some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Text("Selected Time").font(.headline)
                Text(verbatim: intervalLabel(hour.interval))
                    .font(.subheadline.monospacedDigit().weight(.semibold))
                    .accessibilityIdentifier("stress-day-selection")
                if hour.score != nil {
                    Text(verbatim: scoreLabel(hour, day: day))
                        .font(.title2.bold().monospacedDigit())
                        .accessibilityIdentifier("stress-day-selected-score")
                } else {
                    Text(verbatim: scoreLabel(hour, day: day)).font(.subheadline.weight(.semibold))
                    if !hour.isFuture, day.hrv.value != nil {
                        Text(day.latestHRV(in: hour) == nil ? "No visible HRV in this hour." : "HRV recorded in this hour.")
                            .font(.footnote)
                            .foregroundStyle(DS.Color.textSecondary)
                    }
                }
                if let latest = day.latest {
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        if latest.id == hour.id {
                            Text("Most Recent Saved Score")
                        } else {
                            Text("Latest Saved Hour")
                            Text(verbatim: intervalLabel(latest.interval)).monospacedDigit()
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(DS.Color.textSecondary)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("stress-day-latest")
                }
                if !hour.isFuture {
                    Divider()
                    workoutList(day: day, hour: hour)
                    NavigationLink {
                        CumulativeStressDayEvidence(
                            day: day, hour: hour, range: intervalLabel(hour.interval),
                            score: scoreLabel(hour, day: day)
                        )
                    } label: {
                        CardNavigationHeader { Text("Record Evidence").font(.subheadline.weight(.semibold)) }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(CardNavigationButtonStyle())
                    .accessibilityIdentifier("stress-day-evidence-link")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private func workoutList(day: CumulativeStressDay, hour: CumulativeStressDay.Hour) -> some View {
        Text("Overlapping Workouts").font(.subheadline.weight(.semibold))
        let matches = day.workouts(overlapping: hour.interval)
        if matches.isEmpty {
            Text(stressDayWorkoutStatus(day.workouts))
                .font(.footnote)
                .foregroundStyle(DS.Color.textSecondary)
        } else {
            ForEach(matches) { workout in
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(verbatim: workout.name)
                        .font(.subheadline.weight(.semibold))
                        .accessibilityIdentifier("stress-day-workout")
                    Text(verbatim: intervalLabel(workout.interval))
                    if let overlap = CumulativeStressDay.overlap(workout.interval, hour.interval) {
                        Text("Overlap: \(intervalLabel(overlap))")
                    }
                }
                .font(.footnote)
            }
        }
    }

    private func scoreLabel(_ hour: CumulativeStressDay.Hour, day: CumulativeStressDay) -> String {
        if hour.isFuture { return String(localized: "Upcoming Hour") }
        if let score = hour.score { return String(localized: "\(score.formattedWithSeparator()) points") }
        switch day.scores {
        case .loaded: return String(localized: "No Saved Score")
        case .failed: return String(localized: "Saved Scores Could Not Load")
        case .unavailable: return String(localized: "Saved Scores Unavailable")
        }
    }

    private func intervalLabel(_ interval: DateInterval) -> String {
        let formatter = DateIntervalFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        if calendar.timeZone.secondsFromGMT(for: interval.start) != calendar.timeZone.secondsFromGMT(for: interval.end) {
            let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
                .hour().minute().timeZone(.specificName(.short))
            return interval.start.formatted(style) + " – " + interval.end.formatted(style)
        }
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: interval.start, to: interval.end)
    }

    private func load() async {
        let now = Date.now
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--uitesting"),
           ProcessInfo.processInfo.arguments.contains("--ui-stress-day-fixture"),
           let fixture = Self.fixture(calendar: calendar) {
            apply(fixture, select: 13)
            return
        }
        #endif
        guard let interval = calendar.dateInterval(of: .day, for: now) else { return }
        let service = scoreRefreshService
        let clock = calendar
        let manager = HealthKitManager.shared
        async let scores: CumulativeStressDay.Read<[CumulativeStressDay.SavedScore]> = Self.read(available: service != nil) {
            guard let service else { return [] }
            return try await service.fetchStressHistory(from: interval.start, to: now, calendar: clock)
                .map { .init(date: $0.date, value: $0.score) }
        }
        async let workouts = Self.read(available: manager.isAvailable) {
            try await WorkoutQueryService(manager: manager).fetchStressContextWorkouts(from: interval.start, to: now)
        }
        async let hrv = Self.read(available: manager.isAvailable) {
            try await VitalSourceQueryService(manager: manager, calendar: clock)
                .fetchStressContextHRV(from: interval.start, to: now)
        }
        let data = await CumulativeStressDay(
            day: interval, reference: now, calendar: clock, scores: scores, workouts: workouts, hrv: hrv
        )
        guard !Task.isCancelled else { return }
        let previous = day.flatMap { $0.hours.indices.contains(selectedIndex) ? $0.hours[selectedIndex].id : nil }
        let sameHour = data.hours.first { $0.id == previous }
        apply(data, select: sameHour?.index)
    }

    private func apply(_ data: CumulativeStressDay, select: Int?) {
        let candidate = select.flatMap { data.hours.indices.contains($0) ? $0 : nil }
        selectedIndex = candidate ?? data.initialHour?.index ?? 0
        page = selectedIndex / data.windowSize
        day = data
    }

    private static nonisolated func read<Value: Sendable>(
        available: Bool, fetch: @Sendable () async throws -> Value
    ) async -> CumulativeStressDay.Read<Value> {
        guard available else { return .unavailable }
        do {
            let value = try await fetch()
            return .loaded(value)
        } catch is CancellationError {
            return .unavailable
        } catch {
            AppLogger.data.error("[CumulativeStressDay] Reading context failed: \(error.localizedDescription, privacy: .private)")
            return .failed
        }
    }

    #if DEBUG
    private static func fixture(calendar: Calendar) -> CumulativeStressDay? {
        // Named clock times are stable across device time zones and simulator runtime dates.
        guard let fixtureDate = calendar.date(from: DateComponents(year: 2026, month: 12, day: 13)),
              let day = calendar.dateInterval(of: .day, for: fixtureDate) else { return nil }
        func time(_ hour: Int, _ minute: Int = 0) -> Date {
            day.start.addingTimeInterval(TimeInterval(hour * 3_600 + minute * 60))
        }
        func workout(_ name: String, start: Date, end: Date) -> CumulativeStressDay.Workout {
            .init(id: UUID(), name: name, interval: DateInterval(start: start, end: end), source: "Apple Watch")
        }
        func sample(_ value: Double, hour: Int, minute: Int, device: String? = "Apple Watch") -> VitalSourceRecord {
            let date = time(hour, minute)
            return .init(source: "Apple Watch", device: device, value: value, start: date, end: date, receivedAt: nil)
        }
        return CumulativeStressDay(
            day: day, reference: time(16, 10), calendar: calendar,
            scores: .loaded([(6, 44), (7, 43), (8, 45), (10, 46), (12, 46), (13, 49), (14, 48)].map {
                .init(date: time($0.0), value: $0.1)
            }),
            workouts: .loaded([
                workout(String(localized: "Outdoor Run"), start: time(8, 35), end: time(9, 15)),
                workout(String(localized: "Outdoor Walk"), start: time(12, 50), end: time(13, 21))
            ]),
            hrv: .loaded([
                sample(46, hour: 8, minute: 19),
                sample(44, hour: 9, minute: 31),
                sample(44, hour: 12, minute: 42, device: nil),
                sample(42, hour: 13, minute: 4)
            ])
        )
    }
    #endif
}

func stressDayWorkoutStatus(_ result: CumulativeStressDay.Read<[CumulativeStressDay.Workout]>) -> LocalizedStringKey {
    switch result {
    case .loaded: "No Visible Workout Records"
    case .unavailable: "Workout Records Unavailable"
    case .failed: "Workout Records Could Not Load"
    }
}
