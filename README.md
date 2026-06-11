# Tatami

A virtualized column-masonry layout for SwiftUI. Tatami mats tile a room with
mixed-orientation rectangles — Tatami tiles your scroll view with mixed-aspect
media.

## Why

- **True masonry.** Pinterest-style columns; every item renders at its native
  aspect ratio at full column width, placed into the currently shortest column.
- **Virtualized.** Frames are precomputed by a pure layout calculator; only the
  cells intersecting the viewport (plus a prefetch margin) exist at any moment.
  Hundreds of media cells scroll smoothly.
- **Deterministic.** Cell heights derive from aspect ratios, not measurement, so
  there is no layout shifting and the scroll indicator never jumps.
- **Zero dependencies.** Pure SwiftUI. iOS 18+, macOS 15+.

## Usage

```swift
import Tatami

Masonry(
    scenes,
    configuration: MasonryConfiguration(
        columns: 3,
        spacing: 4,
        clampRatio: (9.0 / 16.0)...(16.0 / 9.0)   // optional: keep extreme ratios usable
    ),
    aspectRatio: { $0.aspectRatio ?? 16.0 / 9.0 } // you own the fallback policy
) { scene, index in
    SceneCell(scene: scene)                        // you own the cell
}
```

`Masonry` is the scroll view. Apply horizontal insets with
`.contentMargins(.horizontal, value, for: .scrollContent)` so the layout measures
the post-margin width.

### Configuration

| Field | Default | Meaning |
|---|---|---|
| `columns` | `2` | Number of columns (min 1) |
| `spacing` | `8` | Gap between columns and stacked cells |
| `clampRatio` | `nil` | Optional band cell ratios are clamped into; render your media fill-cropped to absorb the difference. Ranges with a non-positive lower bound are ignored. |
| `prefetchFactor` | `1` | Off-screen render margin, in viewport heights |

## How it works

`MasonryLayout.calculate` walks the items once (O(n)), appending each to the
currently shortest column, and returns exact frames plus the total content
height. The view tracks the scroll offset quantized into coarse bands, so its
body only re-evaluates a few times per screenful, rendering
`layout.entries(intersecting: renderWindow)` as absolutely-positioned cells.
