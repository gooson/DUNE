# Game Center ranking recovery

## Scope

Restore the in-app 5K and activity leaderboards for a participating iPhone. Keep the current Game Center service, explicit consent, and account-bound submission receipts.

## Implementation

- `Competition.swift` and `GameCenterCompetitionService.swift`: identify the actual scoring occurrence by its start and end; look up the player's own published score without requiring any existing global rank; interpret the explicit unset-score response only for the personal lookup.
- `CompetitionModel.swift`: browse the available ranks even if publishing or another scope fails; preserve account, generation and receipt validation.
- `CompetitionRankingView.swift` and `CompetitionComponents.swift`: present the selected scope's actual result and error, independently from publishing or another scope. Keep the system Game Center action separate.
- Add model and scoped UI regressions. Retain a bounded, account-free GameKit failure code in developer builds for physical-device diagnostics.

## Verification

Check first-score submission and receipt readback with fixture data, empty versus unavailable, scope switching, occurrence boundaries, remote score conflicts and unrelated challenge failures. Test two affected iPhone UI paths. Real Game Center account and server receipt require a build installed on the participating device.

The physical-device diagnostics identified a retained earlier GameKit preseason interval containing the configured DUNE dates. Add an exact fixture for that interval and reject insufficient windows and mismatched regular occurrences before reinstalling on the same iPhone.
