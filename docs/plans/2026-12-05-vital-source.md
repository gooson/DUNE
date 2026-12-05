---
topic: Wellness measurement sources and personal ranges
date: 2026-12-05
status: approved
confidence: high
related_solutions: [2026-03-10-sleep-partial-watch-coverage-data-loss]
---
# Wellness measurement sources and personal ranges

Keep the existing Wellness metrics and sleep history reachable. Add thin Wellness rows for HRV, resting heart rate and sleep that open a personal-range page and a further measurement-source page in the same stack. Always expose the route when no records have arrived. Use existing theme surfaces, native Back, localized labels and units.

| Layer | Files and work |
| --- | --- |
| Domain | VitalSourceHistory.swift computes daily series, seven-day gaps, 28-day middle 80% range and separate freshness and evidence states. Require seven measured days following existing DUNE baseline conventions. |
| Data | VitalSourceQueryService.swift and SleepQueryService.swift retain raw HealthKit sources, measurement times and overlapping records. Use the existing sleep selection and wake-day rules. Never use query time as receipt time. |
| Presentation | WellnessView.swift and WellnessVitalSourceViews.swift display the three entry rows, latest reading, seven-day history, personal range and source disclosure. Keep ordinary metric history available. |
| Localization and maps | Shared Localizable.xcstrings, layout-map index and screen-specific map, actual capture index and evidence. Existing theme contract remains applicable. |
| Tests | Focused synthetic domain tests and Wellness navigation, source details and state-specific screenshot assertions. |

## Verification and risks

Verify duplicate days, gap retention, calendar boundaries, sparse baseline, old readings, missing readings, overlapping sources and missing receipt metadata. Synthetic fixtures only. Run the owned-device build, unit and UI gates serially. Check compact and regular layouts, including the Duo states where available. Preserve the primary checkout. Require passing affected tests and actual capture evidence before shipping.
