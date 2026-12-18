#if DEBUG
import Foundation

extension TestDataSeeder {
    static func dailyWorkoutLoadFixture(
        arguments: [String] = ProcessInfo.processInfo.arguments
    ) -> DailyWorkoutLoadService.Snapshot? {
        guard arguments.contains("--uitesting"),
              let flag = arguments.firstIndex(of: "--uitest-daily-workout-load"),
              arguments.indices.contains(flag + 1) else { return nil }
        let scenario = arguments[flag + 1]
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let reference = today.addingTimeInterval(15 * 3600)
        let count = scenario == "short" ? 4 : 12
        let history = scenario == "failed" ? [] : (1...count).compactMap { day in
            calendar.date(byAdding: .day, value: -day, to: today).map {
                DailyWorkoutLoadService.Workout(
                    id: "history-\(day)", name: String(localized: "Running"), startedAt: $0,
                    duration: Double(46 + day) * 60, effort: 9
                )
            }
        }
        let workouts: [DailyWorkoutLoadService.Workout]
        if scenario == "zero" || scenario == "failed" {
            workouts = []
        } else {
            let walkZones: [TimeInterval] = switch scenario {
            case "above": [0, 0, 0, 0, 1800]
            case "below": [1800, 0, 0, 0, 0]
            default: [0, 0, 1800, 0, 0]
            }
            let stairsZones: [TimeInterval]? = switch scenario {
            case "ready", "short": [0, 0, 0, 1800, 0]
            case "above": [0, 0, 0, 0, 1800]
            case "below": [1800, 0, 0, 0, 0]
            default: nil
            }
            workouts = [
                .init(id: "walk", name: String(localized: "Walking"), startedAt: today.addingTimeInterval(9 * 3600),
                      duration: 30 * 60, zoneSeconds: scenario == "nohr" ? nil : walkZones, originName: "Apple Watch"),
                .init(id: "stairs", name: String(localized: "Stair Climbing"), startedAt: today.addingTimeInterval(13 * 3600),
                      duration: 30 * 60, zoneSeconds: stairsZones,
                      originName: "Apple Watch")
            ]
        }
        return DailyWorkoutLoadService.estimate(
            workouts: history + workouts, visibility: scenario == "failed" ? .failed : .observed,
            recovery: .init(score: 72, evaluatedAt: reference, sleepMinutes: 432, sleepDate: today.addingTimeInterval(7 * 3600)),
            reference: reference, calendar: calendar
        )
    }
}
#endif
