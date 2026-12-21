import StoreKit
import SwiftUI
import UIKit

enum AppReviewSource: String, CaseIterable {
    case workout, today, life, wellness

    var threshold: Int {
        self == .today ? 5 : 3
    }

    var daysKey: String {
        "com.raftel.dailve.review.\(rawValue).days"
    }
}

/// Local policy for asking StoreKit to display its own review interface.
@MainActor
final class WorkoutReviewPolicy {
    private static let countKey = "com.raftel.dailve.review.completedSessions"
    private static let versionKey = "com.raftel.dailve.review.requestedVersion"

    private let defaults: UserDefaults
    private let version: String
    private let calendar: Calendar

    init(defaults: UserDefaults, version: String, calendar: Calendar? = nil) {
        self.defaults = defaults
        self.version = version
        var localCalendar = Calendar(identifier: .gregorian)
        localCalendar.timeZone = .autoupdatingCurrent
        self.calendar = calendar ?? localCalendar
    }

    var isEligible: Bool { isEligible(for: .workout) }

    func isEligible(for source: AppReviewSource) -> Bool {
        guard !version.isEmpty, defaults.string(forKey: Self.versionKey) != version else { return false }
        if source == .workout {
            return defaults.integer(forKey: Self.countKey) >= source.threshold
        }
        return Set(defaults.stringArray(forKey: source.daysKey) ?? []).count >= source.threshold
    }

    func recordCompletedSession() -> Bool {
        let count = defaults.integer(forKey: Self.countKey)
        if count < AppReviewSource.workout.threshold {
            defaults.set(max(0, count) + 1, forKey: Self.countKey)
        }
        return isEligible
    }

    /// Count a qualifying user interaction once on each local calendar day.
    func recordEngagement(for source: AppReviewSource, on date: Date = .now) -> Bool {
        guard source != .workout else { return recordCompletedSession() }
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = components.year, let month = components.month, let day = components.day else {
            return false
        }
        let key = "\(year)-\(month)-\(day)"
        var dates = Set(defaults.stringArray(forKey: source.daysKey) ?? [])
        guard dates.insert(key).inserted else { return false }
        defaults.set(dates.sorted(), forKey: source.daysKey)
        return isEligible(for: source)
    }

    /// StoreKit does not tell us whether its prompt appeared or how the user responded.
    func claimRequest(for source: AppReviewSource = .workout) -> Bool {
        guard isEligible(for: source) else { return false }
        defaults.set(version, forKey: Self.versionKey)
        return true
    }

    #if DEBUG
    func resetForUITest(completedSessions: Int = 0) {
        defaults.set(completedSessions, forKey: Self.countKey)
        for source in AppReviewSource.allCases where source != .workout {
            defaults.removeObject(forKey: source.daysKey)
        }
        defaults.removeObject(forKey: Self.versionKey)
    }

    func seedForUITest(_ source: AppReviewSource) {
        for offset in 1..<source.threshold {
            if let date = calendar.date(byAdding: .day, value: -offset, to: .now) {
                _ = recordEngagement(for: source, on: date)
            }
        }
    }
    #endif
}

/// Owned by the outer presenter, so a completed visit or workout is counted once.
@MainActor
final class WorkoutReviewFlow {
    private let requester: WorkoutReviewRequester
    private let source: AppReviewSource
    private let requestOwner = UUID()
    private weak var window: UIWindow?
    private var completed = false
    private var eligible = false

    init(requester: WorkoutReviewRequester = .shared, source: AppReviewSource = .workout) {
        self.requester = requester
        self.source = source
    }

    func recordCompletion() {
        guard !completed else { return }
        completed = true
        eligible = requester.recordCompletion(for: source)
    }

    func didDismiss() {
        let shouldSchedule = eligible
        completed = false
        eligible = false
        if shouldSchedule {
            requester.scheduleAfterDismissal(in: window, source: source, owner: requestOwner)
        }
    }

    func discardCompletion() {
        completed = false
        eligible = false
        cancelPendingRequest()
    }

    func attach(to window: UIWindow) {
        self.window = window
    }

    func cancelPendingRequest() {
        if let window { requester.cancel(in: window, owner: requestOwner) }
    }
}

@MainActor
final class WorkoutReviewRequester {
    static let shared = WorkoutReviewRequester()

    private let policy: WorkoutReviewPolicy
    private let enabled: Bool
    private var requestTask: Task<Void, Never>?
    private weak var observedWindow: UIWindow?
    private var observedOwner: UUID?
    private var interactionObserver: WorkoutReviewInteractionObserver?

    init(
        policy: WorkoutReviewPolicy = WorkoutReviewPolicy(
            defaults: .standard,
            version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        ),
        enabled: Bool? = nil
    ) {
        self.policy = policy
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        let isUITesting = arguments.contains("--uitesting") || arguments.contains("--healthkit-permission-uitest")
        let reset = isUITesting && arguments.contains("--ui-test-workout-review-reset")
        let seed = isUITesting && arguments.contains("--ui-test-workout-review-two-sessions")
        let requested = isUITesting && (
            arguments.contains("--ui-test-workout-review-version-requested")
                || arguments.contains("--ui-test-rating-version-requested")
        )
        let dailySources = AppReviewSource.allCases.filter {
            $0 != .workout && isUITesting && arguments.contains("--ui-test-rating-\($0.rawValue)-ready")
        }
        self.enabled = enabled ?? (
            !isUITesting || reset || seed || requested || !dailySources.isEmpty
                || arguments.contains("--ui-test-workout-review")
        )
        if enabled == nil && (requested || reset || seed || !dailySources.isEmpty) {
            policy.resetForUITest(completedSessions: requested ? 3 : seed ? 2 : 0)
            dailySources.forEach { policy.seedForUITest($0) }
            if requested { _ = policy.claimRequest() }
        }
        #else
        self.enabled = enabled ?? true
        #endif
    }

    func recordCompletion(for source: AppReviewSource = .workout) -> Bool {
        enabled && policy.recordEngagement(for: source)
    }

    func scheduleAfterDismissal(in window: UIWindow?, source: AppReviewSource, owner: UUID) {
        // A completion in another window must not replace an already eligible request.
        guard requestTask == nil, enabled, policy.isEligible(for: source), let window, window.isKeyWindow,
              let scene = window.windowScene, scene.activationState == .foregroundActive,
              let controller = Self.visibleController(in: window.rootViewController) else { return }

        let observer = WorkoutReviewInteractionObserver { [weak self] in self?.cancel() }
        window.addGestureRecognizer(observer)
        observedWindow = window
        observedOwner = owner
        interactionObserver = observer

        requestTask = Task { @MainActor [weak self, weak window, weak scene, weak controller] in
            do {
                try await Task.sleep(for: .seconds(2))
            } catch {
                return
            }
            guard let self else { return }
            defer { self.cancel() }
            guard !Task.isCancelled, let window, let scene, let controller,
                  scene.activationState == .foregroundActive, window.isKeyWindow,
                  Self.visibleController(in: window.rootViewController) === controller,
                  controller.transitionCoordinator == nil,
                  self.policy.claimRequest(for: source) else { return }
            AppStore.requestReview(in: scene)
        }
    }

    func cancel() {
        requestTask?.cancel()
        requestTask = nil
        if let interactionObserver {
            observedWindow?.removeGestureRecognizer(interactionObserver)
        }
        interactionObserver = nil
        observedWindow = nil
        observedOwner = nil
    }

    func cancel(in window: UIWindow, owner: UUID) {
        if observedWindow === window, observedOwner == owner { cancel() }
    }

    private static func visibleController(in root: UIViewController?) -> UIViewController? {
        guard let root else { return nil }
        if let presented = root.presentedViewController, !presented.isBeingDismissed {
            return visibleController(in: presented)
        }
        if let navigation = root as? UINavigationController {
            return visibleController(in: navigation.visibleViewController) ?? root
        }
        if let tabs = root as? UITabBarController {
            return visibleController(in: tabs.selectedViewController) ?? root
        }
        return root
    }
}

/// Associate an outer workout presenter with its own window, including on multi-window iPad.
private struct WorkoutReviewHost: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    let flow: WorkoutReviewFlow

    func body(content: Content) -> some View {
        content
            .background {
                WorkoutReviewWindowReader(flow: flow)
                    .frame(width: 0, height: 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .onDisappear { flow.cancelPendingRequest() }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { flow.cancelPendingRequest() }
            }
    }
}

extension View {
    func workoutReviewHost(_ flow: WorkoutReviewFlow) -> some View {
        modifier(WorkoutReviewHost(flow: flow))
    }
}

private struct WorkoutReviewWindowReader: UIViewRepresentable {
    let flow: WorkoutReviewFlow

    func makeUIView(context: Context) -> WindowView {
        WindowView(flow: flow)
    }

    func updateUIView(_ view: WindowView, context: Context) {
        view.flow = flow
        if let window = view.window { flow.attach(to: window) }
    }

    final class WindowView: UIView {
        var flow: WorkoutReviewFlow

        init(flow: WorkoutReviewFlow) {
            self.flow = flow
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) {
            return nil
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let window { flow.attach(to: window) }
        }
    }
}

/// A short-lived observer that fails immediately, allowing the original touch to proceed.
@MainActor
private final class WorkoutReviewInteractionObserver: UIGestureRecognizer {
    private let onTouch: () -> Void

    init(onTouch: @escaping () -> Void) {
        self.onTouch = onTouch
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
    }

    required init?(coder: NSCoder) {
        return nil
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        state = .failed
        onTouch()
    }
}
