import Observation
import SwiftUI

/// One interval query supplies both the calendar markers and the selected day's rows.
/// WorkoutQueryService also supplies opt-in simulator fixtures during UI tests.
@MainActor @Observable
final class WorkoutCalendarActualsModel {
    private(set) var workouts: [WorkoutSummary] = []
    private(set) var errorMessage: String?
    private(set) var isLoading = false
    private var requestID = 0

    func load(interval: DateInterval,
              unresolvedRecordIDs: Set<UUID> = [],
              tombstonedIDs: Set<String> = [],
              service: any WorkoutQuerying = WorkoutQueryService(manager: .shared)) async {
        requestID += 1
        let currentRequest = requestID
        isLoading = true
        defer { if currentRequest == requestID { isLoading = false } }
        do {
            let result = try await service.fetchWorkouts(start: interval.start, end: interval.end)
            guard !Task.isCancelled, currentRequest == requestID else { return }
            // The query uses strict start dates. Keep the interval check for alternate providers.
            let visible = result.filter { $0.date >= interval.start && $0.date < interval.end
                && !tombstonedIDs.contains($0.id) }
            let resolved = Set(visible.compactMap { workout -> UUID? in
                guard let id = workout.strengthArchive?.recordID,
                      !tombstonedIDs.contains("record-\(id.uuidString)") else { return nil }
                return id
            })
            let missing = unresolvedRecordIDs.subtracting(resolved)
            let archived: [WorkoutSummary]
            do {
                archived = try await service.fetchArchivedWorkouts(recordIDs: missing, excludingIDs: tombstonedIDs)
            } catch {
                guard !Task.isCancelled, currentRequest == requestID else { return }
                workouts = visible
                errorMessage = String(localized: "Could not load recorded workouts.")
                return
            }
            guard !Task.isCancelled, currentRequest == requestID else { return }
            let distinct = Dictionary((visible + archived).filter { !tombstonedIDs.contains($0.id) }
                .map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            workouts = Array(distinct.values)
            errorMessage = nil
        } catch {
            guard !Task.isCancelled, currentRequest == requestID else { return }
            workouts = []
            errorMessage = String(localized: "Could not load recorded workouts.")
        }
    }
}

/// A visible workout is either one local record or one HealthKit session. Linked pairs share one row.
enum WorkoutCalendarActuals {
    struct Item: Identifiable {
        let id: String
        let date: Date
        let record: ExerciseRecord?
        let workout: WorkoutSummary?
        let linkedRecordIDs: Set<UUID>

        var durationMinutes: Int? {
            let seconds = record?.duration ?? workout?.duration ?? 0
            guard seconds.isFinite, seconds >= 0, seconds / 60 < Double(Int.max) else { return nil }
            return Int(seconds / 60)
        }

        var completedSetCount: Int {
            record?.completedSets.count ?? workout?.strengthArchive?.sets.count ?? 0
        }

        var displayName: String {
            if let record {
                return ExerciseListItem.fromManualRecord(record, library: ExerciseLibraryService.shared).displayName
            }
            return workout?.localizedTitle ?? ""
        }

        var activityType: WorkoutActivityType {
            if let record, let definitionID = record.exerciseDefinitionID,
               let definition = ExerciseLibraryService.shared.exercise(byID: definitionID) {
                return definition.resolvedActivityType
            }
            if let workout { return workout.activityType }
            guard let record else { return .other }
            return WorkoutActivityType(rawValue: record.exerciseType)
                ?? WorkoutActivityType.infer(from: record.exerciseType) ?? .other
        }
    }

    struct Day {
        let actual: [Item]
        let linkedToday: [Item]
        let otherToday: [Item]
        let linkedElsewhere: [Item]
        let missingLinkedRecordIDs: [UUID]
    }

    /// Build once for the rendered period; date cells and the selected panel reuse it.
    struct Index {
        let items: [Item]
        let dates: Set<Date>
        private let byDay: [Date: [Item]]
        private let byRecordID: [UUID: [Item]]
        private let recordsByID: [UUID: ExerciseRecord]
        private let calendar: Calendar

        init(records: [ExerciseRecord], workouts: [WorkoutSummary],
             tombstonedIDs: Set<String> = [], calendar: Calendar = .current) {
            self.calendar = calendar
            recordsByID = Dictionary(records.filter { !tombstonedIDs.contains("record-\($0.id.uuidString)") }
                .map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            items = WorkoutCalendarActuals.items(records: records, workouts: workouts,
                                                 tombstonedIDs: tombstonedIDs)
            byDay = Dictionary(grouping: items, by: { calendar.startOfDay(for: $0.date) })
            dates = Set(byDay.keys)
            var links: [UUID: [Item]] = [:]
            for item in items {
                for id in item.linkedRecordIDs { links[id, default: []].append(item) }
            }
            byRecordID = links
        }

        func day(_ date: Date, plan: WeeklyWorkoutPlan) -> Day {
            let today = byDay[calendar.startOfDay(for: date)] ?? []
            let linkedIDs = Set(plan.items(on: date, calendar: calendar).flatMap(\.completedRecordIDs))
            let allPlanIDs = Set(plan.entries.filter { !$0.isDeleted && !$0.isRestDay }
                .flatMap(\.completedRecordIDs))
            let linkedToday = today.filter { !$0.linkedRecordIDs.isDisjoint(with: allPlanIDs) }
            let otherToday = today.filter { $0.linkedRecordIDs.isDisjoint(with: allPlanIDs) }
            let allLinked = linkedDetails(for: linkedIDs)
            let elsewhere = allLinked.filter { !calendar.isDate($0.date, inSameDayAs: date) }
            let found = Set(allLinked.flatMap(\.linkedRecordIDs))
            return Day(actual: today, linkedToday: linkedToday, otherToday: otherToday,
                       linkedElsewhere: elsewhere,
                       missingLinkedRecordIDs: linkedIDs.subtracting(found).sorted { $0.uuidString < $1.uuidString })
        }

        func linkedDetails(for entry: WeeklyWorkoutPlan.Entry) -> [Item] {
            linkedDetails(for: Set(entry.completedRecordIDs))
        }

        private func linkedDetails(for ids: Set<UUID>) -> [Item] {
            var found: [String: Item] = [:]
            for id in ids {
                for item in byRecordID[id] ?? [] {
                    if let record = recordsByID[id] {
                        found[record.id.uuidString] = Item(id: "record-\(record.id.uuidString)",
                            date: record.date, record: record, workout: item.workout,
                            linkedRecordIDs: [id])
                    } else if item.workout?.strengthArchive?.recordID == id {
                        found[item.id] = Item(id: item.id, date: item.date, record: nil,
                                              workout: item.workout, linkedRecordIDs: [id])
                    }
                }
            }
            return found.values.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date > $1.date }
        }
    }

    static func items(records: [ExerciseRecord], workouts: [WorkoutSummary],
                      tombstonedIDs: Set<String> = []) -> [Item] {
        let visibleRecords = records.filter { !tombstonedIDs.contains("record-\($0.id.uuidString)") }
        let workoutsByID = Dictionary(workouts.filter { !tombstonedIDs.contains($0.id) }
                                      .map { ($0.id, $0) },
                                      uniquingKeysWith: { first, _ in first })
        let archivedSessions = Dictionary(workoutsByID.values.compactMap { workout -> (UUID, String)? in
            guard let id = workout.strengthArchive?.recordID,
                  !tombstonedIDs.contains("record-\(id.uuidString)") else { return nil }
            return (id, workout.id)
        }, uniquingKeysWith: { first, _ in first })
        let linked = Dictionary(grouping: visibleRecords.compactMap { record -> (String, ExerciseRecord)? in
            guard let id = record.healthKitWorkoutID ?? archivedSessions[record.id],
                  workoutsByID[id] != nil else { return nil }
            return (id, record)
        }, by: { $0.0 })
        var result: [Item] = []
        result.reserveCapacity(visibleRecords.count + workoutsByID.count)

        for workout in workoutsByID.values {
            let linkedRecords = linked[workout.id]?.map(\.1) ?? []
            // A lone rich local session preserves its sets and machine metrics. Multiple
            // records linked to one HealthKit session use the aggregate session detail.
            let primary = linkedRecords.count == 1 && linkedRecords[0].hasMeaningfulContent
                ? linkedRecords[0] : nil
            var linkedIDs = Set(linkedRecords.map(\.id))
            if let archivedID = workout.strengthArchive?.recordID,
               !tombstonedIDs.contains("record-\(archivedID.uuidString)") {
                linkedIDs.insert(archivedID)
            }
            result.append(Item(id: "health-\(workout.id)", date: workout.date,
                               record: primary, workout: workout,
                               linkedRecordIDs: linkedIDs))
        }
        for record in visibleRecords {
            if let id = record.healthKitWorkoutID ?? archivedSessions[record.id], workoutsByID[id] != nil { continue }
            result.append(Item(id: "record-\(record.id.uuidString)", date: record.date,
                               record: record, workout: nil, linkedRecordIDs: [record.id]))
        }
        return result.sorted { left, right in
            left.date == right.date ? left.id < right.id : left.date > right.date
        }
    }

}

@MainActor
struct WorkoutCalendarActualsView: View {
    let selectedDate: Date
    let plan: WeeklyWorkoutPlan
    let index: WorkoutCalendarActuals.Index
    var errorMessage: String?
    var isLoading = false
    @State private var sport: Sport = .all

    enum Sport: String, CaseIterable {
        case all, walking, running, stairs, strength, other

        var title: LocalizedStringKey {
            switch self {
            case .all: "All Sports"
            case .walking: "Walking"
            case .running: "Running"
            case .stairs: "Stairs"
            case .strength: "Strength"
            case .other: "Other Sports"
            }
        }

        func includes(_ item: WorkoutCalendarActuals.Item) -> Bool {
            switch self {
            case .all: true
            case .walking: item.activityType == .walking
            case .running: item.activityType == .running
            case .stairs: [.stairClimbing, .stairStepper].contains(item.activityType)
            case .strength: [.traditionalStrengthTraining, .functionalStrengthTraining, .coreTraining]
                .contains(item.activityType)
            case .other: ![.walking, .running, .stairClimbing, .stairStepper,
                            .traditionalStrengthTraining, .functionalStrengthTraining, .coreTraining]
                .contains(item.activityType)
            }
        }
    }

    var body: some View {
        let day = index.day(selectedDate, plan: plan)
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text("Recorded Workouts").font(.headline)
            Picker("Sport", selection: $sport) {
                ForEach(Sport.allCases, id: \.self) { category in
                    Text(category.title).tag(category)
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("workout-calendar-sport-filter")
            if isLoading { ProgressView().accessibilityIdentifier("workout-calendar-actuals-loading") }
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.secondary)
                    .accessibilityIdentifier("workout-calendar-actuals-error")
            }
            if day.actual.isEmpty && !isLoading && errorMessage == nil {
                Text("No recorded workouts on this day.").foregroundStyle(.secondary)
            } else if !day.actual.isEmpty && !day.actual.contains(where: sport.includes) {
                Text("No workouts match this sport.").foregroundStyle(.secondary)
            }
            if !day.linkedToday.filter(sport.includes).isEmpty {
                Text("Linked to Plan").font(.subheadline.weight(.semibold))
            }
            ForEach(day.linkedToday.filter(sport.includes)) { item in
                WorkoutCalendarActualRow(item: item)
                    .accessibilityIdentifier("workout-calendar-actual-\(item.id)")
            }
            if !day.otherToday.filter(sport.includes).isEmpty {
                Text("Other Recorded Workouts").font(.subheadline.weight(.semibold))
            }
            ForEach(day.otherToday.filter(sport.includes)) { item in
                WorkoutCalendarActualRow(item: item)
                    .accessibilityIdentifier("workout-calendar-actual-\(item.id)")
            }
            if !day.linkedElsewhere.filter(sport.includes).isEmpty {
                Text("Completed on another day").font(.subheadline.weight(.semibold))
                ForEach(day.linkedElsewhere.filter(sport.includes)) { item in
                    WorkoutCalendarActualRow(item: item)
                        .accessibilityIdentifier("workout-calendar-linked-\(item.id)")
                }
            }
            if !day.missingLinkedRecordIDs.isEmpty {
                Text("Linked workout unavailable")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("workout-calendar-missing-link")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("workout-calendar-actuals")
    }
}

@MainActor
struct WorkoutCalendarLinkedDetailsView: View {
    let entry: WeeklyWorkoutPlan.Entry
    let index: WorkoutCalendarActuals.Index

    var body: some View {
        let linked = index.linkedDetails(for: entry)
        let found = Set(linked.flatMap(\.linkedRecordIDs))
        let missing = Set(entry.completedRecordIDs).subtracting(found)
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                ForEach(linked) { item in
                    WorkoutCalendarActualRow(item: item)
                        .accessibilityIdentifier("workout-calendar-detail-\(item.id)")
                }
                if !missing.isEmpty {
                    Text("Linked workout unavailable").foregroundStyle(.secondary)
                        .accessibilityIdentifier("workout-calendar-detail-missing-link")
                }
            }
            .padding(DS.Spacing.lg)
        }
        .navigationTitle("Completed Workouts")
    }
}

@MainActor
private struct WorkoutCalendarActualRow: View {
    let item: WorkoutCalendarActuals.Item

    var body: some View {
        NavigationLink {
            if let record = item.record {
                ExerciseSessionDetailView(record: record, activityType: item.activityType, displayName: item.displayName)
            } else if let workout = item.workout {
                HealthKitWorkoutDetailView(workout: workout)
            }
        } label: {
            HStack(spacing: DS.Spacing.sm) {
                WorkoutSymbolView(symbol: WorkoutSymbolCatalog.exercise(id: item.record?.exerciseDefinitionID, equipment: nil, activity: item.activityType), size: 20)
                    .foregroundStyle(DS.Color.activity)
                VStack(alignment: .leading) {
                    Text(item.displayName)
                        .font(.subheadline.weight(.medium))
                    Text(item.date.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption).foregroundStyle(.secondary)
                    HStack(spacing: DS.Spacing.xs) {
                        if let minutes = item.durationMinutes { Text("\(minutes) min") }
                        if item.completedSetCount > 0 { Text("\(item.completedSetCount) sets") }
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .buttonStyle(.plain)
    }
}
