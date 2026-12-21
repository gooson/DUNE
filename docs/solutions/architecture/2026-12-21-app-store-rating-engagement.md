---
tags: [storekit, app-review, swiftui, navigation, userdefaults, duo, ui-testing]
date: 2026-12-21
category: architecture
status: implemented
---

# App Store rating engagement across root tabs

## Problem

Workout-only requests could never reach users who use DUNE for condition, habit logging or sleep. Each new trigger needs the same existing marketing-version budget, a distinct-day threshold, a real stable root presentation, and safe cancellation. Adding a separate requester for each tab would lose the legacy workout version claim and permit overlapping requests.

## Solution

- Generalize the existing MainActor policy to one workout event source and three distinct local-day sources. Preserve the existing completed-session and version keys. Count successful manual Life Quick Journal records, current condition detail visits, and populated Last Night's Sleep detail visits. Date sets are per source; the shared marketing-version claim occurs immediately before calling StoreKit.
- Track the root tab and its navigation path at the owner. A direct return/actual sheet dismissal may arm the existing 2-second idle delay. Window plus presenter identity isolates late cancellation callbacks from different tab hosts. Root visibility, scene state, window and controller identity, and touch observation guard presentation.
- Settings About uses the fixed App Store product ID and action=write-review through OpenURLAction. Keep the manual route available after an automatic request and include the localized row in settings search.
- Use DEBUG-only fixtures to seed preceding days, then execute the normal app entry and the actual Apple system prompt. The native star controls and localized dismissal are verified before dismissal; no rating is submitted. Settings checks the URL at the actual OpenURL environment boundary.

## Verification and prevention

The earlier multi-display capture loop tried to screenshot an inactive panel on Duo; only XCUIScreen.main.screenshot() is used for the active viewport. Confirm active display IDs with devicectl before and after testing. A subsequent Wellness-only XCTest timeout was caused by repeated 60-second app animation-idle waits; the existing test-only disable-animations option removed that obstacle and the exact selector passed. The app's production animation configuration is unchanged.

The unit policy, settings search/localization, and actual native dialog tests are scoped to the four requested simulator profiles. See the [actual captures](../../design/phone-design-map/actual/rating-expansion-2026-12-21/index.html) and [evidence](../../design/phone-design-map/actual/rating-expansion-2026-12-21/evidence.json) for individual selectors, passed run source revisions, device states and capture hashes. Developer mode displays the actual system review UI; production display decisions remain with StoreKit.

## Lessons

The shared request has two distinct lifetimes: using a feature counts a day, and returning to the active root may schedule a request. Discarding a pending request does not erase a qualifying day or claim the version. On the next distinct qualifying day a cancelled request may retry. Use a presenter-specific cancellation identity even when several flows share a UIWindow. Full day sets preserve exact calendar-day dedup after time-zone changes; the small local day metadata is retained across versions. No new global coding rule is needed.
