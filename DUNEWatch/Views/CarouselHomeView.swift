import SwiftUI
import SwiftData
import WatchKit

// MARK: - Carousel Card Model

/// Represents a single card in the carousel home.
struct CarouselCard: Identifiable, Hashable {
    let id: String
    let section: Section
    let content: Content

    enum Section: String {
        case routine
        case recent
        case preferred
        case popular
        case allExercises

        /// Section label for display (Correction #93 — exhaustive switch, no default).
        var label: String {
            switch self {
            case .routine: return String(localized: "Routine")
            case .recent: return String(localized: "Recent")
            case .preferred: return String(localized: "Preferred")
            case .popular: return String(localized: "Popular")
            case .allExercises: return String(localized: "Browse")
            }
        }

        /// Section accent color (theme-aware).
        func color(for theme: AppTheme) -> Color {
            switch self {
            case .routine: return theme.accentColor
            case .recent: return .secondary
            case .preferred: return DS.Color.activity
            case .popular: return DS.Color.positive
            case .allExercises: return .secondary
            }
        }
    }

    enum Content: Hashable {
        case exercise(WatchExerciseInfo, snapshot: WorkoutSessionTemplate, daysAgo: String?)
        case routine(name: String, entries: [TemplateEntry])
        case allExercises

        // Correction #26: == and hash must use the same fields
        func hash(into hasher: inout Hasher) {
            switch self {
            case .exercise(let info, _, _):
                hasher.combine("exercise")
                hasher.combine(info.id)
            case .routine(let name, let entries):
                hasher.combine("routine")
                hasher.combine(name)
                entries.forEach { hasher.combine($0.id) }
            case .allExercises:
                hasher.combine("all")
            }
        }

        static func == (lhs: Content, rhs: Content) -> Bool {
            switch (lhs, rhs) {
            case (.exercise(let a, _, _), .exercise(let b, _, _)):
                return a.id == b.id
            case (.routine(let aName, let aEntries), .routine(let bName, let bEntries)):
                return aName == bName && aEntries.map(\.id) == bEntries.map(\.id)
            case (.allExercises, .allExercises):
                return true
            default:
                return false
            }
        }
    }
}

// MARK: - Carousel Home View

/// Unified Watch home: fullscreen paging carousel combining Routines + Popular + Recent.
/// Replaces the separate RoutineListView + QuickStartPickerView.
struct CarouselHomeView: View {
    @Query(sort: \WorkoutTemplate.updatedAt, order: .reverse) private var templates: [WorkoutTemplate]
    @Environment(WatchConnectivityManager.self) private var connectivity
    @Environment(WorkoutManager.self) private var workoutManager
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.appTheme) private var theme

    @State private var cards: [CarouselCard] = []
    @State private var isCarouselScrolling = false
    @State private var startingCardID: String?
    @State private var startError: String?
    /// Content-aware invalidation key (Correction #87).
    @State private var templateContentKey: Int = 0
    private var exerciseLibrarySnapshot: [String] {
        connectivity.exerciseLibrary.map { exercise in
            let weight = exercise.defaultWeightKg?.description ?? "nil"
            let reps = exercise.defaultReps.map(String.init) ?? "nil"
            let equipment = exercise.equipment ?? "nil"
            let lastUsedAt = exercise.lastUsedAt?.timeIntervalSince1970.description ?? "nil"
            let procedureCount = exercise.procedureSets?.count ?? 0
            let procedureUpdatedAt = exercise.procedureUpdatedAt?.timeIntervalSince1970.description ?? "nil"
            let progressionIncrementKg = exercise.progressionIncrementKg?.description ?? "nil"
            return "\(exercise.id)-\(exercise.inputType)-\(exercise.defaultSets)-\(reps)-\(weight)-\(equipment)-\(exercise.isPreferred)-\(lastUsedAt)-\(exercise.usageCount)-\(procedureCount)-\(procedureUpdatedAt)-\(progressionIncrementKg)"
        }
    }

    private let popularLimit = 20
    private let recentLimit = 20

    private var narrowDisplay: Bool { WKInterfaceDevice.current().screenBounds.width < 180 }

    private var compactCard: Bool { narrowDisplay && !dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        Group {
            if cards.isEmpty && seasonalMissionSnapshot?.event == nil && competitionSnapshot?.record == nil {
                emptyState
                    .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.homeRoot)
            } else {
                carousel
                    .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.homeRoot)
            }
        }
        .background { WatchWaveBackground() }
        .overlay(alignment: .topTrailing) {
            homeHeaderLink(
                .postureSettings,
                symbol: "gearshape",
                label: "Posture Monitoring",
                identifier: "watch-home-posture-settings"
            )
            .padding(.trailing, DS.Spacing.sm)
        }
        .navigationTitle("DUNE")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                homeHeaderLink(
                    .workoutMenu,
                    symbol: "calendar.badge.clock",
                    label: "Workout Menu",
                    identifier: "watch-workout-menu-open"
                )
            }
            ToolbarItem(placement: .topBarTrailing) {
                homeHeaderLink(
                    .intake,
                    symbol: "drop.fill",
                    label: "Log Intake",
                    identifier: "watch-intake-open"
                )
            }
        }
        .alert("Workout", isPresented: Binding(
            get: { startError != nil },
            set: { if !$0 { startError = nil } }
        )) {
            Button("OK", role: .cancel) { startError = nil }
        } message: {
            Text(startError ?? "")
        }
        .onAppear {
            updateTemplateContentKey()
            rebuildCards()
            if connectivity.exerciseLibrary.isEmpty {
                connectivity.requestExerciseLibrarySync()
            }
        }
        .onChange(of: templateContentKey) { _, _ in rebuildCards() }
        .onChange(of: templates.count) { _, _ in updateTemplateContentKey() }
        .onChange(of: templates.map(\.updatedAt)) { _, _ in updateTemplateContentKey() }
        .onChange(of: connectivity.receivedTemplateSnapshot) { _, _ in updateTemplateContentKey() }
        .onChange(of: connectivity.workoutTemplates.count) { _, _ in updateTemplateContentKey() }
        .onChange(of: connectivity.workoutTemplates.map(\.updatedAt)) { _, _ in updateTemplateContentKey() }
        .onChange(of: exerciseLibrarySnapshot) { _, _ in rebuildCards() }
    }

    private func homeHeaderLink(
        _ route: WatchRoute,
        symbol: String,
        label: LocalizedStringKey,
        identifier: String
    ) -> some View {
        NavigationLink(value: route) {
            Image(systemName: symbol)
                .font(.subheadline)
                .frame(width: 44, height: 44)
                .foregroundStyle(theme.accentColor)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(label))
        .accessibilityIdentifier(identifier)
        .buttonStyle(.plain)
    }

    /// Computes a content-aware hash of all templates (Correction #87).
    private func updateTemplateContentKey() {
        var hasher = Hasher()
        for t in mergedRoutineTemplates(local: templates, synced: connectivity.workoutTemplates, authoritative: connectivity.receivedTemplateSnapshot) {
            hasher.combine(t.id)
            hasher.combine(t.name)
            hasher.combine(t.updatedAt)
            hasher.combine(t.entries.count)
        }
        let newKey = hasher.finalize()
        if newKey != templateContentKey {
            templateContentKey = newKey
        }
    }

    // MARK: - Carousel

    private enum HomePage: Identifiable {
        case workout(CarouselCard)
        case seasonal(WatchSeasonalMissionSnapshot, WatchSeasonalMissionSnapshot.Event)
        case competition(WatchCompetitionSnapshot)

        var id: String {
            switch self {
            case .workout(let card): card.id
            case .seasonal(_, let event): "seasonal-" + event.id
            case .competition: "competition-summary"
            }
        }
    }

    private enum HomeScrollSpace: Hashable { case content }

    @State private var competitionPageFrame: CGRect?
    @State private var competitionPageVisible = false
    @State private var startedOnCompetitionPage = false

    private func homePages(competition: WatchCompetitionSnapshot?) -> [HomePage] {
        var pages: [HomePage] = []
        let mission = seasonalMissionSnapshot
        let prioritizeMission = mission?.canStartWorkout() == true
        if prioritizeMission, let mission, let event = mission.event {
            pages.append(.seasonal(mission, event))
        }
        if let first = cards.first {
            pages.append(.workout(first))
        }
        if !prioritizeMission, let mission, let event = mission.event {
            pages.append(.seasonal(mission, event))
        }
        if let competition, competition.record != nil {
            pages.append(.competition(competition))
        }
        pages.append(contentsOf: cards.dropFirst().map(HomePage.workout))
        return pages
    }

    private struct HomeScrollTargetBehavior: ScrollTargetBehavior {
        let hasCompetition: Bool
        let competitionFrame: CGRect?
        let startedOnCompetitionPage: Bool

        private var alignment: ViewAlignedScrollTargetBehavior {
            .init(limitBehavior: hasCompetition ? .alwaysByOne : .automatic)
        }

        func properties(context: PropertiesContext) -> Properties {
            alignment.properties(context: context)
        }

        func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
            alignment.updateTarget(&target, context: context)
            guard hasCompetition, !startedOnCompetitionPage,
                  context.axes.contains(.vertical), let competitionFrame,
                  competitionFrame.height > 0, competitionFrame.minY.isFinite else { return }

            // Watch's scroll container includes the navigation bar, so its height is
            // not the height of a card. Catch gestures approaching or crossing the
            // actual league page and let the other workout pages align normally.
            let start = context.originalTarget.rect.minY
            let destination = target.rect.minY
            let pageStart = competitionFrame.minY
            let threshold = min(competitionFrame.height, context.containerSize.height) / 2
            let approachingFromAbove = start < pageStart - threshold && destination > start && destination >= pageStart - threshold
            let approachingFromBelow = start > pageStart + threshold && destination < start && destination <= pageStart + threshold
            if approachingFromAbove || approachingFromBelow {
                target.rect = competitionFrame
                target.anchor = .top
            }
        }
    }

    private var carousel: some View {
        GeometryReader { geometry in
            let competition = competitionSnapshot
            ScrollView(.vertical) {
                LazyVStack(spacing: 0) {
                    ForEach(homePages(competition: competition)) { page in
                        pageContent(page, height: geometry.size.height)
                            .id(page.id)
                    }
                }
                .coordinateSpace(name: HomeScrollSpace.content)
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(HomeScrollTargetBehavior(
                hasCompetition: competition?.record != nil,
                competitionFrame: competitionPageFrame,
                startedOnCompetitionPage: startedOnCompetitionPage
            ))
            .onScrollPhaseChange { oldPhase, newPhase in
                if oldPhase == .idle {
                    // Use the displayed page at the beginning of the gesture.
                    // The predicted target coordinates include watchOS scroll insets.
                    startedOnCompetitionPage = competitionPageVisible
                }
                isCarouselScrolling = newPhase.isScrolling
            }
        }
    }

    @ViewBuilder private func pageContent(_ page: HomePage, height: CGFloat) -> some View {
        switch page {
        case .workout(let card):
            cardContent(for: card)
                // A minimum allows long names and larger text to grow beyond one page.
                .frame(minHeight: height)
                .scrollTransition { content, phase in
                    content
                        .scaleEffect(phase.isIdentity ? 1.0 : 0.95)
                        .opacity(phase.isIdentity ? 1.0 : 0.7)
                }
        case .seasonal(let snapshot, let event):
            seasonalMissionCard(snapshot: snapshot, event: event)
                .frame(minHeight: height)
        case .competition(let snapshot):
            WatchCompetitionCard(snapshot: snapshot)
                .frame(minHeight: height)
                .onGeometryChange(for: CGRect.self) { geometry in
                    geometry.frame(in: .named(HomeScrollSpace.content))
                } action: { frame in
                    competitionPageFrame = frame
                }
                .onScrollVisibilityChange(threshold: 0.5) { visible in
                    competitionPageVisible = visible
                }
        }
    }

    private var seasonalMissionSnapshot: WatchSeasonalMissionSnapshot? {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--ui-watch-seasonal-mission") {
            let now = Date()
            return WatchSeasonalMissionSnapshot(generatedAt: now, event: .init(
                id: "running-day:2027", title: "Global Running Day", requirement: "Run 1 km",
                start: now.addingTimeInterval(-3_600), end: now.addingTimeInterval(3_600),
                status: .active, currentValue: 600, targetValue: 1_000, unit: "m",
                suggestedActivityRawValue: WorkoutActivityType.running.rawValue, canStartWorkout: true,
                artworkData: nil
            ))
        }
        #endif
        return connectivity.seasonalMissionSnapshot
    }

    private var competitionSnapshot: WatchCompetitionSnapshot? {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--ui-watch-competition") {
            return Self.competitionFixture
        }
        #endif
        return connectivity.competitionSnapshot
    }

    #if DEBUG && targetEnvironment(simulator)
    private static let competitionFixture: WatchCompetitionSnapshot = {
        let now = Date()
        return .init(generatedAt: now, record: .init(score: 420, rank: 128, updatedAt: now.addingTimeInterval(-60),
                                                   weekEnd: now.addingTimeInterval(86_400)))
    }()
    #endif

    private func seasonalMissionCard(snapshot: WatchSeasonalMissionSnapshot,
                                     event: WatchSeasonalMissionSnapshot.Event) -> some View {
        let exercise = event.suggestedActivityRawValue.flatMap { raw in
            connectivity.exerciseLibrary.first { info in
                WorkoutActivityType.resolveCardioActivity(from: info.id, name: info.name,
                                                          inputTypeRaw: info.inputType)?.rawValue == raw
            }
        }
        let template = exercise.map(snapshotFromExercise)
        let cardio = template.flatMap { WatchCardioStartConfiguration(entries: $0.entries, exercise: exercise) }
        let start: (() -> Void)? = if let template, let cardio {
            { startWorkout(template, cardID: "seasonal-" + event.id, cardio: cardio) }
        } else { nil }
        return SeasonalMissionWatchCard(snapshot: snapshot, event: event, start: start)
    }

    // MARK: - Card Content

    @ViewBuilder
    private func cardContent(for card: CarouselCard) -> some View {
        switch card.content {
        case .exercise(let exercise, let snapshot, let daysAgo):
            workoutCard(card, snapshot: snapshot) {
                ExerciseCardView(
                    exercise: exercise,
                    sectionLabel: card.section.label,
                    sectionColor: card.section.color(for: theme),
                    daysAgo: daysAgo,
                    compact: compactCard
                )
            }

        case .routine(let name, let entries):
            workoutCard(card, snapshot: WorkoutSessionTemplate(name: name, entries: entries)) {
                CarouselRoutineCardView(name: name, entries: entries, compact: compactCard)
            }

        case .allExercises:
            NavigationLink(value: WatchRoute.quickStartAll) {
                allExercisesCard
            }
            .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.homeAllExercisesCard)
            .buttonStyle(.plain)
        }
    }

    private func workoutCard<Details: View>(
        _ card: CarouselCard,
        snapshot: WorkoutSessionTemplate,
        @ViewBuilder details: () -> Details
    ) -> some View {
        let cardio = WatchCardioStartConfiguration(
            entries: snapshot.entries,
            exercise: snapshot.entries.first.flatMap { connectivity.exerciseInfo(for: $0.exerciseDefinitionID) }
        )
        return VStack(alignment: .leading, spacing: compactCard ? DS.Spacing.xxs : DS.Spacing.xs) {
            NavigationLink(value: WatchRoute.workoutPreview(snapshot), label: details)
                .accessibilityHint("Workout Details")
                .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.homeCard(card.id))
                .buttonStyle(.plain)
                .disabled(startingCardID != nil)

            Button {
                startWorkout(snapshot, cardID: card.id, cardio: cardio)
            } label: {
                Label {
                    Text("Start")
                } icon: {
                    if startingCardID == card.id {
                        ProgressView()
                    } else {
                        Image(systemName: "play.fill")
                    }
                }
                .font(DS.Typography.tileSubtitle)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(theme.accentColor)
                .background(theme.accentColor.opacity(DS.Opacity.border), in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(startingCardID != nil)
            .opacity(isCarouselScrolling ? 0 : 1)
            .allowsHitTesting(!isCarouselScrolling)
            .accessibilityHidden(isCarouselScrolling)
            .accessibilityValue(Text(verbatim: snapshot.name))
            .accessibilityHint(cardio?.supportsOutdoor == true ? Text("Indoor") : Text(""))
            .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.homeStart(card.id))
            .animation(.easeOut(duration: 0.2), value: isCarouselScrolling)
        }
        .padding(.horizontal, compactCard ? DS.Spacing.md : DS.Spacing.lg)
        .padding(.vertical, compactCard ? 0 : DS.Spacing.xs)
    }

    private func startWorkout(
        _ snapshot: WorkoutSessionTemplate,
        cardID: String,
        cardio: WatchCardioStartConfiguration?
    ) {
        guard startingCardID == nil, !isCarouselScrolling, !workoutManager.isActive else { return }
        startingCardID = cardID
        Task {
            defer { startingCardID = nil }
            do {
                try await workoutManager.requestAuthorization()
                guard !workoutManager.isActive else { return }

                if let cardio {
                    let level: Int?
                    if cardio.secondaryUnit?.supportsMachineLevel == true {
                        if cardio.activityType == .stairClimbing {
                            // Resolve stored history using a context created on the background task.
                            let savedLevel = await Task.detached(priority: .userInitiated) { [container = modelContext.container] in
                                try? lastWatchStairClimberLevel(in: ModelContext(container))
                            }.value
                            level = savedLevel ?? 5
                        } else {
                            level = 5
                        }
                    } else {
                        level = nil
                    }
                    guard !workoutManager.isActive else { return }
                    try await workoutManager.startCardioSession(
                        activityType: cardio.activityType,
                        isOutdoor: false,
                        secondaryUnit: cardio.secondaryUnit,
                        initialLevel: level,
                        stairProgram: snapshot.routine?.stairProgram,
                        menuRoutine: snapshot.routine,
                        planEntryID: snapshot.planEntryID
                    )
                } else {
                    let entries = snapshot.entries.map {
                        resolvedWatchEntry($0, exercise: connectivity.exerciseInfo(for: $0.exerciseDefinitionID))
                    }
                    try await workoutManager.startQuickWorkout(with: WorkoutSessionTemplate(
                        name: snapshot.name,
                        entries: entries,
                        procedureSetsByExerciseID: snapshot.procedureSetsByExerciseID,
                        routine: snapshot.routine,
                        planEntryID: snapshot.planEntryID
                    ))
                }
                WKInterfaceDevice.current().play(.success)
            } catch {
                let description = (error as? WorkoutStartupError)?.errorDescription
                startError = description.flatMap { $0.isEmpty ? nil : $0 }
                    ?? String(localized: "Could not start workout. Please try again.")
                WKInterfaceDevice.current().play(.failure)
            }
        }
    }

    private var allExercisesCard: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            Text("Browse")
                .font(DS.Typography.metricLabel)
                .foregroundStyle(.secondary)

            HStack(spacing: DS.Spacing.md) {
                Image(systemName: "figure.run")
                    .font(.system(size: 28, weight: .medium))
                    .foregroundStyle(theme.sandColor)
                    .frame(width: 40, height: 44)
                Text("All Exercises")
                    .font(DS.Typography.exerciseName)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(DS.Spacing.md)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.lg))

            Label("Browse All", systemImage: "magnifyingglass")
                .font(DS.Typography.tileSubtitle)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(theme.accentColor)
                .background(theme.accentColor.opacity(DS.Opacity.border), in: Capsule())
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, DS.Spacing.lg)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Empty State

    private var emptyState: some View {
        ScrollView {
            VStack(spacing: DS.Spacing.md) {
                Image(systemName: "iphone.and.arrow.right.inward")
                    .font(.system(size: 28))
                    .foregroundStyle(.secondary)
                Text(String(localized: "No Exercises"))
                    .font(DS.Typography.exerciseName)
                Text(emptyStateDescription)
                    .font(DS.Typography.metricLabel)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                NavigationLink(value: WatchRoute.quickStartAll) {
                    Label(String(localized: "Browse All"), systemImage: "magnifyingglass")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .accessibilityIdentifier(WatchWorkoutSurfaceAccessibility.homeBrowseAllLink)
                .buttonStyle(.borderedProminent)
                .tint(theme.accentColor)
                .padding(.top, DS.Spacing.md)

                WatchSyncStatusView()
                    .padding(.top, DS.Spacing.xs)
            }
            .frame(maxWidth: .infinity)
            .padding()
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var emptyStateDescription: String {
        switch connectivity.syncStatus {
        case .syncing:
            return String(localized: "Syncing...")
        case .synced, .failed, .notConnected:
            return String(localized: "Open the DUNE app\non your iPhone to sync")
        }
    }

    // MARK: - Rebuild Cards

    /// Builds carousel card array: Routines → Recent → Preferred → Popular → All Exercises.
    /// Pre-computes snapshots and daysAgo to avoid UserDefaults reads in body (P1 #2, P2 #5).
    /// @State caching with onChange invalidation (Correction #47, #87).
    private func rebuildCards() {
        if ProcessInfo.processInfo.arguments.contains("--uitesting-watch")
            && ProcessInfo.processInfo.arguments.contains("--ui-watch-home-empty") {
            cards = []
            return
        }
        var result: [CarouselCard] = []
        let library = connectivity.exerciseLibrary

        // Build equipment lookup for enriching legacy template entries (equipment == nil).
        // Keys only present when equipment is non-nil and non-empty.
        var equipmentByID: [String: String] = [:]
        for exercise in library {
            guard let eq = exercise.equipment, !eq.isEmpty else { continue }
            equipmentByID[exercise.id] = eq
        }

        // 1. Routine cards (most recently updated first)
        for template in mergedRoutineTemplates(local: templates, synced: connectivity.workoutTemplates, authoritative: connectivity.receivedTemplateSnapshot) {
            let entries = Self.enrichedEntries(template.entries, equipmentByID: equipmentByID)
            result.append(CarouselCard(
                id: "routine-\(template.id)",
                section: .routine,
                content: .routine(name: template.name, entries: entries)
            ))
        }

        // 2. Recent exercises
        guard !library.isEmpty else {
            // No library synced — show routines (if any) + all exercises card
            result.append(CarouselCard(
                id: "all-exercises",
                section: .allExercises,
                content: .allExercises
            ))
            cards = result
            return
        }

        let lastUsed = RecentExerciseTracker.lastUsedTimestamps()
        let recent = recentWatchExercises(
            from: library,
            limit: recentLimit,
            lastUsedTimestamps: lastUsed
        )
        let recentCanonical = Set(
            recent.map { RecentExerciseTracker.canonicalExerciseID(exerciseID: $0.id) }
        )

        for exercise in recent {
            result.append(exerciseCard(exercise, section: .recent))
        }

        // 3. Preferred exercises
        let preferred = preferredWatchExercises(
            from: library,
            excludingCanonical: recentCanonical,
            lastUsedTimestamps: lastUsed
        )
        let preferredCanonical = Set(
            preferred.map { RecentExerciseTracker.canonicalExerciseID(exerciseID: $0.id) }
        )

        for exercise in preferred {
            result.append(exerciseCard(exercise, section: .preferred))
        }

        // 4. Popular exercises
        let popular = popularWatchExercises(
            from: library,
            limit: popularLimit,
            excludingCanonical: recentCanonical.union(preferredCanonical)
        )

        for exercise in popular {
            result.append(exerciseCard(exercise, section: .popular))
        }

        // 5. All Exercises card (always last)
        result.append(CarouselCard(
            id: "all-exercises",
            section: .allExercises,
            content: .allExercises
        ))

        cards = result
    }

    /// Pre-builds a CarouselCard with snapshot + daysAgo resolved at build time.
    private func exerciseCard(_ exercise: WatchExerciseInfo, section: CarouselCard.Section) -> CarouselCard {
        let snapshot = snapshotFromExercise(exercise)
        let daysAgo = daysAgoLabel(for: exercise)
        return CarouselCard(
            id: "\(section.rawValue)-\(exercise.id)",
            section: section,
            content: .exercise(exercise, snapshot: snapshot, daysAgo: daysAgo)
        )
    }

    /// Enriches template entries with equipment from exercise library when equipment is nil.
    /// Handles legacy entries created before the equipment field was added to TemplateEntry.
    /// NOTE: Relies on TemplateEntry being a value type (struct) for copy-on-write mutation.
    private static func enrichedEntries(
        _ entries: [TemplateEntry],
        equipmentByID: [String: String]
    ) -> [TemplateEntry] {
        entries.map { entry in
            guard entry.equipment == nil else { return entry }
            guard let equipment = equipmentByID[entry.exerciseDefinitionID] else { return entry }
            var enriched = entry
            enriched.equipment = equipment
            return enriched
        }
    }

    /// Computes "N days ago" label at card-build time (not in body).
    private func daysAgoLabel(for exercise: WatchExerciseInfo) -> String? {
        guard !exercise.id.isEmpty else { return nil }
        let lastDate = RecentExerciseTracker.lastUsed(exerciseID: exercise.id) ?? exercise.lastUsedAt
        guard let lastDate else { return nil }
        let days = Calendar.current.dateComponents([.day], from: lastDate, to: Date()).day ?? 0
        if days == 0 { return String(localized: "Today") }
        if days == 1 { return String(localized: "Yesterday") }
        return String(
            format: String(localized: "%@ days ago"),
            locale: Locale.current,
            days.formattedWithSeparator
        )
    }
}
