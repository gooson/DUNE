import SwiftUI
import CoreLocation

/// Indoor/Outdoor selection sheet shown before starting a cardio session.
struct CardioStartSheet: View {
    let exercise: ExerciseDefinition
    var stairProgram: StairIntervalProgram? = nil
    var opensFitnessMachinePicker = false
    var onRecordSaved: ((UUID) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selectedOutdoor: Bool?
    @State private var showsEquipment = false
    @State private var initialIncline: Double?
    @State private var locationAuthStatus: CLAuthorizationStatus = CLLocationManager().authorizationStatus

    private var activityType: WorkoutActivityType {
        WorkoutActivityType.resolveCardioActivity(
            from: exercise.id,
            name: exercise.name,
            inputTypeRaw: exercise.inputType.rawValue
        )
            ?? exercise.resolvedActivityType
    }

    private var cardioUnit: CardioSecondaryUnit {
        exercise.cardioSecondaryUnit ?? .km
    }

    private var supportsOutdoorSelection: Bool {
        cardioUnit.usesDistanceField && !cardioUnit.isIndoorOnly
    }

    private var supportsTreadmillIncline: Bool {
        cardioUnit.usesDistanceField && activityType.supportsTreadmillIncline
    }

    var body: some View {
        NavigationStack {
            Group {
                if dynamicTypeSize.isAccessibilitySize || supportsTreadmillIncline || activityType == .stairClimbing {
                    ScrollView {
                        selectionContent
                            .padding(.vertical, DS.Spacing.xl)
                    }
                } else {
                    VStack(spacing: DS.Spacing.xl) {
                        Spacer()
                        selectionContent
                        Spacer()
                    }
                }
            }
            .padding(.horizontal, DS.Spacing.lg)
            .background { SheetWaveBackground() }
            .englishNavigationTitle(exercise.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .task {
                if opensFitnessMachinePicker { showsEquipment = true }
            }
            .navigationDestination(isPresented: $showsEquipment) {
                FitnessMachineStartView(exercise: exercise, stairProgram: stairProgram, onRecordSaved: onRecordSaved) {
                    dismiss()
                }
            }
            .navigationDestination(item: $selectedOutdoor) { isOutdoor in
                WorkoutHealthAccessGate(workoutName: exercise.localizedName) {
                    CardioSessionView(
                        exercise: exercise,
                        activityType: activityType,
                        isOutdoor: isOutdoor,
                        initialIncline: isOutdoor ? nil : initialIncline,
                        stairProgram: stairProgram,
                        onRecordSaved: onRecordSaved,
                        onComplete: { dismiss() }
                    )
                }
            }
        }
    }

    private var selectionContent: some View {
        VStack(spacing: DS.Spacing.xl) {
            activityHeader
            modeButtons
            if supportsOutdoorSelection,
               locationAuthStatus == .denied || locationAuthStatus == .restricted {
                locationWarning
            } else if supportsOutdoorSelection, locationAuthStatus == .notDetermined {
                locationNotice
            }
        }
    }

    // MARK: - Activity Header

    private var activityHeader: some View {
        VStack(spacing: DS.Spacing.sm) {
            WorkoutSymbolView(symbol: activityType.workoutSymbol, size: 40)
                .font(.system(size: 48))
                .foregroundStyle(DS.Color.activity)

            Text(exercise.localizedName)
                .font(.title2.weight(.bold))
        }
        .accessibilityIdentifier("cardio-start-screen")
    }

    // MARK: - Mode Buttons

    private var modeButtons: some View {
        VStack(spacing: DS.Spacing.md) {
            if activityType == .stairClimbing {
                Button {
                    showsEquipment = true
                } label: {
                    Label("Bluetooth Equipment", systemImage: "wave.3.right.circle")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .accessibilityIdentifier("cardio-start-fitness-machine")
            }
            if supportsTreadmillIncline {
                TreadmillInclineButton(percent: initialIncline) { initialIncline = $0 }
            }
            modeButton(
                title: String(localized: "Indoor"),
                subtitle: supportsTreadmillIncline
                    ? String(localized: "Track distance, pace, and incline")
                    : supportsOutdoorSelection
                    ? String(localized: "Timer and calories only")
                    : String(localized: "Live machine cardio tracking"),
                icon: "house.fill",
                isOutdoor: false,
                accessibilityIdentifier: "cardio-start-indoor"
            )

            if supportsOutdoorSelection {
                modeButton(
                    title: String(localized: "Outdoor"),
                    subtitle: String(localized: "GPS distance tracking"),
                    icon: "sun.max.fill",
                    isOutdoor: true,
                    accessibilityIdentifier: "cardio-start-outdoor"
                )
            }
        }
    }

    private func modeButton(
        title: String,
        subtitle: String,
        icon: String,
        isOutdoor: Bool,
        accessibilityIdentifier: String
    ) -> some View {
        Button {
            selectedOutdoor = isOutdoor
        } label: {
            HStack(spacing: DS.Spacing.md) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(isOutdoor ? DS.Color.positive : DS.Color.activity)
                    .frame(width: 44)

                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(title)
                        .font(.headline)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(DS.Color.textSecondary)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(DS.Color.textTertiary)
            }
            .padding(DS.Spacing.md)
            .background(DS.Color.cardBackground, in: RoundedRectangle(cornerRadius: DS.Radius.md))
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
        .accessibilityHint(subtitle)
        .accessibilityIdentifier(accessibilityIdentifier)
    }

    // MARK: - Location Warning

    private var locationWarning: some View {
        HStack(spacing: DS.Spacing.sm) {
            Image(systemName: "location.slash")
                .foregroundStyle(DS.Color.caution)
            Text("Location access denied. Enable in Settings for outdoor distance tracking.")
                .font(.caption)
                .foregroundStyle(DS.Color.textSecondary)
        }
        .padding(DS.Spacing.md)
        .background(DS.Color.caution.opacity(0.1), in: RoundedRectangle(cornerRadius: DS.Radius.sm))
    }

    // MARK: - Location Notice (not yet determined)

    private var locationNotice: some View {
        HStack(spacing: DS.Spacing.sm) {
            Image(systemName: "location")
                .foregroundStyle(DS.Color.activity)
            Text("Outdoor mode will request location permission.")
                .font(.caption)
                .foregroundStyle(DS.Color.textSecondary)
        }
        .padding(DS.Spacing.md)
        .background(DS.Color.activity.opacity(0.08), in: RoundedRectangle(cornerRadius: DS.Radius.sm))
    }
}
