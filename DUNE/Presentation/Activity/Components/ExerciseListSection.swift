import SwiftUI

/// Set-backed records that take precedence over matching HealthKit summaries.
/// Set-free cardio fallback rows are selected separately by `localRecordsForDisplay`.
func recentListDedupRecords(from records: [ExerciseRecord]) -> [ExerciseRecord] {
    records.filter(\.hasSetData)
}

/// Compact list of recent workouts with "See All" link.
/// Merges manual records and HealthKit workouts into a unified, date-sorted list
/// using ExerciseListItem and UnifiedWorkoutRow.
struct ExerciseListSection: View {
    let workouts: [WorkoutSummary]
    let exerciseRecords: [ExerciseRecord]
    let limit: Int
    let tombstonedIDs: Set<String>
    let showsSeeAllButton: Bool
    let rewardEvents: [WorkoutRewardEvent]
    let rowStyle: UnifiedWorkoutRow.Style
    let preferLocalMetricRecords: Bool
    let groupsByDate: Bool
    @Environment(\.calendar) private var calendar
    @State private var isShowingExerciseView = false
    @State private var showsEarlierWorkouts = false

    private let exerciseLibrary: ExerciseLibraryQuerying

    init(
        workouts: [WorkoutSummary],
        exerciseRecords: [ExerciseRecord] = [],
        limit: Int = 2,
        tombstonedIDs: Set<String> = [],
        showsSeeAllButton: Bool = true,
        rewardEvents: [WorkoutRewardEvent] = [],
        rowStyle: UnifiedWorkoutRow.Style = .compact,
        preferLocalMetricRecords: Bool = false,
        groupsByDate: Bool = false,
        exerciseLibrary: ExerciseLibraryQuerying = ExerciseLibraryService.shared
    ) {
        self.workouts = workouts
        self.exerciseRecords = exerciseRecords
        self.limit = limit
        self.tombstonedIDs = tombstonedIDs
        self.showsSeeAllButton = showsSeeAllButton
        self.rewardEvents = rewardEvents
        self.rowStyle = rowStyle
        self.preferLocalMetricRecords = preferLocalMetricRecords
        self.groupsByDate = groupsByDate
        self.exerciseLibrary = exerciseLibrary
    }

    private var builtContent: (items: [ExerciseListItem], recordsByID: [UUID: ExerciseRecord]) {
        buildItemsAndIndex()
    }

    var body: some View {
        let content = builtContent

        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            if showsSeeAllButton {
                HStack {
                    Spacer()

                    Button {
                        isShowingExerciseView = true
                    } label: {
                        HStack(spacing: DS.Spacing.xxs) {
                            Text("See All")
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                        }
                        .font(.caption)
                        .foregroundStyle(DS.Color.activity)
                        .padding(.vertical, 6)
                        .padding(.horizontal, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .accessibilityIdentifier("activity-recent-seeall")
                }
            }

            workoutRows(content.items.prefix(max(limit, 0)), recordsByID: content.recordsByID)

            if content.items.count > max(limit, 0) {
                DisclosureGroup(isExpanded: $showsEarlierWorkouts) {
                    workoutRows(content.items.dropFirst(max(limit, 0)).prefix(3), recordsByID: content.recordsByID)
                } label: {
                    Text("Earlier Workouts")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DS.Color.activity)
                }
                .accessibilityIdentifier("activity-recent-earlier")
            }

            if content.items.isEmpty {
                InlineCard {
                    HStack {
                        Image(systemName: "figure.run")
                            .foregroundStyle(DS.Color.textSecondary)
                        Text("No recent workouts")
                            .font(.subheadline)
                            .foregroundStyle(DS.Color.textSecondary)
                        Spacer()
                    }
                }
            }
        }
        .navigationDestination(isPresented: $isShowingExerciseView) {
            ExerciseView()
        }
    }

    @ViewBuilder
    private func workoutRows(_ items: ArraySlice<ExerciseListItem>, recordsByID: [UUID: ExerciseRecord]) -> some View {
        if groupsByDate {
            let groups = Dictionary(grouping: items) { calendar.startOfDay(for: $0.date) }
            ForEach(groups.keys.sorted(by: >), id: \.self) { day in
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text(day, format: .dateTime.year().month(.abbreviated).day())
                        .font(.subheadline.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    StandardCard(padding: DS.Spacing.sm) {
                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                            ForEach(groups[day, default: []]) { item in
                                workoutLink(for: item, recordsByID: recordsByID)
                            }
                        }
                    }
                }
            }
        } else {
            ForEach(items) { item in
                workoutLink(for: item, recordsByID: recordsByID)
            }
        }
    }

    // MARK: - Navigation

    private func workoutLink(
        for item: ExerciseListItem,
        recordsByID: [UUID: ExerciseRecord]
    ) -> some View {
        NavigationLink {
            destination(for: item, recordsByID: recordsByID)
        } label: {
            UnifiedWorkoutRow(
                item: item,
                style: rowStyle,
                rewardEvents: item.matchingRewardEvents(in: rewardEvents)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("activity-recent-workout-\(item.id)")
    }

    @ViewBuilder
    private func destination(
        for item: ExerciseListItem,
        recordsByID: [UUID: ExerciseRecord]
    ) -> some View {
        if item.source == .manual, let record = findRecord(for: item, recordsByID: recordsByID) {
            ExerciseSessionDetailView(
                record: record,
                activityType: item.activityType,
                displayName: item.displayName,
                equipment: item.equipment
            )
        } else if item.source == .healthKit, let summary = item.workoutSummary {
            HealthKitWorkoutDetailView(workout: summary)
        } else {
            ContentUnavailableView(
                "Workout Not Found",
                systemImage: "exclamationmark.triangle",
                description: Text("This record may have been deleted.")
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { DetailWaveBackground() }
        }
    }

    // MARK: - Build Items + Index Atomically

    func buildItemsAndIndex() -> (items: [ExerciseListItem], recordsByID: [UUID: ExerciseRecord]) {
        let defaultLocalRecords = workouts.localRecordsForDisplay(
            against: exerciseRecords,
            tombstonedIDs: tombstonedIDs
        )
        let richLocalRecords = preferLocalMetricRecords ? exerciseRecords.filter {
            $0.cardioMachineLevelAverage != nil || !$0.cardioMachineLevelChanges.isEmpty
        } : []
        let localRecords = Array(Dictionary(
            (defaultLocalRecords + richLocalRecords).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        ).values)
        let setRecords = preferLocalMetricRecords ? localRecords : recentListDedupRecords(from: localRecords)
        let externalWorkouts = workouts.filteringAppDuplicates(
            against: setRecords,
            tombstonedIDs: tombstonedIDs
        )

        var result: [ExerciseListItem] = []
        result.reserveCapacity(externalWorkouts.count + exerciseRecords.count)

        // HealthKit workouts
        for workout in externalWorkouts {
            result.append(.fromWorkoutSummary(workout))
        }

        // Set-backed records and cardio fallback rows without a visible HealthKit match.
        for record in localRecords {
            result.append(.fromManualRecord(record, library: exerciseLibrary))
        }

        let sorted = result.sorted { $0.date > $1.date }

        // Build the destination index for every rendered local row.
        let index = Dictionary(
            localRecords.map { ($0.id, $0) },
            uniquingKeysWith: { existing, _ in existing }
        )

        return (sorted, index)
    }

    // MARK: - Helpers

    private func findRecord(
        for item: ExerciseListItem,
        recordsByID: [UUID: ExerciseRecord]
    ) -> ExerciseRecord? {
        guard let uuid = UUID(uuidString: item.id) else { return nil }
        return recordsByID[uuid]
    }
}
