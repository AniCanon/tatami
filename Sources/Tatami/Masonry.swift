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

    @State private var layout: MasonryLayout<Data.Element.ID> = .empty
    @State private var containerWidth: CGFloat = 0
    @State private var band: ScrollBand = .initial
    @State private var prefetchedIds: Set<Data.Element.ID> = []
    @State private var held: HeldAnchor<Data.Element.ID>?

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
        ScrollView {
            ZStack(alignment: .topLeading) {
                ForEach(self.layout.groups(intersecting: self.renderRect), id: \.index) { group in
                    if group.index < self.data.count {
                        if let header = self.header, !self.data[group.index].isEmpty {
                            self.accessory(header(group.index), .top, of: group, at: group.top)
                                .accessibilitySortPriority(-Double(group.start))
                        }
                        if let footer = self.footer, !self.data[group.index].isEmpty {
                            self.accessory(footer(group.index), .bottom, of: group, at: group.footer)
                                .accessibilitySortPriority(-Double(group.start + group.body.items.count) + 0.25)
                        }
                        ForEach(self.layout.entries(in: group, intersecting: self.renderRect)) { entry in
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
            .frame(height: self.layout.contentHeight, alignment: .top)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { width in
                self.containerWidth = width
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
        .onChange(of: self.layoutInputs, initial: true) {
            self.recalculate()
        }
    }

    private func accessory(_ view: AnyView, _ edge: VerticalEdge, of group: Layout.Group, at y: CGFloat) -> some View {
        let key = Accessory(section: self.ids[group.index], edge: edge)
        return view
            .frame(width: self.containerWidth, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: AccessoryMeasurement.self) { [textSize = self.textSize] proxy in
                AccessoryMeasurement(size: proxy.size, textSize: textSize)
            } action: { measurement in
                if self.heights[key] != measurement { self.heights[key] = measurement }
            }
            .id(edge == .top ? key.section : AnyHashable(key))
            .offset(y: y)
    }

    private func height(_ edge: VerticalEdge, section index: Int) -> CGFloat {
        guard (edge == .top ? self.header : self.footer) != nil else { return 0 }
        guard let measurement = self.heights[Accessory(section: self.ids[index], edge: edge)],
              measurement.size.width == self.containerWidth, measurement.textSize == self.textSize
        else { return 44 }
        return measurement.size.height
    }

    private var renderRect: CGRect {
        guard self.layout.contentHeight > 0 else { return .zero }
        guard self.band.viewportHeight > 0 else {
            // Scroll geometry hasn't been delivered yet: render a conservative
            // initial window from the top so first paint isn't empty.
            return CGRect(x: 0, y: 0, width: self.containerWidth, height: max(self.containerWidth * 3, 1200))
        }
        return self.band.renderRect(width: self.containerWidth, prefetchFactor: self.renderMargin)
    }

    private var layoutInputs: LayoutInputs<Data.Element.ID> {
        LayoutInputs(
            ids: self.ids,
            items: self.keys,
            heights: self.heights,
            textSize: self.textSize,
            width: self.containerWidth,
            columns: self.columns,
            spacing: self.spacing,
            gap: self.gap,
            sectionSpacing: self.sectionSpacing,
            clampRatio: self.clampRatio,
            position: ObjectIdentifier(self.position),
            hasHeader: self.header != nil,
            hasFooter: self.footer != nil
        )
    }

    private func recalculate() {
        let sections = self.keys.indices.map { index in
            Layout.Section(
                items: self.keys[index],
                headerHeight: self.height(.top, section: index),
                footerHeight: self.height(.bottom, section: index)
            )
        }
        let updated = self.layout.updating(
            sections: sections,
            containerWidth: self.containerWidth,
            columns: self.columns,
            spacing: self.spacing,
            gap: self.gap,
            sectionSpacing: self.sectionSpacing,
            clampRatio: self.clampRatio
        )
        let viewport = CGRect(
            x: 0, y: self.position.offset,
            width: self.containerWidth, height: self.position.visibleHeight
        )
        // While the reader hasn't scrolled since the last relayout, the same cell stays the anchor,
        // so a run of layout changes cannot drift from one anchor cell to the next.
        let kept = self.held.flatMap { abs($0.offset - viewport.minY) < 1 ? $0.anchor : nil }
        let target = self.layout.anchoring(in: updated, viewport: viewport, keeping: kept)
        self.layout = updated
        self.position.update(updated, sections: updated.groups.map { self.ids[$0.index] })
        if let target, target.offset != viewport.minY {
            self.position.scroll(to: target.offset)
        }
        self.held = target.flatMap { target in
            target.anchor.map { HeldAnchor(anchor: $0, offset: self.position.reachable(target.offset)) }
        }
        self.dispatchPrefetch()
    }

    private func dispatchPrefetch() {
        guard let handler = self.prefetchHandler, self.band.viewportHeight > 0 else { return }
        let zone = self.renderRect.insetBy(dx: 0, dy: -(self.prefetchDistance * self.band.viewportHeight))
        var fresh: [(element: Data.Element, size: CGSize)] = []
        for group in self.layout.groups(intersecting: zone) {
            for entry in self.layout.entries(in: group, intersecting: zone) {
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

private struct AccessoryMeasurement: Equatable {
    let size: CGSize
    let textSize: DynamicTypeSize
}

private struct HeldAnchor<ID: Hashable & Sendable> {
    let anchor: MasonryLayout<ID>.Anchor
    let offset: CGFloat
}

private struct LayoutInputs<ID: Hashable & Sendable>: Equatable {
    let ids: [AnyHashable]
    let items: [[MasonryLayout<ID>.Item]]
    let heights: [Accessory: AccessoryMeasurement]
    let textSize: DynamicTypeSize
    let width: CGFloat
    let columns: MasonryColumns
    let spacing: CGFloat
    let gap: ColumnGap?
    let sectionSpacing: CGFloat
    let clampRatio: ClosedRange<Double>?
    let position: ObjectIdentifier
    let hasHeader: Bool
    let hasFooter: Bool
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
