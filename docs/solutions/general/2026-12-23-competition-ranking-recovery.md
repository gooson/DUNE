---
title: Keep in-app competition rankings available when publication or a scope fails
category: general
date: 2026-12-23
---

# Competition ranking recovery

All six configured Game Center leaderboard versions were LIVE when checked, while the reporting participant had enabled both events and the device had no saved submission receipt. The user's in-app world ranking reported unavailable. The Apple Games application additionally excluded DUNE's Health & Fitness/Lifestyle listing. The actual GameKit error code from the installed development build was unavailable because collecting the device service logs required administrator access.

The GameKit adapter now queries a player's own score before the first submission, maps the explicit `scoreNotSet` condition to a missing personal score, and verifies the active recurring board's start/end interval independently of the next occurrence. Unknown or other GameKit errors still block potentially destructive score replacement. The ranked-list query preserves an existing result if a request fails; an unset personal score never becomes an invented global participant count.

Rank browsing is independent of publication. World and friend requests maintain separate failures by event, scope and occurrence. The screen uses the selected scope's result/error, while publication failures remain visible in the league status. Developer builds retain only error domain/code, stage, timestamp and public scheduling metadata for future readback; scores and participant identifiers are excluded.

Core tests exercise the first submission, unset score vs other errors, prior confirmed receipt, both scope failures, and successful ranks during a publication failure. The actual account's score submission remains a separate device verification.

Verification completed: 45 isolated core tests passed, changed production sources type-checked against the actual iOS DUNE module, and two Xcode UI tests passed on the owned iPhone 17 simulator. The A26 result and failure states are preserved in the [actual design map](../../design/phone-design-map/actual/competition-ranking-recovery-2026-12-23/index.html).

## Physical-device root cause

The developer build's GameKit diagnostics showed that the active preseason instance retained an older interval: December 21 at 14:00 UTC, lasting 554,400 seconds (through December 28 at 00:00 UTC). App Store Connect describes the intended DUNE preseason as December 21 at 18:01 UTC through December 27 at 15:00 UTC. Requiring identical bounds rejected the live leaderboard before the first score could be submitted. The dedicated preseason leaderboard may therefore use a containing server instance no longer than seven days. DUNE continues to compute and submit only within the configured logical dates. Regular rounds still require matching occurrence bounds.
