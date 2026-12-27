import CoreLocation
import MapKit
import SwiftUI

private enum EnvironmentLabel {
    static func name(_ outdoor: Bool) -> String {
        outdoor ? String(localized: "Outdoor") : String(localized: "Indoor")
    }

    static func tint(_ outdoor: Bool) -> Color {
        outdoor ? DS.Color.positive : DS.Color.activity
    }

    static func clock(_ seconds: TimeInterval) -> String {
        let value = Int(seconds.rounded(.down))
        return value >= 3600
            ? String(format: "%d:%02d:%02d", value / 3600, value / 60 % 60, value % 60)
            : String(format: "%d:%02d", value / 60, value % 60)
    }

    static func metrics(_ seconds: TimeInterval, _ meters: Double) -> String {
        let distance = (meters / 1000).formatted(.number.precision(.fractionLength(2)))
        return "\(clock(seconds)) · \(distance) km"
    }

    static func token(_ outdoor: Bool) -> String {
        name(outdoor).lowercased()
    }
}

struct CardioEnvironmentButton: View {
    let session: CardioSessionViewModel
    private struct SwitchRequest: Identifiable {
        let id = UUID()
        let locationDenied: Bool
    }
    @State private var request: SwitchRequest?
    @Environment(\.dynamicTypeSize) private var dynamicType

    private var target: Bool { !session.isOutdoor }
    private var pending: Bool { session.pendingEnvironmentSwitch }
    private var paused: Bool { session.state == .paused }
    private var isStepActivity: Bool { session.activityType.supportsTreadmillIncline }

    private var accessibilityStatus: String {
        guard pending else { return EnvironmentLabel.token(session.isOutdoor) }
        return target ? String(localized: "Outdoor on resume") : String(localized: "Indoor on resume")
    }

    var body: some View {
        Button {
            if pending {
                session.switchEnvironment()
            } else {
                let status = CLLocationManager().authorizationStatus
                request = SwitchRequest(locationDenied: status == .denied || status == .restricted)
            }
        } label: {
            HStack(spacing: DS.Spacing.xs) {
                WorkoutSymbolView(symbol: session.activityType.workoutSymbol, size: 24)
                Text(pending ? String(localized: "Cancel Switch") : EnvironmentLabel.name(session.isOutdoor))
                Image(systemName: "arrow.left.arrow.right")
                    .font(.caption)
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, DS.Spacing.md)
            .frame(minHeight: 44)
            .background(EnvironmentLabel.tint(session.isOutdoor).opacity(0.14), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .foregroundStyle(EnvironmentLabel.tint(session.isOutdoor))
        .disabled(session.state == .idle || session.state == .finished)
        .accessibilityIdentifier("cardio-environment")
        .accessibilityValue(Text(verbatim: accessibilityStatus))
        .sheet(item: $request) { item in
            confirmation(locationDenied: item.locationDenied)
                .presentationDragIndicator(.visible)
                .presentationDetents(dynamicType.isAccessibilitySize ? [.large] : [.height(335), .large])
        }
    }

    private var action: String {
        if paused { return String(localized: "Switch on Resume") }
        return target ? String(localized: "Switch to Outdoor") : String(localized: "Switch to Indoor")
    }

    private func explanation(locationDenied: Bool) -> String {
        if paused { return String(localized: "Your next segment starts when you resume.") }
        if target && locationDenied {
            return isStepActivity
                ? String(localized: "Location access is off. Distance is estimated from steps without a route.")
                : String(localized: "Location access is off. No route is recorded.")
        }
        if target { return String(localized: "Your route starts when GPS is available. Earlier segments stay unchanged.") }
        return isStepActivity
            ? String(localized: "GPS recording stops. Distance is estimated from your steps.")
            : String(localized: "GPS recording stops. Your previous route is kept.")
    }

    private func confirmation(locationDenied: Bool) -> some View {
        ScrollView {
            VStack(spacing: DS.Spacing.md) {
                HStack(spacing: DS.Spacing.lg) {
                    symbol(session.isOutdoor)
                    Image(systemName: "arrow.right").foregroundStyle(.secondary)
                    symbol(target)
                }
                .accessibilityHidden(true)
                Text(target ? String(localized: "Switch to Outdoor?") : String(localized: "Switch to Indoor?"))
                    .font(.title2.bold())
                Text(explanation(locationDenied: locationDenied))
                    .font(.subheadline)
                    .foregroundStyle(DS.Color.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                LabeledContent("Workout so far") {
                    Text(verbatim: EnvironmentLabel.metrics(session.elapsedSeconds, session.totalDistanceMeters))
                        .monospacedDigit().bold()
                }
                .font(.subheadline)
                .padding(DS.Spacing.md)
                .background(DS.Color.cardBackground, in: RoundedRectangle(cornerRadius: DS.Radius.md))
                let buttons = dynamicType.isAccessibilitySize ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout())
                buttons {
                    Button { request = nil } label: {
                        Text("Cancel").frame(minWidth: 60, minHeight: 38)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("cardio-environment-cancel")
                    Button {
                        guard request != nil else { return }
                        request = nil
                        session.switchEnvironment()
                    } label: {
                        Text(action).frame(maxWidth: .infinity, minHeight: 38)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(DS.Color.activity)
                    .foregroundStyle(DS.Color.onBrightAction)
                    .accessibilityIdentifier("cardio-environment-confirm")
                }
            }
            .padding(DS.Spacing.lg)
            .padding(.top, DS.Spacing.sm)
        }
        .background { SheetWaveBackground() }
    }

    private func symbol(_ outdoor: Bool) -> some View {
        Image(systemName: outdoor ? "sun.max.fill" : "house.fill")
            .font(.title2)
            .foregroundStyle(EnvironmentLabel.tint(outdoor))
            .frame(width: 48, height: 48)
            .background(EnvironmentLabel.tint(outdoor).opacity(0.14), in: Circle())
    }
}

struct CardioCurrentEnvironmentView: View {
    let session: CardioSessionViewModel
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.scenePhase) private var scenePhase
    @State private var permission: CLAuthorizationStatus = .notDetermined

    private var explanation: String {
        if session.pendingEnvironmentSwitch {
            return session.isOutdoor ? String(localized: "Indoor on resume") : String(localized: "Outdoor on resume")
        }
        if !session.isOutdoor {
            return session.activityType.supportsTreadmillIncline
                ? String(localized: "Distance is estimated from your steps. No route is recorded.")
                : String(localized: "No GPS route indoors.")
        }
        if permission == .denied || permission == .restricted {
            return session.activityType.supportsTreadmillIncline
                ? String(localized: "Location access is off. Distance is estimated from steps without a route.")
                : String(localized: "Location access is off. No route is recorded.")
        }
        if session.state == .paused { return String(localized: "Route recording paused.") }
        if session.hasCurrentGPSFix { return String(localized: "GPS is recording your route.") }
        return session.activityType.supportsTreadmillIncline
            ? String(localized: "Distance is estimated from steps until GPS starts recording your route.")
            : String(localized: "Waiting for GPS. Your route will start when a signal is available.")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            line(
                session.isOutdoor ? String(localized: "Outdoor segment") : String(localized: "Indoor segment"),
                seconds: session.currentSegmentSeconds, meters: session.currentSegmentMeters
            )
            .foregroundStyle(EnvironmentLabel.tint(session.isOutdoor))
            .accessibilityIdentifier("cardio-environment-current")
            Text(explanation)
                .font(.caption)
                .foregroundStyle(DS.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            let preview = session.currentRoutePoints
            if preview.count >= 2 {
                CardioLiveRoute(points: preview)
            }
            if session.hasCompletedEnvironmentSegment {
                Divider()
                line(
                    String(localized: "Previous segments"),
                    seconds: session.elapsedSeconds - session.currentSegmentSeconds,
                    meters: session.totalDistanceMeters - session.currentSegmentMeters
                )
            }
        }
        .padding(DS.Spacing.md)
        .background(DS.Color.cardBackground, in: RoundedRectangle(cornerRadius: DS.Radius.md))
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { permission = CLLocationManager().authorizationStatus }
        }
        .onChange(of: session.isOutdoor, initial: true) { _, outdoor in
            if outdoor { permission = CLLocationManager().authorizationStatus }
        }
    }

    private func line(_ title: String, seconds: TimeInterval, meters: Double) -> some View {
        let layout = dynamicType.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        return layout {
            Text(title)
            if !dynamicType.isAccessibilitySize { Spacer(minLength: 0) }
            Text(verbatim: EnvironmentLabel.metrics(seconds, meters)).monospacedDigit()
        }
        .font(.subheadline.weight(.semibold))
        .accessibilityElement(children: .combine)
    }
}

/// Keep the active map small and follow the latest part of the route without blocking scroll gestures.
private struct CardioLiveRoute: View {
    let points: [WorkoutRoutePoint]
    @Environment(\.appTheme) private var theme

    var body: some View {
        let lines = CardioAtlasRouteGeometry.segments(points)
        if let first = lines.first?.first {
            Map(position: .constant(.region(CardioAtlasRouteGeometry.region(for: lines, fallback: first))),
                interactionModes: []) {
                ForEach(lines.indices, id: \.self) { index in
                    MapPolyline(coordinates: lines[index]).stroke(theme.accentColor, lineWidth: 4)
                }
            }
            .frame(height: 88)
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

struct CardioEnvironmentHistoryView: View {
    let segments: [CardioEnvironmentSegment]
    var isSummary = false
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        if segments.count > 1 {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Text("Workout segments")
                    .font(.headline)
                    .accessibilityIdentifier(isSummary ? "cardio-environment-summary" : "cardio-environment-history")
                    .accessibilityValue(Text(verbatim: segments.map { EnvironmentLabel.token($0.isOutdoor) }.joined(separator: ",")))
                let total = segments.reduce(0) { $0 + $1.duration }
                GeometryReader { proxy in
                    HStack(spacing: 0) {
                        ForEach(segments.indices, id: \.self) { index in
                            let segment = segments[index]
                            EnvironmentLabel.tint(segment.isOutdoor)
                                .frame(width: proxy.size.width * segment.duration / max(1, total))
                        }
                    }
                }
                .frame(height: 7)
                .clipShape(Capsule())
                .accessibilityHidden(true)
                ForEach(segments.indices, id: \.self) { index in
                    if index > 0 { Divider() }
                    row(segments[index], index: index)
                }
            }
            .padding(DS.Spacing.md)
            .background(DS.Color.cardBackground, in: RoundedRectangle(cornerRadius: DS.Radius.md))
        }
    }

    private func row(_ segment: CardioEnvironmentSegment, index: Int) -> some View {
        let layout = dynamicType.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        return VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            layout {
                HStack(spacing: DS.Spacing.sm) {
                    Text(verbatim: (index + 1).formattedWithSeparator)
                        .font(.caption.bold()).frame(minWidth: 24, minHeight: 24)
                        .background(EnvironmentLabel.tint(segment.isOutdoor).opacity(0.14), in: Circle())
                    Text(EnvironmentLabel.name(segment.isOutdoor))
                }
                .foregroundStyle(EnvironmentLabel.tint(segment.isOutdoor))
                if !dynamicType.isAccessibilitySize { Spacer(minLength: 0) }
                Text(verbatim: EnvironmentLabel.metrics(segment.duration, segment.distanceMeters))
                    .monospacedDigit()
            }
            .font(.subheadline.weight(.semibold))
            if segment.isOutdoor {
                Text(segment.hasRoute ? String(localized: "GPS route") : String(localized: "No GPS route recorded"))
                    .font(.caption).foregroundStyle(DS.Color.textSecondary)
            }
            if segment.estimatedMeters > 0 {
                let km = (segment.estimatedMeters / 1000).formatted(.number.precision(.fractionLength(2)))
                Text("Estimated distance: \(km) km").font(.caption).foregroundStyle(DS.Color.textSecondary)
            }
            if let incline = segment.incline {
                let percent = TreadmillIncline.formattedPercent(incline.maximumPercent)
                Text("Max incline: \(percent)").font(.caption).foregroundStyle(DS.Color.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
