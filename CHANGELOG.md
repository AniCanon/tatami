# Changelog

All notable changes to this project will be documented in this file.

## Unreleased

## 0.2.1 "Steady Step" - 2026-12-31

### Fixed

- Fixed a possible freeze when a grid changes size during a flick. Jumps and layout corrections now wait for the current scroll to finish or be interrupted, keeping only the latest destination.
- Kept the requested picture in place when items are inserted or the grid resizes between jumps.

## 0.2.0 "Adjoining Rooms" - 2026-12-31

### Added

- Sections with measured headers and footers, section spacing and a demo switch. The initialisers follow SwiftUI's `Section`: cells, then an optional `header`, then an optional `footer`.
- An observable scroll position, top-section tracking and item lookup by point.
- `masonryGap(_:startingAt:)`: one wider gap between two columns at a chosen position, with columns sized separately on each side, and a demo switch. `MasonryLayout.calculate` has a matching overload.

### Changed

- A cell that changes height under the top edge of the viewport now keeps the same share of itself above it when the layout changes, and the same cell stays the anchor across layout changes until the reader scrolls.
- Indexed visible cells by section and column, reused placement on append and anchored visible content across edits.

### Fixed

- Cells no longer draw over a header after the width, columns and gap change together: the layout is now resolved from its inputs in the pass that draws it, so it cannot stay behind a height measured in the same frame.

## 0.1.1 "Open House" - 2026-06-11

### Added

- `Examples/TatamiDemoApp`: a runnable iOS app project hosting `MasonryDemoView` — open it and hit Run.

### Changed

- Environment keys now use SwiftUI's `@Entry` macro. Package verification moved from `swift test` to `xcodebuild` (CI included), since the macro's plugin is not available to CLI SwiftPM builds.
- README: the AniCanon link points to anicanon.studio, and copy was tightened.

## 0.1.0 "First Mat" - 2026-06-11

### Added

- `Masonry`, a virtualized column-masonry SwiftUI view: deterministic frames precomputed from per-item aspect ratios by the pure `MasonryLayout` calculator (greedy shortest-column placement), with only the cells intersecting the viewport plus a render margin alive at any time.
- Environment-backed layout modifiers: `.masonryColumns(.fixed(_:)/.adaptive(minWidth:))`, `.masonrySpacing(_:)`, `.masonryClampRatio(_:)`, and `.masonryRenderMargin(_:)`.
- `\.masonryCellSize`: each cell's exact laid-out size, injected into the cell's environment — ideal as a media decode (downsampling) target.
- `masonryPrefetch(distance:_:)`: reports elements (with cell sizes) shortly before they scroll into the render window, for cache warming.
- `TatamiDemo` target with `MasonryDemoView`, an offline, dependency-free demo of mixed-ratio layouts.
