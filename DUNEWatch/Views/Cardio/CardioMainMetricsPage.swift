import CoreLocation
import SwiftUI
import WatchKit

/// Page 1: Primary cardio metrics — elapsed time, distance/pace, HR, calories.
/// Layout adapts based on CardioMetricProfile (running shows pace, cycling shows speed).
struct CardioMainMetricsPage: View {
    @Environment(WorkoutManager.self) private var workoutManager
    @Environment(WatchConnectivityManager.self) private var connectivity
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        TimelineView(.periodic(from: .now, by: isLuminanceReduced ? 10 : 1)) { context in
            ScrollView(.vertical) {
                VStack(spacing: workoutManager.canSwitchEnvironment ? DS.Spacing.xxs : DS.Spacing.xs) {
                    // Activity type header
                    activityHeader(at: context.date)

                    // Elapsed time (large)
                    elapsedTimeDisplay(now: context.date)

                    // Distance + Pace/Speed (medium 2-col)
                    if workoutManager.isStairMachineWorkout {
                        stairFloorMetrics(now: context.date)
                    } else if workoutManager.supportsMachineLevel {
                        currentLevelRow
                    } else if profile.showsDistance {
                        distanceRow
                    }

                    if workoutManager.supportsTreadmillIncline, case .cardio(.walking, _) = workoutManager.workoutMode {
                        TreadmillInclineButton(
                            percent: workoutManager.treadmillInclinePercent,
                            onChange: workoutManager.setTreadmillIncline
                        )
                    }
                    heartRateZone
                }
                .padding(.horizontal, DS.Spacing.sm)
                .padding(.bottom, DS.Spacing.md)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .accessibilityIdentifier("watch-cardio-main-metrics")
    }

    // MARK: - Profile

    private var profile: CardioMetricProfile {
        guard case .cardio(let type, _) = workoutManager.workoutMode else {
            return .generic
        }
        return CardioMetricProfile.profile(for: type)
    }

    // MARK: - Activity Header

    private func activityHeader(at date: Date) -> some View {
        let estimatedCalories = workoutManager.treadmillActiveCalories
        let calories = estimatedCalories ?? workoutManager.activeCalories
        return HStack(spacing: DS.Spacing.xxs) {
            if workoutManager.canSwitchEnvironment {
                CardioEnvironmentButton(date: date)
            } else if case .cardio(let type, _) = workoutManager.workoutMode {
                WorkoutSymbolView(symbol: type.workoutSymbol, size: 12)
                    .foregroundStyle(DS.Color.activity)

                Text(LocalizedStringKey(type.typeName))
                    .font(DS.Typography.metricLabel)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: DS.Spacing.xxs)

            HStack(spacing: DS.Spacing.xxs) {
                Image(systemName: "flame.fill")
                    .foregroundStyle(DS.Color.caution)
                    .accessibilityHidden(true)
                Text(calories > 0 ? "\(estimatedCalories != nil ? "≈" : "")\(Int(calories).formatted())" : "--")
                Text("kcal")
            }
            .font(DS.Typography.metricLabel)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(estimatedCalories == nil ? Text("Calories") : Text("Estimated Active Calories"))
            .accessibilityValue(Text(verbatim: calories > 0
                ? "\(Int(calories)) kcal"
                : "-- kcal"))
            .accessibilityIdentifier("watch-cardio-calories-value")
        }
    }

    // MARK: - Elapsed Time

    private func elapsedTimeDisplay(now: Date) -> some View {
        let elapsed = workoutManager.activeElapsedTime(at: now)
        let hours = Int(elapsed) / 3600
        let mins = (Int(elapsed) % 3600) / 60
        let secs = Int(elapsed) % 60

        return Text(hours > 0
            ? String(format: "%d:%02d:%02d", hours, mins, secs)
            : String(format: "%d:%02d", mins, secs)
        )
        .font(DS.Typography.primaryMetric)
        .foregroundStyle(DS.Color.activity)
        .contentTransition(.numericText())
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("watch-cardio-elapsed-time")
    }

    // MARK: - Distance Row

    private var distanceRow: some View {
        HStack(spacing: DS.Spacing.sm) {
            // Distance
            HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xxs) {
                Text(String(format: "%.2f", workoutManager.distanceKm))
                    .font(DS.Typography.secondaryMetric)
                    .contentTransition(.numericText())

                Text("km")
                    .font(DS.Typography.metricLabel)
                    .foregroundStyle(.tertiary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: 32)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))

            // Pace or Speed
            if profile.showsPace {
                HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xxs) {
                    Text(workoutManager.formattedPace)
                        .font(DS.Typography.secondaryMetric)
                        .contentTransition(.numericText())

                    Text("/km")
                        .font(DS.Typography.metricLabel)
                        .foregroundStyle(.tertiary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 32)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
            } else if profile.showsSpeed {
                HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xxs) {
                    Text(formattedSpeed)
                        .font(DS.Typography.secondaryMetric)
                        .contentTransition(.numericText())

                    Text("km/h")
                        .font(DS.Typography.metricLabel)
                        .foregroundStyle(.tertiary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 32)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
            }
        }
    }

    /// Current speed in km/h derived from pace (seconds/km).
    private var formattedSpeed: String {
        let pace = workoutManager.currentPace
        guard pace > 0, pace.isFinite, pace < 3600 else { return "--" }
        let speedKmh = 3600.0 / pace
        return String(format: "%.1f", speedKmh)
    }

    // MARK: - Machine Level

    private func stairFloorMetrics(now: Date) -> some View {
        let machine = fixtureFitnessMachineWorkout(at: now)
            ?? connectivity.fitnessMachineWorkout(for: workoutManager.startDate, at: now)
        let currentMachineFloors = machine.flatMap { snapshot in
            snapshot.state == .connected && snapshot.displayFloorStatus(at: now) == .current ? snapshot.floors : nil
        }
        let count = workoutManager.stairMachineFloorCount(at: now)
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: DS.Spacing.xs))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
        return VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            layout {
                stairFloorMetric(machineFloors: currentMachineFloors, count: count)
                if workoutManager.supportsMachineLevel { currentLevelRow }
            }
            if currentMachineFloors == nil, let source = count?.watchEstimateSource {
                Text(source)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            if let machine {
                fitnessMachineStatus(machine, now: now)
            }
        }
    }

    private func fixtureFitnessMachineWorkout(at now: Date) -> WatchFitnessMachineWorkout? {
#if DEBUG && targetEnvironment(simulator)
        guard ProcessInfo.processInfo.arguments.contains("--ui-watch-ftms-disconnected"),
              workoutManager.isStairMachineWorkout,
              let startedAt = workoutManager.startDate else { return nil }
        return WatchFitnessMachineWorkout(
            startedAt: startedAt, updatedAt: now, state: .disconnected,
            floorStatus: .last, floors: 52
        )
#else
        return nil
#endif
    }

    private func stairFloorMetric(machineFloors: Double?, count: StairMachineFloorCount?) -> some View {
        let title: LocalizedStringKey = machineFloors == nil
            ? (count?.watchTitle ?? LocalizedStringKey("Floors Climbed"))
            : LocalizedStringKey("Machine floors")
        let value = machineFloors.map {
            $0.formatted(.number.precision(.fractionLength(0...1)))
        } ?? count?.watchValue ?? (workoutManager.canEstimateStairFloors
            ? String(localized: "Detecting steps") : String(localized: "No floors recorded"))
        return VStack(spacing: DS.Spacing.xxs) {
            Text(value)
                .font(DS.Typography.secondaryMetric)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            Text(title)
                .font(DS.Typography.metricLabel)
                .foregroundStyle(.secondary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.75)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(value))
        .accessibilityIdentifier("watch-cardio-stair-floor-count")
        .frame(maxWidth: .infinity, minHeight: 32)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
    }

    private func fitnessMachineStatus(_ machine: WatchFitnessMachineWorkout, now: Date) -> some View {
        let isStale = now.timeIntervalSince(machine.updatedAt) > WatchFitnessMachineWorkout.freshnessInterval
        let showReconnect = machine.state == .disconnected || machine.state == .unavailable || isStale
        return HStack(spacing: DS.Spacing.xs) {
            VStack(alignment: .leading, spacing: 1) {
                if isStale {
                    Text("Machine updates paused")
                } else {
                    switch machine.state {
                    case .connecting: Text("Connecting to machine")
                    case .connected:
                        switch machine.displayFloorStatus(at: now) {
                        case .current: Text("Machine connected")
                        case .last: Text("Machine updates paused")
                        case .awaiting: Text("Waiting for machine")
                        }
                    case .disconnected: Text("Link lost")
                    case .unavailable: Text("Machine unavailable")
                    }
                }
                if let floors = machine.floors, machine.displayFloorStatus(at: now) == .last {
                    HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xxs) {
                        Text("Last")
                        Text(floors.formatted(.number.precision(.fractionLength(0...1))))
                            .fixedSize()
                    }
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("watch-machine-connection-status")

            if showReconnect {
                Button("Reconnect") {
                    connectivity.reconnectFitnessMachine(for: machine.startedAt)
                }
                .font(.caption2)
                .buttonStyle(.bordered)
                .accessibilityIdentifier("watch-machine-reconnect")
            }
        }
    }

    private var currentLevelRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xs) {
            Text(workoutManager.formattedCurrentMachineLevel)
                .font(DS.Typography.secondaryMetric)
                .foregroundStyle(DS.Color.activity)
                .contentTransition(.numericText())
                .accessibilityIdentifier("watch-cardio-machine-level")

            Text("Level")
                .font(DS.Typography.metricLabel)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, minHeight: 32)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
    }

    // MARK: - Heart Rate Zone

    private var heartRateZone: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xs) {
                Image(systemName: "heart.fill")
                    .font(DS.Typography.metricLabel)
                    .foregroundStyle(zoneColor)
                    .accessibilityHidden(true)

                Text(workoutManager.heartRate > 0
                    ? Int(workoutManager.heartRate).formatted()
                    : "--")
                    .font(DS.Typography.secondaryMetric)
                    .foregroundStyle(zoneColor)
                    .contentTransition(.numericText())
                    .accessibilityIdentifier("watch-cardio-main-heart-rate-value")
                    .accessibilityLabel("Heart Rate")
                    .accessibilityValue(Text(verbatim: workoutManager.heartRate > 0
                        ? "\(Int(workoutManager.heartRate)) bpm"
                        : "-- bpm"))

                Text("bpm")
                    .font(DS.Typography.metricLabel)
                    .foregroundStyle(.secondary)

                Spacer(minLength: DS.Spacing.xs)

                Group {
                    if let index = workoutManager.displayedZoneIndex {
                        Text("Zone \(index)")
                    } else {
                        Text("Zone \("--")")
                    }
                }
                .font(DS.Typography.metricLabel.weight(.semibold))
                .foregroundStyle(zoneColor)
                .lineLimit(1)
                .accessibilityIdentifier("watch-cardio-main-heart-rate-zone-label")
            }

            HRZoneBar(
                activeIndex: workoutManager.displayedZoneIndex,
                zoneCount: workoutManager.displayedZoneCount
            )
            .accessibilityIdentifier("watch-cardio-main-heart-rate-zones")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var zoneColor: Color {
        workoutManager.displayedZoneIndex.map {
            HRZoneBar.color(for: $0, count: workoutManager.displayedZoneCount)
        } ?? .secondary
    }
}

/// Shared across the time-first and distance-first pages without changing horizontal paging.
struct CardioEnvironmentButton: View {
    @Environment(WorkoutManager.self) private var manager
    @Environment(\.dynamicTypeSize) private var dynamicType
    private struct SwitchRequest: Identifiable {
        let id = UUID()
        let locationDenied: Bool
    }
    @State private var request: SwitchRequest?
    let date: Date
    var compact = false

    private var outdoor: Bool {
        if case .cardio(_, true) = manager.workoutMode { return true }
        return false
    }

    private var label: String {
        if manager.hasPendingEnvironment {
            return outdoor ? String(localized: "Indoor on resume") : String(localized: "Outdoor on resume")
        }
        return outdoor ? String(localized: "Outdoor") : String(localized: "Indoor")
    }

    private var tint: Color {
        if manager.hasPendingEnvironment { return DS.Color.caution }
        return outdoor ? DS.Color.positive : DS.Color.warmGlow
    }

    var body: some View {
        let layout = dynamicType.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(ZStackLayout(alignment: .topLeading))
        layout {
            Button {
                if manager.hasPendingEnvironment {
                    manager.cancelPendingEnvironmentSwitch()
                } else {
                    let status = CLLocationManager().authorizationStatus
                    request = SwitchRequest(locationDenied: status == .denied || status == .restricted)
                }
            } label: {
                HStack(spacing: DS.Spacing.xxs) {
                    if !manager.hasPendingEnvironment, case .cardio(let type, _) = manager.workoutMode {
                        WorkoutSymbolView(symbol: type.workoutSymbol, size: 11)
                    }
                    Text(manager.hasPendingEnvironment ? String(localized: "Cancel switch") : label)
                    Image(systemName: manager.hasPendingEnvironment ? "xmark" : "arrow.left.arrow.right")
                }
                .font(compact ? .system(size: 11, weight: .semibold) : .caption2.weight(.semibold))
                .lineLimit(dynamicType.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(tint)
                .padding(.horizontal, DS.Spacing.xs)
                .frame(minWidth: 44, minHeight: compact ? 22 : 27)
                .background(tint.opacity(DS.Opacity.medium), in: Capsule())
                .frame(minHeight: 44, alignment: .top)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(manager.hasPendingEnvironment ? Text("Cancel switch") : Text("Workout environment"))
            .accessibilityValue(Text(label))
            .accessibilityIdentifier("watch-cardio-environment")
            .sheet(item: $request) { item in
                confirmation(locationDenied: item.locationDenied)
            }

            status
                .padding(.top, dynamicType.isAccessibilitySize ? 0 : compact ? 22 : 27)
                .allowsHitTesting(false)
        }
        .font(compact ? .system(size: 10, weight: .medium) : .caption2)
        .lineLimit(dynamicType.isAccessibilitySize ? nil : 1)
        .minimumScaleFactor(0.75)
    }

    @ViewBuilder private var status: some View {
        if manager.isPaused {
            Text(manager.hasPendingEnvironment ? label : String(localized: "Paused"))
                .foregroundStyle(DS.Color.caution)
                .accessibilityIdentifier(compact ? "watch-running-paused-indicator" : "watch-cardio-paused-indicator")
        } else if outdoor, manager.routeStatus != .recording {
            Text(manager.routeStatus == .unavailable ? String(localized: "No route") : String(localized: "Waiting for GPS"))
                .foregroundStyle(.secondary)
        } else if let elapsed = manager.currentLegDuration(at: date) {
            Text(Duration.seconds(elapsed).formatted(.time(pattern: .minuteSecond)))
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }

    private func confirmation(locationDenied: Bool) -> some View {
        ScrollView {
            VStack(spacing: DS.Spacing.sm) {
                Text(outdoor ? String(localized: "Switch indoors?") : String(localized: "Switch outdoors?"))
                    .font(.headline)
                Group {
                    if manager.isPaused {
                        Text("The switch takes effect when you resume.")
                    } else if outdoor {
                        Text("Route recording stops. Your progress is kept.")
                    } else if locationDenied {
                        Text("Location access is off. No route will be recorded.")
                    } else {
                        Text("Route recording starts when GPS is available.")
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)

                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let elapsed = Duration.seconds(manager.activeElapsedTime(at: context.date))
                    let distance = manager.distanceKm.formatted(.number.precision(.fractionLength(2)))
                    Text(verbatim: "\(elapsed.formatted(.time(pattern: .minuteSecond))) · \(distance) km")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                }

                let layout = dynamicType.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: DS.Spacing.xs))
                    : AnyLayout(HStackLayout(spacing: DS.Spacing.xs))
                layout {
                    Button("Cancel") { request = nil }
                        .tint(.gray)
                        .foregroundStyle(.primary)
                        .accessibilityIdentifier("watch-cardio-environment-cancel")
                    Button {
                        request = nil
                        manager.confirmEnvironmentSwitch()
                    } label: {
                        if manager.isPaused {
                            Text("On resume")
                        } else {
                            Text(outdoor ? String(localized: "Switch indoors") : String(localized: "Switch outdoors"))
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(outdoor ? DS.Color.warmGlow : DS.Color.positive)
                    .accessibilityIdentifier("watch-cardio-environment-confirm")
                }
                .font(.caption2.weight(.semibold))
                .lineLimit(2)
                .minimumScaleFactor(0.75)
            }
            .multilineTextAlignment(.center)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}
