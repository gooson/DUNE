---
tags: [swiftui, badges, search, filter, localization, dynamic-type, accessibility]
category: general
date: 2026-12-22
severity: important
related_files:
  - DUNE/Presentation/Life/BadgeUniverseViews.swift
  - DUNE/Presentation/Life/SeasonalMissionHubView.swift
---

# Badge collection search and filter sheet

## Problem

Three independent inline picker controls competed for a compact iPhone's available width. Korean labels wrapped, search was below the recent award rows, and a lower category selection could leave the new result header above the viewport.

## Solution

Use a prominent search field and one filter button before the recent and category rows. Preserve area, achievement status and year semantics in a value-type draft, applied only by the sheet's result button. A wrapping chip layout, a single column at accessibility typography sizes, native scrolling, and a fixed apply action give every choice an adequate touch target. Count matching series separately from visible pagination. Existing workout and seasonal tabs preserve access to the respective collections, and the All scope hides unrelated legacy rows during universe search. Reset and cancel retain the search text. Accent foreground colors follow the shared theme contrast helper.

## Prevention

- Test the locale and compact width that exposed the original problem, with draft selection, apply, cancel, removal, reset and search clear.
- Two-line labels on an adaptive grid need an accessibility-size alternative. Keep scope and filter controls on stable accessibility anchors.
- A category tap that replaces the collection content must restore the scroll position to the collection header.

## Verification and announcement

The scoped production entry test uses a synthetic fixture on the Korean dark Red Breath iPhone simulator. Design changes refine an existing feature and need no new-feature announcement. The approved Astra concept is linked from the badge layout map; actual captures are maintained separately.

The initial focused UI test and the final review-fix rerun both passed (one scenario each). [Final native captures](../../design/phone-design-map/actual/badge-filter-redesign-2026-12-22/index.html) retain the original XCTest hashes. Only the requested iPhone scenario was executed; no physical or tablet test was requested.
