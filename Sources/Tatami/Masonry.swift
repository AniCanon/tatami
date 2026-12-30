import SwiftUI

/// One group of items in a sectioned ``Masonry``: a stable, unique `id` and
/// the items laid out under it. A section with no items is left out, along
/// with its header and footer.
public struct MasonrySection<ID: Hashable, Data: RandomAccessCollection>: Identifiable {
    public let id: ID
    public let items: Data

    public init(id: ID, items: Data) {
        self.id = id
        self.items = items
    }
}

/// A vertically scrolling, virtualized column-masonry view.
///
/// Frames are precomputed by ``MasonryLayout`` from each item's aspect ratio, so
/// cell heights are deterministic and the scroll indicator never jumps. Only cells
/// intersecting the viewport plus a render margin exist at any time, so galleries
/// with hundreds of media items stay cheap.
///
/// Layout is configured with environment-backed modifiers, and each cell can read
/// its exact laid-out size from `\.masonryCellSize`:
///
/// ```swift
/// Masonry(scenes, aspectRatio: { $0.ratio ?? 16 / 9 }) { scene in
///     SceneCell(scene: scene)   // reads @Environment(\.masonryCellSize)
/// }
/// .masonryColumns(.adaptive(minWidth: 150))
/// .masonrySpacing(4)
/// .masonryClampRatio((9.0 / 16.0)...(16.0 / 9.0))
/// .masonryPrefetch { upcoming in
///     ImageCache.warm(upcoming.map { ($0.element.thumbnailURL, $0.size) })
/// }
/// ```
///
/// Sections follow the shape of SwiftUI's `Section` — content, then an
/// optional `header`, then an optional `footer` — but stay data-driven, so
/// every frame is known up front and only visible cells are built:
///
/// ```swift
/// Masonry(sections: months.map { MasonrySection(id: $0.name, items: $0.scenes) },
///         aspectRatio: \.ratio) { scene in
///     SceneCell(scene: scene)
/// } header: { month in
///     Text(month.id).font(.headline)
/// } footer: { month in
///     Text("\(month.items.count) scenes").font(.footnote)
/// }
/// ```
///
/// > Note: `masonryPrefetch(distance:_:)` and `masonryPosition(_:)` must be
/// > called directly on `Masonry`; the other modifiers work from any ancestor.
public struct Masonry<Data: RandomAccessCollection, Cell: View>: View
where Data.Element: Identifiable, Data.Element.ID: Sendable {
    private typealias Layout = MasonryLayout<Data.Element.ID>

    private let data: [Data]
    private let ids: [AnyHashable]
    private let keys: [[Layout.Item]]
    private let cell: (Data.Element) -> Cell
    private let header: ((Int) -> AnyView)?
    private let footer: ((Int) -> AnyView)?
    private var externalPosition: MasonryPosition<Data.Element.ID>?

    @State private var localPosition = MasonryPosition<Data.Element.ID>()
    @State private var heights: [Accessory: AccessoryMeasurement] = [:]
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.masonrySectionSpacing) private var sectionSpacing

    private var prefetchDistance: CGFloat = 1
    private var prefetchHandler: (([(element: Data.Element, size: CGSize)]) -> Void)?

    @Environment(\.masonryColumns) private var columns
    @Environment(\.masonrySpacing) private var spacing
    @Environment(\.masonryGap) private var gap
    @Environment(\.masonryClampRatio) private var clampRatio
    @Environment(\.masonryRenderMargin) private var renderMargin

    @State private var containerWidth: CGFloat = 0
    @State private var band: ScrollBand = .initial
    @State private var prefetchedIds: Set<Data.Element.ID> = []

    public init(
        _ data: Data,
        aspectRatio: @escaping (Data.Element) -> Double,
        @ViewBuilder cell: @escaping (Data.Element) -> Cell
    ) {
        self.init(
            sections: [MasonrySection(id: 0, items: data)],
            aspectRatio: aspectRatio, cell: cell, headers: nil, footers: nil
        )
    }

    /// Creates a grid in sections, each with a header above its cells and a
    /// footer below them. Both span the full width and are measured, so they
    /// can be any height. The closures come in the order of SwiftUI's
    /// `Section`: content, `header`, `footer`.
    public init<ID: Hashable, Header: View, Footer: View>(
        sections: [MasonrySection<ID, Data>],
        aspectRatio: @escaping (Data.Element) -> Double,
        @ViewBuilder cell: @escaping (Data.Element) -> Cell,
        @ViewBuilder header: @escaping (MasonrySection<ID, Data>) -> Header,
        @ViewBuilder footer: @escaping (MasonrySection<ID, Data>) -> Footer
    ) {
        self.init(
            sections: sections, aspectRatio: aspectRatio, cell: cell,
            headers: { AnyView(header(sections[$0])) }, footers: { AnyView(footer(sections[$0])) }
        )
    }

    /// Creates a grid in sections, each with a header above its cells.
    public init<ID: Hashable, Header: View>(
        sections: [MasonrySection<ID, Data>],
        aspectRatio: @escaping (Data.Element) -> Double,
        @ViewBuilder cell: @escaping (Data.Element) -> Cell,
        @ViewBuilder header: @escaping (MasonrySection<ID, Data>) -> Header
    ) {
        self.init(
            sections: sections, aspectRatio: aspectRatio, cell: cell,
            headers: { AnyView(header(sections[$0])) }, footers: nil
        )
    }

    /// Creates a grid in sections, each with a footer below its cells.
    public init<ID: Hashable, Footer: View>(
        sections: [MasonrySection<ID, Data>],
        aspectRatio: @escaping (Data.Element) -> Double,
        @ViewBuilder cell: @escaping (Data.Element) -> Cell,
        @ViewBuilder footer: @escaping (MasonrySection<ID, Data>) -> Footer
    ) {
        self.init(
            sections: sections, aspectRatio: aspectRatio, cell: cell,
            headers: nil, footers: { AnyView(footer(sections[$0])) }
        )
    }

    /// Creates a grid in sections with no header or footer: the columns start
    /// again at each section, `masonrySectionSpacing(_:)` apart.
    public init<ID: Hashable>(
        sections: [MasonrySection<ID, Data>],
        aspectRatio: @escaping (Data.Element) -> Double,
        @ViewBuilder cell: @escaping (Data.Element) -> Cell
    ) {
        self.init(sections: sections, aspectRatio: aspectRatio, cell: cell, headers: nil, footers: nil)
    }

    private init<ID: Hashable>(
        sections: [MasonrySection<ID, Data>],
        aspectRatio: (Data.Element) -> Double,
        cell: @escaping (Data.Element) -> Cell,
        headers: ((Int) -> AnyView)?,
        footers: ((Int) -> AnyView)?
    ) {
        self.data = sections.map(\.items)
        self.ids = sections.map { AnyHashable($0.id) }
        self.keys = sections.map { section in
            section.items.map { item in
                let ratio = aspectRatio(item)
                return Layout.Item(id: item.id, ratio: ratio.isNaN ? 0 : ratio)
            }
        }
        self.cell = cell
        self.header = headers
        self.footer = footers
    }

    public func masonryPosition(_ position: MasonryPosition<Data.Element.ID>) -> Self {
        var copy = self
        copy.externalPosition = position
        return copy
    }

    private var position: MasonryPosition<Data.Element.ID> {
        self.externalPosition ?? self.localPosition
    }

    /// Registers a handler that receives elements (with their laid-out cell
    /// sizes) shortly before they scroll into the render window, so consumers
    /// can warm caches — e.g. start image prefetching at the exact decode size.
    /// `distance` is measured in viewport heights beyond the render window.
    /// Each element is reported at most once per view identity, including
    /// across data updates — treat the handler as cache-warming, not as an
    /// appearance event.
    public func masonryPrefetch(
        distance: CGFloat = 1,
        _ handler: @escaping ([(element: Data.Element, size: CGSize)]) -> Void
    ) -> Self {
        var copy = self
        copy.prefetchDistance = max(0, distance)
        copy.prefetchHandler = handler
        return copy
    }

    public var body: some View {
        // The layout is a function of the inputs, resolved in the same pass that draws it.
        // Routing it through state set by an `onChange` let it fall a frame behind for good
        // whenever a measurement arrived in the frame that had already run the action.
        let layout = self.position.resolve(self.inputs)
        let renderRect = self.renderRect(for: layout)
        ScrollView {
            ZStack(alignment: .topLeading) {
                ForEach(layout.groups(intersecting: renderRect), id: \.index) { group in
                    if group.index < self.data.count {
                        if let header = self.header, !self.data[group.index].isEmpty {
                            self.accessory(header(group.index), .top, of: group, at: group.top)
                                .accessibilitySortPriority(-Double(group.start))
                        }
                        if let footer = self.footer, !self.data[group.index].isEmpty {
                            self.accessory(footer(group.index), .bottom, of: group, at: group.footer)
                                .accessibilitySortPriority(-Double(group.start + group.body.items.count) + 0.25)
                        }
                        ForEach(layout.entries(in: group, intersecting: renderRect)) { entry in
                            if let item = self.element(entry, in: group) {
                                self.cell(item)
                                    .environment(\.masonryCellSize, entry.frame.size)
                                    .frame(width: entry.frame.width, height: entry.frame.height)
                                    // Fill-mode media reports oversized dimensions on ratio mismatch
                                    // and would bleed over neighboring cells.
                                    .clipped()
                                    .offset(x: entry.frame.minX, y: entry.frame.minY)
                                    .accessibilitySortPriority(-Double(entry.index) - 0.5)
                            }
                        }
                    }
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .frame(height: layout.contentHeight, alignment: .top)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { width in
                self.containerWidth = width
                self.publish()
            }
        }
        .modifier(MasonryScroll(position: self.position))
        .onScrollGeometryChange(for: ScrollBand.self) { geometry in
            ScrollBand(
                offsetY: geometry.contentOffset.y + geometry.contentInsets.top,
                viewportHeight: geometry.containerSize.height,
                prefetchFactor: self.renderMargin
            )
        } action: { _, newBand in
            self.band = newBand
            self.dispatchPrefetch()
        }
        .onChange(of: LayoutToken(position: ObjectIdentifier(self.position), declared: self.position.declared), initial: true) {
            self.publish()
        }
    }

    /// Runs outside `body`, from each place a layout input can change. The measurements report
    /// here themselves, because they arrive in the frame whose `onChange` has already run, and
    /// SwiftUI runs an `onChange` action once a frame; the `onChange` covers what the caller sets.
    private func publish() {
        _ = self.position.resolve(self.inputs)
        self.position.publish()
        self.dispatchPrefetch()
    }

    private func accessory(_ view: AnyView, _ edge: VerticalEdge, of group: Layout.Group, at y: CGFloat) -> some View {
        let key = Accessory(section: self.ids[group.index], edge: edge)
        return view
            .frame(width: self.containerWidth, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: AccessoryMeasurement.self) { [width = self.containerWidth, textSize = self.textSize] proxy in
                AccessoryMeasurement(height: proxy.size.height, width: width, textSize: textSize)
            } action: { measurement in
                guard self.heights[key] != measurement else { return }
                self.heights[key] = measurement
                self.publish()
            }
            .id(edge == .top ? key.section : AnyHashable(key))
            .offset(y: y)
    }

    private func height(_ edge: VerticalEdge, section index: Int) -> CGFloat {
        guard (edge == .top ? self.header : self.footer) != nil else { return 0 }
        guard let measurement = self.heights[Accessory(section: self.ids[index], edge: edge)],
              measurement.width == self.containerWidth, measurement.textSize == self.textSize
        else { return 44 }
        return measurement.height
    }

    private func renderRect(for layout: Layout) -> CGRect {
        guard layout.contentHeight > 0 else { return .zero }
        guard self.band.viewportHeight > 0 else {
            // Scroll geometry hasn't been delivered yet: render a conservative
            // initial window from the top so first paint isn't empty.
            return CGRect(x: 0, y: 0, width: self.containerWidth, height: max(self.containerWidth * 3, 1200))
        }
        return self.band.renderRect(width: self.containerWidth, prefetchFactor: self.renderMargin)
    }

    private var inputs: MasonryInputs<Data.Element.ID> {
        MasonryInputs(
            ids: self.ids,
            sections: self.keys.indices.map { index in
                Layout.Section(
                    items: self.keys[index],
                    headerHeight: self.height(.top, section: index),
                    footerHeight: self.height(.bottom, section: index)
                )
            },
            width: self.containerWidth,
            columns: self.columns,
            spacing: self.spacing,
            gap: self.gap,
            sectionSpacing: self.sectionSpacing,
            clampRatio: self.clampRatio,
            textSize: self.textSize,
            accessories: self.accessories
        )
    }

    private var accessories: VerticalEdge.Set {
        var edges: VerticalEdge.Set = []
        if self.header != nil { edges.insert(.top) }
        if self.footer != nil { edges.insert(.bottom) }
        return edges
    }

    private func dispatchPrefetch() {
        guard let handler = self.prefetchHandler, self.band.viewportHeight > 0 else { return }
        let layout = self.position.layout
        let zone = self.renderRect(for: layout).insetBy(dx: 0, dy: -(self.prefetchDistance * self.band.viewportHeight))
        var fresh: [(element: Data.Element, size: CGSize)] = []
        for group in layout.groups(intersecting: zone) {
            for entry in layout.entries(in: group, intersecting: zone) {
                guard !self.prefetchedIds.contains(entry.id), let item = self.element(entry, in: group) else { continue }
                fresh.append((item, entry.frame.size))
            }
        }
        guard !fresh.isEmpty else { return }
        self.prefetchedIds.formUnion(fresh.map { $0.element.id })
        handler(fresh)
    }

    private func element(_ entry: Layout.Entry, in group: Layout.Group) -> Data.Element? {
        guard group.index < self.data.count else { return nil }
        let items = self.data[group.index]
        let index = entry.index - group.start
        guard index < items.count else { return nil }
        let item = items[items.index(items.startIndex, offsetBy: index)]
        return item.id == entry.id ? item : nil
    }
}

private struct Accessory: Hashable {
    let section: AnyHashable
    let edge: VerticalEdge
}

/// A header or footer's height, with the width and text size it was asked to fit.
private struct AccessoryMeasurement: Equatable {
    let height: CGFloat
    let width: CGFloat
    let textSize: DynamicTypeSize
}

private struct LayoutToken: Equatable {
    let position: ObjectIdentifier
    let declared: Int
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
//     return Masonry(items, aspectRatio: \.ratio) { item in
//         RoundedRectangle(cornerRadius: 8)
//             .fill(Color(hue: item.hue, saturation: 0.5, brightness: 0.9))
//             .overlay(Text("\(item.id)").font(.caption))
//     }
//     .masonryColumns(.fixed(3))
//     .masonrySpacing(4)
//     .masonryClampRatio((9.0 / 16.0)...(16.0 / 9.0))
// }
