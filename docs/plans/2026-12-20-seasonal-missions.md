---
topic: seasonal-missions
date: 2026-12-20
status: approved
confidence: medium
related_solutions:
  - ../solutions/architecture/2026-12-12-notification-badge-award-snapshot.md
  - ../solutions/architecture/2026-03-29-badge-unlock-logic-connection.md
  - ../solutions/architecture/2026-03-04-life-tab-healthkit-auto-achievements.md
---

# Implementation Plan: Annual Event Missions and Badge Collections

## Context and requirements

The user approved the interactive [world and regional collection](../design/layout-map/regional-missions-proposal.html) and [annual editions](../design/layout-map/seasonal-missions-proposal.html), including 13 global and 59 regional events. Ship the actual app flow with event/edition-specific unlocks and automatic yearly generation. The 2026 proposal was a fictional comparison, so production award eligibility begins in 2027.

- Life collection with World and Country tabs, year picker, progress/status filters, country search/interest preferences, artwork, mission details and award celebration.
- World/selected region active and upcoming missions exposed from Today/Life, Activity entry, Watch summary where supported. Honor existing navigation and theme.
- Catalog source of truth defines region, recurrence, localizable event/art name, mission rule and 2027 artwork. Generate occurrences for any supported year at runtime, preserve year-specific identity and completed award snapshots. Use known-date overrides for externally announced dates and Gregorian weekday/fixed rules, lunar dates as a calendar rule with 2027 verified overrides and source notes. Unconfirmed organizer dates remain unpublished until in catalog.
- New editions have deterministic variation in geometry, palette, surface treatment and composition, independent of app upgrades. Initial 2027 PNGs use approved original artwork. Preserve prior edition rendering/earned snapshot and year. Provide maintainable annual catalog/art generation/validation and verification for future years.
- HealthKit workout time/distance/day count, sleep and mindful-session queries plus local workout records, deduplicated and bounded. Automatic evaluation when relevant open/foreground/record refresh, no participation requirement. Past-event eligibility starts in 2027, 7-day late receipt window, end exclusive, app's selected calendar TimeZone. Missing/failed reads are pending/unavailable, not a fabricated 0 or completion.
- Persist immutable award occurrence ID and earned value/date/edition. Duplicate evaluation/reload is idempotent. User preferences and awards isolated per bundle. Use existing backup/storage/Watch transport patterns where appropriate.

## Alternatives

| Approach | Decision |
|---|---|
| Apple Fitness badge import | Rejected; no public award API. |
| Annual hardcoded dates and one image reused forever | Rejected; fails automatic management and annual identity. |
| Public calendar API at app launch | Rejected initially; network/credential dependency and uncertain date semantics. Curated catalog with recurrence and source validation works offline. |
| Rewrite weekly achievement engine | Rejected; separate occurrence evaluator with existing HealthKit and workout dedup utilities. |
| New database migration | Prefer additive persisted event state with stable IDs and archive integration after inspecting backup constraints. |

## Affected files

| File / group | Change |
|---|---|
| DUNE/Domain/Models/SeasonalMission.swift | Domain catalog, occurrence, recurrence, rule and award types |
| DUNE/Domain/UseCases/SeasonalMissionEvaluator.swift | Pure duration/distance/distinct-day/mindful/sleep rule and event status calculations |
| DUNE/Resources/SeasonalMissions/ and asset catalog | 2027 event definitions and 72 original app-sized artworks |
| DUNE/Data/Persistence/SeasonalMissionStore.swift | Atomic idempotent award and region preferences storage |
| DUNE/Data/HealthKit/SeasonalMissionEvidenceService.swift, HealthKitManager.swift | bounded evidence reads and additional mindful read |
| DUNE/Presentation/…/SeasonalMission*.swift | Store bridge, artwork and approved native collection/detail/reveal |
| DUNE/Presentation/Life/LifeView.swift, DUNE/App/ContentView.swift | Root entry and foreground refresh/navigation |
| DUNE/Presentation/Dashboard, Activity, Watch | entry summary and existing WatchConnectivity transport where applicable |
| Shared/Resources/Localizable.xcstrings, DUNEWatch/Resources/Localizable.xcstrings | en/ko/ja |
| DUNE/project.yml if necessary | shared resources/target membership |
| scripts/validate-seasonal-missions.py and tests | catalog, future rules, artwork maintenance checks |
| DUNETests/*SeasonalMission* | pure calendar, evaluator, persistence, data-state tests |
| DUNEUITests/* | collection, filters, mission/detail/reveal paths |
| docs/design/layout-map and actual design map | approved proposals, new screen IDs and actual affected device captures |
| docs/releases | What's New announcement decision and evidence |

## Steps and verification

1. Implement independent domain, recurrence and seed catalog. Validate all entries/asset IDs, dates and year changes, date rule overrides, actual 2027 artwork and deterministic year-specific variants. Check 13/59 count, uniqueness, date boundaries. Add regression unit tests and data validation.
2. Implement data/service/persistence. Reuse WorkoutQueryService, SleepQueryService, WorkoutSummary duplicate rules and app-owned records. Mindful duration query and HealthKit read permissions; persist awards under stable keys, re-evaluate recent periods, do not assign missing evidence. Validate duplicate/late data, reload, error, local/HealthKit overlap.
3. Implement native SwiftUI world/regional collection, interests/search/filter/year, mission detail/status, achieved badge reveal, entry paths and scaled artwork. Add success/missing data UI seeds only under existing test mechanisms. Localize en/ko/ja, format catalog manually, check source assets and use accessibility IDs.
4. Add Watch/Today/Activity entry paths, shared snapshot if appropriate, developer-maintainable future edition/catalog logic and resource verification. Ensure Watch uses existing workout start/navigation and preserves scroll style. App version date should allow upcoming 2027 when launched late in 2026.
5. Regenerate projects and test exact unit and iPhone UI selectors. UI selector: new SeasonalMissionUITests, covering root → world → country/search → detail → achieved/collection and status. Affected compact and regular iOS/iPad/Duo, Watch if UI changed, capture actual app screen for each affected path using owned devices only. No local full regression requested. Use standard deadline wrappers jobs=2 and evidence reuse. Verify format check before/after build; run catalog validation and related unit tests. Inspect actual capture source and register changed screen IDs. 
6. Review diff and resolve findings, document architecture, ship through approved DUNE branch/PR/regular merge only after actual relevant verification.

## Edge cases

| Case | Handling |
|---|---|
| Year rollover | Occurrence IDs include event ID/year; no retroactive 2026 fake achievements. New year generates a new distinct edition. |
| DST, midnight, leap/weekday dates | Gregorian calendar and half-open local day intervals, date-component addition, tests. |
| Lunar/organizer-specific dates | Year overrides and documented recurrence; announcement-only dates absent until confirmed. |
| Identical dates of multiple events | Assess independently, deduplicate within the same award, country scopes preserved. |
| Health permission missing/revoked | No fabricated success, display unavailable or checking. |
| Late arrival, duplicate or overlapping workouts | End-exclusive date, recent grace interval, stable source ID; prevent repeated award. |
| Data edited/deleted after award | Preserve awarded snapshot, never overwrite with different performance. |
| Prior year collection | Existing acquired editions persist, same series has distinct year art. |
| Watch offline | Show timestamped last received context or available upcoming catalog, do not imply current completion. |
| Narrow / regular / large type | Responsive grids, explicit labels and no horizontal overflow. |

## Testing strategy

Targeted Swift Testing selectors for SeasonalMission model/evaluator/store/provider, UI new feature only plus directly affected shared navigation/Watch consumer. UI actual evidence required on owned iPhone/iPad/Duo and Watch if changed. Build compiled tests reused as build proof, otherwise standard build-ios. Record selector and result, actual design-map captured state IDs, failure information and unresolved limits. Current worktree and hosted repository origin/main SHA  bf447619f57f294463a5fbb52f1d46ac9c40161e verified. User authorized full run, no local full suite requested.

## Risks

| Risk | Mitigation |
|---|---|
| 72 full-size assets increase bundle size | Resize using documented asset catalog rules while preserving appearance; keep source design art in docs. |
| Calendar facts can change | Persist specific yearly overrides and source URL, flag organizer-announced events; separate metadata update from automatic occurrence calculation. |
| Record read permissions and late sync | Bounded fetch, distinguish read failure, retry on refresh; idempotent storage. |
| Duplicate or corrupted stored award | Validate decoded state and merge by stable occurrence ID; preserve healthy prior entries. |
| Annual automatic art could look repetitive | Different silhouette and composition every edition, stable historical recipe/version; original authoring assets retained. |
| Platform navigation conflicts | Integrate existing route ownership, test feature paths and preserve tab scroll behavior. |

## Confidence

Medium: approved prototype and prior HealthKit/persistence implementations reduce UI and data uncertainty; multi-platform UI, backup and health permission verification require execution.


## Implementation and current verification

- Production seed: 72 event definitions, 13 world and 59 country/region events spanning 42 region codes. The 2027 collection uses the approved 512px transparent assets. Annual event-specific offsets vary all frame, material, palette and composition treatments from year to year while preserving the original motif and awarded snapshots.
- The monthly `Seasonal Mission Calendar` action checks current and next editions. Live 2028 candidate discovery found 71 dated entries including two provisional KASI dates; 69 recurring dates generate automatically in the bundled app. Korean New Year, Chuseok and World Sleep Day remain gated on confirmed catalog dates. The workflow creates artifacts for review and does not automatically publish provisional dates.
- Catalog validator and Python maintenance tests: 72 assets/definitions verified, 10 tests passed. Native unit tests: 76 tests in 8 selected suites passed, including versioned artwork and real 2027/2028 Watch thumbnail rendering inside the 48 KB transport limit. The final review additionally covered distinct adjacent workouts, the active Watch mission priority and the maximum participation window of 38 days plus seven days for late evidence.
- Actual iOS UI: iPhone 4 unique cases plus 2 final hit-area rechecks, iPad 4, Duo folded 4 (2 successful initial cases and 2 corrected BackButton cases), Duo open 4. Both Duo active displays were read before/after. [70 actual captures and provenance](../design/phone-design-map/actual/seasonal-missions-2026-12-20/index.html).
- Watch H08: the original carousel swipe tests overshot the mission page. After the user resumed the work, the active workout mission was moved to the first carousel page while the order of other exercise cards is preserved. The fresh, current mission takes priority over older late-sync missions. `WatchSeasonalMissionUITests/testActiveSeasonalMissionIsFirstAndStartsWorkout` passed and produced the actual card and workout selection screenshots. The old failures remain in receipt history. Physical WatchConnectivity and HealthKit remain unverified.

### Release announcement candidate

새 소식 공지 대상이다. 사용자는 Today, Activity, Life의 기간 한정 미션에서 세계/국가와 연도를 선택하고, 기간 중 인정되는 운동·마음챙김·수면 기록으로 해당 에디션의 배지를 자동으로 획득한다. [진입 및 획득 결과의 실제 화면](../design/phone-design-map/actual/seasonal-missions-2026-12-20/index.html)은 합성 기록을 사용했다. 대상 릴리스 버전이 확정되면 공개 공지 카탈로그에 등록한다.
