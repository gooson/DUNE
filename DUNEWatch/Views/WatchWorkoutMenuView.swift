import SwiftData
import SwiftUI
import UserNotifications

/// A route into the same preview and HealthKit session used by Quick Start.
struct WatchWorkoutMenuView: View {
    @Query private var templates: [WorkoutTemplate]
    @Environment(WatchConnectivityManager.self) private var connectivity
    @State private var planStore = WeeklyWorkoutPlanStore.shared
    @State private var crownPosition = 0.0
    @State private var budgetMinutes = 27
    @State private var minuteText = "27"
    @State private var errorMessage: String?
    @State private var minuteError: String?
    @State private var showsAllTimeMatches = false
    @State private var selectedPlanDate = Date()
    @State private var alertsStatus: UNAuthorizationStatus?
    @FocusState private var crownFocused: Bool

    private var todayItems: [WeeklyWorkoutPlan.Entry] { planStore.plan.items(on: .now) }

    var body: some View {
        List {
            Section("Available Time") {
                HStack {
                    Button { setMinutes(max(budgetMinutes - 1, 1)) } label: { Image(systemName: "minus") }
                        .accessibilityIdentifier("watch-menu-minutes-minus")
                    TextField("Minutes", text: $minuteText)
                        .multilineTextAlignment(.center)
                        .onSubmit { applyMinuteText() }
                        .onChange(of: minuteText) { _, newValue in
                            if let parsed = WorkoutMenuRoutine.parseMinutes(newValue) {
                                budgetMinutes = parsed
                                minuteError = nil
                            } else {
                                minuteError = String(localized: "Enter a whole number greater than 0.")
                            }
                        }
                        .accessibilityIdentifier("watch-menu-minutes-input")
                    Button { if budgetMinutes < Int.max { setMinutes(budgetMinutes + 1) } } label: { Image(systemName: "plus") }
                        .accessibilityIdentifier("watch-menu-minutes-plus")
                }
                .buttonStyle(.bordered)
                .focusable()
                .focused($crownFocused)
                .digitalCrownRotation($crownPosition, from: -1_000_000, through: 1_000_000, by: 1, sensitivity: .medium)
                .onChange(of: crownPosition) { oldValue, newValue in
                    let ticks = Int((newValue - oldValue).rounded())
                    guard ticks != 0 else { return }
                    if ticks > 0 {
                        budgetMinutes = budgetMinutes > Int.max - ticks ? Int.max : budgetMinutes + ticks
                    } else {
                        budgetMinutes = max(1, budgetMinutes + ticks)
                    }
                    minuteText = String(budgetMinutes)
                    minuteError = nil
                }

                DatePicker("Plan for", selection: $selectedPlanDate, displayedComponents: .date)
                    .accessibilityIdentifier("watch-menu-plan-date")

                Button("Find Workouts") { applyMinuteText() }
                    .accessibilityIdentifier("watch-menu-find")

                if let minuteError {
                    Text(minuteError)
                        .font(.caption2)
                        .foregroundStyle(.orange)
                        .accessibilityIdentifier("watch-menu-minute-error")
                }

                if minuteError == nil {
                  Text("\(budgetMinutes) min available")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                  if WorkoutMenuRoutine.fitting(minutes: budgetMinutes).isEmpty {
                      Text("No workout fits this time.")
                          .foregroundStyle(.secondary)
                          .accessibilityIdentifier("watch-menu-no-match")
                  }

                  let matches = WorkoutMenuRoutine.fitting(minutes: budgetMinutes)
                  ForEach(matches.prefix(showsAllTimeMatches ? matches.count : 2)) { routine in
                    let entry = planStore.plan.items(on: selectedPlanDate).first { $0.routine == routine && !$0.isCompleted }
                    NavigationLink(value: WatchRoute.workoutRoutine(routine, entry?.id)) {
                        VStack(alignment: .leading) {
                            Text(routine.title)
                            Text("\(routine.minutes) min")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text("\(budgetMinutes - routine.minutes) min left")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier("watch-menu-left-\(routine.rawValue)")
                        }
                    }
                    .accessibilityIdentifier("watch-menu-result-\(routine.rawValue)")
                    .accessibilityValue("\(budgetMinutes - routine.minutes) min left")
                    if let entry {
                        Label {
                            Text("Added to \(selectedPlanDate.formatted(date: .abbreviated, time: .omitted))")
                        } icon: {
                            Image(systemName: "checkmark.circle")
                        }
                        .accessibilityIdentifier("watch-menu-saved-\(routine.rawValue)")
                        NavigationLink(value: WatchRoute.workoutRoutine(routine, entry.id)) {
                            Label("Prepare Added Workout", systemImage: "play.fill")
                        }
                        .accessibilityIdentifier("watch-menu-prepare-\(routine.rawValue)")
                    } else {
                        Button("Add to Plan") {
                            do { _ = try planStore.add(routine, on: selectedPlanDate) }
                            catch { errorMessage = String(localized: "The workout plan could not be saved.") }
                        }
                        .accessibilityIdentifier("watch-menu-add-\(routine.rawValue)")
                    }
                  }
                  if matches.count > 2 && !showsAllTimeMatches {
                      Button("See All") { showsAllTimeMatches = true }
                          .accessibilityIdentifier("watch-menu-see-all")
                  }
                }
            }

            Section("Today") {
                if let adjustment = connectivity.pendingWorkoutAdjustment {
                    NavigationLink(value: WatchRoute.workoutAdjustment(adjustment.id)) {
                        Label("Review Workout Adjustment", systemImage: "sparkles")
                    }
                    .accessibilityIdentifier("watch-menu-adjustment")
                }
                if todayItems.isEmpty {
                    Text("No workout planned today")
                        .foregroundStyle(.secondary)
                }
                ForEach(todayItems) { item in
                    if item.isCompleted {
                        NavigationLink(value: WatchRoute.completedPlan(item.id)) {
                            Label(item.routine?.title ?? "Completed Workout", systemImage: "checkmark.circle")
                        }
                    } else if let routine = item.routine {
                        NavigationLink(value: WatchRoute.workoutRoutine(routine, item.id)) {
                            Label(routine.title, systemImage: item.isCompleted ? "checkmark.circle" : "calendar")
                        }
                        .accessibilityIdentifier("watch-menu-today-plan-\(item.id.uuidString)")
                    } else if let id = item.templateID, let template = templates.first(where: { $0.id == id }) {
                        NavigationLink(value: WatchRoute.workoutPreview(
                            WorkoutSessionTemplate(name: template.name, entries: template.exerciseEntries, planEntryID: item.id)
                        )) {
                            Label(template.name, systemImage: item.isCompleted ? "checkmark.circle" : "calendar")
                        }
                        .accessibilityIdentifier("watch-menu-today-plan-\(item.id.uuidString)")
                    } else if item.isRestDay {
                        Label("Rest Day", systemImage: "moon.zzz")
                    }
                }
            }

            Section("Workout") {
                Button {
                    connectivity.requestFormCoachOnPhone()
                } label: {
                    Label("Request Form Coach", systemImage: "figure.strengthtraining.traditional")
                }
                .disabled(!connectivity.isReachable || connectivity.formCoachRequestStatus == .sending)
                .accessibilityIdentifier("watch-request-form-coach")
                if !connectivity.isReachable {
                    Text("iPhone is not connected").font(.caption).foregroundStyle(.secondary)
                        .accessibilityIdentifier("watch-form-coach-disconnected")
                } else {
                    switch connectivity.formCoachRequestStatus {
                    case .received:
                        Text("iPhone received the request").font(.caption).foregroundStyle(.secondary)
                            .accessibilityIdentifier("watch-form-coach-received")
                    case .failed:
                        Text("Request failed").font(.caption).foregroundStyle(.secondary)
                            .accessibilityIdentifier("watch-form-coach-failed")
                    case .sending:
                        Text("Sending request…").font(.caption).foregroundStyle(.secondary)
                            .accessibilityIdentifier("watch-form-coach-sending")
                    case .idle: EmptyView()
                    }
                }
                NavigationLink {
                    gymKitGuide
                } label: {
                    Label("GymKit", systemImage: "wave.3.right")
                }
                .accessibilityIdentifier("watch-menu-gymkit")

                NavigationLink("Weekly Plan") { WatchWeekPlanView() }
                    .accessibilityIdentifier("watch-menu-week")
                NavigationLink(value: WatchRoute.recentWorkouts) {
                    Label("Recent Workouts", systemImage: "clock.arrow.circlepath")
                }
                .accessibilityIdentifier("watch-menu-recent")
            }
            if alertsStatus == .notDetermined {
                Button("Enable Plan Change Alerts") {
                    Task {
                        await connectivity.requestWorkoutPlanNotificationAuthorization()
                        alertsStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                    }
                }
                .accessibilityIdentifier("watch-plan-enable-alerts")
            } else if alertsStatus == .denied {
                Text("To receive plan change alerts, allow notifications for DUNE in Settings.")
                    .font(.footnote)
            }
        }
        .task {
            alertsStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        }
        .navigationTitle("Workout Menu")
        .accessibilityIdentifier("watch-workout-menu")
        .alert("Could not save", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }

    private var gymKitGuide: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Text("Turn on Detect Gym Equipment in Settings → Workout.")
                    .accessibilityIdentifier("watch-gymkit-steps")
                Text("Hold your watch near the reader until it taps and plays a tone.")
                Text("Use Start and Stop on the machine to begin and end the workout.")
                    .accessibilityIdentifier("watch-gymkit-finish")
            }
            .font(.footnote)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, DS.Spacing.xs)
        }
        .navigationTitle("GymKit")
    }

    private func setMinutes(_ value: Int) {
        budgetMinutes = max(value, 1)
        minuteText = String(budgetMinutes)
        minuteError = nil
    }

    private func applyMinuteText() {
        guard let parsed = WorkoutMenuRoutine.parseMinutes(minuteText) else {
            minuteError = String(localized: "Enter a whole number greater than 0.")
            return
        }
        budgetMinutes = parsed
        minuteText = String(parsed)
        minuteError = nil
    }
}

struct WatchWeekPlanView: View {
    @Query private var templates: [WorkoutTemplate]
    @State private var planStore = WeeklyWorkoutPlanStore.shared
    @State private var errorMessage: String?

    private var days: [Date] {
        let calendar = Calendar.current
        let start = calendar.dateInterval(of: .weekOfYear, for: .now)?.start ?? calendar.startOfDay(for: .now)
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    var body: some View {
        List(days, id: \.self) { day in
            Section(day.formatted(.dateTime.weekday().day())) {
                let items = planStore.plan.items(on: day)
                if items.isEmpty {
                    Text("No plan").foregroundStyle(.secondary)
                }
                ForEach(items) { item in
                    if item.isCompleted {
                        NavigationLink(value: WatchRoute.completedPlan(item.id)) {
                            Label(item.routine?.title ?? "Completed Workout", systemImage: "checkmark.circle")
                        }
                    } else if let routine = item.routine {
                        NavigationLink(value: WatchRoute.workoutRoutine(routine, item.id)) {
                            Label(routine.title, systemImage: item.isCompleted ? "checkmark.circle" : "play.circle")
                        }
                    } else if let id = item.templateID, let template = templates.first(where: { $0.id == id }) {
                        NavigationLink(value: WatchRoute.workoutPreview(
                            WorkoutSessionTemplate(name: template.name, entries: template.exerciseEntries, planEntryID: item.id)
                        )) {
                            Label(template.name, systemImage: item.isCompleted ? "checkmark.circle" : "play.circle")
                        }
                    } else if item.isRestDay {
                        Text("Rest Day")
                    }
                    if !item.isCompleted && !item.isRestDay {
                        Button("Remove from Plan", role: .destructive) {
                            do { try planStore.remove(item.id) }
                            catch { errorMessage = String(localized: "The workout plan could not be saved.") }
                        }
                        .accessibilityIdentifier("watch-week-remove-\(item.id.uuidString)")
                    }
                }
                Button(planStore.plan.isRestDay(on: day) ? "Remove Rest Day" : "Set Rest Day") {
                    do { try planStore.setRestDay(!planStore.plan.isRestDay(on: day), on: day) }
                    catch WeeklyWorkoutPlanStore.Failure.dayHasWorkouts {
                        errorMessage = String(localized: "Remove planned workouts before setting a rest day.")
                    } catch { errorMessage = String(localized: "The workout plan could not be saved.") }
                }
                .accessibilityIdentifier("watch-week-rest-\(WeeklyWorkoutPlan.dayKey(day, calendar: .current))")
                if !planStore.plan.isRestDay(on: day) {
                    NavigationLink("Add Workout") { WatchPlanDayChoicesView(day: day) }
                        .accessibilityIdentifier("watch-week-add-\(WeeklyWorkoutPlan.dayKey(day, calendar: .current))")
                }
            }
        }
        .navigationTitle("Weekly Plan")
        .accessibilityIdentifier("watch-week-plan")
        .alert("Could not save", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }
}

struct WatchPlanDayChoicesView: View {
    let day: Date
    @State private var planStore = WeeklyWorkoutPlanStore.shared
    @State private var addedEntryID: UUID?
    @State private var addedRoutine: WorkoutMenuRoutine?
    @State private var errorMessage: String?

    var body: some View {
        List {
            if let addedEntryID, let addedRoutine {
                Label("Added to plan", systemImage: "checkmark.circle.fill")
                    .accessibilityIdentifier("watch-week-add-confirmation")
                    .accessibilityValue(addedRoutine.title)
                NavigationLink(value: WatchRoute.workoutRoutine(addedRoutine, addedEntryID)) {
                    Label("Prepare Added Workout", systemImage: "play.fill")
                }
            }
            ForEach(WorkoutMenuRoutine.catalog.reversed()) { routine in
                Button {
                    do {
                        addedEntryID = try planStore.add(routine, on: day)
                        addedRoutine = routine
                    } catch { errorMessage = String(localized: "The workout plan could not be saved.") }
                } label: {
                    HStack {
                        Text(routine.title)
                        Spacer()
                        Text("\(routine.minutes) min")
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("watch-week-choice-\(routine.rawValue)")
            }
        }
        .navigationTitle(day.formatted(.dateTime.weekday().day()))
        .accessibilityIdentifier("watch-week-day-choices")
        .alert("Could not save", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }
}

struct WatchRoutinePreparationView: View {
    let routine: WorkoutMenuRoutine
    let planEntryID: UUID?
    @Environment(WatchConnectivityManager.self) private var connectivity
    @State private var planStore = WeeklyWorkoutPlanStore.shared
    @State private var feeling: WorkoutMenuFeeling?
    @State private var soreArea: WorkoutMenuSoreArea?
    @State private var useRecommendation = false
    @State private var useAlternative = false
    @State private var committedRoutine: WorkoutMenuRoutine?
    @State private var errorMessage: String?

    private var measuredRecommendation: WorkoutPlanRecommendation? {
        guard let planEntryID else { return nil }
        return planStore.plan.recommendation(for: planEntryID)
    }

    private var plannedChoice: WorkoutMenuRoutine {
        if useRecommendation, let proposed = measuredRecommendation?.proposedRoutine { return proposed }
        return routine
    }

    private var checkIn: WorkoutMenuCheckIn {
        switch feeling {
        case .tired: return .tired
        case .sore: return soreArea.map(WorkoutMenuCheckIn.sore) ?? .usual
        case .usual, nil: return .usual
        }
    }

    private var checkInAlternative: WorkoutMenuRoutine? {
        checkIn.alternative(to: plannedChoice)
    }

    private var selectedRoutine: WorkoutMenuRoutine {
        useAlternative ? checkInAlternative ?? plannedChoice : plannedChoice
    }

    private var activePlanEntryID: UUID? {
        planStore.plan.activeRoutineEntryID(planEntryID, expectedRoutine: committedRoutine ?? routine)
    }

    private var snapshot: WorkoutSessionTemplate {
        let entries = selectedRoutine.exerciseIDs.map { id in
            let info = connectivity.exerciseInfo(for: id)
            return TemplateEntry(
                exerciseDefinitionID: id,
                exerciseName: info?.name ?? selectedRoutine.title,
                defaultSets: selectedRoutine.setsPerExercise ?? info?.defaultSets ?? 1,
                defaultReps: info?.defaultReps ?? 10,
                defaultWeightKg: info?.defaultWeightKg,
                equipment: info?.equipment,
                inputTypeRaw: info?.inputType ?? (selectedRoutine.stairProgram != nil || id == "running" || id == "walking" ? ExerciseInputType.durationDistance.rawValue : nil),
                cardioSecondaryUnitRaw: info?.cardioSecondaryUnit ?? (selectedRoutine.stairProgram != nil ? CardioSecondaryUnit.floors.rawValue : nil)
            )
        }
        return WorkoutSessionTemplate(name: selectedRoutine.title, entries: entries,
                                      routine: selectedRoutine, planEntryID: activePlanEntryID)
    }

    var body: some View {
        List {
            if let measuredRecommendation {
                Section("Measured Recommendation") {
                    Text("Updated \(measuredRecommendation.evaluatedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text("Original: \(routine.title) · \(routine.minutes) min")
                    if let proposed = measuredRecommendation.proposedRoutine, proposed != routine {
                        Text("Suggested: \(proposed.title) · \(proposed.minutes) min")
                        if let sets = proposed.setsPerExercise {
                            Text("\(sets * proposed.exerciseIDs.count) sets")
                        }
                        Toggle("Use measured suggestion", isOn: $useRecommendation)
                    } else {
                        Text("No change suggested")
                    }
                }
            }
            Section("Ready") {
                Text(selectedRoutine.title)
                Text("\(selectedRoutine.minutes) min")
                    .foregroundStyle(.secondary)
                if let sets = selectedRoutine.setsPerExercise {
                    Text("\(sets * selectedRoutine.exerciseIDs.count) sets")
                        .foregroundStyle(.secondary)
                }
                if useAlternative {
                    Text("Your check-in alternative is selected")
                        .foregroundStyle(.secondary)
                }
            }
            Section("How do you feel?") {
                Picker("How do you feel?", selection: $feeling) {
                    Text("Not selected").tag(WorkoutMenuFeeling?.none)
                    ForEach(WorkoutMenuFeeling.allCases) { feeling in
                        Text(feeling.title).tag(Optional(feeling))
                    }
                }
                if feeling == .sore {
                    Picker("Sore area", selection: $soreArea) {
                        Text("Not selected").tag(WorkoutMenuSoreArea?.none)
                        ForEach(WorkoutMenuSoreArea.allCases) { area in
                            Text(area.title).tag(Optional(area))
                        }
                    }
                }
                if let alternative = checkInAlternative {
                    Text("Alternative: \(alternative.title) · \(alternative.minutes) min")
                        .foregroundStyle(.secondary)
                    Button(useAlternative ? "Keep Selected Workout" : "Use Alternative") {
                        useAlternative.toggle()
                    }
                    .accessibilityIdentifier("watch-preworkout-alternative")
                }
            }
            if let planEntryID = activePlanEntryID, selectedRoutine != (committedRoutine ?? routine) {
                Button("Apply Choice to Plan") {
                    guard activePlanEntryID == planEntryID else { return }
                    do {
                        try planStore.chooseRoutine(selectedRoutine, for: planEntryID)
                        committedRoutine = selectedRoutine
                    } catch {
                        errorMessage = String(localized: "The workout plan could not be saved.")
                    }
                }
                .accessibilityIdentifier("watch-preworkout-apply-choice")
            } else {
                NavigationLink(value: WatchRoute.workoutPreview(snapshot)) {
                    Label("Start Preparation", systemImage: "play.fill")
                }
                .accessibilityIdentifier("watch-preworkout-open-preview")
            }
        }
        .navigationTitle("Workout Preparation")
        .accessibilityIdentifier("watch-routine-preparation")
        .onChange(of: feeling) { _, _ in useAlternative = false }
        .onChange(of: soreArea) { _, _ in useAlternative = false }
        .onChange(of: useRecommendation) { _, _ in useAlternative = false }
        .alert("Could not save", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }
}
