import SwiftUI
import SwiftData

/// Detail view for a single exercise session, showing set data + HealthKit heart rate chart.
struct ExerciseSessionDetailView: View {
    let record: ExerciseRecord
    var activityType: WorkoutActivityType = .other
    var displayName: String?
    var equipment: Equipment?
    var showHistoryLink: Bool = true
    var presentsHistoryFromInspector: Bool = false

    /// Resolved title: explicit displayName → record.exerciseType fallback
    private var resolvedTitle: String {
        if let name = displayName, !name.isEmpty { return name }
        return record.exerciseType
    }

    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var isCompactHistoryPresented = false
    @State private var heartRateSummary: HeartRateSummary?
    @State private var heartRateRecovery: HeartRateRecovery?
    @State private var isLoadingHR = false
    @State private var hrError: String?
    @State private var cardioRoute: [WorkoutRoutePoint] = []
    @State private var savedFormReports: [SavedExerciseFormReport] = []
    @State private var selectedFormReport: SavedExerciseFormReport?

    private let heartRateService = HeartRateQueryService(manager: .shared)


    var body: some View {
        GeometryReader { viewport in
            detailScroll(width: viewport.size.width)
        }
        .background { DetailWaveBackground() }
        .englishNavigationTitle(resolvedTitle)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await loadHeartRate()
        }
        .task(id: record.id) {
            savedFormReports = await ExerciseFormReportStore.shared.listAsync().filter { $0.recordID == record.id }
        }
        .sheet(item: $selectedFormReport, onDismiss: {
            Task {
                savedFormReports = await ExerciseFormReportStore.shared.listAsync().filter { $0.recordID == record.id }
            }
        }) { saved in
            ExerciseFormReportView(saved: saved)
                .presentationSizing(.page)
        }
        // Keep presentation ownership stable when an inspector changes width.
        .sheet(isPresented: $isCompactHistoryPresented) {
            if let defID = record.exerciseDefinitionID, !defID.isEmpty {
                NavigationStack {
                    ExerciseHistoryView(
                        exerciseDefinitionID: defID,
                        exerciseName: record.exerciseType,
                        navigationName: resolvedTitle,
                        isPresentedInSheet: true
                    )
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { isCompactHistoryPresented = false }
                                    .accessibilityIdentifier("exercise-history-close")
                            }
                        }
                }
            }
        }
    }

    private func detailScroll(width: CGFloat) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                sessionHeader
                WorkoutNoteSection(exerciseID: record.exerciseDefinitionID, reflection: record.memo, record: record)
                if let sport = cardioSport {
                    let distanceMeters = normalizedDistanceKm(record.distance).map { $0 * 1_000 }
                    CardioWorkoutDetailSection(
                        sport: sport, workoutID: record.healthKitWorkoutID, record: record, workoutDate: record.date,
                        duration: record.duration,
                        pace: record.averagePaceSecondsPerKm ?? distanceMeters.flatMap { meters in
                            record.duration > 0 ? record.duration * 1_000 / meters : nil
                        },
                        speed: record.duration > 0 ? distanceMeters.map { $0 / record.duration } : nil,
                        elevation: record.treadmillIncline == nil ? record.elevationGainMeters : nil,
                        floors: record.floorsAscended, isStairMachine: resolvedActivityType == .stairClimbing,
                        heartRateAverage: heartRateSummary?.average,
                        heartRateSamples: heartRateSummary?.samples ?? [], route: cardioRoute, viewportWidth: width
                    ) {
                        heartRateSection
                    }
                }
                if resolvedActivityType.isAtlasSupported {
                    CardioAtlasSection(
                        session: CardioAtlasSession(
                            id: record.id.uuidString, activityType: resolvedActivityType, date: record.date,
                            duration: record.duration, distanceMeters: record.distance.map { $0 * 1_000 }
                        ),
                        shareMetrics: CardioShareMetrics(
                            pace: record.averagePaceSecondsPerKm, heartRate: heartRateSummary?.average
                        ),
                        localRecordID: record.id,
                        healthKitWorkoutID: record.healthKitWorkoutID,
                        onRouteChange: cardioSport == nil ? nil : { cardioRoute = $0 }
                    )
                }
                cardioMetricsSection
                if cardioSport != .stairs {
                    CardioMachineLevelHistoryView(
                        changes: record.cardioMachineLevelChanges, duration: record.duration
                    )
                }
                if let incline = record.treadmillIncline {
                    TreadmillInclineHistoryView(
                        incline: incline, duration: record.duration, estimatedAscentMeters: record.elevationGainMeters
                    )
                }
                healthKitBadge
                WorkoutCompletedSetsSection(sets: record.completedSets)
                if !savedFormReports.isEmpty {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        Text("Form analysis").font(.headline)
                        ForEach(savedFormReports) { saved in
                            Button {
                                selectedFormReport = saved
                            } label: {
                                HStack {
                                    Text(saved.report.createdAt, style: .date)
                                    Image(systemName: saved.hasVideo ? "video.fill" : "chart.bar.doc.horizontal")
                                        .accessibilityLabel(saved.hasVideo ? "Video saved" : "Report only")
                                    Spacer()
                                    if let setID = saved.setID,
                                       let workoutSet = record.completedSets.first(where: { $0.id == setID }) {
                                        Text("Set \(workoutSet.setNumber)")
                                    }
                                    Image(systemName: "chevron.right")
                                }
                            }
                            .accessibilityIdentifier("exercise-form-report-\(saved.id.uuidString)")
                        }
                    }
                }
                if cardioSport == nil { heartRateSection }
                calorieSection
                viewHistoryLink
            }
            .padding(.horizontal, DS.Spacing.lg)
            .frame(width: width, alignment: .leading)
        }
        .frame(width: width, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("exercise-session-detail-scroll")
    }

    // MARK: - Header

    private var resolvedActivityType: WorkoutActivityType {
        if activityType != .other { return activityType }
        return WorkoutActivityType(rawValue: record.exerciseType)
            ?? record.exerciseDefinitionID.flatMap { WorkoutActivityType(rawValue: $0) }
            ?? WorkoutActivityType.infer(from: record.exerciseDefinitionID ?? "")
            ?? WorkoutActivityType.infer(from: record.exerciseType)
            ?? .other
    }

    private var cardioSport: CardioDetailSport? { CardioDetailSport(resolvedActivityType) }

    private var sessionHeader: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            let headerLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.md))
                : AnyLayout(HStackLayout(spacing: DS.Spacing.md))
            headerLayout {
                Group {
                    if let equipment {
                        equipment.svgIcon(size: 28)
                    } else {
                        Image(systemName: activityType.iconName)
                            .font(.system(size: 28))
                            .frame(width: 28, height: 28)
                    }
                }
                .foregroundStyle(activityType.color)

                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(resolvedTitle)
                        .font(.title2.weight(.semibold))
                    Text(record.date, style: .date)
                        .font(.subheadline)
                        .foregroundStyle(DS.Color.textSecondary)
                    Text(record.date, style: .time)
                        .font(.caption)
                        .foregroundStyle(DS.Color.textSecondary)
                }

                if !dynamicTypeSize.isAccessibilitySize { Spacer() }
            }

            let distance = cardioSport == .running || cardioSport == .cycling
                ? normalizedDistanceKm(record.distance) : nil
            if distance != nil || record.duration > 0 || record.bestCalories != nil {
                CardioSummaryLayout {
                    if let distance {
                        VStack {
                            Text(distance.formattedWithSeparator(fractionDigits: 2))
                                .font(.title3.weight(.semibold).monospacedDigit())
                            Text("km")
                                .font(.caption)
                                .foregroundStyle(DS.Color.textSecondary)
                        }
                    }
                    if record.duration > 0 {
                        VStack {
                            Text(formattedDuration(record.duration))
                                .font(.title3.weight(.semibold).monospacedDigit())
                            Text("Duration")
                                .font(.caption)
                                .foregroundStyle(DS.Color.textSecondary)
                        }
                    }
                    if let cal = record.bestCalories, cal > 0, cal < 5000 {
                        VStack {
                            Text(Int(cal).formattedWithSeparator)
                                .font(.title3.weight(.semibold).monospacedDigit())
                            Text("kcal")
                                .font(.caption)
                                .foregroundStyle(DS.Color.textSecondary)
                        }
                    }
                }
                .padding(.top, DS.Spacing.xs)
            }
        }
        .padding(DS.Spacing.lg)
        .workoutSummarySurface(cornerRadius: DS.Radius.md)
    }

    // MARK: - HealthKit Badge

    private var hasCardioMetrics: Bool {
        let includesDistance = cardioSport != .running && cardioSport != .cycling
        return (includesDistance && (record.distance ?? 0) > 0)
            || (record.stepCount ?? 0) > 0
            || (includesDistance && (record.averagePaceSecondsPerKm ?? 0) > 0)
            || (record.averageCadenceStepsPerMinute ?? 0) > 0
            || (includesDistance && (record.elevationGainMeters ?? 0) > 0)
            || (cardioSport != .stairs && (
                (record.floorsAscended ?? 0) > 0 || (record.cardioMachineLevelAverage ?? 0) > 0
                    || (record.cardioMachineLevelMax ?? 0) > 0
            ))
    }

    @ViewBuilder
    private var cardioMetricsSection: some View {
        if hasCardioMetrics {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Label(cardioSport == nil ? "Cardio Metrics" : "Additional Metrics", systemImage: "figure.run")
                    .font(.headline)
                    .foregroundStyle(theme.sandColor)

                HStack(spacing: DS.Spacing.sm) {
                    if cardioSport != .running, cardioSport != .cycling, let distanceKm = normalizedDistanceKm(record.distance) {
                        cardioMetricCard(
                            title: "Distance",
                            value: String(format: "%.2f km", distanceKm),
                            icon: "location.fill"
                        )
                    }

                    if let steps = record.stepCount, steps > 0 {
                        cardioMetricCard(
                            title: "Steps",
                            value: steps.formattedWithSeparator,
                            icon: "figure.walk"
                        )
                    }
                }

                HStack(spacing: DS.Spacing.sm) {
                    if cardioSport != .running, cardioSport != .cycling, let pace = record.averagePaceSecondsPerKm, pace > 0 {
                        cardioMetricCard(
                            title: "Avg Pace",
                            value: "\(formattedPace(pace)) /km",
                            icon: "speedometer"
                        )
                    }

                    if let cadence = record.averageCadenceStepsPerMinute, cadence > 0 {
                        cardioMetricCard(
                            title: "Cadence",
                            value: "\(Int(cadence).formattedWithSeparator) spm",
                            icon: "gauge.with.dots.needle.50percent"
                        )
                    }
                }

                HStack(spacing: DS.Spacing.sm) {
                    if cardioSport != .stairs, let averageLevel = record.cardioMachineLevelAverage, averageLevel > 0 {
                        cardioMetricCard(
                            title: "Avg Level",
                            value: averageLevel.formatted(.number.precision(.fractionLength(1))),
                            icon: "sum"
                        )
                    }

                    if cardioSport != .stairs, let maxLevel = record.cardioMachineLevelMax, maxLevel > 0 {
                        cardioMetricCard(
                            title: "Max Level",
                            value: maxLevel.formattedWithSeparator,
                            icon: "arrow.up.circle.fill"
                        )
                    }
                }

                HStack(spacing: DS.Spacing.sm) {
                    if cardioSport != .running, cardioSport != .cycling, record.treadmillIncline == nil, let elevation = record.elevationGainMeters, elevation > 0 {
                        cardioMetricCard(
                            title: "Elevation Gain",
                            value: "\(Int(elevation).formattedWithSeparator) m",
                            icon: "mountain.2.fill"
                        )
                    } else if cardioSport != .stairs, let floors = record.floorsAscended, floors > 0 {
                        cardioMetricCard(
                            title: "Floors",
                            value: "\(Int(floors).formattedWithSeparator)",
                            icon: "figure.stair.stepper"
                        )
                    }
                }
            }
            .padding(DS.Spacing.md)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
        }
    }

    private func cardioMetricCard(title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Label(title, systemImage: icon)
                .font(.caption)
                .foregroundStyle(DS.Color.textSecondary)
            Text(value)
                .font(.subheadline.weight(.semibold).monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.sm)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.sm))
    }

    @ViewBuilder
    private var healthKitBadge: some View {
        if hasHealthKitLink {
            HStack(spacing: DS.Spacing.xs) {
                Image(systemName: "heart.fill")
                    .font(.caption2)
                    .foregroundStyle(.red)
                Text("Linked to Apple Health")
                    .font(.caption)
                    .foregroundStyle(DS.Color.textSecondary)
            }
            .padding(.horizontal, DS.Spacing.sm)
            .padding(.vertical, DS.Spacing.xxs)
            .background(.red.opacity(DS.Opacity.light), in: Capsule())
        }
    }

    // MARK: - Sets

    // MARK: - Heart Rate

    private var hasHealthKitLink: Bool {
        guard let id = record.healthKitWorkoutID else { return false }
        return !id.isEmpty
    }

    private var heartRateSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Label("Heart Rate", systemImage: "heart.fill")
                .font(.headline)
                .foregroundStyle(theme.sandColor)

            if !hasHealthKitLink {
                placeholderView(
                    icon: "heart.slash",
                    title: "Not linked to Apple Health",
                    subtitle: "Wear Apple Watch during workout to record heart rate"
                )
            } else if isLoadingHR {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 100)
            } else if let summary = heartRateSummary, !summary.isEmpty {
                HeartRateChartView(
                    samples: summary.samples,
                    averageBPM: summary.average,
                    maxBPM: summary.max
                )
            } else if let error = hrError {
                placeholderView(icon: "exclamationmark.triangle", title: error)
            } else {
                placeholderView(icon: "waveform.path.ecg", title: "No heart rate data available")
            }

            if let recovery = heartRateRecovery {
                HeartRateRecoveryRow(recovery: recovery)
            }
        }
        .padding(DS.Spacing.md)
        .chartSurface(cornerRadius: DS.Radius.md, topBloomHeight: 34)
    }

    /// Reusable placeholder view for empty/error states in the heart rate section.
    private func placeholderView(icon: String, title: String, subtitle: String? = nil) -> some View {
        VStack(spacing: DS.Spacing.sm) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(.tertiary)
            Text(title)
                .font(.caption)
                .foregroundStyle(DS.Color.textSecondary)
                .multilineTextAlignment(.center)
            if let subtitle {
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 100)
    }

    // MARK: - Calories

    private var calorieSection: some View {
        Group {
            if let calories = record.bestCalories, calories > 0, calories < 5000 {
                HStack {
                    Label("Calories", systemImage: "flame.fill")
                        .font(.subheadline)
                    Spacer()
                    Text("\(calories, specifier: "%.1f") kcal")
                        .font(.subheadline.weight(.semibold))
                }
                .padding(DS.Spacing.md)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.sm))
            }
        }
    }

    // MARK: - View History Link

    @ViewBuilder
    private var viewHistoryLink: some View {
        if showHistoryLink, let defID = record.exerciseDefinitionID, !defID.isEmpty {
            if presentsHistoryFromInspector && horizontalSizeClass == .compact {
                Button { isCompactHistoryPresented = true } label: { historyLinkLabel }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("exercise-session-view-history")

            } else {
                NavigationLink {
                    ExerciseHistoryView(
                        exerciseDefinitionID: defID,
                        exerciseName: record.exerciseType,
                        navigationName: resolvedTitle
                    )
                } label: { historyLinkLabel }
                .buttonStyle(.plain)
                .accessibilityIdentifier("exercise-session-view-history")
            }
        }
    }

    private var historyLinkLabel: some View {
        HStack {
            Label("View All Sessions", systemImage: "clock.arrow.circlepath")
                .font(.subheadline)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(DS.Spacing.md)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.sm))
    }

    // MARK: - Data Loading

    private func loadHeartRate() async {
        guard hasHealthKitLink,
              let workoutID = record.healthKitWorkoutID else { return }

        isLoadingHR = true

        async let summaryResult = heartRateService.fetchHeartRateSummary(forWorkoutID: workoutID)
        async let recoveryResult = heartRateService.fetchHeartRateRecovery(forWorkoutID: workoutID)

        do {
            let summary = try await summaryResult
            guard !Task.isCancelled else {
                isLoadingHR = false
                return
            }
            heartRateSummary = summary
        } catch {
            guard !Task.isCancelled else {
                isLoadingHR = false
                return
            }
            hrError = String(localized: "Could not load heart rate data")
        }

        let recovery = try? await recoveryResult
        guard !Task.isCancelled else {
            isLoadingHR = false
            return
        }
        heartRateRecovery = recovery
        isLoadingHR = false
    }

    // MARK: - Formatting


    private func formattedDuration(_ interval: TimeInterval) -> String {
        let totalMinutes = Int(interval) / 60
        if totalMinutes >= 60 {
            let hours = totalMinutes / 60
            let mins = totalMinutes % 60
            return String(localized: "\(hours)h \(mins)min")
        }
        return String(localized: "\(totalMinutes)min")
    }

    private func formattedPace(_ pace: Double) -> String {
        guard pace > 0, pace.isFinite, pace < 3600 else { return "--:--" }
        let mins = Int(pace) / 60
        let secs = Int(pace) % 60
        return String(format: "%d:%02d", mins, secs)
    }

    /// Legacy records can contain either km or meters. Keep the same heuristic used in ActivityViewModel.
    private func normalizedDistanceKm(_ rawDistance: Double?) -> Double? {
        guard let distance = rawDistance, distance > 0, distance.isFinite else { return nil }
        if distance <= 500 {
            return distance
        }
        return distance / 1000.0
    }
}

struct WorkoutCompletedSetsSection: View {
    let sets: [WorkoutSet]
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage(WeightUnit.storageKey) private var weightUnitRaw = WeightUnit.kg.rawValue

    private var weightUnit: WeightUnit {
        WeightUnit(rawValue: weightUnitRaw) ?? .kg
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text("Sets")
                .font(.headline)

            if sets.isEmpty {
                Text("No set data recorded")
                    .font(.subheadline)
                    .foregroundStyle(DS.Color.textSecondary)
            } else {
                ForEach(sets, id: \.id) { workoutSet in
                    setRow(workoutSet)
                }
            }
        }
    }

    private func setRow(_ workoutSet: WorkoutSet) -> some View {
        let rowLayout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.sm))
            : AnyLayout(HStackLayout())
        let valuesLayout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.md))
        return rowLayout {
            Text("Set \(workoutSet.setNumber)")
                .font(.subheadline.weight(.medium))

            if !dynamicTypeSize.isAccessibilitySize { Spacer() }

            valuesLayout {
                if let weight = workoutSet.weight {
                    Text("\(formattedWeight(weight)) \(weightUnit.displayName)")
                        .font(.subheadline.monospacedDigit())
                }
                if let reps = workoutSet.reps {
                    Text("\(reps.formattedWithSeparator) reps")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(DS.Color.textSecondary)
                }
                if let rpe = workoutSet.rpe, let level = RPELevel.validate(rpe) {
                    Text("RPE \(RPELevel(value: level).displayLabel)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(DS.Color.warmGlow)
                }
            }
        }
        .padding(DS.Spacing.md)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.sm))
    }

    private func formattedWeight(_ kg: Double) -> String {
        weightUnit.fromKg(kg).formatted(.number.precision(.fractionLength(0...1)))
    }
}

extension EnvironmentValues {
    @Entry var workoutRecordIsReadOnly = false
}
