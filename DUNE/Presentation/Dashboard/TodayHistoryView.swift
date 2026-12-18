import SwiftUI
import SwiftData

struct TodayHistoryView: View {
    let day: Date
    let canReadHealth: Bool
    let scoreRefreshService: ScoreRefreshService?
    let initialHistory: TodayHistory?
    @Binding var quickRecordReceipt: LifeQuickRecordReceipt?
    let openLifeQuickRecord: (Bool) -> Void
    let returnToToday: () -> Void
    @Environment(\.calendar) private var calendar
    @Environment(\.modelContext) private var context
    @State private var history: TodayHistory?

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            ViewThatFits(in: .horizontal) {
                HStack { heading; Spacer(); todayButton }
                VStack(alignment: .leading) { heading; todayButton }
            }
            TodayLifeQuickActions(day: day, showHeading: true, receipt: $quickRecordReceipt, openLife: openLifeQuickRecord)
            if let history {
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.md) {
                        if let score = history.scores[day] {
                            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                NavigationLink {
                                    ConditionScoreDetailView(score: score, scoreRefreshService: scoreRefreshService,
                                                             initialPeriod: .day, historicalDay: day)
                                } label: {
                                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                        LabeledContent("Condition") { Text(score.score, format: .number).font(.title.bold()) }
                                        HStack {
                                            Text("Hourly snapshot")
                                            Text(score.date, format: .dateTime.hour())
                                            Spacer()
                                            Image(systemName: "chevron.forward").accessibilityHidden(true)
                                        }
                                        .font(.caption).foregroundStyle(.secondary)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("today-date-condition")
                                let snapshot = HeroShareSnapshot.condition(score)
                                HStack {
                                    Spacer(minLength: 0)
                                    HeroShareButton(snapshot: snapshot)
                                }
                            }
                        } else {
                            LabeledContent("Condition") { missing(history.scoresUnavailable) }
                                .accessibilityIdentifier("today-date-condition-missing")
                        }
                    }
                }
                TodayDailyBriefView(day: day, canReadHealth: canReadHealth, historicalSleep: historicalSleep(in: history))
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.md) {
                        Text("Workouts").font(.headline)
                        ForEach(history.localWorkouts[day] ?? []) { record in
                            NavigationLink { TodayLocalWorkoutDestination(id: record.id) } label: {
                                workoutLabel(WorkoutActivityType.localizedDisplayName(forStoredTitle: record.exerciseType) ?? record.exerciseType, date: record.date, seconds: record.duration)
                            }
                            .accessibilityIdentifier("today-date-workout-" + record.id.uuidString)
                        }
                        ForEach(history.healthWorkouts[day] ?? []) { workout in
                            NavigationLink { HealthKitWorkoutDetailView(workout: workout) } label: {
                                workoutLabel(workout.activityType.displayName, date: workout.date, seconds: workout.duration)
                            }
                            .accessibilityIdentifier("today-date-workout-" + workout.id)
                        }
                        if history.workoutsUnavailable {
                            Text("Some records could not be loaded.").foregroundStyle(.secondary)
                        } else if history.healthUnavailable {
                            Text("Health data unavailable").foregroundStyle(.secondary)
                        } else if history.localWorkouts[day] == nil && history.healthWorkouts[day] == nil {
                            Text("No record").foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .buttonStyle(.plain)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today-date-history")
        .task(id: day) {
            if let initialHistory {
                history = initialHistory
                return
            }
            guard let interval = calendar.dateInterval(of: .day, for: day) else { return }
            let value = await TodayHistory.load(interval: interval, calendar: calendar, context: context, canReadHealth: canReadHealth)
            if !Task.isCancelled { history = value }
        }
    }

    private var heading: some View {
        Text(day, format: .dateTime.year().month(.wide).day().weekday(.abbreviated))
            .font(.title2.bold()).accessibilityAddTraits(.isHeader)
    }

    private var todayButton: some View {
        Button("Return to today", action: returnToToday)
            .frame(minHeight: 44).accessibilityIdentifier("today-date-return")
    }

    private func historicalSleep(in history: TodayHistory) -> TodayHistoricalSleep {
        if let minutes = history.sleepMinutes[day] { return .recorded(minutes) }
        if history.healthUnavailable { return .noHealthAccess }
        return history.sleepUnavailable ? .readFailed : .noRecord
    }

    private func missing(_ unavailable: Bool) -> some View {
        Group {
            if unavailable { Text("Unable to load data.") } else { Text("No record") }
        }
        .foregroundStyle(.secondary)
    }

    private func duration(_ seconds: Double) -> String {
        guard seconds.isFinite, (0...31_622_400).contains(seconds) else { return "—" }
        return Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    private func workoutLabel(_ name: String, date: Date, seconds: Double) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text(name).font(.body)
                HStack {
                    Text(date, format: .dateTime.hour().minute())
                    Text(duration(seconds))
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.forward").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
        }
        .frame(minHeight: 44).contentShape(Rectangle())
    }
}

/// Resolve the live record only when its detail is opened. A deleted row is safe to open.
private struct TodayLocalWorkoutDestination: View {
    let id: UUID
    @Environment(\.modelContext) private var context
    @State private var record: ExerciseRecord?

    var body: some View {
        Group {
            if let record {
                ExerciseSessionDetailView(record: record)
            } else {
                ContentUnavailableView("Record not found", systemImage: "figure.run")
            }
        }
        .task(id: id) {
            let target = id
            var descriptor = FetchDescriptor<ExerciseRecord>(predicate: #Predicate { $0.id == target })
            descriptor.fetchLimit = 1
            record = try? context.fetch(descriptor).first
        }
    }
}
