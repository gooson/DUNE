import SwiftData
import SwiftUI

struct WatchRecentWorkoutsView: View {
    @Query(sort: \ExerciseRecord.date, order: .reverse) private var records: [ExerciseRecord]

    var body: some View {
        List {
            if records.isEmpty {
                Text("No saved workouts yet")
                    .foregroundStyle(.secondary)
            }
            ForEach(records.prefix(30)) { record in
                NavigationLink(value: WatchRoute.workoutRecord(record.id)) {
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Text(record.exerciseType)
                        Text(record.date.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("watch-recent-record-\(record.id.uuidString)")
            }
        }
        .navigationTitle("Recent Workouts")
        .accessibilityIdentifier("watch-recent-workouts")
    }
}

struct WatchWorkoutRecordView: View {
    let recordID: UUID
    @Query private var records: [ExerciseRecord]
    @State private var averageHeartRate: Int?

    private var record: ExerciseRecord? { records.first { $0.id == recordID } }

    var body: some View {
        List {
            if let record {
                Section(record.exerciseType) {
                    LabeledContent("Duration", value: Duration.seconds(record.duration).formatted(.time(pattern: .hourMinuteSecond)))
                    if let calories = record.bestCalories {
                        LabeledContent("Calories", value: "\(Int(calories)) kcal")
                    }
                    if let averageHeartRate {
                        LabeledContent("Avg heart rate", value: "\(averageHeartRate) bpm")
                    }
                    if let distance = record.distance, distance > 0 {
                        LabeledContent("Distance", value: "\(distance.formatted(.number.precision(.fractionLength(2)))) km")
                    }
                    if let pace = record.averagePaceSecondsPerKm, pace > 0 {
                        LabeledContent("Avg pace", value: Duration.seconds(pace).formatted(.time(pattern: .minuteSecond)))
                    }
                    if let floors = record.floorsAscended, floors > 0 {
                        LabeledContent("Floors", value: "\(Int(floors))")
                    }
                    if let average = record.cardioMachineLevelAverage {
                        LabeledContent("Avg level", value: average.formatted(.number.precision(.fractionLength(1))))
                    }
                    if let maximum = record.cardioMachineLevelMax {
                        LabeledContent("Max level", value: "\(maximum)")
                    }
                    if let steps = record.stepCount, steps > 0 {
                        LabeledContent("Steps", value: "\(steps)")
                    }
                }
                if !record.cardioMachineLevelChanges.isEmpty {
                    Section("Level history") {
                        ForEach(Array(record.cardioMachineLevelChanges.enumerated()), id: \.offset) { _, change in
                            LabeledContent(change.formattedElapsed, value: "Level \(change.level)")
                        }
                    }
                }
                let completedSets = (record.sets ?? []).filter(\.isCompleted).sorted { $0.setNumber < $1.setNumber }
                if !completedSets.isEmpty {
                    Section("Sets") {
                        ForEach(completedSets, id: \.id) { set in
                            HStack {
                                Text("Set \(set.setNumber)")
                                Spacer()
                                if let weight = set.weight, let reps = set.reps {
                                    Text("\(weight.formatted()) kg × \(reps)")
                                } else if let reps = set.reps {
                                    Text("\(reps) reps")
                                } else if let duration = set.duration {
                                    Text(Duration.seconds(duration).formatted(.time(pattern: .minuteSecond)))
                                }
                            }
                        }
                    }
                }
            } else {
                Text("Workout not available")
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Workout Details")
        .accessibilityIdentifier("watch-workout-record-detail")
        .task(id: record?.healthKitWorkoutID) {
            averageHeartRate = nil
            guard let id = record?.healthKitWorkoutID else { return }
            averageHeartRate = await WatchWorkoutHeartRateReader.averageBPM(for: id)
        }
    }
}

struct WatchCompletedPlanView: View {
    let entryID: UUID
    @State private var planStore = WeeklyWorkoutPlanStore.shared
    @Query private var records: [ExerciseRecord]

    private var savedRecords: [ExerciseRecord] {
        guard let entry = planStore.plan.entries.first(where: { $0.id == entryID }) else { return [] }
        let ids = Set(entry.completedRecordIDs)
        return records.filter { ids.contains($0.id) }.sorted { $0.date < $1.date }
    }

    var body: some View {
        List {
            if savedRecords.isEmpty {
                Text("Saved records are not available on this Watch yet.")
                    .foregroundStyle(.secondary)
            }
            ForEach(savedRecords) { record in
                NavigationLink(value: WatchRoute.workoutRecord(record.id)) {
                    VStack(alignment: .leading) {
                        Text(record.exerciseType)
                        Text(record.date.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Completed Workout")
        .accessibilityIdentifier("watch-completed-plan")
    }
}
