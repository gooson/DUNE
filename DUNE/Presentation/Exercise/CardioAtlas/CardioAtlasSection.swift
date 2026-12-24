import SwiftUI
import SwiftData

/// One extension point shared by local and HealthKit workout details.
struct CardioAtlasSection: View {
    private enum Destination: Identifiable {
        case share
        case editions

        var isSharing: Bool {
            switch self {
            case .share, .editions: true
            case .journey, .passport: false
            }
        }
        case journey(CardioAtlasProgress)
        case passport(CardioAtlasProgress)

        var id: String {
            switch self {
            case .share: "share"
            case .editions: "editions"
            case .journey: "journey"
            case .passport: "passport"
            }
        }
    }

    let session: CardioAtlasSession
    let shareMetrics: CardioShareMetrics
    let localRecordID: UUID?
    let healthKitWorkoutID: String?
    let allowsUnresolvedLocation: Bool

    @Environment(\.modelContext) private var modelContext
    @Environment(\.appTheme) private var theme
    @Environment(\.workoutRecordIsReadOnly) private var isReadOnly
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query(sort: \ExerciseRecord.date) private var records: [ExerciseRecord]
    @Query private var locationRecords: [WorkoutLocationRecord]
    @AppStorage("cardioAtlas.journey.distanceGoalMeters") private var distanceGoal = 20_000.0
    @AppStorage("cardioAtlas.journey.durationGoalSeconds") private var durationGoal = 10_800.0
    @State private var workouts: [WorkoutSummary] = []
    @State private var healthKitRoute: [WorkoutRoutePoint] = []
    @State private var healthKitPlace: WorkoutPlace?
    @State private var isLoading = true
    @State private var routeUnavailable = false
    @State private var historyUnavailable = false
    @State private var showPlacePicker = false
    @State private var destination: Destination?
    @State private var displayLocation = WorkoutLocationPayload()
    @State private var preparedProgress: CardioAtlasProgress?
    @State private var mapRevision = UUID()
    @State private var isPreparingLocation = true
    @State private var isLoadingRoute = false
    @State private var locationRevision = 0

    private struct LocationLoad: Equatable {
        let workoutID: String?
        let revision: Int
        let needsHealthRoute: Bool
    }

    private let onRouteChange: (([WorkoutRoutePoint]) -> Void)?

    init(session: CardioAtlasSession, shareMetrics: CardioShareMetrics = .init(),
         localRecordID: UUID? = nil, healthKitWorkoutID: String? = nil,
         allowsUnresolvedLocation: Bool = true, onRouteChange: (([WorkoutRoutePoint]) -> Void)? = nil) {
        self.session = session
        self.shareMetrics = shareMetrics
        self.allowsUnresolvedLocation = allowsUnresolvedLocation
        self.onRouteChange = onRouteChange
        self.localRecordID = localRecordID
        self.healthKitWorkoutID = healthKitWorkoutID
        // Nonmatching sentinels avoid a nil-ID predicate accidentally fetching every record.
        let localID = localRecordID ?? UUID()
        let healthID = healthKitWorkoutID ?? ""
        _locationRecords = Query(
            filter: #Predicate<WorkoutLocationRecord> {
                $0.localRecordID == localID || $0.healthKitWorkoutID == healthID
            },
            sort: \WorkoutLocationRecord.updatedAt,
            order: .reverse
        )
    }

    /// A sibling exercise can share the HealthKit session but still have its own manual pin.
    static func savedLocation(in newestFirst: [WorkoutLocationRecord], localID: UUID?, healthID: String?,
                              allowsUnresolvedLocation: Bool = true) -> WorkoutLocationRecord? {
        if let localID, let exact = newestFirst.first(where: { $0.localRecordID == localID }) { return exact }
        guard let healthID else { return nil }
        let shared = newestFirst.filter { $0.healthKitWorkoutID == healthID }
        if let session = shared.first(where: { $0.localRecordID == nil }) { return session }
        guard localID == nil, allowsUnresolvedLocation, Set(shared.compactMap(\.localRecordID)).count == 1 else { return nil }
        return shared.first
    }

    private var savedLocation: WorkoutLocationRecord? {
        Self.savedLocation(in: locationRecords, localID: localRecordID, healthID: healthKitWorkoutID,
                           allowsUnresolvedLocation: allowsUnresolvedLocation)
    }

    private func prepareLocation() {
        let saved = savedLocation?.payload
        let next = WorkoutLocationPayload(
            isIndoor: saved?.isIndoor ?? session.isIndoor,
            route: saved?.route.isEmpty == false ? (saved?.route ?? []) : healthKitRoute,
            place: saved == nil ? healthKitPlace : saved?.place
        )
        if next != displayLocation {
            displayLocation = next
            mapRevision = UUID()
        }
        isPreparingLocation = false
    }

    private func prepareProgress() {
        preparedProgress = CardioAtlasProgress.calculate(
            sessions: CardioAtlasHistory.sessions(records: records, workouts: workouts, current: session),
            currentSessionID: session.id,
            distanceGoalMeters: distanceGoal,
            durationGoalSeconds: durationGoal
        )
    }

    private func prepareProgressGoal() {
        preparedProgress = preparedProgress?.updatingJourneyGoal(
            distanceMeters: distanceGoal, durationSeconds: durationGoal
        )
    }

    // Cheap scalar projections observe edits as well as insertion/deletion without repeatedly
    // sorting history or decoding thousands of coordinates during unrelated body updates.
    private var historyInputs: [CardioAtlasRecordRevision] {
        records.map { record in
            CardioAtlasRecordRevision(
                id: record.id, date: record.date.timeIntervalSinceReferenceDate.isFinite ? record.date : .distantPast,
                type: record.exerciseType, definitionID: record.exerciseDefinitionID,
                duration: record.duration.isFinite ? record.duration : 0,
                distance: record.distance.flatMap { $0.isFinite ? $0 : nil }, healthKitID: record.healthKitWorkoutID
            )
        }
    }

    private var locationInputs: [CardioAtlasLocationRevision] {
        locationRecords.map { CardioAtlasLocationRevision(id: $0.id, updatedAt: $0.updatedAt) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) { heading; actions }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack { heading; Spacer(); actions }
                        .fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) { heading; actions }
                }
            }
            mapContent
            if isLoading {
                ProgressView("Loading recorded history")
                    .font(.caption)
            } else if routeUnavailable, displayLocation.route.isEmpty {
                Button("Try again") { locationRevision += 1 }
            }
            if let place = displayLocation.place {
                Label(place.displayName, systemImage: "mappin.and.ellipse")
                    .font(.subheadline)
                    .accessibilityIdentifier("cardio-atlas-place-name")
            }
            if let progress = preparedProgress, !isLoading {
                progressLinks(progress)
            }
            Text(historyUnavailable
                 ? String(localized: "Progress uses available workout records.")
                 : String(localized: "Progress from available history through this workout."))
                .font(.caption)
                .foregroundStyle(DS.Color.textSecondary)
            ShareCardFooter {
                Button { destination = .share } label: {
                    ShareCardIcon()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Share Image")
                .accessibilityIdentifier("cardio-atlas-share")
            }
        }
        .padding(DS.Spacing.lg)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("cardio-atlas-section")
        .onChange(of: historyInputs, initial: true) { prepareProgress() }
        .onChange(of: locationInputs, initial: true) { prepareLocation() }
        .onChange(of: savedLocation?.id) { prepareLocation() }
        .onChange(of: displayLocation.route, initial: true) { _, route in onRouteChange?(route) }
        .onChange(of: distanceGoal) { prepareProgressGoal() }
        .onChange(of: durationGoal) { prepareProgressGoal() }
        .task(id: healthKitWorkoutID) { await loadHistory() }
        .task(id: LocationLoad(workoutID: healthKitWorkoutID, revision: locationRevision,
                               needsHealthRoute: savedLocation?.payload?.route.isEmpty != false)) {
            await loadLocation()
        }
#if os(iOS)
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: NearbyWorkoutCache.didChange)) { change in
            guard ProcessInfo.processInfo.isiOSAppOnMac, let healthKitWorkoutID,
                  let id = UUID(uuidString: healthKitWorkoutID) else { return }
            // A nil object invalidates the account. A committed page invalidates only its workouts.
            if let affected = change.object as? Set<UUID>, !affected.contains(id) { return }
            if change.object == nil {
                healthKitPlace = nil
                healthKitRoute = []
                prepareLocation()
            }
            locationRevision += 1
        }
#endif
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    destination = .editions
                } label: {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .accessibilityIdentifier("edition-open")
            }
        }
        .sheet(isPresented: $showPlacePicker) {
            CardioAtlasPlacePicker(initialPlace: displayLocation.place, onSave: savePlace)
        }
        .sheet(item: $destination) { destination in
            if destination.isSharing {
                destinationNavigation(destination)
                    .presentationSizing(.page)
                    .presentationDetents([.large])
                    .presentationBackground(DS.Color.surfacePrimary)
                    .presentationContentInteraction(.scrolls)
                    .presentationDragIndicator(.visible)
            } else {
                destinationNavigation(destination)
            }
        }
    }

    private func destinationNavigation(_ destination: Destination) -> some View {
        // Keep modal navigation independent of the presenting workout inspector.
        NavigationStack {
            destinationContent(destination)
                .toolbar {
                    if case .editions = destination {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { self.destination = nil }
                                .accessibilityIdentifier("cardio-atlas-destination-close")
                        }
                    } else {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { self.destination = nil }
                                .accessibilityIdentifier("cardio-atlas-destination-close")
                        }
                    }
                }
        }
    }

    @ViewBuilder
    private func destinationContent(_ destination: Destination) -> some View {
        switch destination {
        case .editions:
            CardioEditionPreview(
                session: session,
                metrics: shareMetrics.resolved(
                    for: session, linkedWorkout: workouts.first { $0.id == healthKitWorkoutID }
                ),
                location: displayLocation
            )
        case .share:
            CardioAtlasShareView(
                session: session,
                location: displayLocation,
                journeySummary: isLoading ? nil : preparedProgress.map { CardioAtlasFormatting.journey($0.journey) },
                passportSummary: isLoading ? nil : preparedProgress.map { CardioAtlasFormatting.passport(count: $0.achievements.count) }
            )
        case .journey(let progress):
            CardioAtlasJourneyView(
                progress: progress,
                distanceGoal: $distanceGoal,
                durationGoal: $durationGoal,
                activityType: session.activityType
            )
        case .passport(let progress):
            CardioAtlasPassportView(progress: progress, activityType: session.activityType)
        }
    }

    @ViewBuilder
    private var mapContent: some View {
        if displayLocation.route.isEmpty && displayLocation.place == nil && (isPreparingLocation || isLoadingRoute) {
            ProgressView("Loading recorded route")
                .frame(maxWidth: .infinity).frame(height: 240)
                .accessibilityIdentifier("cardio-atlas-map-loading")
        } else if displayLocation.route.isEmpty && displayLocation.place == nil && routeUnavailable {
            ContentUnavailableView("Recorded route could not be loaded.", systemImage: "map",
                                   description: Text("Workout metrics are still available."))
                .frame(height: 240)
                .accessibilityIdentifier("cardio-atlas-map-error")
        } else {
            CardioAtlasMapView(location: displayLocation).id(mapRevision)
        }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Label("Atlas", systemImage: "map")
                .font(.title3.weight(.semibold))
            if let indoor = displayLocation.isIndoor {
                Text(indoor ? String(localized: "Indoor") : String(localized: "Outdoor"))
                    .font(.caption)
                    .foregroundStyle(DS.Color.textSecondary)
            }
        }
    }

    private var actions: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.md))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.md))
        return layout {
            if !isReadOnly {
                Button { showPlacePicker = true } label: {
                    Label("Place", systemImage: "mappin.and.ellipse")
                        .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil, alignment: .leading)
                }
                .accessibilityIdentifier("cardio-atlas-place")
            }
        }
        .font(.subheadline)
        .buttonStyle(.bordered)
        .tint(theme.accentColor)
    }

    private func progressLinks(_ progress: CardioAtlasProgress) -> some View {
        VStack(spacing: DS.Spacing.md) {
            Button {
                destination = .journey(progress)
            } label: {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    HStack {
                        Label("Journey", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                        Spacer()
                        Text(CardioAtlasFormatting.journey(progress.journey))
                            .monospacedDigit()
                    }
                    ProgressView(value: progress.journey.fraction)
                        .tint(theme.accentColor)
                }
            }
            .accessibilityIdentifier("cardio-atlas-journey")
            Divider()
            Button {
                destination = .passport(progress)
            } label: {
                HStack {
                    Label("Passport", systemImage: "medal")
                    Spacer()
                    Text(CardioAtlasFormatting.passport(count: progress.achievements.count))
                        .monospacedDigit()
                    Image(systemName: "chevron.right").font(.caption)
                }
            }
            .accessibilityIdentifier("cardio-atlas-passport")
        }
        .font(.subheadline)
        .foregroundStyle(.primary)
    }

    @MainActor
    private func loadHistory() async {
        isLoading = true
        historyUnavailable = false
        let result = await loadWorkouts()
        guard !Task.isCancelled else { return }
        workouts = result.workouts
        historyUnavailable = result.failed
        prepareProgress()
        isLoading = false
    }

    @MainActor
    private func loadLocation() async {
        routeUnavailable = false
        isLoadingRoute = healthKitWorkoutID != nil && savedLocation?.payload?.route.isEmpty != false
        if let healthKitWorkoutID, savedLocation?.payload?.route.isEmpty != false {
            do {
                let location = try await WorkoutRouteQueryService().fetchLocation(workoutID: healthKitWorkoutID)
                guard !Task.isCancelled else { return }
                healthKitRoute = location.route
                healthKitPlace = location.place
            } catch {
                guard !Task.isCancelled else { return }
                routeUnavailable = true
            }
        }
        isLoadingRoute = false
        prepareLocation()
    }

    private func loadWorkouts() async -> (workouts: [WorkoutSummary], failed: Bool) {
        do {
            return (try await WorkoutQueryService(manager: .shared).fetchWorkouts(days: 3_650), false)
        } catch {
            return ([], true)
        }
    }

    @MainActor
    private func savePlace(_ place: WorkoutPlace?) -> Bool {
        var updated = displayLocation
        updated.place = place
        let existing = localRecordID == nil || savedLocation?.localRecordID == localRecordID ? savedLocation : nil
        let previousData = existing?.payloadData
        let previousUpdatedAt = existing?.updatedAt
        let record = existing ?? WorkoutLocationRecord(
            localRecordID: localRecordID, healthKitWorkoutID: healthKitWorkoutID, payload: updated
        )
        if existing == nil { modelContext.insert(record) }
        record.payload = updated
        do {
            try modelContext.save()
            prepareLocation()
            return true
        } catch {
            if existing == nil {
                modelContext.delete(record)
            } else {
                record.payloadData = previousData
                if let previousUpdatedAt { record.updatedAt = previousUpdatedAt }
            }
            AppLogger.ui.error("Could not save workout place: \(error.localizedDescription)")
            return false
        }
    }
}

private struct CardioAtlasRecordRevision: Equatable {
    let id: UUID
    let date: Date
    let type: String
    let definitionID: String?
    let duration: TimeInterval
    let distance: Double?
    let healthKitID: String?
}

private struct CardioAtlasLocationRevision: Equatable {
    let id: UUID
    let updatedAt: Date
}

/// View-layer adapter centralizes the same local/HealthKit identity rules as Activity.
@MainActor
enum CardioAtlasHistory {
    static func sessions(records: [ExerciseRecord], workouts: [WorkoutSummary], current: CardioAtlasSession) -> [CardioAtlasSession] {
        let local = records.compactMap { record -> CardioAtlasSession? in
            // An imported detail may be opened by HK identity even when a local alias exists.
            guard record.healthKitWorkoutID != current.id else { return nil }
            let resolvedType = WorkoutActivityType(rawValue: record.exerciseType)
                ?? record.exerciseDefinitionID.flatMap { WorkoutActivityType(rawValue: $0) }
                ?? WorkoutActivityType.infer(from: record.exerciseDefinitionID ?? "")
                ?? WorkoutActivityType.infer(from: record.exerciseType)
            guard let type = resolvedType, type.isAtlasSupported else { return nil }
            return CardioAtlasSession(
                id: record.id.uuidString, activityType: type, date: record.date,
                duration: record.duration, distanceMeters: record.distance.map { $0 * 1_000 }
            )
        }
        let remote = workouts.filteringAppDuplicates(
            against: records, tombstonedIDs: DeletedWorkoutTombstoneStore.shared.tombstonedIDs
        ).filter { $0.activityType.isAtlasSupported }.map { workout in
            CardioAtlasSession(
                id: workout.id, activityType: workout.activityType, date: workout.date,
                duration: workout.duration, distanceMeters: workout.distance, isIndoor: workout.isIndoor
            )
        }
        // Details can be opened before the history request returns or outside its window.
        return (local + remote).filter { $0.id != current.id } + [current]
    }
}

extension WorkoutActivityType {
    var isAtlasSupported: Bool {
        switch category {
        case .cardio, .dance, .water, .winter, .combat, .sports, .outdoor, .multiSport: true
        default: false
        }
    }
}
