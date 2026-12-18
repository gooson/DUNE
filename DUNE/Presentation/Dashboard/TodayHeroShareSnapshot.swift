import Foundation

extension HeroShareSnapshot {
    static func todayInsight(_ snapshot: TodayInsightSnapshot) -> Self? {
        guard snapshot.hasReading else { return nil }
        switch snapshot.focus {
        case .pending:
            return nil
        case .sleep:
            if let minutes = snapshot.sleepMinutes, minutes.isFinite, (0...1_440).contains(minutes), minutes > 0 {
                let value = VitalSourceMetric.sleep.formatted(minutes)
                let comparison = snapshot.evidence.sleepComparison.flatMap { baseline -> Fact? in
                    guard baseline.averageMinutes.isFinite, (0...1_440).contains(baseline.averageMinutes) else { return nil }
                    return Fact(title: String(localized: "Average"),
                                value: baseline.averageMinutes.hoursMinutesFormatted)
                }
                return Self(metric: .insight, value: Int(minutes.rounded()), total: nil, date: snapshot.day,
                            evidence: comparison.map { .facts([$0]) } ?? .none,
                            displayValue: value, status: String(localized: "Last Sleep"),
                            isPartial: snapshot.evidence.sleep.reading == nil)
            }
            if let reading = snapshot.evidence.restingHeartRate.reading, reading.value.isFinite, (20...240).contains(reading.value) {
                let value = VitalSourceMetric.rhr.formatted(reading.value)
                return Self(metric: .insight, value: Int(reading.value.rounded()), total: nil, date: snapshot.day,
                            evidence: .none,
                            displayValue: value, status: String(localized: "Resting Heart Rate"), isPartial: true)
            }
            if let reading = snapshot.evidence.hrv.reading, reading.value.isFinite, (1...500).contains(reading.value) {
                let value = VitalSourceMetric.hrv.formatted(reading.value)
                return Self(metric: .insight, value: Int(reading.value.rounded()), total: nil, date: snapshot.day,
                            evidence: .none,
                            displayValue: value, status: String(localized: "HRV"), isPartial: true)
            }
            return nil
        case .workout(let workout):
            let duration = workout.duration.flatMap { $0.isFinite && (0...86_400).contains($0) && $0 > 0 ? $0 : nil }
            let distance = workout.distance.flatMap { $0.isFinite && (0...1_000_000).contains($0) && $0 > 0 ? $0 : nil }
            guard duration != nil || distance != nil else { return nil }
            if let duration {
                let value = Duration.seconds(duration).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
                let facts = distance.map { [Fact(title: String(localized: "Distance"), value: Measurement(value: $0, unit: UnitLength.meters).formatted())] } ?? []
                return Self(metric: .insight, value: Int((duration / 60).rounded()), total: nil, date: snapshot.day,
                            evidence: .facts(facts), displayValue: value, status: String(localized: "Duration"),
                            isPartial: workout.estimatesEnd)
            }
            guard let distance else { return nil }
            let value = distance.formatted()
            return Self(metric: .insight, value: Int(distance.rounded()), total: nil, date: snapshot.day,
                        evidence: .facts([]), displayValue: value, unit: "m",
                        status: String(localized: "Distance"), isPartial: workout.estimatesEnd)
        case .activity(let activity):
            guard !snapshot.activityLoading else { return nil }
            if let duration = activity.totalDuration, duration.isFinite, (0...86_400).contains(duration), duration > 0 {
                let value = Duration.seconds(duration).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
                return Self(metric: .insight, value: Int((duration / 60).rounded()), total: nil, date: snapshot.day,
                            evidence: .facts([Fact(title: String(localized: "Workouts"), value: activity.workouts.count.formatted())]),
                            displayValue: value, status: String(localized: "Duration"), isPartial: activity.partial)
            }
            guard let steps = activity.steps, steps.isFinite, (0...200_000).contains(steps) else { return nil }
            let count = Int(steps.rounded())
            return Self(metric: .insight, value: count, total: nil, date: snapshot.day,
                        evidence: .none,
                        displayValue: count.formatted(), status: String(localized: "Steps"), isPartial: activity.partial)
        }
    }

    @MainActor
    static func todayTimeline(_ timeline: TodayTimeline, day: Date, isPartial: Bool) -> Self? {
        let hasSleepSession = timeline.timed.contains { if case .sleep = $0.record { return true }; return false }
        let rows = (timeline.timed + timeline.untimed).filter { row in
            switch row.record {
            case .plan: return true
            case .sleepTotal: return !hasSleepSession
            case .sleep, .workout, .habit: return true
            }
        }
        let recorded = rows.filter { if case .plan = $0.record { return false }; return true }
        guard !recorded.isEmpty else { return nil }
        let events: [TimelineEvent] = rows.prefix(6).map { row in
            let title: String
            let symbol: String
            let planned: Bool
            switch row.record {
            case .sleep, .sleepTotal:
                title = String(localized: "Sleep")
                symbol = "bed.double.fill"
                planned = false
            case .workout:
                title = String(localized: "Workout")
                symbol = "figure.run"
                planned = false
            case .habit(let habit):
                title = String(localized: "Habit")
                symbol = habit.isExplicitlyNotDone ? "minus.circle" : "checkmark.circle"
                planned = false
            case .plan:
                title = String(localized: "Planned Workout")
                symbol = "calendar"
                planned = true
            }
            let status: String?
            if case .habit(let habit) = row.record, habit.isExplicitlyNotDone {
                status = String(localized: "Not done")
            } else {
                status = nil
            }
            return TimelineEvent(title: title, symbol: symbol, time: row.time, isPlanned: planned, status: status)
        }
        return Self(metric: .timeline, value: recorded.count, total: nil, date: day,
                    evidence: .timeline(events), status: String(localized: "Recorded"),
                    footerNote: rows.count > events.count
                        ? String(localized: "Showing \(events.count) of \(rows.count) timeline events") : nil,
                    isPartial: isPartial)
    }

    static func recovery(sleepMetric: HealthMetric?, deficit: SleepDeficitAnalysis?, day: Date) -> Self? {
        let sleep = sleepMetric.flatMap { $0.value.isFinite && (0...1_440).contains($0.value) && $0.value > 0 ? $0.value : nil }
        let debt = deficit.flatMap { $0.level != .insufficient && $0.weeklyDeficit.isFinite && (0...10_080).contains($0.weeklyDeficit) ? $0.weeklyDeficit : nil }
        guard sleep != nil || debt != nil else { return nil }
        let bars = debt == nil ? [] : (deficit?.dailyDeficits.sorted { $0.date < $1.date }.suffix(7).map { sample -> Int? in
            guard sample.actualMinutes.isFinite, (0...1_440).contains(sample.actualMinutes), sample.actualMinutes > 0 else { return nil }
            return Int(sample.actualMinutes.rounded())
        } ?? [])
        let primary = sleep ?? debt ?? 0
        return Self(metric: .recovery, value: Int(primary.rounded()), total: nil, date: day,
                    evidence: bars.contains(where: { $0 != nil }) ? .bars(bars) : .none,
                    displayValue: primary.hoursMinutesFormatted,
                    status: sleep != nil ? String(localized: "Last Sleep") : String(localized: "Sleep Debt"),
                    footerNote: debt.map { String(localized: "Estimated sleep debt: \($0.hoursMinutesFormatted)") },
                    isPartial: sleep == nil || debt == nil)
    }
}
