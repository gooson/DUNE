---
topic: tab-theme-preferences
date: 2026-12-16
status: implemented
confidence: medium
related_solutions:
  - docs/solutions/architecture/2026-02-27-tabbar-tint-ios26-sidebaradaptable.md
  - docs/solutions/architecture/2026-03-08-tab-scoped-notification-push-preserves-navigation-bar.md
related_brainstorms:
  - docs/brainstorms/2026-02-28-settings-hub.md
---

# Tab layout and theme previews

## Context

The approved Bevel settings prototype adds device-local tab editing and extends the existing theme preview. The Today, Activity, Wellness, and Life names and native adaptable navigation remain the entry points. Subscription is deferred until pricing and benefits are decided.

## Requirements and approach

1. Model a local display order with Today pinned and optional Activity, Wellness, Life. Normalize persisted identifiers and preserve existing defaults. Make moves, hide/show and reset draft edits until Save. Return to Today when Save hides the current tab and offer Undo. Settings lists a way to open each hidden destination without saving a new layout. Tab hiding only changes shortcuts. Preserve notification, widget and in-app routes.
2. Keep the native adaptable tab bar or sidebar. Extract existing tab roots for stable reuse and verify that routed hidden content is reachable, including when only Today is visible. Keep Settings reachable from each root and maintain the existing split layout. A custom global tab bar or global navigation stack would change the app's gestures, toolbars and platform behavior.
3. Keep the existing gallery, themes and preference key. Preview each tab and a detail locally with sample records, actual theme assets and tokens, and a local light/dark selection. Apply the candidate only after confirmation and return to Today. Preserve the device's system appearance and existing widget / paired Watch propagation.
4. Update the layout map, localization catalogs and actual screen map. Flag the tab editor and expanded theme preview as release-announcement candidates.

## Affected files

| Area | Files and responsibilities |
|---|---|
| Navigation | `DUNE/App/ContentView.swift`, `AppSection.swift`, tab layout model and settings actions |
| Settings | `SettingsView.swift`, search metadata, tab editor, theme preview and existing tab root entry points |
| Localization | Shared `Localizable.xcstrings` in English, Korean and Japanese |
| Verification | Targeted model tests, seeded settings UI tests, existing theme and navigation regression selectors, layout and actual screen maps |

## Edge cases

| Case | Handling |
|---|---|
| Old install or malformed stored layout | Normalize identifiers; keep Today and supported unique sections, default on malformed source |
| All optional shortcuts hidden | Today stays visible, and Settings can still open each section |
| Hidden route launched via widget or notification | Retain the original root view and NavigationPath destination |
| Reset then cancel | Discard the draft; no change to saved preferences |
| Preview a new theme then back | Saved theme and system appearance remain intact |
| Compact to wide transition | Settings draft remains usable in the existing split layout |

## Testing strategy

Run the change-based UI plan, the tab layout unit suite, and exact UI selectors for draft/Save/Undo/reset, hidden navigation, and theme preview/apply. Capture the changed states from the seeded runs on worktree-owned iPhone and iPad/Duo layouts where supported. Use one verification process at a time, 2 build jobs, a 900s build and 1200s test budget, and reuse passed build/test evidence. Physical Watch theme sync is out of scope because its existing path is unchanged.

## Risks

SwiftUI may prevent programmatic selection of a hidden native tab. Prove the chosen route with seeded XCTest and preserve a visible navigation route independent of stored visibility. Settings dismissal must happen before cross-tab changes to keep toolbar and path ownership. Settings search, native toolbar buttons and active-tab restoration need exact regression assertions.
