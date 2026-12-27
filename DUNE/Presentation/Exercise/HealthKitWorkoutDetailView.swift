import SwiftUI
import AppIntents
import SwiftData

/// A single HealthKit session can contain multiple independent DUNE exercise records.
enum LinkedWorkoutDetail {
    static func record(in linkedRecords: [ExerciseRecord], archiveRecordID: UUID?) -> ExerciseRecord? {
        if let archiveRecordID { return linkedRecords.first { $0.id == archiveRecordID } }
        return linkedRecords.count == 1 ? linkedRecords.first : nil
    }

    static func sets(record: ExerciseRecord?, archive: WorkoutStrengthArchive?) -> [WorkoutSet]? {
        if let record, record.hasSetData { return record.completedSets }
        return archive?.displaySets()
    }
}

struct HealthKitWorkoutDetailView: View {
    let workout: WorkoutSummary
    var showHistoryLink: Bool

    @Environment(\.appTheme) private var theme
    @Environment(\.workoutRecordIsReadOnly) private var isReadOnly
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var viewModel = HealthKitWorkoutDetailViewModel()
    @State private var isShowingTitleEditor = false
    @State private var editedTitle = ""
    @State private var correctedTitle: String?
    @State private var cardioRoute: [WorkoutRoutePoint] = []

    @Query private var linkedRecords: [ExerciseRecord]

    init(workout: WorkoutSummary, showHistoryLink: Bool = true) {
        self.workout = workout
        self.showHistoryLink = showHistoryLink
        let workoutID = workout.id
        if let archiveID = workout.strengthArchive?.recordID {
            _linkedRecords = Query(filter: #Predicate<ExerciseRecord> { $0.id == archiveID || $0.healthKitWorkoutID == workoutID })
        } else {
            _linkedRecords = Query(filter: #Predicate<ExerciseRecord> { $0.healthKitWorkoutID == workoutID })
        }
    }

    var body: some View {
        GeometryReader { viewport in
            detailScroll(width: viewport.size.width)
        }
        .appEntityIdentifier(EntityIdentifier(for: HealthWorkoutEntity.self, identifier: "healthkit:\(workout.id)"))
        .background { DetailWaveBackground() }
        .englishNavigationTitle(resolvedTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !isReadOnly {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        editedTitle = correctedTitle ?? workout.localizedTitle
                        isShowingTitleEditor = true
                    } label: {
                        Label("Edit Title", systemImage: "pencil")
                    }
                    .accessibilityIdentifier("healthkit-workout-edit-title")
                }
            }
        }
        .sheet(isPresented: $isShowingTitleEditor) {
            titleEditorSheet
        }
        .task {
            correctedTitle = WorkoutTypeCorrectionStore.shared.correctedTitle(for: workout.id)
            viewModel.loadDetail(workoutID: workout.id)
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: UserDefaults.didChangeNotification)) { _ in
            correctedTitle = WorkoutTypeCorrectionStore.shared.correctedTitle(for: workout.id)
        }
        .onDisappear {
            viewModel.cancelLoading()
        }
    }


    private func detailScroll(width: CGFloat) -> some View {
        let record = LinkedWorkoutDetail.record(in: linkedRecords, archiveRecordID: workout.strengthArchive?.recordID)
        return ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                workoutHeader
                CardioEnvironmentHistoryView(segments: record?.environmentSegments ?? [])
                WorkoutPeriodHistoryCard(
                    scope: .healthKit(workout, linkedRecord: record),
                    title: resolvedTitle, referenceDate: workout.date, initialWorkout: workout,
                    initialMetric: .initial(for: workout.activityType, duration: workout.duration)
                )
                if let archive = workout.strengthArchive {
                    WorkoutNoteSection(exerciseID: record?.exerciseDefinitionID ?? archive.exerciseDefinitionID)
                    WatchReflectionSection(recordID: archive.recordID, workoutID: workout.id, record: record)
                } else if let record, !record.memo.isEmpty {
                    WorkoutNoteSection(exerciseID: record.exerciseDefinitionID, reflection: record.memo)
                }
                if let sport = cardioSport {
                    CardioWorkoutDetailSection(
                        sport: sport, workoutID: workout.id, record: record, workoutDate: workout.date,
                        duration: workout.duration, pace: workout.averagePace, speed: workout.averageSpeed,
                        elevation: (record?.treadmillIncline ?? workout.treadmillIncline) == nil
                            ? workout.elevationAscended : nil,
                        floors: workout.activityType == .stairClimbing
                            ? StairMachineFloorCount.validMeasurement(workout.flightsClimbed) ?? record?.floorsAscended
                            : record?.floorsAscended ?? workout.flightsClimbed,
                        isStairMachine: workout.activityType == .stairClimbing,
                        confirmedHealthKitFloors: workout.isGymKitWorkout == true ? workout.flightsClimbed : nil,
                        heartRateAverage: viewModel.heartRateAverage(for: workout),
                        heartRateSamples: viewModel.heartRateSummary?.samples ?? [], route: cardioRoute, viewportWidth: width
                    ) {
                        heartRateSection
                    }
                }
                if workout.activityType.isAtlasSupported {
                    CardioAtlasSection(
                        session: CardioAtlasSession(
                            id: workout.id, activityType: workout.activityType, date: workout.date,
                            duration: workout.duration, distanceMeters: workout.distance,
                            isIndoor: workout.isIndoor
                        ),
                        shareMetrics: CardioShareMetrics(
                            pace: workout.averagePace, heartRate: viewModel.heartRateAverage(for: workout),
                            weather: CardioShareMetrics.recordedWeather(
                                temperature: workout.weatherTemperature, condition: workout.weatherCondition
                            )
                        ),
                        localRecordID: record?.id ?? workout.strengthArchive?.recordID,
                        healthKitWorkoutID: workout.id,
                        allowsUnresolvedLocation: linkedRecords.isEmpty,
                        onRouteChange: cardioSport == nil ? nil : { cardioRoute = $0 }
                    )
                }
                if let sets = LinkedWorkoutDetail.sets(record: record, archive: workout.strengthArchive) {
                    WorkoutCompletedSetsSection(sets: sets)
                }
                badgesSection
                statsGrid
                if let incline = record?.treadmillIncline ?? workout.treadmillIncline {
                    TreadmillInclineHistoryView(
                        incline: incline, duration: record?.duration ?? workout.duration,
                        estimatedAscentMeters: record?.elevationGainMeters ?? workout.elevationAscended
                    )
                }
                if cardioSport == nil { heartRateSection }
                if let distribution = viewModel.zoneDistribution, !distribution.zones.isEmpty {
                    WorkoutZoneDistributionView(distribution: distribution)
                }
                weatherSection
                if showHistoryLink && workout.activityType == .running {
                    NavigationLink {
                        RunningHistoryView(initialWorkout: workout)
                    } label: {
                        AllSessionsLinkLabel()
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("healthkit-workout-view-history")
                }
            }
            .padding(.horizontal, DS.Spacing.lg)
            .padding(.bottom, DS.Spacing.xxl)
            .frame(width: width, alignment: .leading)
        }
        .frame(width: width, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("healthkit-workout-detail-screen")
    }

    private var cardioSport: CardioDetailSport? { CardioDetailSport(workout.activityType) }

    private var resolvedTitle: String {
        if let correctedTitle, !correctedTitle.isEmpty {
            return WorkoutActivityType.localizedDisplayName(
                forStoredTitle: correctedTitle, preferredActivity: workout.activityType
            ) ?? correctedTitle
        }
        return workout.localizedTitle
    }

    private var titleEditorSheet: some View {
        NavigationStack {
            Form {
                TextField("Workout Name", text: $editedTitle)
                    .textInputAutocapitalization(.words)
                    .accessibilityIdentifier("healthkit-workout-title-field")
            }
            .scrollContentBackground(.hidden)
            .background { SheetWaveBackground() }
            .accessibilityIdentifier("healthkit-workout-title-editor-screen")
            .englishNavigationTitle("Edit Workout Name")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        isShowingTitleEditor = false
                    }
                    .accessibilityIdentifier("healthkit-workout-title-cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let trimmed = editedTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                        WorkoutTypeCorrectionStore.shared.setCorrectedTitle(trimmed, for: workout.id)
                        correctedTitle = WorkoutTypeCorrectionStore.shared.correctedTitle(for: workout.id)
                        isShowingTitleEditor = false
                    }
                    .accessibilityIdentifier("healthkit-workout-title-save")
                }
            }
        }
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.medium, .large] : [.fraction(0.25)])
    }

    // MARK: - Header

    private var workoutHeader: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            let headerLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.md))
                : AnyLayout(HStackLayout(spacing: DS.Spacing.md))
            headerLayout {
                WorkoutSymbolView(symbol: workout.activityType.workoutSymbol, size: 32)
                    .foregroundStyle(workout.activityType.color)

                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(resolvedTitle)
                        .font(.title2.weight(.semibold))

                    Text(workout.date, style: .date)
                        .font(.subheadline)
                        .foregroundStyle(DS.Color.textSecondary)

                    Text(workout.date, style: .time)
                        .font(.caption)
                        .foregroundStyle(DS.Color.textSecondary)

                    if workout.isGymKitWorkout == true {
                        Label("GymKit Workout", systemImage: "checkmark.circle")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(DS.Color.textSecondary)
                            .accessibilityIdentifier("workout-detail-gymkit-source")
                    }
                }

                if !dynamicTypeSize.isAccessibilitySize { Spacer() }
            }

            if cardioSport != nil {
                CardioSummaryLayout {
                    headerStats
                }
                .padding(.top, DS.Spacing.xs)
            } else {
                let summaryLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.sm))
                : AnyLayout(HStackLayout(spacing: DS.Spacing.xl))
                summaryLayout { headerStats }
                    .padding(.top, DS.Spacing.xs)
            }
        }
        .padding(DS.Spacing.lg)
        .workoutSummarySurface(cornerRadius: DS.Radius.md)
    }

    @ViewBuilder
    private var headerStats: some View {
        if cardioSport != nil, let distance = workout.distance, distance.isFinite, distance > 0 {
            statItem(value: formattedDistance(distance), label: "km")
        }
        statItem(value: formattedDuration(workout.duration), label: "Duration")
        if let cal = workout.calories, cal > 0 {
            statItem(value: Int(cal).formattedWithSeparator, label: "kcal")
        }
        if cardioSport == nil, workout.activityType.isDistanceBased {
            statItem(value: formattedDistance(max(workout.distance ?? 0, 0)), label: "km")
        }
    }

    private func statItem(value: String, label: LocalizedStringKey) -> some View {
        VStack(spacing: DS.Spacing.xxs) {
            Text(value)
                .font(.title3.weight(.semibold).monospacedDigit())
            Text(label)
                .font(.caption)
                .foregroundStyle(DS.Color.textSecondary)
        }
    }

    // MARK: - Badges

    @ViewBuilder
    private var badgesSection: some View {
        let hasMilestone = workout.milestoneDistance != nil
        let hasPR = workout.isPersonalRecord

        if hasMilestone || hasPR {
            HStack(spacing: DS.Spacing.sm) {
                if let milestone = workout.milestoneDistance {
                    WorkoutBadgeView.milestone(milestone)
                }
                if hasPR {
                    ForEach(workout.personalRecordTypes, id: \.self) { prType in
                        WorkoutBadgeView.personalRecord(prType)
                    }
                }
                Spacer()
            }
        }
    }

    // MARK: - Stats Grid

    private var statsGrid: some View {
        let hrAvg = viewModel.heartRateAverage(for: workout)
        let hrMax = viewModel.heartRateMax(for: workout)
        let showDistanceCoreMetrics = workout.activityType.isDistanceBased
        let isWalkingWorkout = workout.activityType == .walking

        return VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            VStack(spacing: DS.Spacing.xs) {
                // Heart rate avg
                if cardioSport == nil, let hrAvg {
                    statCard(
                        icon: "heart.fill",
                        iconColor: .red,
                        title: "Avg Heart Rate",
                        value: Int(hrAvg).formattedWithSeparator,
                        unit: "bpm",
                        style: .prominent
                    )
                } else if cardioSport == nil, showDistanceCoreMetrics {
                    noDataStatCard(
                        icon: "heart.fill",
                        iconColor: .red,
                        title: "Avg Heart Rate"
                    )
                }
                // Heart rate max
                if let hrMax {
                    statCard(
                        icon: "heart.fill",
                        iconColor: .red.opacity(0.7),
                        title: "Max Heart Rate",
                        value: Int(hrMax).formattedWithSeparator,
                        unit: "bpm"
                    )
                } else if showDistanceCoreMetrics {
                    noDataStatCard(
                        icon: "heart.fill",
                        iconColor: .red.opacity(0.7),
                        title: "Max Heart Rate"
                    )
                }
                // Pace
                if cardioSport == nil, let pace = workout.averagePace {
                    statCard(
                        icon: "speedometer",
                        iconColor: DS.Color.activity,
                        title: "Avg Pace",
                        value: formattedPace(pace),
                        unit: "/km"
                    )
                } else if cardioSport == nil, showDistanceCoreMetrics {
                    noDataStatCard(
                        icon: "speedometer",
                        iconColor: DS.Color.activity,
                        title: "Avg Pace"
                    )
                }
                // Elevation
                if cardioSport != .running, cardioSport != .cycling, workout.treadmillIncline == nil, let elevation = workout.elevationAscended, elevation > 0 {
                    statCard(
                        icon: "mountain.2.fill",
                        iconColor: .green,
                        title: "Elevation Gain",
                        value: Int(elevation).formattedWithSeparator,
                        unit: "m"
                    )
                }
                // Flights climbed
                if cardioSport != .stairs, let flights = workout.flightsClimbed, flights > 0 {
                    statCard(
                        icon: "figure.stairs",
                        iconColor: DS.Color.activity,
                        title: "Floors Climbed",
                        value: Int(flights).formattedWithSeparator,
                        unit: "floors"
                    )
                }
                // Step count (walking: always show with selected range)
                if isWalkingWorkout {
                    if let steps = viewModel.stepCount(for: workout, range: viewModel.selectedStepRange), steps > 0 {
                        statCard(
                            icon: "figure.walk",
                            iconColor: DS.Color.steps,
                            title: selectedStepTitle,
                            value: Int(steps).formattedWithSeparator,
                            unit: "steps"
                        )
                    } else {
                        noDataStatCard(
                            icon: "figure.walk",
                            iconColor: DS.Color.steps,
                            title: selectedStepTitle
                        )
                    }
                } else if let steps = workout.stepCount, steps > 0 {
                    statCard(
                        icon: "figure.walk",
                        iconColor: DS.Color.steps,
                        title: "Steps",
                        value: Int(steps).formattedWithSeparator,
                        unit: "steps"
                    )
                }
                // Effort score
                if let effort = viewModel.effortScore ?? workout.effortScore {
                    statCard(
                        icon: "flame.fill",
                        iconColor: .orange,
                        title: "Effort",
                        value: effort.formattedWithSeparator(fractionDigits: 1),
                        unit: "/10"
                    )
                }
                // Indoor/Outdoor
                if let isIndoor = workout.isIndoor {
                    statCard(
                        icon: isIndoor ? "building.fill" : "sun.max.fill",
                        iconColor: isIndoor ? .gray : .yellow,
                        title: "Environment",
                        value: isIndoor ? String(localized: "Indoor") : String(localized: "Outdoor"),
                        unit: ""
                    )
                } else if showDistanceCoreMetrics {
                    noDataStatCard(
                        icon: "sun.max.fill",
                        iconColor: .yellow,
                        title: "Environment"
                    )
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("workout-statistics")

            if isWalkingWorkout {
                Picker("Step Range", selection: $viewModel.selectedStepRange) {
                    ForEach(HealthKitWorkoutDetailViewModel.StepRange.allCases) { range in
                        Text(range.title).tag(range)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
    }

    private var selectedStepTitle: LocalizedStringKey {
        switch viewModel.selectedStepRange {
        case .workout: "Workout Steps"
        case .day: "Day Steps"
        case .week: "Week Steps"
        }
    }

    private enum StatStyle {
        case standard, prominent, missing
    }

    private func statCard(
        icon: String, iconColor: Color, title: LocalizedStringKey, value: String,
        unit: String, style: StatStyle = .standard
    ) -> some View {
        let stacked = style == .prominent || dynamicTypeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: DS.Spacing.md))
        return layout {
            Label {
                Text(title).foregroundStyle(.secondary)
            } icon: {
                Image(systemName: icon).foregroundStyle(iconColor)
            }
            .font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xxs) {
                Text(value)
                    .font(style == .missing ? .subheadline : (style == .prominent ? DS.Typography.heroScore : DS.Typography.cardScore))
                    .foregroundStyle(style == .missing ? Color.secondary : Color.primary)
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: stacked ? .leading : .trailing)
        }
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial, in: .rect(cornerRadius: DS.Radius.md))
        .accessibilityElement(children: .combine)
    }

    private func noDataStatCard(icon: String, iconColor: Color, title: LocalizedStringKey) -> some View {
        statCard(icon: icon, iconColor: iconColor, title: title, value: String(localized: "No data"), unit: "", style: .missing)
    }

    // MARK: - Heart Rate Chart

    private var heartRateSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Label("Heart Rate", systemImage: "heart.fill")
                .font(.headline)
                .foregroundStyle(theme.sandColor)

            if viewModel.isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 100)
            } else if let summary = viewModel.heartRateSummary, !summary.isEmpty {
                HeartRateChartView(
                    samples: summary.samples,
                    averageBPM: summary.average,
                    maxBPM: summary.max
                )
            } else {
                placeholderView(
                    icon: "waveform.path.ecg",
                    title: "No heart rate data"
                )
            }

            if let recovery = viewModel.heartRateRecovery {
                HeartRateRecoveryRow(recovery: recovery)
            }
        }
        .padding(DS.Spacing.md)
        .chartSurface(cornerRadius: DS.Radius.md, topBloomHeight: 34)
    }

    // MARK: - Weather

    @ViewBuilder
    private var weatherSection: some View {
        if workout.weatherTemperature != nil || workout.weatherCondition != nil {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Label("Weather", systemImage: "cloud.sun.fill")
                    .font(.headline)

                HStack(spacing: DS.Spacing.xl) {
                    if let temp = workout.weatherTemperature {
                        VStack(spacing: DS.Spacing.xxs) {
                            Text("\(Int(temp).formattedWithSeparator)°")
                                .font(.title2.weight(.semibold).monospacedDigit())
                            Text("Temp")
                                .font(.caption)
                                .foregroundStyle(DS.Color.textSecondary)
                        }
                    }
                    if let condition = workout.weatherCondition {
                        VStack(spacing: DS.Spacing.xxs) {
                            Image(systemName: weatherIcon(for: condition))
                                .font(.title2)
                            Text("Condition")
                                .font(.caption)
                                .foregroundStyle(DS.Color.textSecondary)
                        }
                    }
                    if let humidity = workout.weatherHumidity {
                        VStack(spacing: DS.Spacing.xxs) {
                            Text("\(Int(humidity).formattedWithSeparator)%")
                                .font(.title2.weight(.semibold).monospacedDigit())
                            Text("Humidity")
                                .font(.caption)
                                .foregroundStyle(DS.Color.textSecondary)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DS.Spacing.md)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("healthkit-workout-weather-section")
        }
    }

    // MARK: - Helpers

    private func placeholderView(icon: String, title: LocalizedStringKey) -> some View {
        VStack(spacing: DS.Spacing.sm) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(.tertiary)
            Text(title)
                .font(.caption)
                .foregroundStyle(DS.Color.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 100)
    }

    private func formattedDuration(_ interval: TimeInterval) -> String {
        let totalMinutes = Int(interval) / 60
        if totalMinutes >= 60 {
            let hours = totalMinutes / 60
            let mins = totalMinutes % 60
            return String(localized: "\(hours)h \(mins)min")
        }
        return String(localized: "\(totalMinutes)min")
    }

    private func formattedDistance(_ meters: Double) -> String {
        let km = meters / 1000.0
        if km >= 10 {
            return km.formattedWithSeparator(fractionDigits: 1)
        }
        return km.formattedWithSeparator(fractionDigits: 2)
    }

    private func formattedPace(_ secPerKm: Double) -> String {
        let totalSeconds = Int(secPerKm)
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return "\(minutes)'\(String(format: "%02d", seconds))\""
    }

    /// Maps HKWeatherCondition rawValue to SF Symbol.
    private func weatherIcon(for conditionRaw: Int) -> String {
        switch conditionRaw {
        case 1: "sun.max.fill"           // clear
        case 2: "sun.min.fill"           // fair
        case 3: "cloud.sun.fill"         // partlyCloudy
        case 4: "cloud.fill"             // mostlyCloudy
        case 5: "smoke.fill"             // cloudy
        case 6: "cloud.fog.fill"         // foggy
        case 7: "sun.haze.fill"          // haze
        case 8: "wind"                   // windy
        case 9: "wind"                   // blustery
        case 10: "aqi.medium"            // smoky
        case 11: "aqi.low"              // dust
        case 12: "cloud.snow.fill"       // snow
        case 13: "cloud.hail.fill"       // hail
        case 14: "cloud.sleet.fill"      // sleet
        case 15: "cloud.drizzle.fill"    // freezingDrizzle
        case 16: "cloud.rain.fill"       // freezingRain
        case 17: "cloud.hail.fill"       // mixedRainAndHail
        case 18: "cloud.snow.fill"       // mixedRainAndSnow
        case 19: "cloud.sleet.fill"      // mixedRainAndSleet
        case 20: "cloud.snow.fill"       // mixedSnowAndSleet
        case 21: "cloud.drizzle.fill"    // drizzle
        case 22: "cloud.rain.fill"       // scatteredShowers
        case 23: "cloud.heavyrain.fill"  // showers
        case 24: "cloud.bolt.rain.fill"  // thunderstorms
        case 25: "tropicalstorm"         // tropicalStorm
        case 26: "hurricane"             // hurricane
        case 27: "tornado"               // tornado
        default: "cloud.fill"
        }
    }
}

private struct WorkoutZoneDistributionView: View {
    let distribution: WorkoutZoneDistribution

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            HStack(alignment: .firstTextBaseline) {
                Label("Heart Rate Zones", systemImage: "heart.fill")
                    .font(.headline)
                Spacer(minLength: DS.Spacing.sm)
                Text(sourceLabel)
                    .font(.caption)
                    .foregroundStyle(DS.Color.textSecondary)
                    .accessibilityIdentifier("healthkit-workout-zones-source")
            }

            if distribution.source == .estimated {
                Text("Estimated using a \(Int(HeartRateZoneCalculator.defaultMaxHR)) bpm maximum heart rate.")
                    .font(.caption)
                    .foregroundStyle(DS.Color.textSecondary)
                    .accessibilityIdentifier("healthkit-workout-zones-estimate-method")
            }

            ForEach(distribution.zones) { zone in
                zoneRow(zone)
            }
        }
        .padding(DS.Spacing.md)
        .chartSurface(cornerRadius: DS.Radius.md, topBloomHeight: 34)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("healthkit-workout-zones-section")
    }

    private func zoneRow(_ zone: WorkoutZoneDistribution.Zone) -> some View {
        let color = color(for: zone.index)
        return VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.sm) {
                Text("Zone \(zone.index)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(color)
                Spacer(minLength: DS.Spacing.xs)
                Text(durationText(zone.durationSeconds))
                    .font(.caption.monospacedDigit())
                Text(zone.percentage.formatted(.percent.precision(.fractionLength(0))))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(DS.Color.textSecondary)
                    .frame(minWidth: 36, alignment: .trailing)
            }
            Text(bpmRange(for: zone))
                .font(.caption)
                .foregroundStyle(DS.Color.textSecondary)
            ProgressView(value: zone.percentage)
                .tint(color)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("healthkit-workout-zone-\(zone.index)")
    }

    private var sourceLabel: LocalizedStringKey {
        switch distribution.source {
        case .system: "System zones"
        case .user: "Custom zones"
        case .app: "App zones"
        case .estimated: "Estimated zones"
        case .unknown: "Zone source unknown"
        }
    }

    private func bpmRange(for zone: WorkoutZoneDistribution.Zone) -> String {
        let minimum = zone.minimumBPM.flatMap { $0.isFinite && (0..<1000).contains($0) ? Int($0.rounded()) : nil }
        let maximum = zone.maximumBPM.flatMap { $0.isFinite && (0..<1000).contains($0) ? Int($0.rounded()) : nil }
        switch (minimum, maximum) {
        case let (minimum?, maximum?):
            return String(localized: "\(minimum)–\(maximum) bpm")
        case let (minimum?, nil):
            return String(localized: "From \(minimum) bpm")
        case let (nil, maximum?):
            return String(localized: "Below \(maximum) bpm")
        case (nil, nil):
            return String(localized: "Range unavailable")
        }
    }

    private func durationText(_ seconds: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = seconds >= 3600 ? [.hour, .minute, .second] : [.minute, .second]
        formatter.unitsStyle = .abbreviated
        formatter.zeroFormattingBehavior = .pad
        return formatter.string(from: seconds) ?? "—"
    }

    private func color(for index: Int) -> Color {
        switch index {
        case 1: DS.Color.zone1
        case 2: DS.Color.zone2
        case 3: DS.Color.zone3
        case 4: DS.Color.zone4
        case 5: DS.Color.zone5
        default: DS.Color.heartRate
        }
    }
}

#Preview("Workout zones") {
    ScrollView {
        WorkoutZoneDistributionView(
            distribution: WorkoutZoneDistribution(
                source: .user,
                bins: [
                    .init(index: 1, minimumBPM: nil, maximumBPM: 120, durationSeconds: 180),
                    .init(index: 2, minimumBPM: 120, maximumBPM: 145, durationSeconds: 600),
                    .init(index: 3, minimumBPM: 145, maximumBPM: 165, durationSeconds: 420),
                    .init(index: 4, minimumBPM: 165, maximumBPM: nil, durationSeconds: 60)
                ]
            )
        )
        .padding()
    }
}
