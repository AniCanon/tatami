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

struct ColumnGap: Equatable, Sendable {
    let width: CGFloat
    let x: CGFloat
}

struct ColumnTrack: Equatable, Sendable {
    let x: CGFloat
    let width: CGFloat
}

extension MasonryColumns {
    func tracks(for containerWidth: CGFloat, spacing: CGFloat, gap: ColumnGap?) -> [ColumnTrack] {
        if let gap, let tracks = self.tracks(for: containerWidth, spacing: spacing, around: gap) {
            return tracks
        }
        let count = self.count(for: containerWidth, spacing: spacing)
        return Self.tracks(count: count, from: 0, across: containerWidth, spacing: spacing)
    }

    private func tracks(for containerWidth: CGFloat, spacing: CGFloat, around gap: ColumnGap) -> [ColumnTrack]? {
        guard gap.width.isFinite, gap.x.isFinite, gap.width > 0 else { return nil }
        let leading = gap.x
        let trailing = containerWidth - gap.x - gap.width
        guard leading > 0, trailing > 0 else { return nil }
        let near: Int
        let far: Int
        switch self {
        case let .fixed(total):
            near = Int((CGFloat(max(1, total)) * leading / (leading + trailing)).rounded())
            far = max(1, total) - near
        case let .adaptive(minWidth):
            guard minWidth > 0 else { return nil }
            near = Int((leading + spacing) / (minWidth + spacing))
            far = Int((trailing + spacing) / (minWidth + spacing))
        }
        guard near > 0, far > 0 else { return nil }
        let before = Self.tracks(count: near, from: 0, across: leading, spacing: spacing)
        let after = Self.tracks(count: far, from: gap.x + gap.width, across: trailing, spacing: spacing)
        return before.isEmpty || after.isEmpty ? nil : before + after
    }

    private static func tracks(count: Int, from origin: CGFloat, across span: CGFloat, spacing: CGFloat) -> [ColumnTrack] {
        let width = (span - spacing * CGFloat(count - 1)) / CGFloat(count)
        guard width > 0 else { return [] }
        return (0..<count).map { ColumnTrack(x: origin + CGFloat($0) * (width + spacing), width: width) }
    }
}
