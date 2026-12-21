---
tags: [workout-badges, seasonal-missions, legacy-rewards, immutable-receipts, recovery-archive, image-sharing, swiftui]
category: architecture
date: 2026-12-21
severity: important
related_files: [DUNE/Data/Persistence/PersonalRecordStore.swift, DUNE/Data/Persistence/AppOwnedBackup.swift, DUNE/Presentation/Life/SeasonalMissionHubView.swift, DUNE/Presentation/Life/BadgeCollectionShare.swift]
related_solutions: [2026-12-20-seasonal-mission-calendar-and-immutable-awards]
---

# Solution: Unified badge collection and immutable workout unlock receipts

## Problem

Workout reward state previously held durable unlocked string keys and a capped reward timeline. Personal-record views showed the 16 cumulative goals; time-limited event medals lived in a separate year-scoped collection. A current best PR can change, so its timestamp/value cannot establish the first earned medal. Exporting/merging legacy backup metadata without consulting exact legacy history can replace a known award date with conflicting data.

## Solution

| File | Change | Reason |
|---|---|---|
| `PersonalRecord.swift`, `WorkoutActivityType.swift` | Typed receipt and collection view data; validate PR and milestone keys and conditions | Immutable identity and original value |
| `PersonalRecordStore.swift` | Optional per-key receipts in existing Codable reward state; exact legacy event recovery; 16 definitions plus every unlocked key; notify after lock release | Preserve old, undated, and future earned badges without modifying eligibility or points |
| `AppOwnedBackup.swift` | Normalize matching exact legacy evidence on both sides before metadata merge; reject mismatched dates, IDs and typed data | Never replace a first unlock with conflicting archive data |
| `SeasonalMissionHubView.swift`, `SeasonalMissionEntryCardView.swift` | All/Workout/Seasonal collection; tab-owned navigation from Today, Activity, Life and Personal Records; adaptive art and filters | Preserve routes and old seasonal year/country exploration |
| `WorkoutBadgeRevealView.swift`, `BadgeCollectionShare.swift`, `ShareImageSheet.swift` | Shared original medal drawing, earned-only frozen poster with standard Feed/Story/theme/date options | Consistent visual identity, no raw workout values or IDs in exported images |

The collection authority is the persisted `unlockedBadges` set. Known PR/milestone identities are parsed from exact keys; opaque legacy keys remain visible as earned. An exact single-PR badge event or exact milestone badge event may recover an original date. Promote exact evidence before history trimming; summary-only reads avoid repeating migration work. Archive validation reconciles explicit metadata with retained exact history.

### Historical date restoration

Opening or refreshing the collection automatically reads the full available HealthKit workout history and local exercise records, including completed sets. The replay deduplicates linked and archived workouts, sorts the available record dates, and evaluates the original badge conditions for already-earned identities. It also uses retained reward events, processed-workout signatures and cached PR winners where the underlying workout data is incomplete. The 16 cumulative definitions use chronological PR events, distinct kinds, training volume, workout days, qualifying 20-minute streak days, training anniversary, lift improvements and pace. Missing receipt dates are stored with reconstructed provenance and can move earlier when older evidence syncs. Original dated receipts take precedence over replay results, including during backup merging. Workout history, PR winners, reward points, and unlocked identities are preserved.

The detail view and individual share poster label a reconstructed date as `Workout History Date` (운동 기록 기준 획득일). When the source history contains no qualifying evidence, the earned badge remains visible and its date can be retried on a later collection refresh.

### Current best and first-award value

The first-award receipt preserves the original achievement (for example, 4.46 km). The collection refresh independently projects current best records from the available workout history and cached wins (for example, a later 15 km run). This projection does not consume a PR reward or modify receipt history. The list displays the current value and its corresponding record date; the detail displays the first-award value separately when it differs. Cumulative goals use actual live and historical progress without summing overlapping totals. Stair-machine context includes confirmed or estimated floors, exact exercise duration, levels, calories and steps when available. When the original record metric is missing, recent stair evidence is labeled with its own date and unit. Native iPad captures are archived in the current-record gallery.

The image share surface reuses the native `ShareImageSheet` and system `ShareLink`. Feed is 1080×1350 with up to six medals, Story is 1080×1920 with up to nine medals; remaining count is displayed. Individual posters display the original artwork prominently. Only earned badges appear; dates default off, and a single unknown award date is unavailable. Poster text and artwork use earned definitions, not underlying workouts or health measurements. No external recipient is selected by the implementation or tests.

## Prevention

- Keep archive keys and first-unlock snapshots stable; never infer first date from updated personal best or cumulative evaluation history.
- Accept older archives without new optional metadata. Merge exact evidence before any new receipt enrichment and reject conflicting date or identity; do not sum reward points.
- For a pre-V21 test archive remove both note entities and the later InBody table. Reject impossible partial table sets.
- Use actual scroll reachability before asserting lazy grid content is absent; preserve selected filter and verify tap/detail. Break long SwiftUI modifier chains into named components when type checking times out.
- Keep the workout tile's current value and record date visible throughout history recovery. Reserve intrinsic text space for initially unavailable records and locked goal descriptions, and align grid items at the top. Reserve optional stair context after the date when the current value is available to keep the value aligned with other medals. The recovery regression enters through the league, delays history publication, compares tile frames and rendered record text positions, and verifies the recovered value survives re-entry.
- Render shared poster via exact format size and immutable input. Test date opt-in, unknown dates, locked exclusion, and both image dimensions. Preserve source provenance and synthetic data with actual screenshots.

## Evidence and announcement candidate

The approved [Astra layout](../../design/layout-map/unified-badge-collection.md) and [actual native capture gallery](../../design/phone-design-map/actual/unified-badge-collection-2026-12-21/index.html) are linked separately. Scoped workout, backup and seasonal unit tests cover 76 unique cases; share and existing share renderer suites pass 30 additional tests. Actual iPhone, iPad and Duo capture result counts are recorded in the gallery. No physical HealthKit or system-recipient transfer is claimed.

Release candidate for iPhone and iPad: **모은 배지를 한곳에서 보고 공유하기**. Today/Activity/Life 배지 컬렉션 또는 개인 기록의 배지 전체 보기 → 전체/운동/기념일 → 획득 배지 선택 → 오른쪽 위 공유. 앱이 보유한 기존 기록을 표시하며 획득일이 없는 배지는 확인 상태를 유지한다. Use the native entry, detail, and share preview images in the linked capture gallery for the announcement; release version to be selected with the release catalog.
