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

    public let entries: [Entry]
    public let contentHeight: CGFloat

    public static var empty: Self { Self(entries: [], contentHeight: 0) }

    init(entries: [Entry], contentHeight: CGFloat) {
        self.entries = entries
        self.contentHeight = contentHeight
    }

    /// Places each item into the currently shortest column (ties break leftmost),
    /// preserving source order top-to-bottom.
    ///
    /// Inputs are normalized defensively: negative spacing becomes zero, and a
    /// `clampRatio` band with a non-positive lower bound is ignored.
    public static func calculate(
        items: [Item],
        containerWidth: CGFloat,
        columns: MasonryColumns,
        spacing: CGFloat,
        clampRatio: ClosedRange<Double>? = nil
    ) -> Self {
        guard containerWidth > 0, !items.isEmpty else { return .empty }

        let spacing = max(0, spacing)
        let clampRatio = clampRatio.flatMap { $0.lowerBound > 0 ? $0 : nil }
        let columns = columns.count(for: containerWidth, spacing: spacing)
        let columnWidth = (containerWidth - spacing * CGFloat(columns - 1)) / CGFloat(columns)
        guard columnWidth > 0 else { return .empty }

        var columnBottoms = [CGFloat](repeating: 0, count: columns)
        var entries: [Entry] = []
        entries.reserveCapacity(items.count)

        for (index, item) in items.enumerated() {
            let ratio = Self.resolveRatio(item.ratio, clamp: clampRatio)
            let column = columnBottoms.indices.min { columnBottoms[$0] < columnBottoms[$1] } ?? 0
            let x = CGFloat(column) * (columnWidth + spacing)
            let y = columnBottoms[column] == 0 ? 0 : columnBottoms[column] + spacing
            let height = columnWidth / CGFloat(ratio)
            entries.append(
                Entry(
                    id: item.id,
                    index: index,
                    frame: CGRect(x: x, y: y, width: columnWidth, height: height),
                    ratio: ratio
                )
            )
            columnBottoms[column] = y + height
        }

        return Self(entries: entries, contentHeight: columnBottoms.max() ?? 0)
    }

    /// Entries whose frame overlaps `rect`. Linear scan — O(n) is ample for
    /// galleries in the hundreds; callers invoke this once per render-window change.
    public func entries(intersecting rect: CGRect) -> [Entry] {
        self.entries.filter { $0.frame.intersects(rect) }
    }

    private static func resolveRatio(_ ratio: Double, clamp: ClosedRange<Double>?) -> Double {
        guard ratio.isFinite, ratio > 0 else { return 1 }
        guard let clamp else { return ratio }
        return min(max(ratio, clamp.lowerBound), clamp.upperBound)
    }
}
