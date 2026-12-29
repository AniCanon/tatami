import SwiftUI

public extension EnvironmentValues {
    /// Column policy for ``Masonry`` views in this environment.
    @Entry var masonryColumns: MasonryColumns = .fixed(2)

    /// Gap between columns and vertically stacked cells, in points.
    @Entry var masonrySpacing: CGFloat = 8

    @Entry var masonrySectionSpacing: CGFloat = 8

    /// Optional band that cell aspect ratios are clamped into.
    @Entry var masonryClampRatio: ClosedRange<Double>? = nil

    /// Off-screen render margin, in multiples of the viewport height.
    @Entry var masonryRenderMargin: CGFloat = 1

    /// The exact size the enclosing ``Masonry`` cell is laid out at.
    /// Set by ``Masonry`` for each cell's subtree — useful for sizing media
    /// decodes (e.g. image downsampling targets) to what is actually displayed.
    /// `.zero` outside a masonry cell.
    @Entry var masonryCellSize: CGSize = .zero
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

    /// Gap from the tallest column to the next header. Defaults to 8.
    func masonrySectionSpacing(_ spacing: CGFloat) -> some View {
        self.environment(\.masonrySectionSpacing, max(0, spacing))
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
