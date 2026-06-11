import SwiftUI

/// A vertically scrolling, virtualized column-masonry view.
///
/// Frames are precomputed by ``MasonryLayout`` from each item's aspect ratio, so
/// cell heights are deterministic and the scroll indicator never jumps. Only cells
/// intersecting the viewport plus a prefetch margin exist at any time, so galleries
/// with hundreds of media items stay cheap.
///
/// ```swift
/// Masonry(scenes, configuration: .init(columns: 3), aspectRatio: { $0.ratio ?? 16 / 9 }) { scene, index in
///     SceneCell(scene: scene)
/// }
/// ```
public struct Masonry<Data: RandomAccessCollection, Cell: View>: View
where Data.Element: Identifiable, Data.Element.ID: Sendable {
    private let data: Data
    private let configuration: MasonryConfiguration
    private let aspectRatio: (Data.Element) -> Double
    private let cell: (Data.Element, Int) -> Cell

    @State private var layout: MasonryLayout<Data.Element.ID> = .empty
    @State private var containerWidth: CGFloat = 0
    @State private var band: ScrollBand = .initial

    public init(
        _ data: Data,
        configuration: MasonryConfiguration = MasonryConfiguration(),
        aspectRatio: @escaping (Data.Element) -> Double,
        @ViewBuilder cell: @escaping (Data.Element, Int) -> Cell
    ) {
        self.data = data
        self.configuration = configuration
        self.aspectRatio = aspectRatio
        self.cell = cell
    }

    public var body: some View {
        ScrollView {
            ZStack(alignment: .topLeading) {
                ForEach(self.visibleEntries) { entry in
                    self.cell(self.element(at: entry.index), entry.index)
                        .frame(width: entry.frame.width, height: entry.frame.height)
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
        }
        .onChange(of: self.layoutInputs, initial: true) {
            self.recalculate()
        }
    }

    private var visibleEntries: [MasonryLayout<Data.Element.ID>.Entry] {
        // `layout` can be one frame staler than `data` (state updates after body
        // evaluation), so drop entries whose index no longer exists.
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
        LayoutInputs(
            items: self.data.map { ItemKey(id: $0.id, ratio: self.aspectRatio($0)) },
            width: self.containerWidth,
            configuration: self.configuration
        )
    }

    private func recalculate() {
        let inputs = self.layoutInputs
        self.layout = MasonryLayout.calculate(
            items: inputs.items.map { (id: $0.id, ratio: $0.ratio) },
            containerWidth: inputs.width,
            configuration: inputs.configuration
        )
    }

    private func element(at index: Int) -> Data.Element {
        self.data[self.data.index(self.data.startIndex, offsetBy: index)]
    }
}

private struct ItemKey<ID: Hashable>: Equatable {
    let id: ID
    let ratio: Double
}

private struct LayoutInputs<ID: Hashable>: Equatable {
    let items: [ItemKey<ID>]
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
//         configuration: MasonryConfiguration(columns: 3, spacing: 4, clampRatio: (9.0 / 16.0)...(16.0 / 9.0)),
//         aspectRatio: \.ratio
//     ) { item, _ in
//         RoundedRectangle(cornerRadius: 8)
//             .fill(Color(hue: item.hue, saturation: 0.5, brightness: 0.9))
//             .overlay(Text("\(item.id)").font(.caption))
//     }
// }
