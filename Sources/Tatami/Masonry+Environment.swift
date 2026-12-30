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

extension EnvironmentValues {
    @Entry var masonryGap: ColumnGap? = nil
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

    /// Keeps a vertical band of the grid clear of cells, so one gap between two
    /// columns is `width` points wide instead of the spacing. `x` is the band's
    /// leading edge, in points from the leading edge of the scrolling content
    /// (the same coordinates as ``MasonryPosition/item(at:)``, so after content
    /// margins). Pass `nil` for no gap, the default.
    ///
    /// The columns on each side are sized to fill that side, so the two sides
    /// can differ in column width. `.fixed(n)` keeps `n` columns in total,
    /// shared between the sides in proportion to their widths;
    /// `.adaptive(minWidth:)` fits as many columns as each side allows.
    /// Headers still span the full width, and cells are still placed in the
    /// shortest column whichever side it is on.
    ///
    /// The gap is ignored, and the grid lays out as if it were not set, when
    /// both sides cannot have a column: a single column, a band that touches
    /// or passes either edge, a side too narrow for its share of a fixed
    /// count to round up to one column, an adaptive side narrower than
    /// `minWidth`, or a width or position that is not finite, or a width that
    /// is zero or negative. Like the rest of the layout, the band is not
    /// mirrored for right-to-left.
    func masonryGap(_ width: CGFloat, startingAt x: CGFloat?) -> some View {
        self.environment(\.masonryGap, x.flatMap { x in
            width.isFinite && x.isFinite && width > 0 ? ColumnGap(width: width, x: x) : nil
        })
    }

    /// Sets the distance between one section and the next, like
    /// `listSectionSpacing(_:)`: from the bottom of a section (its footer, or
    /// its tallest column) to the top of the following one. Negative values
    /// are treated as zero. Defaults to 8.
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
