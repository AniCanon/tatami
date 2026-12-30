import CoreGraphics
import Testing
@testable import Tatami

@Suite struct MasonryGapTests {
    private typealias Layout = MasonryLayout<Int>

    private let gap = ColumnGap(width: 48, x: 426)

    private func section(_ ids: Range<Int>, height: CGFloat = 20) -> Layout.Section {
        Layout.Section(items: ids.map { Layout.Item(id: $0, ratio: 1) }, headerHeight: height)
    }

    private func calculate(
        _ sections: [Layout.Section],
        gap: ColumnGap?,
        columns: MasonryColumns = .fixed(4),
        from layout: Layout = .empty
    ) -> Layout {
        layout.updating(
            sections: sections, containerWidth: 818, columns: columns,
            spacing: 6, gap: gap, sectionSpacing: 15
        )
    }

    private func flat(_ count: Int, gap: ColumnGap?, columns: MasonryColumns = .fixed(4)) -> Layout {
        self.calculate([self.section(0..<count, height: 0)], gap: gap, columns: columns)
    }

    private func columns(_ layout: Layout) -> [CGRect] {
        var seen: [CGFloat: CGFloat] = [:]
        for entry in layout.entries { seen[entry.frame.minX] = entry.frame.width }
        return seen.sorted { $0.key < $1.key }.map { CGRect(x: $0.key, y: 0, width: $0.value, height: 0) }
    }

    private func widths(_ layout: Layout) -> [CGFloat] {
        self.columns(layout).map(\.width)
    }

    @Test func columnsFillEachSideAtItsOwnWidth() {
        let layout = Layout.calculate(
            items: (0..<7).map { .init(id: $0, ratio: 1) }, containerWidth: 818,
            columns: .fixed(4), spacing: 6, gap: 48, startingAt: 426
        )
        #expect(layout.entries.map(\.frame) == [
            CGRect(x: 0, y: 0, width: 210, height: 210),
            CGRect(x: 216, y: 0, width: 210, height: 210),
            CGRect(x: 474, y: 0, width: 169, height: 169),
            CGRect(x: 649, y: 0, width: 169, height: 169),
            CGRect(x: 474, y: 175, width: 169, height: 169),
            CGRect(x: 649, y: 175, width: 169, height: 169),
            CGRect(x: 0, y: 216, width: 210, height: 210),
        ])
        #expect(layout.contentHeight == 426)
        #expect(layout == self.flat(7, gap: self.gap))
    }

    @Test func gapRepeatsBelowEachHeader() {
        let layout = self.calculate([self.section(0..<5), self.section(5..<8)], gap: self.gap)
        #expect(layout.groups.map(\.top) == [0, 379])
        #expect(layout.entries.map(\.frame) == [
            CGRect(x: 0, y: 20, width: 210, height: 210),
            CGRect(x: 216, y: 20, width: 210, height: 210),
            CGRect(x: 474, y: 20, width: 169, height: 169),
            CGRect(x: 649, y: 20, width: 169, height: 169),
            CGRect(x: 474, y: 195, width: 169, height: 169),
            CGRect(x: 0, y: 399, width: 210, height: 210),
            CGRect(x: 216, y: 399, width: 210, height: 210),
            CGRect(x: 474, y: 399, width: 169, height: 169),
        ])
        #expect(layout.contentHeight == 609)
    }

    @Test func clampedRatiosUseEachSidesWidth() {
        let layout = Layout.calculate(
            items: (0..<4).map { .init(id: $0, ratio: 4) }, containerWidth: 818,
            columns: .fixed(4), spacing: 6, gap: 48, startingAt: 426, clampRatio: 0.5...2
        )
        #expect(layout.entries.map(\.frame.size) == [
            CGSize(width: 210, height: 105), CGSize(width: 210, height: 105),
            CGSize(width: 169, height: 84.5), CGSize(width: 169, height: 84.5),
        ])
    }

    @Test func fixedCountIsSharedInProportionToEachSide() {
        #expect(self.widths(self.flat(9, gap: self.gap, columns: .fixed(2))) == [426, 344])
        #expect(self.widths(self.flat(9, gap: self.gap, columns: .fixed(3))) == [210, 210, 344])
        #expect(self.widths(self.flat(9, gap: self.gap, columns: .fixed(5))) == [138, 138, 138, 169, 169])
        let mirrored = self.flat(9, gap: ColumnGap(width: 48, x: 344), columns: .fixed(4))
        #expect(self.columns(mirrored).map(\.minX) == [0, 175, 392, 608])
        #expect(self.widths(mirrored) == [169, 169, 210, 210])
    }

    @Test func adaptiveCountsEachSideOnItsOwn() {
        #expect(self.widths(self.flat(9, gap: self.gap, columns: .adaptive(minWidth: 150))) == [210, 210, 169, 169])
        #expect(self.widths(self.flat(9, gap: self.gap, columns: .adaptive(minWidth: 200))) == [210, 210, 344])
        #expect(self.widths(self.flat(9, gap: self.gap, columns: .adaptive(minWidth: 120))) == [138, 138, 138, 169, 169])
    }

    @Test func gapIsIgnoredUnlessBothSidesGetAColumn() {
        let ignored: [(ColumnGap, MasonryColumns)] = [
            (self.gap, .fixed(1)),
            (self.gap, .fixed(0)),
            (self.gap, .adaptive(minWidth: 400)),
            (self.gap, .adaptive(minWidth: 900)),
            (self.gap, .adaptive(minWidth: 0)),
            (ColumnGap(width: 48, x: 0), .fixed(4)),
            (ColumnGap(width: 48, x: 2), .fixed(4)),
            (ColumnGap(width: 48, x: 90), .fixed(4)),
            (ColumnGap(width: 48, x: 680), .fixed(4)),
            (ColumnGap(width: 48, x: 426), .fixed(400)),
            (ColumnGap(width: 48, x: -10), .fixed(4)),
            (ColumnGap(width: 48, x: 770), .fixed(4)),
            (ColumnGap(width: 48, x: 900), .fixed(4)),
            (ColumnGap(width: 900, x: 100), .fixed(4)),
            (ColumnGap(width: 0, x: 426), .fixed(4)),
            (ColumnGap(width: -48, x: 426), .fixed(4)),
            (ColumnGap(width: .nan, x: 426), .fixed(4)),
            (ColumnGap(width: .infinity, x: 426), .fixed(4)),
            (ColumnGap(width: 48, x: .nan), .fixed(4)),
            (ColumnGap(width: 48, x: -.infinity), .fixed(4)),
        ]
        for (gap, columns) in ignored {
            #expect(self.flat(9, gap: gap, columns: columns) == self.flat(9, gap: nil, columns: columns))
        }
        #expect(self.widths(self.flat(9, gap: nil, columns: .adaptive(minWidth: 400))) == [406, 406])
        #expect(self.widths(self.flat(9, gap: ColumnGap(width: 48, x: 110), columns: .fixed(4))) == [110, 216, 216, 216])
    }

    @Test func gapNarrowerThanSpacingIsExact() {
        let layout = self.flat(4, gap: ColumnGap(width: 2, x: 408))
        #expect(self.columns(layout).map(\.minX) == [0, 207, 410, 617])
        #expect(self.widths(layout) == [201, 201, 201, 201])
    }

    @Test func layoutWithoutGapMatchesTheUniformFormula() {
        for _ in 0..<200 {
            let width = CGFloat.random(in: 1...2000)
            let spacing = CGFloat.random(in: 0...40)
            let count = Int.random(in: 1...9)
            let policy: MasonryColumns = Bool.random() ? .fixed(count) : .adaptive(minWidth: .random(in: 20...400))
            let items = (0..<60).map { Layout.Item(id: $0, ratio: Double.random(in: 0.2...4)) }
            let layout = Layout.calculate(items: items, containerWidth: width, columns: policy, spacing: spacing)
            let columns = policy.count(for: width, spacing: spacing)
            let column = (width - spacing * CGFloat(columns - 1)) / CGFloat(columns)
            guard column > 0 else {
                #expect(layout == .empty)
                continue
            }
            var bottoms = Array(repeating: CGFloat(0), count: columns)
            var frames: [CGRect] = []
            for item in items {
                let index = bottoms.indices.min { bottoms[$0] < bottoms[$1] } ?? 0
                let y = bottoms[index] == 0 ? 0 : bottoms[index] + spacing
                let frame = CGRect(
                    x: CGFloat(index) * (column + spacing), y: y,
                    width: column, height: column / CGFloat(item.ratio)
                )
                frames.append(frame)
                bottoms[index] = frame.maxY
            }
            #expect(layout.entries.map(\.frame) == frames)
            let outside = Layout.calculate(
                items: items, containerWidth: width, columns: policy,
                spacing: spacing, gap: 48, startingAt: width
            )
            #expect(outside == layout)
        }
    }

    @Test func unequalColumnsStayBalancedAndFillInOrder() {
        let items = (0..<400).map { Layout.Item(id: $0, ratio: Double.random(in: 0.3...3)) }
        let layout = self.calculate([Layout.Section(items: items, headerHeight: 0)], gap: self.gap)
        let body = layout.groups[0].body
        let tallest = layout.entries.map(\.frame.height).max() ?? 0
        #expect((body.bottoms.max() ?? 0) - (body.bottoms.min() ?? 0) <= tallest + 6)
        #expect(body.indices.allSatisfy { $0 == $0.sorted() })
        #expect(body.indices.map(\.first) == [0, 1, 2, 3])
    }

    @Test func gapAppearingMovingAndGoingKeepsTheAnchor() {
        let sections = [self.section(0..<40, height: 0)]
        let moved = ColumnGap(width: 48, x: 306)
        let plain = self.calculate(sections, gap: nil)
        let split = self.calculate(sections, gap: self.gap, from: plain)
        let shifted = self.calculate(sections, gap: moved, from: split)
        let back = self.calculate(sections, gap: nil, from: shifted)

        #expect(split != plain)
        #expect(split == self.calculate(sections, gap: self.gap))
        #expect(shifted == self.calculate(sections, gap: moved))
        #expect(back == plain)

        #expect(plain.entries[8].frame == CGRect(x: 0, y: 412, width: 200, height: 200))
        #expect(split.entries[8].frame == CGRect(x: 474, y: 350, width: 169, height: 169))
        #expect(shifted.entries[8].frame == CGRect(x: 0, y: 312, width: 150, height: 150))

        func viewport(_ y: CGFloat) -> CGRect { CGRect(x: 0, y: y, width: 818, height: 400) }
        func near(_ value: CGFloat?, _ expected: CGFloat) -> Bool {
            value.map { abs($0 - expected) < 1e-9 } ?? false
        }
        #expect(plain.entries(intersecting: viewport(512)).first?.id == 8)
        #expect(near(plain.anchoredOffset(in: split, viewport: viewport(512)), 434.5))
        #expect(split.entries(intersecting: viewport(434.5)).first?.id == 8)
        #expect(near(split.anchoredOffset(in: shifted, viewport: viewport(434.5)), 387))
        #expect(near(split.anchoredOffset(in: plain, viewport: viewport(434.5)), 512))

        #expect(plain.anchoredOffset(in: split, viewport: viewport(0)) == nil)
        #expect(plain.anchoredOffset(in: split, viewport: viewport(410)) == 348)
    }

    @Test func heldAnchorReturnsToTheSamePlaceAfterSeveralChanges() throws {
        let sections = [self.section(0..<40, height: 0)]
        let plain = self.calculate(sections, gap: nil)
        let split = self.calculate(sections, gap: self.gap)
        let shifted = self.calculate(sections, gap: ColumnGap(width: 48, x: 306))
        let viewport = CGRect(x: 0, y: 512, width: 818, height: 400)
        let anchor = try #require(plain.anchoring(in: split, viewport: viewport)?.anchor)
        #expect(anchor == Layout.Anchor(id: 8, inset: 100, height: 200))
        #expect(shifted.entries(intersecting: viewport.offsetBy(dx: 0, dy: -125)).first?.id == 6)
        #expect(shifted.offset(keeping: anchor) == 387)
        #expect(split.offset(keeping: anchor).map { abs($0 - 434.5) < 1e-9 } == true)
        #expect(plain.offset(keeping: anchor) == 512)
        #expect(shifted.anchoring(in: plain, viewport: viewport.offsetBy(dx: 0, dy: -125))?.offset != 512)
        #expect(shifted.anchoring(in: plain, viewport: viewport.offsetBy(dx: 0, dy: -125), keeping: anchor)?.offset == 512)
        #expect(shifted.anchoring(in: plain, viewport: viewport.offsetBy(dx: 0, dy: -512), keeping: anchor) == nil)
        #expect(self.calculate([self.section(0..<8, height: 0)], gap: nil).offset(keeping: anchor) == nil)
    }

    @Test func gapAppearingKeepsAVisibleHeaderInPlace() {
        let sections = [self.section(0..<8), self.section(8..<40)]
        let plain = self.calculate(sections, gap: nil)
        let split = self.calculate(sections, gap: self.gap, from: plain)
        #expect(plain.groups.map(\.top) == [0, 441])
        #expect(split.groups.map(\.top) == [0, 461])
        let viewport = CGRect(x: 0, y: 445, width: 818, height: 400)
        #expect(plain.anchoredOffset(in: split, viewport: viewport) == 465)
        #expect(split.anchoredOffset(in: plain, viewport: viewport.offsetBy(dx: 0, dy: 20)) == 445)
    }

    @Test func lookupByPointAndRectAcrossTheGap() {
        let layout = self.calculate([self.section(0..<5), self.section(5..<8)], gap: self.gap)
        #expect(layout.item(at: CGPoint(x: 425, y: 100)) == 1)
        #expect(layout.item(at: CGPoint(x: 427, y: 100)) == nil)
        #expect(layout.item(at: CGPoint(x: 473, y: 100)) == nil)
        #expect(layout.item(at: CGPoint(x: 475, y: 100)) == 2)
        #expect(layout.item(at: CGPoint(x: 500, y: 200)) == 4)
        #expect(layout.item(at: CGPoint(x: 500, y: 192)) == nil)
        #expect(layout.item(at: CGPoint(x: 450, y: 450)) == nil)
        #expect(layout.item(at: CGPoint(x: 480, y: 450)) == 7)
        #expect(layout.item(at: CGPoint(x: 450, y: 10)) == nil)

        #expect(layout.entries(intersecting: CGRect(x: 427, y: 0, width: 46, height: 609)).isEmpty)
        #expect(layout.entries(intersecting: CGRect(x: 420, y: 0, width: 60, height: 609)).map(\.id) == [1, 2, 4, 6, 7])
        #expect(layout.entries(intersecting: CGRect(x: 0, y: 380, width: 818, height: 100)).map(\.id) == [5, 6, 7])
        #expect(layout.entries(intersecting: CGRect(x: 640, y: 185, width: 300, height: 15)).map(\.id) == [2, 3, 4])
    }

    @Test func indexedWindowsMatchPlainScanAcrossTheGap() {
        for gap in [self.gap, ColumnGap(width: 300, x: 40), ColumnGap(width: 1, x: 700)] {
            let sections = (0..<12).map { index in
                Layout.Section(items: (0..<40).map { item in
                    Layout.Item(id: index * 40 + item, ratio: Double.random(in: 0.1...4))
                }, headerHeight: CGFloat.random(in: 0...60))
            }
            let layout = self.calculate(sections, gap: gap, columns: .fixed(Int.random(in: 2...7)))
            let entries = layout.entries
            for _ in 0..<300 {
                let rect = CGRect(
                    x: CGFloat.random(in: -100...850), y: CGFloat.random(in: -500...layout.contentHeight),
                    width: CGFloat.random(in: 1...900), height: CGFloat.random(in: 1...1500)
                )
                #expect(layout.entries(intersecting: rect) == entries.filter { $0.frame.intersects(rect) })
            }
            for _ in 0..<300 {
                let point = CGPoint(x: .random(in: 0...818), y: .random(in: 0...layout.contentHeight))
                #expect(layout.item(at: point) == entries.first { $0.frame.contains(point) }?.id)
            }
        }
    }

    @Test @MainActor func positionReportsSectionsAndItemsAcrossTheGap() {
        let position = MasonryPosition<Int>()
        let layout = self.calculate([self.section(0..<5), self.section(5..<8)], gap: self.gap)
        position.update(layout, sections: ["first", "last"])
        #expect(position.contentHeight == 609)
        #expect(position.sectionOffsets == ["first": 0, "last": 379])
        #expect(position.item(at: CGPoint(x: 700, y: 100)) == 3)
        #expect(position.item(at: CGPoint(x: 450, y: 100)) == nil)
        position.update(offset: 369, height: 100)
        #expect(position.topSection(labelHeight: 30)?.id == AnyHashable("first"))
        #expect(position.topSection(labelHeight: 30)?.push == 20)
        position.update(offset: 379, height: 100)
        #expect(position.topSection(labelHeight: 30)?.id == AnyHashable("last"))
        #expect(position.topSection(labelHeight: 30)?.push == 0)
    }
}
