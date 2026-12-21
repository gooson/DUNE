---
tags: [whats-new, release, localization, heic, app-store, badge-collection]
category: general
date: 2026-12-22
severity: important
related_files:
  - DUNE/Data/Resources/whats-new/catalog.json
  - DUNE/Data/Resources/whats-new/1.3.0.json
  - DUNE/Resources/WhatsNewMedia/Release130
  - DUNETests/WhatsNewManagerTests.swift
  - docs/releases/whats-new-media-1.3.0.md
---

# Version rollovers with latest integrated announcement media

## Problem

The public application's previous announcement catalog is cumulative, while the latest screen only presents modified or new features. During 1.3.0 preparation, a late main merge redesigned badge search and filter controls and changed the collection's scope styling. An earlier approved voice chooser had no final native screenshot. The store had an existing ASO metadata snapshot, and Game Center production score publication was disabled pending real-account testing.

## Solution

- Introduce a new version file from the preceding release. Clear previous current-feature flags while preserving stable IDs, paths and historical resource references. Prepend the new announcements and update the manifest order and shared marketing version. Leave historical version JSON and maintenance aliases intact.
- Check the actual integrated revision and update the representative image, caption and path together after visible changes. Capture the final voice chooser via its production settings entry, document the device and exact selector, and include the new feature after the selector passes. Use full-resolution HEIC photos from synthetic records, with source and output hashes.
- Retain the existing App Store Connect metadata snapshot, and maintain a separate local six-locale release copy draft. A feature with unsatisfied public-production conditions keeps candidate copy until that condition is met.
- Validate both declared source dimensions and actual HEIC decode. Scoped unit assertions cover current count, previous announcements and image resources; independent UI selectors exercise each feature's real row, media and dismissal, plus the inbox and history.

## Prevention

- Compare remote main before publishing a release PR. If a later merge changes the advertised visual, integrate it and update the actual media rather than treating prior screenshot provenance as evidence for the new layout.
- When automated Xcode string extraction introduces `%@` format aliases for Swift integer interpolation, preserve prior keys and register exact extracted keys with positional placeholders and complete localized values. Run the manual-state and catalog-format check before and after builds.
- Keep the release candidate and public store text aligned. Record device and feature limitations in the release evidence rather than promising unavailable behavior.

## Verification

See the version-specific release evidence for the exact native capture and quality gate results. [DUNE 1.3.0 release notes](../../releases/whats-new-media-1.3.0.md).
