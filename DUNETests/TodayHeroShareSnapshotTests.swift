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

    @Test("Workout distance is shared without its private title")
    func workoutDistancePrivacy() {
        let workout = TodayInsight.Workout(id: "private-id", title: "Private Run Name", start: day,
                                           end: day.addingTimeInterval(1_200), duration: nil, distance: 3_000,
                                           source: "Private Source")
        let result = HeroShareSnapshot.todayInsight(insight(.workout(workout)))
        #expect(result?.metric == .insight)
        #expect(result?.status == String(localized: "Distance"))
        #expect(result?.displayValue?.contains("Private") == false)
        #expect(result?.evidence == .facts([]))
    }

    @Test("Valid zero steps remain shareable; invalid counts are hidden")
    func stepBounds() {
        let zero = TodayInsight.Activity(workouts: [], steps: 0, totalDuration: nil, partial: false)
        let invalid = TodayInsight.Activity(workouts: [], steps: 200_001, totalDuration: nil, partial: false)
        #expect(HeroShareSnapshot.todayInsight(insight(.activity(zero)))?.value == 0)
        #expect(HeroShareSnapshot.todayInsight(insight(.activity(invalid))) == nil)
        #expect(HeroShareSnapshot.todayInsight(insight(.activity(zero), loading: true)) == nil)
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

    @Test("Recovery keeps valid zero debt and blanks missing history days")
    func recoveryBoundaries() {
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
    }
}
