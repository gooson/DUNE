import SwiftData
import SwiftUI
import WidgetKit

struct WorkoutPlanWidgetPublisher: ViewModifier {
    @State private var planStore = WeeklyWorkoutPlanStore.shared
    @Query private var templates: [WorkoutTemplate]
    @Environment(\.scenePhase) private var scenePhase
    @State private var referenceDate = Date.now

    func body(content: Content) -> some View {
        let schedule = Self.schedule(plan: planStore.plan, templates: templates, from: referenceDate)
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
        return schedule(plan: plan, templates: templates, from: date, calendar: calendar)
    }

    static func schedule(plan: WeeklyWorkoutPlan, templates: [WorkoutTemplate], from date: Date,
                         calendar: Calendar = .current) -> WidgetWorkoutSchedule {
        let start = calendar.startOfDay(for: date)
        var days: [String: WidgetWorkoutSchedule.Day] = [:]
        for offset in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { continue }
            let key = WeeklyWorkoutPlan.dayKey(day, calendar: calendar)
            let items = plan.items(on: day, calendar: calendar)
            let pending = items.filter { !$0.isCompleted && !$0.isRestDay }
            if let routine = pending.first?.routine {
                days[key] = .plannedRoutine(name: routine.title, minutes: routine.minutes)
                continue
            }
            guard let id = pending.first?.templateID else {
                if items.contains(where: \.isCompleted) { days[key] = .completed }
                else if plan.isRestDay(on: day, calendar: calendar) { days[key] = .restDay }
                else { days[key] = .rest }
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
