import SwiftUI

// Manual EnvironmentKey conformances (not the @Entry macro): the macro's plugin
// is unavailable to CLI `swift build`/`swift test`, which this package supports.

private struct MasonryColumnsKey: EnvironmentKey {
    static let defaultValue: MasonryColumns = .fixed(2)
}

private struct MasonrySpacingKey: EnvironmentKey {
    static let defaultValue: CGFloat = 8
}

private struct MasonryClampRatioKey: EnvironmentKey {
    static let defaultValue: ClosedRange<Double>? = nil
}

private struct MasonryRenderMarginKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

private struct MasonryCellSizeKey: EnvironmentKey {
    static let defaultValue: CGSize = .zero
}

public extension EnvironmentValues {
    /// Column policy for ``Masonry`` views in this environment.
    var masonryColumns: MasonryColumns {
        get { self[MasonryColumnsKey.self] }
        set { self[MasonryColumnsKey.self] = newValue }
    }

    /// Gap between columns and vertically stacked cells, in points.
    var masonrySpacing: CGFloat {
        get { self[MasonrySpacingKey.self] }
        set { self[MasonrySpacingKey.self] = newValue }
    }

    /// Optional band that cell aspect ratios are clamped into.
    var masonryClampRatio: ClosedRange<Double>? {
        get { self[MasonryClampRatioKey.self] }
        set { self[MasonryClampRatioKey.self] = newValue }
    }

    /// Off-screen render margin, in multiples of the viewport height.
    var masonryRenderMargin: CGFloat {
        get { self[MasonryRenderMarginKey.self] }
        set { self[MasonryRenderMarginKey.self] = newValue }
    }

    /// The exact size the enclosing ``Masonry`` cell is laid out at.
    /// Set by ``Masonry`` for each cell's subtree — useful for sizing media
    /// decodes (e.g. image downsampling targets) to what is actually displayed.
    /// `.zero` outside a masonry cell.
    var masonryCellSize: CGSize {
        get { self[MasonryCellSizeKey.self] }
        set { self[MasonryCellSizeKey.self] = newValue }
    }
}

public extension View {
    /// Sets the column policy for ``Masonry`` views in this hierarchy:
    /// `.fixed(n)` or `.adaptive(minWidth:)`. Defaults to `.fixed(2)`.
    func masonryColumns(_ columns: MasonryColumns) -> some View {
        self.environment(\.masonryColumns, columns)
    }

    /// Sets the gap between columns and vertically stacked cells, in points.
    /// Negative values are treated as zero. Defaults to 8.
    func masonrySpacing(_ spacing: CGFloat) -> some View {
        self.environment(\.masonrySpacing, spacing)
    }

    /// Clamps cell aspect ratios (width / height) into `range`, keeping extreme
    /// media usable in narrow columns; render cells fill-cropped to absorb the
    /// difference (``Masonry`` clips cells to their frames). Bands with a
    /// non-positive lower bound are ignored. Defaults to no clamping.
    func masonryClampRatio(_ range: ClosedRange<Double>?) -> some View {
        self.environment(\.masonryClampRatio, range)
    }

    /// Sets how far beyond the viewport cells are kept alive, in multiples of
    /// the viewport height. Larger margins hide load-in at the cost of more
    /// live views. Defaults to 1.
    func masonryRenderMargin(_ viewportHeights: CGFloat) -> some View {
        self.environment(\.masonryRenderMargin, max(0, viewportHeights))
    }
}
