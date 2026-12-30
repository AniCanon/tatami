import SwiftUI

/// Keep one position per grid. Observe it in the handle or label view.
@MainActor @Observable public final class MasonryPosition<ID: Hashable & Sendable> {
    public private(set) var contentHeight: CGFloat = 0
    public private(set) var visibleHeight: CGFloat = 0
    public private(set) var offset: CGFloat = 0
    public private(set) var sectionOffsets: [AnyHashable: CGFloat] = [:]

    private var applied = 0
    var target = ScrollPosition(idType: ID.self)

    // The grid's body resolves its layout here, so none of this may be observed:
    // an observed read would re-run the body on every scroll frame.
    @ObservationIgnored private(set) var layout = MasonryLayout<ID>.empty
    @ObservationIgnored private(set) var declared = 0
    @ObservationIgnored private var version = 0
    @ObservationIgnored private var inputs: MasonryInputs<ID>?
    @ObservationIgnored private var sections: [AnyHashable] = []
    @ObservationIgnored private var shown = MasonryLayout<ID>.empty
    @ObservationIgnored private var shownVersion = 0
    @ObservationIgnored private var held: (anchor: MasonryLayout<ID>.Anchor, offset: CGFloat)?
    // SwiftUI never settles when a second scroll request is made before the first has been
    // carried out, so one is in flight at a time and the newest wish waits for it to land.
    @ObservationIgnored private var inFlight: CGFloat?
    @ObservationIgnored private var queued: CGFloat?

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
        min(max(0, offset), max(0, self.layout.contentHeight - self.visibleHeight))
    }

    /// The layout for `inputs`, computed once per distinct value. The grid draws
    /// from the returned value in the same pass, so what is drawn cannot be older
    /// than what was measured or set.
    func resolve(_ inputs: MasonryInputs<ID>) -> MasonryLayout<ID> {
        guard inputs != self.inputs else { return self.layout }
        if self.inputs?.declaresSame(as: inputs) != true { self.declared += 1 }
        self.layout = self.layout.updating(
            sections: inputs.sections,
            containerWidth: inputs.width,
            columns: inputs.columns,
            spacing: inputs.spacing,
            gap: inputs.gap,
            sectionSpacing: inputs.sectionSpacing,
            clampRatio: inputs.clampRatio
        )
        self.sections = self.layout.groups.map { inputs.ids[$0.index] }
        self.inputs = inputs
        self.version += 1
        return self.layout
    }

    /// Publishes the resolved layout and keeps the reader's place across it. Safe to call any
    /// number of times: it goes from the last published layout straight to the current one.
    func publish() {
        guard self.shownVersion != self.version else { return }
        let updated = self.layout
        let viewport = CGRect(
            x: 0, y: self.queued ?? self.inFlight ?? self.offset,
            width: .greatestFiniteMagnitude, height: self.visibleHeight
        )
        // Until the reader scrolls, the same cell stays the anchor, so a run of
        // layout changes cannot drift from one anchor cell to the next.
        let kept = self.held.flatMap { abs($0.offset - viewport.minY) < 1 ? $0.anchor : nil }
        let target = self.shown.anchoring(in: updated, viewport: viewport, keeping: kept)
        self.shown = updated
        self.shownVersion = self.version
        self.applied += 1
        if self.contentHeight != updated.contentHeight { self.contentHeight = updated.contentHeight }
        let offsets = Dictionary(uniqueKeysWithValues: zip(self.sections, updated.groups.map(\.top)))
        if self.sectionOffsets != offsets { self.sectionOffsets = offsets }
        guard let target else {
            self.held = nil
            return
        }
        let offset = self.reachable(target.offset)
        if offset != viewport.minY {
            if self.inFlight == nil {
                self.request(offset)
            } else {
                self.queued = offset
            }
        }
        self.held = target.anchor.map { ($0, offset) }
    }

    private func request(_ offset: CGFloat) {
        guard abs(offset - self.offset) >= 0.5 else { return }
        self.inFlight = offset
        self.scroll(to: offset)
    }

    public func scroll(toSection id: AnyHashable, animated: Bool = false) {
        guard let offset = self.sectionOffsets[id] else { return }
        self.scroll(to: offset, animated: animated)
    }

    /// The distance in points to lift a label as the next header reaches it.
    public func topSection(labelHeight: CGFloat) -> (id: AnyHashable, push: CGFloat)? {
        _ = self.applied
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
        self.sections = sections
        self.inputs = nil
        self.version += 1
        self.publish()
    }

    func update(offset: CGFloat, height: CGFloat) {
        let landed = self.inFlight.map { abs(offset - $0) < 1 } ?? false
        if offset != self.offset { self.inFlight = nil }
        self.offset = offset
        if self.inFlight == nil, let queued = self.queued {
            self.queued = nil
            if landed { self.request(queued) }
        }
        if self.visibleHeight != height { self.visibleHeight = height }
    }
}

struct MasonryInputs<ID: Hashable & Sendable>: Equatable {
    let ids: [AnyHashable]
    let sections: [MasonryLayout<ID>.Section]
    let width: CGFloat
    let columns: MasonryColumns
    let spacing: CGFloat
    let gap: ColumnGap?
    let sectionSpacing: CGFloat
    let clampRatio: ClosedRange<Double>?
    let textSize: DynamicTypeSize
    let accessories: VerticalEdge.Set

    /// Whether only measurements (the width, header and footer heights) tell the two apart.
    func declaresSame(as other: Self) -> Bool {
        self.ids == other.ids && self.columns == other.columns && self.spacing == other.spacing
            && self.gap == other.gap && self.sectionSpacing == other.sectionSpacing
            && self.clampRatio == other.clampRatio && self.textSize == other.textSize
            && self.accessories == other.accessories
            && self.sections.elementsEqual(other.sections) { $0.items == $1.items }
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
