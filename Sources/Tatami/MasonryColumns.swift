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
