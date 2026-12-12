---
topic: Life and Watch intake records
date: 2026-12-12
status: approved
confidence: medium
related_solutions:
  - ../solutions/architecture/watch-settings-sync-pattern.md
  - ../solutions/general/2026-03-08-watch-template-sync-background-request.md
related_brainstorms: []
---

# Life and Watch intake records

## Context

The approved browser board adds a daily water and caffeine card to Life's selected-day Quick Journal and a one-tap recorder to the idle Watch home. Life currently stores the water habit in servings or a custom habit unit. Neither the habit store nor the Watch workout transport owns a dated intake ledger. The base is GitHub main at cea285f15beeb3f5aa37d94a9ba1f66bd51a399a.

## Requirements

- Preserve the existing water habit and its history. Store each new intake with an identifier, kind, quantity, intake timestamp and originating device. Use mL for water and mg for caffeine.
- In Life show selected-day totals, water goal progress and the last included caffeine time. Support visiting the history, editing, deleting and undoing a change. Start with an unset water goal and an unset personal caffeine upper limit. Changing a setting starts from the day it was changed.
- On Watch, keep the entry near existing workout navigation. Make 250 and 500 mL water and 50 and 100 mg caffeine single-tap options for the current time, with custom quantity and timestamp available separately.
- Commit locally before confirmation or transmission. Show waiting, confirmed and failed-sync states and retry failed transfers. Intake confirmation needs an application receipt from the phone.
- Surface independent, same-type and same-quantity iPhone/Watch records with nearby timestamps for user comparison. Hold the later arrival out of totals pending a decision. Preserve records selected out of totals in history. Repeated delivery of the same ID must be idempotent.
- Apple Health import and export are outside the approved implementation. The preview used synthetic external samples to demonstrate the future source flow.

## Approach

Use a local versioned JSON store with atomic replacement in Application Support. The iPhone is authoritative for confirmed records, goals and duplicate decisions. The Watch persists pending creates and undos alongside a cached recent ledger. Send operations using the existing WatchConnectivity session and process them on the existing main-actor delegates. Send current state via the existing application context, preserve workout and settings keys, and send acknowledged operations by background user-info transfer. Keep a record tombstone on removal to reject a late create retry. Apply canonical snapshots monotonically and reconcile pending operations by record ID. A snapshot includes the current and previous days needed by the Watch experience. The phone retains older records in its ledger.

Reusing the habit log would mix day totals and event timestamps and cannot retain origin or duplicate decisions without changing historic habit behavior. A new SwiftData/CloudKit schema would broaden the persistence and migration surface without providing the required application receipt or Watch offline outbox.

## Affected files

| Area | Paths |
|---|---|
| Domain, storage and sync | DUNE/Domain/Models/IntakeLedger.swift, DUNE/Domain/Models/WatchConnectivityModels.swift, DUNE/Data/Persistence/IntakeStore.swift, both WatchConnectivity session managers, DUNE/project.yml |
| iPhone | DUNE/Presentation/Life/LifeView.swift, LifeJournalSection.swift and new intake views |
| Watch | DUNEWatch/ContentView.swift, Views/CarouselHomeView.swift and a new Watch intake view |
| Localization | Shared/Resources/Localizable.xcstrings and any affected Watch catalog entries |
| Verification | DUNETests/IntakeLedgerTests.swift, DUNEUITests/LifeIntakeUITests.swift, DUNEWatchUITests/WatchIntakeUITests.swift |
| Design | Life/Watch layout map and linked native captures, synthesis and validation notes |

## Implementation steps

1. Land the model, durable storage, duplicate comparison and shared transfer types. Verify boundaries and repeated/out-of-order delivery with focused tests.
2. Add the Life and Watch entry, summary, form and confirmation screens. Include accessibility labels, the input date range, a retry path and a reversible deletion. Verify localization formatting and UI selectors.
3. Bind the screens to the existing session delegates. Compare snapshots and operation receipts. Capture the affected screens on owned devices and perform read-only review on the exact branch diff.

## Edges and risks

| Case | Expected result |
|---|---|
| No entries, no setting, or no Watch snapshot | Show the available values and an explicit unknown or missing state. |
| Past day, midnight and a DST boundary | Attribute intake to the selected local calendar day and compute each daily period using Calendar. |
| A create arrives after its undo | Preserve the delete identity and suppress the old create. |
| A snapshot arrives before a receipt or after a newer snapshot | Avoid double inclusion and retain the newest confirmed state. |
| Same value from two devices | Compare independent records. Hold the candidate pending an explicit decision. |
| Retry, persistence failure, reachability changes | Keep the durable queue and show a recoverable error; acknowledged state requires successful phone persistence. |
| Simulator does not deliver background WatchConnectivity traffic | Verify operation/reconciliation logic deterministically and report transport verification separately. |

## Testing strategy

Use the repository's scoped build and test runners, one heavy execution at a time with worktree-owned devices. Initial UI planning ran on the clean base; rerun against the implementation before selecting tests. Select only the new ledger tests and iPhone/Watch UI classes, including Life add/history/setting behavior and Watch one-tap/undo. Capture the affected Life and Watch states, check other supported form factors that render the changed Life layouts, and confirm catalog formatting before and after the build. Use the Apple Watch Connectivity transfer documentation and the repository's existing settings/app-context merge as references.

Confidence is medium until the offline lifecycle, device timing, native layouts and delivery evidence are verified.

