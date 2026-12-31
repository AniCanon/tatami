#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import Tatami

@Suite(.serialized) @MainActor struct MasonryHostedTests {
    private typealias Layout = MasonryLayout<Int>
    private typealias Sections = [MasonrySection<Int, [Tile]>]

    struct Tile: Identifiable, Equatable {
        let id: Int
        let ratio: Double
    }

    @Observable @MainActor final class Shape {
        var narrow = false
        var sections: [MasonrySection<Int, [Tile]>] = []
        var width: CGFloat { self.narrow ? 600 : 818 }
        var columns: MasonryColumns { self.narrow ? .fixed(3) : .fixed(4) }
        var gap: CGFloat? { self.narrow ? nil : 426 }
        var header: CGFloat { self.narrow ? 140 : 95 }
    }

    private struct Grid: View {
        let shape: Shape
        let position: MasonryPosition<Int>
        let margin: CGFloat

        var body: some View {
            Masonry(sections: self.shape.sections, aspectRatio: \.ratio) { _ in
                Color.gray
            } header: { _ in
                Color.clear.frame(height: self.shape.header)
            }
            .masonryPosition(self.position)
            .masonryColumns(self.shape.columns)
            .masonrySpacing(6)
            .masonryGap(48, startingAt: self.shape.gap)
            .masonryRenderMargin(self.margin)
            .frame(width: self.shape.width, height: 400)
            .frame(width: 900, height: 400, alignment: .topLeading)
        }
    }

    /// A parent that learns its own width a pass late and sets the gap from it, so the
    /// grid's width and its gap change in the same frame but not in the same pass.
    private struct FollowingGrid: View {
        let shape: Shape
        let position: MasonryPosition<Int>
        @State private var width: CGFloat = 0

        var body: some View {
            Masonry(sections: self.shape.sections, aspectRatio: \.ratio) { _ in
                Color.gray
            } header: { _ in
                Color.clear.frame(height: 95)
            }
            .masonryPosition(self.position)
            .masonryColumns(.fixed(4))
            .masonrySpacing(6)
            .masonryGap(48, startingAt: self.width > 0 ? (self.width * 0.5).rounded() : nil)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { self.width = $0 }
            .frame(width: self.shape.width, height: 400)
            .frame(width: 900, height: 400, alignment: .topLeading)
        }
    }

    private static let ratios: [Double] = [1, 16 / 9, 9 / 16, 4 / 3, 3 / 4]

    private static func sections() -> Sections {
        (0..<8).map { section in
            MasonrySection(id: section, items: (0..<6).map { item in
                Tile(id: section * 100 + item, ratio: Self.ratios[(section + item) % Self.ratios.count])
            })
        }
    }

    private func host<V: View>(_ view: V) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 400),
            styleMask: [.borderless], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        // Without a trackpad macOS keeps a scroll bar on screen that takes width from the grid.
        window.contentView = NSHostingView(rootView: view.scrollIndicators(.never))
        window.orderFrontRegardless()
        return window
    }

    private func settle(_ window: NSWindow) {
        for _ in 0..<15 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            window.contentView?.layoutSubtreeIfNeeded()
        }
    }

    private func expected(_ shape: Shape, header: CGFloat, gap: CGFloat?) -> Layout {
        Layout.empty.updating(
            sections: shape.sections.map { section in
                Layout.Section(items: section.items.map { .init(id: $0.id, ratio: $0.ratio) }, headerHeight: header)
            },
            containerWidth: shape.width, columns: shape.columns, spacing: 6,
            gap: gap.map { ColumnGap(width: 48, x: $0) }, sectionSpacing: 8
        )
    }

    private func frame(of id: Int, in position: MasonryPosition<Int>) -> CGRect? {
        position.layout.entries.first { $0.id == id }?.frame
    }

    @Test(arguments: [1, 60] as [CGFloat])
    func sectionsSitBelowTheirMeasuredHeadersAfterTheShapeChangesAndReturns(margin: CGFloat) throws {
        let shape = Shape()
        shape.sections = Self.sections()
        let position = MasonryPosition<Int>()
        let window = self.host(Grid(shape: shape, position: position, margin: margin))
        defer { window.close() }

        self.settle(window)
        position.scroll(to: 420)
        self.settle(window)
        let onTop = try #require(position.layout.entries(intersecting: CGRect(x: 0, y: 420, width: 818, height: 400)).first)
        let share = (420 - onTop.frame.minY) / onTop.frame.height

        shape.narrow = true
        self.settle(window)
        let narrow = try #require(self.frame(of: onTop.id, in: position))
        #expect(abs((position.offset - narrow.minY) / narrow.height - share) < 0.01)

        shape.narrow = false
        self.settle(window)
        #expect(abs(position.offset - 420) < 1)

        position.scroll(to: 0)
        self.settle(window)

        let layout = self.expected(shape, header: 95, gap: 426)
        var compared = 0
        for group in layout.groups where margin > 1 || group.top <= 800 {
            #expect(position.sectionOffsets[AnyHashable(group.index)] == group.top, "section \(group.index)")
            compared += 1
        }
        #expect(compared >= (margin > 1 ? 8 : 2))
        #expect(position.offset == 0)
        let first = layout.groups[0].entry(layout.groups[0].body.entries[0])
        #expect(first.frame.minY == 95)
        #expect(position.item(at: CGPoint(x: 10, y: 96)) == first.id)
        #expect(position.item(at: CGPoint(x: 10, y: 90)) == nil)
        if margin > 1 { #expect(position.contentHeight == layout.contentHeight) }
    }

    @Test func headerMeasuredAtAnotherWidthIsNotReusedOffScreen() {
        let shape = Shape()
        shape.sections = Self.sections()
        let position = MasonryPosition<Int>()
        let window = self.host(Grid(shape: shape, position: position, margin: 0.25))
        defer { window.close() }

        self.settle(window)
        #expect(position.sectionOffsets[AnyHashable(1)] == self.expected(shape, header: 95, gap: 426).groups[1].top)
        position.scroll(to: position.contentHeight)
        self.settle(window)
        shape.narrow = true
        self.settle(window)
        position.scroll(toSection: AnyHashable(0))
        self.settle(window)

        let layout = self.expected(shape, header: 140, gap: nil)
        #expect(position.offset == 0)
        #expect(position.sectionOffsets[AnyHashable(0)] == 0)
        #expect(position.sectionOffsets[AnyHashable(1)] == layout.groups[1].top)
        #expect(self.frame(of: 0, in: position)?.minY == 140)
    }

    @Test func gapSetFromTheParentsOwnWidthIsNotLeftBehind() {
        let shape = Shape()
        shape.sections = Self.sections()
        let position = MasonryPosition<Int>()
        let window = self.host(FollowingGrid(shape: shape, position: position))
        defer { window.close() }

        self.settle(window)
        position.scroll(to: 420)
        self.settle(window)
        shape.narrow = true
        self.settle(window)
        position.scroll(to: 0)
        self.settle(window)

        let layout = Layout.empty.updating(
            sections: shape.sections.map { section in
                Layout.Section(items: section.items.map { .init(id: $0.id, ratio: $0.ratio) }, headerHeight: 95)
            },
            containerWidth: 600, columns: .fixed(4), spacing: 6,
            gap: ColumnGap(width: 48, x: 300), sectionSpacing: 8
        )
        #expect(position.layout.entries.prefix(6).map(\.frame) == layout.entries.prefix(6).map(\.frame))
        for group in layout.groups where group.top <= 800 {
            #expect(position.sectionOffsets[AnyHashable(group.index)] == group.top, "section \(group.index)")
        }
    }

    @Test func resizingDuringAScrollKeepsTheLastJumpOnTheSamePicture() throws {
        let shape = Shape()
        shape.sections = Self.sections()
        let position = MasonryPosition<Int>()
        let grid = Grid(shape: shape, position: position, margin: 1)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 60
            } action: { _, scrolled in
                guard scrolled, !shape.narrow else { return }
                position.scroll(to: 300)
                let first = position.target
                shape.narrow = true
                position.scroll(to: 160)
                #expect(position.target == first)
            }
        let window = self.host(grid)
        defer { window.close() }

        self.settle(window)
        let before = try #require(self.frame(of: 0, in: position))
        let share = (160 - before.minY) / before.height
        position.scroll(to: 80)
        self.settle(window)
        let after = try #require(self.frame(of: 0, in: position))
        #expect(after.minY == 140)
        #expect(after.width == 196)
        #expect(abs(position.offset - after.minY - share * after.height) < 1)
        #expect(position.inFlight == nil)
    }

    @Test func jumpsDuringAnInsertionKeepTheLastPictureOnTop() throws {
        let shape = Shape()
        shape.narrow = true
        shape.sections = Self.sections()
        let position = MasonryPosition<Int>()
        let window = self.host(Grid(shape: shape, position: position, margin: 1))
        defer { window.close() }

        self.settle(window)
        let before = try #require(self.frame(of: 0, in: position))
        position.scroll(to: 80)
        let first = position.target
        let row = (900..<903).map { Tile(id: $0, ratio: 1) }
        shape.sections[0] = MasonrySection(id: 0, items: row + shape.sections[0].items)
        position.scroll(to: 600)
        position.scroll(to: before.minY + 50)
        #expect(position.target == first)

        self.settle(window)
        let after = try #require(self.frame(of: 0, in: position))
        #expect(after.minY > before.minY)
        #expect(abs(position.offset - after.minY - 50) < 1)
        position.scroll(to: 0)
        self.settle(window)
        #expect(position.offset == 0)
    }

    @Test func insertingAndDeletingAboveKeepsThePictureOnTop() throws {
        let shape = Shape()
        shape.sections = Self.sections()
        let position = MasonryPosition<Int>()
        let window = self.host(Grid(shape: shape, position: position, margin: 1))
        defer { window.close() }

        self.settle(window)
        let start = try #require(position.sectionOffsets[AnyHashable(2)]) + 200
        position.scroll(to: start)
        self.settle(window)
        let onTop = try #require(position.layout.entries(intersecting: CGRect(x: 0, y: start, width: 818, height: 400)).first)
        let inset = start - onTop.frame.minY

        let original = shape.sections[0]
        shape.sections[0] = MasonrySection(id: 0, items: (0..<4).map { Tile(id: 900 + $0, ratio: 1) } + original.items)
        self.settle(window)
        var now = try #require(self.frame(of: onTop.id, in: position))
        #expect(now.minY > onTop.frame.minY)
        #expect(abs(position.offset - now.minY - inset) < 1)

        shape.sections[0] = MasonrySection(id: 0, items: Array(original.items.dropFirst(3)))
        self.settle(window)
        now = try #require(self.frame(of: onTop.id, in: position))
        #expect(abs(position.offset - now.minY - inset) < 1)
        #expect(position.sectionOffsets[AnyHashable(2)] == position.layout.groups[2].top)
    }
}
#endif
