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
        columns: .adaptive(minWidth: 130),        // or .fixed(3); adaptive handles iPad/resize
        spacing: 4,
        clampRatio: (9.0 / 16.0)...(16.0 / 9.0)   // optional: keep extreme ratios usable
    ),
    aspectRatio: { $0.aspectRatio ?? 16.0 / 9.0 } // you own the fallback policy
) { scene, context in
    SceneCell(
        scene: scene,                              // you own the cell
        index: context.index,                      // original index in your collection
        targetSize: context.size                   // exact laid-out size — ideal decode target
    )
}
.masonryPrefetch { upcoming in                     // warm caches ahead of the render window
    ImageCache.prefetch(upcoming.map { ($0.element.thumbnailURL, $0.context.size) })
}
```

`Masonry` is the scroll view. Apply horizontal insets with
`.contentMargins(.horizontal, value, for: .scrollContent)` so the layout measures
the post-margin width.

### Configuration

| Field | Default | Meaning |
|---|---|---|
| `columns` | `.fixed(2)` | `.fixed(n)` or `.adaptive(minWidth:)` — adaptive derives the count from the container width (min 1 either way) |
| `spacing` | `8` | Gap between columns and stacked cells |
| `clampRatio` | `nil` | Optional band cell ratios are clamped into; render your media fill-cropped to absorb the difference (cells are clipped to their frames). Ranges with a non-positive lower bound are ignored. |
| `prefetchFactor` | `1` | Off-screen render margin, in viewport heights |

### Prefetching

`masonryPrefetch(distance:_:)` reports elements shortly before they enter the
render window (`distance` is in viewport heights beyond it), each at most once
per view identity — wire it to your image pipeline's prefetcher. The cell
builder's `context.size` is the exact laid-out cell size, which makes a correct
downsampling target on any device.

## How it works

`MasonryLayout.calculate` walks the items once (O(n)), appending each to the
currently shortest column, and returns exact frames plus the total content
height. The view tracks the scroll offset quantized into coarse bands, so its
body only re-evaluates a few times per screenful, rendering
`layout.entries(intersecting: renderWindow)` as absolutely-positioned cells.
