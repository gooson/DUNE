import SwiftUI

/// Running-only voice feedback preferences, presented from workout controls.
struct RunningFeedbackSettingsView: View {
    @Environment(WorkoutManager.self) private var workoutManager
    @Environment(\.dismiss) private var dismiss
    @State private var showVoiceChoices = false

    var body: some View {
        if showVoiceChoices {
            voiceChoices
        } else {
            settingsForm
        }
    }

    private var settingsForm: some View {
        Form {
            Toggle("Voice Feedback", isOn: Binding(
                get: { workoutManager.isRunningVoiceFeedbackEnabled },
                set: { workoutManager.setRunningVoiceFeedbackEnabled($0) }
            ))
            .accessibilityIdentifier("watch-running-feedback-enabled-toggle")

            Picker("Feedback Distance", selection: settingsBinding(\.distanceIntervalMeters)) {
                Text("500 m").tag(500.0)
                Text("1 km").tag(1_000.0)
                Text("2 km").tag(2_000.0)
            }
            .accessibilityIdentifier("watch-running-feedback-distance")

            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                HStack {
                    Text("Feedback Volume")
                    Spacer(minLength: DS.Spacing.xs)
                    Text(workoutManager.runningFeedbackSettings.volume,
                         format: .percent.precision(.fractionLength(0)))
                        .foregroundStyle(.secondary)
                }
                .font(DS.Typography.metricLabel)

                Slider(value: settingsBinding(\.volume), in: 0...1)
                    .tint(DS.Color.activity)
                    .accessibilityLabel("Feedback Volume")
                    .accessibilityValue(Text(workoutManager.runningFeedbackSettings.volume,
                                             format: .percent.precision(.fractionLength(0))))
                    .accessibilityIdentifier("watch-running-feedback-volume")
            }

            Button {
                showVoiceChoices = true
            } label: {
                HStack(spacing: DS.Spacing.xs) {
                    Text("Guidance Voice")
                    Spacer(minLength: 0)
                    Text(workoutManager.runningFeedbackSettings.voiceStyle.displayName)
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .font(.footnote)
            }
            .accessibilityLabel("Guidance Voice")
            .accessibilityValue(Text(workoutManager.runningFeedbackSettings.voiceStyle.displayName))
            .accessibilityIdentifier("watch-running-feedback-voice-style")

            Toggle("Target Pace Alerts", isOn: settingsBinding(\.paceAlertsEnabled))
                .accessibilityIdentifier("watch-running-pace-alerts-toggle")

            if workoutManager.runningFeedbackSettings.paceAlertsEnabled {
                Stepper(value: settingsBinding(\.targetPaceSecondsPerKm), in: 120...1_200, step: 5) {
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Text("Target Pace")
                            .font(DS.Typography.metricLabel)
                        Text(formattedPace(workoutManager.runningFeedbackSettings.targetPaceSecondsPerKm))
                            .font(DS.Typography.secondaryMetric)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                            .accessibilityIdentifier("watch-running-target-pace-value")
                    }
                }
                .accessibilityIdentifier("watch-running-target-pace")

                Picker("Pace Tolerance", selection: settingsBinding(\.paceToleranceSecondsPerKm)) {
                    Text("10 s").tag(10.0)
                    Text("15 s").tag(15.0)
                    Text("30 s").tag(30.0)
                    Text("60 s").tag(60.0)
                    if !Self.standardTolerances.contains(workoutManager.runningFeedbackSettings.paceToleranceSecondsPerKm) {
                        let tolerance = workoutManager.runningFeedbackSettings.paceToleranceSecondsPerKm
                        Text(verbatim: "\(tolerance.formatted()) s")
                            .tag(tolerance)
                    }
                }
                .accessibilityIdentifier("watch-running-pace-tolerance")
            }
        }
        .navigationTitle("Voice")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
                    .accessibilityIdentifier("watch-running-feedback-settings-done")
            }
        }
        .accessibilityIdentifier("watch-running-feedback-settings")
    }

    private var voiceChoices: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                ForEach(RunningVoiceStyle.selectionOrder, id: \.self) { style in
                    voiceChoiceRow(style)
                }

                Text("Korean AI-generated voice")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, DS.Spacing.sm)
                    .accessibilityIdentifier("watch-running-feedback-ai-disclosure")
            }
            .padding(.horizontal, DS.Spacing.xs)
        }
        .navigationTitle("Guidance Voice")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button {
                    showVoiceChoices = false
                } label: {
                    Image(systemName: "chevron.left")
                }
                .accessibilityLabel("Back")
                .accessibilityIdentifier("watch-running-feedback-voice-back")
            }
        }
        .onDisappear { workoutManager.stopRunningVoicePreview() }
        .accessibilityIdentifier("watch-running-feedback-voice-choices")
    }

    private func voiceChoiceRow(_ style: RunningVoiceStyle) -> some View {
        let isSelected = workoutManager.runningFeedbackSettings.voiceStyle == style
        let isPreviewing = workoutManager.previewingRunningVoiceStyle == style

        return HStack(spacing: 0) {
            Button {
                settingsBinding(\.voiceStyle).wrappedValue = style
            } label: {
                HStack(spacing: DS.Spacing.sm) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isSelected ? DS.Color.warmGlow : DS.Color.textSecondary)
                    Text(style.displayName)
                        .font(.body.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                }
                .padding(.leading, DS.Spacing.md)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(style.displayName))
            .accessibilityValue(Text(style.genderName))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityIdentifier("watch-running-feedback-voice-select-\(style.rawValue)")

            Button {
                if isPreviewing {
                    workoutManager.stopRunningVoicePreview()
                } else {
                    workoutManager.previewRunningVoice(style: style)
                }
            } label: {
                Image(systemName: isPreviewing ? "stop.fill" : "play.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DS.Color.warmGlow)
                    .frame(width: 34, height: 34)
                    .background(DS.Color.warmGlow.opacity(DS.Opacity.overlay), in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(workoutManager.runningFeedbackSettings.volume <= 0)
            .accessibilityLabel(isPreviewing ? Text("Stop Preview") : Text("Preview Voice"))
            .accessibilityValue(Text(style.displayName))
            .accessibilityIdentifier("watch-running-feedback-voice-preview-\(style.rawValue)")
        }
        .background(
            isSelected ? DS.Color.warmGlow.opacity(DS.Opacity.cardBorder) : DS.Color.textSecondary.opacity(DS.Opacity.border),
            in: RoundedRectangle(cornerRadius: DS.Radius.md)
        )
    }

    private func settingsBinding<Value>(
        _ keyPath: WritableKeyPath<RunningFeedbackSettings, Value>
    ) -> Binding<Value> {
        Binding(
            get: { workoutManager.runningFeedbackSettings[keyPath: keyPath] },
            set: { value in
                var settings = workoutManager.runningFeedbackSettings
                settings[keyPath: keyPath] = value
                workoutManager.updateRunningFeedbackSettings(settings)
            }
        )
    }

    private func formattedPace(_ secondsPerKilometer: Double) -> String {
        let seconds = Int(secondsPerKilometer)
        let minutes = seconds / 60
        let remaining = seconds % 60
        return "\(minutes.formatted()):\(remaining.formatted(.number.precision(.integerLength(2)))) /km"
    }

    private static let standardTolerances: Set<Double> = [10, 15, 30, 60]
}

#Preview("Running feedback settings") {
    RunningFeedbackSettingsView()
        .environment(WorkoutManager.shared)
}
