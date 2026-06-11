# Changelog

All notable changes to this project will be documented in this file.

## 0.1.0 "First Mat" - 2026-06-11

### Added

- `Masonry`, a virtualized column-masonry SwiftUI view: deterministic frames precomputed from per-item aspect ratios by the pure `MasonryLayout` calculator (greedy shortest-column placement), with only the cells intersecting the viewport plus a render margin alive at any time.
- Environment-backed layout modifiers: `.masonryColumns(.fixed(_:)/.adaptive(minWidth:))`, `.masonrySpacing(_:)`, `.masonryClampRatio(_:)`, and `.masonryRenderMargin(_:)`.
- `\.masonryCellSize`: each cell's exact laid-out size, injected into the cell's environment — ideal as a media decode (downsampling) target.
- `masonryPrefetch(distance:_:)`: reports elements (with cell sizes) shortly before they scroll into the render window, for cache warming.
- `TatamiDemo` target with `MasonryDemoView`, an offline, dependency-free demo of mixed-ratio layouts.
