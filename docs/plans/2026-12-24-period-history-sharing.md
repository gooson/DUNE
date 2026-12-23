---
topic: Period history image sharing
date: 2026-12-24
status: completed
confidence: medium
related_solutions: [2026-12-18-unified-share-cards, 2026-12-21-share-poster-visual-redesign, 2026-12-15-hero-share-images]
related_brainstorms: [2026-12-15-social-share-cards]
---

# Period history image sharing

## Context and requirements

The approved [Astra proposal](../design/layout-map/period-share.html) adds a card-local share action to period history. A (Complete history) is the default, B (Chart focus) is selectable. Each image keeps the displayed metric, selected viewport, chart and meaningful unit. A includes available summary and previous-period comparison. B reserves more space for the same primary graphic. Period dates are essential to interpretation. Existing feed/story, theme/appearance, QR and applicable source controls remain available. No personal screenshot or health values from the user are stored in shipped artifacts.

## Approach and affected files

| Area | Affected code | Contract |
|---|---|---|
| Shared poster/preview | `Presentation/Shared/HeroShare` | Immutable history payload, renderer, layout selection, common button and share request guards |
| Shared health metric history | `MetricDetailView`, `MetricDetailViewModel` | Actual chart variant, visible data window, summary and trend mode, all health/exercise categories |
| Score history | Condition, cumulative stress, training readiness, wellness score detail | Same visible window, score summary and trend where available |
| Workout history detail | WeeklyStats, TrainingVolume, ExerciseType, PersonalRecords | Capture selected period/metric/chart, source-calculated facts |
| Individual workout detail (follow-up) | ExerciseSessionDetailView, HealthKitWorkoutDetailView, WorkoutPeriodHistoryCard | Restore the period history directly inside the selected workout, using equivalent activity or exact exercise identity and the same A/B share action |
| Other period-based record details | BodyHistoryMetricDetailView, Life intake detail, habit completion, nutrition detail | Use the corresponding selected dates and displayed series; only visible data and relevant summaries |
| Documentation/tests | String catalog, targeted tests, design map and solution | Locale, fixed image size, selected render, capture from production paths |

A reusable value model and shared poster/preview are preferred to screenshots or reusing live scrolling views. Static screenshots would expose unrelated chrome and cannot adapt to feed/story. Rendering from a frozen projection ensures chart and shown period stay together during selection or refresh.

## Steps

1. Build the shared history payload, A/B poster and common share preview entry. Maintain chart types, valid zeroes, gaps, units and source option. Reuse established rendering/style and request equality.
2. Connect the shared metric detail path and score histories, including scrolling, day/week/month/6M/year and trend/period-average modes. Apply footer inside history card.
3. Connect separate period history surfaces using their existing selected series, dates and summaries. Avoid deriving summary from buffered or unselected records.
4. Add regression tests for snapshot range, data semantics, A/B/format selection and enabled controls. Format localized strings, run targeted native tests and capture affected representative screens in the owned simulator profiles. Document any unavailable coverage and release announcement eligibility.

## Edge cases and risks

- No accepted records or in-flight/outdated series: avoid a misleading export. A real zero is retained. Dates are fixed with the accepted snapshot.
- Chart bounds are half-open, gap-filled display points are not fabricated observations for statistics. A range chart keeps low/high and average, a line chart keeps points/trend, and bar charts keep quantities.
- Previous-period comparison is omitted when the source has insufficient previous observations; the share snapshot uses the existing visible summary.
- Long labels, QR off/on, light/dark and both fixed image sizes are verified. Source labels are shown only when known.
- User-supplied screenshot is local-only; capture and fixtures use synthetic data.

## Testing strategy

- Targeted `PeriodShareTests`, `MetricDetailViewModelTests` and affected snapshot tests, including render bounds and representative chart shapes; existing unrelated suite is not mandatory.
- `PeriodHistoryShareUITests` production metric/detail entry, date/period selection, default A, toggle B, format, theme, appearance, available source/QR, preview enlargement and system sheet cancellation; separate selectors for distinct surfaces. Use `DUNE_REQUIRE_OWNED_SIMULATOR=1` on standard runners. iPhone and regular/compact iPad/Duo where supported, one execution at a time. Use native test attachments for design map.
- `scripts/plan-ui-tests.py --base origin/main` is classification evidence. Verify actual scope/selector results instead of full fallback. `swift scripts/format-xcstrings.swift --check --check-manual` before and after build.
- Review all data and chart transformations. Capture new affected UI and record unresolved evidence before Ship.

## Verification outcome

Final targeted iOS unit tests: 84 passed in six suites. Native UI: 20 distinct iPhone paths, two iPad paths, and one representative path on each Duo pose passed. See [actual captures and test provenance](../design/phone-design-map/actual/period-history-share-2026-12-24/index.html) and the [solution record](../solutions/architecture/2026-12-24-period-history-sharing.md).

## Activity individual workout follow-up

The initial Activity entry was missed in the shared-history work. W27/W28 now include the common history card with all five period choices and the approved A/B sharing. The follow-up unit tests cover calendar windows, exercise identity, current-date clamping, HealthKit link/archive deduplication, and deletion tombstones. The three iPhone Activity entry routes passed their native UI selectors. The follow-up capture provenance and device limitations are recorded in [verification](../design/phone-design-map/actual/workout-period-history-restored-2026-12-24/verification.json).
