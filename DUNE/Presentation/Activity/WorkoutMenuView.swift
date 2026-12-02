import SwiftData
import SwiftUI

@Observable
@MainActor
final class WorkoutPlanCompletionCoordinator {
    static let shared = WorkoutPlanCompletionCoordinator()

    private(set) var pending: [UUID: [UUID]] = [:]
    var errorMessage: String?

    func submit(entryID: UUID, recordIDs: [UUID]) {
        guard !recordIDs.isEmpty else { return }
        pending[entryID] = Array(Set((pending[entryID] ?? []) + recordIDs))
        retry()
    }

    func retry() {
        for (entryID, recordIDs) in pending {
            do {
                try WeeklyWorkoutPlanStore.shared.complete(entryID, recordIDs: recordIDs)
                pending.removeValue(forKey: entryID)
            } catch {
                errorMessage = String(localized: "Workout saved, but the plan could not be updated. Retry the plan update.")
                return
            }
        }
        errorMessage = nil
    }
}

/// A single navigation surface for the planned, time-limited and recent workout paths.
struct WorkoutMenuView: View {
    @State private var planStore = WeeklyWorkoutPlanStore.shared
    @Query(sort: \WorkoutTemplate.name) private var templates: [WorkoutTemplate]

    let recentWorkouts: [WorkoutSummary]
    let recentRecords: [ExerciseRecord]
    let readiness: TrainingReadiness?
    let onStartRoutine: (WorkoutMenuRoutine, UUID?) -> Void
    let onStartTemplate: (WorkoutTemplate, UUID?) -> Void

    private var todayEntries: [WeeklyWorkoutPlan.Entry] {
        planStore.plan.items(on: .now)
    }

    var body: some View {
        List {
            Section {
                NavigationLink {
                    todayPlan
                } label: {
                    Label("Today's Plan", systemImage: "calendar.day.timeline.left")
                }
                .accessibilityIdentifier("workout-menu-today")

                NavigationLink {
                    WeeklyWorkoutPlanView(onStartTemplate: { template in
                        onStartTemplate(template, nil)
                    }, onStartRoutine: { routine, entryID in
                        onStartRoutine(routine, entryID)
                    }, onStartPlannedTemplate: { template, entryID in
                        onStartTemplate(template, entryID)
                    })
                } label: {
                    Label("Weekly Workout Plan", systemImage: "calendar")
                }
                .accessibilityIdentifier("workout-menu-week")

                NavigationLink {
                    timeFinder
                } label: {
                    Label("Find by Time", systemImage: "clock")
                }
                .accessibilityIdentifier("workout-menu-time")

                NavigationLink {
                    recentHistory
                } label: {
                    Label("Recent Workouts", systemImage: "clock.arrow.circlepath")
                }
                .accessibilityIdentifier("workout-menu-history")
            }
        }
        .navigationTitle("Workout Menu")
        .accessibilityIdentifier("workout-menu-screen")
    }

    private var todayPlan: some View {
        List {
            if let readiness {
                Section("Measured Readiness") {
                    LabeledContent("Training Readiness", value: "\(readiness.score)")
                    Text(readiness.narrativeMessage)
                        .foregroundStyle(.secondary)
                }
            } else {
                Section {
                    Text("Training readiness is not available yet.")
                        .foregroundStyle(.secondary)
                }
            }

            Section("Today's Planned Workouts") {
                if todayEntries.isEmpty {
                    Text(planStore.plan.isRestDay(on: .now)
                         ? String(localized: "This is a planned rest day.")
                         : String(localized: "No workout planned yet."))
                        .foregroundStyle(.secondary)
                }
                ForEach(todayEntries) { entry in
                    if let routine = entry.routine {
                        Group {
                            if entry.isCompleted {
                                NavigationLink {
                                    completedHistory(for: entry)
                                } label: { plannedRow(title: routine.title, completed: true) }
                            } else {
                                NavigationLink {
                                    WorkoutReadyView(
                                        routine: routine,
                                        readiness: readiness,
                                        planEntryID: entry.id,
                                        onStart: { selected, _ in onStartRoutine(selected, entry.id) }
                                    )
                                } label: { plannedRow(title: routine.title, completed: false) }
                            }
                        }
                        .accessibilityIdentifier("workout-menu-planned-\(entry.id)")
                    } else if let templateID = entry.templateID,
                              let template = templates.first(where: { $0.id == templateID }) {
                        if entry.isCompleted {
                            NavigationLink {
                                completedHistory(for: entry)
                            } label: { plannedRow(title: template.name, completed: true) }
                        } else {
                            Button {
                                onStartTemplate(template, entry.id)
                            } label: { plannedRow(title: template.name, completed: false) }
                        }
                    }
                }
            }
        }
        .navigationTitle("Today's Plan")
        .accessibilityIdentifier("workout-menu-today-screen")
    }

    private func plannedRow(title: String, completed: Bool) -> some View {
        HStack {
            Text(title)
            Spacer()
            if completed { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
        }
    }

    private func completedHistory(for entry: WeeklyWorkoutPlan.Entry) -> some View {
        let ids = Set(entry.completedRecordIDs)
        let records = recentRecords.filter { ids.contains($0.id) }
        let linkedWorkoutIDs = Set(records.compactMap(\.healthKitWorkoutID))
        let workouts = recentWorkouts.filter { linkedWorkoutIDs.contains($0.id) }
        return ScrollView {
            ExerciseListSection(workouts: workouts, exerciseRecords: records,
                                limit: 20, showsSeeAllButton: false, rowStyle: .full,
                                preferLocalMetricRecords: true)
                .padding()
        }
        .navigationTitle("Completed Workouts")
        .accessibilityIdentifier("workout-menu-completed-history")
    }

    private var timeFinder: some View {
        WorkoutTimeFinderView(onStart: onStartRoutine)
    }

    private var recentHistory: some View {
        ScrollView {
            ExerciseListSection(
                workouts: recentWorkouts,
                exerciseRecords: recentRecords,
                limit: 20,
                showsSeeAllButton: false,
                rowStyle: .full,
                preferLocalMetricRecords: true
            )
            .padding()
        }
        .navigationTitle("Recent Workouts")
        .accessibilityIdentifier("workout-menu-history-screen")
    }
}

private struct WorkoutTimeFinderView: View {
    @State private var minutesText = "27"
    @State private var searchedMinutes: Int?
    @State private var planStore = WeeklyWorkoutPlanStore.shared
    @State private var errorMessage: String?

    let onStart: (WorkoutMenuRoutine, UUID?) -> Void

    var body: some View {
        Form {
            Section("Available Time") {
                TextField("Minutes", text: $minutesText)
                    .keyboardType(.numberPad)
                    .accessibilityIdentifier("workout-menu-minutes")
                Button("Show Workouts") {
                    searchedMinutes = WorkoutMenuRoutine.parseMinutes(minutesText)
                    if searchedMinutes == nil { errorMessage = String(localized: "Enter at least one minute.") }
                }
                .accessibilityIdentifier("workout-menu-find")
            }

            if let searchedMinutes {
                Section("Workouts within \(searchedMinutes) minutes") {
                    let fitting = WorkoutMenuRoutine.fitting(minutes: searchedMinutes)
                    if fitting.isEmpty {
                        Text("No workout fits this time.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(fitting) { routine in
                        NavigationLink {
                            WorkoutReadyView(routine: routine, readiness: nil, canAddToPlan: true) { selected, entryID in
                                onStart(selected, entryID)
                            }
                        } label: {
                            VStack(alignment: .leading) {
                                Text(routine.title)
                                Text("\(routine.minutes) min · \(searchedMinutes - routine.minutes) min left")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .accessibilityIdentifier("workout-menu-result-remaining-\(routine.rawValue)")
                            }
                        }
                        .accessibilityIdentifier("workout-menu-result-\(routine.rawValue)")
                        .swipeActions {
                            Button("Add to Today's Plan") {
                                do {
                                    _ = try planStore.add(routine, on: .now)
                                } catch {
                                    errorMessage = String(localized: "Could not save the plan. Please try again.")
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Find by Time")
        .alert("Check Workout Time", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .accessibilityIdentifier("workout-menu-time-screen")
    }
}

struct WorkoutReadyView: View {
    @State private var selectedRoutine: WorkoutMenuRoutine
    @State private var checkInFeeling: Feeling?
    @State private var soreArea: SoreArea?
    @State private var showsCheckIn = false
    @State private var planStore = WeeklyWorkoutPlanStore.shared
    @State private var didAddToPlan = false
    @State private var savedPlanEntryID: UUID?
    @State private var saveError: String?

    let readiness: TrainingReadiness?
    let planEntryID: UUID?
    let canAddToPlan: Bool
    let onStart: (WorkoutMenuRoutine, UUID?) -> Void

    private enum Feeling: CaseIterable, Hashable, Identifiable {
        case usual, tired, sore
        var id: Self { self }
        var title: String {
            switch self {
            case .usual: String(localized: "As usual")
            case .tired: String(localized: "Tired")
            case .sore: String(localized: "Sore")
            }
        }
    }

    private enum SoreArea: CaseIterable, Hashable, Identifiable {
        case legs, shoulders, back
        var id: Self { self }
        var title: String {
            switch self {
            case .legs: String(localized: "Thighs")
            case .shoulders: String(localized: "Shoulders")
            case .back: String(localized: "Back muscles")
            }
        }
    }

    init(routine: WorkoutMenuRoutine, readiness: TrainingReadiness?,
         planEntryID: UUID? = nil, canAddToPlan: Bool = false,
         onStart: @escaping (WorkoutMenuRoutine, UUID?) -> Void) {
        _selectedRoutine = State(initialValue: routine)
        self.readiness = readiness
        self.planEntryID = planEntryID
        self.canAddToPlan = canAddToPlan
        self.onStart = onStart
    }

    private var alternative: WorkoutMenuRoutine? {
        switch checkInFeeling {
        case .usual, .none: return nil
        case .tired: return WorkoutMenuCheckIn.tired.alternative(to: selectedRoutine)
        case .sore:
            guard let soreArea else { return nil }
            let area: WorkoutMenuSoreArea = switch soreArea {
            case .legs: .thighs
            case .shoulders: .shoulders
            case .back: .back
            }
            return WorkoutMenuCheckIn.sore(area).alternative(to: selectedRoutine)
        }
    }

    var body: some View {
        Form {
            Section("Prepare Workout") {
                LabeledContent("Workout", value: selectedRoutine.title)
                LabeledContent("Estimated Time", value: "\(selectedRoutine.minutes) min")
                if let sets = selectedRoutine.setsPerExercise {
                    LabeledContent("Sets per Exercise", value: "\(sets)")
                }
            }

            if let readiness, readiness.measurementDates != nil,
               let alternative = selectedRoutine.lighterAlternative,
               readiness.status == .light || readiness.status == .rest {
                Section("Readiness Adjustment") {
                    Text(readiness.narrativeMessage)
                    Button("Choose \(alternative.title) · \(alternative.minutes) min") {
                        selectedRoutine = alternative
                    }
                    .accessibilityIdentifier("workout-menu-adjust")
                }
            }

            Section {
                Button("Check In Before Workout") { showsCheckIn.toggle() }
                    .accessibilityIdentifier("workout-menu-checkin")
                if showsCheckIn {
                    Picker("How do you feel?", selection: $checkInFeeling) {
                        Text("Not selected").tag(Feeling?.none)
                        ForEach(Feeling.allCases) { feeling in
                            Text(feeling.title).tag(Feeling?.some(feeling))
                        }
                    }
                    if checkInFeeling == .sore {
                        Picker("Where are you sore?", selection: $soreArea) {
                            Text("Not selected").tag(SoreArea?.none)
                            ForEach(SoreArea.allCases) { area in
                                Text(area.title).tag(SoreArea?.some(area))
                            }
                        }
                    }
                    if let alternative, alternative != selectedRoutine {
                        Text("This alternative is based on your check-in, not a measurement.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button("Switch to \(alternative.title)") { selectedRoutine = alternative }
                            .accessibilityIdentifier("workout-menu-alternative")
                    }
                }
            }

            Section {
                if canAddToPlan {
                    Button("Add to Today's Plan") {
                        do {
                            savedPlanEntryID = try planStore.add(selectedRoutine, on: .now)
                            didAddToPlan = true
                        } catch {
                            saveError = String(localized: "Could not save the plan. Please try again.")
                        }
                    }
                    .accessibilityIdentifier("workout-menu-add-to-plan")
                    if didAddToPlan { Text("Added to today's plan.").foregroundStyle(.secondary) }
                }
                Button("Continue to Workout Start") {
                    let activeEntryID = savedPlanEntryID ?? planEntryID
                    if let activeEntryID,
                       planStore.plan.entries.first(where: { $0.id == activeEntryID })?.routine != selectedRoutine {
                        do { try planStore.chooseRoutine(selectedRoutine, for: activeEntryID) }
                        catch {
                            saveError = String(localized: "Could not save the plan. Please try again.")
                            return
                        }
                    }
                    onStart(selectedRoutine, activeEntryID)
                }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("workout-menu-start")
            }
        }
        .navigationTitle(selectedRoutine.title)
        .alert("Could not save the plan", isPresented: Binding(
            get: { saveError != nil }, set: { if !$0 { saveError = nil } }
        )) { Button("OK", role: .cancel) {} } message: { Text(saveError ?? "") }
        .accessibilityIdentifier("workout-menu-ready-screen")
    }
}
