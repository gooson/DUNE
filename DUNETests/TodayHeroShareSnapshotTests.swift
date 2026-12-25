import Foundation
import Testing
@testable import DUNE

@Suite("Today hero share snapshots")
@MainActor
struct TodayHeroShareSnapshotTests {
    private let day = Date(timeIntervalSince1970: 1_765_000_000)

    private func insight(_ focus: TodayInsight.Focus, loading: Bool = false) -> TodayInsightSnapshot {
        let evidence = TodayBriefEvidence(day: day, asOf: day.addingTimeInterval(3_600), calendar: .current,
                                          sleep: [], hrv: [], rhr: [])
        return TodayInsightSnapshot(day: day, cutoff: day, historical: false, landscape: .morning,
                                    canReadHealth: true, evidence: evidence, historicalSleep: nil,
                                    focus: focus, activityLoading: loading)
    }

    @Test("Pending workout and missing measurements have no share snapshot")
    func hidesPendingAndMissing() {
        let completion = TodayInsight.Completion(start: day, end: day.addingTimeInterval(600))
        #expect(HeroShareSnapshot.todayInsight(insight(.pending(completion))) == nil)
        #expect(HeroShareSnapshot.todayInsight(insight(.sleep)) == nil)
        #expect(HeroShareSnapshot.todayInsight(insight(.activity(.init(workouts: [], steps: nil,
                                                                          totalDuration: nil, partial: false)))) == nil)
    }

    @Test("Workout distance keeps private metadata separate from default evidence")
    func workoutDistancePrivacy() {
        let workout = TodayInsight.Workout(id: "private-id", title: "Private Run Name", start: day,
                                           end: day.addingTimeInterval(1_200), duration: nil, distance: 3_000,
                                           source: "Private Source")
        let result = HeroShareSnapshot.todayInsight(insight(.workout(workout)))
        #expect(result?.metric == .insight)
        #expect(result?.status == String(localized: "Distance"))
        #expect(result?.displayValue?.contains("Private") == false)
        #expect(result?.evidence == .facts([]))
        #expect(result?.privateName == "Private Run Name")
        #expect(result?.source == "Private Source")
        #expect(result?.hasPrivateNames == true)
        #expect(result?.hasSources == true)
    }

    @Test("Valid zero steps remain shareable; invalid counts are hidden")
    func stepBounds() {
        let zero = TodayInsight.Activity(workouts: [], steps: 0, totalDuration: nil, partial: false)
        let invalid = TodayInsight.Activity(workouts: [], steps: 200_001, totalDuration: nil, partial: false)
        #expect(HeroShareSnapshot.todayInsight(insight(.activity(zero)))?.value == 0)
        #expect(HeroShareSnapshot.todayInsight(insight(.activity(invalid))) == nil)
        #expect(HeroShareSnapshot.todayInsight(insight(.activity(zero), loading: true)) == nil)
    }

    @Test("Steps-only insight still carries observed workout rows and landscape")
    func stepsWithUntimedWorkouts() {
        let workout = TodayInsight.Workout(id: "workout", title: "Recorded Run", start: day,
                                           end: nil, duration: nil, distance: nil, source: nil)
        let activity = TodayInsight.Activity(workouts: [workout], steps: 400, totalDuration: nil, partial: true)
        let result = HeroShareSnapshot.todayInsight(insight(.activity(activity)))
        #expect(result?.insightWorkouts.count == 1)
        #expect(result?.insightWorkoutCount == 1)
        #expect(result?.insightLandscapeAsset == TodayInsightLandscape.morning.rawValue)
        #expect(result?.evidence == .facts([.init(title: String(localized: "Workouts"), value: "1")]))
    }

    @Test("Activity duration keeps observed steps and workout count")
    func activityBreakdown() {
        let workout = TodayInsight.Workout(id: "private-id", title: "Private Run", start: day,
                                           end: day.addingTimeInterval(600), duration: 600, distance: nil,
                                           source: "Private Source")
        let activity = TodayInsight.Activity(workouts: [workout], steps: 0, totalDuration: 600, partial: false)
        let result = HeroShareSnapshot.todayInsight(insight(.activity(activity)))
        #expect(result?.insightFacts == [
            .init(title: String(localized: "Workouts"), value: "1"),
            .init(title: String(localized: "Steps"), value: "0"),
        ])
        #expect(result?.insightFacts.description.contains("Private") == false)
        #expect(result?.insightWorkouts.count == 1)
        #expect(result?.insightWorkouts.first?.privateName == "Private Run")
        #expect(result?.insightWorkouts.first?.durationSeconds == 600)
        #expect(result?.insightWorkouts.first?.source == "Private Source")
        #expect(result?.insightWorkouts.first?.time == day)
        #expect(result?.hasPrivateNames == true)
        #expect(result?.hasSources == true)
        #expect(result?.hasEventTimes == true)
        #expect(result?.referenceTime == day)
    }

    @Test("Activity workout rows preserve order and omit invalid durations and estimated ends")
    func activityWorkoutRows() {
        let first = TodayInsight.Workout(id: "a", title: "First", start: day,
                                         end: day.addingTimeInterval(300), duration: 300, distance: nil,
                                         source: "Watch")
        let second = TodayInsight.Workout(id: "b", title: "Second", start: day.addingTimeInterval(400),
                                          end: day.addingTimeInterval(800), duration: .nan, distance: nil,
                                          source: nil, estimatesEnd: true)
        let activity = TodayInsight.Activity(workouts: [first, second], steps: nil,
                                             totalDuration: 300, partial: true)
        let result = HeroShareSnapshot.todayInsight(insight(.activity(activity)))
        #expect(result?.insightWorkouts.map(\.privateName) == ["First", "Second"])
        #expect(result?.insightWorkouts.map(\.durationSeconds) == [300, nil])
        #expect(result?.insightWorkouts.map(\.end) == [first.end, nil])
        #expect(result?.insightFacts.first?.value == "2")
    }

    @Test("Timeline counts only recorded events and freezes selected day")
    func timelineRecorded() {
        let interval = DateInterval(start: day, duration: 86_400)
        let timeline = TodayTimeline(interval: interval, calendar: .current, now: day.addingTimeInterval(3_600),
                                     sleep: [], sleepTotal: 420, records: [], workouts: [],
                                     plan: WeeklyWorkoutPlan(), templates: [], habitLogs: [], tombstones: [])
        let result = HeroShareSnapshot.todayTimeline(timeline, day: day, isPartial: false)
        #expect(result?.value == 1)
        #expect(result?.date == day)
        #expect(result?.status == String(localized: "Recorded"))
        if case .timeline(let events) = result?.evidence {
            #expect(events.count == 1)
            #expect(events[0].time == nil)
        } else {
            Issue.record("Expected timeline evidence")
        }
    }

    @Test("Timeline preserves workout names but excludes personal habit titles")
    func timelineNamePrivacy() {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: day)
        let time = start.addingTimeInterval(3_600)
        let habit = HabitDefinition(name: "Private habit", iconCategory: .health, habitType: .count,
                                    goalValue: 2, goalUnit: "mL", frequency: .daily)
        let log = HabitLog(date: start, value: 1, completedAt: time)
        log.habitDefinition = habit
        let workout = ExerciseRecord(date: time, exerciseType: "walking", duration: 600)
        let timeline = TodayTimeline(interval: DateInterval(start: start, duration: 86_400), calendar: calendar,
                                     now: time, sleep: [], records: [workout], workouts: [],
                                     plan: WeeklyWorkoutPlan(), templates: [], habitLogs: [log], tombstones: [])
        let share = HeroShareSnapshot.todayTimeline(timeline, day: start, isPartial: false, now: time, calendar: calendar)
        if case .timeline(let events) = share?.evidence {
            #expect(events.count == 2)
            #expect(events.first { $0.symbol == "figure.run" }?.privateName != nil)
            #expect(events.first { $0.symbol != "figure.run" }?.privateName == nil)
        } else {
            Issue.record("Expected timeline events")
        }
    }

    @Test("Recovery keeps valid zero debt and blanks missing history days")
    func recoveryBoundaries() {
        let metric = HealthMetric(id: "sleep", name: "Sleep", value: 480, unit: "",
                                  change: nil, date: day, category: .sleep)
        let primary = HeroShareSnapshot.recovery(sleepMetric: metric, deficit: nil, day: day, primaryMinutes: 401.8)
        #expect(primary?.value == 402)
        #expect(primary?.displayValue == 402.0.hoursMinutesFormatted)
        let history = [SleepDeficitAnalysis.DailyDeficit(date: day, actualMinutes: 420, deficitMinutes: 0),
                       SleepDeficitAnalysis.DailyDeficit(date: day.addingTimeInterval(86_400), actualMinutes: .nan,
                                                        deficitMinutes: 0)]
        let deficit = SleepDeficitAnalysis(shortTermAverage: 420, longTermAverage: 420,
                                           weeklyDeficit: 0, dailyDeficits: history, level: .good, dataPointCount: 10)
        let result = HeroShareSnapshot.recovery(sleepMetric: nil, deficit: deficit, day: day)
        #expect(result?.value == 0)
        #expect(result?.status == String(localized: "Sleep Debt"))
        #expect(result?.date == day)
        #expect(result?.evidence == .bars([420, nil]))
        #expect(result?.recoveryDebtMinutes == 0)
    }
}
