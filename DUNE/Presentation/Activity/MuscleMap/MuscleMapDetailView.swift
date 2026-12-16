import SwiftUI

/// Detail view for the Muscle Map — combines recovery status and volume analysis.
/// Push-navigated from Activity tab when tapping the muscle map area.
struct MuscleMapDetailView: View {
    let fatigueStates: [MuscleFatigueState]
    let evidence: MuscleMapEvidence?
    let library: ExerciseLibraryQuerying

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var viewModel = MuscleMapDetailViewModel()
    @State private var showing3DMap = false
    @State private var selected3DMuscle: MuscleGroup?
    @State private var mapMode: MuscleRecoveryMapView.MapMode = .recovery
    @State private var volumeDays = 14
    @State private var showsRecoveryEvidence = false
    @State private var showsAllAnalysis = false
    @State private var originalWorkout: MuscleMapEvidence.Record?

    // Temporary A04 availability gate; retain the 3D destination for a later release.
    private let is3DMuscleMapEntryAvailable = false

    init(
        fatigueStates: [MuscleFatigueState],
        evidence: MuscleMapEvidence? = nil,
        library: ExerciseLibraryQuerying = ExerciseLibraryService.shared
    ) {
        self.fatigueStates = fatigueStates
        self.evidence = evidence
        self.library = library
    }

    var body: some View {
        paneLayout
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("activity-musclemap-detail-screen")
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Muscle Map")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showing3DMap) {
            MuscleMap3DView(
                fatigueStates: fatigueStates,
                highlightedMuscle: selected3DMuscle
            )
        }
        .navigationDestination(isPresented: Binding(
            get: { originalWorkout != nil },
            set: { if !$0 { originalWorkout = nil } }
        )) {
            if let originalWorkout { A03WorkoutRecordView(record: originalWorkout) }
        }
        .task(id: evidence?.recoveryCalculatedAt) {
            viewModel.loadData(fatigueStates: fatigueStates)
        }
        .onChange(of: viewModel.selectedMuscle) { _, _ in showsRecoveryEvidence = false }
        .onChange(of: mapMode) { _, _ in showsRecoveryEvidence = false }
    }

    @ViewBuilder
    private var paneLayout: some View {
        if sizeClass == .regular {
            AdaptivePaneView {
                ScrollView { mapContent }
                    .accessibilityIdentifier("musclemap-detail-map-scroll")
            } secondary: {
                ScrollView { summaryContent }
                    .accessibilityIdentifier("musclemap-detail-summary-scroll")
            }
        } else {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 0) {
                        mapContent
                        summaryContent
                    }
                }
                .accessibilityIdentifier("musclemap-detail-map-scroll")
            }
        }
    }

    private var mapContent: some View {
        VStack(spacing: DS.Spacing.lg) {
            if sizeClass != .regular && evidence == nil {
                recoveryHeader
            }

            // The evidence route presents status and the original selectable SVGs together.
            Group {
                if evidence != nil {
                    A03TrainingHero { _ in mapView }
                } else {
                    StandardCard(padding: DS.Spacing.md) { mapView }
                }
            }

            Button {
                showing3DMap = true
            } label: {
                Label("3D Muscle Map", systemImage: "cube")
            }
            .buttonStyle(.bordered)
            .disabled(!is3DMuscleMapEntryAvailable)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(DS.Spacing.lg)
        .frame(maxWidth: 680)
        .frame(maxWidth: .infinity)
    }

    private var mapView: some View {
        MuscleRecoveryMapView(
            fatigueStates: fatigueStates,
            isExpanded: true,
            recoverySummaryStates: observedRecoveryStates,
            modeSelection: $mapMode,
            selectedMuscle: evidence == nil ? nil : selectedMuscle,
            showsUnrecordedSets: evidence.map { $0.availability(for: 7) != .available } ?? false,
            detailRecovery: evidence.map(selectedRecovery),
            onMuscleSelected: { muscle in
                withAnimation(reduceMotion ? nil : DS.Animation.snappy) {
                    let clearsSelection = evidence == nil && viewModel.selectedMuscle == muscle
                    viewModel.selectedMuscle = clearsSelection ? nil : muscle
                }
                selected3DMuscle = muscle
                if is3DMuscleMapEntryAvailable && sizeClass != .regular { showing3DMap = true }
            }
        )
    }

    private var summaryContent: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xl) {
            if let evidence {
                A03RecordedVolumeCard(
                    muscle: selectedMuscle,
                    evidence: evidence,
                    days: $volumeDays,
                    openRecord: { originalWorkout = $0 }
                )
            } else if sizeClass == .regular {
                recoveryHeader
            }

            if evidence != nil {
                Button {
                    withAnimation(reduceMotion ? nil : DS.Animation.snappy) { showsAllAnalysis.toggle() }
                } label: {
                    HStack {
                        Text("All Muscle Analysis")
                            .font(.headline)
                        Spacer()
                        Image(systemName: showsAllAnalysis ? "chevron.up" : "chevron.down")
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("a03-analysis")
                .accessibilityValue(showsAllAnalysis ? Text("Expanded") : Text("Collapsed"))
            }

            if evidence == nil || showsAllAnalysis {
                detailedAnalysis
            }
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.vertical, DS.Spacing.lg)
        .frame(maxWidth: 680)
        .frame(maxWidth: .infinity)
    }

    private var detailedAnalysis: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xl) {
            // Keep the original calculation and exercise suggestions accessible.
            if let muscle = viewModel.selectedMuscle {
                MuscleDetailPopover(
                    muscle: muscle,
                    fatigueState: viewModel.fatigueByMuscle[muscle],
                    library: library,
                    isInline: true
                )
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("musclemap-detail-selected-muscle")
                .overlay {
                    RoundedRectangle(cornerRadius: DS.Radius.md)
                        .strokeBorder(DS.Color.activity.opacity(0.45), lineWidth: 1)
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            // Volume Analysis
            SectionGroup(title: "Volume Analysis", icon: "chart.bar.fill", iconColor: DS.Color.activity) {
                if viewModel.totalWeeklySets > 0 {
                    VolumeBreakdownSection(
                        sortedMuscleVolumes: viewModel.sortedMuscleVolumes,
                        totalWeeklySets: viewModel.totalWeeklySets,
                        trainedCount: viewModel.trainedCount,
                        balanceInfo: viewModel.balanceInfo,
                        weeklySetGoal: Binding(
                            get: { viewModel.weeklySetGoal },
                            set: { viewModel.setWeeklySetGoal($0) }
                        )
                    )
                } else {
                    ContentUnavailableView(
                        "No Volume Data",
                        systemImage: "figure.strengthtraining.traditional",
                        description: Text("Start recording workouts to see muscle volume analysis.")
                    )
                }
            }
            .accessibilityIdentifier("musclemap-detail-volume-section")

            // Recovery Overview
            SectionGroup(title: "Recovery Status", icon: "heart.text.clipboard", iconColor: DS.Color.activity) {
                RecoveryOverviewSection(
                    fatigueStates: observedRecoveryStates,
                    recoveredCount: observedRecoveredCount,
                    overworkedMuscles: viewModel.overworkedMuscles,
                    nextRecovery: viewModel.nextRecovery.flatMap { next in
                        observedRecoveryStates.contains { $0.muscle == next.muscle } ? next : nil
                    }
                )
            }
            .accessibilityIdentifier("musclemap-detail-recovery-section")
        }
    }

    private var selectedMuscle: MuscleGroup { viewModel.selectedMuscle ?? .quadriceps }

    private func selectedRecovery(_ evidence: MuscleMapEvidence) -> A03MuscleRecoveryCard {
        A03MuscleRecoveryCard(
            muscle: selectedMuscle,
            fatigue: fatigueStates.last { $0.muscle == selectedMuscle },
            evidence: evidence,
            showsEvidence: $showsRecoveryEvidence,
            weeklyMode: mapMode == .volume,
            openRecord: { originalWorkout = $0 }
        )
    }

    private var observedRecoveryStates: [MuscleFatigueState] {
        fatigueStates.filter { $0.fatigueLevel != .noData }
    }

    private var observedRecoveredCount: Int {
        observedRecoveryStates.filter(\.isRecovered).count
    }

    private var recoveryHeader: some View {
        A03MuscleMapHeader(
            recoveredCount: observedRecoveredCount,
            observedCount: observedRecoveryStates.count
        )
    }
}

/// A03's local recovery summary reads both counts from the same observed states.
private struct A03MuscleMapHeader: View {
    let recoveredCount: Int
    let observedCount: Int

    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    private var palette: ScoreHeroPalette { ScoreHeroPalette(theme: theme, colorScheme: colorScheme) }

    var body: some View {
        HStack(spacing: DS.Spacing.md) {
            Image(systemName: "heart.text.clipboard")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(palette.ink)
                .frame(width: 44, height: 44)
                .background(palette.ink.opacity(0.12), in: RoundedRectangle(cornerRadius: DS.Radius.sm))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text("Recovery Status")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.muted)
                    .accessibilityAddTraits(.isHeader)
                if observedCount == 0 {
                    Text("Start training to track recovery")
                        .font(.headline)
                        .foregroundStyle(palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("\(recoveredCount.formatted())/\(observedCount.formatted()) muscles ready")
                        .font(.title.weight(.bold).monospacedDigit())
                        .foregroundStyle(palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(DS.Spacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous)
                .fill(palette.surface)
                .overlay {
                    RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous)
                        .strokeBorder(palette.border, lineWidth: 1)
                }
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("musclemap-detail-header")
    }
}
