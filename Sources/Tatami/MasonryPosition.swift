import SwiftUI

/// Keep one position per grid. Observe it in the handle or label view.
@MainActor @Observable public final class MasonryPosition<ID: Hashable & Sendable> {
    public private(set) var contentHeight: CGFloat = 0
    public private(set) var visibleHeight: CGFloat = 0
    public private(set) var offset: CGFloat = 0
    public private(set) var sectionOffsets: [AnyHashable: CGFloat] = [:]

    private var sections: [AnyHashable] = []
    @ObservationIgnored private var layout = MasonryLayout<ID>.empty
    var target = ScrollPosition(idType: ID.self)

    public init() {}

    public func scroll(to offset: CGFloat, animated: Bool = false) {
        let y = self.reachable(offset)
        var transaction = Transaction(animation: animated ? .default : nil)
        transaction.disablesAnimations = !animated
        withTransaction(transaction) {
            self.target.scrollTo(y: y)
        }
    }

    func reachable(_ offset: CGFloat) -> CGFloat {
        min(max(0, offset), max(0, self.contentHeight - self.visibleHeight))
    }

    public func scroll(toSection id: AnyHashable, animated: Bool = false) {
        guard let offset = self.sectionOffsets[id] else { return }
        self.scroll(to: offset, animated: animated)
    }

    /// The distance in points to lift a label as the next header reaches it.
    public func topSection(labelHeight: CGFloat) -> (id: AnyHashable, push: CGFloat)? {
        guard !self.sections.isEmpty else { return nil }
        let next = self.layout.groups.lowerBound { $0.top <= self.offset }
        let push = next == 0 || next == self.sections.count
            ? 0 : max(0, labelHeight + self.offset - self.layout.groups[next].top)
        return (self.sections[max(0, next - 1)], push)
    }

    /// Point relative to the scrolling content's top leading corner.
    public func item(at point: CGPoint) -> ID? {
        self.layout.item(at: point)
    }

    func update(_ layout: MasonryLayout<ID>, sections: [AnyHashable]) {
        self.layout = layout
        self.contentHeight = layout.contentHeight
        self.sections = sections
        self.sectionOffsets = Dictionary(uniqueKeysWithValues: zip(sections, layout.groups.map(\.top)))
    }

    func update(offset: CGFloat, height: CGFloat) {
        self.offset = offset
        if self.visibleHeight != height { self.visibleHeight = height }
    }
}

private struct Viewport: Equatable {
    let offset: CGFloat
    let height: CGFloat
}

/// Keep point-by-point scroll commands out of the grid's body.
struct MasonryScroll<ID: Hashable & Sendable>: ViewModifier {
    @Bindable var position: MasonryPosition<ID>

    func body(content: Content) -> some View {
        content
            .scrollPosition(self.$position.target)
            .onScrollGeometryChange(for: Viewport.self) { geometry in
                Viewport(
                    offset: geometry.contentOffset.y + geometry.contentInsets.top,
                    height: geometry.containerSize.height
                )
            } action: { _, value in
                self.position.update(offset: value.offset, height: value.height)
            }
    }
}
