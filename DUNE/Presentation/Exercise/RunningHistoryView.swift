import SwiftUI
import SwiftData
import OSLog

/// All available running sessions from Apple Health and DUNE, with the same
/// linked-record precedence as the Exercise list.
struct RunningHistoryView: View {
    var initialWorkout: WorkoutSummary? = nil
    @Query(sort: \ExerciseRecord.date, order: .reverse) private var records: [ExerciseRecord]
    @State private var workouts: [WorkoutSummary] = []
    @State private var isLoading = true
    @State private var hasLoadedSuccessfully = false
    @State private var loadFailed = false
    @State private var activeLoadID: UUID?
    @State private var retryRevision = 0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private struct Session: Identifiable {
        let item: ExerciseListItem
        let record: ExerciseRecord?
        let distanceKm: Double?
        let duration: TimeInterval?
        let pace: Double?

        var id: String { item.id }

        init(item: ExerciseListItem, record: ExerciseRecord?) {
            self.item = item
            self.record = record
            let sets = item.source == .manual ? item.completedSets : nil
            let localDistance = { () -> Double? in
                let completed = sets ?? record?.completedSets ?? []
                let distance = completed.compactMap(\.distance).filter { $0.isFinite && $0 > 0 }.reduce(0, +)
                if distance.isFinite, distance > 0 { return distance }
                guard let raw = record?.distance, raw.isFinite, raw > 0 else { return nil }
                return raw <= 500 ? raw : raw / 1_000
            }
            if item.source == .healthKit, let distance = item.distance, distance.isFinite, distance > 0 {
                distanceKm = distance / 1_000
            } else {
                distanceKm = localDistance()
            }

            if item.duration.isFinite, item.duration > 0, item.duration <= 31_622_400 {
                duration = item.duration
            } else if let recorded = record?.duration, recorded.isFinite, recorded > 0, recorded <= 31_622_400 {
                duration = recorded
            } else {
                let completed = sets ?? record?.completedSets ?? []
                let total = completed.compactMap(\.duration).filter { $0.isFinite && $0 > 0 }.reduce(0, +)
                duration = total > 0 && total <= 31_622_400 ? total : nil
            }
            let resolvedDistance = distanceKm
            let resolvedDuration = duration
            let candidates = [item.averagePace, record?.averagePaceSecondsPerKm,
                              resolvedDuration.flatMap { time in resolvedDistance.map { time / $0 } }]
            pace = candidates.compactMap { $0 }.first { $0.isFinite && $0 > 0 && $0 < 86_400 }
        }
    }

    private var entries: [Session] {
        var available = workouts
        if !hasLoadedSuccessfully, let initialWorkout, !available.contains(where: { $0.id == initialWorkout.id }) {
            available.append(initialWorkout)
        }
        let tombstoned = DeletedWorkoutTombstoneStore.shared.tombstonedIDs
        let library = ExerciseLibraryService.shared
        let runningRecords = records.filter { record in
            let definition = record.exerciseDefinitionID.flatMap { library.exercise(byID: $0) }
            return ExerciseListItem.manualActivityType(for: record, definition: definition) == .running
        }
        let local = available.localRecordsForDisplay(against: runningRecords, tombstonedIDs: tombstoned,
                                                    knownActivityType: .running)
        let external = available.filteringAppDuplicates(
            against: runningRecords.filter(\.hasSetData), tombstonedIDs: tombstoned, knownActivityType: .running
        )
        let linked = Dictionary(grouping: runningRecords.filter { $0.healthKitWorkoutID?.isEmpty == false }) {
            $0.healthKitWorkoutID ?? ""
        }
        let manual = local.map { Session(item: .fromManualRecord($0, library: library), record: $0) }
        let imported = external.map { workout in
            let matching = linked[workout.id] ?? []
            return Session(item: .fromWorkoutSummary(workout), record: matching.count == 1 ? matching.first : nil)
        }
        return (imported + manual).sorted { $0.item.date > $1.item.date }
    }

    var body: some View {
        let sessions = entries
        ScrollView {
            LazyVStack(alignment: .leading, spacing: DS.Spacing.md) {
                if isLoading {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                } else if loadFailed {
                    InlineCard {
                        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                            Text("Could not load workout data")
                                .font(.subheadline)
                            Button("Retry") { retryRevision += 1 }
                                .accessibilityIdentifier("running-history-retry")
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                if !sessions.isEmpty {
                    if !isLoading && !loadFailed { summary(sessions) }
                    Text("Session History")
                        .font(.headline)
                    ForEach(sessions) { session in
                        NavigationLink {
                            if let workout = session.item.workoutSummary {
                                HealthKitWorkoutDetailView(workout: workout, showHistoryLink: false)
                            } else if let record = session.record {
                                ExerciseSessionDetailView(record: record, activityType: .running,
                                                          displayName: session.item.displayName, showHistoryLink: false)
                            }
                        } label: {
                            sessionRow(session)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("running-history-row-\(session.id)")
                    }
                } else if !isLoading && !loadFailed {
                    ContentUnavailableView("No data yet", systemImage: "figure.run")
                }
            }
            .padding(.horizontal, DS.Spacing.lg)
            .padding(.bottom, DS.Spacing.xxl)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .accessibilityIdentifier("running-history-screen")
        .englishNavigationTitle("Running History")
        .navigationBarTitleDisplayMode(.inline)
        .background { DetailWaveBackground() }
        .task(id: retryRevision) { await load() }
        .refreshable { if !isLoading { await load() } }
    }

    private func summary(_ sessions: [Session]) -> some View {
        let distances = sessions.compactMap(\.distanceKm)
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.md))
            : AnyLayout(HStackLayout(alignment: .top, spacing: DS.Spacing.lg))
        return InlineCard {
            layout {
                stat("Sessions", value: sessions.count.formattedWithSeparator)
                    .accessibilityIdentifier("running-history-session-count")
                if !distances.isEmpty {
                    stat("Total Distance", value: distanceText(distances.reduce(0, +)))
                        .accessibilityIdentifier("running-history-total-distance")
                }
            }
        }
    }

    private func stat(_ title: LocalizedStringKey, value: String) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text(title)
                .font(.caption)
                .foregroundStyle(DS.Color.textSecondary)
            Text(value)
                .font(.title3.weight(.semibold).monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func sessionRow(_ session: Session) -> some View {
        let item = session.item
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: DS.Spacing.md))
        return InlineCard {
            layout {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text(item.displayName)
                        .font(.subheadline.weight(.semibold))
                    Text(item.date, format: .dateTime.year().month().day().hour().minute())
                        .font(.caption)
                        .foregroundStyle(DS.Color.textSecondary)
                    if let duration = session.duration {
                        Text(Duration.seconds(duration), format: .time(pattern: .hourMinuteSecond))
                            .font(.subheadline)
                            .foregroundStyle(DS.Color.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: DS.Spacing.xs) {
                    if let distance = session.distanceKm {
                        Text(distanceText(distance))
                            .font(.headline.monospacedDigit())
                    }
                    if let pace = session.pace {
                        let seconds = Int(pace)
                        Text(verbatim: "\(seconds / 60):\(String(format: "%02d", seconds % 60)) /km")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(DS.Color.textSecondary)
                    }
                }
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
    }

    private func distanceText(_ distance: Double) -> String {
        "\(distance.formattedWithSeparator(fractionDigits: 2)) km"
    }

    private func load() async {
        let loadID = UUID()
        activeLoadID = loadID
        isLoading = true
        loadFailed = false
        defer { if activeLoadID == loadID { isLoading = false } }
        do {
            let fetched = try await WorkoutQueryService(manager: .shared).fetchRunningWorkouts()
            guard !Task.isCancelled, activeLoadID == loadID else { return }
            workouts = fetched
            hasLoadedSuccessfully = true
        } catch {
            guard !Task.isCancelled, activeLoadID == loadID else { return }
            loadFailed = true
            AppLogger.ui.error("Running history load failed: \(error.localizedDescription)")
        }
    }
}

struct AllSessionsLinkLabel: View {
    var body: some View {
        HStack {
            Label("View All Sessions", systemImage: "clock.arrow.circlepath")
                .font(.subheadline)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(DS.Spacing.md)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.sm))
        .contentShape(Rectangle())
    }
}
