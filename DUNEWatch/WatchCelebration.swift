import SwiftUI
import UserNotifications
import WatchKit

@MainActor @Observable final class WatchCelebrationNavigation {
    static let shared = WatchCelebrationNavigation()
    private var queued: [CelebrationSnapshot] = []
    var pending: CelebrationSnapshot? { queued.first }
    func enqueue(_ value: CelebrationSnapshot) {
        guard !queued.contains(where: { $0.id == value.id }) else { return }
        queued.append(value)
    }
    func consume() -> CelebrationSnapshot? {
        guard !queued.isEmpty else { return nil }
        return queued.removeFirst()
    }
}

enum WatchCelebrationCategory {
    static let all: Set<String> = ["stepGoal", "waterGoal", "workoutPR"]
    static func snapshot(from content: UNNotificationContent) -> CelebrationSnapshot? {
        guard all.contains(content.categoryIdentifier),
              let value = CelebrationSnapshot.decode(userInfo: content.userInfo) else { return nil }
        let matches: Bool = switch content.categoryIdentifier {
        case "stepGoal": value.kind == .steps || value.kind == .goals
        case "waterGoal": value.kind == .water
        default: [.personalRecord, .milestone, .badge, .level].contains(value.kind)
        }
        guard matches else { return nil }
        return value
    }
}

#if DEBUG && targetEnvironment(simulator)
enum WatchCelebrationFixture {
    static func from(arguments: [String], prefix: String) -> CelebrationSnapshot? {
        guard let raw = arguments.first(where: { $0.hasPrefix(prefix) })?.dropFirst(prefix.count),
              let kind = CelebrationSnapshot.Kind(rawValue: String(raw)) else { return nil }
        let primary: CelebrationSnapshot.Metric
        let title: String
        switch kind {
        case .goals, .steps:
            primary = .init(label: String(localized: "Steps"), value: 10_642, unit: .steps, reference: 10_000, referenceKind: .goal)
            title = kind == .goals ? String(localized: "Daily Goals Reached") : String(localized: "Step Goal Reached")
        case .water:
            primary = .init(label: String(localized: "Hydration"), value: 2_150, unit: .milliliters, reference: 2_000, referenceKind: .goal)
            title = String(localized: "Water Goal Reached")
        case .personalRecord:
            primary = .init(label: String(localized: "Distance"), value: 12.4, unit: .kilometers, reference: 11.8, referenceKind: .previous)
            title = String(localized: "New Personal Record!")
        case .milestone:
            primary = .init(label: String(localized: "Distance"), value: 10.2, unit: .kilometers, reference: 10, referenceKind: .goal)
            title = String(localized: "Milestone Reached!")
        case .badge:
            primary = .init(label: String(localized: "Fastest Pace"), value: 282, unit: .secondsPerKilometer)
            title = String(localized: "New Badge Unlocked")
        case .level:
            primary = .init(label: String(localized: "Level"), value: 8, unit: .level, reference: 7, referenceKind: .previous)
            title = String(localized: "Level Up!")
        }
        var metrics = [primary]
        if kind == .goals {
            metrics.append(.init(label: String(localized: "Hydration"), value: 2_150, unit: .milliliters, reference: 2_000, referenceKind: .goal))
        } else if kind == .badge {
            metrics.append(.init(label: String(localized: "Distance"), value: 5, unit: .kilometers))
        } else if kind == .milestone {
            metrics.append(.init(label: String(localized: "Duration"), value: 52, unit: .minutes))
        } else if kind == .level {
            metrics.append(.init(label: String(localized: "Total Points"), value: 1_420, unit: .points))
        }
        let workout = [.personalRecord, .milestone, .badge].contains(kind)
        return CelebrationSnapshot(id: "watch-fixture-\(kind.rawValue)", occurredAt: Date(),
                                   kind: kind, title: title, subtitle: workout ? String(localized: "Running") : nil,
                                   workoutID: workout ? "fixture-workout" : nil, metrics: metrics)
    }

    /// Schedules a real simulator notification through the same category and userInfo contract.
    @MainActor static func scheduleSystemNotification() async -> Bool {
        guard let snapshot = from(arguments: ["fixture=goals"], prefix: "fixture="),
              let data = snapshot.encoded() else { return false }
        let center = UNUserNotificationCenter.current()
        do {
            guard try await center.requestAuthorization(options: [.alert, .sound]) else { return false }
            let content = UNMutableNotificationContent()
            content.title = snapshot.title
            content.body = snapshot.metrics.map { WatchCelebrationMetrics.formatted($0.value, unit: $0.unit) }.joined(separator: " · ")
            content.categoryIdentifier = "stepGoal"
            content.userInfo = [CelebrationSnapshot.userInfoKey: data.base64EncodedString()]
            let request = UNNotificationRequest(identifier: "watch-celebration-system-fixture", content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 8, repeats: false))
            try await center.add(request)
            return true
        } catch { return false }
    }
}
#endif

final class WatchCelebrationNotificationController: WKUserNotificationHostingController<WatchCelebrationNotificationBody> {
    private var snapshot: CelebrationSnapshot?
    private var fallbackTitle = ""
    private var fallbackBody = ""
    override var body: WatchCelebrationNotificationBody {
        WatchCelebrationNotificationBody(snapshot: snapshot, fallbackTitle: fallbackTitle, fallbackBody: fallbackBody,
                                         notificationTheme: AppTheme.resolvedTheme(fromPersistedRawValue: WatchConnectivityManager.shared.syncedThemeRawValue))
    }
    override func didReceive(_ notification: UNNotification) {
        let content = notification.request.content
        snapshot = WatchCelebrationCategory.snapshot(from: content)
        fallbackTitle = content.title
        fallbackBody = content.body
    }
}

struct WatchCelebrationNotificationBody: View {
    let snapshot: CelebrationSnapshot?
    let fallbackTitle: String
    let fallbackBody: String
    var notificationTheme: AppTheme? = nil
    @Environment(\.appTheme) private var appTheme
    var body: some View {
        Group {
            if let snapshot {
                WatchCelebrationContent(snapshot: snapshot, notification: true, replay: 0)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text(fallbackTitle).font(.headline)
                    Text(fallbackBody).font(.body)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("watch.celebration.alert.fallback")
            }
        }
        .environment(\.appTheme, notificationTheme ?? appTheme)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("watch.celebration.alert")
    }
}

struct WatchCelebrationRevealView: View {
    let snapshot: CelebrationSnapshot
    var forceReducedMotion = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.appTheme) private var theme
    @State private var replay = 0
    private var reduceMotion: Bool { systemReduceMotion || forceReducedMotion }
    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                WatchCelebrationContent(snapshot: snapshot, notification: false, replay: replay,
                                        forceReducedMotion: forceReducedMotion)
                if !reduceMotion {
                    Button { replay += 1 } label: {
                        Label("Replay", systemImage: "arrow.clockwise")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(WatchCelebrationPalette.accent(theme))
                    .accessibilityIdentifier("watch.celebration.replay")
                }
                WatchCelebrationMetrics(snapshot: snapshot)
                Button("Close") { dismiss() }
                    .tint(.white.opacity(0.7))
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("watch.celebration.dismiss")
            }
            .padding(.horizontal, 6)
        }
        .environment(\.colorScheme, .dark)
        .accessibilityIdentifier("watch.celebration.reveal")
    }
}

private struct WatchCelebrationContent: View {
    let snapshot: CelebrationSnapshot
    let notification: Bool
    let replay: Int
    var forceReducedMotion = false
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.appTheme) private var theme
    @State private var progress = 0.0

    private var gold: Color { WatchCelebrationPalette.accent(theme) }
    private var reduceMotion: Bool { systemReduceMotion || forceReducedMotion }
    private var illustrationHeight: CGFloat { notification ? 60 : 78 }
    private var phase: Double { reduceMotion ? 1 : progress }

    var body: some View {
        VStack(spacing: 6) {
            if notification {
                VStack(alignment: .leading, spacing: 2) {
                    Text(snapshot.title).font(.headline).fixedSize(horizontal: false, vertical: true)
                    if let activity = activitySubtitle { Text(activity).font(.caption).foregroundStyle(.secondary) }
                    if let primary = snapshot.metrics.first {
                        Text(WatchCelebrationMetrics.formatted(primary.value, unit: primary.unit))
                            .font(.title3.weight(.bold).monospacedDigit())
                            .foregroundStyle(WatchCelebrationMetrics.color(for: primary.unit, theme: theme))
                            .accessibilityHidden(true)
                    }
                    artwork
                }
                .padding(8)
                .background(Color.black.opacity(0.76), in: RoundedRectangle(cornerRadius: 16))
                .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.12), lineWidth: 0.5) }
                WatchCelebrationMetrics(snapshot: snapshot)
            } else {
                artwork
                if snapshot.kind == .goals {
                    Text("Steps and Water").font(.caption).foregroundStyle(gold)
                    Text("\(snapshot.metrics.count) Goals Reached")
                        .font(.title3.weight(.bold)).foregroundStyle(gold)
                } else {
                    if let activity = activitySubtitle { Text(activity).font(.caption2).foregroundStyle(gold) }
                    Text(snapshot.title).font(.headline).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    if let primary = snapshot.metrics.first {
                        Text(WatchCelebrationMetrics.formatted(primary.value, unit: primary.unit))
                            .font(.title2.weight(.bold).monospacedDigit())
                            .foregroundStyle(WatchCelebrationMetrics.color(for: primary.unit, theme: theme))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityHidden(true)
                    } else if let subtitle = snapshot.subtitle {
                        Text(subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .task(id: replay) { await animate() }
        .onChange(of: reduceMotion) { _, reduced in if reduced { progress = 1 } }
    }

    private var activitySubtitle: String? {
        guard snapshot.workoutID != nil, !snapshot.metrics.isEmpty else { return nil }
        return snapshot.subtitle
    }

    private var artwork: some View {
        ZStack {
            RadialGradient(colors: [gold.opacity(0.48), gold.opacity(0.08), .clear],
                           center: .center, startRadius: 2, endRadius: 80)
                .opacity(0.55 + 0.45 * phase)
            ZStack(alignment: .bottom) {
                ForEach(0..<3) { layer in
                    WatchCelebrationRidge()
                        .fill(LinearGradient(colors: [gold.opacity(0.54 - Double(layer) * 0.12),
                                                     Color.black.opacity(0.65)], startPoint: .top, endPoint: .bottom))
                        .overlay(alignment: .top) {
                            WatchCelebrationRidge().stroke(gold.opacity(0.30), lineWidth: 0.5)
                        }
                        .frame(height: 18 + CGFloat(layer) * 7)
                        .offset(y: CGFloat(layer) * 5 + 10 * (1 - phase))
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
            ZStack {
                Circle().fill(Color.black.opacity(0.74))
                Circle().stroke(gold.opacity(0.24), lineWidth: 7)
                Circle().trim(from: 0, to: phase)
                    .stroke(AngularGradient(colors: [gold.opacity(0.6), gold, .white.opacity(0.85), gold], center: .center),
                            style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if snapshot.kind == .goals {
                    HStack(spacing: -6) {
                        goalEmblem(symbol: "figure.walk", color: WatchCelebrationPalette.steps)
                        goalEmblem(symbol: "drop.fill", color: WatchCelebrationPalette.water)
                    }
                } else {
                    Circle().strokeBorder(gold.opacity(0.55), style: StrokeStyle(lineWidth: 2, dash: [1, 5]))
                        .padding(10)
                    Image(systemName: symbol).font(.system(size: notification ? 24 : 30, weight: .semibold))
                        .foregroundStyle(gold)
                }
            }
            .frame(width: illustrationHeight - 14, height: illustrationHeight - 14)
            .scaleEffect(0.82 + 0.18 * phase)
            .rotation3DEffect(.degrees(snapshot.kind == .badge ? (1 - phase) * 65 : 0), axis: (0, 1, 0))
        }
        .frame(height: illustrationHeight)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityHidden(true)
    }

    private func goalEmblem(symbol: String, color: Color) -> some View {
        ZStack {
            Circle().fill(Color.black)
            Circle().stroke(color.opacity(0.2), lineWidth: 3)
            Circle().trim(from: 0, to: phase).stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(color)
        }
        .frame(width: 28, height: 28)
    }

    private var symbol: String {
        switch snapshot.kind {
        case .goals: "checkmark"
        case .steps: "figure.walk"
        case .water: "drop.fill"
        case .personalRecord: "bolt.fill"
        case .milestone: "flag.fill"
        case .badge: "medal.fill"
        case .level: "chevron.up.chevron.up"
        }
    }

    @MainActor private func animate() async {
        guard !reduceMotion else { progress = 1; return }
        progress = 0
        await Task.yield()
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: notification ? 0.7 : 1.0)) { progress = 1 }
    }
}

private struct WatchCelebrationMetrics: View {
    let snapshot: CelebrationSnapshot
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.appTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if Calendar.current.isDateInToday(snapshot.occurredAt) {
                Text("Today").font(.caption2).foregroundStyle(.secondary)
            } else {
                Text(snapshot.occurredAt, format: .dateTime.month().day()).font(.caption2).foregroundStyle(.secondary)
            }
            ForEach(Array(snapshot.metrics.enumerated()), id: \.offset) { index, metric in
                if index > 0 { Divider() }
                metricRow(metric, index: index)
            }
            if snapshot.metrics.isEmpty, let subtitle = snapshot.subtitle {
                Text(subtitle).font(.body)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(Color.black.opacity(0.76), in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.12), lineWidth: 0.5) }
    }

    private func metricRow(_ metric: CelebrationSnapshot.Metric, index: Int) -> some View {
        let color = Self.color(for: metric.unit, theme: theme)
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(metric.label).font(.caption).foregroundStyle(.secondary)
                    Text(Self.formatted(metric.value, unit: metric.unit))
                        .font(.title3.weight(.bold).monospacedDigit()).foregroundStyle(color)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if !dynamicTypeSize.isAccessibilitySize {
                    ZStack {
                        Circle().stroke(color.opacity(0.20), lineWidth: 3)
                        Circle().stroke(color, lineWidth: 3)
                        Image(systemName: metric.unit == .steps ? "figure.walk" : metric.unit == .milliliters ? "drop.fill" : "checkmark")
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(color)
                    }
                    .frame(width: 32, height: 32)
                    .accessibilityHidden(true)
                }
            }
            if let reference = metric.reference, let kind = metric.referenceKind {
                Text(verbatim: "\(kind == .goal ? String(localized: "Goal") : String(localized: "Previous")) \(Self.formatted(reference, unit: metric.unit))")
                    .font(.caption2).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if snapshot.kind == .personalRecord, kind == .previous {
                    let delta = metric.value - reference
                    Text(verbatim: "\(delta < 0 ? "−" : "+")\(Self.formatted(abs(delta), unit: metric.unit))")
                        .font(.caption2.weight(.semibold)).foregroundStyle(color)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("watch.celebration.metric.\(index)")
    }

    static func color(for unit: CelebrationSnapshot.Unit, theme: AppTheme) -> Color {
        switch unit {
        case .steps: WatchCelebrationPalette.steps
        case .milliliters: WatchCelebrationPalette.water
        default: WatchCelebrationPalette.accent(theme)
        }
    }

    static func formatted(_ value: Double, unit: CelebrationSnapshot.Unit) -> String {
        if unit == .secondsPerKilometer {
            let seconds = Int(value.rounded())
            let remainder = (seconds % 60).formatted(.number.precision(.integerLength(2)))
            return "\(seconds / 60)′\(remainder)″/km"
        }
        let number = value.formatted(.number.precision(.fractionLength(0...1)))
        let name: String = switch unit {
        case .steps: String(localized: "steps")
        case .milliliters: "mL"
        case .kilometers: "km"
        case .meters: "m"
        case .kilograms: "kg"
        case .seconds: "s"
        case .secondsPerKilometer: "s/km"
        case .kilocalories: "kcal"
        case .minutes: String(localized: "min")
        case .points: String(localized: "points")
        case .level, .count: ""
        }
        return name.isEmpty ? number : "\(number) \(name)"
    }
}

/// The celebration surface is always dark even when watchOS hosts the long look
/// with a light asset appearance. Resolve a light foreground for every theme.
private enum WatchCelebrationPalette {
    static let steps = Color(red: 0.49, green: 0.83, blue: 0.77)
    static let water = Color(red: 0.55, green: 0.81, blue: 1)

    static func accent(_ theme: AppTheme) -> Color {
        if theme == .desertWarm { return Color(red: 1, green: 0.85, blue: 0.60) }
        var environment = EnvironmentValues()
        environment.colorScheme = .dark
        var color = theme.accentColor.resolve(in: environment)
        // Lift the luminance in linear color space without changing the theme hue.
        color.linearRed = color.linearRed * 0.7 + 0.3
        color.linearGreen = color.linearGreen * 0.7 + 0.3
        color.linearBlue = color.linearBlue * 0.7 + 0.3
        return Color(color)
    }
}

private struct WatchCelebrationRidge: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.height))
        path.addQuadCurve(to: CGPoint(x: rect.width * 0.45, y: rect.height * 0.55),
                          control: CGPoint(x: rect.width * 0.2, y: 0))
        path.addQuadCurve(to: CGPoint(x: rect.width, y: rect.height * 0.22),
                          control: CGPoint(x: rect.width * 0.72, y: rect.height * 1.08))
        path.addLine(to: CGPoint(x: rect.width, y: rect.height))
        path.closeSubpath()
        return path
    }
}
