import Foundation

/// An observational comparison. The 60-day window is indexed by outcome day.
enum HabitComparison {
    static let windowDays = 60
    static let minimumDaysPerGroup = 5

    enum Metric: String, CaseIterable, Identifiable {
        case sleep
        case condition

        var id: Self { self }

        var maximum: Double {
            switch self {
            case .sleep: 1_440
            case .condition: 100
            }
        }

        func contains(_ value: Double) -> Bool {
            (0...maximum).contains(value) && (self == .condition || value > 0)
        }
    }

    enum HabitState: Sendable {
        case done
        case notDone
    }

    struct HabitDay {
        let day: Date
        let state: HabitState
    }

    struct Measurement: Sendable {
        let date: Date
        let value: Double
        /// The sleep service can assign a night to the next logical wake day.
        let outcomeDay: Date?

        init(date: Date, value: Double, outcomeDay: Date? = nil) {
            self.date = date
            self.value = value
            self.outcomeDay = outcomeDay
        }
    }

    struct Pair: Identifiable {
        var id: Date { outcomeDay }
        let habit: HabitDay
        let outcomeDay: Date
        let measurement: Measurement
    }

    struct Result {
        struct Summary {
            let doneAverage: Double
            let notDoneAverage: Double

            var difference: Double { doneAverage - notDoneAverage }
        }

        let pairs: [Pair]
        let doneCount: Int
        let notDoneCount: Int
        let summary: Summary?

        fileprivate init(pairs: [Pair]) {
            self.pairs = pairs
            let done = pairs.filter { $0.habit.state == .done }
            let notDone = pairs.filter { $0.habit.state == .notDone }
            doneCount = done.count
            notDoneCount = notDone.count
            if doneCount >= minimumDaysPerGroup, notDoneCount >= minimumDaysPerGroup {
                summary = Summary(
                    doneAverage: done.reduce(0) { $0 + $1.measurement.value } / Double(doneCount),
                    notDoneAverage: notDone.reduce(0) { $0 + $1.measurement.value } / Double(notDoneCount)
                )
            } else {
                summary = nil
            }
        }
    }

    struct Window {
        let firstOutcomeDay: Date
        let firstHabitDay: Date
        let referenceDate: Date
        let calendar: Calendar

        init?(referenceDate: Date, calendar: Calendar) {
            let today = calendar.startOfDay(for: referenceDate)
            guard let firstOutcome = calendar.date(byAdding: .day, value: 1 - windowDays, to: today),
                  let firstHabit = calendar.date(byAdding: .day, value: -windowDays, to: today) else { return nil }
            firstOutcomeDay = calendar.startOfDay(for: firstOutcome)
            firstHabitDay = calendar.startOfDay(for: firstHabit)
            self.referenceDate = referenceDate
            self.calendar = calendar
        }

        func compare(habits: [HabitDay], measurements: [Measurement], metric: Metric) -> Result {
            let habitsByDay = Dictionary(habits.map { ($0.day, $0) }, uniquingKeysWith: { _, last in last })
            var measurementsByDay: [Date: Measurement] = [:]
            let lastOutcomeDay = calendar.startOfDay(for: referenceDate)
            for measurement in measurements where measurement.date <= referenceDate && metric.contains(measurement.value) {
                let day = calendar.startOfDay(for: measurement.outcomeDay ?? measurement.date)
                guard day >= firstOutcomeDay, day <= lastOutcomeDay,
                      measurementsByDay[day].map({ $0.date > measurement.date }) != true else { continue }
                measurementsByDay[day] = measurement
            }

            let pairs = measurementsByDay.keys.sorted(by: >).compactMap { day -> Pair? in
                guard let previousDay = calendar.date(byAdding: .day, value: -1, to: day),
                      let habit = habitsByDay[calendar.startOfDay(for: previousDay)],
                      let measurement = measurementsByDay[day] else { return nil }
                return Pair(habit: habit, outcomeDay: day, measurement: measurement)
            }
            return Result(pairs: pairs)
        }
    }
}
