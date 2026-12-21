import Foundation

/// Replays observed measurements in chronological order. Never derives floors or timed splits from pace.
enum BadgeUniverseWorkoutAggregation {
    struct CompletedSet: Sendable {
        let id: String
        var weight: Double? = nil
        var reps: Int? = nil
        var duration: Double? = nil
        var distanceMeters: Double? = nil
    }

    struct Detail: Sendable {
        var exerciseID: String? = nil
        var equipment: String? = nil
        var sets: [CompletedSet] = []
        var hasNote = false
    }

    static func evidence(
        sessions: [WorkoutBadgeHistoryRecovery.Session], details: [String: Detail] = [:],
        now: Date, calendar: Calendar
    ) -> [BadgeUniverseEvidence] {
        var result: [BadgeUniverseEvidence] = []
        var totals: [String: Double] = [:]
        var dates: [String: Set<Date>] = [:]
        var sports: Set<String> = []
        var exercises: Set<String> = []
        var seen: Set<String> = []
        var baselines: [String: Double] = [:]
        var monthDays: [Date: Set<Date>] = [:]
        var activeMonths: Set<Date> = []
        func valid(_ value: Double?) -> Double? {
            value.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        }
        for session in sessions.sorted(by: {
            $0.workout.date == $1.workout.date ? $0.workout.id < $1.workout.id : $0.workout.date < $1.workout.date
        }) {
            let workout = session.workout
            guard !workout.id.isEmpty, workout.date.timeIntervalSinceReferenceDate.isFinite,
                  workout.date <= now,
                  workout.endedAt.map({ $0 <= now }) ?? true,
                  seen.insert(workout.id).inserted else { continue }
            let detail = details[workout.id] ?? Detail()
            let sets = detail.sets.filter {
                valid($0.duration) != nil || ($0.reps.map { $0 > 0 && $0 <= 100_000 } ?? false)
            }
            guard valid(workout.duration) != nil || valid(workout.distance) != nil || !sets.isEmpty else { continue }
            let day = calendar.startOfDay(for: workout.date)
            let year = calendar.component(.year, from: workout.date)
            let sport = "sport.\(workout.activityType.rawValue)"
            func emit(_ series: String, _ value: Double?) {
                guard let value = valid(value) else { return }
                result.append(.init(series: series, date: workout.date, value: value, sourceID: workout.id))
            }
            func add(_ series: String, _ value: Double?, annual: Bool = false) {
                guard let value = valid(value) else { return }
                let key = annual ? "\(year):\(series)" : series
                totals[key, default: 0] += value
                emit(series, totals[key])
            }
            func addDay(_ series: String) {
                dates[series, default: []].insert(day)
                emit(series, Double(dates[series, default: []].count))
            }
            add("all.sessions", 1)
            add("annual.workouts", 1, annual: true)
            addDay("all.active-days")
            if workout.activityType != .other {
                sports.insert(workout.activityType.rawValue)
                emit("all.sports", Double(sports.count))
            }
            add("\(sport).sessions", 1)
            if let duration = valid(workout.duration) {
                emit("\(sport).duration", duration / 60)
                add("all.minutes", duration / 60)
            }
            if let distance = valid(workout.distance) {
                emit("\(sport).distance", distance / 1_000)
                add("\(sport).journey", distance / 1_000)
                if workout.activityType == .running || workout.activityType == .cycling {
                    add("annual.\(workout.activityType.rawValue)", distance / 1_000, annual: true)
                }
            }
            emit("\(sport).elevation", workout.elevationAscended)
            emit("\(sport).steps", workout.stepCount)
            if let floors = session.resolvedStairMetrics?.floors {
                let actual: Double?
                switch floors {
                case .measured(let value): actual = value
                case .console(let value): actual = Double(value)
                case .estimated, .levelEstimated: actual = nil
                }
                emit("\(sport).floors", actual)
                add("\(sport).floors.total", actual)
            }
            if detail.hasNote { addDay("all.notes") }
            if let month = calendar.dateInterval(of: .month, for: day)?.start {
                monthDays[month, default: []].insert(day)
                if monthDays[month, default: []].count >= 4 { activeMonths.insert(month) }
                emit("all.active-months", Double(activeMonths.count))
            }

            // All strength totals use completed working sets, including imported archives.
            var volume = 0.0
            var repetitions = 0.0
            var seconds = 0.0
            var seenSets: Set<String> = []
            let exercise = detail.exerciseID.map { "exercise.\($0)" }
            for set in sets where seenSets.insert(set.id).inserted {
                if let duration = valid(set.duration) {
                    seconds += duration
                    if let meters = valid(set.distanceMeters) {
                        let prefix: String?
                        let targets: [Double]
                        switch workout.activityType {
                        case .running: prefix = "run.split"; targets = [400, 800, 1_000, 3_000, 5_000, 10_000, 21_097.5, 42_195]
                        case .cycling: prefix = "cycle.split"; targets = [5_000, 10_000, 20_000]
                        case .walking: prefix = "sport.walking.split"; targets = [1_000, 5_000]
                        case .swimming: prefix = "sport.swimming.split"; targets = [100, 400, 1_000]
                        case .rowing: prefix = "sport.rowing.split"; targets = [500, 2_000, 5_000]
                        default: prefix = nil; targets = []
                        }
                        if let prefix, let target = targets.first(where: { abs($0 - meters) < 0.001 }) {
                            let key = target == 21_097.5 ? "21097p5" : String(Int(target))
                            emit("\(prefix).\(key)", duration)
                        }
                    }
                    if let exercise { emit("\(exercise).hold", duration); emit("\(exercise).duration", duration) }
                }
                guard let reps = set.reps, (1...100_000).contains(reps) else { continue }
                repetitions += Double(reps)
                if let exercise { emit("\(exercise).setreps", Double(reps)) }
                guard let weight = valid(set.weight) else { continue }
                volume += weight * Double(reps)
                guard let exercise else { continue }
                emit("\(exercise).load", weight)
                for count in [3, 5, 10] {
                    if reps >= count { emit("\(exercise).load-reps.\(count)", weight) }
                    if reps == count { emit("\(exercise).repmax.\(count)", weight) }
                }
                // Compare only exact repetitions and explicitly recorded equipment.
                if let equipment = detail.equipment, !equipment.isEmpty {
                    let key = "\(exercise)|\(equipment)|\(reps)"
                    if let baseline = baselines[key] {
                        emit("\(exercise).progress", (weight / baseline - 1) * 100)
                    } else {
                        baselines[key] = weight
                    }
                }
            }
            add("annual.weighted", volume, annual: true)
            if let exercise, !sets.isEmpty {
                addDay("\(exercise).days")
                exercises.insert(exercise)
                emit("all.exercises", Double(exercises.count))
                add("\(exercise).volume", volume)
                add("\(exercise).cumulative_reps", repetitions)
                add("\(exercise).total_duration", seconds / 60)
                emit("\(exercise).worktime", seconds / 60)
            }
        }
        return result
    }
}
