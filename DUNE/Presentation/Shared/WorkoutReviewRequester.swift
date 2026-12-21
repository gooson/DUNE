import StoreKit
import SwiftUI
import UIKit

/// Local policy for asking StoreKit to display its own review interface.
@MainActor
final class WorkoutReviewPolicy {
    private static let threshold = 3
    private static let countKey = "com.raftel.dailve.review.completedSessions"
    private static let versionKey = "com.raftel.dailve.review.requestedVersion"

    private let defaults: UserDefaults
    private let version: String

    init(defaults: UserDefaults, version: String) {
        self.defaults = defaults
        self.version = version
    }

    var isEligible: Bool {
        !version.isEmpty && defaults.integer(forKey: Self.countKey) >= Self.threshold
            && defaults.string(forKey: Self.versionKey) != version
    }

    func recordCompletedSession() -> Bool {
        let count = defaults.integer(forKey: Self.countKey)
        if count < Self.threshold {
            defaults.set(max(0, count) + 1, forKey: Self.countKey)
        }
        return isEligible
    }

    /// StoreKit does not tell us whether its prompt appeared or how the user responded.
    func claimRequest() -> Bool {
        guard isEligible else { return false }
        defaults.set(version, forKey: Self.versionKey)
        return true
    }

    #if DEBUG
    func resetForUITest(completedSessions: Int = 0) {
        defaults.set(completedSessions, forKey: Self.countKey)
        defaults.removeObject(forKey: Self.versionKey)
    }
    #endif
}

/// Owned by the outer workout presenter, so a multi-exercise session is counted once.
@MainActor
final class WorkoutReviewFlow {
    private let requester: WorkoutReviewRequester
    private weak var window: UIWindow?
    private var completed = false
    private var eligible = false

    init(requester: WorkoutReviewRequester = .shared) {
        self.requester = requester
    }

    func recordCompletion() {
        guard !completed else { return }
        completed = true
        eligible = requester.recordCompletion()
    }

    func didDismiss() {
        let shouldSchedule = eligible
        completed = false
        eligible = false
        if shouldSchedule {
            requester.scheduleAfterDismissal(in: window)
        }
    }

    func attach(to window: UIWindow) {
        self.window = window
    }

    func cancelPendingRequest() {
        if let window { requester.cancel(in: window) }
    }
}

@MainActor
final class WorkoutReviewRequester {
    static let shared = WorkoutReviewRequester()

    private let policy: WorkoutReviewPolicy
    private let enabled: Bool
    private var requestTask: Task<Void, Never>?
    private weak var observedWindow: UIWindow?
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
        let requested = isUITesting && arguments.contains("--ui-test-workout-review-version-requested")
        self.enabled = enabled ?? (!isUITesting || reset || seed || requested || arguments.contains("--ui-test-workout-review"))
        if enabled == nil {
            if requested {
                policy.resetForUITest(completedSessions: 3)
                _ = policy.claimRequest()
            } else if reset || seed {
                policy.resetForUITest(completedSessions: seed ? 2 : 0)
            }
        }
        #else
        self.enabled = enabled ?? true
        #endif
    }

    func recordCompletion() -> Bool {
        enabled && policy.recordCompletedSession()
    }

    func scheduleAfterDismissal(in window: UIWindow?) {
        // A completion in another window must not replace an already eligible request.
        guard requestTask == nil, enabled, policy.isEligible, let window, window.isKeyWindow,
              let scene = window.windowScene, scene.activationState == .foregroundActive,
              let controller = Self.visibleController(in: window.rootViewController) else { return }

        let observer = WorkoutReviewInteractionObserver { [weak self] in self?.cancel() }
        window.addGestureRecognizer(observer)
        observedWindow = window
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
                  self.policy.claimRequest() else { return }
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
    }

    func cancel(in window: UIWindow) {
        if observedWindow === window { cancel() }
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
