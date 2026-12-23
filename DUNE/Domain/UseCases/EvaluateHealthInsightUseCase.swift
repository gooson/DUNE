import Foundation

/// Evaluates new HealthKit samples against baselines to produce actionable insights.
/// Pure domain logic — no HealthKit or SwiftData dependencies.
enum EvaluateHealthInsightUseCase: Sendable {

    // MARK: - Configuration

    private enum Thresholds {
        static let rhrDeviationPercent = 0.15   // ±15% from 7-day mean
        static let minimumBaselineDays = 7
        static let stepGoal = 10_000.0
    }

    static func nightlyHRVAlert(value: Double, date: Date) -> HealthInsight {
        let measured = Int(value.rounded())
        let copy = AdaptiveNotificationCopy.choose(
            (String(localized: "Your recent HRV is lower"),
             String(localized: "Overnight HRV was \(measured) ms. It was below your usual range on at least two of the last three nights.")),
            alternatives: [
                (String(localized: "Recent overnight HRV change"),
                 String(localized: "Last night: \(measured) ms. At least two of the last three nights were below your usual range."))
            ],
            on: date
        )
        return HealthInsight(
            type: .hrvAnomaly,
            title: copy.0,
            body: copy.1,
            severity: .attention,
            date: date
        )
    }

    // MARK: - RHR Anomaly

    /// Evaluates if a new RHR value deviates significantly from the 7-day baseline.
    static func evaluateRHR(
        todayValue: Double,
        recentDailyAverages: [Double],
        now: Date = Date()
    ) -> HealthInsight? {
        guard todayValue > 0, todayValue.isFinite else { return nil }
        guard recentDailyAverages.count >= Thresholds.minimumBaselineDays else { return nil }

        let baseline = recentDailyAverages.reduce(0, +) / Double(recentDailyAverages.count)
        guard baseline > 0 else { return nil }

        let deviation = (todayValue - baseline) / baseline
        guard abs(deviation) >= Thresholds.rhrDeviationPercent else { return nil }

        let percentText = formatPercent(abs(deviation))
        let direction = deviation > 0
            ? String(localized: "higher than usual")
            : String(localized: "lower than usual")

        let title = deviation > 0
            ? String(localized: "Resting heart rate is higher")
            : String(localized: "Resting heart rate is lower")
        let measured = Int(todayValue)
        let usual = baseline.formatted(.number.precision(.fractionLength(1)))
        let copy = AdaptiveNotificationCopy.choose(
            (title, String(localized: "\(measured) bpm, \(percentText) \(direction). Previous average: \(usual) bpm.")),
            alternatives: [
                (String(localized: "Recent resting heart rate change"),
                 String(localized: "Today: \(measured) bpm. Previous average: \(usual) bpm. \(percentText) \(direction)."))
            ],
            on: now
        )
        return HealthInsight(
            type: .rhrAnomaly,
            title: copy.0,
            body: copy.1,
            severity: .attention,
            date: now
        )
    }

    // MARK: - Sleep Complete

    /// Creates an insight when sleep data recording is complete.
    static func evaluateSleepComplete(
        totalMinutes: Double,
        previousNightMinutes: Double? = nil,
        now: Date = Date()
    ) -> HealthInsight? {
        guard totalMinutes > 0, totalMinutes.isFinite else { return nil }

        let hours = Int(totalMinutes) / 60
        let mins = Int(totalMinutes) % 60

        let title = AdaptiveNotificationCopy.choose(
            String(localized: "Last night's sleep"),
            alternatives: [String(localized: "🌙 Morning sleep record")],
            on: now
        )
        var body = AdaptiveNotificationCopy.choose(
            String(localized: "Last night: \(hours)h \(mins)m of sleep"),
            alternatives: [String(localized: "You recorded \(hours)h \(mins)m of sleep.")],
            on: now
        )
        if let previousNightMinutes, previousNightMinutes.isFinite, previousNightMinutes > 0 {
            let difference = (totalMinutes - previousNightMinutes).rounded()
            if abs(difference) >= 1 {
                let duration = Duration.seconds(abs(difference) * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
                body = difference > 0
                    ? String(localized: "Last night: \(hours)h \(mins)m of sleep. \(duration) more than the night before.")
                    : String(localized: "Last night: \(hours)h \(mins)m of sleep. \(duration) less than the night before.")
            }
        }

        return HealthInsight(
            type: .sleepComplete,
            title: title,
            body: body,
            severity: .informational,
            date: now
        )
    }



    /// Creates an insight when today's sleep still contributes to accumulated weekly sleep debt.
    static func evaluateSleepDebt(
        analysis: SleepDeficitAnalysis,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> HealthInsight? {
        let weeklyDeficitMinutes = analysis.weeklyDeficit
        guard weeklyDeficitMinutes.isFinite, weeklyDeficitMinutes > 0 else { return nil }
        guard analysis.level != .good, analysis.level != .insufficient else { return nil }
        guard let today = analysis.dailyDeficits.first(where: {
            calendar.isDate($0.date, inSameDayAs: now) && $0.deficitMinutes.isFinite && $0.deficitMinutes > 0
        }) else { return nil }

        let hours = Int(weeklyDeficitMinutes) / 60
        let mins = Int(weeklyDeficitMinutes) % 60

        let deficit = Duration.seconds(today.deficitMinutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
        let copy = AdaptiveNotificationCopy.choose(
            (String(localized: "Weekly sleep debt"),
             String(localized: "Weekly sleep debt: \(hours)h \(mins)m. Last night's shortfall: \(deficit).")),
            alternatives: [
                (String(localized: "Last night's sleep was shorter than usual"),
                 String(localized: "Weekly total: \(hours)h \(mins)m of sleep debt. Today's shortfall: \(deficit)."))
            ],
            on: now,
            calendar: calendar
        )
        return HealthInsight(
            type: .sleepDebt,
            title: copy.0,
            body: copy.1,
            severity: .attention,
            date: now
        )
    }

    // MARK: - Step Goal

    /// Creates an insight when the step count goal is reached.
    static func evaluateStepGoal(
        todaySteps: Double,
        now: Date = Date()
    ) -> HealthInsight? {
        guard todaySteps.isFinite, todaySteps >= Thresholds.stepGoal, todaySteps <= 200_000 else { return nil }

        let total = Int(todaySteps)
        let goal = Int(Thresholds.stepGoal)
        let title = stepGoalTitle(total: todaySteps, goal: Thresholds.stepGoal, now: now)
        let body = AdaptiveNotificationCopy.choose(
            String(localized: "\(total) steps today · goal \(goal)"),
            alternatives: [String(localized: "\(total) steps recorded. Your \(goal)-step goal is complete.")],
            on: now
        )
        return HealthInsight(
            type: .stepGoal,
            title: title,
            body: body,
            severity: .celebration,
            date: now,
            celebration: CelebrationSnapshot(
                id: "steps-\(Calendar.current.startOfDay(for: now).timeIntervalSince1970)",
                occurredAt: now, kind: .steps, title: title,
                metrics: [.init(label: String(localized: "Steps"), value: todaySteps, unit: .steps,
                                reference: Thresholds.stepGoal, referenceKind: .goal)]
            )
        )
    }

    static func stepGoalTitle(total: Double, goal: Double, now: Date) -> String {
        let title = total > goal
            ? String(localized: "👣 Beyond your step goal")
            : String(localized: "👣 Today's step goal is complete")
        return AdaptiveNotificationCopy.choose(
            title,
            alternatives: [String(localized: "Your steps add up")],
            on: now
        )
    }

    // MARK: - Weight Update

    /// Creates an insight for a new weight measurement.
    static func evaluateWeight(
        newValue: Double,
        previousValue: Double?,
        now: Date = Date()
    ) -> HealthInsight? {
        guard newValue > 0, newValue.isFinite, newValue <= 500 else { return nil }

        let bodyText: String
        let title: String
        if let prev = previousValue, prev > 0, prev <= 500, prev.isFinite {
            let change = newValue - prev
            let sign = change >= 0 ? "+" : ""
            title = change >= 0.05
                ? String(localized: "Weight is higher than last time")
                : (change <= -0.05 ? String(localized: "Weight is lower than last time") : String(localized: "Weight record updated"))
            bodyText = String(localized: "Weight: \(newValue.formatted(.number.precision(.fractionLength(1))))kg (\(sign)\(change.formatted(.number.precision(.fractionLength(1)))))")
        } else {
            title = String(localized: "New weight measurement")
            bodyText = String(localized: "Weight: \(newValue.formatted(.number.precision(.fractionLength(1))))kg")
        }

        return HealthInsight(
            type: .weightUpdate,
            title: AdaptiveNotificationCopy.choose(title, alternatives: [String(localized: "Today's weight record")], on: now),
            body: bodyText,
            severity: .informational,
            date: now
        )
    }

    // MARK: - Body Fat Update

    /// Creates an insight for a new body fat measurement.
    static func evaluateBodyFat(
        newValue: Double,
        now: Date = Date()
    ) -> HealthInsight? {
        guard newValue > 0, newValue <= 100, newValue.isFinite else { return nil }

        return HealthInsight(
            type: .bodyFatUpdate,
            title: AdaptiveNotificationCopy.choose(
                String(localized: "New body fat measurement"),
                alternatives: [String(localized: "Today's body fat record")], on: now),
            body: String(localized: "Body fat: \(newValue.formatted(.number.precision(.fractionLength(1))))%"),
            severity: .informational,
            date: now
        )
    }

    // MARK: - BMI Update

    /// Creates an insight for a new BMI measurement.
    static func evaluateBMI(
        newValue: Double,
        now: Date = Date()
    ) -> HealthInsight? {
        guard newValue > 0, newValue <= 100, newValue.isFinite else { return nil }

        return HealthInsight(
            type: .bmiUpdate,
            title: AdaptiveNotificationCopy.choose(
                String(localized: "New BMI measurement"),
                alternatives: [String(localized: "Today's BMI record")], on: now),
            body: String(localized: "BMI: \(newValue.formatted(.number.precision(.fractionLength(1))))"),
            severity: .informational,
            date: now
        )
    }

    // MARK: - Workout PR

    /// Creates an insight for a workout personal record achievement.
    /// - Parameters:
    ///   - activityName: Localized activity display name.
    ///   - recordTypeNames: Localized names of achieved PR types (resolved at call site).
    static func evaluateWorkoutPR(
        activityName: String,
        recordTypeNames: [String],
        now: Date = Date()
    ) -> HealthInsight? {
        guard !recordTypeNames.isEmpty else { return nil }

        let typesText = recordTypeNames.joined(separator: ", ")

        return HealthInsight(
            type: .workoutPR,
            title: AdaptiveNotificationCopy.choose(
                String(localized: "🏆 New personal record"),
                alternatives: [String(localized: "A new personal best")], on: now),
            body: AdaptiveNotificationCopy.choose(
                String(localized: "\(activityName): \(typesText)"),
                alternatives: [String(localized: "\(activityName) set a new personal best: \(typesText).")], on: now),
            severity: .celebration,
            date: now
        )
    }

    /// Creates a representative insight for workout reward events.
    /// Keeps notification cardinality at one alert per workout.
    static func evaluateWorkoutReward(
        activityName: String,
        representativeEvent: WorkoutRewardEvent,
        unlockedBadges: [WorkoutBadgeAward] = [],
        celebration: CelebrationSnapshot? = nil
    ) -> HealthInsight? {
        guard !activityName.isEmpty else { return nil }

        let date = representativeEvent.date
        let metrics = celebration.flatMap { $0.isValid ? $0.metrics : nil } ?? []
        let detail = representativeEvent.detail
        let fallbackBody = detail.isEmpty ? activityName : String(localized: "\(activityName): \(detail)")
        let title: String
        let body: String
        let route: NotificationRoute?
        switch representativeEvent.kind {
        case .levelUp:
            if let level = representativeEvent.levelAfterEvent, level > 1 {
                title = AdaptiveNotificationCopy.choose(
                    String(localized: "✨ Level \(level)"),
                    alternatives: [String(localized: "You've reached Level \(level)")], on: date)
                if let previous = metrics.first(where: { $0.unit == .level && $0.referenceKind == .previous })?.reference,
                   previous < Double(level) {
                    body = String(localized: "\(activityName) · Level \(Int(previous)) to \(level).")
                } else {
                    body = String(localized: "\(activityName) · Level \(level) reached.")
                }
            } else {
                title = AdaptiveNotificationCopy.choose(
                    String(localized: "Level Up!"),
                    alternatives: [String(localized: "A new level reached")], on: date)
                body = fallbackBody
            }
            route = .activityPersonalRecords
        case .badgeUnlocked:
            if unlockedBadges.count > 1 {
                title = AdaptiveNotificationCopy.choose(
                    String(localized: "🏅 \(unlockedBadges.count) new badges"),
                    alternatives: [String(localized: "\(unlockedBadges.count) badges added to your collection")], on: date)
            } else {
                title = AdaptiveNotificationCopy.choose(
                    String(localized: "New Badge Unlocked"),
                    alternatives: [String(localized: "🏅 A new badge in your collection")], on: date)
            }
            let values = rewardMetricDetails(metrics)
            body = values.isEmpty ? fallbackBody : String(localized: "\(activityName): \(values)")
            route = NotificationRoute(
                destination: .activityPersonalRecords,
                workoutID: nil,
                badgeAwards: unlockedBadges.isEmpty ? nil : unlockedBadges
            )
        case .personalRecord:
            let count = representativeEvent.creditedRecordTypes.count
            if count > 1 {
                title = AdaptiveNotificationCopy.choose(
                    String(localized: "🏆 \(count) new personal records"),
                    alternatives: [String(localized: "\(count) personal bests in one workout")], on: date)
            } else {
                title = AdaptiveNotificationCopy.choose(
                    String(localized: "🏆 New personal record"),
                    alternatives: [String(localized: "A new personal best")], on: date)
            }
            let values = rewardMetricDetails(metrics)
            body = values.isEmpty ? fallbackBody : String(localized: "\(activityName): \(values)")
            route = .workoutDetail(workoutID: representativeEvent.workoutID)
        case .milestone:
            title = AdaptiveNotificationCopy.choose(
                String(localized: "🏁 Workout milestone reached"),
                alternatives: [String(localized: "A new workout milestone")], on: date)
            let values = rewardMetricDetails(metrics)
            body = values.isEmpty || detail.isEmpty
                ? fallbackBody
                : String(localized: "\(activityName) · \(detail) milestone. \(values)")
            route = .workoutDetail(workoutID: representativeEvent.workoutID)
        }

        return HealthInsight(
            type: .workoutPR,
            title: title,
            body: body,
            severity: .celebration,
            date: representativeEvent.date,
            route: route,
            celebration: celebration
        )
    }

    // MARK: - Private

    private static func rewardMetricDetails(_ metrics: [CelebrationSnapshot.Metric]) -> String {
        metrics.map { metric in
            let measured = rewardValue(metric.value, unit: metric.unit)
            if let previous = metric.reference, metric.referenceKind == .previous {
                let prior = rewardValue(previous, unit: metric.unit)
                return String(localized: "\(metric.label): \(prior) → \(measured)")
            }
            return String(localized: "\(metric.label): \(measured)")
        }.joined(separator: " · ")
    }

    private static func rewardValue(_ value: Double, unit: CelebrationSnapshot.Unit) -> String {
        let decimal = value.formatted(.number.precision(.fractionLength(0...1)))
        switch unit {
        case .kilometers: return String(localized: "\(decimal) km")
        case .meters: return String(localized: "\(decimal) m")
        case .kilograms: return String(localized: "\(decimal) kg")
        case .kilocalories: return String(localized: "\(decimal) kcal")
        case .minutes: return Duration.seconds(value * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
        case .seconds: return Duration.seconds(value).formatted(.units(allowed: [.minutes, .seconds], width: .abbreviated))
        case .secondsPerKilometer:
            let pace = Duration.seconds(value).formatted(.units(allowed: [.minutes, .seconds], width: .abbreviated))
            return String(localized: "\(pace)/km")
        case .steps: return String(localized: "\(decimal) steps")
        case .milliliters: return String(localized: "\(decimal) mL")
        case .points, .level, .count: return decimal
        }
    }

    private static func formatPercent(_ value: Double) -> String {
        "\(Int(value * 100))%"
    }
}
