import SwiftUI

/// Keep one position per grid. Observe it in the handle or label view.
@MainActor @Observable public final class MasonryPosition<ID: Hashable & Sendable> {
    public private(set) var contentHeight: CGFloat = 0
    public private(set) var visibleHeight: CGFloat = 0
    public private(set) var offset: CGFloat = 0
    public private(set) var sectionOffsets: [AnyHashable: CGFloat] = [:]

    private var applied = 0

    // SwiftUI writes back while committing the scroll view. Invalidating the graph
    // from that setter can re-enter the commit, so only outgoing commands notify.
    @ObservationIgnored private var scrollPosition = ScrollPosition(idType: ID.self)
    var target: ScrollPosition {
        get {
            self.access(keyPath: \.target)
            return self.scrollPosition
        }
        set { self.scrollPosition = newValue }
    }

    // The grid's body resolves its layout here, so none of this may be observed:
    // an observed read would re-run the body on every scroll frame.
    @ObservationIgnored private(set) var layout = MasonryLayout<ID>.empty
    @ObservationIgnored private(set) var version = 0
    @ObservationIgnored private var inputs: MasonryInputs<ID>?
    @ObservationIgnored private var sections: [AnyHashable] = []
    @ObservationIgnored private var shown = MasonryLayout<ID>.empty
    @ObservationIgnored private var shownVersion = 0
    @ObservationIgnored private var held: (anchor: MasonryLayout<ID>.Anchor, offset: CGFloat)?
    @ObservationIgnored private var phase = ScrollPhase.idle
    @ObservationIgnored private var measuredMaximum: CGFloat?
    @ObservationIgnored private var waitingForGrowth = false
    @ObservationIgnored private(set) var inFlight: Request?
    @ObservationIgnored private var queued: Request?

    struct Request {
        var offset: CGFloat
        let animated: Bool
        let isJump: Bool
        var animationStarted = false
    }

    public init() {}

    public func scroll(to offset: CGFloat, animated: Bool = false) {
        self.held = nil
        self.queued = Request(offset: self.reachable(offset), animated: animated, isJump: true)
        self.sendNext()
    }

    private func sendNext() {
        guard self.phase == .idle || self.phase == .decelerating || self.phase == .animating else { return }
        let maximum = min(self.maximum, self.measuredMaximum ?? .infinity)
        if let current = self.inFlight, abs(self.offset - current.offset) < 1 || current.offset > maximum {
            self.inFlight = nil
        }
        guard var request = self.queued, self.phase == .idle || request.isJump else { return }
        guard self.inFlight == nil || (request.isJump && self.inFlight?.animationStarted == true) else { return }
        request.offset = self.reachable(request.offset)
        // A taller layout can be published before the scroll view grows. Asking
        // for the new bottom then can clamp to the old offset with no callback.
        guard !self.waitingForGrowth || request.offset - maximum < 1 else { return }
        request.offset = min(request.offset, maximum)
        self.queued = nil
        guard abs(request.offset - self.offset) >= 1 else { return }
        self.inFlight = request
        self.withMutation(keyPath: \.target) {
            self.scrollPosition.scrollTo(y: request.offset)
        }
    }

    private var maximum: CGFloat {
        max(0, self.layout.contentHeight - self.visibleHeight)
    }

    func reachable(_ offset: CGFloat) -> CGFloat {
        min(max(0, offset), self.maximum)
    }

    /// The layout for `inputs`, computed once per distinct value. The grid draws
    /// from the returned value in the same pass, so what is drawn cannot be older
    /// than what was measured or set.
    func resolve(_ inputs: MasonryInputs<ID>) -> MasonryLayout<ID> {
        guard inputs != self.inputs else { return self.layout }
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
    func publish(measuring inputs: MasonryInputs<ID>? = nil) {
        // A geometry callback can still carry the previous render's sections.
        if let inputs, self.inputs?.declaresSame(as: inputs) == true {
            _ = self.resolve(inputs)
        }
        guard self.shownVersion != self.version else { return }
        let updated = self.layout
        let viewport = CGRect(
            x: 0, y: self.queued?.offset ?? self.inFlight?.offset ?? self.offset,
            width: .greatestFiniteMagnitude, height: self.visibleHeight
        )
        // Until the reader scrolls, the same cell stays the anchor, so a run of
        // layout changes cannot drift from one anchor cell to the next.
        let kept = self.held.flatMap { abs($0.offset - viewport.minY) < 1 ? $0.anchor : nil }
        let target = self.shown.anchoring(in: updated, viewport: viewport, keeping: kept)
        if updated.contentHeight != self.shown.contentHeight, let measuredMaximum = self.measuredMaximum {
            self.waitingForGrowth = updated.contentHeight > self.shown.contentHeight && self.maximum > measuredMaximum
        }
        self.shown = updated
        self.shownVersion = self.version
        self.applied += 1
        if self.contentHeight != updated.contentHeight { self.contentHeight = updated.contentHeight }
        let offsets = Dictionary(uniqueKeysWithValues: zip(self.sections, updated.groups.map(\.top)))
        if self.sectionOffsets != offsets { self.sectionOffsets = offsets }
        defer { self.sendNext() }
        guard let target else {
            self.held = nil
            return
        }
        let offset = self.reachable(target.offset)
        self.held = target.anchor.map { ($0, offset) }
        guard offset != viewport.minY else { return }
        if self.queued == nil {
            self.queued = Request(offset: offset, animated: false, isJump: false)
        } else {
            self.queued?.offset = offset
        }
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

    func update(offset: CGFloat, height: CGFloat, maximum: CGFloat? = nil, phase: ScrollPhase? = nil) {
        let moved = offset != self.offset
        if moved { self.offset = offset }
        if self.visibleHeight != height { self.visibleHeight = height }
        if let maximum, let previous = self.measuredMaximum, maximum < previous || maximum >= self.maximum {
            self.waitingForGrowth = false
        }
        self.measuredMaximum = maximum
        let previous = self.phase
        if let phase { self.phase = phase }
        let motion = phase == .idle ? previous : self.phase
        let gliding = motion == .decelerating && (previous != .decelerating || self.inFlight == nil)
        if motion == .tracking || motion == .interacting || gliding {
            if moved || self.inFlight != nil {
                self.held = nil
                if self.queued?.isJump == false { self.queued = nil }
            }
            self.inFlight = nil
        } else if phase == .animating, previous != .animating, self.inFlight?.animated == true {
            self.inFlight?.animationStarted = true
        } else if previous == .animating, phase == .idle, self.inFlight?.animationStarted == true {
            self.inFlight = nil
        }
        self.sendNext()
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
    let maximum: CGFloat

    init(_ geometry: ScrollGeometry) {
        self.offset = geometry.contentOffset.y + geometry.contentInsets.top
        self.height = geometry.containerSize.height
        let insets = geometry.contentInsets
        self.maximum = max(0, geometry.contentSize.height + insets.top + insets.bottom - self.height)
    }
}

/// Keep point-by-point scroll commands out of the grid's body.
struct MasonryScroll<ID: Hashable & Sendable>: ViewModifier {
    @Bindable var position: MasonryPosition<ID>

    func body(content: Content) -> some View {
        content
            // A separate transaction at the call site can flush a pending scroll
            // while the caller is still mutating the grid's data.
            .transaction { transaction in
                guard let request = self.position.inFlight else { return }
                transaction.animation = request.animated ? .default : nil
                transaction.disablesAnimations = !request.animated
            } body: { view in
                view.scrollPosition(self.$position.target)
            }
            .onScrollGeometryChange(for: Viewport.self) { geometry in
                Viewport(geometry)
            } action: { _, value in
                self.position.update(offset: value.offset, height: value.height, maximum: value.maximum)
            }
            .onScrollPhaseChange { _, phase, context in
                let value = Viewport(context.geometry)
                self.position.update(offset: value.offset, height: value.height, maximum: value.maximum, phase: phase)
            }
    }
}
