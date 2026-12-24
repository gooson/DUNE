import Charts
import SwiftData
import SwiftUI

/// A named exercise uses its definition identity; cardio histories also include
/// matching Apple Health sessions that do not carry a DUNE exercise definition.
enum WorkoutPeriodHistoryScope: Equatable {
    case definition(String)
    case activity(WorkoutActivityType)
    case manualType(String)

    static func manual(_ record: ExerciseRecord, activity: WorkoutActivityType) -> Self {
        if activity.category == .cardio || activity.isDistanceBased { return .activity(activity) }
        if let id = record.exerciseDefinitionID, !id.isEmpty { return .definition(id) }
        return activity == .other ? .manualType(record.exerciseType) : .activity(activity)
    }

    static func healthKit(_ workout: WorkoutSummary, linkedRecord: ExerciseRecord?) -> Self {
        if workout.activityType.category == .cardio || workout.activityType.isDistanceBased {
            return .activity(workout.activityType)
        }
        if let id = workout.strengthArchive?.exerciseDefinitionID, !id.isEmpty { return .definition(id) }
        if let linkedRecord { return manual(linkedRecord, activity: workout.activityType) }
        return .activity(workout.activityType)
    }

    var activityType: WorkoutActivityType? {
        if case .activity(let type) = self { return type }
        return nil
    }

    func matches(_ record: ExerciseRecord) -> Bool {
        switch self {
        case .definition(let id): record.exerciseDefinitionID == id
        case .manualType(let type): record.exerciseType == type
        case .activity(let type):
            ExerciseListItem.manualActivityType(
                for: record,
                definition: record.exerciseDefinitionID.flatMap { ExerciseLibraryService.shared.exercise(byID: $0) }
            ) == type
        }
    }

    func matches(_ workout: WorkoutSummary) -> Bool {
        switch self {
        case .definition(let id): workout.strengthArchive?.exerciseDefinitionID == id
        case .activity(let type): workout.activityType == type
        case .manualType: false
        }
    }
}

/// Adjacent pages use calendar boundaries, including DST and variable-length months.
struct WorkoutPeriodHistoryWindow: Equatable, Hashable {
    let period: TimePeriod
    let current: Range<Date>
    let previous: Range<Date>

    init?(period: TimePeriod, anchor: Date, page: Int, calendar: Calendar = .current, now: Date = .now) {
        let component: Calendar.Component
        let stride: Int
        switch period {
        case .day: (component, stride) = (.day, 1)
        case .week: (component, stride) = (.day, 7)
        case .month: (component, stride) = (.month, 1)
        case .sixMonths: (component, stride) = (.month, 6)
        case .year: (component, stride) = (.year, 1)
        }
        guard let latestEnd = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)),
              let anchorEnd = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: min(anchor, now))),
              let end = calendar.date(byAdding: component, value: page * stride, to: anchorEnd),
              let start = calendar.date(byAdding: component, value: (page - 1) * stride, to: anchorEnd),
              let previousStart = calendar.date(byAdding: component, value: (page - 2) * stride, to: anchorEnd),
              previousStart < start, start < min(end, latestEnd) else { return nil }
        self.period = period
        self.current = start..<min(end, latestEnd)
        self.previous = previousStart..<start
    }

    var label: String {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("yMMMd")
        let start = formatter.string(from: current.lowerBound)
        guard period != .day else { return start }
        return start + " – " + formatter.string(from: current.upperBound.addingTimeInterval(-1))
    }

    var basis: String {
        switch period.aggregationUnit {
        case .hour: String(localized: "Hourly totals")
        case .weekOfYear: String(localized: "Weekly totals")
        case .month: String(localized: "Monthly totals")
        default: String(localized: "Daily totals")
        }
    }
}

enum WorkoutPeriodHistoryMetric: String, CaseIterable, Identifiable {
    case duration, sessions, calories, distance, volume

    var id: Self { self }

    static func initial(for record: ExerciseRecord, activity: WorkoutActivityType) -> Self {
        let resolved = activity == .other ? ExerciseListItem.manualActivityType(
            for: record,
            definition: record.exerciseDefinitionID.flatMap { ExerciseLibraryService.shared.exercise(byID: $0) }
        ) : activity

        if resolved == .other || resolved == .mixedCardio {
            let observation = WorkoutPeriodHistoryObservation(record: record)
            if resolved == .other, observation.volume != nil { return .volume }
            if observation.distance != nil { return .distance }
        }

        return initial(for: resolved, duration: record.duration)
    }

    static func initial(for activity: WorkoutActivityType, duration: TimeInterval) -> Self {
        if activity.isDistanceBased { return .distance }
        if activity.category == .strength { return .volume }
        return duration > 0 ? .duration : .sessions
    }

    var title: String {
        switch self {
        case .duration: String(localized: "Duration")
        case .sessions: String(localized: "Sessions")
        case .calories: String(localized: "Calories")
        case .distance: String(localized: "Distance")
        case .volume: String(localized: "Volume")
        }
    }

    func unit(weightUnit: WeightUnit) -> String {
        switch self {
        case .duration: String(localized: "min")
        case .sessions: ""
        case .calories: "kcal"
        case .distance: "km"
        case .volume: weightUnit.displayName
        }
    }
}

struct WorkoutPeriodHistoryObservation {
    let date: Date
    let duration: Double?
    let calories: Double?
    let distance: Double?
    let volume: Double?
    let isLocal: Bool

    init(record: ExerciseRecord) {
        let sets = record.completedSets
        let setDuration = sets.compactMap(\.duration).filter { $0.isFinite && $0 > 0 }.reduce(0, +)
        let setDistance = sets.compactMap(\.distance).filter { $0.isFinite && $0 > 0 }.reduce(0, +)
        let fallbackDistance = record.distance.flatMap { $0.isFinite && $0 > 0 ? ($0 <= 500 ? $0 : $0 / 1_000) : nil }
        date = record.date
        duration = Self.positive(record.duration).map { $0 / 60 } ?? Self.positive(setDuration).map { $0 / 60 }
        calories = Self.positive(record.bestCalories)
        distance = Self.positive(setDistance) ?? fallbackDistance
        volume = sets.trainingVolume()
        isLocal = true
    }

    init(workout: WorkoutSummary) {
        date = workout.date
        duration = Self.positive(workout.duration).map { $0 / 60 }
        calories = Self.positive(workout.calories)
        distance = Self.positive(workout.distance).map { $0 / 1_000 }
        volume = workout.strengthArchive?.displaySets().trainingVolume()
        isLocal = false
    }

    private static func positive(_ value: Double?) -> Double? {
        guard let value, value.isFinite, value > 0 else { return nil }
        return value
    }

    func value(for metric: WorkoutPeriodHistoryMetric, weightUnit: WeightUnit) -> Double? {
        switch metric {
        case .duration: duration
        case .sessions: 1
        case .calories: calories
        case .distance: distance
        case .volume: volume.map { weightUnit.fromKg($0) }
        }
    }
}

enum WorkoutPeriodHistoryData {
    static func observations(
        scope: WorkoutPeriodHistoryScope, records: [ExerciseRecord], workouts: [WorkoutSummary], tombstones: Set<String>
    ) -> [WorkoutPeriodHistoryObservation] {
        let matchingRecords = records.filter {
            scope.matches($0) && !tombstones.contains("record-\($0.id.uuidString)")
                && !($0.healthKitWorkoutID.map(tombstones.contains) ?? false)
        }
        let linkedWorkoutIDs = Set(matchingRecords.compactMap(\.healthKitWorkoutID))
        let matchingWorkouts = workouts.filter {
            (scope.matches($0) || (scope.activityType == nil && linkedWorkoutIDs.contains($0.id)))
                && !tombstones.contains($0.id)
                && !($0.strengthArchive.map { tombstones.contains("record-\($0.recordID.uuidString)") } ?? false)
        }
        let local = matchingWorkouts.localRecordsForDisplay(
            against: matchingRecords, tombstonedIDs: tombstones, knownActivityType: scope.activityType
        )
        let included = Set(local.map(\.id))
        let importedIDs = Set(matchingWorkouts.map(\.id))
        let archiveRecordIDs = Set(matchingWorkouts.compactMap { $0.strengthArchive?.recordID })
        // Preserve manually recorded legacy sessions even when they lack structured sets.
        let legacy = matchingRecords.filter { record in
            guard !included.contains(record.id), !archiveRecordIDs.contains(record.id), record.hasMeaningfulContent,
                  record.healthKitWorkoutID.map({ !importedIDs.contains($0) }) ?? true else { return false }
            let type = scope.activityType ?? ExerciseListItem.manualActivityType(
                for: record, definition: record.exerciseDefinitionID.flatMap { ExerciseLibraryService.shared.exercise(byID: $0) }
            )
            // The shared cardio fallback already defers to a richer linked or nearby HealthKit session.
            switch type.category {
            case .cardio, .dance, .water, .winter, .outdoor, .multiSport, .sports, .combat: return false
            default: return true
            }
        }
        let localRecords = local + legacy
        let localIDs = Set(localRecords.map(\.id))
        let external = matchingWorkouts.filter {
            $0.strengthArchive.map { !localIDs.contains($0.recordID) } ?? true
        }.filteringAppDuplicates(
            against: localRecords, tombstonedIDs: tombstones, knownActivityType: scope.activityType
        )
        var seenArchivedRecordIDs = Set<UUID>()
        let uniqueExternal = external.sorted { $0.id < $1.id }.filter { workout in
            guard let archive = workout.strengthArchive else { return true }
            return seenArchivedRecordIDs.insert(archive.recordID).inserted
        }
        return localRecords.map(WorkoutPeriodHistoryObservation.init(record:))
            + uniqueExternal.map(WorkoutPeriodHistoryObservation.init(workout:))
    }

    static func snapshot(
        title: String, window: WorkoutPeriodHistoryWindow, observations: [WorkoutPeriodHistoryObservation],
        metric: WorkoutPeriodHistoryMetric, weightUnit: WeightUnit, incomplete: Bool,
        now: Date = .now, calendar: Calendar = .current
    ) -> PeriodShareSnapshot? {
        let selected = observations.filter { window.current.contains($0.date) }
        let dated = selected.compactMap { observation -> ChartDataPoint? in
            guard let value = observation.value(for: metric, weightUnit: weightUnit), value.isFinite,
                  let bucket = calendar.dateInterval(of: window.period.aggregationUnit, for: observation.date)?.start else { return nil }
            return ChartDataPoint(date: max(bucket, window.current.lowerBound), value: value)
        }
        let grouped = Dictionary(grouping: dated, by: \.date)
        let points = grouped.map { date, values in
            ChartDataPoint(date: date, value: values.reduce(0) { $0 + $1.value })
        }.sorted { $0.date < $1.date }
        guard !points.isEmpty else { return nil }

        let total = points.reduce(0) { $0 + $1.value }
        let previous = observations.filter { window.previous.contains($0.date) }
            .compactMap { $0.value(for: metric, weightUnit: weightUnit) }
            .filter(\.isFinite)
        let previousCount = observations.filter { window.previous.contains($0.date) }.count
        let comparison = !incomplete && window.current.upperBound <= now
            && dated.count == selected.count && previous.count == previousCount && !previous.isEmpty
            ? ActivityDailyHistoryShare.changeLabel(current: total, previous: previous.reduce(0, +))
            : nil
        let fraction = metric == .sessions ? 0 : 1
        let facts = [
            HeroShareSnapshot.Fact(title: String(localized: "Average"), value: (total / Double(points.count)).formattedWithSeparator(fractionDigits: fraction)),
            HeroShareSnapshot.Fact(title: String(localized: "Min"), value: (points.map(\.value).min() ?? 0).formattedWithSeparator(fractionDigits: fraction)),
            HeroShareSnapshot.Fact(title: String(localized: "Max"), value: (points.map(\.value).max() ?? 0).formattedWithSeparator(fractionDigits: fraction))
        ]
        let sources = Set(selected.filter { $0.value(for: metric, weightUnit: weightUnit) != nil }.map(\.isLocal))
        let source = sources.count > 1 ? "DUNE · " + String(localized: "Apple Health")
            : sources.contains(true) ? "DUNE" : String(localized: "Apple Health")
        return PeriodShareSnapshot(
            title: title + " · " + metric.title, rangeLabel: window.label, basis: window.basis,
            primaryLabel: String(localized: "Total"), primaryValue: total.formattedWithSeparator(fractionDigits: fraction),
            unit: metric.unit(weightUnit: weightUnit), start: window.current.lowerBound, end: window.current.upperBound,
            series: [.init(label: metric.title, kind: .bar, points: points, category: .exercise)],
            facts: facts, comparison: comparison, source: source,
            notice: incomplete ? String(localized: "Some workout data could not be loaded.") : nil, preset: .train
        )
    }
}

/// Present the period history directly beneath the selected workout's session header.
struct WorkoutPeriodHistoryCard: View {
    let scope: WorkoutPeriodHistoryScope
    let title: String
    let referenceDate: Date
    var initialWorkout: WorkoutSummary? = nil

    @State private var period: TimePeriod = .week
    @State private var page = 0
    @State private var metric: WorkoutPeriodHistoryMetric

    init(scope: WorkoutPeriodHistoryScope, title: String, referenceDate: Date,
         initialWorkout: WorkoutSummary? = nil, initialMetric: WorkoutPeriodHistoryMetric = .duration) {
        self.scope = scope
        self.title = title
        self.referenceDate = referenceDate
        self.initialWorkout = initialWorkout
        _metric = State(initialValue: initialMetric)
    }

    private var metrics: [WorkoutPeriodHistoryMetric] {
        var options: [WorkoutPeriodHistoryMetric] = [.duration, .sessions, .calories]
        if let activity = scope.activityType {
            if activity.isDistanceBased || activity.category == .cardio { options.append(.distance) }
            if activity.category == .strength { options.append(.volume) }
        } else {
            options += [.distance, .volume]
        }
        return options
    }

    var body: some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Text("History")
                    .font(.headline)
                Picker("Period", selection: $period) {
                    ForEach(TimePeriod.allCases, id: \.self) { value in
                        Text(value.displayName).tag(value)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("workout-period-picker")
                .onChange(of: period) { page = 0 }

                if let window = WorkoutPeriodHistoryWindow(period: period, anchor: referenceDate, page: page) {
                    HStack {
                        Button { page -= 1 } label: {
                            Image(systemName: "chevron.left").frame(minWidth: 44, minHeight: 44)
                        }
                        .accessibilityLabel("Previous period")
                        .accessibilityIdentifier("workout-period-previous")
                        Text(verbatim: window.label)
                            .font(.subheadline.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .accessibilityIdentifier("workout-period-range")
                        Button { page += 1 } label: {
                            Image(systemName: "chevron.right").frame(minWidth: 44, minHeight: 44)
                        }
                        .accessibilityLabel("Next period")
                        .accessibilityIdentifier("workout-period-next")
                        .disabled(window.current.upperBound > .now)
                    }

                    Picker("Metric", selection: $metric) {
                        ForEach(metrics) { value in
                            Text(verbatim: value.title).tag(value)
                        }
                    }
                    .tint(DS.Color.activity)
                    .accessibilityIdentifier("workout-period-metric")
                    WorkoutPeriodHistoryContent(
                        scope: scope, title: scope.activityType?.displayName ?? title, window: window, metric: metric, initialWorkout: initialWorkout
                    )
                    .id(window)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("workout-period-history")
    }
}

private struct WorkoutPeriodHistoryContent: View {
    let scope: WorkoutPeriodHistoryScope
    let title: String
    let window: WorkoutPeriodHistoryWindow
    let metric: WorkoutPeriodHistoryMetric
    let initialWorkout: WorkoutSummary?

    @Query private var records: [ExerciseRecord]
    @State private var workouts: [WorkoutSummary] = []
    @State private var isLoading = true
    @State private var loadFailed = false
    @State private var retry = 0
    @Environment(\.appTheme) private var theme
    @AppStorage(WeightUnit.storageKey) private var weightUnitRaw = WeightUnit.kg.rawValue

    init(scope: WorkoutPeriodHistoryScope, title: String, window: WorkoutPeriodHistoryWindow,
         metric: WorkoutPeriodHistoryMetric, initialWorkout: WorkoutSummary?) {
        self.scope = scope
        self.title = title
        self.window = window
        self.metric = metric
        self.initialWorkout = initialWorkout
        let start = window.previous.lowerBound
        let end = window.current.upperBound
        _records = Query(filter: #Predicate<ExerciseRecord> { $0.date >= start && $0.date < end })
    }

    private var snapshot: PeriodShareSnapshot? {
        let observations = WorkoutPeriodHistoryData.observations(
            scope: scope, records: records, workouts: workouts, tombstones: DeletedWorkoutTombstoneStore.shared.tombstonedIDs
        )
        return WorkoutPeriodHistoryData.snapshot(
            title: title, window: window, observations: observations, metric: metric,
            weightUnit: WeightUnit(rawValue: weightUnitRaw) ?? .kg, incomplete: loadFailed
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            if isLoading {
                ProgressView().frame(maxWidth: .infinity, minHeight: 180)
            } else {
                if let snapshot {
                    Text(verbatim: snapshot.basis).font(.caption).foregroundStyle(.secondary)
                    PeriodShareChart(snapshot: snapshot, colors: [theme.metricActivity], ink: .primary, ground: .clear)
                        .frame(height: 180)
                        .accessibilityLabel("History")
                        .accessibilityValue(snapshot.rangeLabel + ", " + snapshot.primaryValue)
                        .accessibilityIdentifier("workout-period-plot")
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Text(verbatim: snapshot.primaryLabel).font(.caption).foregroundStyle(.secondary)
                        Text(verbatim: snapshot.primaryValue + (snapshot.unit.isEmpty ? "" : " " + snapshot.unit))
                            .font(.title2.bold().monospacedDigit())
                            .accessibilityIdentifier("workout-period-total")
                    }
                    HStack(spacing: DS.Spacing.md) {
                        ForEach(snapshot.facts, id: \.title) { fact in
                            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                                Text(verbatim: fact.title).font(.caption).foregroundStyle(.secondary)
                                Text(verbatim: fact.value).font(.subheadline.weight(.semibold).monospacedDigit())
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    if let comparison = snapshot.comparison {
                        Text(verbatim: comparison).font(.caption).foregroundStyle(.secondary)
                    }
                    if let notice = snapshot.notice {
                        Text(verbatim: notice).font(.caption).foregroundStyle(.secondary)
                    }
                    PeriodShareFooter(snapshot: snapshot, tint: theme.metricActivity)
                } else if !loadFailed {
                    ContentUnavailableView("No Data", systemImage: "chart.bar")
                }
                if loadFailed {
                    if snapshot == nil { Text("Could not load workout data").font(.caption).foregroundStyle(.secondary) }
                    Button("Retry") { retry += 1 }
                        .accessibilityIdentifier("workout-period-retry")
                }
            }
        }
        .task(id: retry) { await loadWorkouts() }
    }

    private func loadWorkouts() async {
        isLoading = true
        loadFailed = false
        if case .manualType = scope, initialWorkout == nil,
           !records.contains(where: { scope.matches($0) && $0.healthKitWorkoutID?.isEmpty == false }) {
            workouts = []
            isLoading = false
            return
        }
        do {
            let fetched = try await WorkoutQueryService(manager: .shared).fetchWorkouts(
                start: window.previous.lowerBound, end: min(window.current.upperBound, .now)
            )
            guard !Task.isCancelled else { return }
            workouts = fetched
        } catch {
            guard !Task.isCancelled else { return }
            loadFailed = true
            if let initialWorkout,
               (window.previous.lowerBound..<window.current.upperBound).contains(initialWorkout.date) {
                workouts = [initialWorkout]
            } else {
                workouts = []
            }
        }
        isLoading = false
    }
}
