import SwiftUI

/// Per-cell layout facts handed to the cell builder.
public struct MasonryCellContext: Equatable, Sendable {
    /// Index of the item in the source collection.
    public let index: Int
    /// The exact size the cell is laid out at. Useful for sizing media decodes
    /// (e.g. image downsampling targets) to what will actually be displayed.
    public let size: CGSize
}

/// A vertically scrolling, virtualized column-masonry view.
///
/// Frames are precomputed by ``MasonryLayout`` from each item's aspect ratio, so
/// cell heights are deterministic and the scroll indicator never jumps. Only cells
/// intersecting the viewport plus a prefetch margin exist at any time, so galleries
/// with hundreds of media items stay cheap.
///
/// ```swift
/// Masonry(
///     scenes,
///     configuration: .init(columns: .adaptive(minWidth: 130)),
///     aspectRatio: { $0.ratio ?? 16 / 9 }
/// ) { scene, context in
///     SceneCell(scene: scene, targetSize: context.size)
/// }
/// .masonryPrefetch { upcoming in
///     ImageCache.prefetch(upcoming.map { ($0.element.thumbnailURL, $0.context.size) })
/// }
/// ```
public struct Masonry<Data: RandomAccessCollection, Cell: View>: View
where Data.Element: Identifiable, Data.Element.ID: Sendable {
    private let data: Data
    private let configuration: MasonryConfiguration
    private let cell: (Data.Element, MasonryCellContext) -> Cell
    /// Mapped once at init time so scroll-driven body evaluations do not re-invoke
    /// the aspect-ratio closure or allocate a new array on every band crossing.
    private let itemKeys: [MasonryLayout<Data.Element.ID>.Item]

    private var prefetchDistance: CGFloat = 1
    private var prefetchHandler: (([(element: Data.Element, context: MasonryCellContext)]) -> Void)?

    @State private var layout: MasonryLayout<Data.Element.ID> = .empty
    @State private var containerWidth: CGFloat = 0
    @State private var band: ScrollBand = .initial
    @State private var prefetchedIds: Set<Data.Element.ID> = []

    public init(
        _ data: Data,
        configuration: MasonryConfiguration = MasonryConfiguration(),
        aspectRatio: @escaping (Data.Element) -> Double,
        @ViewBuilder cell: @escaping (Data.Element, MasonryCellContext) -> Cell
    ) {
        self.data = data
        self.configuration = configuration
        self.cell = cell
        self.itemKeys = data.map { MasonryLayout.Item(id: $0.id, ratio: aspectRatio($0)) }
    }

    /// Registers a handler that receives elements shortly before they scroll into
    /// the render window, so consumers can warm caches (e.g. start image
    /// prefetching). Each element arrives with its ``MasonryCellContext`` so
    /// decode targets can match the exact laid-out cell size. `distance` is
    /// measured in viewport heights beyond the render window. Each element is
    /// reported at most once per view identity, including across data updates —
    /// treat the handler as cache-warming, not as an appearance event.
    public func masonryPrefetch(
        distance: CGFloat = 1,
        _ handler: @escaping ([(element: Data.Element, context: MasonryCellContext)]) -> Void
    ) -> Self {
        var copy = self
        copy.prefetchDistance = max(0, distance)
        copy.prefetchHandler = handler
        return copy
    }

    public var body: some View {
        ScrollView {
            ZStack(alignment: .topLeading) {
                ForEach(self.visibleEntries) { entry in
                    self.cell(
                        self.element(at: entry.index),
                        MasonryCellContext(index: entry.index, size: entry.frame.size)
                    )
                    .frame(width: entry.frame.width, height: entry.frame.height)
                    // Cells must never draw outside their computed frame: fill-mode
                    // media reports oversized dimensions on ratio mismatch and would
                    // otherwise bleed over neighboring cells.
                    .clipped()
                    .offset(x: entry.frame.minX, y: entry.frame.minY)
                }
            }
            .frame(maxWidth: .infinity, minHeight: self.layout.contentHeight, alignment: .topLeading)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { width in
                self.containerWidth = width
            }
        }
        .onScrollGeometryChange(for: ScrollBand.self) { geometry in
            ScrollBand(
                offsetY: geometry.contentOffset.y + geometry.contentInsets.top,
                viewportHeight: geometry.containerSize.height,
                prefetchFactor: self.configuration.prefetchFactor
            )
        } action: { _, newBand in
            self.band = newBand
            self.dispatchPrefetch()
        }
        .onChange(of: self.layoutInputs, initial: true) {
            self.recalculate()
        }
    }

    private var visibleEntries: [MasonryLayout<Data.Element.ID>.Entry] {
        // `layout` can be one frame staler than `data` (state updates after body
        // evaluation), so drop entries whose index no longer exists. As a related
        // limitation: if data is replaced at the same count before recalculate runs,
        // a cell may render the new element's content under the old entry's identity
        // and frame for one frame; this self-heals on the next layout pass.
        self.layout
            .entries(intersecting: self.renderRect)
            .filter { $0.index < self.data.count }
    }

    private var renderRect: CGRect {
        guard self.layout.contentHeight > 0 else { return .zero }
        guard self.band.viewportHeight > 0 else {
            // Scroll geometry hasn't been delivered yet: render a conservative
            // initial window from the top so first paint isn't empty.
            return CGRect(x: 0, y: 0, width: self.containerWidth, height: max(self.containerWidth * 3, 1200))
        }
        return self.band.renderRect(width: self.containerWidth, prefetchFactor: self.configuration.prefetchFactor)
    }

    private var layoutInputs: LayoutInputs<Data.Element.ID> {
        LayoutInputs(items: self.itemKeys, width: self.containerWidth, configuration: self.configuration)
    }

    private func recalculate() {
        let inputs = self.layoutInputs
        self.layout = MasonryLayout.calculate(
            items: inputs.items,
            containerWidth: inputs.width,
            configuration: inputs.configuration
        )
        self.dispatchPrefetch()
    }

    private func dispatchPrefetch() {
        guard let handler = self.prefetchHandler, self.band.viewportHeight > 0 else { return }
        let zone = self.renderRect.insetBy(dx: 0, dy: -(self.prefetchDistance * self.band.viewportHeight))
        let fresh = self.layout
            .entries(intersecting: zone)
            .filter { $0.index < self.data.count && !self.prefetchedIds.contains($0.id) }
        guard !fresh.isEmpty else { return }
        self.prefetchedIds.formUnion(fresh.map(\.id))
        handler(fresh.map { entry in
            (
                element: self.element(at: entry.index),
                context: MasonryCellContext(index: entry.index, size: entry.frame.size)
            )
        })
    }

    private func element(at index: Int) -> Data.Element {
        self.data[self.data.index(self.data.startIndex, offsetBy: index)]
    }
}

private struct LayoutInputs<ID: Hashable & Sendable>: Equatable {
    let items: [MasonryLayout<ID>.Item]
    let width: CGFloat
    let configuration: MasonryConfiguration
}

// Note: #Preview macro requires Xcode's PreviewsMacros plugin and cannot be
// compiled via `swift build`. Enable this block when working inside Xcode.
//
// #Preview {
//     struct Item: Identifiable {
//         let id: Int
//         let ratio: Double
//         let hue: Double
//     }
//     let ratios: [Double] = [1, 16 / 9, 9 / 16, 4 / 3, 3 / 4, 21 / 9, 1, 9 / 16]
//     let items = (0..<200).map { index in
//         Item(id: index, ratio: ratios[index % ratios.count], hue: Double(index % 20) / 20)
//     }
//     return Masonry(
//         items,
//         configuration: MasonryConfiguration(columns: .fixed(3), spacing: 4, clampRatio: (9.0 / 16.0)...(16.0 / 9.0)),
//         aspectRatio: \.ratio
//     ) { item, _ in
//         RoundedRectangle(cornerRadius: 8)
//             .fill(Color(hue: item.hue, saturation: 0.5, brightness: 0.9))
//             .overlay(Text("\(item.id)").font(.caption))
//     }
// }
