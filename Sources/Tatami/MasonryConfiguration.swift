import CoreGraphics

/// Consumer-controlled layout policy for a ``Masonry`` view.
public struct MasonryConfiguration: Equatable, Sendable {
    /// Number of columns. Clamped to at least 1.
    public var columns: Int
    /// Spacing between columns and between vertically adjacent cells, in points.
    public var spacing: CGFloat
    /// Optional band that cell aspect ratios (width / height) are clamped into.
    /// Media outside the band should be rendered fill-cropped by the consumer's cell.
    /// Ranges with a non-positive lower bound are ignored.
    public var clampRatio: ClosedRange<Double>?
    /// Size of the off-screen render margin, in multiples of the viewport height.
    public var prefetchFactor: CGFloat

    public init(
        columns: Int = 2,
        spacing: CGFloat = 8,
        clampRatio: ClosedRange<Double>? = nil,
        prefetchFactor: CGFloat = 1
    ) {
        self.columns = max(1, columns)
        self.spacing = max(0, spacing)
        self.clampRatio = clampRatio.flatMap { $0.lowerBound > 0 ? $0 : nil }
        self.prefetchFactor = max(0, prefetchFactor)
    }
}
