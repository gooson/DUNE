import Foundation
import Testing
import UIKit
@testable import DUNE

@Suite("LaunchExperiencePlanner")
struct LaunchExperiencePlannerTests {
    @Test("Hosted unit tests use an isolated app while ordinary and UI test launches use DUNE")
    func isolatedUnitTestHostRouting() {
        let testEnvironment = ["XCTestConfigurationFilePath": "/tmp/fixture.xctestconfiguration"]
        #expect(DUNEAppEntryPoint.usesUnitTestHost(environment: testEnvironment, arguments: []))
        #expect(!DUNEAppEntryPoint.usesUnitTestHost(environment: [:], arguments: []))
        for argument in ["--uitesting", "--healthkit-permission-uitest"] {
            #expect(!DUNEAppEntryPoint.usesUnitTestHost(environment: testEnvironment, arguments: [argument]))
            #expect(!DUNEAppEntryPoint.usesUnitTestHost(environment: [:], arguments: [argument]))
        }
    }

    @Test("The hosted unit test app provides a window scene without configuring production intents")
    @MainActor
    func isolatedUnitTestHostScene() throws {
        #expect(UIApplication.shared.connectedScenes.contains { $0 is UIWindowScene })
        do {
            _ = try DUNEAppIntentStore.shared.workoutTemplates()
            Issue.record("The hosted unit test app configured the production intent store")
        } catch DUNEAppIntentError.unavailable {
            // The production runtime is intentionally never initialized.
        }
    }

    @Test("Workout health access action changes with the runtime and scene phase")
    @MainActor
    func workoutHealthAccessActionIdentity() async {
        let runtimeID = UUID()
        let action = WorkoutHealthAccessAction(runtimeID: runtimeID, scenePhase: .active) {
            .completed(canSaveWorkouts: true)
        }
        let recreated = WorkoutHealthAccessAction(runtimeID: runtimeID, scenePhase: .active) {
            .completed(canSaveWorkouts: true)
        }
        let inactive = WorkoutHealthAccessAction(runtimeID: runtimeID, scenePhase: .inactive) { .failed }
        let newRuntime = WorkoutHealthAccessAction(runtimeID: UUID(), scenePhase: .active) { .failed }

        #expect(action == recreated)
        #expect(action != inactive)
        #expect(action != newRuntime)
        guard case .completed(let canSaveWorkouts) = await action() else {
            Issue.record("Expected the injected authorization result")
            return
        }
        #expect(canSaveWorkouts)
    }

    @Test("Returning installs restore observers without this-launch authorization or an active scene")
    func returningInstallRestoresObservers() {
        #expect(LaunchExperiencePlanner.shouldRestoreHealthKitObservers(
            isHealthDataAvailable: true, hasRequestedAuthorization: true, isRunningTests: false
        ))
    }

    @Test("Observer restoration respects first install, availability, and XCTest isolation")
    func observerRestorationGuards() {
        for (available, requested, testing) in [(true, false, false), (false, true, false), (true, true, true)] {
            #expect(!LaunchExperiencePlanner.shouldRestoreHealthKitObservers(
                isHealthDataAvailable: available, hasRequestedAuthorization: requested, isRunningTests: testing
            ))
        }
    }

    @Test("HealthKit revalidates persisted completion once per launch", arguments: [false, true])
    func healthKitRevalidatesPersistedCompletion(completed: Bool) {
        let state = LaunchAuthorizationRequestState(
            isEligible: true,
            hasCompletedRequest: completed,
            hasAttemptedThisLaunch: false,
            shouldBypassLaunchExperience: false,
            revalidateEachLaunch: true
        )
        #expect(LaunchExperiencePlanner.shouldRequestAuthorization(for: state))
    }

    @Test("HealthKit revalidation still respects attempt, availability, and test bypass guards")
    func healthKitRevalidationRespectsGuards() {
        for (eligible, attempted, bypass) in [(true, true, false), (false, false, false), (true, false, true)] {
            let state = LaunchAuthorizationRequestState(
                isEligible: eligible,
                hasCompletedRequest: true,
                hasAttemptedThisLaunch: attempted,
                shouldBypassLaunchExperience: bypass,
                revalidateEachLaunch: true
            )
            #expect(!LaunchExperiencePlanner.shouldRequestAuthorization(for: state))
        }
    }

    @Test("Authorization requests run only when eligible and not yet completed this launch")
    func authorizationRequestsRunOnlyWhenEligible() {
        let shouldRequest = LaunchExperiencePlanner.shouldRequestAuthorization(
            for: LaunchAuthorizationRequestState(
                isEligible: true,
                hasCompletedRequest: false,
                hasAttemptedThisLaunch: false,
                shouldBypassLaunchExperience: false
            )
        )

        #expect(shouldRequest)
    }

    @Test("Authorization requests are skipped after a failed attempt in the same launch")
    func authorizationRequestsDoNotRepeatWithinSingleLaunch() {
        let shouldRequest = LaunchExperiencePlanner.shouldRequestAuthorization(
            for: LaunchAuthorizationRequestState(
                isEligible: true,
                hasCompletedRequest: false,
                hasAttemptedThisLaunch: true,
                shouldBypassLaunchExperience: false
            )
        )

        #expect(shouldRequest == false)
    }

    @Test("Authorization requests are skipped once the request completed")
    func authorizationRequestsDoNotRepeatAfterCompletion() {
        let shouldRequest = LaunchExperiencePlanner.shouldRequestAuthorization(
            for: LaunchAuthorizationRequestState(
                isEligible: true,
                hasCompletedRequest: true,
                hasAttemptedThisLaunch: false,
                shouldBypassLaunchExperience: false
            )
        )

        #expect(shouldRequest == false)
    }

    @Test("Authorization requests are skipped when launch extras are bypassed")
    func authorizationRequestsRespectBypassMode() {
        let shouldRequest = LaunchExperiencePlanner.shouldRequestAuthorization(
            for: LaunchAuthorizationRequestState(
                isEligible: true,
                hasCompletedRequest: false,
                hasAttemptedThisLaunch: false,
                shouldBypassLaunchExperience: true
            )
        )

        #expect(shouldRequest == false)
    }

    @Test("Bypass mode goes straight to ready")
    func bypassModeSkipsAllLaunchSteps() {
        let step = LaunchExperiencePlanner.nextStep(
            for: LaunchExperienceState(
                shouldBypassLaunchExperience: true,
                hasShownCloudSyncConsent: false,
                shouldPresentWhatsNew: true
            )
        )

        #expect(step == .ready)
    }

    @Test("Consent is first on a fresh launch")
    func consentComesFirst() {
        let step = LaunchExperiencePlanner.nextStep(
            for: LaunchExperienceState(
                shouldBypassLaunchExperience: false,
                hasShownCloudSyncConsent: false,
                shouldPresentWhatsNew: true
            )
        )

        #expect(step == .cloudSyncConsent)
    }

    @Test("What's New follows consent in the blocking launch flow")
    func whatsNewFollowsConsent() {
        let step = LaunchExperiencePlanner.nextStep(
            for: LaunchExperienceState(
                shouldBypassLaunchExperience: false,
                hasShownCloudSyncConsent: true,
                shouldPresentWhatsNew: true
            )
        )

        #expect(step == .whatsNew)
    }

    @Test("Ready is returned as soon as blocking launch surfaces are complete")
    func readyAfterBlockingSurfacesComplete() {
        let step = LaunchExperiencePlanner.nextStep(
            for: LaunchExperienceState(
                shouldBypassLaunchExperience: false,
                hasShownCloudSyncConsent: true,
                shouldPresentWhatsNew: false
            )
        )

        #expect(step == .ready)
    }

    @Test("What's New is last before ready")
    func whatsNewIsLastInteractiveStep() {
        let step = LaunchExperiencePlanner.nextStep(
            for: LaunchExperienceState(
                shouldBypassLaunchExperience: false,
                hasShownCloudSyncConsent: true,
                shouldPresentWhatsNew: true
            )
        )

        #expect(step == .whatsNew)
    }

    @Test("Ready is returned when all launch steps are complete")
    func readyWhenNothingElseRemains() {
        let step = LaunchExperiencePlanner.nextStep(
            for: LaunchExperienceState(
                shouldBypassLaunchExperience: false,
                hasShownCloudSyncConsent: true,
                shouldPresentWhatsNew: false
            )
        )

        #expect(step == .ready)
    }
}
