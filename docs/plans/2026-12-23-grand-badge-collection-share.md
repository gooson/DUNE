---
topic: Grand badge collection sharing
date: 2026-12-23
status: implemented
confidence: high
related_solutions: [2026-12-21-unified-badge-collection-and-sharing, 2026-12-21-share-poster-visual-redesign]
---

# Grand badge collection sharing

## Context

The approved [Astra proposal](../design/layout-map/badge-grand-collection-share-proposal.html) combines earned badges into a decorated poster. The existing `BadgeCollectionShare` already freezes the union of earned workout, universe and seasonal awards, but its original grid renders only 6/9 medals.

## Requirements and approach

- Add Celestial Crown and Hall of Honor to collection sharing using the existing earned artwork renderer. The original card remains available, and individual shares keep their existing behavior.
- Preserve the Feed (1080×1350) and Story (1080×1920) formats, theme and appearance controls. Date and App Store QR both start on. Decorated posters display the total count and actual artwork, without raw personal record values.
- Keep every award in stable snapshot order. Fit up to 96 badges per image. For larger sets, divide into numbered complete pages with a preview selector and export all pages in the system share operation. Avoid arbitrary truncation or overlapping badges.
- Use native SwiftUI rendering rather than a web view or static example images. Keep explicit image dimensions, existing share transfer and current request identity. No persisted reward state changes.

## Affected files

| File | Change |
|---|---|
| `DUNE/Presentation/Life/BadgeCollectionShare.swift` | Collection style, native decorative poster geometry and artwork, complete poster rendering |
| `DUNE/Presentation/Exercise/Components/ShareImageSheet.swift` | Style selection, page preview and all-page sharing |
| `Shared/Resources/Localizable.xcstrings` or actual localization catalog | Localized style and page controls |
| `DUNETests/BadgeCollectionShareTests.swift` | Count, page coverage, appearance, dimensions and options |
| `DUNEUITests/Visual/UnifiedBadgeCollectionUITests.swift` | Production navigation, controls, preview, share sheet, captures |
| `docs/design/layout-map`, `docs/design/phone-design-map/actual` | Approved prototype and new native evidence |

## Implementation steps

1. Add deterministic layout and renderer for both designs using the sanitized shared snapshot. Verify layout and exact dimensions for small, dense and large inventories.
2. Wire style and page controls into the shared sheet while retaining the single-badge/other share path. Render results for the current options only; use the actual system share entry point.
3. Localize and format catalogs, run targeted unit and UI selectors. Capture both poster styles in affected iPhone, iPad and Duo layouts, including date/QR controls and the share sheet.

## Edge cases and risks

- Empty collections have no share action. Single earned badges retain the individual poster. Missing earned dates remain unknown, with collection snapshot date available.
- Dense awards shrink artwork only within a bounded page. The page sequence covers every snapshot item exactly once; all exported images retain the overall total and page information. Large arrays must not silently drop awards.
- SwiftUI render and share execution use explicit sizes and current selection identity. Date and QR need reserved footer space in both formats. Localization, Dynamic Type and compact sheets require actual reachable controls.

## Testing strategy

- Unit: `BadgeCollectionShareTests` including count, page slicing, distinct style rendering, dimensions, date/QR, light/dark and zero/single cases. Verify shared callers with relevant existing tests.
- UI: targeted `UnifiedBadgeCollectionUITests` collection poster flow through the actual entry, styles, formats, date/QR, preview and system share, using synthetic records. Run sequentially on dedicated iPhone, iPad and Duo affected states. Reuse UI captures in actual design map. No foreground interaction.
- Review: independent security, data integrity, architecture, performance, simplicity and UI quality; scoped build, exact tests and native UI evidence gate merge.
