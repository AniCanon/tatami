import CoreGraphics

/// Precomputed masonry geometry: exact frames for every item plus total content height.
/// Pure value type — all placement math lives here so it can be tested without UI.
public struct MasonryLayout<ID: Hashable & Sendable>: Equatable, Sendable {
    /// An input item: a stable identity plus its aspect ratio (width / height).
    public struct Item: Equatable, Sendable {
        public let id: ID
        public let ratio: Double

        public init(id: ID, ratio: Double) {
            self.id = id
            self.ratio = ratio
        }
    }

    public struct Entry: Equatable, Identifiable, Sendable {
        public let id: ID
        /// Index of the item in the source collection.
        public let index: Int
        /// Exact position in masonry content coordinates.
        public let frame: CGRect
        /// The clamped aspect ratio (width / height) the frame was derived from.
        public let ratio: Double
    }

    struct Section: Equatable, Sendable {
        let items: [Item]
        let headerHeight: CGFloat
    }

    struct Group: Equatable, Sendable {
        let index: Int
        let start: Int
        let top: CGFloat
        let headerHeight: CGFloat
        var body: Columns

        var origin: CGFloat { self.top + self.headerHeight }
        var bottom: CGFloat { self.origin + self.body.height }

        func entry(_ local: Entry) -> Entry {
            Entry(
                id: local.id,
                index: self.start + local.index,
                frame: local.frame.offsetBy(dx: 0, dy: self.origin),
                ratio: local.ratio
            )
        }
    }

    struct Columns: Equatable, Sendable {
        var items: [Item] = []
        var entries: [Entry] = []
        var indices: [[Int]]
        var bottoms: [CGFloat]
        var height: CGFloat = 0

        init(count: Int) {
            self.indices = Array(repeating: [], count: count)
            self.bottoms = Array(repeating: 0, count: count)
        }

        mutating func update(_ items: [Item], using metrics: Metrics) {
            if !items.starts(with: self.items) {
                self = Columns(count: metrics.count)
            }
            for index in self.items.count..<items.count {
                let item = items[index]
                let ratio = MasonryLayout.resolveRatio(item.ratio, clamp: metrics.clamp)
                let column = self.bottoms.indices.min { self.bottoms[$0] < self.bottoms[$1] } ?? 0
                let x = CGFloat(column) * (metrics.width + metrics.spacing)
                let y = self.bottoms[column] == 0 ? 0 : self.bottoms[column] + metrics.spacing
                let frame = CGRect(x: x, y: y, width: metrics.width, height: metrics.width / CGFloat(ratio))
                self.entries.append(Entry(id: item.id, index: index, frame: frame, ratio: ratio))
                self.indices[column].append(index)
                self.bottoms[column] = frame.maxY
                self.height = max(self.height, frame.maxY)
            }
            self.items = items
        }
    }

    struct Metrics: Equatable, Sendable {
        let count: Int
        let width: CGFloat
        let spacing: CGFloat
        let clamp: ClosedRange<Double>?
    }

    private(set) var groups: [Group] = []
    private var metrics: Metrics?

    public var entries: [Entry] {
        if self.groups.count == 1, let group = self.groups.first, group.origin == 0 {
            return group.body.entries
        }
        return self.groups.flatMap { group in group.body.entries.map(group.entry) }
    }

    public var contentHeight: CGFloat { self.groups.last?.bottom ?? 0 }

    public static var empty: Self { Self() }

    public static func calculate(
        items: [Item],
        containerWidth: CGFloat,
        columns: MasonryColumns,
        spacing: CGFloat,
        clampRatio: ClosedRange<Double>? = nil
    ) -> Self {
        Self.empty.updating(
            sections: [Section(items: items, headerHeight: 0)],
            containerWidth: containerWidth,
            columns: columns,
            spacing: spacing,
            sectionSpacing: 0,
            clampRatio: clampRatio
        )
    }

    func updating(
        sections: [Section],
        containerWidth: CGFloat,
        columns: MasonryColumns,
        spacing: CGFloat,
        sectionSpacing: CGFloat,
        clampRatio: ClosedRange<Double>? = nil
    ) -> Self {
        guard containerWidth > 0 else { return .empty }
        let spacing = max(0, spacing)
        let count = columns.count(for: containerWidth, spacing: spacing)
        let width = (containerWidth - spacing * CGFloat(count - 1)) / CGFloat(count)
        guard width > 0 else { return .empty }
        let metrics = Metrics(
            count: count, width: width, spacing: spacing,
            clamp: clampRatio.flatMap { $0.lowerBound > 0 ? $0 : nil }
        )
        var result = Self.empty
        var start = 0
        for (index, section) in sections.enumerated() where !section.items.isEmpty {
            let slot = result.groups.count
            var body = self.metrics == metrics && slot < self.groups.count
                ? self.groups[slot].body : Columns(count: count)
            if body.items != section.items {
                body.update(section.items, using: metrics)
            }
            let top = slot == 0 ? 0 : result.contentHeight + max(0, sectionSpacing)
            result.groups.append(Group(
                index: index, start: start, top: top,
                headerHeight: max(0, section.headerHeight), body: body
            ))
            start += section.items.count
        }
        if !result.groups.isEmpty { result.metrics = metrics }
        return result
    }

    func groups(intersecting rect: CGRect) -> ArraySlice<Group> {
        let first = self.groups.lowerBound { $0.bottom < rect.minY }
        return self.groups[first...].prefix { $0.top <= rect.maxY }
    }

    public func entries(intersecting rect: CGRect) -> [Entry] {
        self.groups(intersecting: rect).flatMap { self.entries(in: $0, intersecting: rect) }
    }

    func entries(in group: Group, intersecting rect: CGRect) -> [Entry] {
        var result: [Entry] = []
        let entries = group.body.entries
        let columns = group.body.indices
        let start = columns.lowerBound { column in
            guard let index = column.first else { return false }
            return entries[index].frame.maxX < rect.minX
        }
        for column in columns[start...] {
            guard let index = column.first, entries[index].frame.minX <= rect.maxX else { break }
            let first = column.lowerBound { group.origin + entries[$0].frame.minY + entries[$0].frame.height < rect.minY }
            for index in column[first...] {
                let entry = group.entry(entries[index])
                if entry.frame.minY > rect.maxY { break }
                if entry.frame.intersects(rect) { result.append(entry) }
            }
        }
        return result.sorted { $0.index < $1.index }
    }

    func anchoredOffset(in updated: Self, viewport: CGRect) -> CGFloat? {
        guard viewport.minY > 0 else { return nil }
        for group in self.groups(intersecting: viewport) {
            let same = updated.groups.first { $0.index == group.index }
            if viewport.minY < group.origin, let same, same.body.items == group.body.items {
                return viewport.minY + (same.top - group.top)
            }
            for entry in self.entries(in: group, intersecting: viewport) {
                let local = entry.index - group.start
                if let same,
                   local < same.body.entries.count, same.body.entries[local].id == entry.id {
                    return viewport.minY + (same.entry(same.body.entries[local]).frame.minY - entry.frame.minY)
                }
                for candidate in updated.groups {
                    if let match = candidate.body.entries.first(where: { $0.id == entry.id }) {
                        return viewport.minY + (candidate.entry(match).frame.minY - entry.frame.minY)
                    }
                }
            }
        }
        return nil
    }

    public func item(at point: CGPoint) -> ID? {
        self.entries(intersecting: CGRect(origin: point, size: CGSize(width: 1, height: 1)))
            .first { $0.frame.contains(point) }?.id
    }

    private static func resolveRatio(_ ratio: Double, clamp: ClosedRange<Double>?) -> Double {
        guard ratio.isFinite, ratio > 0 else { return 1 }
        guard let clamp else { return ratio }
        return min(max(ratio, clamp.lowerBound), clamp.upperBound)
    }
}

extension Array {
    func lowerBound(while precedes: (Element) -> Bool) -> Int {
        var low = 0
        var high = self.count
        while low < high {
            let mid = (low + high) / 2
            if precedes(self[mid]) {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return low
    }
}
