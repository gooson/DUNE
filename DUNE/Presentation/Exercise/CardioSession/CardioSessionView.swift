import SwiftUI
import SwiftData

/// Full-screen cardio session with real-time timer and measured cardio metrics.
struct CardioSessionView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var viewModel: CardioSessionViewModel
    @State private var showEndConfirmation = false
    @State private var showSummary = false
    @State private var equipmentSessionID = UUID()

    private let fitnessMachine: FitnessMachineService?

    let exercise: ExerciseDefinition
    let stairProgram: StairIntervalProgram?
    let onRecordSaved: ((UUID) -> Void)?
    let onComplete: () -> Void

    init(
        exercise: ExerciseDefinition, activityType: WorkoutActivityType, isOutdoor: Bool,
        initialIncline: Double? = nil,
        stairProgram: StairIntervalProgram? = nil,
        fitnessMachine: FitnessMachineService? = nil,
        onRecordSaved: ((UUID) -> Void)? = nil,
        onComplete: @escaping () -> Void
    ) {
        self.exercise = exercise
        self.stairProgram = stairProgram
        self.fitnessMachine = fitnessMachine
        self.onRecordSaved = onRecordSaved
        self.onComplete = onComplete
        self._viewModel = State(initialValue: CardioSessionViewModel(
            exercise: exercise,
            activityType: activityType,
            isOutdoor: isOutdoor,
            initialIncline: initialIncline
        ))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: DS.Spacing.xl) {
                headerBar
                primaryMetric
                if let fitnessMachine {
                    FitnessMachineLiveCard(machine: fitnessMachine)
                }
                if let stairProgram { stairIntervalCard(stairProgram) }
                if viewModel.supportsMachineLevel {
                    machineLevelControl
                }
                if viewModel.supportsTreadmillIncline {
                    TreadmillInclineButton(percent: viewModel.treadmillInclinePercent, onChange: viewModel.setTreadmillIncline)
                }
                if viewModel.showsDistance {
                    distanceSection
                }
                secondaryMetrics
                if showsEnvironmentSwitch {
                    CardioCurrentEnvironmentView(session: viewModel)
                } else if !dynamicTypeSize.isAccessibilitySize {
                    controlButtons
                }
            }
            .padding(.horizontal, DS.Spacing.lg)
            .padding(.bottom, DS.Spacing.lg)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if dynamicTypeSize.isAccessibilitySize || showsEnvironmentSwitch {
                controlButtons
                    .padding(.horizontal, DS.Spacing.lg)
                    .padding(.vertical, DS.Spacing.sm)
                    .background(.regularMaterial)
            }
        }
        .background { DetailWaveBackground() }
        .englishNavigationTitle(exercise.name)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .confirmationDialog(
            String(localized: "End Workout?"),
            isPresented: $showEndConfirmation,
            titleVisibility: .visible
        ) {
            Button(String(localized: "End Workout"), role: .destructive) {
                Task {
                    if let fitnessMachine {
                        viewModel.recordFitnessMachineFloors(
                            fitnessMachine.lastFloors?.currentFloorCount(for: equipmentSessionID, at: .now)
                        )
                    }
                    await viewModel.end()
                    fitnessMachine?.stopSession()
                    fitnessMachine?.disconnect()
                    showSummary = true
                }
            }
            .accessibilityIdentifier("cardio-session-confirm-end")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Save and finish this workout?")
        }
        .navigationDestination(isPresented: $showSummary) {
            CardioSessionSummaryView(
                viewModel: viewModel,
                exercise: exercise,
                onRecordSaved: onRecordSaved,
                onComplete: onComplete
            )
        }
        .task {
            if viewModel.state == .idle {
                viewModel.start()
                fitnessMachine?.startSession(id: equipmentSessionID)
            }
        }

        .onDisappear {
            fitnessMachine?.stopSession()
            fitnessMachine?.disconnect()
        }
        .alert(
            "Notice",
            isPresented: .init(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.errorMessage = nil } }
            )
        ) {
            Button("OK") {}
        } message: {
            if let msg = viewModel.errorMessage {
                Text(msg)
            }
        }
    }

    // MARK: - Header

    private func stairIntervalCard(_ program: StairIntervalProgram) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            if let phase = program.phase(at: viewModel.elapsedSeconds) {
                HStack {
                    Text(phase.title).font(.headline)
                    Spacer()
                    Text("\(phase.index + 1) / \(program.rawValue * 2 + 2)")
                        .font(.caption.monospacedDigit())
                }
                LabeledContent("Target Level", value: "\(phase.targetLevel)")
                LabeledContent("Remaining", value: String(format: "%02d:%02d",
                                                           phase.remainingSeconds / 60,
                                                           phase.remainingSeconds % 60))
            } else {
                Label("Intervals Complete", systemImage: "checkmark.circle")
            }
            Text("The target is a guide. Set the machine level separately.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(DS.Spacing.md)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
        .accessibilityIdentifier("cardio-stair-interval")
    }


    private var showsEnvironmentSwitch: Bool {
        fitnessMachine == nil && viewModel.canSwitchEnvironment
    }

    private var headerBar: some View {
        HStack {
            if showsEnvironmentSwitch {
                CardioEnvironmentButton(session: viewModel)
            } else {
                WorkoutSymbolView(symbol: viewModel.activityType.workoutSymbol, size: 32)
                    .font(.subheadline)
                    .foregroundStyle(DS.Color.activity)
                Text(viewModel.isOutdoor ? "Outdoor" : "Indoor")
                    .font(.subheadline)
                    .foregroundStyle(DS.Color.textSecondary)
            }
            Spacer()
            statusBadge
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("cardio-session-screen")
        }
        .padding(.top, DS.Spacing.md)
    }

    private var statusBadge: some View {
        let (color, label): (SwiftUI.Color, String) = switch viewModel.state {
        case .idle: (DS.Color.textTertiary, String(localized: "Ready"))
        case .running: (DS.Color.positive, String(localized: "Active"))
        case .paused: (DS.Color.caution, String(localized: "Paused"))
        case .finished: (DS.Color.textTertiary, String(localized: "Finished"))
        }

        return HStack(spacing: DS.Spacing.xxs) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(DS.Color.textSecondary)
        }
    }

    // MARK: - Primary: Elapsed Time

    private var primaryMetric: some View {
        VStack(spacing: DS.Spacing.xxs) {
            Text(viewModel.formattedElapsed)
                .font(dynamicTypeSize.isAccessibilitySize
                    ? .system(.largeTitle, design: .rounded).bold().monospacedDigit()
                    : .system(size: 64, weight: .bold, design: .rounded).monospacedDigit())
                .contentTransition(.numericText())
                .animation(.default, value: viewModel.formattedElapsed)

            Text("Elapsed Time")
                .font(.subheadline)
                .foregroundStyle(DS.Color.textSecondary)
        }
    }

    // MARK: - Distance Section

    private var distanceSection: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: DS.Spacing.md))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.xl))
        return layout {
            VStack(spacing: DS.Spacing.xxs) {
                Text(viewModel.formattedDistance)
                    .font(.system(.title, design: .rounded).monospacedDigit().bold())
                    .foregroundStyle(DS.Color.positive)
                    .contentTransition(.numericText())
                    .animation(.default, value: viewModel.formattedDistance)
                Text("km")
                    .font(.caption)
                    .foregroundStyle(DS.Color.textSecondary)
            }

            VStack(spacing: DS.Spacing.xxs) {
                Text(viewModel.formattedPace)
                    .font(.system(.title, design: .rounded).monospacedDigit().bold())
                    .foregroundStyle(DS.Color.activity)
                    .contentTransition(.numericText())
                    .animation(.default, value: viewModel.formattedPace)
                Text("/km")
                    .font(.caption)
                    .foregroundStyle(DS.Color.textSecondary)
            }
        }
    }

    // MARK: - Secondary Metrics

    @ViewBuilder
    private var secondaryMetrics: some View {
        if viewModel.supportsMachineLevel {
            machineSecondaryMetrics
        } else {
            defaultSecondaryMetrics
        }
    }

    private var metricLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: DS.Spacing.md))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.md))
    }

    private var defaultSecondaryMetrics: some View {
        metricLayout {
            metricTile(
                icon: "figure.walk",
                iconColor: DS.Color.steps,
                value: displayedSteps,
                unit: String(localized: "steps")
            )

            metricTile(
                icon: "gauge.with.dots.needle.50percent",
                iconColor: DS.Color.activity,
                value: viewModel.formattedCadence,
                unit: "spm"
            )

            metricTile(
                icon: "mountain.2.fill",
                iconColor: DS.Color.positive,
                value: viewModel.formattedElevationGain,
                unit: "m"
            )

            metricTile(
                icon: "flame.fill",
                iconColor: DS.Color.caution,
                value: viewModel.estimatedCalories > 0
                    ? "\(Int(viewModel.estimatedCalories))"
                    : "--",
                unit: "kcal"
            )
        }
    }

    private var machineLevelControl: some View {
        VStack(spacing: DS.Spacing.sm) {
            Text("Level")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(DS.Color.textSecondary)

            HStack(spacing: DS.Spacing.md) {
                machineLevelButton(systemImage: "minus") {
                    viewModel.adjustMachineLevel(by: -1)
                }
                .accessibilityIdentifier("cardio-level-decrease")

                VStack(spacing: DS.Spacing.xxs) {
                    Text(viewModel.formattedCurrentMachineLevel)
                        .font(.system(size: 38, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(DS.Color.activity)
                        .contentTransition(.numericText())
                        .accessibilityIdentifier("cardio-level-value")
                    Text("Current")
                        .font(.caption)
                        .foregroundStyle(DS.Color.textSecondary)
                }
                .frame(maxWidth: .infinity)

                machineLevelButton(systemImage: "plus") {
                    viewModel.adjustMachineLevel(by: 1)
                }
                .accessibilityIdentifier("cardio-level-increase")
            }
        }
    }

    private func machineLevelButton(systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title3.weight(.bold))
                .frame(width: 52, height: 52)
        }
        .buttonStyle(.borderedProminent)
        .foregroundStyle(DS.Color.onActivity)
        .tint(DS.Color.activity)
    }

    private var machineSecondaryMetrics: some View {
        metricLayout {
            metricTile(
                icon: "slider.horizontal.3",
                iconColor: DS.Color.activity,
                value: viewModel.formattedCurrentMachineLevel,
                unit: String(localized: "Level")
            )

            metricTile(
                icon: "sum",
                iconColor: DS.Color.positive,
                value: viewModel.formattedAverageMachineLevel,
                unit: String(localized: "Avg Level")
            )

            metricTile(
                icon: "arrow.up.circle.fill",
                iconColor: DS.Color.steps,
                value: viewModel.formattedMaxMachineLevel,
                unit: String(localized: "Max Level")
            )

            metricTile(
                icon: "flame.fill",
                iconColor: DS.Color.caution,
                value: viewModel.estimatedCalories > 0
                    ? "\(Int(viewModel.estimatedCalories))"
                    : "--",
                unit: "kcal"
            )
        }
    }

    private var displayedSteps: String {
        if viewModel.activityType == .walking, viewModel.walkingStepCount > 0 {
            return Int(viewModel.walkingStepCount).formattedWithSeparator
        }
        return viewModel.formattedStepCount
    }

    private func metricTile(icon: String, iconColor: SwiftUI.Color, value: String, unit: String) -> some View {
        VStack(spacing: DS.Spacing.xxs) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(iconColor)
            Text(value)
                .font(.title3.monospacedDigit().bold())
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.numericText())
                .animation(.default, value: value)
            Text(unit)
                .font(.caption2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(DS.Color.textTertiary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Controls

    private var controlButtons: some View {
        HStack(spacing: DS.Spacing.lg) {
            // Pause / Resume
            Button {
                if viewModel.state == .paused {
                    viewModel.resume()
                } else {
                    viewModel.pause()
                }
            } label: {
                Image(systemName: viewModel.state == .paused ? "play.fill" : "pause.fill")
                    .font(.title2)
                    .frame(width: 60, height: 60)
            }
            .buttonStyle(.borderedProminent)
            .tint(DS.Color.caution)
            .accessibilityIdentifier("cardio-session-pause-resume")
            .accessibilityLabel(viewModel.state == .paused ? Text("Resume") : Text("Pause"))
            .foregroundStyle(DS.Color.onBrightAction)
            .disabled(viewModel.state == .idle || viewModel.state == .finished)

            // End
            Button {
                showEndConfirmation = true
            } label: {
                HStack {
                    Image(systemName: "stop.fill")
                    Text("End")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity, minHeight: 60)
            }
            .buttonStyle(.borderedProminent)
            .tint(DS.Color.negative)
            .foregroundStyle(DS.Color.onBrightAction)
            .disabled(viewModel.state == .idle || viewModel.state == .finished)
            .accessibilityIdentifier("cardio-session-end")
        }
    }
}
