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
    @State private var loadFailed = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var entries: [ExerciseListItem] {
        var available = workouts
        if let initialWorkout, !available.contains(where: { $0.id == initialWorkout.id }) {
            available.append(initialWorkout)
        }
        let tombstoned = DeletedWorkoutTombstoneStore.shared.tombstonedIDs
        let runningRecords = records.filter { record in
            ExerciseListItem.fromManualRecord(record, library: ExerciseLibraryService.shared).activityType == .running
        }
        let local = available.localRecordsForDisplay(against: runningRecords, tombstonedIDs: tombstoned)
        let external = available.filteringAppDuplicates(
            against: runningRecords.filter(\.hasSetData), tombstonedIDs: tombstoned
        )
        let manual = local.map { ExerciseListItem.fromManualRecord($0, library: ExerciseLibraryService.shared) }
        return (external.map(ExerciseListItem.fromWorkoutSummary) + manual)
            .sorted { $0.date > $1.date }
    }

    var body: some View {
        let sessions = entries
        let recordByID = Dictionary(records.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { _, latest in latest })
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
                            Button("Retry") { Task { await load() } }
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
                            if let workout = session.workoutSummary {
                                HealthKitWorkoutDetailView(workout: workout, showHistoryLink: false)
                            } else if let record = recordByID[session.id] {
                                ExerciseSessionDetailView(record: record, activityType: .running,
                                                          displayName: session.displayName, showHistoryLink: false)
                            }
                        } label: {
                            sessionRow(session, record: recordByID[session.id])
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
        .accessibilityIdentifier("running-history-screen")
        .englishNavigationTitle("Running History")
        .navigationBarTitleDisplayMode(.inline)
        .background { DetailWaveBackground() }
        .task { await load() }
        .refreshable { if !isLoading { await load() } }
    }

    private func summary(_ sessions: [ExerciseListItem]) -> some View {
        let distances = sessions.compactMap(distanceKm)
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

    private func sessionRow(_ session: ExerciseListItem, record: ExerciseRecord?) -> some View {
        let distance = distanceKm(session)
        let pace = session.averagePace ?? record?.averagePaceSecondsPerKm
            ?? distance.flatMap { session.duration > 0 ? session.duration / $0 : nil }
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: DS.Spacing.md))
        return InlineCard {
            layout {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text(session.displayName)
                        .font(.subheadline.weight(.semibold))
                    Text(session.date, format: .dateTime.year().month().day().hour().minute())
                        .font(.caption)
                        .foregroundStyle(DS.Color.textSecondary)
                    if session.duration.isFinite, (0...31_622_400).contains(session.duration), session.duration > 0 {
                        Text(Duration.seconds(session.duration), format: .time(pattern: .hourMinuteSecond))
                            .font(.subheadline)
                            .foregroundStyle(DS.Color.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: DS.Spacing.xs) {
                    if let distance {
                        Text(distanceText(distance))
                            .font(.headline.monospacedDigit())
                    }
                    if let pace, pace.isFinite, pace > 0, pace < 86_400 {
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

    private func distanceKm(_ session: ExerciseListItem) -> Double? {
        guard let distance = session.distance, distance.isFinite, distance > 0 else { return nil }
        // Legacy local records use either kilometers or meters; HealthKit always uses meters.
        return session.source == .healthKit || distance > 500 ? distance / 1_000 : distance
    }

    private func distanceText(_ distance: Double) -> String {
        "\(distance.formattedWithSeparator(fractionDigits: 2)) km"
    }

    private func load() async {
        isLoading = true
        loadFailed = false
        defer { isLoading = false }
        do {
            let fetched = try await WorkoutQueryService(manager: .shared).fetchRunningWorkouts()
            guard !Task.isCancelled else { return }
            workouts = fetched
        } catch {
            guard !Task.isCancelled else { return }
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
