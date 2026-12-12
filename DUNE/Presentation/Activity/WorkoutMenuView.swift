import SwiftData
import SwiftUI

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
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                NavigationLink {
                    todayPlan
                } label: {
                    HeroCard(tintColor: DS.Color.activity) {
                        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                            Label("Today's Plan", systemImage: "calendar.day.timeline.left")
                                .font(.title3.weight(.bold))
                            if planStore.plan.isRestDay(on: .now) {
                                Label("This is a planned rest day.", systemImage: "moon.zzz")
                                    .font(.subheadline)
                            } else if todayEntries.isEmpty {
                                Text("No workout planned yet.")
                                    .font(.subheadline)
                            } else {
                                ForEach(todayEntries.prefix(2)) { entry in
                                    Text(entry.routine?.title ?? templates.first(where: { $0.id == entry.templateID })?.name
                                         ?? String(localized: "Template unavailable"))
                                        .font(.subheadline.weight(.medium))
                                        .lineLimit(1)
                                }
                            }
                            Image(systemName: "arrow.up.right")
                                .frame(maxWidth: .infinity, alignment: .trailing)
                                .accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("workout-menu-today")

                NavigationLink {
                    WeeklyWorkoutPlanView(readiness: readiness, onStartTemplate: { template in
                        onStartTemplate(template, nil)
                    }, onStartRoutine: { routine, entryID in
                        onStartRoutine(routine, entryID)
                    }, onStartPlannedTemplate: { template, entryID in
                        onStartTemplate(template, entryID)
                    })
                } label: {
                    menuCard("Weekly Workout Plan", systemImage: "calendar")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("workout-menu-week")

                NavigationLink {
                    timeFinder
                } label: {
                    menuCard("Find by Time", systemImage: "clock")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("workout-menu-time")

                NavigationLink {
                    recentHistory
                } label: {
                    menuCard("Recent Workouts", systemImage: "clock.arrow.circlepath")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("workout-menu-history")

                NavigationLink {
                    gymKitGuide
                } label: {
                    menuCard("GymKit", systemImage: "wave.3.right")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("workout-menu-gymkit")
            }
            .padding(DS.Spacing.lg)
        }
        .background { DetailWaveBackground() }
        .navigationTitle("Workout Menu")
        .accessibilityIdentifier("workout-menu-screen")
    }

    private func menuCard(_ title: LocalizedStringKey, systemImage: String) -> some View {
        StandardCard {
            HStack(spacing: DS.Spacing.md) {
                Image(systemName: systemImage)
                    .font(.title3)
                    .foregroundStyle(DS.Color.activity)
                    .frame(width: 28)
                Text(title).font(.headline)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
        }
        .contentShape(Rectangle())
    }

    private var gymKitGuide: some View {
        List {
            Section("iPhone (iOS 27 or later)") {
                Text("In Fitness, go to Summary → Profile → GymKit and turn on Detect Gym Equipment.")
                    .accessibilityIdentifier("workout-gymkit-iphone-steps")
                Text("Hold iPhone near the equipment reader, tap Continue, and choose a workout.")
                Text("Press Start on the machine. To finish on iPhone, swipe up in Fitness and tap End Workout.")
                    .accessibilityIdentifier("workout-gymkit-iphone-finish")
            }

            Section("Apple Watch") {
                Text("In Settings, open Workout and turn on Detect Gym Equipment.")
                    .accessibilityIdentifier("workout-gymkit-watch-steps")
                Text("Hold Apple Watch near the equipment reader until you feel a tap and hear a tone.")
                Text("Use Start and Stop on the machine to begin and end the workout.")
                    .accessibilityIdentifier("workout-gymkit-watch-finish")
            }

            Section {
                Text("After the workout syncs to Apple Health, look for it in Recent Workouts.")
                    .accessibilityIdentifier("workout-gymkit-record-note")
            }
        }
        .navigationTitle("GymKit")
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
                if planStore.plan.isRestDay(on: .now) {
                    Label("This is a planned rest day.", systemImage: "moon.zzz")
                } else if todayEntries.isEmpty {
                    Text("No workout planned yet.").foregroundStyle(.secondary)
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
                    } else if let templateID = entry.templateID {
                        let template = templates.first(where: { $0.id == templateID })
                        if entry.isCompleted {
                            NavigationLink {
                                completedHistory(for: entry)
                            } label: { plannedRow(title: template?.name ?? String(localized: "Template unavailable"), completed: true) }
                        } else if let template {
                            Button {
                                onStartTemplate(template, entry.id)
                            } label: { plannedRow(title: template.name, completed: false) }
                        } else {
                            Text("Template unavailable").foregroundStyle(.secondary)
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
        WorkoutTimeFinderView(readiness: readiness, onStart: onStartRoutine)
    }

    private var recentHistory: some View {
        ScrollView {
            ExerciseListSection(
                workouts: recentWorkouts,
                exerciseRecords: recentRecords,
                limit: 20,
                showsSeeAllButton: false,
                rowStyle: .full,
                preferLocalMetricRecords: true,
                groupsByDate: true
            )
            .padding()
            .frame(maxWidth: DS.Layout.rootContentMaxWidth)
            .frame(maxWidth: .infinity)
        }
        .background { DetailWaveBackground() }
        .navigationTitle("Recent Workouts")
        .accessibilityIdentifier("workout-menu-history-screen")
    }
}

private struct WorkoutTimeFinderView: View {
    @State private var minutesText = "27"
    @FocusState private var editingMinutes: Bool
    @State private var searchedMinutes: Int?
    @State private var planStore = WeeklyWorkoutPlanStore.shared
    @State private var errorMessage: String?
    @State private var savedByRoutine: [WorkoutMenuRoutine: UUID] = [:]

    let readiness: TrainingReadiness?
    let onStart: (WorkoutMenuRoutine, UUID?) -> Void

    var body: some View {
        Form {
            Section("Available Time") {
                HStack {
                    TextField("Minutes", text: $minutesText)
                        .keyboardType(.numberPad)
                        .focused($editingMinutes)
                        .accessibilityIdentifier("workout-menu-minutes")
                    if editingMinutes && !minutesText.isEmpty {
                        Button {
                            minutesText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                                .frame(minWidth: 44, minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear")
                        .accessibilityIdentifier("workout-menu-minutes-clear")
                    }
                }
                Button("Show Workouts") {
                    searchedMinutes = WorkoutMenuRoutine.parseMinutes(minutesText)
                    if searchedMinutes != nil {
                        editingMinutes = false
                    } else {
                        errorMessage = String(localized: "Enter at least one minute.")
                    }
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
                            WorkoutReadyView(routine: routine, readiness: readiness,
                                             planEntryID: existingEntryID(for: routine),
                                             canAddToPlan: true,
                                             onPlanAdded: { selected, id in savedByRoutine[selected] = id }) { selected, entryID in
                                onStart(selected, entryID)
                            }
                        } label: {
                            VStack(alignment: .leading) {
                                Text(routine.title)
                                Text("\(routine.minutes) min · \(searchedMinutes - routine.minutes) min left")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .accessibilityIdentifier("workout-menu-result-remaining-\(routine.rawValue)")
                                if existingEntryID(for: routine) != nil {
                                    Label("Added to today's plan.", systemImage: "checkmark.circle.fill")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .accessibilityIdentifier("workout-menu-result-\(routine.rawValue)")
                        .swipeActions {
                            Button("Add to Today's Plan") {
                                do {
                                    if let existing = existingEntryID(for: routine) {
                                        savedByRoutine[routine] = existing
                                    } else {
                                        savedByRoutine[routine] = try planStore.add(routine, on: .now)
                                    }
                                } catch {
                                    errorMessage = String(localized: "Could not save the plan. Please try again.")
                                }
                            }
                            .disabled(existingEntryID(for: routine) != nil)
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

    private func existingEntryID(for routine: WorkoutMenuRoutine) -> UUID? {
        if let saved = savedByRoutine[routine],
           planStore.plan.entries.contains(where: { $0.id == saved && !$0.isDeleted && !$0.isCompleted && $0.routine == routine }) {
            return saved
        }
        return planStore.plan.items(on: .now).first { $0.routine == routine && !$0.isCompleted }?.id
    }
}

struct WorkoutReadyView: View {
    @State private var selectedRoutine: WorkoutMenuRoutine
    @State private var checkInFeeling: WorkoutMenuFeeling?
    @State private var soreArea: WorkoutMenuSoreArea?
    @State private var showsCheckIn = false
    @State private var planStore = WeeklyWorkoutPlanStore.shared
    @State private var didAddToPlan = false
    @State private var savedPlanEntryID: UUID?
    @State private var linkedRoutine: WorkoutMenuRoutine
    @State private var saveError: String?

    let originalRoutine: WorkoutMenuRoutine
    let readiness: TrainingReadiness?
    let planEntryID: UUID?
    let canAddToPlan: Bool
    let onPlanAdded: ((WorkoutMenuRoutine, UUID) -> Void)?
    let onStart: (WorkoutMenuRoutine, UUID?) -> Void

    init(routine: WorkoutMenuRoutine, readiness: TrainingReadiness?,
         planEntryID: UUID? = nil, canAddToPlan: Bool = false,
         onPlanAdded: ((WorkoutMenuRoutine, UUID) -> Void)? = nil,
         onStart: @escaping (WorkoutMenuRoutine, UUID?) -> Void) {
        originalRoutine = routine
        _selectedRoutine = State(initialValue: routine)
        _linkedRoutine = State(initialValue: routine)
        self.readiness = readiness
        self.planEntryID = planEntryID
        self.canAddToPlan = canAddToPlan
        self.onPlanAdded = onPlanAdded
        self.onStart = onStart
    }

    private var alternative: WorkoutMenuRoutine? {
        switch checkInFeeling {
        case .usual, .none: return nil
        case .tired: return WorkoutMenuCheckIn.tired.alternative(to: selectedRoutine)
        case .sore:
            guard let soreArea else { return nil }
            return WorkoutMenuCheckIn.sore(soreArea).alternative(to: selectedRoutine)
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

            if let readiness, let suggestion = readiness.suggestedRoutine(for: originalRoutine), suggestion != originalRoutine {
                Section("Readiness Adjustment") {
                    Text(readiness.narrativeMessage)
                    choiceButton(originalRoutine, label: "Original Plan")
                    choiceButton(suggestion, label: "Suggested Plan")
                        .accessibilityIdentifier("workout-menu-adjust")
                }
            }

            Section {
                Button("Check In Before Workout") { showsCheckIn.toggle() }
                    .accessibilityIdentifier("workout-menu-checkin")
                if showsCheckIn {
                    Picker("How do you feel?", selection: $checkInFeeling) {
                        Text("Not selected").tag(WorkoutMenuFeeling?.none)
                        ForEach(WorkoutMenuFeeling.allCases) { feeling in
                            Text(feeling.title).tag(WorkoutMenuFeeling?.some(feeling))
                        }
                    }
                    if checkInFeeling == .sore {
                        Picker("Where are you sore?", selection: $soreArea) {
                            Text("Not selected").tag(WorkoutMenuSoreArea?.none)
                            ForEach(WorkoutMenuSoreArea.allCases) { area in
                                Text(area.title).tag(WorkoutMenuSoreArea?.some(area))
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
                            if let existing = planStore.plan.activeRoutineEntryID(savedPlanEntryID ?? planEntryID,
                                                                                  expectedRoutine: linkedRoutine)
                                ?? planStore.plan.items(on: .now).first(where: { $0.routine == selectedRoutine && !$0.isCompleted })?.id {
                                savedPlanEntryID = existing
                            } else {
                                savedPlanEntryID = try planStore.add(selectedRoutine, on: .now)
                            }
                            if let savedPlanEntryID,
                               planStore.plan.entries.first(where: { $0.id == savedPlanEntryID })?.routine != selectedRoutine {
                                try planStore.chooseRoutine(selectedRoutine, for: savedPlanEntryID)
                            }
                            if let savedPlanEntryID { onPlanAdded?(selectedRoutine, savedPlanEntryID) }
                            linkedRoutine = selectedRoutine
                            didAddToPlan = true
                        } catch {
                            saveError = String(localized: "Could not save the plan. Please try again.")
                        }
                    }
                    .accessibilityIdentifier("workout-menu-add-to-plan")
                    .disabled(didAddToPlan)
                    if didAddToPlan { Text("Added to today's plan.").foregroundStyle(.secondary) }
                }
                Button("Continue to Workout Start") {
                    let activeEntryID = planStore.plan.activeRoutineEntryID(savedPlanEntryID ?? planEntryID,
                                                                            expectedRoutine: linkedRoutine)
                    if let activeEntryID,
                       planStore.plan.entries.first(where: { $0.id == activeEntryID })?.routine != selectedRoutine {
                        do { try planStore.chooseRoutine(selectedRoutine, for: activeEntryID) }
                        catch {
                            saveError = String(localized: "Could not save the plan. Please try again.")
                            return
                        }
                    }
                    if activeEntryID != nil { linkedRoutine = selectedRoutine }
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
    private func choiceButton(_ routine: WorkoutMenuRoutine, label: LocalizedStringKey) -> some View {
        Button {
            selectedRoutine = routine
        } label: {
            HStack {
                VStack(alignment: .leading) {
                    Text(label).font(.caption).foregroundStyle(.secondary)
                    Text(routine.title)
                    if let sets = routine.setsPerExercise {
                        Text("\(routine.minutes) min · \(sets * routine.exerciseIDs.count) sets")
                    } else {
                        Text("\(routine.minutes) min")
                    }
                }
                Spacer()
                if selectedRoutine == routine { Image(systemName: "checkmark") }
            }
        }
        .accessibilityAddTraits(selectedRoutine == routine ? .isSelected : [])
    }

}
