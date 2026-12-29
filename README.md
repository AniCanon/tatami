<p align="center">
  <img src="assets/tatami-logo.png" alt="Tatami" width="180">
</p>

[![CI](https://github.com/AniCanon/tatami/actions/workflows/ci.yml/badge.svg)](https://github.com/AniCanon/tatami/actions/workflows/ci.yml)

# Tatami

A lightweight, virtualized column-masonry layout for SwiftUI. Tatami mats tile
a room with mixed-orientation rectangles — Tatami tiles your scroll view with
mixed-aspect media.

<p align="center">
  <img src="assets/demo.gif" alt="Tatami scrolling a mixed-aspect gallery" width="300">
</p>

Tatami powers the gallery in the [AniCanon](https://anicanon.studio)
companion app — the demo above is a capture of it. AniCanon projects generate
scenes in many shapes (portrait character moments, square stills, ultrawide
establishing shots), and a uniform grid cropped them all into sameness. Tatami
was built to show that media at its native aspect ratio without giving up
scroll performance, and extracted into this package once nothing app-specific
was left in it.

## Why

- **True masonry.** Pinterest-style columns; every item renders at its native
  aspect ratio at full column width, placed into the currently shortest column.
- **Virtualized.** Frames are precomputed by a pure layout calculator; only the
  cells intersecting the viewport (plus a prefetch margin) exist at any moment.
  Hundreds of media cells scroll smoothly.
- **Deterministic.** Cell heights derive from aspect ratios, not measurement, so
  there is no layout shifting and the scroll indicator never jumps.

## Usage

The initializer takes your data, an aspect-ratio source, and a cell builder —
everything else is a modifier:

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
any ancestor. Call `masonryPrefetch(distance:_:)` and `masonryPosition(_:)` directly
on `Masonry`.

### Sections and position

Give sections stable, unique IDs and keep item IDs unique across the grid.
Empty sections disappear. Headers use a shared 44-point estimate until measured.

```swift
@State private var position = MasonryPosition<Scene.ID>()

var body: some View {
    Masonry(sections: albums.map { MasonrySection(id: $0.name, items: $0.scenes) },
            aspectRatio: { $0.aspectRatio ?? 1 }) { scene in
        SceneCell(scene: scene)
    } header: { section in
        Text(section.id).font(.headline)
    }
    .masonryPosition(position)
    .masonrySectionSpacing(16) // default 8
}
```

Read `offset`, `visibleHeight`, `contentHeight` and `sectionOffsets` in a separate
handle view. Use `scroll(to:)` or `scroll(toSection:)` with optional `animated: true`.
For a custom label, `topSection(labelHeight:)` returns the section ID and a push
distance to subtract from its y position. `item(at:)` takes a content point
(add `offset` to a viewport point’s y coordinate).

### Prefetching

`masonryPrefetch(distance:_:)` reports elements — each with its laid-out cell
size — shortly before they enter the render window (`distance` is in viewport
heights beyond it), each element at most once per view identity. Wire it to your
image pipeline's prefetcher using the provided sizes so cache keys match what
display-time decoding will look up.

## Demo

Open `Examples/TatamiDemoApp/TatamiDemoApp.xcodeproj` and hit Run — a
dependency-free, offline demo: 400 mixed-ratio cells with adaptive columns,
where each cell displays its index, aspect ratio, and laid-out size (read from
`\.masonryCellSize`). That makes layout behavior easy to eyeball while
experimenting with the modifiers.

The same view also ships as the `TatamiDemo` library product, one import away
in your own app or previews:

```swift
import TatamiDemo

struct ContentView: View {
    var body: some View { MasonryDemoView() }
}
```

## How it works

`MasonryLayout.calculate` walks the items once (O(n)), appending each to the
currently shortest column, and returns exact frames plus the total content
height. The view tracks the scroll offset quantized into coarse bands, so its
body only re-evaluates a few times per screenful, rendering
`layout.entries(intersecting: renderWindow)` as absolutely-positioned cells.

Two behaviors worth knowing, both deliberate:

- Cells are clipped to their computed frames, so fill-mode media crops cleanly
  instead of bleeding over neighbors.
- If you pair cells with `matchedTransitionSource` for zoom navigation, register
  only the **active** cell (drive it from state) — registering every cell makes
  scroll-driven mount/unmount churn navigation transition preferences and
  re-evaluate the navigation subtree mid-scroll.

## Limitations

- Layout is left-to-right; right-to-left locales are not mirrored yet.
- Vertical scrolling only.

## License

Tatami is released under the MIT license.
