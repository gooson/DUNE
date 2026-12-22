---
topic: Life intake trends and recent amount replay
date: 2026-12-23
status: implemented
confidence: high
related_solutions:
  - docs/solutions/architecture/2026-12-13-intake-identity-and-offline-watch-delivery.md
  - docs/solutions/architecture/2026-12-13-coffee-intake.md
  - docs/solutions/architecture/2026-12-18-today-life-quick-record.md
---

# Life intake trends and recent amount replay

## Context and requirements

The user approved the [interactive design](../design/layout-map/life-intake-trends-proposal.html) and requested native implementation and actual Watch–iPhone synchronization verification. The current Life journal makes water prominent, hides caffeine below it, and opens a day-specific list. Watch offers fixed water presets and manually saved coffee favorites. A previous confirmed amount is unavailable after the existing two-day Watch snapshot window.

- Give a pinned duration habit, caffeine, and water comparable size and visual weight in the selected-day journal. Preserve other pins, workout sources, existing forms, goals, duplicate comparison, history, and fast presets. The duration example uses the named pinned habit and explicit time input.
- Open water and caffeine trend details from their cards. Show 7/30/90-day charts, historical goal or limit, record-day average/count, selected date value, last caffeine time, and intake list with timestamp/source. A missing record is a gap. Respect coffee water inclusion and pending/excluded records.
- Offer the latest confirmed water quantity and caffeine serving (dose, drink volume, optional name, water inclusion) as separate quick actions. Today uses current time and a new record identity with existing undo. A past date opens the populated form for time confirmation. Keep pending/excluded or deleted records out of recommendations. Do not infer a duration increment from a historical daily total.
- Keep the most recent confirmed quantities on Watch across gaps and across app restarts. Preserve local-first queue, idempotent receipt, comparison, and undo. Show current totals/sync state and retain custom amounts/favorites. Older snapshots must decode and can use their included records as a fallback.

## Approach and affected files

| Area | Files and change |
|---|---|
| Canonical intake data | `DUNE/Domain/Models/IntakeLedger.swift`, `WatchConnectivityModels.swift`, `DUNE/Data/Persistence/IntakeStore.swift` — grouped daily summary and optional last confirmed records in snapshot; existing save and queue APIs retained |
| iPhone/iPad/Duo | `DUNE/Presentation/Life/LifeJournalSection.swift`, `LifeIntakeSection.swift`, new trend/card views — balanced journal, range/selection, repeat and existing sheet actions |
| Watch | `DUNEWatch/Views/WatchIntakeView.swift` — recent amount buttons, current totals, presets, favorites, confirmation/undo |
| Localization | `Shared/Resources/Localizable.xcstrings`, `DUNEWatch/Resources/Localizable.xcstrings` — English, Korean, Japanese |
| Tests | `DUNETests/IntakeLedgerTests.swift`, `DUNEUITests/LifeIntakeUITests.swift`, `DUNEWatchUITests/WatchIntakeUITests.swift` and existing design capture helpers |
| Design/announcement | Approved HTML and layout map, actual design-map captures, release announcement eligibility and solution |

Keep the existing ledger and transport rather than adding another persistence database. The existing background `transferUserInfo` command/receipt remains authoritative. Apple documents that this transport needs a real paired device and is unavailable in Simulator. The user subsequently authorized merge after all supported simulator checks pass. Pair a dedicated Watch and iPhone simulator and exercise production connectivity where available. Physical delivery and receiving-device read-back remain a separate unverified condition if the simulator cannot activate or deliver the message. Sources: [Apple WCSession transferUserInfo](https://developer.apple.com/documentation/watchconnectivity/wcsession/transferuserinfo%28_%3A%29).

## Implementation steps

1. Extend ledger queries and Watch snapshot using optional backward-compatible recent records. Add tests for historical gaps, nil values, inclusion, ordering, coffee, legacy decode, and repeated receipt/undo. No transport redesign.
2. Implement the iOS balanced journal cards and metric details via existing SwiftUI theme and charts. Wire the selected-date history and manual/repeat actions. Add localized labels and identifiers.
3. Implement Watch quick-repeat from last confirmed input and preserve custom entry/favorites and original local persistence path. Add iOS/Watch UI tests and compare actual captures with the approved layout.
4. Build/test using the worktree simulator registry and standard runners one at a time. Verify paired-device transfer and read back persisted quantity/result on both endpoints, including undo. A paired transport is proved only by receiving-device read-back. Apple Simulator does not support background transferUserInfo.

## Edge cases and risks

| Case | Behavior |
|---|---|
| No record, no goal, partial days | Show missing state; exclude missing days from the mean, omit unavailable goal line |
| Historical goal changes | Apply date-specific goals/limits; show historical line |
| Coffee flagged for water | Include the drink amount once; repeat both values and inclusion flag with a fresh record |
| Independent near-duplicate, excluded, pending or deleted | Keep canonical inclusion semantics; no recommendation seeded by unresolved record |
| Old Watch snapshot or no snapshot | Decode old payload, use available included entries or presets; no unconfirmed phone totals |
| Offline Watch, retry, receipt ordering | Local queue committed before confirmation; no latest recommendation from queue until phone acknowledgement |
| Duration habit has no recent increment metadata | Use the existing accurate daily total editor; do not silently repeat the whole day |
| Physical Watch not visible | Check connection/availability while proceeding with native simulator flows and deterministic domain tests. Use the revised simulator gate; record unavailable real transport with its observed evidence |

## Testing strategy

- Target unit `DUNETests/IntakeLedgerTests` and existing tests for impacted duration record semantics. Cover 7/30/90 grouping and historical goals, nil, repeated intake and replay metadata, old snapshot compatibility, stale/duplicate delivery and undo.
- Target iOS UI `LifeIntakeUITests`: card taps, periods and day selection, water/caffeine repeat, form cancel for past day, undo/read-back, previous forms/history/goals; iPad/Duo affected arrangements and captures when available.
- Target Watch UI `WatchIntakeUITests`: recent water and coffee identity/amount, direct tap, local saved state and undo, preset fallback/custom/coffee favorites. Capture both impacted sizes if supported.
- Actual pairing verification: use owned iPhone and Watch simulators on a connected pair, synthetic intake, normal application launch and read-back on the receiver. Apply the real transport limitation if session activation or background delivery is unavailable. Use isolated app data and preserve existing records/settings.
- Pre-ship requires local targeted receipts, updated actual map for captured states, final review, and the revised user gate of all supported simulator checks. Record the actual paired transport result and its technical limitation.

## Confidence

High for shared data model and UI. Actual background delivery requires supported paired hardware. No new medical limits or estimations are introduced. The new feature is an announcement candidate after verification.
