---
topic: Share poster visual redesign
date: 2026-12-21
status: approved
confidence: high
related_solutions: [2026-12-18-unified-share-cards, 2026-12-15-hero-share-images, 2026-12-12-workout-share-editions]
related_brainstorms: [2026-12-15-social-share-cards]
---

# Implementation Plan

## Context
The approved [Astra design](../design/layout-map/share-redesign-preview.html) restores metric-specific visuals and the information users see in the app. The shared artwork, ratio and theme options are existing presentation infrastructure. The current generic poster drops workout details and steps from today's insight and event names, duration and source from its timeline. No personal screenshots or values are included in the repository.

## Requirements and approach
- Render 15 types: eleven hero shares, workout, personal record, badge collection and cardio atlas/edition. Preserve native source entry points. Use existing ImageRenderer, artwork, palettes, localization and PNG pipeline.
- Prioritize information layout: battery + trend, condition ring + trend, insight time/steps/breakdown, timeline dial + rows, recovery debt ring + bars, readiness and wellness score ring + evidence, load gauge, tonight outlook emblem + meter, body age coverage, habit ring + checks, workout set data/icon, PR trophy/comparison, badge artwork, cardio metrics/opt-in route.
- Keep date, event times, named activities and source disclosure opt-in; QR becomes optional. Current render result must match all selections before save/share. Respect unavailable/partial/calibrating states, historical day, unknown time, no route and existing sensitive-field exclusions. Use actual available data; omit unknown values.
- Improve composer so preview and format/theme/appearance/privacy controls are accessible without crowding; retain error/retry and system share.
- Alternatives: screenshot the card (would expose unrelated UI and lose poster ratio), add new export engine (duplicates existing renderer); selected: extend frozen snapshot and native SwiftUI renderers.

## Affected files
| Area | Files |
|---|---|
| Hero | DUNE/Presentation/Shared/HeroShare/{HeroShareSnapshot,HeroSharePoster,HeroSharePreview}.swift |
| Producers | DUNE/Presentation/Dashboard/TodayHeroShareSnapshot.swift, TodayDailyBriefView/TodayTimelineView, DailyWorkoutLoadView, WellnessSleepPredictionCard, WellnessRecordCoverageView and score callers as required |
| Specialized | DUNE/Presentation/Exercise/Components/{ShareImageSheet,WorkoutShareCard,WorkoutShareService}.swift; DUNE/Presentation/Activity/PersonalRecords/Components/{PRShareCard,PRShareService}.swift; DUNE/Presentation/Life/BadgeCollectionShare.swift; cardio atlas/edition cards and previews |
| Localization | Shared string catalog (manual entries and supported translations as needed) |
| Testing | DUNETests/{HeroShareTests,TodayHeroShareSnapshotTests,ActivityWellnessShareSnapshotTests,WorkoutShareServiceTests,PRShareServiceTests,BadgeCollectionShareTests,CardioAtlasShareRenderingTests,CardioEditionTests}.swift; DUNEUITests/Visual/{HeroShareUITests,UnifiedBadgeCollectionUITests,CardioEditionUITests}.swift |
| Maps | Approved layout map and new actual screenshot gallery/manifest for changed share screens; release candidate note |

## Implementation steps
1. Add bounded privacy-aware hero evidence and source tests; use production data and no raw records. Verify false/zero/missing/partial and independent privacy controls.
2. Update eleven hero posters and edit controls, using fixed 360pt canvas for 1080px exports. Apply source-appropriate visuals, adaptive information panels and independent QR. Verify both ratios and actual preview.
3. Update specialized posters, cardio and shared composer to match the same visual language and QR policy; retain route privacy and correct image export dimensions.
4. Add/select independent actual UI checks covering all 15 source entries, controls, screenshots and output readback; include representative portrait iPhone, iPad and Duo folded/unfolded as affected layout. Reuse native test runner and scoped selectors; no unrelated full regression. Register genuine new captures with source/selector/device provenance.
5. Review security, performance, architecture, data and simplicity plus UI/UX quality. Fix findings, compound evidence, ship using ordinary merge only after actual 15-type UI gate.

## Edge cases and testing
- Invalid numbers, no estimate, zero, gaps, partial/old records: preserve semantics and avoid fabricated chart values. Timeline unknown event times never infer; date off and time off independently hide temporal detail. Truncate long lists with visible count. Names/source only on explicit opt-in. No raw health record or private route export.
- Unit targeted classes above validate snapshots, 1080×1350/1920 rendering, optional QR, privacy and route. UI focused HeroShareUITests (all 11 + 2 + atlas), UnifiedBadgeCollectionUITests badge detail/collection, CardioEditionUITests affected edition controls. Existing tests use seeded production entries; no personal record mutation. Build and tests sequential via repo runners, 2 jobs/index-store off, owned simulator only. Allow enough deadline for 15 screens; use test receipts and capture provenance. Check localized catalog pre/post build.
- Risks: long translated labels and story safe areas, stale image after settings, high memory during rendering, missing workout/health evidence, permission/test-host blockers. Apply bounded layout/prior render safeguards, record actual failures and only retry after causal fix. No merge if requested real UI coverage is absent.
