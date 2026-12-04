---
tags: [healthkit, wellness, sleep, source, limited-access, late-wake]
category: healthkit
date: 2026-12-05
severity: important
related_files:
  - DUNE/Data/HealthKit/SleepQueryService.swift
  - DUNE/Data/HealthKit/VitalSourceQueryService.swift
  - DUNETests/VitalSourceQueryServiceTests.swift
related_solutions:
  - 2026-03-10-sleep-partial-watch-coverage-data-loss.md
---

# Wellness sleep source intervals

A HealthKit sleep sample may cross the noon wake-day boundary or the start of a limited read window. The last sample of a late wake can start on the afternoon side of noon. Assigning the whole night from that sample's start time can leave only its final segment in the historical fallback. A secondary source can also fill part of a night's Watch coverage gap and overlap Watch during another part.

The Wellness source reader checks the preceding wake day, retains its contiguous continuation, and excludes those intervals from the following day. For limited access, it queries overlapping samples and clips the evidence and durations to the authorized visible window. The existing sleep deduplication supplies adopted intervals. Within each sample, the source details list the used intervals and only the unused portions covered by another source. Each displayed start, end, and duration describes the same portion. HealthKit measurement times and local receipt times have separate fields.

Regression cases use in-memory HealthKit samples to check an old night continuing after noon, duplicate tails at the window boundary, an interval crossing limited access, a fully adopted sample, a partially adopted sample, and a total exceeding 24 hours. Use the same fixtures when changing source attribution or sleep wake-day ownership.
