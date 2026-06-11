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

The initializer takes your data, an aspect-ratio source, and a cell builder —
everything else is a modifier, in the spirit of SwiftUI's `Grid`:

```swift
import Tatami

Masonry(scenes, aspectRatio: { $0.aspectRatio ?? 16.0 / 9.0 }) { scene in
    SceneCell(scene: scene)                        // you own the cell
}
.masonryColumns(.adaptive(minWidth: 150))          // or .fixed(3); adaptive handles iPad/resize
.masonrySpacing(4)
.masonryClampRatio((9.0 / 16.0)...(16.0 / 9.0))    // optional: keep extreme ratios usable
.masonryPrefetch { upcoming in                     // warm caches ahead of the render window
    ImageCache.prefetch(upcoming.map { ($0.element.thumbnailURL, $0.size) })
}
```

Inside a cell, read the exact laid-out size from the environment — the ideal
media decode target on any device:

```swift
struct SceneCell: View {
    let scene: Scene

    @Environment(\.masonryCellSize) private var cellSize

    var body: some View {
        RemoteImage(url: scene.thumbnailURL, targetSize: cellSize)
    }
}
```

`Masonry` is the scroll view. Apply horizontal insets with
`.contentMargins(.horizontal, value, for: .scrollContent)` so the layout measures
the post-margin width.

### Modifiers

| Modifier | Default | Meaning |
|---|---|---|
| `.masonryColumns(_:)` | `.fixed(2)` | `.fixed(n)` or `.adaptive(minWidth:)` — adaptive derives the count from the container width (min 1 either way) |
| `.masonrySpacing(_:)` | `8` | Gap between columns and stacked cells |
| `.masonryClampRatio(_:)` | `nil` | Optional band cell ratios are clamped into; render your media fill-cropped to absorb the difference (cells are clipped to their frames). Ranges with a non-positive lower bound are ignored. |
| `.masonryRenderMargin(_:)` | `1` | Off-screen render margin, in viewport heights |

These are environment-backed, so they can be applied to the `Masonry` itself or
any ancestor. The exception is `masonryPrefetch(distance:_:)`, which is typed to
your element and must be called directly on `Masonry`.

### Prefetching

`masonryPrefetch(distance:_:)` reports elements — each with its laid-out cell
size — shortly before they enter the render window (`distance` is in viewport
heights beyond it), each element at most once per view identity. Wire it to your
image pipeline's prefetcher using the provided sizes so cache keys match what
display-time decoding will look up.

## How it works

`MasonryLayout.calculate` walks the items once (O(n)), appending each to the
currently shortest column, and returns exact frames plus the total content
height. The view tracks the scroll offset quantized into coarse bands, so its
body only re-evaluates a few times per screenful, rendering
`layout.entries(intersecting: renderWindow)` as absolutely-positioned cells.
