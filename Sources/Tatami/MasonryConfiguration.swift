import CoreGraphics

/// How a ``Masonry`` view decides its column count.
public enum MasonryColumns: Equatable, Sendable {
    /// A fixed number of columns. Values below 1 are treated as 1.
    case fixed(Int)
    /// As many columns as fit so that each is at least `minWidth` points wide,
    /// accounting for inter-column spacing. Always yields at least one column.
    /// Adapts automatically to iPhone, iPad, Split View, and window resizes.
    case adaptive(minWidth: CGFloat)

    /// The resolved column count for a container width.
    func count(for containerWidth: CGFloat, spacing: CGFloat) -> Int {
        switch self {
        case let .fixed(count):
            return max(1, count)
        case let .adaptive(minWidth):
            guard minWidth > 0, containerWidth > 0 else { return 1 }
            // n columns fit when n*minWidth + (n-1)*spacing ≤ containerWidth
            // ⇔ n ≤ (containerWidth + spacing) / (minWidth + spacing)
            return max(1, Int((containerWidth + spacing) / (minWidth + spacing)))
        }
    }
}

/// Consumer-controlled layout policy for a ``Masonry`` view.
public struct MasonryConfiguration: Equatable, Sendable {
    /// Column policy: ``MasonryColumns/fixed(_:)`` or ``MasonryColumns/adaptive(minWidth:)``.
    public var columns: MasonryColumns
    /// Spacing between columns and between vertically adjacent cells, in points.
    public var spacing: CGFloat
    /// Optional band that cell aspect ratios (width / height) are clamped into.
    /// Media outside the band should be rendered fill-cropped by the consumer's cell.
    /// Ranges with a non-positive lower bound are ignored.
    public var clampRatio: ClosedRange<Double>?
    /// Size of the off-screen render margin, in multiples of the viewport height.
    public var prefetchFactor: CGFloat

    public init(
        columns: MasonryColumns = .fixed(2),
        spacing: CGFloat = 8,
        clampRatio: ClosedRange<Double>? = nil,
        prefetchFactor: CGFloat = 1
    ) {
        self.columns = columns
        self.spacing = max(0, spacing)
        self.clampRatio = clampRatio.flatMap { $0.lowerBound > 0 ? $0 : nil }
        self.prefetchFactor = max(0, prefetchFactor)
    }
}
