import SwiftData
import SwiftUI
import WidgetKit

struct WorkoutPlanWidgetPublisher: ViewModifier {
    @AppStorage(WeeklyWorkoutPlan.storageKey) private var planData = Data()
    @Query private var templates: [WorkoutTemplate]
    @Environment(\.scenePhase) private var scenePhase
    @State private var referenceDate = Date.now

    func body(content: Content) -> some View {
        let schedule = Self.schedule(planData: planData, templates: templates, from: referenceDate)
        content
            .onChange(of: schedule, initial: true) { _, value in
                guard value != WidgetWorkoutSchedule.load() else { return }
                do {
                    try value.save()
                    WidgetCenter.shared.reloadTimelines(ofKind: WidgetWorkoutSchedule.widgetKind)
                } catch {
                    AppLogger.data.error("Could not publish the workout plan widget snapshot: \(error.localizedDescription)")
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { referenceDate = .now }
            }
            .onReceive(NotificationCenter.default.mainThreadPublisher(for: .NSCalendarDayChanged)) { _ in
                referenceDate = .now
            }
            .onReceive(NotificationCenter.default.mainThreadPublisher(for: .NSSystemTimeZoneDidChange)) { _ in
                referenceDate = .now
            }
    }

    static func schedule(planData: Data, templates: [WorkoutTemplate], from date: Date,
                         calendar: Calendar = .current) -> WidgetWorkoutSchedule {
        let plan = planData.isEmpty ? WeeklyWorkoutPlan() : try? JSONDecoder().decode(WeeklyWorkoutPlan.self, from: planData)
        guard let plan else { return WidgetWorkoutSchedule(days: [:]) }
        let start = calendar.startOfDay(for: date)
        var days: [String: WidgetWorkoutSchedule.Day] = [:]
        for offset in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { continue }
            let key = WeeklyWorkoutPlan.dayKey(day, calendar: calendar)
            guard let id = plan.templateID(on: day, calendar: calendar) else {
                days[key] = .rest
                continue
            }
            guard let template = templates.first(where: { $0.id == id }),
                  let first = template.exerciseEntries.first else {
                days[key] = .missingTemplate
                continue
            }
            days[key] = .scheduled(id: id, name: template.name, firstExercise: first.exerciseName, count: template.exerciseEntries.count)
        }
        return WidgetWorkoutSchedule(days: days)
    }
}
