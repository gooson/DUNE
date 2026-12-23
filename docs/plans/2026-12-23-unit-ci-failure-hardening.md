---
topic: Unit CI failure hardening
date: 2026-12-23
status: approved
confidence: high
related_solutions:
  - docs/solutions/general/2026-11-30-watch-scheme-format-and-location-delegate.md
  - docs/solutions/testing/2026-03-08-actions-unit-test-timeout-and-locale-drift.md
---

# Unit CI failure hardening

## Context

The 48-hour Actions audit found 15 Watch scheme setup failures, four iOS test host connection failures, and two historical compilation failures. Watch scheme normalization removes `buildArchitectures = "Automatic"`, which commit `c242dfdda` added to all three tracked Watch schemes. The existing normalization test fails on main.

The iOS connection failures occurred after successful build and simulator readiness. The host still opens the app runtime, registers notifications and App Intents, and starts widget and Nearby services before the first test. A blank root view alone does not prevent these effects. The exact blocked system call is unconfirmed.

Both historical competition build logs identify an obsolete `WorkoutBadgeMedalArtwork` initializer at `CompetitionComponents.swift:83–84`. Commits `d7ae5c44a` and `7be63b690` already corrected that code. The current implementation uses bundled medal art, and iOS CI #1120 passed.

## Requirements and approach

- Normalize omitted and explicit Automatic Watch architectures to the tracked format while preserving explicit alternative settings and other Watch scheme semantics. Keep the regenerated-versus-HEAD guard intact.
- Run the existing lightweight normalization regression in the Watch CI job before the expensive setup. Include the normalizer and clean-filter test inputs in the workflow paths.
- Route hosted unit tests to a minimal SwiftUI app before creating the production app. Preserve a real window scene for presentation tests. Ordinary app launches and existing UI test arguments continue through `DUNEApp`.
- Surface compiler diagnostics from the build-for-testing log while preserving the exit code and full artifact. Keep the already corrected competition code unchanged.

## Affected files

| File | Change |
|---|---|
| `scripts/lib/regen-project.sh` | Watch architecture normalization |
| `scripts/tests/test-watch-scheme-normalization.py` | Default, omitted and explicit architecture regression |
| `.github/workflows/test-unit.yml` | Early Watch normalization check and precise path filters |
| `DUNE/App/DUNEApp.swift` | Unit host routing before app initialization |
| `DUNETests/LaunchExperiencePlannerTests.swift` | Launch routing and real unit host regression |
| `scripts/test-unit.sh`, `scripts/tests/test_unit_test_runner.py` | Early compiler-error reporting and regression |

## Implementation and verification

1. Reproduce and fix the Watch regression, including older serialized schemes and explicit architecture values. Run the normalization fixture and shell syntax checks. Keep byte-exact CI comparison, and exercise its fake-run fixture.
2. Implement the unit-host entry point in the existing app file. Check supported launch arguments, XCTest detection, and availability of a connected UIWindowScene. Run the targeted `LaunchExperiencePlannerTests`, `CompetitionMedalAssetTests`, and the representative hosted window test `CardioAtlasLiveRestorePresentationTests/testOpenStairDetailShowsRestoredLocalPin` with the standard owned-simulator runner. These also compile the corrected competition code. No app UI layout or production feature behavior changes, so no UI test or design-map update is needed.
3. Report early build diagnostics without relying on the final 80 lines. Assert that a compiler error followed by extensive output still appears and that exit 65 does not boot the simulator or execute tests.
4. Verify script contracts, review all changes, and record the solution. Actual hosted CI timing is an external condition. A passing local targeted run establishes the isolated host behavior; a new GitHub run establishes the CI outcome when available.

## Edge cases and risks

| Case | Handling |
|---|---|
| Watch scheme already includes Automatic | Idempotent normalization |
| Watch scheme specifies Universal or other explicit value | Preserve the value |
| XCTest UI runner arguments are present | Retain the production app path |
| Hosted test creates a UIWindow from an existing scene | Minimal host still creates a real window scene |
| Build log contains the error before many compile lines | Bounded diagnostic summary plus full artifact |
| GitHub simulator hang is infrastructure-specific | Keep CI readiness and deadline protections, record remote validation separately |

Local checkpoints use the existing scoped verification and process budgets. XcodeGen is unavailable in this checkout's environment, so use the tracked project with `--no-regen` for the targeted local compile/test and verify normalization independently. CI regenerates with its existing XcodeGen installation.
