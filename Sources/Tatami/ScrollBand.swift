import CoreGraphics

/// A quantized scroll position. Equal bands → no state change → no body re-evaluation,
/// which throttles render-window updates to a few per screenful of scrolling.
struct ScrollBand: Equatable, Sendable {
    let index: Int
    let viewportHeight: CGFloat

    static let initial = ScrollBand(index: 0, viewportHeight: 0)

    init(index: Int, viewportHeight: CGFloat) {
        self.index = index
        self.viewportHeight = viewportHeight
    }

    init(offsetY: CGFloat, viewportHeight: CGFloat, prefetchFactor: CGFloat) {
        guard viewportHeight > 0 else {
            self = .initial
            return
        }
        let granularity = Self.granularity(viewportHeight: viewportHeight, prefetchFactor: prefetchFactor)
        self.index = Int((offsetY / granularity).rounded(.down))
        self.viewportHeight = viewportHeight
    }

    /// Half the prefetch margin, floored so a zero factor still yields a usable band size.
    static func granularity(viewportHeight: CGFloat, prefetchFactor: CGFloat) -> CGFloat {
        max(1, viewportHeight * max(prefetchFactor, 0.25) / 2)
    }

    /// The window of content worth rendering while the offset stays inside this band:
    /// the band's full offset range, the viewport, and the prefetch margin on both sides.
    func renderRect(width: CGFloat, prefetchFactor: CGFloat) -> CGRect {
        let granularity = Self.granularity(viewportHeight: self.viewportHeight, prefetchFactor: prefetchFactor)
        let margin = self.viewportHeight * prefetchFactor
        let bandStart = CGFloat(self.index) * granularity
        return CGRect(
            x: 0,
            y: bandStart - margin,
            width: width,
            height: self.viewportHeight + granularity + margin * 2
        )
    }
}
